> Pre-rename note (2026-12-15): published as `docs/methodology/DRAFT-CHAIN-VETO.md`. The title kept our internal work-item label; the content below is the original dated design record, unrewritten. The feature's published name is **draft-substitution veto**; the flags are `--fnfl-draft-chain-veto` and `--fnfl-draft-chain-cycle-window`.

# J19 stage-1 — cascade veto: seam decision (short form; live incident 20261209 shows long-form prose on the live drafter is itself an attractor)

## What F1 says (STATUS 34)
- samp.cu accept test `u*q(x) < p(x)`: a cascade token with no mass in the target row (`wx=0, qx=0`) is accepted with probability 1.
- Host-decidable slice: cascade tokens OUTSIDE the 65536-token draft subset always have `qx=0` -> always free-accept. Stage-1 vetoes exactly this slice. In-subset-but-out-of-kept-list tokens need a kernel-side mass bit: stage-2, after the w247 datum.

## Seam map (verified)
- `step_propose` (runtime.cpp:146): chain k>=1 writes `s.prop[0..k-1]`, `s.chain_k=k`, `s.cascade=true`; substitute writes `s.prop[s.d-1]`; append writes `s.prop[d]`.
- `t.verify` -> `round_result rv` (target.h:87): `rv.out[0..n_out-1]` = accepted drafts then residual/bonus. Row `j+1` == proposal `j`.
- `step_cut` (runtime.cpp:215): EOG scan at row `j` truncates via `t.cut(j+1, s.n_before + j + 2, err)`; sets `s.n_out=j+1`, `s.cut=true`.
- `target::cut` (target.cpp:2017): the ledger/version truncation primitive; `draft_n_` rollback + `keep_processed` handled by existing paths (step_close's `draft_catchup` follows with the reduced `s.n_out`; the joint alone-path calls `t.keep_processed` after cut, runtime.cpp:1862).
- Single-slot: engine::step -> step_close -> step_cut (runtime.cpp:141-143, 205-212). Joint: step_joint_body calls step_cut per member (runtime.cpp:1686, 1694).

## Veto rule (the EOG precedent, exact)
- Cascade candidate row: `j = 1 .. s.d` with the proposal index `j-1` in the cascade set:
  chain: `j-1 < s.chain_k`; substitute: `j-1 == s.d-1 && s.cascade`; append: `j-1 == s.d-1 && s.cascade`.
- If `--fnfl-cascade-veto subset` and `rv.out[j]` NOT in the draft subset -> `t.cut(j, s.n_before + j + 1, err)`, `s.n_out = j`, `s.veto_cut = true`.
  - `j >= 1` keeps >= 2 rows (bonus/correction stays the pending token), same shape as an EOG cut at row `j-1`.
  - Substitute mode: no fallback token can be re-committed (its logits are gone) -> truncate like chain; the NEXT step re-drafts.
- Livelock guard (C3): per slot `veto_cooldown`; a veto sets it; while set, the chain hook returns k 0 and the substitute hook skips; cleared when a step commits without veto. A repeat veto of the same context is impossible.
- Ledger purity (C4): a vetoed token never enters the ledger -> `cascade_sync` never observes it -> the table cannot learn vetoed transitions.

## Witness (J18, census-only when cascade on)
- Per slot: `casc_free` (cascade proposals COMMITTED out-of-subset = the free-accept slice, counted when veto OFF), `casc_vetoed` (truncations, veto ON), `casc_proposals`.
- Census: extend `FNFL chain:` line (`free N vetoed M`) and the `FNFL cascade:` line (`free N vetoed M`) — new trailing fields, existing prefix text unchanged.
- /metrics: `llamacpp:fnfl_chain_free_total`, `llamacpp:fnfl_chain_veto_total` behind the existing `metrics.fnfl_chain_steps > 0 || gated > 0 || free > 0 || vetoed > 0` guard (server-task.cpp:1681 pattern).
- Settings line: appends `veto subset)` ONLY when armed; `off` prints nothing new (off-invariance C1).

## Files
- new `fn/runtime/cascade_veto.h` (header-only: `veto_mode`, `cascade_row_is_cascade`, `veto_state` cooldown, `subset_membership` helper) + `fn/runtime/cascade_veto_test.cpp`.
- runtime.h/.cpp (config, slot state, step_cut wrapper `step_close` path + joint path, census), arg.cpp + common.h (knob `--fnfl-cascade-veto off|subset` with the canonical `--fnfl-draft-chain-veto` + deprecation alias per the s10 map), server-task.{h,cpp} (metrics), cascade_chain_test additions for the pure pieces.

## Contracts (unchanged from the brief)
C1 off-invariance; C2 host-only (samp.cu untouched); C3 cooldown; C4 ledger purity; C5 hooks pass.
