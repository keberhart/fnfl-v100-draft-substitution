# J17 — band-conditional prediction order (gate CHAIN drafting on continuation length)

> Note (2026-12-06): flag spellings in this dated record are pre-rename. `--fnfl-cascade-*` / `--fnfl-adaptive-*` / `--fnfl-pc` are now the canonical `--fnfl-draft-chain-*` / `--fnfl-draft-depth-*` / `--fnfl-state-cache` (ladder rung s10); the old spellings remain deprecated aliases - see docs/methodology/NAMING.md.


## Why this exists (measured, not assumed)
w229_knee_sweep (`<internal-notes>`) priced cascade CHAIN mode 3 against the
live substitute control at four generation lengths, same prompts, same repeats, spec-d 3 constant, 3/1 gate constant:

| band (generated tokens) | chain 3 paired Δ tok/s | prompt-level (6 stems) | Δ accepted/step | verdict |
|---|---|---|---|---|
| short  (~96)   | **-2.58** (sem 4.2, t -0.6, 8/16) | no .out legs | -0.042 | indistinguishable from zero |
| mid    (~256)  | **+23.45** (sem 7.6, t +3.1, 10/12) | +23.3, **6/6 stems**, t +5.2 | **+0.056** | pays |
| deep   (~900)  | **+36.51** (sem 9.6, t +3.8, 11/12) | +36.5, **6/6 stems**, t +7.5 | **+0.205** | pays |
| xdeep  (~1600) | **+45.09** (sem 6.6, t +6.8, 12/12) | +45.1, **6/6 stems**, t +7.1 | **+0.287** | pays |

Monotone YES. Chain 3 spends FEWER MTP draft passes (mid 225→211, deep 842→764, xdeep 1469→1302) while accepting
MORE tokens. Chain 2 at the same bands: -5.47 / +1.35 / +10.41 / +16.21 with acceptance FALLING (-0.195 / -0.506 /
-0.418 / -0.422) - depth 2 buys draft passes by destroying acceptance. Depth 3 stays the only chain depth in play.

Traffic weighting on the live soak mix (195 short / 195 mid / 80 deep / 84 xdeep, era 20261203-145918):
weighted mean ≈ **+19 tok/s** for unconditional chain 3, and the short-band cost is statistically zero, so the
win is real for this traffic. This document is about capturing that win WITHOUT introducing a cost on the short
band that the window cannot yet exclude.

## The problem to solve
The knee is a property of the *delivered* generation length, but the engine must decide **per speculative step**,
before it knows how long this completion will be. So the knob cannot be "chain iff the answer is long"; it must
key on something observable at step time.

Candidate proxies, in preference order:
1. **tokens generated so far in the current completion** (`gen_so_far`). Chain drafting activates once
   `gen_so_far >= THRESHOLD`. Directly matches the measured quantity, resets per completion, costs nothing, and
   leaves the first `THRESHOLD` tokens of every completion on the incumbent substitute path - i.e. short
   requests never see chain mode at all. **This is the design.**
2. Requested max-tokens budget (what the client asked for). Cleaner semantics, but it is a *claim*, not a
   measurement, and the knee was measured on delivered length. Only consider it if (1) proves hard to wire.
3. n_ctx occupancy / position in context. Rejected for now: conflates long prompts with long generations, and the
   soak corpus shows prompt length and generation length are different variables.

## Design
- New engine knob: `--fnfl-cascade-chain-min-gen <N>` (default **0**). Meaning: in cascade mode `chain`, host-side
  chain drafting is permitted only for steps where the current completion has already produced at least N tokens.
  N = 0 reproduces today's behavior exactly (chain from the first step), so the flag is **inert by default** and
  the off-path invariant must be byte-for-byte preserved.
- Suggested operating value from the knee: **N = 256** (mid band). The window, not this document, picks the final
  number; the candidate set for the next window is {0 (control = today's chain 3), 256, 512}.
- Gate location: the single proposer (`step_propose` in `fn/runtime/runtime.cpp`) - the same place `chain_mode`
  routing was installed by J14. When the gate is closed for a step, behavior must fall back to whatever that arm's
  incumbent path already is (MTP draft + substitute hook), NOT to a half-chain state.
- The per-completion token counter must come from state the engine ALREADY maintains for the completion (draft/target
  step accounting, `step_close`, target.h counters). Do NOT introduce global/static counters, and do NOT key on
  wall time. If no existing counter covers "tokens generated in this completion", report that instead of inventing one.
- Threshold value is read at init/rebind only (same discipline as `cascade_chain`, `cascade_min_order`, `cascade_lead`).
  No new thresholds anywhere else.

## Witnesses the engine must emit (measurement depends on these)
Extend the existing `FNFL chain:` request line with the gate datum, so a window can prove the gate did what it was
told instead of inferring it:
`FNFL chain: steps N, links 1:a 2:b 3:c 4:d; committed m; mtp passes avoided p; gate N_gen G; gated-out steps S`
plus `/metrics` rows `fnfl_chain_gate_min_gen` (the configured value) and `fnfl_chain_gated_out_total`.
`G` = the per-completion generated-token count at which the FIRST chained step of that request happened, so the
harvest can see whether the gate opened where it was supposed to. `S` = steps that were chain-eligible but refused
by the gate.

## Invariants and tests (CPU-only; no GPU, no server boot)
- Off-invariance: with `--fnfl-cascade-mode` absent or `substitute`, the new field never appears and behavior is
  byte-identical to `f0ea19d`.
- Invariance at N=0: mode chain + `--fnfl-cascade-chain-min-gen 0` must reproduce the existing chain-3 behavior
  exactly (same links, same committed counts).
- Gate correctness: a fixture that runs a short synthetic completion under N=256 must show `steps 0` / all steps
  gated out, and one that crosses 256 must show the gate opening at the right step.
- Boundary: gate is `>=`, evaluated once per step, never inside a loop that could drift mid-batch.
- Suites: extend `fnfl-chain-test` (currently 64/0) with the gate cases; `fnfl-adaptive-test` (1645/0) must stay green;
  `fnfl-safety` clean.

## Explicitly out of scope
- No change to chain depth semantics, ceilings, the dark guard, or the committed-link accounting from J14.
- No change to `--fnfl-cascade-ngram` (key width, not depth) or the 3/1 substitution gate.
- No launcher edits, no prod touch, no push - the parent gates and pushes.
