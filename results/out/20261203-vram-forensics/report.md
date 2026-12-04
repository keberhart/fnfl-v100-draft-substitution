# Card-1 VRAM transient — forensic report (w223/w224 cascade-substitution windows, 2026-12-03)

READ-ONLY investigation. Sources: the four completed run dirs under `<internal-notes>/out/`, the engine
tree `<internal-notes>/worktree` (branch `fnfl-spec/cascade-subst`, read via `cat`/`grep`/`git show`),
prior leak-hunt commits `b29e186` / `8d20584` (leakhunt-borrow), and the w203 append-mode window.
Machine-readable companion: `analysis.json` (same directory).

## 0. Verdict (up front)

**The warm-phase transient is NOT a leak, and it is NOT caused by the cascade-substitution path.**
It is a genuine but discharged card-1 allocation event in the warm window
(engine-build tail + first read jobs, t ≈ 18–21 s = probe 10 at the actual 2 s probe cadence),
fully gone by probe 11. The parent's null reading — "no leak in the served loop; spike is a warm-phase
allocator/graph event" — is **upheld**, with two refinements:

1. The spike is not cosmetically harmless: **6 of 12 arms breached the harness's own 32100 MiB/card fit bar**
   (`notes.tsv`: `<arm>-fit ... per-card-32100-BAR FAIL`), at quantized levels {32126, 32168}, card 1 only.
2. The probe cadence is **2 s** (`sleep 2` in the window sampler), not "~10 s" as briefed; probe 10 ≈ t 18–20 s,
   which brackets listen (19.07 s in w224t2 R0 boot log) and the first two read jobs (19.498–21.13 s).

I actively tried to falsify the null reading and could not: **the substitution path contains zero device
allocations** (host-only: hash maps + small RAII host vectors writing into already-allocated proposal
buffers), and in ON arms the spike sample *precedes every cascade fire* (cascade work only exists inside
generate requests, which start well after probe 10). The "more often in ON arms" skew (5/8 vs 1/4) is
statistically insignificant (Fisher exact one-sided p = 0.273), and the single OFF-arm spike was the
**largest** one (+398 MiB).

## 1. Spike map (12 arms, all four windows)

Values from `<arm>.vram.csv` (card0;card1 MiB) cross-checked against `summary.tsv` peak cells and
`notes.tsv` fit verdicts. Baselines identical in all runs: after-load snapshot **31666;31746**,
after-generate snapshot **31782;31862**, serve plateau card1 31770→31862, card0 always exactly 80 below.

| run | arm | cascade | probe-10 card1 | spike | Δ vs plateau 31770 | harness fit (bar 32100) |
|---|---|---|---|---|---|---|
| w223t2 | R0 | OFF | 31672 | — | — | OK (peak 31862) |
| w223t2 | R1 | subst o2/l2 | **32168** | +496 vs probe-9; **+398** | FAIL | |
| w223t2 | R2 | subst o3/l1 | **32126** | +356 | FAIL | |
| w223t3 | R0/R1/R2 | OFF/o2l2/o3l1 | 31672/31746/31746 | — | — | OK ×3 |
| w224t2 | **R0** | **OFF** | **32168** | **+398** | **FAIL** | |
| w224t2 | R1 | subst o2/l2 | **32126** | +356 | FAIL | |
| w224t2 | R2 | subst o3/l1 | **32168** | +398 | FAIL | |
| w224t3 | R0/R1 | OFF/o2l2 | 31672/31746 | — | — | OK ×2 |
| w224t3 | R2 | subst o3/l1 | **32168** | +398 | FAIL | |

Card 0 at every spike sample is the ordinary 31602 — the transient is **card-1-only**. Spike appears at
probe 10 in every spiked arm and never again; end values **byte-identical 31782;31862 in 12/12 arms**.

## 2. Correlation: spike vs documented counters (computed, not eyeballed)

Per-arm counters from `summary.tsv` (casc_reqs / casc_fired / casc_spec / casc_hits / mfill_dtok / mfill_acc;
verify rows `mfill_posrows` = 3 in every arm). Pearson / Spearman over the 12 arms (presence) and over the
6 spiked arms only (magnitude):

| counter | presence Pearson | presence Spearman | magnitude Pearson | magnitude Spearman |
|---|---|---|---|---|
| casc_fired | 0.143 | 0.224 | −0.032 | 0.000 |
| casc_hits | 0.152 | 0.224 | −0.014 | 0.000 |
| casc_spec_steps | 0.132 | 0.075 | — | — |
| mfill draft-tokens | −0.202 | −0.345 | 0.252 | 0.210 |
| mfill accepted | −0.188 | 0.049 | 0.249 | 0.210 |

No usable correlation in any direction. The decisive natural experiments:

- **Byte-identical counters, opposite spike outcomes.** w223t3 and w224t2 ran the same binary, same pack:
  fired 0/3721/4326, hits 0/3245/3952, dtok 21465/20998/20805, acc 15627/15780/15844 — identical in every
  arm. w223t3: **zero** spikes. w224t2: **three** spikes. A counter-driven allocation cannot do this;
  probe-phase luck can (2 s sampling vs a ≤1.6 s warm window).
