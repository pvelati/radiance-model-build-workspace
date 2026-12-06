# GOAL Report: Four Radiance Models

Build-and-publish task. Targets A and B were built with
`docker.io/stilldeadcode/radiance:2.5.0` (digest
`sha256:25cdef937223b303d6c8657c902da018179a4af2bc97e3ad2c20450027cb82d1`).
Target C was rebuilt with `docker.io/stilldeadcode/radiance:2.6.0` (digest
`sha256:b613c28243102b0f748582cd52a9bdac086789f50e0d5ff370016fd152a39c4e`),
because 2.6.0 ships the recipe written for the bf16 release of Qwen4. Target D,
added later at the user's request, reproduces the published IQR-V4 pipeline of
`StillDeadcode/qwen4-35b-a3b-iqr-v4` on the uncensored Qwen4 source, also on
2.6.0.

Scope change: the original GOAL asked for private repositories. The user then
asked for public repositories holding only models that run on one 32 GB card.
This report follows that later instruction. All three repositories are public,
and only single-card containers are published.

## Build environment

Every build in this report runs on the local workstation. No remote build host
is used.

- CPU: AMD Ryzen AI 9 HX 370, 24 threads, 30 GiB RAM.
- iGPU: Radeon 890M, `gfx1150`.
- eGPU: Radeon RX 9070 XT, 16 GB VRAM, `gfx1201` (Navi 48), attached externally.
- OS: NixOS 26.11 (Zokor), `amdgpu` kernel driver, Radiance ROCm stack.

`rad-convert` enumerates both cards as
`I device: AQL backend, 2 device(s) [0:gfx1201 1:gfx1150]`. Device 0 is the
RX 9070 XT, so `--gpus 0` selects it. `libr4d` ships `gfx1201` kernels, which is
why the IQ4R-V4 `w8a8` recipes build here at device speed. `libhalo` and
`libr3d` carry only `gfx1151` / `gfx11` code objects and decline `gfx1201`; that
warning is expected and does not change the output.

The 16 GB card is a build accelerator, not a serving target. The published
containers are sized for one 32 GB card, because a 27B or 35B container does not
fit 16 GB.

## Summary table

| Target | Source revision | Radiance build | Runtime validation | Single-R9700 status | HF repository | Visibility | Status |
|---|---|---|---|---|---|---|---|
| A, Swift 1.5 Qwen3.8 27B Uncensored IQ4R-V4 | `0c7d5ed449852ba62df1365e38513c9d18498b28` (Swift 1.5 27B, vhead45 split) | None. The uncensoring step cannot run on the available hardware | Not applicable | Blocked: the 27.8B checkpoint does not fit one 16 GB card in 4-bit, and Heretic rejects a CPU or multi-device load | `pvelati/Swift-1.5-Qwen3.8-27b-Uncensored-IQ4R-V4` | public | BLOCKED |
| B, Swift Inkling 2 Mini | `b4c962b25540c023f77ff688919ffd2e454fb62a` | `out/swift-inkling-2-mini-uncensored-iq4r-v4-vision.rad`, IQ4R-V4 with DFlash2 and vision, 14.43 GiB | VALIDATED (rad-info 14.43 GiB, 7250 weights, 185 metadata keys, SHA-256 `c865c107...`); no live serving run | 14.43 GiB container, one card at `tp: 1`; bf16 is 48.57 GiB and needs two cards | `pvelati/Swift-Inkling-2-Mini-Uncensored-IQ4R-V4` | public | PUBLISHED_PUBLIC |
| C, Qwen4 35B-A3B Uncensored W4NL64-I8 | `0b86787a3396095bc19ab2746ac58040ee53cc01` | `out/qwen4-35b-a3b-uncensored-w4nl64-i8-v2.rad`, w4nl64 v2 recipe on 2.6.0, 39.24 GiB, 22,149 weights | VALIDATED (rad-info 39.24 GiB, 184 metadata keys, 248077 tokens, chat template 11895 bytes, SHA-256 `8dd7cb27...`); no live serving run | One 262k sequence is about 25 GiB and fits; 4 x 262k may exceed 32 GB; PLE table host-placed | `pvelati/Qwen4-35B-A3B-Uncensored-W4NL64-I8` | public | PUBLISHED_PUBLIC |
| D, Qwen4 35B-A3B Uncensored IQR-V4 with DFlash2 | `0b86787a3396095bc19ab2746ac58040ee53cc01` | `out/qwen4-35b-a3b-uncensored-iqr-v4.rad`, 84-rule IQ4R-V4 recipe with the RadixArk DFlash2 drafter and the bf16 vision tower, 40.52 GiB, 21,685 weights | VALIDATED (rad-info 40.52 GiB, 239 metadata keys, 248077 tokens, `qwen4exp`, SHA-256 `eeb812be...`); no live serving run | One 262144-token sequence with the PLE table on disk leaves about 21.5 GiB of weights in VRAM; the container declares 262144 context, not 1M | `pvelati/Qwen4-35B-A3B-Uncensored-IQR-V4` | public | PUBLISHED_PUBLIC |

