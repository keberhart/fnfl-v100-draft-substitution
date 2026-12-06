# Our fnfl-v100 line — production hardening + measurement record

Fork of [bitexploder/fnfl-v100](https://github.com/bitexploder/fnfl-v100) (MIT; upstream LICENSE
and AUTHORS preserved). Our lineage diverges at upstream **v0.4.0** (`2fc45b8`, tagged) and runs in
production on a pair of Tesla V100 32 GB cards (no NVLink). Upstream has since published v0.5.0; a
forward-carry pass is separate work, not assumed.

Published target (created 2026-12-04): **`keberhart/fnfl-v100-draft-substitution`**, a public fork of
`bitexploder/fnfl-v100`. Our work lives on branch `fnfl/prod-lineage`; the fork's `main` branch is
upstream v0.5.0 untouched, so the fork keeps a clean path for forward-carry and for pull requests
back upstream. The repository description ("About") and the README banner on our branch carry the
same summary.

**Naming:** our internal work used test-path codenames (`Route B`, `cascade`, `U1`, `J10..J17`,
`leakhunt`, `wNNN`). Published names describe what the code does; `docs/methodology/NAMING.md` maps
each public name to its codename, commits and flags.

## What we changed

| feature | what it does | flags |
|---|---|---|
| `draft-substitution-chain` | n-gram lookup tokens substitute into draft positions the MTP draft pass would otherwise pay GPU time for; chain mode builds the whole draft prefix host-side with **zero** MTP draft passes; a band gate turns it on past a measured knee | `--fnfl-draft-chain-ngram`, `--fnfl-draft-chain-mode off\|append\|substitute`, `--fnfl-draft-chain-min-gen` |
| `prompt-state-cache` | engine state dump/adopt blob + RAM-budgeted server prompt cache: answered/evicted prompts resume by deepest-prefix match instead of re-prefilling (our prod traffic reuses ~92% of prompt tokens on an existing prefix) | `--fnfl-state-cache`, `cache_ram_mib` |
| `checkpoint-fair-share` | with two server slots, a slot evicts its own oldest checkpoint before stealing another slot's — fixes a whole resume lineage getting flushed and the conversation re-prefilling from zero | — |
| `vision-projector-host-streaming` | vision projector stays in host RAM and borrows GPU arena per image run, or one block stage at a time, so image input fits beside a full context | `--fnfl-mmproj-host`, `--fnfl-mmproj-host-stream` |
| `vision-arena-leak-fixes` | borrow arenas freed/recorded correctly; long-running vision sessions stopped leaking VRAM | — |
| `adaptive-draft-depth` | draft length follows observed acceptance instead of a fixed block size | default off |
| `ple-host-embedding-table-q8` | per-layer token-embedding table moved IQ4_NL -> Q8_0 host placement (row 90 -> 170 bytes) | — |
| `iq3-quant-dispatch`, `model-profile-map-hint` | IQ3-family quantized files dispatch on the correct kernels; draft-head output-weight quantization variant; load-bearing profile map-hint sentinel fix | — |
| `perplexity-measurement-arm`, `draft-step-telemetry`, `draft-subset-coverage-audit` | teacher-forced FP64 perplexity harness reproducing the donor line's quality bars; per-draft-step acceptance counters in server metrics; CPU-only draft-vocabulary coverage audit | `--metrics` |

## What's in the repo

- `patches/features/<name>/*.patch` - the features above, as ordered patch dossiers (apply order
  in each dossier's directory listing).
- `patches/dossiers/llama-candidate-trial/` - a **different engine tree**: our separate
  llama.cpp-mainline program (CUDA backend swap, capacity-based graph reuse, fused-dispatch hunks,
  probe tooling). Kept here as a dossier; belongs in its own repository.
- `docs/methodology/NAMING.md` - public name <-> internal codename <-> commits <-> flags.
- `docs/methodology/PATCH-INVENTORY-CONSOLIDATED.md` - the ledger: three verified engine lineages,
  what landed where, and the rejected/reverted register.
- `docs/methodology/*-status.md` - workstream records (speculative decoding, scheduling) with the
  experimental design and cutover evidence.
- `tools/harness/`, `tools/window-harness/`, `tools/census/`, `tools/numa-probe/` - A/B parity
  harness, quick gate, md5-pinned build recipes, paired-window ("pairgate") replay scripts,
  quant/acceptance census, NUMA and thread-placement probes.
- `results/` - the measurement record as produced by those harnesses (acceptance census JSONs, live
  soaks, VRAM forensics, phase-0 exploration).

## Headline measured results

- **Host-built draft chains beat a fixed gate.** Running chain drafting ungated outperformed the
  fixed 3-of-1 gate configuration on paired windows: +9.98 (mid band, t+4.9) and +4.84 (deep band,
  t+6.7), with a 12.26% shorter soak cycle; the gate protected no real short-context cost (measured
  3x). Live in production since 2026-12-04.
- **Substitution drafting pays.** Substituting lookup tokens into draft slots measured materially
  positive across bands; acceptance census, adaptive-depth arms and VRAM forensics are in `results/`.
- **Methodology is published, not asserted.** Every number above comes from paired windows
  ("pairgate") with a replay battery, so results are reproducible from `tools/` + `results/`.

## Production binary provenance (tree state verified 2026-12-06; UPDATED same day after the w242 cutover)

The binary production serves is carried into this publication **by git branches and commits, not by
a directory copy**. Since the 20261206 w242 cutover (program STATUS J6), production (`:8888`) serves
`~/workspace/llms/forks/fnfl-v100/build-series/bin/llama-server` md5 `e37f4ebb9f2db8c7482c886d3afbb4db` -
the 0.5.0-lineage build, i.e. `llama.cpp v0.5.0 + the ten-rung fork stack` (`fnfl/lineage-0.5.0`), built from
the `~/workspace/llms/forks/fnfl-v100` worktree. The PRE-cutover incumbent was `~/v100/fnfl-speculative/worktree-chain`
(clone of gitea `papa/v100-fnfl`, branch `fnfl-spec/cascade-chain`, `build-chain/bin/llama-server` md5
`50d9f463c38b804cbd1fc964cc65d0f6`), still reachable via the rollback snapshot
`~/config/llama-launch/flash-iq3.json.pre-cutover050-20261206-151456`. The publish dir under `~/v100/publish/`
carries **no** copy of either tree (`ls -l ~/v100/publish/series-0.5.0/worktree*` is empty by design
after the 2026-12-06 audit: a stale "directory copy" claim did not match the filesystem, and no
move to a `113-fnfl-cascade-chain-integration` path was ever executed). What the published
branches must match is the **commit lineage** - `fnfl/lineage-0.5.0` is the cherry-pickable re-cut
of the engine line onto `v0.5.0`, and the live production binary is now a build of that lineage - not the
directory layout. Future carries continue to go through git; do not create a directory copy under
`~/v100/publish/`, and do not relocate `worktree-chain`: the rollback lineage's `binary` path resolves through it.

## Attribution

Model/engine credit to bitexploder and the upstream authors. We also track and learn from
`apschaefer/fnfl-v100-cpuvision-ablit` (host-CPU vision encoder, independently solving the same
vision-headroom problem we solved with projector host-streaming), `random25252/fnfl-v100` (IQ3_S
support, GPU-to-GPU write-collapse fixes), and the pentacoxian/warabii llama.cpp patch line, which
was our production server before the fnfl-v100 cutover. No commits are shared between those lines
and ours; where we adopted an idea, it is ported and credited.

This is a curated snapshot publication: our private development history stays on our own
infrastructure, and nothing here should be read as an official upstream release.
