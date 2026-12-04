# w91-eh-proj-fusion
**Status:** APPLIED (uncommitted working surface) · md5 `5cdefe0bd93c49f9d12b246bdfeaaa4e`
## Description & justification
Fork fuses the `eh_proj` 2-D reshape into its builder (qwen4exp), saving ~85 ms/pp-pass of
kernel time; Nov trial built the reshape separately. Ported fork's shape into trial builder.
## Diffs
`working-surface.patch` — src/models/qwen4exp.cpp (+ src/llama-model.cpp touchpoints).
## How tested
w91 attribution window (kernel sums pre/post), folded into census baselines afterwards.
## Results (short)
≈ −85 ms/pass kernel-time removed; contributed to the kernel-parity result (w111: +65 ms).
## Caveats
working-surface.patch may contain related qwen4exp tweaks from the same session — hunks
are self-describing (eh_proj region).
