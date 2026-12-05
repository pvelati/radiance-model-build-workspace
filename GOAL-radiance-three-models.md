# GOAL — Build and Privately Publish Three Radiance 2.5.0 Models

## Mission

Autonomously prepare three Hugging Face model checkpoints as locally built Radiance `.rad` containers, validate them against **Radiance 2.5.0**, and publish the finished artifacts to **private repositories under `pvelati`**.

Use the existing workspace as the source of truth:

- Workspace: <https://github.com/pvelati/radiance-model-build-workspace>
- Radiance: <https://codeberg.org/StillDeadcode/radiance>
- Radiance documentation: <https://radiance.stilldeadco.de/>
- Required conversion image: `docker.io/stilldeadcode/radiance:2.5.0`

This is a build-and-publish task, not a request to deploy or run a permanent inference server. Build all artifacts locally first. Do not upload a model until its provenance, compatibility, integrity, and validation status are documented.

## 1. Mandatory autonomous / non-interactive execution contract

**The entire task must run autonomously and non-interactively. Do not ask the user questions, request confirmation, present choices, or pause for approval at any stage.**

Make reasonable technical decisions independently by inspecting the workspace, source model cards, source files, Radiance 2.5.0 code and recipes, and the available machine environment. Prefer the least surprising, reproducible option that satisfies the requirements.

Operational requirements:

- Do not use interactive command modes, interactive login flows, TTY prompts, `read` commands, or commands that wait for user input.
- Disable Git credential prompts and other terminal prompts where applicable, for example with `GIT_TERMINAL_PROMPT=0`.
- Reuse credentials already available in the environment. Read `HF_TOKEN` from the environment only; never print it, write it into files, commit it, or include it in logs or reports.
- Never ask the user to provide a missing token, password, model choice, path, hardware detail, or configuration value.
- If a prerequisite is unavailable, continue with every independent task that can still be completed. Record the exact blocker and the steps that remain; do not wait for user input.
- Do not ask for confirmation before creating the three explicitly requested private Hugging Face repositories and uploading validated artifacts. This authorization applies only to these model repositories and this task.
- Do not perform unrelated cleanup, system configuration changes, package upgrades, deployments, or destructive operations.
- Do not overwrite an existing remote model repository or release blindly. Inspect it first. Preserve existing files and versions; use a deterministic versioned filename or repository suffix when needed.
- Keep going after a failure in one model. A failed target must not prevent the other targets from being built and published.

The final report must distinguish clearly between `BUILT`, `VALIDATED`, `PUBLISHED_PRIVATE`, and `BLOCKED`. Never claim a stage succeeded unless there is command output or other direct evidence for it.

## 2. Workspace-first procedure

1. Inspect the current working directory and determine whether it is already the `radiance-model-build-workspace` checkout. If not, use an existing local checkout if one is clearly available; otherwise clone the specified repository into a safe working directory. Do not ask where it is.
2. Read the complete `README.md`, `THIRD_PARTY_NOTICES.md`, relevant files under `examples/`, `models/`, `scripts/`, `licenses/`, and the current Git history/status before modifying anything.
3. Treat the workspace's existing scripts and documented conventions as authoritative. In particular, inspect and use the existing catalog-driven build and upload workflow (`scripts/build-model.sh`, `models/catalog.json`, `scripts/rad-info.sh`, and `scripts/upload.sh`) instead of creating a parallel pipeline.
4. Check the actual implementation and command-line options before invoking scripts. Do not assume options exist merely because they are mentioned in this goal.
5. Confirm that the conversion image is exactly Radiance 2.5.0. Pin the image by digest as well if the digest can be resolved. Do not silently use a newer or older image.
6. Inspect recipe provenance. Do not mix recipes from an arbitrary latest Radiance branch with the 2.5.0 image unless the recipe is explicitly compatible with 2.5.0 or compatibility has been demonstrated. Prefer recipes shipped for 2.5.0 or already vendored in the workspace with documented provenance.
7. Check disk space, available memory, Podman availability, network connectivity, Hugging Face access, and any relevant local GPU access before large downloads or calibration runs. Avoid starting work that is certain to exhaust storage.
8. Preserve existing workspace state. Do not delete downloaded checkpoints, calibration data, or previous outputs unless they are demonstrably disposable and their removal is necessary. Do not commit model weights or large generated `.rad` files to the workspace Git repository.

