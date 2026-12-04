# J12: adaptive speculative depth + substitution-gate coupling — design & delivery

Branch `fnfl-spec/adaptive-d` (local only, no push), forked from `fnfl-spec/cascade-subst` tip
`fd04ea5`. Worktree `<internal-notes>/worktree-adaptive`, build dir `build-spec3` there.
Hard rules honoured throughout: prod `:<prod-port>` untouched, no window/orch2 dispatch, no push, all
compiles under `nice -n 19`, existing worktrees (`worktree`, `worktree-metrics`) untouched.
Host-side/CPU-side only: zero device allocations added anywhere (the controller is integer state
on `slot_rt`; the substitution path's zero-device-alloc property is untouched).

STATUS directive: §14 ("implement the adaptive depth or variable length drafter", default-off
knob trio, TIME axis not POSITION axis, anti-overfit law). Sensor: the engine's closed-step
ledger `d/a` from the J11-M metrics-fill already on this branch.

---

## 1. Controller core — `fn/runtime/adaptive_depth.h` (header-only, pure integer, no GPU, no model)

### 1a. Depth controller `adaptive_depth`
Per-slot state (all int64/int32, no floats in the rule path):
- `ema_acc` — EMA×1000 of accepted drafts per closed spec step (the lagging neural-lane quality).
- `ema_wall_ms` — EMA×1000 of the step wall in ms (turns ms prices into per-mille-tokens costs).
- `reach[j]` — persisted EMA×1000 memory of `P(accepted >= j)` per row j (1..4). This is the TIME-axis
  estimate of the marginal rows; it is *not* read from the §6 census — the census only calibrates tests/sim.
- `depth` — policy depth, bounds [1..4] via `depth_or()` (`adaptive_depth.h:28`); 0 → pass the config value
  through unchanged (off semantics).

Row economics (`adaptive_depth.h:37-40`): `k_delta_ms[5] = {0, 0, 1794, 1130, 2460}` — w201 wall prices
(STATUS §6/§10): mean row C = 1.794 ms (row-2 stand-in; its exact marginal was never measured), d2→d3
= +1.13 ms, d3→d4 = +2.46 ms. `row_cost(j) = k_delta_ms[j] * (1000 + ema_acc) / ema_wall_ms`
(`adaptive_depth.h:65-68`) — the price of row j expressed in *accepted tokens per step* (per-mille).
No magic thresholds: every change threshold is this formula evaluated on the slot's own live EMAs.

Decision rule (`observe()`, `adaptive_depth.h:74-123`, called only from `step_leave` on closed steps):
1. **Warmup** (`adaptive_depth.h:98`): no policy change before `window` observations — the first sample
   seeds the EMAs, so an earlier change would chase one step's luck (this fixed the start-transient flapping
   the first test run exposed).
2. **Cooldown** (`adaptive_depth.h:94-97`): `cooldown` spec steps between changes (AIMD spacing).
3. **Drop** (protect the wall, checked first): `reach[nd] + margin < row_cost(nd)` — the last paid row no
   longer earns its price → `d -= 1`.
4. **Raise** (observability-correct, `adaptive_depth.h:105-111`): only when the chain demonstrably used its
   full runway (`reach[nd] >= 950`), its memory says the next row pays for itself
   (`reach[nd] > row_cost(nd+1) + margin`, and the never-probed row must also clear), → `d += 1`.
   A row already probed and found expensive stays out via its persisted `reach` memory — anti-flapping by
   memory, not by a longer cooldown.
Hysteresis band = `--fnfl-adaptive-margin` (per-mille). A change re-arms the cooldown (`adaptive_depth.h:113-118`).

### 1b. Cascade gate coupling (phase-B lite) `adaptive_cascade`
`adaptive_depth.h:125-186`. Per-slot EMAs, integer compares only:
- `ema_hit` = committed hits / fired steps ×1000, `ema_fire` = fired / spec step ×1000. The counters are
  `step_leave`'s own substitute accounting (`runtime.cpp:1244-1252`: `casc_sub` / `casc_sub_hit` with the
  commit rule `s.a >= s.d && (!s.cut || s.n_out > s.d)`) — the same quantities the cascade request line
  prints; observe call at `runtime.cpp:1258-1263`.