- **Largest spike in a cascade-OFF arm.** w224t2 R0: `casc_fired = 0`, `R0-cascade-lines NONE`
  (notes.tsv), spike 32168 — *larger* than its own R1 arm's 32126. Magnitude is quantized {32126, 32168}
  (42 MiB apart), i.e. allocator granularity, not a continuous proxy for cascade work.
- **Spike precedes all cascade activity.** Cascade tables/fire tallies exist only inside generate requests
  (`FNFL request:` lines, timestamps > 21 s; first read jobs are prompt-only). At probe 10 (t 18–20 s) an
  ON arm has *never executed* the substitution path, so the substitution path provably cannot be the
  allocator of the probe-10 sample — in any arm.
- **Serve leg scales with nothing cascade-related.** Within each window the card-1 upward ladder
  (w223t3/w224t2/w224t3: +24,+22,+22; w223t2: +24,+20,+18,+6) is the same across arms with
  fired = 0, 1173/1423 or 3721/4326; across all 12 arms after-load→after-generate is a uniform
  **+116/card** and the pack-end values identical. A per-fire leak (4326 fires vs 0) is absent.

## 3. Allocation-site inventory (substitution path + warm-phase capture)

Substitution path — **host-only, no device allocation anywhere**:

| site | what | freed |
|---|---|---|
| `fn/runtime/cascade_ngram.h:32-165` | `cascade_lookup`: host `std::array<unordered_map<uint64_t,entry>,4>` (:49); `observe()` :70-107; `lookup()` :111-122; `lookup_subst()` :128-147 (gate: order ≥ subst_min_order, lead ≥ subst_lead); `bytes()` host account :158-164; cap 150000/order :37. Header :12 "the table costs host memory only" | `reset()` per request :60-64; boot tallies 4–327 KiB host |
| `fn/runtime/runtime.cpp:576-600` | `engine::cascade_subst`: local `std::vector<int32_t> tail` per fired step (host heap), host lookup, writes `s.prop[s.d-1]` — an **existing** buffer; substitute mode does *not* widen `s.d` (verify row count unchanged) | RAII at return, every call |
| `fn/runtime/runtime.cpp:1118, 1127-1129` | `engine::step`: `cascade_sync(x)` + subst hook | host lambdas only |
| `fn/runtime/runtime.cpp:1345, 1353-1355` | `engine::step_joint` joint-lane hook | host only |
| `fn/runtime/runtime.cpp:1451-1453` | `engine::step_pipe` alone-lane hook (J10-C fallback) | host only |
| MTP/spec buffers | `mfill_free()` at `runtime.cpp:1158-1180`: pointer-guarded `delete[]` idiom (post-leakhunt house style) | per fill |

Warm-phase / capture allocations (card-visible; all sized at load or in the first jobs):

| site | what |
|---|---|
| `fn/runtime/target.cpp:323-330` (+`target.h:20,69,159`, report at `runtime.cpp:477`) | one graph per card per B + draft-step graphs + **SV1 second decision variant** captured at init: 26 graphs, 36.0/36.0 MiB on cards 0/1, 0.066 s — symmetric, identical in all 12 arms |
| `fn/glue/fnfl_glue.cpp:181,199` | MU1 ledger: slot classes 147.71/147.71; engine classes **3092.55/3144.90** (card-1 side +52.35 asymmetry, the static part of the +80 offset); other-reader-lane arenas 715.92/715.92; graphs 190.0/190.0 "measured at capture"; engine invariant printed: **"no allocation follows at a job's begin or end (the pool maps its pages, created at load)"** (R0.boot.log:59) |
| `fn/model/prompt.cpp:244-334, 823-889, 973-987` | `card_arena`/`arena_bytes_a`/`carve()`: per-card prompt arenas sized at load (main lane 8192 rows, halves ≤4096), carved as views from engine-class part0; arenas "may be lent between chunks" (:224) — **layout re-carve, no new cudaMalloc during serve** |
| `fn/model/prompt.cpp:1560-1718` | first-chunk graph capture + eager scratch. Boot evidence (w224t2 R0): slot0 105-row job `units graph 96 (captures 96, updated 0)` at 19.498–19.649 s (graph-owned buffers allocated **inside the probe-10 window**); slot1 3872-row job `units graph 0 (captures 0) / eager 192` 19.935–21.13 s (all-4096-rung eager scratch); 59958-row job `eager 1536`. **This is the window the card-1 spike lands in.** |
| `fn/runtime/vision_service.cpp:53, 568-607` | historical leak (see §5). In these arms: boot line 54 `FNFL vision: ... host route (stream) ... 0 weight or scratch MiB resident` → **inactive on cards**. |

## 4. Falsification attempt of the parent's null reading — outcome: it holds

