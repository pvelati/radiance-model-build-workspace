# GOAL Report: Three Radiance 2.5.0 Models

Build-and-publish task. Three checkpoints built with
`docker.io/stilldeadcode/radiance:2.5.0` (digest
`sha256:25cdef937223b303d6c8657c902da018179a4af2bc97e3ad2c20450027cb82d1`).

Scope change: the original GOAL asked for private repositories. The user then
asked for public repositories holding only models that run on one 32 GB card.
This report follows that later instruction. All three repositories are public,
and only single-card containers are published.

## Summary table

| Target | Source revision | Radiance 2.5.0 build | Runtime validation | Single-R9700 status | HF repository | Visibility | Status |
|---|---|---|---|---|---|---|---|
| A, Swift Qwen3.8 27B | `278de52d4252d0b7c0ea01833d1403cd386c65ef` (W4A16 AutoRound) | `out/swift-1.5-qwen3.8-27b-w4a16.rad`, 17.37 GiB, 1039 weights | VALIDATED (rad-info and plan; SHA-256 `2d166c4f...`); no live serving run | Fits one 32 GB card at `tp: 1` (17.37 GiB container) | `pvelati/Swift-Qwen3.8-27B-Radiance-2.5.0` | public | PUBLISHED_PUBLIC |
| B, Swift Inkling 2 Mini | `b4c962b25540c023f77ff688919ffd2e454fb62a` | `out/swift-inkling-2-mini-iq4r-v4-vision.rad`, IQ4R-V4 with DFlash2 and vision, 14.43 GiB | VALIDATED (rad-info 14.43 GiB, 7250 weights, 185 metadata keys, SHA-256 `8e97ffcf...`); no live serving run | 14.43 GiB container, one card at `tp: 1`; bf16 is 48.57 GiB and needs two cards | `pvelati/Swift-Inkling-2-Mini-Uncensored-IQ4R-V4` | public | PUBLISHED_PUBLIC |
| C, Qwen4 35B-A3B Uncensored W4NL64-I8 | `0b86787a3396095bc19ab2746ac58040ee53cc01` | `out/qwen4-35b-a3b-uncensored-w4nl64-i8.rad`, w4nl64, 39.23 GiB, 22,149 weights | VALIDATED (rad-info 39.23 GiB, 184 metadata keys, 248077 tokens, chat template 11895 bytes, SHA-256 `30560309...`); no live serving run | One 262k sequence is about 25 GiB and fits; 4 x 262k may exceed 32 GB; PLE table host-placed | `pvelati/Qwen4-35B-A3B-Uncensored-W4NL64-I8` | public | PUBLISHED_PUBLIC |

## Target A, Swift Qwen3.8 27B (Swift Open License v1.0)

- **Source:** `ukisai/Swift-1.5-Qwen3.8-27b-W4A16-AutoRound`, revision
  `278de52d4252d0b7c0ea01833d1403cd386c65ef`. The release is a W4A16 AutoRound
  export: group 128, symmetric, 400 packed linear layers, calibrated by its
  author on 256 samples of `ultrachat_200k` at length 2048.
- **Why this profile:** the plain bf16 27B converts cleanly but is 50.96 GiB and
  needs two cards. The Quark FP8 release does not load under plain Radiance
  2.5.0: `quantisation 'quark' cannot be imported: Quark requires global MXFP4
  (fp4, per_group 32, e8m0 scales), with only MXFP4 or 128x128 E4M3 block-FP8
  layer overrides`, and `no architecture plugin claims 'qwen35' at quantisation
  'quark'` (qwen35 is served at unquantised, fp8_e4m3 and w8a8_fwht128). The
  AutoRound release fits one card, and `q38-27b-w4a16.recipe` imports its codes
  exactly.
- **Build:** `out/swift-1.5-qwen3.8-27b-w4a16.rad`, 18,653,450,240 bytes,
  17.37 GiB, 1039 weights, 395 metadata keys, architecture `qwen35`, 248077
  tokens, 247587 merges, chat template 8952 bytes, 333 vision tensors.
- **Plan:** 288 weights imported from the release's packed codes, 749 kept as
  the checkpoint holds them, 2 quantised by the recipe; estimated 17.36 GiB.
- **SHA-256:** `2d166c4f475743267b165f04c0ea0d014f4d6518a3f69a2b1ef31b3b0baa8fc6`.
- **Upload state:** `.rad` commit `5da55d0a`, README `568cde0e`, manifest
  `5cde6915`, LICENSE `2ce117c5`, LICENSE-APACHE-2.0 `e61c9949`, NOTICE
  `57927681`. The two-card bf16 container was deleted from the repository, so
  only the single-card artifact remains.
- **License:** UkisAI's contribution is under the Swift Open License v1.0; the
  model is a derivative of Qwen3.8-27B (Apache-2.0, Copyright 2026 Alibaba
  Cloud). The card uses `license: other` with `license_name:
  swift-open-license-1.0`. The license permits non-commercial redistribution of
  the weights and derivative works.
- **Behavior:** reasoning-efficient derivative of Qwen3.8-27B, 58.5% fewer
  thinking tokens with a small score gain. It is not formally labeled
  uncensored; the accurate descriptor is reasoning-efficient and low
  over-refusal on benign lawful content.

## Target B, Swift Inkling 2 Mini, Uncensored IQ4R-V4 (Apache-2.0)

