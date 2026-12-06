# fnfl-scheduling — STATUS

> Note (2026-12-06): flag spellings in this dated record are pre-rename. `--fnfl-cascade-*` / `--fnfl-adaptive-*` / `--fnfl-pc` are now the canonical `--fnfl-draft-chain-*` / `--fnfl-draft-depth-*` / `--fnfl-state-cache` (ladder rung s10); the old spellings remain deprecated aliases - see docs/methodology/NAMING.md.


**STATE: LIVE** | as_of: 2026-12-03 15:0x UTC | prod untouched this session (no windows run; window DRAFTED and HELD on operator hold).

**RESUME / OPERATOR RULING 2026-12-03**: option **B** authorized — E1 (endpoint-heavy,
prod-LOG-based measurement, no prod-down) + E2 (branch draft + build + CPU arming tests, dispatch-
ready only). Context: J12 adaptive-harvest samples are being built; prod must stay up. **E3 kept in
plan as low-hanging fruit** (operator: "capture at some point"). Nothing prod-affecting without a
further explicit ruling.

### Plan of record (ruling B)

| step | what | state | prod-down? |
|---|---|---|---|
| E1 | Baseline CPU-spin vs GPU-wait split of inter-token time from prod server-log request lines + census tool (era-gated, banded) | RUNNING parent-side §4 | No (read-only) |
| E2 | Draft branch `fnfl-sched/wait-policy` off adaptive-d@403b579: knobbed wait-backoff on the 2-card path (default-off, off==prod exactly), unit + build + arming tests | **LANDED+GATED §5** (gate flaw ruled: drop ex_service term; fix rides follow-up commit) | No (build/CPU only) |
| E3-followup | One child: ex_service gate fix + `--fnfl-engine-node`/`--fnfl-http-node` knobs (§6.1 design) on same branch, rebuild, tests | **LANDED+GATED §7** (deeefec on gitea; mechanism live-proven CPU-side via tools/numa-probe) | No |
| E3 | NUMA: bind ENGINE threads to node1 CPUs; RAM policy stays `prefer:1` (overflow-tolerant). **OPERATOR ENDORSED E3b SHAPE 2026-12-03** ("exactly the correct shape"): engine threads -> node1, HTTP pool -> node0. Launcher `--cpunodebind=1` DEMOTED (see §6): blanket mask + engine pins proven to escape it | **LANDED+GATED §7** (knobs on `fnfl-sched/wait-policy`) | engine knob = windowed; no prod change without ruling |
| W-A | Option-A window draft: `w227_sched_pair.sh.draft` (R0 control / R1 node split / R2 wait backoff) + PAIRGATE-SCHED law + `pairgate-sched-replay.sh` battery | **DRAFTED+GATED §9; HELD** - lab decision required to promote/dispatch | Planned ~25-35 min; **NOT dispatched** |
| E4/E5 | Expert-pool LLC sub-pools / tree wake-ups | PARKED until cache-on shape | — |
| E6 | CUDA stream vruntime | PARKED (needs profiling evidence) | — |

## 1. Seed verified inventory

* `docs/Optimizing LLM Inference Scheduling.pdf` (155,247 B, mirror 296 lines) — Gemini chat log
  2026-12-01, the seed "brief overview". Four named mechanisms (CAS/LLC sub-pools; scx_lavd
  spin/futex + tree wake-ups; atomic work-stealing chunking; CUDA stream vruntime prioritization)
  with C/C++ sketches; its own priority order: instrument first, then #2+#1, then #3, then #4.
  Full digest in README; per-mechanism engine mapping pending §3 (exploration child running).
* Engine clone: `~/workspace/llms/forks/fnfl-v100` (branch `prod/iq3e-lineage` checked out per
  census-era drift note; verified `git log` tip `4a21df7`). Production serves
  `<internal-notes>/worktree-adaptive/build-spec4` @ `fnfl-spec/adaptive-d@403b579`
  (md5 `a27f2893647e540ebdce83b5350a60fc`) per `~/HUB/START-HERE.md` 2026-12-03 13:03Z.