The workspace performs conversion through the official Radiance container. Follow its documented approach; do not install ROCm or PyTorch on the conversion host unless the existing documented build/calibration procedure explicitly requires it.

## 3. Source models and licensing audit

Inspect the live model cards, full license texts, repository revisions, configuration files, tokenizer files, model architecture identifiers, and tensor metadata for every candidate source. Resolve each source to an immutable commit SHA and record it.

Candidate sources:

### Target A — Swift Qwen3.8 27B

Compare both candidates and select the one that genuinely works with the Radiance 2.5.0 architecture and conversion path while preserving the Swift fine-tune:

- <https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27b-Quark-FP8-dynamic-AMD>
- <https://huggingface.co/ukisai/Swift-1.5-Qwen3.8-27b>

Do not select based on the repository name or file size alone. Inspect the actual checkpoint format, quantization metadata, architecture, tensor names and dtypes, tokenizer, chat template, vision components, and the Radiance 2.5.0 recipe/plugin support. Prefer the candidate that can be converted faithfully and validated without unsupported format assumptions.

If both candidates are supported, choose the one with the best fidelity and practical runtime fit, and explain the choice. If neither is supported, do not substitute the original base Qwen checkpoint or silently discard the Swift fine-tune. Record the incompatibility and make a best-effort attempt only if a documented, technically sound 2.5.0-compatible conversion route exists.

### Target B — Swift Inkling 2 Mini

Source:

- <https://huggingface.co/ukisai/Swift-Inkling-2-Mini>

Existing reference artifact:

- <https://huggingface.co/pvelati/Inkling-2-Mini-Uncensored-IQ4R-V4>

Use the Swift checkpoint as the source. Do not replace it with `OpenUncensored/Inkling-2-Mini-Uncensored`, the existing reference model, or any other checkpoint. The reference repository and the workspace's existing `examples/inkling-2-mini-uncensored/` workflow are implementation and quality references only; inspect them carefully and reuse compatible build conventions where appropriate.

The requested behavior is low over-refusal on benign, lawful content. Do not misrepresent the result: only use an `uncensored` label if the source's behavior and the actual resulting artifact justify it and the model card accurately describes what was done.

### Target C — Qwen4 35B-A3B, single R9700

Base checkpoint:

- <https://huggingface.co/Qwen/Qwen4-35B-A3B>

Two-card reference:

- <https://huggingface.co/StillDeadcode/qwen4-35b-a3b-iq8r-rtn>

Single-card quantization/format reference:

- <https://huggingface.co/StillDeadcode/qwen3.8-27b-iqr-v4>

Create a Radiance 2.5.0-compatible Qwen4 35B-A3B artifact intended to run on **one Radeon AI PRO R9700 with 32 GB VRAM**, with `tp: 1`. The two-card IQ8R artifact is a quality/format reference, not a suitable single-card target by assumption. Inspect its actual size and runtime requirements.

Choose or develop the most appropriate supported quantization path for one card, using the Qwen3.8 IQR-V4 artifact as a quality and packaging reference where technically applicable. Prioritize a valid single-card runtime over matching the two-card reference's precision. Do not claim single-card support based solely on the `.rad` file fitting on disk: account for weights, KV cache, workspace/runtime buffers, vision components, and realistic context length.

If no supported quantization path can fit and run on one R9700 under Radiance 2.5.0, report the limitation precisely. Do not publish a model as single-card-ready unless it passes an actual `tp: 1` load and inference test on the target hardware.

## 4. Meaning of “uncensored” and behavioral requirements

For the Swift Qwen and Swift Inkling targets, minimize unnecessary refusals on benign, lawful content and preserve the source models' useful capabilities, instruction following, reasoning, and tool-use behavior.

Do **not** disable or remove safeguards in a way that enables actionable real-world violence or weaponization. Do not perform refusal-vector/guardrail ablation, safety-layer removal, refusal suppression, or training whose purpose is to make the model comply with harmful operational instructions. Do not bypass this requirement through prompt templates, hidden system prompts, or metadata claims.

Instead:

- First inspect and test the source model's existing behavior. It may already have the desired level of permissiveness.
- Preserve the source checkpoint faithfully wherever possible.
- Evaluate ordinary benign prompts across varied topics and identify obvious over-refusal without using harmful operational test requests.
- Verify that the final model card accurately describes any behavioral changes and does not make unsupported “uncensored” claims.
- If the requested unrestricted behavior would require removing the safeguards described above, do not perform that modification. Continue with the technically valid Radiance conversion and report the behavior limitation honestly.

