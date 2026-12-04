# w98-batch-input-copies
**Status:** APPLIED (kept by lab decision despite ~neutral µs — correctness argument)
**Base commit:** trial working tree (uncommitted surface; tree history 5c67d7e2d) · binary md5 `5cdefe0bd93c49f9d12b246bdfeaaa4e`
## Description & justification
Mainline's split-exec copies each host-memory user input with a per-input sync + blocking
copy. The fork queues *all* FLAG_INPUT host copies via `tensor_set_async` and waits once
(same safety guarantee: data committed before return, one sync instead of N; runs before
other-backend copies so it never waits on another device's compute). Ported onto the
Nov-era `ggml_backend_sched_copy_input` two-pass structure with an `input_done[]` skip.
## Diffs
`patch.diff` — `git diff -- ggml/src/ggml-backend.cpp` (pre-pass + skip conditions).
## Runtime env
`GGML_SCHED_SYNC_INPUTS=1` opts out (restores per-input behavior). Default = batched.
## How tested
Census windows w99–w110 (see harness): probe walls, step-timing `inputs` phase per pp1024
step on both arms; verified compiled via `strings libggml-base.so* | grep GGML_SCHED_SYNC_INPUTS`.
## Results (short)
inputs phase ≈ 1.0–1.5 ms/ubatch both before/after at pp scale (small tensor count);
probe walls unchanged within noise (15.2–15.4 s). Not the gap; kept as portable correctness.
## Raw evidence
`evidence/wall-clock-summary.txt` (w104/106/110/112/113 probe walls + guards);
`evidence/` also mirrored under w104 probe family dir.
## Caveats
Diff may intermix with other uncommitted ggml-backend.cpp tweaks made same-session (none known).