* Box ground facts for this project (from START-HERE, verify live before use): 2 NUMA nodes,
  both V100s on node 1; prod launched `numactl --preferred=1`; prod shape `-np 2 -c 376832`;
  no NVLink between the V100 pair (SYS/NODE cross-socket).

## 2. Open bars / constraints

* `-np 2` is a very small thread pool — several of the chat log's ideas target large worker pools;
  their payoff here must be measured, not assumed (candidate for a threads-batch / higher-np
  probe arm inside a window).
* GPU-offloaded decode means the CPU scheduler sits on: graph setup, H2D/D2H staging, sampling +
  MTP/cascade draft chain, tokenization — the actual hot path share is unmeasured on this box.
* Any patch = default-off `--fnfl-*` knob, windowed A/B; instrument before patching.

## 3. Exploration report (engine map + ranked experiments)

Exploration child closed 2026-12-03 13:35Z (deleg_62740ca3; transcript
`~/.hermes/cache/delegation/live/deleg_62740ca3/task-0.log`). Parent verified the load-bearing
claims live before landing: `FNFL (C1): no backend` comment present (`git show
prod/iq3e-lineage:ggml/src/CMakeLists.txt` line 431); no `ggml/src/ggml-cpu` tree on either
branch; zero `--numa` / `pthread_cond_broadcast` hits in the fork; prod pid 120415 cmdline read
live (no expert-cache flags; cascade+adaptive-d present, matches START-HERE);
`numactl --preferred=1` in launcher JSON via jq; `done{t_begin,t_start,t_end,t_logits}` confirmed
at `fn/kernels/round/round.h:117-120`; expert pool pinning confirmed
(`experts_cpu.cpp:498 pthread_setaffinity_np`, park_ms at 437).

### 3.1 Structural finding (the big one)

**The literature targets a llama.cpp that does not exist in this fork.** FNFL has no ggml CPU
compute backend: ggml is the shell's CPU library only (types, GGUF, reference quantizers); FNFL
runs its own kernels in `fn/`; ggml-cuda is not built. No `ggml_threadpool_new`, no static row
slicing, no condvar wakes in ggml/ — `ggml_threadpool_params` (ggml.h:1040-1055) is vestigial.
"Port the snippet" efforts against `ggml-cpu.c` would be 100% wasted effort.

The real schedulable CPU constructs are: (a) the **decode thread's mapped-host spin/backoff loop**
(`fn/runtime/target.cpp:1183-1262` `target::wait`: completion records in mapped host memory polled
at memory speed, raw `_mm_pause` on 2 cards; 1-card `quiet` mode has bounded backoff — 64 pause
checks then nanosleep doubling 5->50 us, `PR_SET_TIMERSLACK=1us`, stream-error query <= every
200 us); (b) the **CPU expert pool — dormant in steady prod decode** (verified: no
`--fnfl-cached-tp/--fnfl-kv-host/--fnfl-expert-cpu` in the live boot line) which is ALREADY
~80% of the literature implemented: packed-head atomic claim = work-stealing
(`experts_cpu.h:153-230`), 20 ms `_mm_pause` park then condvar = hybrid spin/futex
(`--fnfl-expert-park-ms`), per-worker `pthread_setaffinity_np`, `alignas(64)` stats; (c) condvar
service loop (`fn/runtime/service_loop.h:83-115`); (d) **48 unpinned HTTP threads**
(`tools/server/server-http.cpp:315`, `max(n_parallel+4, hardware_concurrency-1)`).

### 3.2 Pin-default inconsistency (live datum)

Engine's own pins default to **core 0 / core-0 sibling = NUMA node 0 — the opposite node from the
V100s** (`cache_util.cpp:95-112`, `cache_service.cpp:96-133`; workers = "each physical core's
first CPU except core 0"; topology read from `/sys/.../topology/`, never `cache/index3/shared_cpu_list`
or `node*/cpulist`). Only observable when the expert pool/service is active. `numactl
--preferred=1` is a *preference*, not a bind — HTTP/misc threads can and do land on node 0.

