# m22c-conv-strided-slot
**Status:** APPLIED (committed a2b196d60)
## Description & justification
Conv-state checkpoint-slot copies built `ggml_cont` staging every pass (copy storm,
−10134 nodes/100 t). Strided copy = exact fork parity. (Predecessor M22 slot-0-only was
REVERTED 67422da49: EOS garbage at 29t — slot copies are load-bearing on the new base.)
## Diffs
`patch.diff` (git show a2b196d60).
## Results (short)
W19a GREEN: output identical, tbop 23418/0 FAIL.
