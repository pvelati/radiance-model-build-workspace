---
license: other
license_name: swift-open-license-1.0
base_model: Qwen/Qwen3.8-27B
pipeline_tag: image-text-to-text
library_name: radiance
language:
  - en
tags:
  - radiance
  - qwen
  - qwen35
  - bf16
  - vision
  - swift
  - swift-open-license
---

# Swift Qwen3.8 27B (Radiance 2.5.0)

This repository contains a Radiance 2.5.0 container for
[ukisai/Swift-1.5-Qwen3.8-27b](https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27b).

The container is about 51 GiB and is designed to run on a 32 GB card with `tp: 1`.

## What is in the container

- **Text trunk:** Qwen3.8-27B, a hybrid GDN / full-attention dense model with 64 layers.
  Layer 3, 7, ..., 63 (16 layers) are full attention; the other 48 are gated delta net.
  Hidden 5120, GQA 24 Q heads / 4 KV heads (head_dim 256), intermediate 17408,
  vocab 248320, partial rotary factor 0.25 (RoPE over 64 of 256 head dims),
  attn_output_gate true.
- **Vision tower:** 27 layers, hidden 1152, 16 heads, head_dim 72 (out_hidden_size 5120).
- **MTP head:** one embedded MTP layer (15 of 1199 checkpoint tensors read by no declared weight).
- **No drafter** is pinned for this checkpoint; speculative decoding is optional.
- bf16 weights (the checkpoint's own encodings); no recipe needed.

## Validation

- `rad-info`: 50.96 GiB, 1024 weights, 134 metadata keys, RAD2 little-endian.
- 248077 tokens, 247587 merges, 4 chain steps, NFC.
- SHA-256: `d5c028a8fd23fa02b929c9814bdea1d8b27b114365376d418dda2692de9b2177`
- Architecture: `qwen35` (RAD2).
- Built with `docker.io/stilldeadcode/radiance:2.5.0`, digest
  `sha256:25cdef937223b303d6c8657c902da018179a4af2bc97e3ad2c20450027cb82d1`.

## Licensing

UkisAI's contribution is licensed under the [Swift Open License v1.0](https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27b/blob/main/LICENSE). The model is a derivative of Qwen3.8-27B (Apache License 2.0, Copyright 2026 Alibaba Cloud); retain with `LICENSE-APACHE-2.0`. See `NOTICE` for the change notice and attribution details.

## Behavior

Swift 1.5 Qwen3.8-27B is a reasoning-efficient derivative of Qwen3.8-27B: **58.5% fewer thinking tokens** while scoring **0.35% higher**, for a **1.95x speed-up** on several tasks. Benign lawful prompts should not be over-refused; preserve the source's useful capabilities, instruction following, reasoning and tool-use behavior. The model is not formally labeled "uncensored" by its source; the right descriptor is reasoning-efficient / low over-refusal.

## Provenance

- Source repository: `ukisai/Swift-1.5-Qwen3.8-27b` (sha `0c7d5ed449852ba62df1365e38513c9d18498b28`).
- Build: `./scripts/rad-convert.sh models/hf/ukisai/Swift-1.5-Qwen3.8-27b -o out/swift-1.5-qwen3.8-27b-bf16-robe.rad`
- Selected over the Quark-FP8-dynamic-AMD candidate, which fails under plain Radiance 2.5.0
  (`quantisation 'quark' cannot be imported: Quark requires global MXFP4 (fp4, per_group 32, e8m0 scales), with only MXFP4 or 128x128 E4M3 block-FP8 layer overrides`).
- Workspace commit: `287dbee`.
