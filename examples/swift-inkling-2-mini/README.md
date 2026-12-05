---
license: apache-2.0
base_model: thinkingmachines/Inkling-2-Mini
pipeline_tag: image-text-to-text
library_name: radiance
language:
  - en
tags:
  - radiance
  - inkling
  - inkling2
  - bf16
  - vision
  - swift
  - low-overrefusal
---

# Swift Inkling 2 Mini (Radiance 2.5.0)

This repository contains a Radiance 2.5.0 container for
[ukisai/Swift-Inkling-2-Mini](https://huggingface.co/ukisai/Swift-Inkling-2-Mini).

The container is about 49 GiB in bf16 and is designed to run on a 32 GB card with `tp: 1` (the
IQ4R-V4 profile is one-card; the bf16 profile needs two 32 GB cards).

## What is in the container

- **Text trunk:** Inkling 2 Mini, a looped mixture-of-experts model with 24 layers.
  The middle 12 layers run three times per token, so each token makes 48 layer visits.
  Hidden 2304, 24 attention heads / 8 KV heads (head_dim 128), 128 routed experts (top-8),
  intermediate 1152, vocab 201024, 128K ctx limit (per-text model max_length 1048576).
- **Vision tower:** 23 layers, hidden 1024, 16 heads, mlp_ratio 4.0, posemb_grid_size 32.
- **MTP head:** 3 layers (block_size 8), markov_rank 256, rnn_hidden markov head.
- **No drafter** is pinned for this checkpoint.
- bf16 weights (the checkpoint's own encodings) for the bf16 profile; IQ4R-V4 is the one-card profile.

## Validation

- `rad-info` (bf16): 48.57 GiB, 6844 weights, 148 metadata keys, RAD2 little-endian.
- 248077 tokens, chat template 6867 bytes.
- SHA-256 (bf16): `ff9692ed3fe2cd5eee20c940ff61778c08cb6944da3ce99e49b9c073edfbd118`
- Architecture: `inkling2` (RAD2).
- Built with `docker.io/stilldeadcode/radiance:2.5.0`, digest
  `sha256:25cdef937223b303d6c8657c902da018179a4af2bc97e3ad2c20450027cb82d1`.

## Licensing

UkisAI's contribution is licensed under the [Apache License 2.0](https://huggingface.co/ukisai/Swift-Inkling-2-Mini/blob/main/LICENSE). The model is a derivative of [Inkling 2 Mini](https://huggingface.co/thinkingmachines/Inkling-2-Mini) (Apache-2.0). See `NOTICE` for the change notice and attribution details.

## Behavior

Swift Inkling 2 Mini is a reasoning-efficient derivative of Inkling 2 Mini: **58.6% fewer thinking tokens** while maintaining **<1% loss**. Benchmarks:

- GPQA-Diamond 86.67% → 85.45%
- MMLU-Pro 83.19% → 82.41%
- C-Eval 82.15% → 84.40%
- IFBench 76.07% → 73.73%
- AIME 2024-2026 99.33% → 97.11%
- HMMT Nov2025 66.67% → 64.67%

The model is not formally labeled "uncensored" by its source; the right descriptor is **low over-refusal**.

## Provenance

- Source repository: `ukisai/Swift-Inkling-2-Mini` (sha `b4c962b25540c023f77ff688919ffd2e454fb62a`).
- bf16 build: `./scripts/rad-convert.sh models/hf/ukisai/Swift-Inkling-2-Mini -o out/swift-inkling-2-mini.rad`
- IQ4R-V4 build: `CALIB=/var/tmp/ink4/calib ./scripts/rad-convert.sh models/hf/ukisai/Swift-Inkling-2-Mini -o out/swift-inkling-2-mini-iq4r-v4.rad --recipe recipes/inkling2-mini-iq4r-v4.recipe`
- Workspace commit: `287dbee`.
