#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# Build the QSA-flip confirmation arm (CPU only; no GPU memory). Mirrors build_reverts.sh:
# same configure options, -j48, server+ppl targets; llama-cli added because the flip gate
# checks `llama-cli --version`. Never touches builds/wave-m-base (cert reference).
set -eu
SHA=c02749839ab83c87da2f1e2b1cebabed4548b633
LOGROOT=$HOME/v100/builds
src=$LOGROOT/wave-m-flip/src
build=$LOGROOT/wave-m-flip/build
echo "############ wave-m-flip: worktree + configure + build ($(date -u +%FT%TZ))"
git -C "$HOME/v100/rebase-trial" worktree add --detach "$src" "$SHA"
cmake -S "$src" -B "$build" -DCMAKE_BUILD_TYPE=Release -DGGML_CUDA=ON \
     -DGGML_CUDA_ARCHITECTURES=70 -DLLAMA_BUILD_UI=OFF > "$LOGROOT/wave-m-flip-configure.log" 2>&1 \
    || { echo "configure FAILED"; tail -20 "$LOGROOT/wave-m-flip-configure.log"; exit 1; }
t0=$(date +%s)
cmake --build "$build" -j48 --target llama-server llama-perplexity llama-cli \
    > "$LOGROOT/wave-m-flip-build.log" 2>&1
rc=$?; t1=$(date +%s)
echo "wave-m-flip build rc=$rc elapsed=$((t1-t0))s"
[ $rc -ne 0 ] && { tail -30 "$LOGROOT/wave-m-flip-build.log"; exit 1; }
"$build/bin/llama-server" --version | head -2
"$build/bin/llama-perplexity" --version | head -2 | tail -1
"$build/bin/llama-cli" --version | head -2 | tail -1
md5sum "$build/bin/llama-server" "$build/bin/llama-perplexity" | tee "$LOGROOT/wave-m-flip.md5"
echo "ALL_FLIP_BUILT $(date -u +%FT%TZ)"