### 3.3 Build facts (verified from both CMakeCaches)

build-spec4 (prod binary md5 a27f2893... verified on disk) and build-leakhunt (md5 6cd62324...
verified): `CMAKE_BUILD_TYPE=Release`, `GGML_OPENMP=ON` (quantizer loops only, offline),
`CMAKE_CUDA_ARCHITECTURES=70`, `GGML_CPU_ALL_VARIANTS=OFF`. **Neither cache contains any
NUMA/affinity option; upstream `--numa` machinery is not even in the source** — NUMA placement is
external (launcher `.numactl`) only.

### 3.4 Ranked candidate experiments (payoff x evidence x fit)

| # | Experiment | Lit tie | Payoff | Testable w/o prod window | Interactions |
|---|---|---|---|---|---|
| E1 | Instrument decode critical path using EXISTING per-round stamps (`done.t_*`) + NVTX (`round.wait/round.stage`) — CPU-spin vs GPU-wait split of inter-token time | seq. step 1 | High (gates all) | Yes (bench arms; prod is read-only) | measure WITH prod cascade/adaptive flags |
| E2 | Parameterize/tune `target::wait` spin-backoff (extend the quiet-mode 64-check/5-50us schedule + futex fallback as knobs to the 2-card prod path) | #2 | Med-high | Yes (bench; window only to promote) | w225 arm-signature guard; `--fnfl-spec-d 3` cadence |
| E3 | NUMA placement audit + hard pin (`--cpunodebind=1` vs `--preferred=1`; fix core-0 default pins to node1) | #1 | Medium | Yes offline; prod cfg edit inside window protocol | launcher `.numactl`, `--fnfl-expert-*-cpu` knobs |
| E4 | LLC/NUMA sub-pool derivation for expert-pool workers (parse `cache/index3/shared_cpu_list`); validate via CUDA-free `fnfl-adaptive-test` + `experts_cpu_test`/`experts_bench` | #1 | Med, only in cache-on shapes | Yes offline | `--fnfl-expert-worker-cpus`, park-ms sweep |
| E5 | Binary-tree/FUTEX_WAKE-subset wake replacing single `sleep_cv_` broadcast | #2 | Low-med (pool dormant, herd small) | Yes (CPU-only) | none in current prod |
| E6 | CUDA stream vruntime prioritization | #4 | Low here (per-card streams + graph replay already own this; draft rides the same graph — UNVERIFIED) | Bench-only, heavy tooling | `--fnfl-expert-refill-overlap/-executor` |

Sequence: **E1 -> E2 -> E3**; E4/E5 only when a cache-on shape is in play; E6 last, only on
profiling evidence. Mirrors the chat log's own implementation sequence.

### 3.5 Open bars / risks

- Literature-mismatch bar (3.1): any port targeting ggml-cpu static slicing is void.
- Dormant-pool bar: E4/E5 need a cache-on shape; no steady-prod promotion evidence.
- Pin-default bar (3.2): core-0 pins vs node-1 GPUs — live inconsistency, fix candidate in E3.
- Window/arm-integrity bar: prod arms may differ only in the four `--fnfl-cascade-*` flags (w225
  guard); scheduler knobs must ride window-protocol cfg synthesis.
- SMT contention bar: 48 unpinned HTTP threads share the sockets with spinning decode/service
  threads — E2 results can invert under HTTP load; bench arms must load or pin the HTTP path.
- UNVERIFIED: `done`-record poll-field alignment in the mapped buffer (10-min audit before
  micro-tuning the poll loop); HTTP pool internals (vendor cpp-httplib).
- Instrumentation gift + warning: `t_begin/t_start/t_end/t_logits` give a credible CPU-vs-GPU split
  with near-zero new code; the fork warns against adding clock reads inside the hot loop
  (`experts_cpu.h:201-203`).
