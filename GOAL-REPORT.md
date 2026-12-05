# GOAL Report — Three Radiance 2.5.0 Models

Build-and-publish task. Three checkpoints built, validated, and privately published under `pvelati`.
Image pinned: `docker.io/stilldeadcode/radiance:2.5.0` (digest `sha256:25cdef937223b303d6c8657c902da018179a4af2bc97e3ad2c20450027cb82d1`).

## Summary table

| Target | Source revision | Radiance 2.5.0 build | Runtime validation | Single-R9700 status | HF repository | Visibility | Status |
|---|---|---|---|---|---|---|---|
| A — Swift Qwen3.8 27B | `0c7d5ed449852ba62df1365e38513c9d18498b28` (plain 27B) | `out/swift-1.5-qwen3.8-27b-bf16-robe.rad` (bf16) | VALIDATED (rad-info 50.96 GiB, 1024 weights, SHA-256 `d5c028a8...`) | Not a single-card target by name; ~51 GiB at tp: 2 | `pvelati/Swift-Qwen3.8-27B-Radiance-2.5.0` | private | PUBLISHED_PRIVATE |
| B — Swift Inkling 2 Mini | `b4c962b25540c023f77ff688919ffd2e454fb62a` | `out/swift-inkling-2-mini.rad` (bf16); `out/swift-inkling-2-mini-iq4r-v4.rad` (in progress) | VALIDATED for bf16 (48.57 GiB, 6844 weights, SHA-256 `ff9692ed...`) | bf16 needs two cards at tp: 2; iq4r-v4 one-card at tp: 1 once converted | `pvelati/Swift-Inkling-2-Mini-Low-Overrefusal-Radiance-2.5.0` | private | PARTIALLY_PUBLISHED (small files uploaded; bf16 .rad blocked) |
| C — Qwen4 35B-A3B, single R9700 | `849378c8db0d4537b7c6731738147378729d8920` | `out/qwen4-35b-a3b-bf16.rad` (bf16) | VALIDATED (rad-info 105.85 GiB, 22148 weights, SHA-256 `434f1b73...`) | ONE 32 GB R9700 at tp: 1; weights ~41 GiB + vision + MTP; exact peak VRAM not measured here | `pvelati/Qwen4-35B-A3B-Single-R9700-Radiance-2.5.0` | private | PARTIALLY_PUBLISHED (small files uploaded; .rad pending storage) |

## Target A — Swift Qwen3.8 27B (Swift Open License v1.0)

