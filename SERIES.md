# The 0.5.0 lineage stack

`fnfl/lineage-0.5.0` is this fork's work rebuilt on upstream `v0.5.0` (`765d857`) as a **linear stack of eight
feature commits**. Each commit replays exactly one rung of our historical ladder - the same deltas, in the same
dependency order, that the line was built with on the `v0.4.0` base - merged onto `v0.5.0` with `git merge-file`
(diff3), base = the rung's historical parent.

Why a stack: you can take a prefix of it, or cherry-pick a single feature, without dragging the rest along.
`fnfl/draft-substitution-chain-on-v0.5.0` (the whole delta in one branch) stays published as the record of the
carry; this branch is the version you actually consume.

## The rungs

Flags are listed by their **canonical (s10) names**. Each landed at its own rung under its legacy
spelling (`--fnfl-cascade-*`, `--fnfl-adaptive-*`, `--fnfl-pc`); since s10 the old spellings are
accepted only as deprecated aliases - the full old→new table is in "Renamed switches (s10)" below.

| rung | commit | delta | what it gives you | flags it adds | test in the tree |
|---|---|---|---|---|---|
| s1 | `92bd54b` | 14 files, +1100/−11 | engine state blob: dump / adopt a slot's engine state, so an answered prompt's prefix is kept instead of re-eaten | `--fnfl-state-cache` | `fn/runtime/state_blob.cpp` (host-checked blob format) |
| s2 | `c98eb34` | 25 files, +677/−65 | host embedding table (PLE) placed IQ4_NL -> Q8_0, `ple_row_bytes` 90 -> 170, load gate, plus the IQ3 quant dispatch fix and the perplexity arm | (none) | `fn/kernels/ple/ple_test.cpp`, `fn/kernels/experts/experts_test.cpp` |
| s3 | `8df3540` | 6 files, +174/−7 | expert-profile map_hint fix (IQ3E-Q8D `map_hint 0`, not the −1 sentinel: load-bearing), vocabulary-head Q6_K/Q8_0 dense cases, probe hooks at the head/hc/samp fault sites | (none) | `fn/kernels/dense/dense_test.cpp`, `fn/kernels/experts/experts_test.cpp` |
| s4 | `ea0d3f7` | 20 files, +741/−51 | vision projector host pin + block-stage streaming | `--fnfl-mmproj-host`, `--fnfl-mmproj-host-stream`, `--fnfl-mmproj-host-chunk` | `fn/vision/vision_test_gpu.cpp` |
| s5 | `8d4f126` | 2 files, +57/−5 | vision borrow-arena leak fixes (`unborrow()` frees every non-null arena; `borrow()` records only what it allocated) | (none) | covered by the vision test |
| s6 | `85fbbaa` | 8 files, +565/−31 | draft-step telemetry (d/a ride out of every step) and draft substitution modes off/append/substitute | `--fnfl-draft-chain-ngram`, `--fnfl-draft-chain-mode`, `--fnfl-draft-chain-lead`, `--fnfl-draft-chain-cap`, `--fnfl-draft-chain-min-order` | `fn/runtime/cascade_ngram.h` host-side lookup unit |
| s7 | `9e79ab7` | 15 files, +1369/−8 | adaptive draft depth (default off, bit-identical when off) + the CPU-only draft subset coverage audit tool | `--fnfl-draft-depth-max`, `--fnfl-draft-depth-window`, `--fnfl-draft-depth-margin`, `--fnfl-draft-depth-cooldown`, `--fnfl-draft-chain-adaptive` | `fn/runtime/adaptive_depth_test.cpp`, `tools/adaptive-sim/gen_test.py` |
| s8 | `68f4e53` | 12 files, +1076/−30 | host-built draft chain (mode 3: whole draft prefix from gated lookup links, paying no MTP draft pass) + the band-conditional chain gate | `--fnfl-draft-chain-depth`, `--fnfl-draft-chain-min-gen` | `fn/runtime/cascade_chain_test.cpp` |