- Cosmetic datum from the live cmdline read: prod argv carries the MTP/sampling block AND the
  cascade block **duplicated** (each flag appears twice; later parse presumably wins — same
  values, no behavioral effect suspected; worth an operator glance, not a task).

## 4. E1 — prod-log baseline (current era)

Method per `prod-log-telemetry-harvest`: provenance-gated census (`census.py --ref
adaptive-d@403b579`) over launch era `20261203-130331` (1 era, 161 requests, 160 with adaptive
lines) + direct parse of request-line phase medians. Artifacts: `out/census-adaptive-era/`
(census.tsv, acceptance_hist.tsv, adaptive.tsv, adaptive_detail.tsv, census.json). Request-line
numbers are PER-REQUEST medians over that request's speculative steps — era shape indicators, not
per-step rates; causal numbers stay in paired windows.

CPU-vs-GPU split of the speculative step wall (phase medians):

| band | n | step wall ms | verify wait ms | CPU-side gap | gap % | draft wait ms |
|---|---|---|---|---|---|---|
| short | 55 | 14.23 | 14.03 | 0.20 | 1.4% | 1.31 |
| mid | 65 | 14.57 | 14.37 | 0.21 | 1.4% | 1.33 |
| deep | 23 | 14.21 | 13.99 | 0.22 | 1.5% | 1.31 |
| xdeep | 19 | 14.10 | 13.90 | 0.20 | 1.4% | 1.30 |

Reading: the decode step wall is ~98.5% verify-GPU-wait (the mapped-host spin ends when the GPU
completion record lands) and the genuinely CPU-owned slice is ~0.2 ms/step (~1.4%; the ~1.3 ms
"draft step" wait is itself a GPU-completion wait). The whole CPU-scheduler surface is worth
<1.5% of TG even if it went to zero. Implications, held as hypotheses until paired windows:
- E2's payoff is NOT per-step throughput; it is (a) CPU burn during the ~14 ms spin (cores spin
  while 48 unpinned HTTP threads share the sockets) and (b) tail behavior under contention
  (mid-band p90 22.6 vs median 14.6 — the shape can break).
- Any measurable scheduling win must target SPIN-vs-SLEEP policy and thread placement (E2/E3),
  not CPU compute — there is almost no CPU compute on the step path.
- Band medians vs prior leakhunt era (context only, not mixed): tps mid 164 vs 215 — small-n era
  artifact suspected (n=65), not read as regression.

J12 side datum (passive harvest, kill-or-bless row): 160 adaptive-carrying requests, **0 carried
>=1 policy change** so far in this era. Per the decision table this trends toward "controller
never finds need on this shape", but the era is ~35 min old and n is small — the daily
`j12-adaptive-harvest` cron owns the verdict; no conclusion drawn here.

## 5. E2 — wait-policy draft (LANDED, parent-gated)

Child sa-0-a1380dfa (deleg_e9109347, 16m48s) submitted; **every load-bearing claim reproduced
parent-side 2026-12-03**:

- Branch `fnfl-sched/wait-policy` tip `eaac730` on base `403b579` (merge-base verified), clean
  tree, 13 files +356/-8 in worktree `<internal-notes>/worktree-sched`.
- Knobs: `--fnfl-wait-backoff 0|1` (def 0), `--fnfl-wait-spin-iters 1..100000` (64),
  `--fnfl-wait-sleep-floor-us 1..1000` (5), `--fnfl-wait-sleep-cap-us 1..100000` (50). Both
  config structs + glue + server copy line + engine arming verified by git grep (common.h:457,
  arg.cpp:4525-4561 range-throwing, fnfl.h:56, runtime.h:158, init+step rebind +
  `target::set_wait_policy` binder per the J12 rule).
- Settings-line witness string verified at runtime.cpp:494 (OFF prints explicit default state);
  per-request telemetry on its own line (request-line shape untouched).
