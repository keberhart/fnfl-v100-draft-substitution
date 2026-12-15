# SERIES-0.6.0 — the rung map of the 0.6.0 production line

Branch `fnfl/lineage-0.6.0`. Base: the real upstream release commit **v0.6.0 = `78e73dc`** (tagged by
upstream 2026-12-11). Our line is **13 commits** on top of it, cut 2026-12-13, head `cd1a53e`.
Total delta vs the tag: **36 files, +5,544 / −1,966**.

The production binary serving our box today was built at **`cd1a53e`** (binary md5
`6c23f3fdfcd5188b0e7a50f037ff5ca8`) and installed on 2026-12-14 through a gated install-verify window
(see `MEASUREMENTS-0.6.0.md`, table D). Everything after `cd1a53e` on this branch is documentation.

Read this together with `ABSORPTION-V0.6.0.md`: most of what this fork wrote in the 0.5.0 era is now
*upstream's own code*, so this ladder carries only what upstream did **not** absorb.

## Rungs

| # | commit | delta | what it gives you | flags it adds | test in the tree |
|---|---|---|---|---|---|
| r1 | `632e65c` | 5 files, +475/−1 | re-lands the anti-loop core onto v0.6.0: a cycle brake carried in the draft-chain header (default-off callback; upstream's chain stays byte-identical when off) + the draft-veto header | (none yet) | `fn/runtime/cascade_cycle_test.cpp`, `fn/runtime/cascade_veto_test.cpp` (CPU-only, green on the tag tree) |
| r2 | `e1b26db` | 4 files, +223/−5 | wires the veto into **every** engine lane (single-slot step, joint members, the verify lane through a new `step_close_cut` close, the alone fallback), a one-step veto cooldown checked in the chain/substitute hooks and cleared in `step_leave`, the draft-subset book built in `engine::init`, the cycle brake wired through a per-engine scratch ledger tail (window 0 = no callback = byte-for-byte tag chain behavior), and the per-request census fields + settings-line suffixes printed only when armed | (none yet) | same CPU suites |
| r3 | `da8fb04` | 6 files, +97 | arms the two anti-loop knobs end to end: flag registry, `params.fnfl` + `engine_config` fields (default-off), `fnfl_load_params` copy, server metric gauges and Prometheus lines | `--fnfl-draft-chain-veto off\|subset`, `--fnfl-draft-chain-cycle-window 0..4096` (deprecated aliases `--fnfl-cascade-veto`, `--fnfl-cascade-cycle-window`) | `fnfl-veto-test`, `fnfl-cycle-test` CMake CPU targets |
| r4 | `7a9af1d` | 15 files, +497/−16 | two-card completion-wait backoff: per-deque wait state, an adaptive mode, a pure decision function (`wait_policy::plan()`), and census counters for waits/backoffs | `--fnfl-wait-backoff`, `--fnfl-wait-quiet-s`, `--fnfl-wait-quiet-slab`, `--fnfl-wait-slab-tight`, `--fnfl-wait-backoff-limit` (adaptive mode 1 default) | `fnfl-wait-test` CPU-only target, wired into `test-fnfl` |
| r5 | `9c6e6f9` | 5 files, +495/−1 | NUMA node CPU placement knobs: serving-side and HTTP-side placement, default-off, with a load-time witness line `FNFL cpu placement: engine ... http ...` | `--fnfl-engine-node`, `--fnfl-http-node` | `fnfl-node-test` 4-link audit, wired into `test-fnfl` |
| r6 | `971a95f` | 2 files, +12/−2 | settings-line witness for the HTTP task-queue pool size, so a pool-size change is provable from the boot line instead of inferred | (none new; witnesses `--threads-http`) | — |
| r7 | `495dd7e` | 2 files, +162/−44 | widens the grouped experts ladder to the formats our production asset actually stores: gate_up routes IQ2_XXS / IQ2_XS / IQ2_S / IQ3_XXS / IQ3_S, down routes IQ4_NL / Q2_0; fail-closed validation guards at both dereference sites; calibrated table rungs outside these routes become non-executable | (none) | guard validation compiled CPU-side in the ladder header |
| r8 | `ea51d9f` | 1 file, +26/−25 | embeds the 20261209 ladder calibration (3558 entries) and gates the measured table on the calibrated file's identity: the ladder applies to the deployment's own raced file, format-keyed lookup stays fail-closed | (none) | — |
| r9 | `df6c164` | 1 file, +2/−1 | makes that calibration gate read the target's first shard (`model::files[0]`) — the v0.6.0 model type has no `model::path()` | (none) | — |
| r10 | `ed24335` | 1 file, +2753/−2677 | stages the 20261210 experts placement table (3634 entries) as the carry baseline: the EX1-era picks are load-bearing for the production asset's placements | (none) | load gate |
| r11 | `9986b71` | 2 files, +54/−24 | makes the PLE host table **asset-driven**: it reads the file tensor's own row format, accepting IQ4_NL (upstream's asset: 32 values a block, 18 bytes a block, 90 bytes a row) or Q8_0 (ours: 34 bytes a block, 170 bytes a row), both at 160 values a row, and refuses any other table format fail-closed with the file's type, shape and byte count in the message; the gathered row's block bytes and the prefetch ranges follow the read format | (none) | fail-closed refusal path is exercised by the load gate |
| r12 | `9d49f21` | 1 file, +1/−1 | carries the fork's host-table placement for the production asset: the generated placement table pins the host tensor at Q8_0 (54.4 GB stored regime, as production serves it) | (none) | load gate |
| r13 | `cd1a53e` | 1 file, +9/−3 | lets the loader's host-layout guard take the host table in either row format the gather can read — it refuses a host tensor whose file format is neither Q8_0 (170 bytes a row) nor IQ4_NL (90), and otherwise takes the file's format, rows, shape and bytes as placed, read in place with no conversion, bound straight from the file mapping | (none) | load gate |
| r14 | provenance headers | see `NOTICE` / `AUTHORSHIP.json` | a four-line authored-or-modified notice at the head of every file this fork line touched | (none) | `tools/authorship-stamp/verify_published_tree.py` |

## Deliberately NOT on this ladder

- **expert-profile map_hint** (the 0.5.0 line's s3): upstream renamed that surface. Semantics are being
  re-verified against upstream's profiles code before re-landing; until then this branch does not carry it.
- **QUANTRANK-HYBRID quant profile** and its re-tuned ladder statics: held until the quant program is
  re-run on the 0.6.0 base (decision recorded 2026-12-13).
- Everything upstream already absorbed — do **not** re-port it (see `ABSORPTION-V0.6.0.md`).

## Build

`cmake -B build -DGGML_CUDA=ON` on the tree as published, then `cmake --build build --target
llama-server llama-cli`, with the CUDA 12.8 runtime library path exported. The CPU suites that prove
the fork-only code run without a GPU: `cmake --build build --target fnfl-veto-test fnfl-cycle-test
fnfl-wait-test fnfl-node-test fnfl-chain-test`. Upstream's own configure-time CUDA-header guard (which
this fork contributed) fails the build early on an older CUDA runtime — that guard is upstream code now.
