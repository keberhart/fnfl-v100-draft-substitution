# c1-fork-cuda-backend-swap
**Status:** APPLIED (committed d5b6aa827, 725d232dd, 16c6e95dd, 0b65d6d6b)
## Description & justification
The C1 lever: adopt the fork's CUDA backend wholesale — fusion dispatch layer
(ggml-cuda.cu census/try_fuse/GDN/moe-tail hooks), fused kernels (gated_delta_net, rope,
mmvf/mmvq, fattn), freetoken header, plus trial-vtable adaptations and restored
TOP_K_MASK/CONV_3D support lost in the swap. Brought fork's decode dispatch semantics
(fork GDN = 5 CUDA nodes/layer vs trial ~30 decomposed).
## Diffs
`commits.txt` — git show --stat of the four commits (multi-thousand-line surface; use
`cd <internal-notes>/20261101T224716Z/trial && git show <sha>` for full text).
## How tested
W17/W18 builder-graph identity probes, W19a conv fusion checks (tbop gate), census parity.
## Results (short)
Foundation for decode parity path; no regressions flagged at close. See docs/STATUS.md W14–W19.
