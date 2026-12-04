#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# Build ONLY test-backend-ops for the QSA-flip candidate (CPU only; no GPU memory).
# Contract (STATUS next_actions / task G1 prep): fresh tree <internal-notes>/wave-m-flip-tests,
# SAME build config as builds/wave-m-flip - achieved by copying its CMakeCache.txt verbatim
# (it carries e.g. GGML_CUDA_FA_QUANTS=q4_0;q8_0;f16;bf16 and GGML_NATIVE=ON, which a bare
# reconfigure might not reproduce) and rewriting only the tree paths. Tests are enabled
# explicitly (-DLLAMA_BUILD_TESTS=ON is what the copied cache already says); only the
# test-backend-ops target is built. Mirrors build_flip.sh's worktree-from-rebase-trial flow.
set -eu
SHA=c02749839ab83c87da2f1e2b1cebabed4548b633
LOGROOT=$HOME/v100/builds
src=$LOGROOT/wave-m-flip-tests/src
build=$LOGROOT/wave-m-flip-tests/build
echo "############ wave-m-flip-tests: worktree + cache-copy + configure + build ($(date -u +%FT%TZ))"
git -C "$HOME/v100/rebase-trial" worktree add --detach "$src" "$SHA"
mkdir -p "$build"
sed 's|<internal-notes>/wave-m-flip/|<internal-notes>/wave-m-flip-tests/|g' \
    "$LOGROOT/wave-m-flip/build/CMakeCache.txt" > "$build/CMakeCache.txt"
# sanity: the rewrite must have moved the home dir and kept the CUDA identity
grep -q 'CMAKE_HOME_DIRECTORY:INTERNAL=<internal-notes>/wave-m-flip-tests/src' "$build/CMakeCache.txt"
grep -q '^GGML_CUDA:BOOL=ON' "$build/CMakeCache.txt"
cmake -S "$src" -B "$build" -DLLAMA_BUILD_TESTS=ON \
    > "$LOGROOT/wave-m-flip-tests-configure.log" 2>&1 \
    || { echo "configure FAILED"; tail -20 "$LOGROOT/wave-m-flip-tests-configure.log"; exit 1; }
# every CUDA-identity flag must match the cert build exactly - diff the normalized caches
diff <(grep -E '^(GGML|LLAMA|CMAKE_BUILD_TYPE|BUILD_SHARED)' "$LOGROOT/wave-m-flip/build/CMakeCache.txt" | sort) \
     <(grep -E '^(GGML|LLAMA|CMAKE_BUILD_TYPE|BUILD_SHARED)' "$build/CMakeCache.txt" | sort) \
     > "$LOGROOT/wave-m-flip-tests-cachediff.txt" || { echo "cache drift vs wave-m-flip:"; cat "$LOGROOT/wave-m-flip-tests-cachediff.txt"; exit 1; }
t0=$(date +%s)
cmake --build "$build" -j48 --target test-backend-ops \
    > "$LOGROOT/wave-m-flip-tests-build.log" 2>&1
rc=$?; t1=$(date +%s)
echo "wave-m-flip-tests build rc=$rc elapsed=$((t1-t0))s"
[ $rc -ne 0 ] && { tail -30 "$LOGROOT/wave-m-flip-tests-build.log"; exit 1; }
md5sum "$build/bin/test-backend-ops" | tee "$LOGROOT/wave-m-flip-tests.md5"
echo "ALL_TESTS_BUILT $(date -u +%FT%TZ)"