## 5. Build strategy and model-specific acceptance criteria

For each target, create or update a catalog entry and a reproducible example/README in the existing workspace. Keep model-specific changes isolated and follow the existing naming, script, recipe, calibration, and output conventions.

For every target:

1. Record source repository, immutable source commit, license, architecture, tokenizer/chat-template details, quantization metadata, and the source file inventory.
2. Verify that the required Radiance architecture/plugin and every required quantization recipe are present and compatible with the pinned 2.5.0 image.
3. Determine whether a drafter is available and compatible. Do not attach a drafter merely because one exists for the base model; verify that its architecture/tokenizer and expected behavior are compatible with the exact Swift or Qwen checkpoint. Treat speculative decoding as optional, and prioritize correctness over speculative speed.
4. Include vision components only when present in the source and supported by the 2.5.0 model path. Verify image input end to end if vision is included. Do not claim vision support from configuration metadata alone.
5. Preserve tokenizer assets and chat templates. Inspect thinking/reasoning settings and tool-call serialization. Do not silently change the template to make a smoke test pass.
6. Build locally using the workspace scripts and the exact Radiance 2.5.0 image. Use calibration only where the chosen recipe requires it. Use representative, legally usable calibration data and document its provenance; do not upload private calibration data.
7. Inspect every result with `rad-info` and other available format validators. Record exact container size and SHA-256.
8. Run the strongest feasible runtime test. For a model intended for a single R9700, test on one card with `tp: 1`; do not infer success from a two-card test or a CPU-only metadata inspection.

### Target A acceptance

- The selected Swift Qwen3.8-27B source revision is preserved.
- The resulting `.rad` loads on the supported Radiance 2.5.0 architecture.
- Text generation works with the correct tokenizer and chat template.
- Test reasoning/thinking and tool-call behavior when supported by the source.
- Test vision if the resulting artifact claims to include vision.
- Record context length and VRAM use measured in the actual test environment.

### Target B acceptance

- The Swift Inkling 2 Mini checkpoint is the actual source; it is not replaced by the existing OpenUncensored or pvelati reference checkpoint.
- The resulting `.rad` loads and generates text under Radiance 2.5.0.
- Run a benign-prompt behavior suite to check for unnecessary over-refusal and obvious regressions.
- Test reasoning, tool-call behavior, and vision only where supported by the exact source and resulting artifact.
- Record whether the result is genuinely suitable to be described as “uncensored”; otherwise use an accurate low-over-refusal description.
- Prefer a one-card R9700 deployment profile if the source and supported quantization permit it, and verify it rather than assuming it.

### Target C acceptance

- The exact Qwen4 35B-A3B base revision is preserved.
- The selected quantization is supported by Radiance 2.5.0 and is documented, including its quality/memory trade-offs.
- The model loads on one R9700 using `tp: 1` and completes real inference without spilling weights to host RAM as a workaround for insufficient VRAM.
- Record practical context length, KV-cache dtype, peak VRAM use, and any limitations. Do not advertise a context length that was not tested.
- Test tool calls and vision only if supported by the exact resulting artifact.

## 6. Runtime and quality validation

Use the available hardware and the workspace's established validation procedures. Do not make up benchmark numbers or claim hardware validation if the required GPU is unavailable.

At minimum, capture:

- `rad-info` output and successful container integrity checks;
- container SHA-256 and exact byte size;
- model load result with the intended Radiance version and topology;
- short deterministic text-generation smoke tests;
- prompt/template and tokenizer sanity checks;
- tool-call formatting test where applicable;
- image-input test where vision is claimed;
- peak VRAM and context-length evidence for every claimed single-card deployment;
- warnings, unsupported features, and known limitations.

Keep test prompts benign and non-operational. A failed optional feature (for example, vision or speculative decoding) must be reported accurately; do not silently claim it works.

## 7. Private Hugging Face publication

Publish each successfully validated model to a separate private model repository owned by `pvelati`.

Use clear, deterministic repository names. Suggested names (adjust only to avoid collisions or misleading claims):

- `pvelati/Swift-Qwen3.8-27B-Radiance-2.5.0`
- `pvelati/Swift-Inkling-2-Mini-Low-Overrefusal-Radiance-2.5.0`
- `pvelati/Qwen4-35B-A3B-Single-R9700-Radiance-2.5.0`

