# J14 — cascade CHAIN mode (ngram-then-MTP drafting), mode 3

> Note (2026-12-06): flag spellings in this dated record are pre-rename. `--fnfl-cascade-*` / `--fnfl-adaptive-*` / `--fnfl-pc` are now the canonical `--fnfl-draft-chain-*` / `--fnfl-draft-depth-*` / `--fnfl-state-cache` (ladder rung s10); the old spellings remain deprecated aliases - see docs/methodology/NAMING.md.


## Why (measured basis, STATUS §20)
- `--fnfl-spec-d` sweeps the **MTP** side only: `step_propose` fills every draft slot from the draft model's
  argmax (`s.prop[j] = r.argmax[0][j]`, runtime.cpp:164-166) and the engine names the chain prefix
  `s.prop[0 .. s.d-2]` "the MTP prefix" (runtime.cpp:578). J13 priced that side: d3 optimal, d4 deep
  **-2.34 tok/s**, d2 deep -22.41 tok/s.
- The **ngram** side has never been extended: `lookup_subst` returns ONE token written OVER a paid slot
  (`s.prop[s.d-1] = tok`, runtime.cpp:610; cascade_ngram.h:39 "REPLACE a paid MTP draft slot"). Zero added
  rows, zero draft passes. No cascade **chain-depth** knob exists (`--fnfl-cascade-ngram` is KEY ORDER/width).
  So the cheaper side is unpriced. J14 prices it.
- J13 side-finding: the substitute key tail includes the MTP prefix (runtime.cpp:596-605), so widening d
  injects a deeper, likelier-wrong MTP token into the lookup key. Chain mode has no MTP prefix at all.

