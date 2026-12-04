# build recipes (vendored 2026-10-28)

Provenance: copied from <internal-notes>/{build_reverts.sh,build_flip.sh,build_flip_tests.sh}.
These are the reference recipes for certification-arm builds. All are CPU-only by
construction: they configure and compile; they never allocate GPU memory (`--version`
checks only). Builds run -j48 with prod up (operator directive).

## Common configure line (identical in every arm since Wave 1)

    cmake -S <src> -B <build> -DCMAKE_BUILD_TYPE=Release -DGGML_CUDA=ON \
          -DGGML_CUDA_ARCHITECTURES=70 -DLLAMA_BUILD_UI=OFF

Targets: `llama-server llama-perplexity` (+ `llama-cli` in build_flip.sh, added for its
`--version` gate). Verification tail of every recipe: both `--version` outputs, then
`md5sum ... | tee <arm>.md5` next to the build dir.

## The step build_reverts.sh does NOT show (worktree prep)

build_reverts.sh assumes `revert-<sha>/src` already exists with the revert applied and
STAGED; its first action is committing that staged revert ("never pushed"). Full recipe
for a new single-revert arm (e.g. revert-5f1d8391b onto c02749839):

    git -C <internal-notes> worktree add --detach \
        <internal-notes>/revert-5f1d8391b/src c02749839
    git -C <internal-notes>/revert-5f1d8391b/src revert -n --no-commit 5f1d8391b
    # conflicts here = STOP and report per brief; do not hand-resolve semantics
    # then run the per-arm loop (commit + cmake + build + verify) from build_reverts.sh,
    # with s=5f1d8391b.

If `git revert -n` conflicts (5f1d8391b touches qwen4exp.cpp code later commits moved):
record the conflict hunks, stop, report — the W6 brief forbids silent semantic resolution.

## Naming discipline

- Never rebuild `builds/wave-m-base` (cert md5 reference: see STATUS §2.2 table).
- Arm md5 files live at `builds/<arm>.md5`; w4/w5/w6 scripts pin against those values.
- Empty stub dir `builds/revert-5f1d8391b/` exists from W5 prep and was NEVER built —
  W6 Step 1 fills it (or rebuilds cleanly under the same name and records a fresh md5).
