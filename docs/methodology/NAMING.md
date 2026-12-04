# NAMING — internal codenames vs public names

Internal names came from testing paths and window campaigns (`Route B`, `cascade`, `U1`, `P1`,
`J10..J17`, `VIS1B`, `T5b`, `DR1`, `PC1`, `leakhunt`, `wNNN` = measurement window). They are useful
in our own logs and useless to a reader. Public names describe **what the code does**. Patches and
dossiers in this repo use the public names; the internal name is kept in the table so any log,
STATUS section or window record can be traced to the code.

| public name (branch / patch dossier) | internal codename | engine commits | flags / knobs | plain-language description |
|---|---|---|---|---|
| `draft-substitution-chain` | "cascade" (J10-T5b, J10-C, J14, J17) | `0e45560` `088d524` `d501935` `4f0ef70` `f0ea19d` `fb7ed9b` `8d733e7` | `--fnfl-cascade-ngram`, `--fnfl-cascade-mode off\|append\|substitute`, `--fnfl-cascade-lead`, `--fnfl-cascade-min-order`, `--fnfl-cascade-chain-min-gen` | n-gram lookup tokens **substitute** into draft positions the MTP draft pass would otherwise pay GPU time for; chain mode builds the whole draft prefix host-side and runs **zero** MTP draft passes; a band gate enables chain drafting only past a measured tokens-generated knee |
| `adaptive-draft-depth` | J12 / `adaptive-d` | `a9629cf` `e4f8bba` `403b579` | adaptive-depth knobs (default off) | draft length follows observed acceptance instead of a fixed block size |
| `draft-step-telemetry` | J11-M | `f230af0` | `--metrics` | per-draft-step acceptance counters surfaced from the engine's step record into server metrics |
| `checkpoint-fair-share` | J11 "checkpoint book" | `bce230b` `1ebba93` | — | with two server slots (`-np 2`), a slot evicts **its own** oldest checkpoint before stealing another slot's, and balances ownership; fixes the case where one slot's whole resume lineage got flushed and the conversation re-prefilled from zero |
| `vision-projector-host-streaming` | **Route B** / VIS1B | `7891adb` `ef45867` `714f415` `55433fb` | `--fnfl-mmproj-host`, `--fnfl-mmproj-host-stream`, `FNFL_VISION_FP64` | the vision projector stays in host RAM and borrows GPU arena per image run, or one block stage at a time, so image input fits next to a full context on 2x32 GB cards; plus an FP64 encoder self-reference for tests |
| `vision-arena-leak-fixes` | leakhunt | `b29e186` `8d20584` | — | borrow arenas are freed/recorded correctly; long-running vision sessions stopped leaking VRAM |
| `prompt-state-cache` | P1a-P1d / PC1 | `fccd47f` `30b3f11` `4e46403` `3ed61ba` `ba7caf4` | `--fnfl-pc`, `cache_ram_mib` | engine state dump/adopt blob + RAM-budgeted server prompt cache: answered or evicted prompts resume by deepest-prefix match instead of re-prefilling (prod traffic reuses ~92% of prompt tokens on an existing prefix) |
| `ple-host-embedding-table-q8` | U1 | `52f95d9` `679c787` | — | per-layer token-embedding table moved from IQ4_NL to Q8_0 host placement (row 90 -> 170 bytes), with a format-driven host reference test |
| `model-profile-map-hint` | w170 sentinel fix | `3a34078` `d12f1cd` | — | load-bearing `map_hint` sentinel correction for the IQ3E-Q8D tensor map |
| `iq3-quant-dispatch` | IQ3E (w168c/w170) + draft head | `0b25f00` `e1caf9c` | — | IQ3-family quantized files dispatch on the correct kernels; MTP draft-head `output.weight` quantization variant |
| `perplexity-measurement-arm` | ppl arm / DR1 | `da0c330` | `fnfl-drive ppl IDS OUT [real\|dry]` | teacher-forced FP64 cross-entropy perplexity harness that reproduces the donor line's quality bars |
| `draft-subset-coverage-audit` | subset-audit tooling | `e5ef0a3` `fd04ea5` | `tools/subset-audit` | CPU-only audit of draft-subset vocabulary coverage against real request traffic |
| `build-portability` | cudart compat shim | `eae28fb` `a3e1448` `71dc2ff` | — | build against CUDA 12.8 headers natively (shim retired once headers declared the API) |

## Flag names stay as shipped

`--fnfl-cascade-*` is a legacy name from the internal label; renaming flags would break every
existing launch config. Read `cascade` as "draft substitution". If we ever rename, the honest
aliases would be `--fnfl-draft-substitute`, `--fnfl-draft-chain`, `--fnfl-draft-chain-min-generated`.

## Window ids (`wNNN`)

`wNNN` refers to a paired measurement window in our harness (see `tools/window-harness/` and the
pairgate methodology docs). Window ids are cited in commit messages; the corresponding measurement
JSONs are published under `results/`.

## Proposed published branch layout (our fork)

| branch | meaning |
|---|---|
| `fnfl/prod-lineage` | default branch: curated lineage snapshot at the live tip (band-conditional draft gate, `8d733e7`), rooted at upstream `v0.4.0` (`2fc45b8`) |
| `fnfl/draft-substitution-chain` | the headline speculative-decoding family (apply patches 01..06 in order) |
| `fnfl/prompt-state-cache` | P1a-P1d |
| `fnfl/vision-projector-host-streaming` | host-pinned / block-streamed projector + its leak fixes |
| `fnfl/adaptive-draft-depth` | adaptive depth |
| `fnfl/checkpoint-fair-share` | two-slot checkpoint fairness |
| `fnfl/ple-host-embedding-table-q8` | host PLE table at Q8_0 |
| `fnfl/quality-and-quant` | `iq3-quant-dispatch` + `model-profile-map-hint` + `perplexity-measurement-arm` |
| `fnfl/tooling` | probes, telemetry, coverage audit |

The llama.cpp candidate-trial dossier (`patches/dossiers/llama-candidate-trial/`) is a **different
engine tree** and belongs in its own repository, not in branches of this fork.

## On forking at v0.4.0

Upstream tags `v0.1.0 .. v0.5.0` exist and `v0.4.0` points at `2fc45b8` (verified). A GitHub fork
carries the full ref history including tags, so pressing Fork on the default branch does **not**
lose the v0.4.0 base — and our published lineage branch is rooted at that commit regardless. No
need to select a 0.4 branch before forking.
