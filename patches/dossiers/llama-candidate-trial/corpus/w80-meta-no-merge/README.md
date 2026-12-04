# w80-meta-no-merge
**Status:** APPLIED — **candidate REQUIRES runtime `GGML_META_NO_MERGE=1`**
**Base commit:** trial working tree (uncommitted meta surface) · md5 `5cdefe0bd93c49f9d12b246bdfeaaa4e`
## Description & justification
Trial built 564 cross-device AllReduce graphs per pp load vs fork's 42 — pathological
meta-merge generation. NO_MERGE mode disables cross-op merges in the meta engine: AR nodes
→ 0, tg jumps to 113.3 (> fork 109.8, first tg win), pp drops ~21%. W111 later showed AR
itself is cheap (44 ms/pass) — the mode wins for a different reason: merged graphs carry
expensive delayed-AR orchestration per launch; no-merge trades more raw launches for
cheaper steps. Operator adopted as candidate env; accept-sha drift
`3e379995cd5f` (vs fork `e8e4b48b68a2`) = fp sync-order, flagged, unresolved by design.
## Diffs
`working-surface.patch` — ggml-backend-meta.cpp env-gated mode.
## How tested
Ladder w87 (first win), census w99–w113 (walls, phases, node traces under NO_MERGE).
## Results (short)
tg 113.3 vs 109.8; pp 634 vs 804; probes above.
## Caveats
Diff is the residual surface only — the meta-engine itself landed earlier (committed);
earlier view-transparency experiment (W84) was negative and reverted.