- Unit: standalone rerun PASS (`g++ -std=c++17 -I . fn/runtime/wait_policy_test.cpp`); built
  `build-wait/bin/fnfl-wait-test` PASS; regression `fnfl-adaptive-test` **1645/0** reproduced.
  CLI range guards fired on all three tested out-of-range values; 4 knobs in --help.
- Build rc=0 in own `build-wait/` with prod rails (UI-gate red take as foretold, stub seeded).
  md5s re-hashed parent-side: llama-server `e1cb5004aaae0fe8b836e34b54662302`,
  impl `f59aea5265a321acda6c1163aa74c2bc`.
- Off-invariance by construction confirmed in `wait_policy.h` (`spin_now=true` unarmed =>
  `wait_policy_nap_ns` returns 0 at every check count; legacy 1-card branch untouched).
- Boot smoke SKIPPED legitimately (cards 31988/32068 MiB >= 30500 gate): settings/telemetry lines
  are source-verified, not boot-observed — a window arm must observe them.

**Parent-gate finding (dispatch-blocker, ruled):** the two-card backoff gate in target.cpp:1198
is `!m_->single && p_[0].c.ex_service != nullptr && pol.on` — but **steady prod has no ex_service
(expert pool dormant)**, so the knob would ride the dormant path and go INERT in a prod-shape arm
(the J12 take-1 defect class, caught pre-window). Ruling: drop the `ex_service` term for the
two-card case (`!m_->single && pol.on`) — off-invariance preserved (off => false both ways);
factor the gate decision into `wait_policy.h` so the unit drives the real helper. Fix rides the
follow-up draft with the E3 knobs.

## 6. E3 live NUMA audit (2026-12-03, operator RAM-overflow concern — measured)

Operator ruling input: "fnfl engine processes definitely bound to the correct CPU, but system RAM
overflows must not cause issues." Live audit answers it:

**RAM side (the concern):**
- `--preferred=1` is a MEMORY policy, not a CPU bind: prod pid 120415 affinity mask today is
  **0-47 (unbound)**; the launcher passes only `--preferred=1` (llama-launch L73/113 builds
  `numactl <cfg .numactl>` with just that flag). All 435 mapped VMAs read `prefer:1`.
- Placement today: **97.83 GiB on node1, 2.74 GiB on node0** (VmRSS 100.5 GiB — the model map +
  PLE warm dominate). Node1 is 108.8 GiB with only **1.03 GiB free** — node1 is essentially FULL
  and the 2.74 GiB on node0 is exactly the overflow working as designed: `preferred` falls back to
  other nodes, never fails. (The 2026-11-27 "374/374 prefer:1" record was VMA policy, NOT thread
  binding — CPU binding has never actually been in force.)
- Therefore: never `--membind=1` (hard-fails allocations, node1 has no headroom). CPU binding does
  not change policy on EXISTING VMAs; it shifts future first-touch locality — with node1 at 1 GiB
  free that shift must be deliberate, not incidental.

**CPU side (the "definitely bind"):**
- Measured live thread split: **25 threads on node0 CPUs / 31 on node1** — the engine is bound to
  nothing today.
- Trap found (CPU probes, scratch `probe_affinity.c` + sched_setaffinity tests): under
  `numactl --cpunodebind=1`, an explicit `sched_setaffinity`/`pthread_setaffinity_np` **escapes the
  mask** (child escaped to CPU 1, "allowed"). The engine's `pin_thread`
  (`fn/runtime/cache_util.cpp:96-104`) ignores the setaffinity rc, and its defaults target core 0
  (node 0). So a launcher blanket mask would be silently overridden by the engine's own pins AND
  would shove all ~56 threads (incl. the 48-thread HTTP pool) into 24 node1 CPUs. Launcher
  `--cpunodebind=1` DEMOTED from the E3 recipe.
- Expert pool / service loop are currently DORMANT (0 lines in the prod boot log), so the core-0
  default pins are not firing in today's prod — the wrongness today is pure unpinned drift, not
  active bad pins.

