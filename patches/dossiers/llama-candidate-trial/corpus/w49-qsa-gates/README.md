# w49-qsa-gates
**Status:** APPLIED (committed 5ad2a2f31 + 08fcc1be3)
## Description & justification
Prefill quality gap (ppl) traced to QSA block-sparse selection running on prompt ubatches;
fork's prefill is dense-equivalent by construction. Gate restricts block-fast selection to
≤16 tok/ubatch (fork parity): gated ppl == dense ppl (3.3032) at zero pp speed cost.
## Diffs
`combined.patch` (git show ×2). Env knobs: `LLAMA_QSA_BLK_MAXTOK`, `LLAMA_QSA_FUSED=0`
(attribution discriminator kept).
## How tested
w49j battery (rc=0 cells), W46 attribution lineage, CERT-W47 dense GREEN.
## Results (short)
Prefill ppl RED→GREEN (3.4248→3.3032 == dense); pp speed unchanged (512 vs 507 t/s).