| s9 | provenance headers | 56 files, +224 | a four-line authored-or-modified notice at the head of every file this fork line touched | (none) | (n/a) |
| s10 | flag rename | `common/arg.cpp`, `common/fnfl_flag_test.cpp` | our switches speak upstream's vocabulary; the old spellings stay accepted as deprecated aliases | `--fnfl-draft-chain-*`, `--fnfl-draft-depth-*`, `--fnfl-state-cache` | `fnfl-flag-test` |

After the eight feature rungs, three housekeeping commits, each named for what it did:

* `c91804f` repair: the `pf_max_checkpoints` range check in `state_adopt()` and the two tool defaults that still
  spelled paths the way the v0.4.0 line did.
* `224e141` s9: provenance headers on the 56 files this fork line authored or modified (kept as its own commit so it
  can be skipped cleanly).
* `a1feec5` align the resolutions with the published branch's wording, and stamp `NOTICE` / `AUTHORSHIP.json` for
  this branch (1375 upstream files verbatim, 50 modified, 12 added).

## Acceptance: the stack is lossless over code paths

```
git diff --name-only fnfl/lineage-0.5.0 fnfl/draft-substitution-chain-on-v0.5.0 \
    -- fn common tools src server examples include scripts        # -> no output
```

The top of the stack is **byte-identical** to the whole-delta branch `fnfl/draft-substitution-chain-on-v0.5.0` over
every code path: decomposing the carry into eight rungs lost nothing.

That claim was not true on the first pass, and the way it failed is worth recording. The first automated acceptance
check printed "no differing files" while the trees did differ, and the first build died at 63% with
`'pf_max_checkpoints' was not declared in this scope` — a v0.4.0 constant our s1 code still used in `state_adopt()`,
which upstream v0.5.0 removed when the checkpoint book became owners × per_owner. A comment-and-whitespace-insensitive
comparison afterwards found 7 differing files, 3 of them in code lines (wrapping, a local's spelling, and that range
check). The range check was fixed; the other differences were resolved to the published wording so the identity check
is now a plain `git diff` that a stranger can run.

What the stack does **not** carry is everything that is not code: the design records and exported patches
(`design/`), the methodology doc (`docs/methodology/CARRY-V0.5.0-OPEN-QUESTIONS.md`), the raw window records
(`results/out/20261204-carry-{pair,depth}/`) and the carry/ladder tooling. Those live on
`fnfl/draft-substitution-chain-on-v0.5.0` and `fnfl/prod-lineage`.

## Deliberately not carried

* **checkpoint book fairness** (`abfacb8`, `b9e48a6` in the old line): upstream v0.5.0 books checkpoints per owner
  already, so our self-eviction and cross-slot balancing rules have nothing to add. Verified: the carried tree
  contains none of that code either.
* **the `cudaGetDriverEntryPointByVersion` shim** (`698a1cb` + `06a3da3`): net zero. The honest fix is the
  configure-time version guard, which is a separate branch (`fnfl/cudatoolkit-125-guard-on-v0.5.0`) offered upstream.
* **the disclosure-notice commits**: replaced by the one-line machine-generated authorship declaration in PR bodies.

## Where our work collides with upstream's own v0.5.0 changes

These files were touched by both sides and were resolved by hand; each decision is recorded in the rung's commit
message.

| file | collision | what the stack decided |
|---|---|---|
| `fn/runtime/prefill.cpp/.h` | upstream refactored `save()` (bounds check, `size_t` casts, `ck_gdn_steps_` as a vector); our s1 extracts `state_copy_out()` so the state blob reuses the card copy | keep upstream's `save()` shape and casts, add our `state_copy_out()`, size `adopted_index_` in the ctor exactly the way upstream sizes `ck_gdn_steps_` |
| `fn/model/state.cpp` | upstream made "prefill checkpoints (PF1)" a host class unconditionally; our line gated it on a single card | **adopted upstream's placement** (we do not re-gate it), and added our `vision host weights (VIS1B)` class |
| `fn/runtime/runtime.cpp/.h`, `fn/glue/fnfl_glue.cpp`, `fn/fnfl.h` | upstream added the GLFL16 thinking budget to `step()` / the step record at the same lines where our line added `cascade_token`, `subst`, `chain` | one signature and one step record carrying both: `after_draft, cascade_token, subst, chain, think`, and `d/a/chain*` census alongside `think_add/think_forced/think_extra` |