**E3 recipe (amended, dispatch-ready, window-gated):**
- E3a: engine-side node1 CPU selection for the engine's OWN threads (new default-off knob +
  flip the core-0 default selection to node-derived cores; existing `--fnfl-expert-*-cpu` knobs
  show the pattern). CPU-only unit-testable; promotion via window like any knob.
- E3b (optional second arm): HTTP pool placement experiment — 48 unpinned HTTP threads currently
  compete with the spinning decode/service threads; candidate = steer HTTP onto node0 (it owns the
  1650 + side services), engine threads onto node1. Same window.
- Memory policy stays `prefer:1` in every arm (overflow valve). Add a node1-free-MiB watcher
  (current steady datum 1027 MB) to the daily census so a future squeeze is noticed, not discovered.
- Acceptance for the E3 window: settings-line witness of per-thread pin masks + `taskset -pc`
  readback post-boot + pairgate TG/jitter verdict vs control; VRAM bar unchanged (no VRAM delta
  expected — CPU binding only); node1-free watched during boot (PLE warm is the big first-touch).

### 6.1 Endorsed shape -> draft design (delivered in §7)

Operator endorsed the split (engine threads -> node1, HTTP pool -> node0). Honest delivery note:
the launcher CANNOT express this split — a mask binds the whole process (all 56+ threads to one
node) and the engine's own affinity calls escape masks (§6 probes). Delivery is engine-side, two
default-off knobs on the draft branch pattern:
1. `--fnfl-http-node N` — seam VERIFIED (git show fnfl-spec/adaptive-d):
   `tools/server/server-http.cpp:312-324`: `srv->new_task_queue = [n_threads_http] { ... return
   new httplib::ThreadPool(n_threads_http, n_threads_http + 1024); }` — the pool (48 fixed +
   dynamic overflow) is CONSTRUCTED on the main listener thread and httplib pool threads inherit
   the constructing thread's affinity. Patch shape: temporarily set affinity to the target node
   around the ThreadPool construction (set -> construct -> restore) — no per-thread pinning, no
   vendor edit; unit-testable CPU-side. `n_threads_http` is already a CLI knob (arg.cpp:3517,
   default -1 => hardware_concurrency-1 = 48 here).
2. `--fnfl-engine-node N` — engine self-pins decode/service/worker threads to node-derived cores
   (replaces core-0 defaults; reuses `pin_thread`; arming per the fnfl_arm_* bind-site rule).
Open items resolved CPU-side before drafting: `pin_thread` call sites VERIFIED (git grep): only
`cache_service.cpp:121/133` (service loop + decode thread) and `prompt_share.cpp:499` — **no
mmproj-specific pinned thread exists** (host staging rides the decode thread, which the engine-node
knob owns), so the image-leg conflict is downgraded to "covered by E3a". `prefer:1` VMA policy is
untouched by either knob (memory valve preserved).

## 7. E3 knobs landed on the draft branch (parent-gated, mechanism now LIVE-proven CPU-side)

Follow-up child sa-0-37535ebb (deleg_64ddbe8f, 10m51s) submitted commit `deeefec` on
`fnfl-sched/wait-policy` (on `eaac730`, base `403b579`); **all claims reproduced parent-side**:

- 18 files +593/-10, new `fn/runtime/node_affinity.h` + `node_affinity_test.cpp`; clean tree.
- Gate fix as ruled: `target.cpp:1202` now calls the real helper
  `wait_policy_use(single, ex_service, pol) = (single && ex_service) || (!single && pol.on)`.
  Gate matrix re-run parent-side 8/8 ok (2-card+ON+no-ex_service -> backoff engages; 2-card+OFF
  -> never; legacy single-card unchanged) — the INERT flaw is closed and unit-guarded.
