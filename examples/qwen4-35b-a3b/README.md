---
license: apache-2.0
base_model: Qwen/Qwen4-35B-A3B
pipeline_tag: image-text-to-text
library_name: radiance
language:
  - en
tags:
  - radiance
  - qwen
  - qwen4
  - qwen4exp
  - bf16
  - vision
  - single-card
---

# Qwen4 35B-A3B (Radiance 2.5.0)

This repository contains a Radiance 2.5.0 container for
[Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B), intended for one Radeon AI PRO R9700 with `tp: 1`.

The container is about 106 GiB in bf16 and is designed to run on a single 32 GB card.

## What is in the container

- **Text trunk:** Qwen4-35B-A3B, a hybrid linear-/sparse-attention MoE model with 40 layers.
  Hidden 2048, head_dim 256, 32 GiB card `tp: 1`. 256 routed experts, 8 activated + 1 shared (moe_intermediate_size 512, shared_expert_intermediate_size 512).
  Native 1,000,000-token context window, PLE n-gram table (ngram_size 3, ngram_vocab_size_base 10000000).
- **Vision tower:** 27 layers, hidden 1152, 16 heads, head_dim 72 (out_hidden_size 2048).
- **MTP head:** 1 layer (hybrid full-attention).
- **No drafter** is pinned for this checkpoint.
- bf16 weights (the checkpoint's own encodings); no recipe needed.

## Validation

- `rad-info`: 105.85 GiB, 22148 weights, 184 metadata keys, RAD2 little-endian.
- 355 tensors 40.81 GiB model, chat template 11895 bytes, vocab 7218320 (248077 tokens, 248320 source vocab).
- SHA-256: `434f1b73f29e3b1aad1169813346a8af3d339d70bcdcde9b31694b7f6e46d30d`
- Architecture: `qwen4exp` (RAD2).
- Built with `docker.io/stilldeadcode/radiance:2.5.0`, digest
  `sha256:25cdef937223b303d6c8657c902da018179a4af2bc97e3ad2c20450027cb82d1`.

## Licensing

The model is licensed under the [Apache License 2.0](https://huggingface.co/Qwen/Qwen4-35B-A3B/blob/main/LICENSE) (Alibaba Cloud / Qwen).

## Provenance

- Source repository: `Qwen/Qwen4-35B-A3B` (sha `849378c8db0d4537b7c6731738147378729d8920`).
- Two-card reference: `StillDeadcode/qwen4-35b-a3b-iq8r-rtn` (IQ8R RTN).
- Single-card reference: `StillDeadcode/qwen3.8-27b-iqr-v4` (IQR-V4).
- Build: `./scripts/rad-convert.sh models/hf/Qwen/Qwen4-35B-A3B -o out/qwen4-35b-a3b-bf16.rad`
- Workspace commit: `287dbee`.

## Limitations

- IQ8R and IQR-V4 both fail at declare time in this environment:
  - IQR-V4: `4 op form(s) no kernel in loaded libraries` (gemm_nt_q N=12288 K=2048 group=128 dtype=i8a8h M=16/64/127/8192 [device]).
  - IQ8R-rtn: `mtp.draft_head.weight wanted in two stored forms: r4d.w2a8.frag.g128 by gemm_nt_q_w2a8_halo vs (as it is) by gemm_nt_q_w2a8_tiled` + 116 device + 254 host band(s) resolved to nothing.
  - bf16 is the cleanest working single-card answer.
- Vision is included; tool-call behavior is supported if the deployment asks for it; speculative decoding (MTP) is optional.
