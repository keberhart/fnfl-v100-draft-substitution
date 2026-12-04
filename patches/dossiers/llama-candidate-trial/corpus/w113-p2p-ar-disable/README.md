# w113-p2p-ar-disable
**Status:** KEPT-OPT-IN / REJECTED-as-perf
**Base commit:** trial working tree (uncommitted) · md5 `5cdefe0bd93c49f9d12b246bdfeaaa4e`
## Description & justification
Hypothesis (inheriting the 2026-10-19 AR decision context): the trial's 564 in-graph
cross-device AllReduce graphs could be the pp tax *while keeping op merges*; disabling
in-graph P2P AR (→ NCCL reductions) might beat `GGML_META_NO_MERGE=1`.
## Diffs
`working-surface.patch` — env gate at top of `ggml_backend_cuda_p2p_ar_init` in
ggml-cuda.cu: `GGML_CUDA_P2P_AR_DISABLE=1` → returns nullptr.
## How tested
w113 census: S arm = merges ON + P2P_AR_DISABLE=1 + STEP_TIMING=1 (NO NO_MERGE), vs
candidate baseline (w110/w112 walls) and fork.
## Results (short)
probe wall **16.02 s vs candidate 15.2–15.4 vs fork 12.9–13.4**. Worse than NO_MERGE.
(Independent proof AR is innocent: w111 node-trace shows fork's own AR = 175 ms over the
whole run ≈ 44 ms/pass.) Lever closed; env kept as diagnostic.
## Raw evidence
`evidence/S.probe.json`, `evidence/w113-steps.txt.gz`; run dir
`<internal-notes>/out/20261104-184300-w14`.