- New knobs (both default-off, range-validated `-1 (off) or 0..1`, in `--help`):
  `--fnfl-engine-node` (engine self-pins decode/step threads at `engine::step`/`step_joint` heads,
  once per thread via `cache::pin_thread`; node also threaded into expert-cache/service options so
  dormant-path pins take node candidates; explicit `--fnfl-expert-*-cpu` still wins) and
  `--fnfl-http-node` (affinity sandwich inside `srv->new_task_queue` around
  `httplib::ThreadPool` construction, restore verbatim; vendor untouched).
- Settings witnesses verified in source: `runtime.cpp:499` `engine node %d (...)`,
  `fnfl_glue.cpp:590` `http node %d (...)`; own telemetry lines for pin read-back
  (`FNFL engine node: decode/step thread pinned to CPU %d (mask ...)`) and HTTP pool build;
  request-line shape untouched.
- **Sysfs correction the child caught (and I verified live):** this box does NOT expose
  `/sys/devices/system/cpu/cpuN/numa_node`; it exposes `/sys/devices/system/node/nodeN/cpulist`
  (node1 = `12-23,36-47`). Selection = process affinity mask ∩ cpulist, ascending, with a strict
  `parse_cpu_list` (malformed -> no pin, never a wrong-node fallback).
- Tests re-run parent-side: `fnfl-wait-test` PASS (with gate matrix), `fnfl-node-test` PASS
  (selection + sandwich semantics), `fnfl-adaptive-test` **1645/0**, CLI guards fired on
  `5/2/-3`, include guard clean. New build md5s: llama-server `01eb1e41d436045d1f362f8d837e840f`,
  impl `b6fc1e880a6041ba90f27a0ed3299088`. Branch pushed to gitea `operator/v100-fnfl` (remote is named
  `gitea`, not `origin`; `ls-remote` shows `deeefec refs/heads/fnfl-sched/wait-policy`).

**Mechanism upgraded from source-verified to LIVE-proven** (CPU-only, no GPU/prod): new drawer
`tools/numa-probe/` (README + run.sh + two probes). `run.sh` verdict PASS —
`httplib::ThreadPool(4,12)` constructed under an affinity narrowed to CPUs 12-23 ran 24 tasks with
every worker confined to 12..23 (`lo_min=12 hi_max=23 offnode=0`), listener affinity restored to
48 CPUs afterwards. The same drawer re-proves the §6 escape finding (engine-style pin succeeds
under `numactl --cpunodebind=1`, mask becomes CPU-1-only) — which is why delivery is knobs, not
launcher masks. Drawer gotcha recorded: `~ThreadPool` is `= default`, so the probe must call
`shutdown()` before destruction (httplib's own teardown does, `httplib.cpp:9211`).

Still deferred to a window: boot-observed settings witnesses, `taskset -pc` readback of the live
server's threads, and any TG/jitter verdict. Boot smoke skipped legitimately throughout (cards
31988/32068 MiB >= 30500 gate).

## 9. Option-A window DRAFT landed (gated, NOT dispatched - operator hold)

`<internal-notes>/w227_sched_pair.sh.draft` (mode 664, no exec bit, no dispatch entry point; the operator
promotes by `mv` -> `w227_sched_pair.sh` + `chmod 775`). Windows-repo commit `ae6512f`. Cloned with `cp -p`
from `w226_adaptive_pair.sh` (the newest PASSING measure-only window) and re-armed by targeted patches.

Arms (single candidate binary `deeefec`, live prod bits verbatim, scheduling knobs the only delta):
R0 = none (OFF control) | R1 = `--fnfl-engine-node 1 --fnfl-http-node 0` | R2 = `--fnfl-wait-backoff 1
--fnfl-wait-spin-iters 64 --fnfl-wait-sleep-floor-us 5 --fnfl-wait-sleep-cap-us 50`.