## The enabling invariant (why skipping the draft passes is legal)
`target.h:399-400`: **`draft_step` runs d chained steps from position `draft_n()`, "writing d speculative
cells WITHOUT advancing draft_n()"**. Only `draft_catchup` advances the draft ledger (`draft_n() >=
batch_start()`, `draft_n() + rows <= N`), and `step_close` already calls `draft_catchup(s.n_out)` after every
verify (runtime.cpp:~185). Therefore a step that never calls `draft_step` leaves `draft_n()` at the committed
position and the existing catch-up advances it by exactly the accepted rows. **No rollback machinery, no
draft-KV divergence.**

## Semantics (mode 3, "chain")
Config: `--fnfl-cascade-mode 3` selects it; new `--fnfl-cascade-chain N` (1..4, default 3) caps chain length
per step. The substitution gate is REUSED per link: a link may be proposed only if the longest available key
has order >= `cascade_min_order` AND its entry lead >= `cascade_lead` (prod R2 = order >= 3, lead >= 1).

Per step, inside `step_propose` (the single proposer all three lanes route through — joint lane, per-member
fallback, joint-off fallback: hook sites runtime.cpp:1404, 1416, 1515):
1. `d_max_eff = min(d_max, budget - 1)` exactly as today (`d_max` = adaptive depth when armed, else
   `c_.spec_d`).
2. If cascade on and `cascade_mode == 3`, build a chain PREFIX:
   - tail for link j = committed ledger tail (last `cascade_ngram` tokens, chronological) **plus the already
     chosen links** `s.prop[0 .. j-1]`;
   - `tok_j = lookup_subst(tail_j)` (gated). Accept while `tok_j >= 0` and `j+1 <= min(cascade_chain, d_max_eff)`;
   - **stop at the first miss or gate failure** — a chain is a prefix, never a skip-ahead.
3. `k = chain length`:
   - `k >= 1`: `s.prop[0..k-1] = links`, `s.d = k`, `s.cascade = true`, do **NOT** call `t.draft_step`
     (zero GPU draft passes for this step), and do NOT run the substitute hook (mode doctrine: exactly one
     mode fires a step).
   - `k == 0`: today's path unchanged — `t.draft_step(d)`, MTP proposals, substitute hook as configured.
4. Verify / close unchanged: `step_cut` -> `step_close` -> `draft_catchup(s.n_out)`. Chain links ride the SAME
   accept/reject path, so served text stays lossless (the same property that made greedy md5 identical across
   J13's three depths and across cascade modes).

## Invariants the regression suite must prove
1. **Off-invariance**: with mode 0/1/2 the code path is untouched; every existing cascade test still passes
   byte-identically.
2. **No draft pass on a chain step**: when k >= 1, `draft_step` is never invoked for that step (count rounds in
   the test harness — `adaptive_depth_test.cpp` shows the fake-target pattern).
3. **Draft-ledger invariant**: after a chain step that accepted n_out tokens, `draft_n()` advanced by n_out and
   no phantom speculative cells exist; a mid-chain rejection truncates exactly (no link accepted that the target
   did not verify).
4. **Chain bounds**: k <= min(cascade_chain, spec_d-or-adaptive-depth, budget-1) and never above max_spec_d (4).
5. **Table purity**: the ngram table is updated only from COMMITTED tokens (`cascade_sync` unchanged). A
   speculated link must never enter the table before verification.
6. **Zero-hit fallback**: a step with no gated first link behaves exactly like the same step under mode 0/2 —
   same draft call, same proposals.
7. **Off-state telemetry absence**: no chain counters, no chain line, no chain metrics rows unless mode 3 ran.

## Telemetry (census-parseable, mirrors the J10 cascade and J12 adaptive lines)
- Counters per request: chain steps, links proposed, links committed (accepted), chain-length histogram 1..4,
  MTP draft passes avoided.
- Per-request line, printed only when mode 3 produced >= 1 chain step (absence-when-off, like the adaptive line):
  `FNFL chain: steps <n>, links 1:<a> 2:<b> 3:<c> 4:<d>; committed <m>; mtp passes avoided <p>`
- `/metrics` rows, following the J11-M/J12 prometheus precedent (`llamacpp:fnfl_adaptive_*`):
  `llamacpp:fnfl_chain_steps_total`, `llamacpp:fnfl_chain_len_hist{len="1..4"}`, `llamacpp:fnfl_chain_hits_total`.
- **Settings line must self-declare** (settings-proof law, runtime.cpp:474-492 region): mode 3 prints
  `mode chain, chain length <L> (gate order >= <X>, lead >= <Y>)`; modes 0/1/2 keep their current text.

## Files expected to change
`fn/runtime/runtime.h` (engine_config `cascade_chain`, counters, settings print), `fn/runtime/runtime.cpp`
(`step_propose` chain path, per-request line in `engine::finish`, counters), `fn/runtime/cascade_ngram.h`
(chain-link helper), `common/arg.cpp` (`--fnfl-cascade-chain`, mode 3 choice text), the server metrics emitter
where `fnfl_adaptive_*` rows live, `fn/CMakeLists.txt` (test registration), new `fn/runtime/cascade_chain_test.cpp`.

## Deliberately NOT in scope
- No MTP-after-chain hybrid in the same step: the MTP drafts would be conditioned on unverified links, which
  needs draft-KV feeding/rollback. Measure pure chain first; hybrid only if the datum justifies it.
- No adaptive-depth or gate-coupling interaction: the window runs adaptive-dark (J12/J13 lesson) and
  `--fnfl-cascade-adaptive` stays 0.
- No table growth/eviction changes.

## What the window must answer (w228, from the w227 lineage)
Single candidate binary, all arms adaptive-dark. R0 = live prod shape (mode 2 substitute). R1 = mode 3 chain 3.
R2 = mode 3 chain 1 — the depth response of the side that has never had a depth. Verdicts: CHAIN PAYS (arm
beats control on tok/s on a priced band with no wall breach and its chain steps are observed), CHAIN FLAT,
CHAIN COSTS (wall breach), **CHAIN INERT** (zero chain steps in an arm census = never-observed = engine defect,
per the observation-not-activity law), TEXT-SHIFT (greedy md5 must be identical across arms — lossless law),
ADAPTIVE-DARK-VIOLATION, HARD-VRAM-FAIL (transient law verbatim), METRICS-FILL-FAIL.