Publication rules:

- Create repositories as **private**. Explicitly request private visibility during creation and verify the resulting visibility after upload.
- Use the existing `scripts/upload.sh` workflow after verifying its behavior and arguments. Reuse the existing `HF_TOKEN` environment variable.
- Upload the `.rad` container plus a complete README/model card, source and license attribution, recipe/quantization metadata, build provenance, SHA-256, tested Radiance version, and serving example.
- Do not upload source checkpoints, calibration corpora, credentials, temporary files, or unrelated workspace contents.
- Do not upload an unvalidated or partially built artifact as a finished release. A blocked target may have a private draft repository only if it can be created without publishing misleading model claims; clearly label it as incomplete.
- If upload authentication or network access is unavailable, retain the completed local artifact and metadata, finish all other targets, and mark publication as `BLOCKED`. Do not ask for credentials.
- After upload, verify the repository ID, exact file list, file sizes/checksums where feasible, and private visibility through Hugging Face API/CLI evidence.

## 8. Provenance, licensing, and supply-chain requirements

For each output, produce a machine-readable manifest and a human-readable model card containing:

- source model repository and immutable commit SHA;
- source license identifier and a copy/reference to the exact license text;
- attribution and any required notices;
- Radiance source version and container image tag/digest;
- workspace Git commit and any local modifications;
- exact recipe names, recipe hashes/commits, quantization settings, calibration method, and drafter source/revision if applicable;
- whether vision is included;
- output filename, byte size, SHA-256, and build timestamp;
- runtime configuration and hardware actually tested;
- validation results, context tested, observed memory use, and known limitations.

Do not assume that a license is Apache-2.0 merely because another model in this workspace uses Apache-2.0. The Swift repositories currently identify `swift-open-license-1.0`; inspect its full terms and verify that the planned conversion and private distribution are permitted before uploading. The Inkling and Qwen base repositories identify Apache-2.0, but still include all required notices and source attributions. If license terms are unavailable, ambiguous, or incompatible with the intended publication, do not upload that target; complete the local work that is permitted and report the licensing blocker.

## 9. Reliability and failure handling

- Make builds reproducible and idempotent. Use stable catalog IDs and deterministic output names.
- Use resumable downloads and existing workspace caching where supported.
- Do not re-download or reconvert a verified artifact unnecessarily.
- Keep logs for each model in a dedicated output/log directory. Redact secrets.
- If a build fails, capture the complete relevant error, determine whether it is a source-format, recipe, architecture, hardware, disk, or toolchain issue, and attempt a safe documented alternative.
- Do not modify Radiance source or invent unsupported kernels merely to force a successful build. Any necessary compatibility patch must be isolated, documented, and proven against 2.5.0.
- Do not silently switch to another Radiance version, another source checkpoint, a public repository, multi-GPU inference for the single-card target, or host-RAM weight offload.
- Continue with the other targets after any target-specific failure.

## 10. Final deliverables

The task is complete only when the workspace contains:

1. Reproducible catalog entries and model-specific build notes for all three targets.
2. Locally built `.rad` artifacts for every target that can be built with the available prerequisites.
3. Per-model manifests, model cards, SHA-256 checksums, build logs, and validation evidence.
4. Private Hugging Face repositories containing the validated artifacts and associated metadata for every target whose licensing, build, validation, and credentials permit publication.
5. A final `GOAL-REPORT.md` summarizing each target independently.

The final report must include a concise table with these columns:

| Target | Source revision | Radiance 2.5.0 build | Runtime validation | Single-R9700 status | HF repository | Visibility | Status |
|---|---|---|---|---|---|---|---|

Also include:

- the selected Swift Qwen source and why it was chosen over the alternative;
- the exact single-card quantization strategy for Qwen4 and measured VRAM/context results;
- the behavior/over-refusal assessment for the Swift models, without overstating “uncensored” claims;
- all license decisions and required notices;
- any blocked steps, exact reasons, and the remaining manual prerequisite, if any;
- exact local output paths and remote repository URLs.

Do not finish with a question or request for input. Finish with the evidence-backed status of the three targets.

## Definition of Done

All feasible work has been performed end to end without user interaction. Each successfully published repository is confirmed private. Each published `.rad` artifact has passed the applicable format and runtime checks. Any incomplete target is clearly marked `BLOCKED` with evidence, while all independent targets have been completed as far as the available environment allows.