- Rule (`adaptive_depth.h:174-183`): `ema_hit < 650` → tighten min-order +1 (≤4);
  `ema_hit >= 850 && ema_fire >= 400` → loosen −1 (≥2); otherwise hold the config order. Bounds [2..4],
  cooldown between changes, warmup = 3 time constants of *fired* samples (`adaptive_depth.h:170` — the
  hit EMA is sampled only on fired steps; sparse firing needs more samples; this killed the gate flapping
  the first test run showed).
- Landing point: `cascade_subst` reads `x.adapt_c.order_or(c_.cascade_min_order)` (`runtime.cpp:584`);
  off, `order_or` returns the config value the shape-init already assigned (`runtime.cpp:353`) — unchanged.

Band provenance (calibration, not magic): prod R2 substitute(3,1) measures fired 45.9 % of spec steps
(§10 w223) → `ema_fire` band 400 sits below it; committed-hit quality 87.1 % (§10) → the strong band 850
sits just under it; the soak's weak bands (deep 0.211 fired) sit under 400. Sim §5 confirms the trio is a
plateau, not a peak (the 650/850 straddle the middling 750 band by ±100).

## 2. Knob table (all default-off/clamped; arg.cpp parsers)

| knob | default | range | parser | field |
|---|---|---|---|---|
| `--fnfl-adaptive-d 0\|1` | 0 (baseline bit-identical) | 0/1 | `common/arg.cpp:4464-4474` | `common/common.h:452`, `fn/fnfl.h:51`, `fn/runtime/runtime.h:153` |
| `--fnfl-adaptive-window N` | 64 (EMA time constant, spec steps) | 8..512 | `common/arg.cpp:4476-4485` | `common/common.h:453` |
| `--fnfl-adaptive-cooldown M` | 64 (steps between changes) | 4..512 | `common/arg.cpp:4487-4496` | `common/common.h:454` |
| `--fnfl-adaptive-margin N` | 50 (EV hysteresis band, per-mille = 0.05 accepted tokens) | 0..400 | `common/arg.cpp:4498-4507` | `common/common.h:455` |
| `--fnfl-cascade-adaptive 0\|1` | 0 (gate order = config exactly) | 0/1 | `common/arg.cpp:4509-4519` | `common/common.h:456` |

Glue copy `fn/glue/fnfl_glue.cpp:421-425`; server→engine copy `tools/server/server-context.cpp:707-711`.
Launch header prints the policy shape (`runtime.cpp:474-492`). Margin default 50 sits on the sim plateau §5
(and the anti-overfit law: coarse; a 100 band would block *every* down change at the prod accept shape too).

## 3. Engine integration — `fn/runtime/runtime.cpp`
- Neural-alone lane: `const int32_t spec_d = x.adapt_d.depth_or(c_.spec_d);` (`runtime.cpp:1137`) feeds
  the append gate and `runtime::step`.
- Joint lane eligibility uses the slot's `dk` (`runtime.cpp:1332-1335`); the shared joint draft round runs at
  the shallowest member's policy depth `dd` (`runtime.cpp:1360-1365`; off: every member is `c_.spec_d`, so
  `dd` is unchanged); per-member fallback draft `dk` (`runtime.cpp:1403-1404`); joint-off alone fallback
  `dk` (`runtime.cpp:1502-1504`). Off ⇒ every one of these equals `c_.spec_d` exactly: baseline semantics.
- Observation rides the closed step: `step_leave` (`runtime.cpp:1256-1263`), gated on `kind == 2` (speculative
  steps) and the two switches; feeds `s.d` (depth actually run), `s.a` (accepted), `s.wall_s` (step wall).
  The controllers observe *after* the step closed — lagging indicators only, never mid-round decisions.
- Substitution path: unchanged dataflow; the gate order just comes from `order_or` (`runtime.cpp:584`).
  Zero device allocations added (the controller is plain int64 state inside `slot_rt`, `runtime.h:546-548`).

