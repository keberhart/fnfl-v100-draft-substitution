#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# numa-probe drawer (fnfl-scheduling): CPU-only proofs for the E3 affinity knobs.
# Admission test: answers "does construction-time affinity inheritance work" and "do explicit
# affinity calls escape numactl masks" WITHOUT GPU, prod, or a window. Never run against :<prod-port>.
# Arg: a fork build dir with vendor/cpp-httplib/libcpp-httplib.a (default worktree-sched/build-wait).
set -uo pipefail
BUILD="${1:-$HOME/v100/fnfl-scheduling/worktree-sched/build-wait}"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d ~/logs/_misc/numa-probe-XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
LIB="$BUILD/vendor/cpp-httplib/libcpp-httplib.a"
[ -f "$LIB" ] || { echo "missing $LIB (need a fork build dir)"; exit 1; }

echo "== probe_affinity: explicit pthread affinity vs numactl cpunodebind mask =="
gcc -O0 -D_GNU_SOURCE -o "$WORK/probe_affinity" "$HERE/probe_affinity.c" -lpthread || exit 1
"$WORK/probe_affinity"
numactl --cpunodebind=1 "$WORK/probe_affinity"

echo "== probe_httppool: httplib ThreadPool construction-time affinity inheritance =="
WT="$(dirname "$BUILD")"
g++ -std=c++17 -O1 -I "$WT/vendor/cpp-httplib" -o "$WORK/probe_httppool" \
    "$HERE/probe_httppool.cpp" "$LIB" -lpthread -lssl -lcrypto -lz || exit 1
timeout 60 "$WORK/probe_httppool"
rc=$?
[ $rc -eq 0 ] && echo "DRAWER VERDICT: PASS" || echo "DRAWER VERDICT: FAIL rc=$rc"
exit $rc
