# The 0.5.0 lineage stack

`fnfl/lineage-0.5.0` is this fork's work rebuilt on upstream `v0.5.0` (`765d857`) as a **linear stack of eight
feature commits**. Each commit replays exactly one rung of our historical ladder - the same deltas, in the same
dependency order, that the line was built with on the `v0.4.0` base - merged onto `v0.5.0` with `git merge-file`
(diff3), base = the rung's historical parent.

Why a stack: you can take a prefix of it, or cherry-pick a single feature, without dragging the rest along.
`fnfl/draft-substitution-chain-on-v0.5.0` (the whole delta in one branch) stays published as the record of the
carry; this branch is the version you actually consume.

## The rungs

| rung | commit | delta | what it gives you | flags it adds | test in the tree |
|---|---|---|---|---|---|
| s1 | `92bd54b` | 14 files, +1100/−11 | engine state blob: dump / adopt a slot's engine state, so an answered prompt's prefix is kept instead of re-eaten | `--fnfl-pc` | `fn/runtime/state_blob.cpp` (host-checked blob format) |
| s2 | `c98eb34` | 25 files, +677/−65 | host embedding table (PLE) placed IQ4_NL -> Q8_0, `ple_row_bytes` 90 -> 170, load gate, plus the IQ3 quant dispatch fix and the perplexity arm | (none) | `fn/kernels/ple/ple_test.cpp`, `fn/kernels/experts/experts_test.cpp` |
| s3 | `8df3540` | 6 files, +174/−7 | expert-profile map_hint fix (IQ3E-Q8D `map_hint 0`, not the −1 sentinel: load-bearing), vocabulary-head Q6_K/Q8_0 dense cases, probe hooks at the head/hc/samp fault sites | (none) | `fn/kernels/dense/dense_test.cpp`, `fn/kernels/experts/experts_test.cpp` |
| s4 | `ea0d3f7` | 20 files, +741/−51 | vision projector host pin + block-stage streaming | `--fnfl-mmproj-host`, `--fnfl-mmproj-host-stream`, `--fnfl-mmproj-host-chunk` | `fn/vision/vision_test_gpu.cpp` |
| s5 | `8d4f126` | 2 files, +57/−5 | vision borrow-arena leak fixes (`unborrow()` frees every non-null arena; `borrow()` records only what it allocated) | (none) | covered by the vision test |
| s6 | `85fbbaa` | 8 files, +565/−31 | draft-step telemetry (d/a ride out of every step) and draft substitution modes off/append/substitute | `--fnfl-cascade-ngram`, `--fnfl-cascade-mode`, `--fnfl-cascade-lead`, `--fnfl-cascade-cap`, `--fnfl-cascade-min-order` | `fn/runtime/cascade_ngram.h` host-side lookup unit |
| s7 | `9e79ab7` | 15 files, +1369/−8 | adaptive draft depth (default off, bit-identical when off) + the CPU-only draft subset coverage audit tool | `--fnfl-adaptive-d`, `--fnfl-adaptive-window`, `--fnfl-adaptive-margin`, `--fnfl-adaptive-cooldown`, `--fnfl-cascade-adaptive` | `fn/runtime/adaptive_depth_test.cpp`, `tools/adaptive-sim/gen_test.py` |
| s8 | `68f4e53` | 12 files, +1076/−30 | host-built draft chain (mode 3: whole draft prefix from gated lookup links, paying no MTP draft pass) + the band-conditional chain gate | `--fnfl-cascade-chain`, `--fnfl-cascade-chain-min-gen` | `fn/runtime/cascade_chain_test.cpp` |

## Acceptance: the stack is lossless

Comparing the top of the stack against `fnfl/draft-substitution-chain-on-v0.5.0` over the code paths
(`fn common tools src server examples include scripts`) returns **no differing files**: decomposing the carry into
eight rungs lost nothing.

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