## 4. Telemetry (host-side only)
- Per-request line (engine, own line so existing parsers are untouched, the J10 cascade-line precedent):
  `FNFL adaptive: policy window/cooldown/margin; d used, speculative steps 1..4 histogram; policy changes:
  spec_d N, cascade gate M` — `runtime.cpp:664-678`; per-request counters reset at `runtime.cpp:680-684`
  (the EMAs/reach/cooldown memory deliberately persists across requests — it *is* the lagging estimate).
- `/metrics` (server-side, from the step ledger; zero and absent while off):
  `fnfl_adaptive_d_hist{1..4}` + `fnfl_adaptive_changes_total` — fields `tools/server/server-common.h:386-390`,
  emit via the prometheus /metrics lines `tools/server/server-task.cpp:1661-1673` (`llamacpp:fnfl_adaptive_d_hist{d=1..4}`
  + `llamacpp:fnfl_adaptive_changes_total`; same emission condition as the J11-M per-position precedent:
  the keys never appear while off ⇒ byte-identical /metrics vs baseline) (`llamacpp:fnfl_adaptive_d_hist{d=1..4}`, `llamacpp:fnfl_adaptive_changes_total` — same emission condition), per-slot accumulators `tools/server/server-context.cpp:119-124`, filled from
  `apply_step` (`server-context.cpp:1975-1983`; a spec_d transition in the ledger == a policy change),
  request-end merge `server-context.cpp:2932-2936`, cleared on slot reset (`server-context.cpp:156-160`).

## 5. Calibration (soak-driven, anti-overfit law)
Source of truth: `out/20261203-live-soak/soak.json` (84 live post-cutover requests; 77 multi-step:
acc_step quartiles 1.788/2.094/2.349, mean 2.113, max 2.969; wall mean 14.64 ms) + census §6 marginals
(row2 0.75 / row3 0.50 / row4 0.32 → conditional continuations q2 0.815, q3 0.667, q4 0.640).
Economics sanity the rule reproduces at the prod shape (wall 14.64 ms, ema_acc 2110):
row3 price ≈ 1130·3110/14639 ≈ 0.24 accepted-tokens/step vs row-3 reach 0.50 → holds d3 (prod optimum,
§6/§10); row4 price ≈ 2460·4450/14200 ≈ 0.77 vs census row-4 marginal 0.32 → row4 correctly rejected;
a max-accept chain (runway fully used, row4 ~0.45-0.64) → one probe, one drop back (settles d3).

Simulator `tools/adaptive-sim/sim.py` (faithful Python port of the header's integer rules; profiles
`soak_low/soak_prod/soak_high/soak_max` from the real quartiles through the §6 tail, `stress_flat` synthetic
stress below any soaked band — synthetic rows are comparability bridges, NOT policy inputs, per §14).
Grid margin {25,50,100,150,200} × window {32,64,128} × cooldown {32,64,128}, 3 seeds × 500 steps/band.
Plateau criteria (all must hold): real bands final d=3 with 0 changes; max band 1-3 changes settling d=3;
stress band drops below 3 (≤4 changes); cooldown gap never violated; ≥50 % of grid neighbours also plateau.
Result (`sim_results.json`): **15/45 settings plateau-robust; the default (margin 50, window 64,
cooldown 64) sits in the plateau centre with 14/17 robust neighbours** — chosen as default; margin 25 is the
plateau's wide edge (kept as a soak-variant to try, NOT re-tuned to it). Gate runs reproduce the §10/§19
shapes: prod-quality hit stream loosens 3→2 exactly once, xdeep-like once, weak stream tightens 3→4 once.
Soak-based calibration plan going forward (operator law): keep adaptive OFF in prod while the current soak
ends; the paired-window protocol (§14/§10 doctrine) is the only causal instrument — arm
`--fnfl-adaptive-d 1 --fnfl-adaptive-margin 50` on a window arm only, read the per-request
`FNFL adaptive:` lines + `/metrics fnfl_adaptive_*` counters, and accept only if a paired window on real
stems shows tg/step ≥ baseline with changes bounded (the sim plateau is calibration, not proof).

