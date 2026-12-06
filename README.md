# Radiance model build workspace

This workspace downloads Hugging Face checkpoints, applies the recipes from the upstream
[Radiance](https://radiance.stilldeadco.de/docs/) repository, and produces `.rad` model
containers.

It is a build workspace, not a serving setup. It does not start or manage a Radiance server.

The official Radiance container image does the conversion. CPU-only profiles (RTN, w4nl64,
plain bf16) need nothing beyond podman, git, curl and jq. The IQ4R-V4 `w8a8` profile needs
RDNA4 `libr4d` device kernels, so that one is built on the local Radeon RX 9070 XT.

## Build hardware

All builds in this workspace run on this machine. No remote build host is used.

| Part | Detail |
| --- | --- |
| CPU | AMD Ryzen AI 9 HX 370, 24 threads, 30 GiB RAM |
| iGPU | Radeon 890M, `gfx1150` |
| eGPU | Radeon RX 9070 XT, 16 GB VRAM, `gfx1201` (Navi 48), attached externally |
| OS | NixOS 26.11 (Zokor), `amdgpu` kernel driver, `rocminfo` and the Radiance ROCm stack |

`rad-convert` enumerates both GPUs:

```text
I device: AQL backend, 2 device(s) [0:gfx1201 1:gfx1150]
```

Device 0 is the RX 9070 XT, so `--gpus 0` selects it and `--gpus 1` selects the 890M iGPU.
`libr4d` ships `gfx1201` kernels, so IQ4R-V4 conversions run at device speed here. The card's
16 GB is enough for quantisation passes but not for serving a 27B container, which is why
32 GB cards remain the deployment target.

`libhalo` and `libr3d` only carry `gfx1151` / `gfx11` code objects and decline `gfx1201`;
their warnings during a build are expected and do not affect the result.

## What is in the workspace

| Path | Purpose |
| --- | --- |
| `scripts/build-model.sh` | Catalog-driven build: download, apply recipe, convert, inspect |
| `scripts/download.sh` | Download a Hugging Face repository into `models/hf/` |
| `scripts/upload.sh` | Upload a container to Hugging Face using `HF_TOKEN` |
| `scripts/push-model.sh` | Copy a container to the R9700 serving node with rsync |
| `scripts/hfget.sh` | Vendored upstream downloader based on curl and jq |
| `scripts/sync-recipes.sh` | Copy `data/recipes/` from the upstream Radiance branch |
| `scripts/rad-convert.sh` | Run the image's `rad-convert` |
| `scripts/rad-info.sh` | Inspect a `.rad` container |
| `scripts/rad-sidecar.sh` | Quantise selected weights in an existing container |
| `scripts/rad-tune.sh` | Tune kernels on AMD hardware, for the serving node |
| `scripts/radiance.sh` | Run the image's server entrypoint, used here for calibration |
| `scripts/lib.sh` | Shared paths, image pull and podman invocation |
| `models/catalog.json` | Curated sources, drafters, recipes and output names |
| `examples/` | Worked build sequences, including Inkling 2 Mini |
| `recipes/` | Upstream recipes for the catalog families plus Qwen3.8-Flash-Next |
| `models/hf/` | Downloaded checkpoints, ignored by git |
| `out/` | Converted `.rad` files, ignored by git |
| `shell.nix` | Host tools for the wrappers |

The wrapper mounts the workspace into the container at the same absolute path and runs with
`--userns=keep-id`. Files written to `models/` and `out/` remain owned by your user.

## Requirements

- NixOS 26.11, or another Linux system with podman and jq.
- podman 5 or newer. Rootless podman is supported.
- An RDNA4 card (`gfx1201`) for the IQ4R-V4 `w8a8` recipes. Data-free recipes run on the CPU.
- Enough disk for the source checkpoint and the output container. Large MoE models can need
  roughly twice the checkpoint size while converting.
- `HF_TOKEN` only for gated downloads and for uploads.

Enter the tool environment:

```sh
nix-shell
```

The shell provides bash, curl, jq, git, git-lfs, podman, tar and the other small tools used by
the wrappers. It also sets:

```sh
RADIANCE_IMAGE=docker.io/stilldeadcode/radiance:2.6.0
```

The same image can be pinned by digest:
`docker.io/stilldeadcode/radiance@sha256:b613c28243102b0f748582cd52a9bdac086789f50e0d5ff370016fd152a39c4e`.

## Quick start

```sh
# 1. Enter the tool environment
nix-shell

# 2. Get the current recipes from the upstream branch
./scripts/sync-recipes.sh

# 3. List the models in the catalog
./scripts/build-model.sh --list

# 4. Build a small model end to end
./scripts/build-model.sh embeddinggemma-2-bf16
```

A successful build ends with `rad-info` output and a line like:

```text
built /path/to/workspace/out/embeddinggemma-2-bf16.rad
```

`build-model.sh` does the following:

1. Looks up the model id in `models/catalog.json`.
2. Checks that the required recipes exist under `./recipes`, or at the path named by the
   catalog entry.
3. Downloads the source and optional draft checkpoint unless `.hfget-manifest` is already
   present.
4. Calls `rad-convert` in the image with the catalog's recipe order, `--set` values,
   `--draft-model`, tokenizer overrides and extra arguments.
5. Runs `rad-info` on the output.

Useful flags:

```sh
./scripts/build-model.sh --list
./scripts/build-model.sh qwen4-35b-a3b-iq8r-df2 --plan
./scripts/build-model.sh qwen4-35b-a3b-iq8r-df2 --download-only
./scripts/build-model.sh qwen4-35b-a3b-iq8r-df2 --no-download
./scripts/build-model.sh qwen4-35b-a3b-iq8r-df2 --dry-run
./scripts/build-model.sh qwen4-35b-a3b-iq8r-df2 --out /data/rad
./scripts/build-model.sh qwen4-35b-a3b-iq8r-df2 --force
```

Anything after `--` is passed to `rad-convert` unchanged:

```sh
./scripts/build-model.sh embeddinggemma-2-bf16 -- --max-ctx 32768
```

## Building Inkling 2 Mini Uncensored on one card

This is the full path for `OpenUncensored/Inkling-2-Mini-Uncensored` on one 32 GB R9700 with
`tp: 1`.

The IQ4R-V4 recipe needs calibration Hessians. The BF16 calibration container is about 53 GiB
and needs two cards. The one-card path uses `inkling2-mini-i8.recipe`, which keeps every routed
expert in rotated int8 and fits one card. That recipe is vendored from Radiance commit
`1c104de4` because Radiance 2.5.0 only ships the BF16 calibration recipe.

Note: the 2.5.0 `inkling2` kernel used for the published container serves routed experts as IQR
or bf16 only. Declaring the int8 calibration container fails with `dtype this kernel does not
serve`, so that path works on an older image and not on 2.5.0. On 2.5.0 you can instead write
identity Hessians (`gram.r0.blk.<layer>.gu.bin` and `.dn.bin`, `RADGRAM2` header, identity
matrix) so the quantiser has a Hessian for every expert and the GPTQ fit reduces exactly to
round-to-nearest. The result is an RTN build and the model card must say so. The repository now
defaults to the 2.6.0 image; re-check the kernel's served dtypes before reusing that shortcut.

### 1. Build the one-card calibration container

```sh
./scripts/build-model.sh inkling2-mini-i8-calib
```

This downloads `OpenUncensored/Inkling-2-Mini-Uncensored` and writes:

```text
out/inkling2-mini-i8.rad
```

### 2. Prepare the calibration corpus

The corpus is JSONL, one object per line:

```json
{"prompt": "Write a Python function that retries a request with backoff."}
```

A small sample is provided at
`examples/inkling-2-mini-uncensored/corpus.jsonl`. It is only a format check. Replace it with a
representative corpus. The published reference used about 538K tokens of code, tool calls,
reasoning, web text and German plus multilingual documents.

### 3. Run calibration on the R9700 node

Copy the container and this workspace to the serving node, or run from a shared checkout. Then:

```sh
export RADIANCE_PODMAN_GPU=1
mkdir -p calib/inkling2-mini

./scripts/radiance.sh \
  --config examples/inkling-2-mini-uncensored/calib.yaml --check

./scripts/radiance.sh \
  --config examples/inkling-2-mini-uncensored/calib.yaml
```

`RADIANCE_PODMAN_GPU=1` passes `/dev/kfd`, `/dev/dri`, the render and video groups, and
`seccomp=unconfined` to the container. The calibration pass is offline: it reads the corpus
once through prefill, writes Hessians into `calib/inkling2-mini`, and exits. It does not serve
an API.

`calib.yaml` uses `tp: 1`, `max-model-len: 16384` and `max-num-batched-tokens: 4096`. Lower
either value if VRAM is tight. Keep `num-speculative-tokens: 0`.

### 4. Build the IQ4R-V4 container with DFlash2 and vision

This step can run on the conversion machine. It does not need a GPU.

```sh
./scripts/build-model.sh inkling2-mini-iq4r-v4 \
  --calib /var/tmp/ink4/calib \
  -- \
  --reuse models/prebuilt/inkling-2-mini-iq4r-v4/inkling-2-mini-iq4r-v4.rad \
  --changed examples/inkling-2-mini-uncensored/changed-tensors.txt
```

The build reuses the prebuilt base container: 6900 unchanged weights are copied and only the
20 attention output projections listed in `changed-tensors.txt` are re-quantised fresh, so no
Hessian calibration corpus is needed.

The script runs two conversions:

1. `out/inkling-2-mini-uncensored-iq4r-v4-text.rad` with the IQ4R-V4 recipe, the DFlash2 drafter and
   `--max-ctx 200000`.
2. `out/inkling-2-mini-uncensored-iq4r-v4.rad` with `--add-vision`.

### 5. Inspect and upload

```sh
./scripts/rad-info.sh out/inkling-2-mini-uncensored-iq4r-v4.rad
```

Upload under the exact original model name:

```sh
export HF_TOKEN=hf_...
./scripts/upload.sh your-hf-user/Inkling-2-Mini-Uncensored \
  out/inkling-2-mini-uncensored-iq4r-v4.rad
```

The upload script creates the repository when it does not exist and stores large files with
git-lfs. Add `--private` to create a private repository.

The reference base container is 14.43 GiB with vision and DFlash2. The uncensored build should
be similar. DFlash2 was trained on the base model, so draft acceptance on the abliterated
checkpoint may be lower even though the architecture matches.

For the two-card BF16 calibration route, use `inkling2-mini-bf16-calib`, change `calib.yaml` to
`model: out/inkling2-mini-bf16.rad` and `tp: 2`, then continue from step 3.

The full model-specific notes are in
[`examples/inkling-2-mini-uncensored/README.md`](examples/inkling-2-mini-uncensored/README.md).

## Catalog

`models/catalog.json` stores the source repository, optional drafter, recipe order, `--set`
values, tokenizer overrides and output name. Add an entry when you want a repeatable build.
`build-model.sh --list` reads the catalog directly.

| ID | Source | Recipe(s) | Notes |
| --- | --- | --- | --- |
| `swift-1.5-qwen3.8-27b-bf16-robe` | `ukisai/Swift-1.5-Qwen3.8-27b` | none | plain bf16, two cards |
| `swift-1.5-qwen3.8-27b-w4a16-autoround` | `ukisai/Swift-1.5-Qwen3.8-27b-W4A16-AutoRound` | `q38-27b-w4a16` | single card, published |
| `swift-1.5-qwen3.8-27b-iq4r-v4` | `ukisai/Swift-1.5-Qwen3.8-27b-vhead45` | `q38-27b-iq4r-v4` | IQ4R-V4, one card, R9700 build |
| `qwen3.8-27b-bf16` | `Qwen/Qwen3.8-27B` | none | plain bf16, two cards |
| `qwen3.8-27b-iq8r-rtn` | `Qwen/Qwen3.8-27B` | `q38-27b-iq8r-rtn` | data-free, DFlash2 |
| `qwen3.8-27b-iq8r-dflash` | `Qwen/Qwen3.8-27B` | `q38-27b-iq8r` | GPTQ, needs `CALIB` |
| `embeddinggemma-2-bf16` | `google/embeddinggemma-2` | none | embeddings, published |
| `qwen4-35b-a3b-bf16` | `Qwen/Qwen4-35B-A3B` | none | plain bf16 |
| `qwen4-35b-a3b-iq8r` | `Qwen/Qwen4-35B-A3B` | `qwen4-35b-a3b-iq8r` | no drafter |
| `qwen4-35b-a3b-iq8r-df2` | `Qwen/Qwen4-35B-A3B` | `qwen4-35b-a3b-df2` then `qwen4-35b-a3b-iq8r` | DFlash2 drafter |
| `qwen4-35b-a3b-w4nl64-i8` | `Qwen/Qwen4-35B-A3B` | `qwen4moe35b-w4nl64-i8-hc8m-v2` | single card, host-placed PLE table |
| `qwen4-35b-a3b-uncensored-w4nl64-i8` | `OpenUncensored/Qwen4-35B-A3B-Uncensored` | `qwen4moe35b-w4nl64-i8-hc8m-v2` | single card, repository withdrawn, superseded by the IQR-V4 build |
| `qwen4-35b-a3b-uncensored-iqr-v4` | `OpenUncensored/Qwen4-35B-A3B-Uncensored` | `qwen4-35b-a3b-iq4r-v4-df2` | single card, published, RTN-equivalent |
| `inkling2-mini-bf16-calib` | `OpenUncensored/Inkling-2-Mini-Uncensored` | `inkling2-mini-bf16` | BF16, needs 2 x 32 GB |
| `inkling2-mini-i8-calib` | `OpenUncensored/Inkling-2-Mini-Uncensored` | `examples/.../inkling2-mini-i8` | one-card calibration container |
| `inkling2-mini-iq4r-v4` | `OpenUncensored/Inkling-2-Mini-Uncensored` | `inkling2-mini-iq4r-v4` | needs `CALIB`, adds vision |
| `swift-inkling-2-mini-bf16` | `ukisai/Swift-Inkling-2-Mini` | none | plain bf16, two cards |
| `swift-inkling-2-mini-iq4r-v4` | `ukisai/Swift-Inkling-2-Mini` | `inkling2-mini-iq4r-v4` | DFlash2 and vision, published |
| `qwen-image-2.1-bf16` | `Qwen/Qwen-Image-2.1` | `qwen-image-2.1-bf16` | image pipeline |
| `qwen-image-2.1-iq8r` | `Qwen/Qwen-Image-2.1` | `qwen-image-2.1-iq8r` | image pipeline |
| `qwen-image-2.1-turbo-bf16` | `Qwen/Qwen-Image-2.1-Turbo` | `qwen-image-2.1-bf16` | turbo variant |
| `qwen-image-2.1-turbo-iq8r` | `Qwen/Qwen-Image-2.1-Turbo` | `qwen-image-2.1-iq8r` | turbo variant |

The catalog is limited to the five published families: Qwen3.8-27B (including the Swift
variants), EmbeddingGemma 2, Qwen4-35B-A3B (including the uncensored build), Inkling 2 Mini
(including the Swift variant), Qwen-Image 2.1 with its Turbo variant, and the
Qwen3.8-Flash-Next recipes. Recipes for other models were removed.
`./scripts/sync-recipes.sh` restores the full upstream set when you need a one-off
conversion outside those families, and `rad-convert.sh` takes a recipe path directly.

## Direct conversion

The wrappers mirror the documented `rad-convert` invocation. Replace `build/bin/rad-convert`
with `./scripts/rad-convert.sh`.

### Pack a checkpoint as-is in BF16

```sh
./scripts/download.sh <org/repo>
./scripts/rad-convert.sh models/hf/<org>/<repo> \
  -o out/model-bf16.rad \
  --max-ctx 4096
```

### Quantise with a recipe and bundle a drafter

```sh
./scripts/download.sh Qwen/Qwen4-35B-A3B
./scripts/download.sh RadixArk/Qwen4-35B-A3B-Dflash2

./scripts/rad-convert.sh models/hf/Qwen/Qwen4-35B-A3B \
  -o out/qwen4-35b-a3b-iq8r-df2.rad \
  --recipe qwen4-35b-a3b-df2.recipe \
  --recipe qwen4-35b-a3b-iq8r.recipe \
  --draft-model models/hf/RadixArk/Qwen4-35B-A3B-Dflash2
```

A bare `--recipe name.recipe` is resolved against `./recipes`. A path such as
`--recipe recipes/name.recipe` also works.

### Equivalent podman command

The wrapper is a small convenience around this command, including the workspace mount and
recipe path handling:

```sh
podman run --rm -it \
  --userns=keep-id \
  --workdir "$PWD" \
  -v "$PWD:$PWD" \
  --entrypoint rad-convert \
  docker.io/stilldeadcode/radiance:2.6.0 \
  "$PWD/models/hf/Qwen/Qwen4-35B-A3B" \
  -o "$PWD/out/qwen4-35b-a3b-iq8r-df2.rad" \
  --recipe /opt/radiance/share/radiance/recipes/qwen4-35b-a3b-df2.recipe \
  --recipe /opt/radiance/share/radiance/recipes/qwen4-35b-a3b-iq8r.recipe \
  --draft-model "$PWD/models/hf/RadixArk/Qwen4-35B-A3B-Dflash2"
```

## Downloading weights

### Source checkpoints

```sh
./scripts/download.sh Qwen/Qwen3.8-27B
```

Defaults:

- destination: `models/hf/<org>/<repo>`
- revision: `main`
- token: `HF_TOKEN` when set

Override the destination or revision:

```sh
./scripts/download.sh Qwen/Qwen3.8-27B /data/models/qwen3.8-27b v1.0
```

`hfget.sh` writes a `.hfget-manifest` and skips files whose sha256 already matches. It needs
only curl and jq, not Python.

### Prebuilt containers

The upstream author publishes ready-made `.rad` files at
<https://huggingface.co/StillDeadcode/models>, with about 55 models tagged `radiance`. Download
one when you do not want to convert locally:

```sh
./scripts/download.sh StillDeadcode/qwen3.8-27b-iq8r-dflash \
  models/prebuilt/qwen3.8-27b-iq8r-dflash
```

Some of those repositories are gated. Log in to Hugging Face, accept the model licence and
export a token before downloading.

The prebuilt Inkling repository is the base model, not the uncensored fine-tune.

### Gated repositories

```sh
export HF_TOKEN=hf_...
./scripts/build-model.sh qwen-image-2.1-bf16
```

The token is passed to the downloader and is not written into the workspace.

### Uploading containers

Use a write-scoped `HF_TOKEN`:

```sh
export HF_TOKEN=hf_...
./scripts/upload.sh your-hf-user/Inkling-2-Mini-Uncensored \
  out/inkling-2-mini-uncensored-iq4r-v4.rad
```

Upload a directory to the repository root:

```sh
./scripts/upload.sh your-hf-user/Inkling-2-Mini-Uncensored \
  out --private
```

The repository is created when missing. Pass `--no-create` to require an existing repository.
`--revision` chooses the branch (default `main`). `--dry-run` lists the files without touching
the Hub or needing a token. Large files are stored through git-lfs, and the token is read from
the environment, never written into the repository.

## Calibration data for GPTQ recipes

`qwen3.8-27b-iq8r.recipe` is a GPTQ recipe and expands `$CALIB` inside the recipe. Without it,
`rad-convert` cannot build the model:

```sh
./scripts/build-model.sh qwen3.8-27b-iq8r-dflash --calib /data/calib/qwen38
```

`--calib` exports `CALIB` and mounts the directory read-only when it is outside the workspace.
Use `qwen3.8-27b-iq8r-rtn` for a data-free RTN build instead.

## Recipes

The committed `recipes/` directory is pruned to the five catalog families plus
Qwen3.8-Flash-Next (the `qwen4exp-*` recipes and the Swift 1.5 variant). `sync-recipes.sh`
copies the full upstream recipe set from the Radiance development branch. Run it when you
need a recipe outside the catalog:

```sh
./scripts/sync-recipes.sh              # default branch, currently main
./scripts/sync-recipes.sh --ref main
./scripts/sync-recipes.sh --check      # exit 1 when local recipes are stale
```

The script uses a shallow bare cache in `.cache/` and fetches only `data/recipes` from the
upstream repository. The checkout in `radiance/` is optional and is not touched. A full sync
re-adds every upstream recipe, so prune again or pass the recipe path directly if you want to
keep the directory limited to the catalog families.

## Paths, mounts and the container

The whole workspace is mounted at its host path. Keep models and outputs inside the workspace,
or expose an extra directory explicitly:

```sh
RADIANCE_EXTRA_MOUNTS="/srv/models:/srv/models:ro" \
  ./scripts/rad-convert.sh /srv/models/hf/Qwen/Qwen-Image-2.1 \
  -o out/qwen-image-2.1-bf16.rad --max-ctx 4096
```

Environment variables:

| Variable | Default | Meaning |
| --- | --- | --- |
| `RADIANCE_IMAGE` | `docker.io/stilldeadcode/radiance:2.6.0` | Conversion image |
| `RADIANCE_MODELS_DIR` | `./models` | Download root |
| `RADIANCE_HF_DIR` | `./models/hf` | Source checkpoint root |
| `RADIANCE_PREBUILT_DIR` | `./models/prebuilt` | Prebuilt `.rad` root |
| `RADIANCE_OUT_DIR` | `./out` | Default output root |
| `RADIANCE_RECIPES_DIR` | `./recipes` | Synced recipe directory |
| `RADIANCE_EXTRA_MOUNTS` | empty | Extra podman `-v` specs |
| `RADIANCE_PODMAN_GPU` | `0` | Pass `/dev/kfd` and `/dev/dri` to the container |
| `HF_TOKEN` | empty | Hugging Face token for gated downloads and uploads |
| `CALIB` | empty | Calibration directory for GPTQ recipes |

If `RADIANCE_IMAGE` is not present locally, the wrapper pulls it. Set
`RADIANCE_SKIP_PULL=1` to forbid network pulls. Recipes on `main` can occasionally require a
newer image than the pinned 2.5.0. In that case use:

```sh
export RADIANCE_IMAGE=docker.io/stilldeadcode/radiance:latest
```

## NixOS notes

`nix-shell` is enough for the conversion workflow. If podman is not enabled:

```nix
virtualisation.podman.enable = true;
```

Rootless podman works without adding your user to a docker group. The container runs with
`--userns=keep-id`, so `models/` and `out/` stay writable by your normal user.

No ROCm setup is needed on this host. `rad-convert` uses the CPU here. `RADIANCE_PODMAN_GPU=1`
is for the R9700 node and optional GPU-assisted work. The serving node is a separate machine
and is not configured by this repository.

## Uncensoring with Heretic

Radiance converts and quantises; it has no forward pass, so it cannot remove refusals by itself.
That step runs on the host with [Heretic](https://github.com/Vinay-Umrethe/heretic) (AGPL-3.0),
which fits an ablation against refusal-rate and KL-divergence scores and writes a bf16
checkpoint. The checkpoint is then quantised by `rad-convert` like any other model.

Nothing is installed into the NixOS system or the user profile. `scripts/uncensor.sh` keeps a
throwaway virtual environment and all caches under `.tmp/`:

| Path | Contents |
|---|---|
| `.tmp/heretic-venv` | PyTorch, transformers and `heretic-llm` |
| `.tmp/heretic/hf` | Hugging Face cache for the source and the modified model |
| `.tmp/heretic/work` | Heretic working directory and study checkpoints |

Create the environment once, then run a model:

```sh
nix-shell
./scripts/uncensor.sh --setup
./scripts/uncensor.sh ukisai/Swift-1.5-Qwen3.8-27b
```

That last line opens Heretic's interactive menu. For an unattended run, pass the flags explicitly:

```sh
./scripts/uncensor.sh \
    --model ukisai/Swift-1.5-Qwen3.8-27b \
    --save-directory out/uncensored/swift-1.5-qwen3.8-27b \
    --model-action save \
    --export-strategy merge \
    --seed 42
```

`--save-directory` is relative to `.tmp/heretic/work`, the directory the wrapper runs Heretic in,
so the result lands at `.tmp/heretic/work/out/uncensored/...`. `--model-action save` skips the
save/upload/chat menu, `--export-strategy merge` writes a full checkpoint rather than a PEFT
adapter, and `--seed` makes the optimizer run repeatable.

The default PyTorch index is the ROCm 7.0 build, which carries `gfx1201` kernels for the RX 9070
XT and the R9700. Use `--cpu` on a machine without a supported AMD or NVIDIA card, and
`--torch-index URL` for another wheel index. Configuration lives in
`examples/heretic/uncensor.toml`; the default loads a 27B model in 4-bit with a slice offloaded
to host memory, because a 16 GB card that also drives the display cannot hold it otherwise.

Heretic exports a bf16 checkpoint, usually with a `reproduce/` folder that records the tool
version and settings. Keep that folder next to the Radiance container so the abliteration can be
audited and reproduced. Then convert:

```sh
./scripts/rad-convert.sh models/hf/<org>/<modified-model> \
    -o out/<name>.rad --recipe <recipe> --max-ctx 16384
```

## Moving the result to the serving node

```sh
export RADIANCE_RSYNC_HOST=user@host
./scripts/push-model.sh out/inkling-2-mini-uncensored-iq4r-v4.rad
sha256sum out/inkling-2-mini-uncensored-iq4r-v4.rad
```

Set `RADIANCE_RSYNC_HOST` or pass `--host`. The default remote directory is
`/var/lib/radiance-models/`; use `--dest` to override it. Add `--sudo` when the remote directory
is root-owned, and `--dry-run` to preview the transfer:

```sh
./scripts/push-model.sh --sudo --dry-run out/inkling-2-mini-uncensored-iq4r-v4.rad
```

The script accepts several files at once and resumes partial transfers. Verify the copy with
`./scripts/rad-info.sh` on the serving node, or compare hashes, before starting a model there.
Nothing in this repository starts or manages that server.

## References

- Radiance documentation: <https://radiance.stilldeadco.de/docs/>
- Upstream repository: <https://codeberg.org/StillDeadcode/radiance>
- Prebuilt models: <https://huggingface.co/StillDeadcode/models>
- Local upstream docs after cloning `radiance/`: `radiance/docs/GUIDE.md`,
  `radiance/docs/TOOLS.md`, `radiance/docs/DOCKER.md`, `radiance/docs/ARCHITECTURES.md`,
  `radiance/docs/PREPARING_YOUR_RIG.md`
- Tool usage in this workspace: `./scripts/rad-convert.sh --help`,
  `./scripts/rad-sidecar.sh --help`, `./scripts/rad-info.sh --help`,
  `./scripts/rad-tune.sh --help`

## Troubleshooting

- **`recipe '...' is missing`**: run `./scripts/sync-recipes.sh`.
- **401 or 403 while downloading**: the repository is gated. Accept its licence on Hugging
  Face and `export HF_TOKEN=...`.
- **`output already exists`**: use `--force` to replace it, or choose another `--out`.
- **`needs calibration data`**: pass `--calib DIR` for GPTQ recipes, or use the `-rtn`
  catalog entry.
- **Image pull is slow**: the image is several GB. Pull it once with
  `podman pull docker.io/stilldeadcode/radiance:2.6.0`.
- **Out of disk**: source plus output can be twice the checkpoint size. Check `df -h` before a
  large MoE build.

## Third-party code and licences

`scripts/hfget.sh` is vendored from the Radiance repository and is licensed under Apache-2.0.
See `THIRD_PARTY_NOTICES.md`. Model weights keep their own licences. Downloading or converting
a gated checkpoint does not grant redistribution rights.
