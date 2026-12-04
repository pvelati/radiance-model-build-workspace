# Inkling 2 Mini Uncensored: one-card calibration and IQ4R-V4 build

This example follows the workflow published with the base-model container
[`StillDeadcode/inkling-2-mini-iq4r-v4`](https://huggingface.co/StillDeadcode/inkling-2-mini-iq4r-v4),
but points the source at
[`OpenUncensored/Inkling-2-Mini-Uncensored`](https://huggingface.co/OpenUncensored/Inkling-2-Mini-Uncensored)
and uses the DFlash2 drafter from
[`incoai/Inkling-2-Mini-DFlash2`](https://huggingface.co/incoai/Inkling-2-Mini-DFlash2).

The model card's reference build recorded Hessians from **538K tokens of code, tool calls,
reasoning, web text and German / multilingual documents**. It then built the text container and
added the vision tower in a second `rad-convert` pass. The sequence below does the same, but
records the Hessians from the smaller all-int8-expert container so it fits **one 32 GB card**.
The BF16 calibration container is about 53 GiB and needs `tp: 2`; that path is still described
at the end.

## Files

| File | Purpose |
| --- | --- |
| `calib.yaml` | Offline one-card calibration config (`tp: 1`) |
| `corpus.jsonl` | Small format sample; replace it with a large, representative corpus |
| `recipes/inkling2-mini-i8.recipe` | Vendored int8-expert recipe from Radiance 2.3.0 |

## 1. Build the one-card calibration container

```sh
nix-shell
./scripts/sync-recipes.sh
./scripts/build-model.sh inkling2-mini-i8-calib
```

This downloads `OpenUncensored/Inkling-2-Mini-Uncensored`, keeps the release experts in
rotated int8 and writes `out/inkling2-mini-i8.rad`. The recipe is vendored from Radiance
commit `1c104de4` because 2.5.0 only ships the 53 GiB BF16 calibration recipe. Its experts take
about 23.4 GiB of VRAM, so keep the context and batch modest in `calib.yaml`.

## 2. Prepare the corpus

The corpus is JSONL, one object per line:

```json
{"prompt": "text the model should see during calibration"}
```

Every token of every document goes through prefill once. A few prompts are enough for a smoke
test but not for a good quantisation. The reference used roughly 538K tokens with this mix:

- source code and code review
- tool calls and agent transcripts
- step-by-step reasoning
- ordinary web prose
- German and other multilingual documents

Replace `corpus.jsonl` with your own corpus, or concatenate several JSONL files. Keep the
longest document below `max-model-len` in `calib.yaml` (currently 16384 tokens), or raise it if
memory allows.

## 3. Record the Hessians on the R9700 node

Run this where the card is, not on the conversion laptop. On the R9700 node export
`RADIANCE_PODMAN_GPU=1` first; the wrapper then passes `/dev/kfd`, `/dev/dri`, the render/video
groups and `seccomp=unconfined` to the container. The `tp: 1` config targets one
32 GB R9700.

```sh
mkdir -p calib/inkling2-mini

# Parse and validate the YAML first.
./scripts/radiance.sh --config examples/inkling-2-mini-uncensored/calib.yaml --check

# Offline calibration: reads the corpus, writes calib/inkling2-mini/, exits.
./scripts/radiance.sh --config examples/inkling-2-mini-uncensored/calib.yaml
```

`num-speculative-tokens: 0` is required for a calibration run. The run does not listen on the
HTTP port; it finishes when every corpus document has been prefilled. If it runs out of VRAM,
lower `max-model-len` or `max-num-batched-tokens`; the former only needs to cover your longest
corpus document.

## 4. Build the IQ4R-V4 text container and add vision

The build reuses the prebuilt base container instead of re-quantising the whole checkpoint.
Only the 20 attention output projections changed by the fine-tune are re-quantised fresh.

```sh
./scripts/build-model.sh inkling2-mini-iq4r-v4 \
  --no-download --force \
  --calib /var/tmp/ink4/calib \
  -- \
  --reuse models/prebuilt/inkling-2-mini-iq4r-v4/inkling-2-mini-iq4r-v4.rad \
  --changed examples/inkling-2-mini-uncensored/changed-tensors.txt
```

The catalog entry supplies:

```text
--recipe inkling2-mini-iq4r-v4.recipe
--draft-model models/hf/incoai/Inkling-2-Mini-DFlash2
--max-ctx 200000
```

and the script performs the second pass automatically:

```sh
./scripts/rad-convert.sh <source> \
  --add-vision out/inkling-2-mini-uncensored-iq4r-v4-text.rad \
  -o out/inkling-2-mini-uncensored-iq4r-v4.rad
```

The intermediate `out/inkling-2-mini-uncensored-iq4r-v4-text.rad` is removed. The final container is the one
to copy to the serving node.

**Why `--reuse`?** The prebuilt base container already stores every weight in quantised form,
and the base was built with `calib=/var/tmp/ink4/calib`. The uncensored fine-tune changed only
20 attention output projections (layers 4 through 23), listed in
`examples/inkling-2-mini-uncensored/changed-tensors.txt`. With `--reuse`, 6900 unchanged weights
are copied from the base container and only those 20 are re-quantised fresh (mean relative
Frobenius error 6.341e-03). This avoids the 538K-token calibration corpus, and needs no second
card.

## 5. Verify

```sh
./scripts/rad-info.sh out/inkling-2-mini-uncensored-iq4r-v4.rad
```

The base-model reference container is 14.43 GiB and reports vision plus the DFlash2 drafter.
The uncensored source has the same tensor layout; only the attention output projections were
edited by the fine-tune. The DFlash2 drafter was trained on the base model, so expect somewhat
lower draft acceptance on the abliterated checkpoint even though the architecture matches.

## Two-card BF16 alternative

If you have two 32 GB cards, the BF16 path is the one the model card documents:

```sh
./scripts/build-model.sh inkling2-mini-bf16-calib
```

Then change `calib.yaml` to:

```yaml
model: out/inkling2-mini-bf16.rad
tp: 2
```

and run steps 3 to 5 unchanged. The Hessians from either path work with the IQ4R-V4 recipe; use
one path per build and keep that `calib/` directory until the conversion is done.

## If you only want the prebuilt base model

```sh
./scripts/download.sh StillDeadcode/inkling-2-mini-iq4r-v4 \
  models/prebuilt/inkling-2-mini-iq4r-v4
```

That is the base `thinkingmachines/Inkling-2-Mini`, not the uncensored fine-tune. Use the build
above for `OpenUncensored/Inkling-2-Mini-Uncensored`.
