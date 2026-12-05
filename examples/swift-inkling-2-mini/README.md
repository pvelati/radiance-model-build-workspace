---
license: apache-2.0
base_model:
  - ukisai/Swift-Inkling-2-Mini
  - incoai/Inkling-2-Mini-DFlash2
base_model_relation: quantized
pipeline_tag: image-text-to-text
library_name: radiance
language:
  - en
tags:
  - radiance
  - rocm
  - amd
  - rdna4
  - moe
  - iqr
  - iq4r-v4
  - trellis
  - hadamard
  - speculative-decoding
  - dflash2
  - vision
  - swift
  - low-overrefusal
---

# Swift Inkling 2 Mini, Uncensored IQ4R-V4 (Radiance 2.5.0)

This repository contains a Radiance 2.5.0 container for
[ukisai/Swift-Inkling-2-Mini](https://huggingface.co/ukisai/Swift-Inkling-2-Mini),
quantised to IQ4R-V4 with the
[incoai/Inkling-2-Mini-DFlash2](https://huggingface.co/incoai/Inkling-2-Mini-DFlash2)
drafter. The vision tower is included. It is sized for one 32 GB card at `tp: 1`.

The repository name follows the community convention for this family. The
source is Swift's reasoning-efficient derivative of Inkling 2 Mini, not a
formally labeled uncensored or abliterated model. See Behavior.

## What is in the container

- **Text trunk:** Inkling 2 Mini, a looped mixture-of-experts model with 24
  layers. The middle 12 layers run three times per token, so each token makes
  48 layer visits. Hidden 2304, 24 attention heads and 8 KV heads with
  head_dim 128, 128 routed experts with top-8 routing, intermediate 1152,
  vocabulary 201024, model max length 1048576.
- **Vision tower:** 23 blocks, hidden 1024, kept in bf16.
- **Drafter:** `incoai/Inkling-2-Mini-DFlash2`, a 5-layer DFlash2 block
  drafter with hidden 2304, intermediate 6912, block size 8 and four target
  layers. The container declares `max_spec 7`, the only depth this drafter
  serves.
- **Quantisation:** routed experts in rotated int4 (IQ4R-V4, trellis-coded
  with a 128-wide Hadamard rotation); trunk linears, the output head and the
  token embedding in rotated int8; the drafter's attention and gate_up
  projections in the same trellis int4 and its down projection in int8.

## Serving

```yaml
models:
  swift-inkling-2-mini:
    model: /models/inkling-2-mini-uncensored-iq4r-v4.rad
    tp: 1
    max-model-len: 200000
    max-num-seqs: 6
    kv-cache-dtype: i8
    park: { ram: never }
    checkpoint-draft-window: true
    control-vector: 'on'
    draft-depth0: 'on'
    draft-window: adaptive
    num-speculative-tokens: 7
```

## Validation

- Plan: 6920 weights for the text trunk and drafter, 6321 quantised by the
  recipe and 599 kept as the checkpoint holds them, about 13.81 GiB.
- The vision pass adds 330 bf16 tensors. The finished container is
  15,496,360,448 bytes, 14.43 GiB, 7250 weights, 185 metadata keys.
- `rad-info`: architecture `inkling2`, 24 layers, hidden 2304, 24 heads and
  8 KV heads, 200058 tokens, 424413 merges, chat template 6867 bytes.
- SHA-256:
  `8e97ffcfbf420ef291f6b132dd5f49b8fc1eeaaebd14adcbc1257d7505ae2734`.
- Built with `docker.io/stilldeadcode/radiance:2.5.0`, digest
  `sha256:25cdef937223b303d6c8657c902da018179a4af2bc97e3ad2c20450027cb82d1`.
- The main conversion ran on a Radeon AI PRO R9700 with `--gpus 0`; the
  quantiser writes the same bytes on a card as on the host. The vision pass is
  an unquantised copy and does not depend on the card.
- Calibration: the pinned 2.5.0 image cannot serve an int8-expert calibration
  container (`dtype this kernel does not serve`), and the bf16 calibration
  container is about 53 GiB and needs two cards. This build therefore used
  identity Hessians, under which the GPTQ fit reduces exactly to
  round-to-nearest. The result is an RTN build, not a calibrated one.
- Serving was not run on the R9700 in this build; the single-card claim rests
  on the container size and the recipe's one-card profile, not on a measured
  VRAM run.

## Licensing

UkisAI's contribution is licensed under the
[Apache License 2.0](https://huggingface.co/ukisai/Swift-Inkling-2-Mini/blob/main/LICENSE).
The model is a derivative of
[Inkling 2 Mini](https://huggingface.co/thinkingmachines/Inkling-2-Mini)
(Apache-2.0). The drafter is from `incoai/Inkling-2-Mini-DFlash2`
(Apache-2.0). See `NOTICE` for the change notice and attribution details.

## Behavior

Swift Inkling 2 Mini is a reasoning-efficient derivative of Inkling 2 Mini:
58.6% fewer thinking tokens with under 1% loss. Benchmarks:

- GPQA-Diamond 86.67 to 85.45
- MMLU-Pro 83.19 to 82.41
- C-Eval 82.15 to 84.40
- IFBench 76.07 to 73.73
- AIME 2024-2026 99.33 to 97.11
- HMMT Nov2025 66.67 to 64.67

The source does not label this model "uncensored" or "abliterated". The
accurate descriptor is low over-refusal: the aim is to refuse fewer benign,
lawful requests, not to remove safeguards. The 4-bit round-to-nearest
quantisation can cost some quality against the bf16 weights.

## Limitations

- Quantised without calibration (empty calibration directory, RTN fallback).
- The drafter was trained on the base Inkling 2 Mini, so draft acceptance on
  this fine-tune may be lower than on the base model.
- Not run through a serving stack on the R9700 in this build.

## Provenance

- Source repository: `ukisai/Swift-Inkling-2-Mini`
  (sha `b4c962b25540c023f77ff688919ffd2e454fb62a`).
- Drafter: `incoai/Inkling-2-Mini-DFlash2`
  (sha `4f9088ea66c21f2b99ed657d1941c306b03e84d2`).
- Build:
  `CALIB=/var/tmp/ink4/calib RADIANCE_PODMAN_GPU=1 ./scripts/rad-convert.sh models/hf/ukisai/Swift-Inkling-2-Mini -o out/swift-inkling-2-mini-iq4r-v4.rad --recipe recipes/inkling2-mini-iq4r-v4.recipe --draft-model models/hf/incoai/Inkling-2-Mini-DFlash2 --max-ctx 200000 --gpus 0`
- Vision pass:
  `./scripts/rad-convert.sh models/hf/ukisai/Swift-Inkling-2-Mini -o out/swift-inkling-2-mini-iq4r-v4-vision.rad --add-vision out/swift-inkling-2-mini-iq4r-v4.rad --max-ctx 200000`
- A bf16 container also exists locally (48.57 GiB) but needs two 32 GB
  cards, so it is not published here.
- Workspace commit: `6fb3c73`.