## 6. Unit tests — `fn/runtime/adaptive_depth_test.cpp` (generated table: `tools/adaptive-sim/gen_test.py`)
CPU-only, no GPU, no model, no llama libs. Registered `fn/CMakeLists.txt:174-181` as
`fnfl-adaptive-test` (EXCLUDE_FROM_ALL, like the `fnfl-safety` precedent). Standalone run
(`nice -n 19 g++ -std=c++17 -O1 -Wall -Wextra -I.`): **934 pass / 0 fail, rc=0**
(`out/20261203-adaptive-d/test_results.txt`). Proves the three required properties:
(a) off == baseline: `depth_or`/`order_or` pass config values through, `observe` is a no-op, counters stay zero
    under identical streams, and on/off streams of the same generator diverge only where the policy acts;
(b) convergence without flapping: every real band ends on d3 with zero changes, max band exactly 2 changes
    (probe up, drop back), stress ≤3, all change gaps ≥ cooldown, bounds [1..4] never breached;
(c) economics sanity: low/stress streams drop d (to 2/1), soak bands hold d3, max-accept probe self-cancels.
First test run caught two real controller defects, both fixed and documented in the header: an off-by-one in
the row-price table indexing, and single-sample EMA seeding causing start-transient flapping (warmup gate;
the gate coupling additionally needs 3 time constants of fired samples).

## 7. Build
`build-spec3` in `worktree-adaptive`, configured with the STATUS §7 quartet verbatim (gcc-13/g++-13,
nvcc + g++-13 host, arch 70, cudart-12.8 trio, ninja from 1cat-llm venv) **plus** the critical
`-DCMAKE_CXX_FLAGS="-isystem ~/opt/cudart-12.8/include"` **plus the pinned UI archive rails**
`-DLLAMA_UI_ARCHIVE=~/workspace/llms/forks/fnfl-v100/build-fnfl/tools/ui/dist.tar.gz`
(sha256 `42ba6aeead25733fcf328f03d014776cb41857121ca6c7400bd35336ac28bb22` verified)
`-DLLAMA_UI_ARCHIVE_SHA256=42ba6aee...` `-DLLAMA_UI_HF_BUCKET=`; the UI asset gate reddened take 1 (STANDARD §7
first-red rule as predicted), then the dist tree was staged from the pinned archive **and the stub trio +
version.json seeded** (`bundle.stub.css`, `bundle.stub.js`, `workbox.stub.js`, `version.json` from
`build-iq3e/tools/ui/dist`) with the matching `.ui-stamp` (`local|42ba6aee...`) so later takes skip any fetch; built `nice -n 19 cmake --build build-spec3 -j 8`.
Result (final takes, `build_log.txt` in this dir): take 1 reddened exactly as §7 predicts (asset gate,
HF download path); reconfigured with the pinned archive rails, staged + seeded dist, rebuild →
`BUILD_RC=0`; `UI: embedded 76 assets`; binary `build-spec3/bin/llama-server` (shared-lib layout, same as
build-spec2's prod binary); `--help` lists all five J12 knobs; registered cmake target
`cmake --build build-spec3 --target fnfl-adaptive-test` compiles, links and runs 934/934 green
(needed a `target_include_directories(... ${CMAKE_SOURCE_DIR})` — repo-root include path, second commit
`e4f8bba`). Prod (`:<prod-port>`, build-spec2, worktree, worktree-metrics) untouched throughout; nothing pushed.

## 8. Deliverables map
- controller: `fn/runtime/adaptive_depth.h` (new)
- engine wiring: `fn/runtime/runtime.cpp` (`J12` sites listed §3), `fn/runtime/runtime.h:23,148-157,546-548`
- knobs: `common/arg.cpp:4464-4519`, `common/common.h:452-456`, `fn/fnfl.h:48-55`, `fn/glue/fnfl_glue.cpp:421-425`
- telemetry: §4 file:line set
- tests: `fn/runtime/adaptive_depth_test.cpp`, `fn/CMakeLists.txt:174-181`, `test_results.txt`
- sim: `tools/adaptive-sim/sim.py`, `tools/adaptive-sim/gen_test.py`, `sim_results.json`
- patch: `adaptive-d.patch` (`git diff fnfl-spec/cascade-subst..HEAD` of `fnfl-spec/adaptive-d`)
- branch tip hash: `TIP.txt`