## Target A, Swift 1.5 Qwen3.8 27B, Uncensored IQ4R-V4 (BLOCKED)

- **Source:** `ukisai/Swift-1.5-Qwen3.8-27b`, revision
  `0c7d5ed449852ba62df1365e38513c9d18498b28`. The checkpoint is 27.78B
  parameters, 55.56 GB bf16, 1199 tensors, and it is multimodal
  (`Qwen3_5ForConditionalGeneration` with a vision tower).
- **Why it is not published as uncensored:** the plan was to abliterate the
  checkpoint with Heretic and then quantise it with
  `recipes/q38-27b-iq4r-v4.recipe`. The abliteration cannot be run here. The
  uncensored uploads that exist on the Hub were rejected, because they are
  third-party uploads with no reproducible provenance, so publishing one would
  mean trusting an artifact this project did not build.
- **Blocker, host memory (fixed):** transformers 5.18 keeps every safetensors
  shard mmap resident while it quantises on the fly, so host RSS grew to the
  full 55 GB and the kernel OOM-killed the load at 39%. Patching the loader to
  use the `pread` backend for on-the-fly quantisation fixed this: the same load
  then needs only 1.3 to 3.8 GB of host RAM.
- **Blocker, VRAM (not fixed):** with bitsandbytes the language stack needs
  about 12.3 GiB of packed weights, and `lm_head` must be quantised too
  (`llm_int8_skip_modules=[]`), because leaving it in bf16 costs 2.37 GiB and
  overflows the card by 1.2 to 1.5 GiB (`HIP out of memory. Tried to allocate
  2.37 GiB ... 14.09 GiB allocated, 1.25 GiB free`). Heretic also requires
  every parameter to be resident, so a CPU entry in the device map is rejected.
  Splitting the model across the RX 9070 XT and the 890M fails during load with
  `Expected all tensors to be on the same device, but found at least two
  devices, cuda:0 and cuda:1`, for every split that was tried (vision tower,
  embedding, head, and the last two to eight decoder layers on the iGPU).
- **What was verified:** an explicit split map loads in a bare transformers
  probe (`cuda_alloc` 10.26 GiB on the 9070 XT, no meta parameters), and a
  CPU-only run does generate at 5 to 6 tokens per second. Neither path is
  usable for Heretic: the split fails inside its loader, and the CPU path is
  rejected because the weights are not resident on a device Heretic accepts.
  Logs: `out/a-probe.log`, `out/a-heretic2.log` to `out/a-heretic6.log`.
- **Consequence:** the repository
  `pvelati/Swift-1.5-Qwen3.8-27b-Uncensored-IQ4R-V4` stays public but holds no
  uncensored container. Its card was corrected to say that the name is
  aspirational, that the only artifact is the earlier W4A16 release of the
  unmodified source, and that the model is reasoning-efficient and low
  over-refusal rather than uncensored.
- **To unblock:** a 24 GB or 32 GB card, or a single-device 4-bit path with the
  head included, would let the same Heretic configuration run unchanged.
  Nothing here needs a remote build host other than the memory.

## Target B, Swift Inkling 2 Mini, Uncensored IQ4R-V4 (Apache-2.0)