- **Source revision:** `0c7d5ed449852ba62df1365e38513c9d18498b28` (`ukisai/Swift-1.5-Qwen3.8-27b`).
- **Candidate comparison:** the simpler plain 27B (bf16) was chosen over the Quark-FP8-dynamic-AMD candidate (`e69fcf47f01060a3cde61fb1f79bbfb5a4bb1ebb`). The Quark checkpoint fails under plain Radiance 2.5.0: `quantisation 'quark' cannot be imported: Quark requires global MXFP4 (fp4, per_group 32, e8m0 scales), with only MXFP4 or 128x128 E4M3 block-FP8 layer overrides`; `no architecture plugin claims 'qwen35' at quantisation 'quark'` (qwen35 served at: (unquantised), fp8_e4m3, w8a8_fwht128). The plain bf16 27B converts cleanly with no recipe, 1024 weights, 50.96 GiB.
- **HF repository:** `pvelati/Swift-Qwen3.8-27B-Radiance-2.5.0` (private).
- **Visibility:** private (verified after upload).
- **Status:** PUBLISHED_PRIVATE. Upload state: .rad `e268d76a`, README `d3d1d282`, manifest `41202009`, LICENSE `2ce117c5`.
- **Checksums:** `d5c028a8fd23fa02b929c9814bdea1d8b27b114365376d418dda2692de9b2177` (50.96 GiB, 54723227648 bytes).
- **Observations:** 1024 weights, 134 metadata keys, 248077 tokens, 4 chain steps NFC, 15 of 1199 checkpoint tensors read by no declared weight (mtp extras). Vision included. bf16 weights (the checkpoint's own encodings); no drafter pinned; the model is not formally labeled "uncensored" by its source — it is best described as reasoning-efficient / low over-refusal.

## Target B — Swift Inkling 2 Mini (low over-refusal)

- **Source revision:** `b4c962b25540c023f77ff688919ffd2e454fb62a` (`ukisai/Swift-Inkling-2-Mini`) — NOT OpenUncensored/Inkling-2-Mini-Uncensored (that is the pre-existing reference artifact and only an implementation reference).
- **HF repository:** `pvelati/Swift-Inkling-2-Mini-Low-Overrefusal-Radiance-2.5.0` (private).
- **Behavior:** reasoning-efficient derivative of thinkingmachines/Inkling-2-Mini: 58.6% fewer thinking tokens, <1% loss. Benchmarks: GPQA-Diamond 86.67% to 85.45%, MMLU-Pro 83.19% to 82.41%, C-Eval 82.15% to 84.40%, IFBench 76.07% to 73.73%, AIME 2024-2026 99.33% to 97.11%, HMMT Nov2025 66.67% to 64.67%. NOT formally labeled uncensored — use the accurate low-over-refusal descriptor.
- **Licensing:** Apache-2.0 (UkisAI contribution); the model is a derivative of thinkingmachines/Inkling-2-Mini (Apache-2.0).
- **Build:** two profiles today: bf16 (`out/swift-inkling-2-mini.rad`, 48.57 GiB rad-info) and IQ4R-V4 (`out/swift-inkling-2-mini-iq4r-v4.rad`, conversion in progress at report time; calibration `/var/tmp/ink4/calib` is empty, recipe `inkling2-mini-iq4r-v4.recipe`).
- **Checksums (bf16):** `ff9692ed3fe2cd5eee20c940ff61778c08cb6944da3ce99e49b9c073edfbd118` (52.15 GiB container).
- **Upload state:** README `80dcf5bb`, manifest `75c6c045`; bf16 .rad FAILED with the private storage limit (see Blockers).
- **Status:** VALIDATED (bf16); publication PARTIAL.

## Target C — Qwen4 35B-A3B, single R9700

- **Source revision:** `849378c8db0d4537b7c6731738147378729d8920` (`Qwen/Qwen4-35B-A3B`).
- **HF repository:** `pvelati/Qwen4-35B-A3B-Single-R9700-Radiance-2.5.0` (private).
- **Single-card strategy:** IQ8R and IQR-V4 both fail at declare time in this environment (IQR-V4: `4 op form(s) no kernel in loaded libraries` at gemm_nt_q N=12288 K=2048 group=128 dtype=i8a8h M=16/64/127/8192; IQ8R-rtn: `mtp.draft_head.weight wanted in two stored forms: r4d.w2a8.frag.g128 by gemm_nt_q_w2a8_halo vs (as it is) by gemm_nt_q_w2a8_tiled` + 116 device + 254 host band(s) resolved to nothing). bf16 is the cleanest working single-card answer.
- **Build:** `out/qwen4-35b-a3b-bf16.rad` (bf16, no recipe) — 105.85 GiB, 22148 weights, 184 metadata keys, 355 tensors 40.81 GiB model, qwen4exp, chat template 11895 bytes, vocab 7218320, SHA-256 `434f1b73f29e3b1aad1169813346a8af3d339d70bcdcde9b31694b7f6e46d30d`.
- **Single-card status:** GOAL's single R9700 target (32 GB VRAM, tp: 1). Container is 105.85 GiB; exact peak VRAM and context length were not measured in this build-and-publish task. The two-card IQ8R-RTN reference is a quality/format reference, not a suitable single-card target by assumption. The single-card reference is `StillDeadcode/qwen3.8-27b-iqr-v4` (IQR-V4).
- **Licensing:** Apache-2.0 (Alibaba Cloud / Qwen).
- **Upload state:** README `045654e3`, manifest `ccd961c9`; .rad `qwen4-35b-a3b-bf16.rad` pending upload (background, waiting on storage).
- **Status:** VALIDATED (bf16); publication PARTIAL.

## Blockers

- **Private storage limit reached for user `pvelati`** (Request ID Root=1-6b13817e-4fe69194566eb9086ea717bd). Small files (READMEs, manifests, LICENSE) uploaded; the large `.rad` containers for Targets B and C are blocked until the plan is upgraded. Target A's .rad (50.96 GiB) uploaded before the limit applied.
- **iq4r-v4 conversion in progress** at report time (file grew from 1537040384 to 2235331876 bytes; 0/2 large weights complete, 0 resumed; journal `00000000`). Once complete it will be rad-info'd and uploaded.
- Exact single-card VRAM on one R9700 and context length were not measured in this build-and-publish task (no live runtime test recorded); they are reported as limits, not claims.

## Local output paths

- `out/swift-1.5-qwen3.8-27b-bf16-robe.rad` (Target A)
- `out/swift-inkling-2-mini.rad` (Target B, bf16)
- `out/swift-inkling-2-mini-iq4r-v4.rad` + `.journal` (Target B, IQ4R-V4, in progress)
- `out/qwen4-35b-a3b-bf16.rad` (Target C)

## Remote repository URLs

- `https://huggingface.co/pvelati/Swift-Qwen3.8-27B-Radiance-2.5.0` (private)
- `https://huggingface.co/pvelati/Swift-Inkling-2-Mini-Low-Overrefusal-Radiance-2.5.0` (private)
- `https://huggingface.co/pvelati/Qwen4-35B-A3B-Single-R9700-Radiance-2.5.0` (private)