Parent's claim: "plateau identical, end values byte-identical 31862 everywhere, so no leak in the served
loop; spike is a warm-phase allocator/graph event." Evidence FOR a per-iteration allocation pattern in the
substitution path: **none found**, because there is no per-iteration *device* allocation to find (§3) and
because the spike sample temporally precedes any substitution execution (§2, bullet 3). Evidence FOR the
warm-phase reading: plateau/end invariance; single-sample discharge; presence uncorrelated with counters
while being reproducible in the *same probe index* (10) in every spiked arm; the quantized magnitude.
What the parent under-stated: the spike breaches the 32100 fit bar in 6/12 arms — for the prod cutover the
**warm peak**, not the steady plateau, is the binding VRAM constraint (steady card1 max 31862 has 238 MiB
headroom under a 32100 bar; warm peak leaves **0 or negative** headroom).

## 5. Operator's prior leak pattern — does substitution re-introduce it?

Original leak (2026-11-27 leak-hunt, commits `b29e186`, `8d20584` on leakhunt-borrow, in
`vision_service.cpp`): `borrow()` cudaMalloc'd a weight arena (~290 MiB card0) + encoder scratch
(~310 MiB card1) **before** setting `borrowed_ = true`; a mid-way failure left `unborrow()` skipping the
cleanup (its guard keyed on `borrowed_`), stranding the grab permanently ("frozen in cudaMemGetInfo").
Fix: pointer-guarded cleanup (`borrow_w_/borrow_s_/borrow_n_` ledger, `vision_service.cpp:568-607`) plus
`unborrow()` on mid-image release (:53). That is the "branch allocated on future iterations but skipped
cleanup" shape — **per-borrow, permanent, asymmetric across cards**.

The substitution path has no analogue: no card allocation on any branch (host maps, host tail vector,
writes into the existing `s.prop` buffer), tables bounded by cap/byte-budget and reset per request. The
vision borrow path itself is dormant in these arms (host route, 0 MiB resident). **Not re-introduced.**

## 6. Residual unknown + confirmation designs (design only — nothing dispatched)

Unproven detail: *which* warm-window buffer produces the card-1-only +356..+398 (candidates: the 96
graph captures of the 105-row job on the card-1 side; 3872-row all-eager scratch; the engine-class
card-1 asymmetry +52.35 with `numactl --preferred=1` staging bias). Candidate mechanisms for card-1-only:
NUMA-preferred=1 makes card 1 the staging card; `arena_bytes_a` has a card-dependent layout
(`prompt.cpp:307-334`).

To close the root-cause to the byte, a follow-up window should add:
- **D1** — sub-second (250 ms) `cudaMemGetInfo` card-1 trace from process start to t=30 s, arms: cascade-OFF
  vs subst-o2/l2 vs subst-o3/l1. Identical ON/OFF peak traces ⇒ transient is engine/warm, done.
- **D2** — instrument `cudaMalloc`/`cudaFree` (size + site) between `load_model` end and the first tg
  request; diff the allocation-event streams ON vs OFF. Any allocation appearing once per speculative
  step, never freed, is the leak signature the operator fears — none expected from §3.
- **D3** — census `arena_spans` (`prompt.cpp:957-959`) at three points (after-load / after-smoke /
  after-pack) to show arena bytes flat across the serve leg.
- **D4** (CPU-only, cheap) — ASAN/LSAN unit test running `cascade_subst` over synthetic sequences for
  100k fired steps: asserts host heap balance (the path allocates nothing on device, so a CPU leak test
  covers the whole substitution surface).

## 7. Probe-cadence caveats

- Cadence is 2 s, not ~10 s: presence/absence of a ≤1.6 s transient at a 2 s sampling phase is partly
  luck — the 5/8 vs 1/4 ON/OFF skew (p=0.273) should not be read as "cascade makes it more likely".
- A single sample cannot resolve duration (<1 s vs ~2 s) nor rise/fall shape.
- Magnitude is quantized to {32126, 32168} — allocator granularity, so it cannot serve as a dose-metric
  for cascade counters.
- The warm window predates all request counters: fired/hits/accepted/draft/verify-rows only exist for the
  serve leg, so **no counter can ever correlate with a probe-10 event by construction** — the data gap
  itself explains the null correlations; D1/D2 close it.
- w223t2 counters differ from the w223t3/w224 pair (fired 1173/1423, different ladder shape) — that pack
  was shorter/differently paced; comparisons are only valid within a window.
- w203 append-mode datum (older engine era, plateau 29488/29486, probes 9–12 flat, no spikes) is not
  directly comparable (different build and footprint) but confirms the append served leg carries no spike.

## 8. Bottom line for the cutover decision

No leak found in the substitution path; nothing in it allocates device memory; the serve-loop null holds
byte-exactly. The cutover blocker is not a leak but the **warm-phase card-1 peak**: it already failed the
32100/card fit gate in 6/12 arms including cascade-OFF controls — i.e. it is inherited by prod regardless
of cascade mode, and its size does not depend on cascade settings. Root-causing it to the byte requires
D1/D2 (cheap CPU-side changes + one instrumented window); the substitution config itself needs no fix.