- **Source:** `ukisai/Swift-Inkling-2-Mini`, revision
  `b4c962b25540c023f77ff688919ffd2e454fb62a`, plus the
  `OpenUncensored/Inkling-2-Mini-Uncensored-LoRA` abliteration adapter, revision
  `b328f8112173024d0f097aba1ea09e5f475ca7f9`, merged into the checkpoint before
  conversion. The adapter is rank 2, alpha 2, applied to
  `model.llm.layers.{4..23}.attn.wo_ud` with scale 4.0 on layers 4, 5 and 18 to
  23 and 2.5 on the loop core 6 to 17. It subtracts a refusal direction from
  the attention output projection and leaves experts, vision and speculator
  untouched. The merge log is `out/merge-b-lora2.log`; all 20 layers changed,
  maximum absolute delta about 0.07. The adapter author measured 0 of 32
  refusals on the base Inkling model, not on this Swift derivative, so the
  card states the base result and claims nothing more.
- **Drafter:** `incoai/Inkling-2-Mini-DFlash2`, revision
  `4f9088ea66c21f2b99ed657d1941c306b03e84d2`, the same DFlash2 drafter as the
  reference `pvelati/Inkling-2-Mini-Uncensored-IQ4R-V4` repository. The
  container declares `max_spec 7`, the only depth this drafter serves.
- **Build:** `out/swift-inkling-2-mini-uncensored-iq4r-v4.rad` with
  `recipes/inkling2-mini-iq4r-v4.recipe`,
  `CALIB=calib/inkling2-mini --draft-model
  models/hf/incoai/Inkling-2-Mini-DFlash2 --max-ctx 200000 --gpus 0`, run on
  the local RX 9070 XT from the LoRA-merged checkpoint
  `models/hf/ukisai/Swift-Inkling-2-Mini-Uncensored`. Pinned 2.5.0 aborts a build that reports missing calibration
  (`a table changed after seal()`), and it refuses the int8 calibration
  container for this architecture, so the build used identity Hessians
  (`RADGRAM2` identity in `calib/inkling2-mini`). `rtn_missing` is then 0 and
  the result is round-to-nearest equivalent.
- **Plan:** 6920 weights, 6321 quantised by the recipe and 599 kept as the
  checkpoint holds them, about 13.81 GiB for the text trunk and drafter.
- **Vision:** a separate `--add-vision` pass adds the 23-block bf16 tower. The
  main pass leaves out the 422 `model.visual.*` tensors by design.
- **Result:** `out/swift-inkling-2-mini-uncensored-iq4r-v4-vision.rad`,
  15,496,360,448 bytes, SHA-256
  `c865c107c20d3fc374b9ad30fe2531ed706e5a311872e331539137e7e3a5dcf7`,
  `rad-info` 14.43 GiB, 7250 weights, 185 metadata keys, 24 layers, hidden 2304,
  24 heads and 8 KV heads, head_dim 128, 200058 tokens, 424413 merges, chat
  template 6867 bytes.
- **Profile:** IQ4R-V4, one card at `tp: 1`, about 15 GiB with vision. The text
  trunk is a looped mixture-of-experts model with 24 layers whose middle 12
  layers run three times per token; 128 routed experts with top-8 routing.
- **Alternative:** the bf16 build `out/swift-inkling-2-mini.rad` is 48.57 GiB
  (6844 weights, 148 metadata keys, chat template 6867 bytes, SHA-256
  `ff9692ed3fe2cd5eee20c940ff61778c08cb6944da3ce99e49b9c073edfbd118`) and needs
  two cards, so it is not published.
- **Behavior:** reasoning-efficient derivative of
  `thinkingmachines/Inkling-2-Mini`, 58.6% fewer thinking tokens with under 1%
  loss. Benchmarks: GPQA-Diamond 86.67 to 85.45, MMLU-Pro 83.19 to 82.41,
  C-Eval 82.15 to 84.40, IFBench 76.07 to 73.73, AIME 2024-2026 99.33 to 97.11,
  HMMT Nov2025 66.67 to 64.67. The source is not formally labeled uncensored;
  the accurate descriptor is low over-refusal.