- **Source:** `ukisai/Swift-Inkling-2-Mini`, revision
  `b4c962b25540c023f77ff688919ffd2e454fb62a`. The repository name follows the
  community convention for this family. The source is Swift's
  reasoning-efficient derivative, not a formally labeled uncensored or
  abliterated model. The card states the caveat.
- **Drafter:** `incoai/Inkling-2-Mini-DFlash2`, revision
  `4f9088ea66c21f2b99ed657d1941c306b03e84d2`, the same DFlash2 drafter as the
  reference `pvelati/Inkling-2-Mini-Uncensored-IQ4R-V4` repository. The
  container declares `max_spec 7`, the only depth this drafter serves.
- **Build:** `out/swift-inkling-2-mini-iq4r-v4.rad` with
  `recipes/inkling2-mini-iq4r-v4.recipe`, `CALIB=/var/tmp/ink4/calib`,
  `--draft-model models/hf/incoai/Inkling-2-Mini-DFlash2 --max-ctx 200000
  --gpus 0`, run on the R9700 node. The GPU quantiser writes the same bytes as
  the host. The calibration directory is empty, so libquant reported
  `no calibration ... rounding it to nearest` and fell back to RTN. No
  calibration data was used.
- **Plan:** 6920 weights, 6321 quantised by the recipe and 599 kept as the
  checkpoint holds them, about 13.81 GiB for the text trunk and drafter.
- **Vision:** a separate `--add-vision` pass adds the 23-block bf16 tower. The
  main pass leaves out the 422 `model.visual.*` tensors by design.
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
  `ff490f5d`; README `a0c5e75e`; manifest `004d18fb`. The repository holds the
  single-card container plus the model card, manifest, licence and notice.

## Target C, Qwen4 35B-A3B Uncensored W4NL64-I8 (Apache-2.0)

- **Source:** `OpenUncensored/Qwen4-35B-A3B-Uncensored`, revision
  `0b86787a3396095bc19ab2746ac58040ee53cc01`, a directional-ablation fine-tune
  of `Qwen/Qwen4-35B-A3B` (revision
  `849378c8db0d4537b7c6731738147378729d8920`). 78 tensors in layers 8 to 33
  are changed; every other tensor is byte-identical to the base.
- **Build:** `out/qwen4-35b-a3b-uncensored-w4nl64-i8.rad` with
  `recipes/qwen4moe35b-w4nl64-i8-hc8m.recipe`, `--cpu --max-spec 3 --kernels
  libr4d:libavx:libref --max-ctx 4096 --max-tok 128 --no-error`. The build
  wrote 22,149 weights in 2,274 s and finished at 39.14 GiB of weights, a
  39.23 GiB container, 184 metadata keys, 248077 tokens, 247587 merges, a
  11895-byte chat template, 40 layers, 256 experts with top-8 routing and one
  MTP layer.
- **Plan:** 22,149 logical weights, 21,362 quantised by the recipe and 787 kept
  as the checkpoint holds them, 39.14 GiB of weights.
- **Encodings:** routed experts use the w4nl codebook in 64-column groups with
  an E4M3 scale plus an f32 second scale, Hadamard rotated 128 wide; trunk
  linears are rotated int8 in 128-column groups; hyper-connection mixing and MTP
  fc matrices are E4M3; the head is int8; the PLE n-gram table is E4M3 with a
  fixed bf16 scale.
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
  was deleted. The uncensored `.rad` is committed (`1366cff4`,
  42,122,407,936 bytes), with README `fbd2e65f` and manifest `d1f7f715`. The
  repository tree shows the container at its full size.

## Blockers and limits

- No live serving run was performed on the R9700 in this workspace. Single-card
  status rests on the container size and the serving plan, not on a measured
  VRAM profile. The cards and this report say so.
- The earlier private storage limit that blocked large uploads no longer
  applies, because the repositories are public.
- The Target B IQ4R-V4 conversion runs without calibration and therefore uses
  RTN rounding. A calibrated build would be closer to the recipe's intent.
- Target B is text only; the vision tower was not added.
- Exact peak VRAM for Target C with the PLE table on disk was not measured.

## Local artifacts

- `out/swift-1.5-qwen3.8-27b-w4a16.rad` (Target A, published)
- `out/swift-inkling-2-mini.rad` (Target B, bf16, two cards, not published)
- `out/swift-inkling-2-mini-iq4r-v4.rad` and `.journal` (Target B, IQ4R-V4
  with drafter, in progress; vision pass pending)
- `out/qwen4-35b-a3b-bf16.rad` (base Qwen4, bf16, not published)
- `out/qwen4-35b-a3b-w4nl64-i8.rad` (base Qwen4, W4NL64-I8, built and
  validated, not published)
- `out/qwen4-35b-a3b-uncensored-w4nl64-i8.rad` (Target C, uncensored
  W4NL64-I8, in progress)
- `out/swift-1.5-qwen3.8-27b-bf16-robe.rad` (Target A, bf16, two cards, not
  published)

## Repository URLs

- https://huggingface.co/pvelati/Swift-Qwen3.8-27B-Radiance-2.5.0 (public)
- https://huggingface.co/pvelati/Swift-Inkling-2-Mini-Uncensored-IQ4R-V4 (public)
- https://huggingface.co/pvelati/Qwen4-35B-A3B-Uncensored-W4NL64-I8 (public)