## Building it

The headless route is the one that works on a machine that isn't the lab box:

```
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON \
      -DCMAKE_C_COMPILER=gcc-13 -DCMAKE_CXX_COMPILER=g++-13 \
      -DCMAKE_CUDA_COMPILER=nvcc -DCMAKE_CUDA_HOST_COMPILER=g++-13 -DCMAKE_CUDA_ARCHITECTURES=70 \
      -DCMAKE_CXX_FLAGS="-isystem <cudart-12.8>/include" -DCUDA_cudart_LIBRARY=<cudart-12.8>/lib/libcudart.so \
      -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_BUILD_UI=OFF
cmake --build build -j$(nproc)
```

The cudart pin is needed because the engine resolves `cudaGetDriverEntryPointByVersion`, which requires CUDA runtime
headers 12.5 or newer; `fn/CMakeLists.txt` on this base has no version gate for that (see
`fnfl/cudatoolkit-125-guard-on-v0.5.0`). Building with the prebuilt-UI download enabled fails on today's asset
bucket (see `docs/methodology/CARRY-V0.5.0-OPEN-QUESTIONS.md`).

## Rebuilding the stack yourself

`tools/lineage-ladder/rebuild_series.py` (on `fnfl/prod-lineage`) regenerates it: it cherry-picks each rung's own
commits onto its historical parent, diff3-merges that delta onto the growing series tree, refuses to commit conflict
markers, and finishes with the lossless check above. `--dry` shows the rung plan without touching anything.

## Renamed switches (s10)

Our options were renamed onto upstream's vocabulary so a reader meets one dialect. The old spellings stay accepted,
each alias generated from the canonical option's own handler (same validation, same `params.fnfl` field), and each use
prints one line: `FNFL: --fnfl-cascade-ngram is deprecated, use --fnfl-draft-chain-ngram (same effect, same
validation)`.

| old (still accepted) | canonical |
|---|---|
| `--fnfl-cascade-ngram` | `--fnfl-draft-chain-ngram` |
| `--fnfl-cascade-cap` | `--fnfl-draft-chain-cap` |
| `--fnfl-cascade-mode` | `--fnfl-draft-chain-mode` |
| `--fnfl-cascade-chain` | `--fnfl-draft-chain-depth` |
| `--fnfl-cascade-chain-min-gen` | `--fnfl-draft-chain-min-gen` |
| `--fnfl-cascade-lead` | `--fnfl-draft-chain-lead` |
| `--fnfl-cascade-min-order` | `--fnfl-draft-chain-min-order` |
| `--fnfl-cascade-adaptive` | `--fnfl-draft-chain-adaptive` |
| `--fnfl-adaptive-d` | `--fnfl-draft-depth-max` |
| `--fnfl-adaptive-window` | `--fnfl-draft-depth-window` |
| `--fnfl-adaptive-cooldown` | `--fnfl-draft-depth-cooldown` |
| `--fnfl-adaptive-margin` | `--fnfl-draft-depth-margin` |
| `--fnfl-pc` | `--fnfl-state-cache` |

`--fnfl-mmproj-host`, `--fnfl-mmproj-host-stream` and `--fnfl-mmproj-host-chunk` were left alone: no collision, no
better spelling available.

`fnfl-flag-test` (host only, no card, no model) parses both spellings of all 13 and compares the field, then checks
that a value the canonical option rejects the alias rejects too. Result: `PASS: 0 failure(s)` over 13 parity cases and
6 validation cases.

One deviation from the plan worth knowing: the approved map said "hidden deprecated aliases". This arg API has no
hidden mechanism - `common/arg.h`'s `common_arg` filters by example (`set_examples` / `set_exclude`), and an option not
valid for the current example is not parsed either. So the aliases are visible in `--help` with a `[deprecated: use
...]` prefix, which is the pattern upstream itself uses. The measured surface: `--help` lists 299 options (was 286)
and 513 distinct `--option` tokens (was 478).