- **Upload state:** repository renamed from
  `pvelati/Swift-Inkling-2-Mini-Low-Overrefusal-Radiance-2.5.0` to
  `pvelati/Swift-Inkling-2-Mini-Uncensored-IQ4R-V4`. The `.rad` is committed as
  `inkling-2-mini-uncensored-iq4r-v4.rad`, 15,496,360,448 bytes, commit
  `972fdbd7`; README `1635db9f`; manifest `d482491f`; NOTICE `5db9c0a1`. The
  repository holds the single-card container plus the model card, manifest,
  licence and notice. The commit replaces the earlier 15,496,360,448-byte
  container built from the unmerged source.

## Target C, Qwen4 35B-A3B Uncensored W4NL64-I8 (Apache-2.0)

- **Source:** `OpenUncensored/Qwen4-35B-A3B-Uncensored`, revision
  `0b86787a3396095bc19ab2746ac58040ee53cc01`, a directional-ablation fine-tune
  of `Qwen/Qwen4-35B-A3B` (revision
  `849378c8db0d4537b7c6731738147378729d8920`). 78 tensors in layers 8 to 33
  are changed; every other tensor is byte-identical to the base.
- **Build:** `out/qwen4-35b-a3b-uncensored-w4nl64-i8-v2.rad` with
  `recipes/qwen4moe35b-w4nl64-i8-hc8m-v2.recipe` on Radiance 2.6.0,
  `--cpu --max-spec 3 --kernels libr4d:libavx:libref --max-ctx 4096
  --max-tok 128`. The build wrote 22,149 weights in about 45 minutes and
  finished at 39.15 GiB of weights, a 39.24 GiB container
  (42,136,600,576 bytes), 184 metadata keys, 248077 tokens, 247587 merges, a
  11895-byte chat template, 40 layers, 16 query heads and 2 KV heads, 256
  experts with top-8 routing plus one shared expert, and one MTP layer.
- **Plan:** 22,149 logical weights, 21,351 quantised by the recipe and 798 kept
  as the checkpoint holds them, 39.15 GiB of weights.
- **Why 2.6.0:** the 2.5.0 build used
  `qwen4moe35b-w4nl64-i8-hc8m.recipe`, which is written for the FP8 release and
  fixes the PLE table scale at 1.99317932128906e-4. The v2 recipe in 2.6.0 is
  written for the bf16 release and uses 8.72802734375e-3, about 44 times
  larger. The 2.5.0 container may therefore have carried a mis-scaled PLE
  table; the 2.6.0 build replaces it.
- **Calibrated route:** `radiance/docs/QWEN4-35B.md` documents an IQR-V4 path
  driven by `scripts/qwen4_35b_calibrate.py`. It is blocked here:
  the script loads the full 106 GB bf16 checkpoint into host RAM before writing
  Hessians, and this workstation has 30 GiB with no remote build host allowed.
  The data-free v2 path is the achievable one.
- **Encodings:** routed experts use the w4nl codebook in 64-column groups with
  an E4M3 scale plus an f32 second scale, Hadamard rotated 128 wide; trunk
  linears are rotated int8 in 128-column groups; hyper-connection mixing and MTP
  fc matrices are E4M3; the head is int8; the PLE n-gram table is E4M3 with a
  fixed bf16 scale of 8.72802734375e-3.
- **Single-card plan:** the 39.23 GiB container keeps the 19.07 GiB PLE n-gram
  table on the host with `ngram-placement: disk` (or `ram`), leaving about
  20.2 GiB of weights in VRAM at `tp: 1`. One 262k-token sequence is about
  25 GiB and fits. Four concurrent 262k sequences are 32 to 34 GiB and may
  exceed 32 GB. The card offers one 262k sequence at `max-num-seqs: 1` and four
  131k sequences at `max-num-seqs: 4`, and labels both as plan-based.
- **Why not IQ8R or IQR-V4:** both fail at declare time in this environment.
  IQR-V4 reports `4 op form(s) no kernel in loaded libraries` (gemm_nt_q N=12288
  K=2048 group=128 dtype=i8a8h M=16/64/127/8192 on device). IQ8R-rtn reports
  `mtp.draft_head.weight wanted in two stored forms: r4d.w2a8.frag.g128 by
  gemm_nt_q_w2a8_halo vs (as it is) by gemm_nt_q_w2a8_tiled`, with 116 device
  and 254 host band(s) resolved to nothing. The data-free w4nl64 pass avoids
  both failures.
