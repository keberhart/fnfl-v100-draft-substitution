#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# Build the three single-revert certification arms (CPU only; no GPU memory).
# Each arm = wave-m-base with exactly one numerics commit reverted, 2 targets only
# (llama-server + llama-perplexity), same configure options as builds/wave-m-base.
set -u
LOGROOT=$HOME/v100/builds
for s in 03b2a04af c42ef717c 1e2dd5f9c; do
    src=$LOGROOT/revert-$s/src
    echo "############ arm revert-$s: commit + configure + build ($(date -u +%FT%TZ))"
    git -C "$src" -c user.name=operator -c user.email=operator@lab commit -q -m \
        "CERT ARM revert-$s (single-suspect isolation; local to this worktree, never pushed)" || { echo "commit failed $s"; exit 1; }
    cmake -S "$src" -B "$LOGROOT/revert-$s/build" -DCMAKE_BUILD_TYPE=Release -DGGML_CUDA=ON \
         -DGGML_CUDA_ARCHITECTURES=70 -DLLAMA_BUILD_UI=OFF > "$LOGROOT/revert-$s-configure.log" 2>&1 \
        || { echo "configure FAILED $s"; tail -20 "$LOGROOT/revert-$s-configure.log"; exit 1; }
    t0=$(date +%s)
    cmake --build "$LOGROOT/revert-$s/build" -j48 --target llama-server llama-perplexity \
        > "$LOGROOT/revert-$s-build.log" 2>&1
    rc=$?; t1=$(date +%s)
    echo "arm revert-$s build rc=$rc elapsed=$((t1-t0))s"
    [ $rc -ne 0 ] && { tail -30 "$LOGROOT/revert-$s-build.log"; exit 1; }
    "$LOGROOT/revert-$s/build/bin/llama-server" --version | head -2
    "$LOGROOT/revert-$s/build/bin/llama-perplexity" --version | head -2 | tail -1
    md5sum "$LOGROOT/revert-$s/build/bin/llama-server" "$LOGROOT/revert-$s/build/bin/llama-perplexity" | tee "$LOGROOT/revert-$s.md5"
done
echo "ALL_REVERT_ARMS_BUILT $(date -u +%FT%TZ)"