Gates + evidence (all CPU-only, prod untouched, zero boots):
- `_prod_shape_gates` re-armed to the post-adaptive-cutover law: launcher MUST carry cascade 3/1 AND
  `--fnfl-adaptive-d 1`, `--preferred=1` only, and NONE of the six scheduling flags. NEW hard-mask ban:
  `--membind/--cpunodebind/--physcpubind/--localalloc` in the launcher = refuse (the §6 RAM valve).
- Masked arm-signature equality extended to fifteen flags; scheduling tuples must be distinct AND agree with
  their SCHED_GATE/HTTP_GATE witnesses (desync guard); run-mode guards swept too (the clone still carried the
  dead `ADAPT[]` array - fixed, it would have aborted at dispatch under `set -u`).
- Witnesses: settings-line proof per arm (cascade + adaptive + wait backoff + engine node + http node, with the
  OFF states stated explicitly), three live OS placement readbacks per arm (after-load / decode-hot /
  after-greedy: per-thread `Cpus_allowed_list` classified against `/sys/devices/system/node/nodeN/cpulist`),
  the engine's pin line, the server's sandwich trace, the wait-policy request line (naps/rounds sums), and a
  wall median+p90 harvest per band from the request lines.
- Verdict law PAIRGATE-SCHED: METRICS-FILL-FAIL > HARD-VRAM-FAIL > TEXT-SHIFT > CONTROL-CONTAMINATED >
  NO-CENSUS-BAND > SCHED INERT (never-observed bar) > SCHED COSTS (wall -1.0 tok/s or p90 +2.0 ms bars) >
  SCHED PAYS > SCHED NEUTRAL.
- Gates run: `bash ..._selftest` rc=0 (3x3 witness discrimination, silent-off refusal, telemetry regexes both
  directions, arm guard + three negative controls, --help knob presence, placement-tool presence, candidate/prod
  pin families disjoint); `DRY=1 run` rc=0 (arm command lines + leg plan, no boot); shellcheck clean
  (one SC2318 fixed); new bench `pairgate-sched-replay.sh` extracts the REAL law from the draft and passes a
  13-branch battery (PAYS/NEUTRAL/COSTS-wall/COSTS-tail/INERT-split/INERT-wait/CONTAMINATED/TEXT-SHIFT/
  HARD-VRAM/METRICS-FILL/NO-BAND + two precedence cases) 13/13.
- External negative control on the live launcher (mutants on COPIES only): baseline PASS; refused
  `--fnfl-http-node`/`--fnfl-wait-backoff` already live, adaptive witness stale, `--membind=1`,
  `--cpunodebind=1`, `--preferred=1` removed, binary off the prod pin, cascade gate 3/1 -> 2/1; and a scope
  control (`--top-k 21`) correctly PASSES this guard (arm drift is caught by the masked signature instead).
  This control caught a real hole: the launcher stores numactl args value-attached (`--preferred=1` is one
  array element), so an `index("--membind")` test is blind - rewritten as a prefix match.
- Pinned at draft time (dispatch must re-hash): candidate `01eb1e41…` + 5 libs; prod family
  `a27f2893…` + 5 libs + fnfl-drive; libcudart `34ab9be4…`. Port pinned 8946 (8943/8944/8945 were w223-w226).

Held: prod stays up for the J12 samples and the other project's pending test; nothing dispatches until you say so.

Dispatch notes (open, no action taken):
- Budget: a 3-arm run is ~25-35 min prod-down on the w226 leg plan; if the other project's pending test wants
  the same prod-down moment, run R0+R1 first and let R2 (the wait knob) ride a second take - the arms are
  independent by construction.
- At dispatch time (unchanged doctrine): re-hash WH_PINS (the draft's hashes are 2026-12-03), re-read the live
  launcher shape (`_prod_shape_gates` now runs in RUN mode too, not only in `_selftest`), and if ANY bar or
  witness changes, re-run `pairgate-sched-replay.sh` (13-branch battery, CPU-only, seconds) before dispatch -
  never debug a law on a prod-down arm.
- Add the §6 node1-free-MiB sample (~1.03 GiB steady) to the daily census watcher regardless of this window.
