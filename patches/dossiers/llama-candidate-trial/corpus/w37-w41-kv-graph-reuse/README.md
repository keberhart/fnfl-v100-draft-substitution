# w37-w41-kv-graph-reuse
**Status:** APPLIED (committed: 6fd1f4902, fba32a0c2) · pre-W98 binaries see commit era
## Description & justification
Draft/QSA graph reuse was rejected nearly every ubatch: exact-sized n_kv/mask/kpool tensors
crossed capacity every step. Fix: padded `get_n_kv` (+256 lookahead), `can_reuse_kq_mask`
accepts `ne[0] >= n_kv` (sound: full-width fill every ubatch; padded rows masked), kpool
tensors sized by `get_n_kpool_capacity` with `>=` reuse. pp32 decode 77.6→102.2 t/s (+31.8%).
## Diffs
`combined.patch` (git show of both commits, incl. W41 experiment notes + timing sinks).
## How tested
W40/W41 windows (median-of-3 decode, parity gates), W47 cert (determinism/acceptance PASS),
re-verified at wave close with w107 tallies + w108 margin experiment.
## Results (short)
+31.8% pp32 decode; determinism perfect; quality-neutral (3.4184 vs 3.4248 ±0.047).
**Open (accepted) limit:** pp ramps still rebuild every ubatch — `cr-kpool c_nkv` fails
100/100 (mask width +1024/step; lookahead cannot lead a ramp). `LLAMA_KV_N_LOOK=13824`
measured no change (w108): both stored and required widths flow through the same fn.
Both trees share this behavior; it defeats CUDA-graph capture equally on both.
## Raw evidence
`evidence/w107-rebuild-veto-tallies.txt.gz`, `evidence/w111-node-trace-{F,S}.log.gz`.
## Caveats
n_look 4096/16384 experiments measured no better (banked in fba32a0c2; do not re-litigate).
