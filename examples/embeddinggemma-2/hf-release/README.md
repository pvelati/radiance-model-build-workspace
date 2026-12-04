---
license: apache-2.0
pipeline_tag: feature-extraction
library_name: radiance
language:
  - multilingual
tags:
  - radiance
  - embedding
  - feature-extraction
  - multimodal
  - vision
  - audio
  - video
  - sentence-transformers
  - gemma
base_model:
  - google/embeddinggemma-2
---

# EmbeddingGemma 2 BF16

This repository contains a Radiance container for
[google/embeddinggemma-2](https://huggingface.co/google/embeddinggemma-2), the multimodal
embedding model from Google DeepMind. The checkpoint is bf16-native and there is no upstream
recipe, so every weight is kept in bf16 exactly as the checkpoint holds it.

The container is about 1.4 GiB and runs on a single card at `tp: 1`.

This is a community conversion, not an official release from Google DeepMind.

## What is in the container

- **Text trunk:** EmbeddingGemma 2 text model, 24 layers, hidden 512, 4 query heads, 2 KV
  heads, intermediate 2048. Layers 5, 11, 17 and 23 use full attention with head dim 512 and a
  single KV head; the remaining layers use sliding attention with a 512-token window.
- **Vision encoder:** a 16-layer encoder in hidden 768 with 12 heads. Images and video frames
  pass through it.
- **Audio encoder:** a 12-layer encoder in hidden 1024 with 8 heads.
- **Embedding projection:** 512 to 768, giving the native 768-dimensional embedding.
- **Vocabulary:** 262,144 tokens.

About 740M parameters in total: 270M text, 170M vision, 300M audio. This is a community
conversion of an official checkpoint, not a separate base model.

## Quantisation details

There is no recipe to apply: the checkpoint is bf16-native, so the converter ran no
quantisation tasks. No calibration Hessians were computed; this container does not need
calibration like an IQ4R-V4 GPTQ recipe would. The rad records the source model
`google/embeddinggemma-2` and nothing else beyond bf16.

## Truncation support

The output dimension is 768, a Matryoshka Representation Learning (MRL) training target.
Supported truncation dimensions are 768, 512, 256 and 128. Quality holds close to lossless
down to 256, while 128 degrades multimodal quality and should be validated against the
workload before adoption. Truncated vectors must be L2-normalized before similarity is
computed.

## Serving

```yaml
embeddinggemma2:
  model: /models/embeddinggemma-2-bf16.rad
  tp: 1
```

Radiance 2.5.0 or newer is required. A single 32 GB card is plenty.

## Building it

From the checkpoint directory, the build is a direct conversion with no recipe, no drafter,
and no calibration:

```sh
./scripts/rad-convert.sh models/hf/google/embeddinggemma-2 -o out/embeddinggemma-2-bf16.rad
```

The container is left in bf16, with no separate text intermediate: the vision and audio
towers are part of the single 1.4 GiB container.

## Files

| File | Purpose |
|---|---|
| `embeddinggemma-2-bf16.rad` | Radiance container, bf16, text, vision, audio, and chat template |

## License and credits

Apache 2.0. Google DeepMind created the base model. Radiance provides the container format,
recipes, and kernels. SentenceTransformers and Transformers provide the embedding
pipeline.