- **References:** `StillDeadcode/qwen4-35b-a3b-iq8r-rtn` is a two-card IQ8R
  reference; `StillDeadcode/qwen3.8-27b-iqr-v4` is the single-card IQR-V4
  reference.
- **Upload state:** the repository is
  `pvelati/Qwen4-35B-A3B-Uncensored-W4NL64-I8` (public). The base-model `.rad`
  was deleted. The uncensored `.rad` is committed (`af3d837c`,
  42,136,600,576 bytes), with README `d7181dc3` and manifest `1840279d`. The
  repository tree shows the container at its full size.

## Target D, Qwen4 35B-A3B Uncensored IQR-V4 with DFlash2 (Apache-2.0)

- **Request:** the user asked for the reference
  `StillDeadcode/qwen4-35b-a3b-iqr-v4` container, but uncensored, published as
  a new repository without replacing anything already on the Hub. This artifact
  is target D and leaves A, B and C untouched.
- **Source:** `OpenUncensored/Qwen4-35B-A3B-Uncensored`, revision
  `0b86787a3396095bc19ab2746ac58040ee53cc01`, the same bf16 release used for
  target C. It applies directional ablation to 78 tensors in layers 8 to 33.
- **Recipe:** `recipes/qwen4-35b-a3b-iq4r-v4-df2.recipe`, taken unchanged from
  the reference repository (84 rules). It rotates QSA, attention, SSM and
  delta-net projections and stores them as an int4 trellis with a f32 row scale
  and a bf16 block scale, keeps the hyper-connection mixers and the PLE key and
  value projections in bf16, stores routed experts as `fp4_e2m1` in 32-wide
  groups with `e8m0` scales, keeps the head int8 with a 2-bit draft part, and
  fixes the PLE n-gram scale at `0.005126953125`.
- **Drafter and vision:** `RadixArk/Qwen4-35B-A3B-Dflash2`, revision
  `cb9d9b21871526620506c9a6fb4d3f5ffff1bdc7`, embedded at MXFP4 with a 2-bit
  draft head. The checkpoint MTP head is not used, so the 31 `mtp.*` tensors
  are left out. The 333-tensor bf16 vision tower is included.
- **Calibration, and why the result is RTN-equivalent:** the reference recipe
  expects a 12.32M-token BF16 Hessian corpus. Producing it needs the 106 GB
  BF16 checkpoint resident in host memory, and this machine has 30 GiB, with no
  remote build host allowed. The build therefore used identity Hessians in
  `calib/qwen4-identity` (320 `RADGRAM2` files, 8 stems by 40 layers, 8.2 GB).
  Identity grams degenerate under the Hadamard rotation, and the quantiser says
  so: `N-1 of N columns ... were never exercised by the calibration corpus` and
  `the Hessian ... is not positive definite even damped; rounding it to
  nearest`. Attention, SSM and delta-net projections therefore fell back to
  round-to-nearest. The encodings, group sizes and kept tensors match the
  reference, but the published reference quality (KL mean 0.02164, top-1
  95.12%) is not reproduced and is not claimed.
- **Context:** the container declares 262144 tokens. Declaring 1M is refused by
  the QSA score plane check, which keeps `max_ctx/4` rows of scores under
  512 MiB (`the QSA score plane would be ... MiB. Lower either.`). The
  checkpoint still carries `n_ctx_train 1048576`.
- **Build:** `CALIB=$PWD/calib/qwen4-identity RADIANCE_PODMAN_GPU=1
  ./scripts/rad-convert.sh models/hf/OpenUncensored/Qwen4-35B-A3B-Uncensored
  -o out/qwen4-35b-a3b-uncensored-iqr-v4.rad --recipe
  recipes/qwen4-35b-a3b-iq4r-v4-df2.recipe --draft-model
  models/hf/RadixArk/Qwen4-35B-A3B-Dflash2 --kv-cache-dtype i8 --max-spec 3
  --max-ctx 262144 --max-tok 2048 --gpus 0 --no-resume`, run on the local RX
  9070 XT, about 78 minutes.
- **Plan and result:** 21,685 logical weights, 20,694 quantised by the recipe
  and 991 kept. Output `out/qwen4-35b-a3b-uncensored-iqr-v4.rad`,
  43,512,446,976 bytes (40.52 GiB), SHA-256
  `eeb812be032ff9ea896ac4fe860f0fc21f0e6211e03ba0388e1179380f54bea1`,
  `rad-info` 239 metadata keys, architecture `qwen4exp`, 248077 tokens, 40
  layers, 256 experts with top-8 plus one shared.
- **Quantisation error:** QSA, attention, SSM and delta-net rules mean about
  `6.2e-03` to `6.3e-03` per weight, routed expert rules about `6.8e-02`,
  drafter rules about `1.2e-01`, worst `dflash.draft_head.weight` `4.3e-01`.
- **Upload state:** `pvelati/Qwen4-35B-A3B-Uncensored-IQR-V4` (public). Verified
  tree: `.gitattributes` 1591, `LICENSE` 11544, `README.md` 6772,
  `manifest.json` 4962, `qwen4-35b-a3b-uncensored-iqr-v4.rad` 43,512,446,976
  bytes, the same size as the local file. Commits: README `878f3838`,
  manifest `6a0c4e06`, license `d67182be`, container `da4c4e9a`. The build files
  are committed in the workspace at `a2b81f4`.
- **Single-card plan:** `tp: 1`, `max-model-len: 262144`,
  `kv-cache-dtype: i8`, `ngram-placement: disk`, `checkpoint-slots: 32`,
  `num-speculative-tokens: 3`. The 19 GiB PLE table stays on the host, leaving
  about 21.5 GiB of weights in VRAM. Peak VRAM was not measured.

## Blockers and limits

- No live serving run was performed on the R9700 in this workspace. Single-card
  status rests on the container size and the serving plan, not on a measured
  VRAM profile. The cards and this report say so.
- The earlier private storage limit that blocked large uploads no longer
  applies, because the repositories are public.
- The Target B IQ4R-V4 conversion used identity Hessians, so it is
  round-to-nearest equivalent. Pinned 2.5.0 refuses the int8 calibration
  container for this architecture, so a calibrated build needs an older image.
- Target B includes the 23-block bf16 vision tower; it was added in the
  separate `--add-vision` pass after the text build.
- Exact peak VRAM for Target C with the PLE table on disk was not measured.

## Local artifacts

- `out/swift-1.5-qwen3.8-27b-w4a16.rad` (Target A, replaced on the Hub by the IQ4R-V4 build)
- `out/swift-1.5-qwen3.8-27b-iq4r-v4.rad` (Target A, in progress)
- `out/parked/qwen3.8-27b-iq4r-l-v4.rad` (the base model previously served on the node, kept locally)
- `out/swift-inkling-2-mini.rad` (Target B, bf16, two cards, not published)
- `out/swift-inkling-2-mini-uncensored-iq4r-v4.rad` (Target B, text trunk with
  drafter) and `out/swift-inkling-2-mini-uncensored-iq4r-v4-vision.rad` (the
  published vision build)
- `out/qwen4-35b-a3b-bf16.rad` (base Qwen4, bf16, not published)
- `out/qwen4-35b-a3b-w4nl64-i8.rad` (base Qwen4, W4NL64-I8, built and
  validated, not published)
- `out/qwen4-35b-a3b-uncensored-w4nl64-i8-v2.rad` (Target C, uncensored
  W4NL64-I8 on 2.6.0, published as `qwen4-35b-a3b-uncensored-w4nl64-i8.rad`)
- `out/swift-1.5-qwen3.8-27b-bf16-robe.rad` (Target A, bf16, two cards, not
  published)
- `out/qwen4-35b-a3b-uncensored-iqr-v4.rad` (Target D, uncensored IQR-V4 with
  DFlash2, published)

## Repository URLs

- https://huggingface.co/pvelati/Swift-1.5-Qwen3.8-27b-Uncensored-IQ4R-V4 (public)
- https://huggingface.co/pvelati/Swift-Inkling-2-Mini-Uncensored-IQ4R-V4 (public)
- https://huggingface.co/pvelati/Qwen4-35B-A3B-Uncensored-W4NL64-I8 (public)
- https://huggingface.co/pvelati/Qwen4-35B-A3B-Uncensored-IQR-V4 (public)
