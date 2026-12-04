#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# VENDOR PROVENANCE: snapshot of ~/ppbench/bench_all.sh at 6639f3ad99bc6e4436dc959a76baff5f (copied 2026-10-25T20:48:34+00:00, read-only upstream of this copy; edit here freely, never in place there).
# Retarget binary/model/port paths to ~/v100 layouts at Wave M; original stays at ~/ppbench (read-only).
# bench_all.sh PORT RUNDIR - consolidated pp + tg benchmark (values hardcoded for consistency).
#   pp: warmup + 16384-token nonce prompt, dmon + numastat delta (ex-probe_run.sh)
#   tg: tgbench.py miss 512 pts / 192 gen / 6 trials (ex-tg_runner.sh), dmon during decode
# All artifacts land in RUNDIR. Output is live on the calling terminal (llama-launch tees it).
#   long-context tg (2026-09-29): TG_MODE=ctx<TOKENS> builds the decode prefix from
#     corpus.txt instead of synthetic filler, e.g. TG_MODE=ctx8192 TG_NGEN=256.
#     corpus.txt currently holds ~77k tokens, so realistic-corpus depth tops out ~64k.
#   PCM telemetry (2026-09-29): pcm_probe.py samples Intel pcm-sensor-server (port
#     9738) across BOTH measured windows -> pcm_pp.csv / pcm_tg.csv (per socket per
#     sec: DRAM r/w GB/s, UPI GB/s, local/remote request ratio, core+uncore MHz, IPC,
#     L3 miss rate, package W). PCM=0 disables; PCM_URL overrides the endpoint.
#   pre-flight (2026-09-29): port ownership check + warning if a server is already up
#   on a *different* port (A/B ladder insurance).
set -uo pipefail
PPBENCH=${LLAMA_PPBENCH:-$HOME/ppbench}
PPBENCH_CORPUS=$PPBENCH/corpus.txt
PORT=${1:?usage: bench_all.sh PORT RUNDIR}; RUNDIR=${2:?}
PP_TOKENS=${PP_TOKENS:-16384}
TG_MODE=${TG_MODE:-miss}
TG_NPTS=${TG_NPTS:-512}
TG_NGEN=${TG_NGEN:-192}
TG_RUNS=${TG_RUNS:-6}
PCM=${PCM:-1}
PCM_URL=${PCM_URL:-http://127.0.0.1:9738}
PCM_PROBE=$PPBENCH/pcm_probe.py
BYTES_PER_TOKEN=6
SLOG="$RUNDIR/server.log"
# FAIL CLOSED on the run dir (J4, 2026-11-26): every pp/tg instrument writes RELATIVE to the
# cwd - dmon.csv, body_pp.json, resp_pp.json, numastat.csv, dmon_tg.csv, pcm_*.csv. A missing or
# uncreatable RUNDIR used to leave `cd` silently failing (no set -e here) and litter the CALLER's
# directory; that produced the recurring mystery burst in <internal-notes> during prod-down phases.
mkdir -p "$RUNDIR" || { echo "bench_all: cannot create RUNDIR '$RUNDIR' - refusing to run" >&2; exit 1; }
cd "$RUNDIR" || { echo "bench_all: cannot cd into RUNDIR '$RUNDIR' - refusing to run" >&2; exit 1; }
echo "bench_all: port=$PORT run=$RUNDIR | pp=${PP_TOKENS}tok | tg=$TG_MODE ${TG_NPTS}/${TG_NGEN}x${TG_RUNS}"

########## PCM telemetry helpers ##########
# absolute counters + our own bracketing => exact per-socket deltas for each window.
pcm_start() {   # $1 = tag (pp|tg)
    [ "$PCM" = "1" ] || return 0
    [ -x "$PCM_PROBE" ] || { echo "pcm: probe missing ($PCM_PROBE), skipping"; return 0; }
    if ! curl -sf -m 5 -H 'Accept: application/json' "$PCM_URL/" -o /dev/null 2>/dev/null; then
        echo "pcm: sensor server not answering at $PCM_URL - continuing without it"
        PCM=0; return 0
    fi
    PCM_STOPF="$RUNDIR/.pcm_stop_$1"; rm -f "$PCM_STOPF"
    PCM_STOP="$PCM_STOPF" PCM_URL="$PCM_URL" python3 "$PCM_PROBE" "$1" "$RUNDIR/pcm_$1.csv" &
    PCM_PID=$!
    echo "pcm: sampling $1 -> pcm_$1.csv"
}
pcm_stop() {   # $1 = tag
    [ "$PCM" = "1" ] || return 0
    [ -n "${PCM_PID:-}" ] || return 0
    touch "${PCM_STOPF:-/dev/null}"
    wait "$PCM_PID" 2>/dev/null
    PCM_PID=""
    pcm_summary "$1"
}
pcm_summary() {
    local f="$RUNDIR/pcm_$1.csv"
    [ -s "$f" ] || return 0
    awk -F, 'NR>1 && $2!="" {
        s=$2; n[s]++;
        rd[s]+=$3; wr[s]+=$4; uo[s]+=$6; lr[s]+=$7; rr[s]+=$8;
        mhz[s]+=$9; uc[s]+=$10; w[s]+=$13;
        if($3+0>maxrd[s]) maxrd[s]=$3+0;
        if($6+0>maxu[s])  maxu[s]=$6+0;
        if($11!=""){ipc[s]+=$11; ni[s]++}
        if($12!=""){l3[s]+=$12; nl[s]++}
    } END {
        printf "pcm %s: per-socket averages over the sampled window\n", t
        printf "  sock  DRAMrd(max)  DRAMwr   UPIout(max)  local/rem  coreMHz  uncoreMHz   IPC    L3miss%%   pkgW\n"
        for (k in n) {
            ci = (ni[k] ? sprintf("%.2f", ipc[k]/ni[k]) : "-")
            c3 = (nl[k] ? sprintf("%5.1f", 100*l3[k]/nl[k]) : "    -")
            printf "  s%-4s %5.2f (%5.2f) %6.2f   %5.2f (%5.2f)   %d/%-4d   %6.0f   %8.0f   %s  %s  %6.1f\n",
                k, rd[k]/n[k], maxrd[k], wr[k]/n[k], uo[k]/n[k], maxu[k],
                int(lr[k]/n[k]+0.5), int(rr[k]/n[k]+0.5), mhz[k]/n[k], uc[k]/n[k], ci, c3, w[k]/n[k]
        }
    }' t="$1" "$f"
}

########## pre-flight ##########
echo "== pre-flight =="
PORT_PID=$(ss -ltnpH "sport = :$PORT" 2>/dev/null | head -1 | grep -oP 'pid=\K[0-9]+' || true)
if [ -z "$PORT_PID" ]; then
    echo "FATAL: port $PORT has no listener"
    pgrep -af 'llama-server' | head -3 || echo "(no llama-server running at all)"
    echo "start the server for this arm before benching"
    exit 1
fi
PORT_MODEL=$(tr '\0' ' ' < /proc/$PORT_PID/cmdline 2>/dev/null | grep -oP '(?<=--model )\S+')
echo "listener: pid $PORT_PID model ${PORT_MODEL:-?}"
# W117 incident 2026-11-05: a window may only bench the server it spawned. The caller exports
# BENCH_OWNER_PID (pid it booted); a listener mismatch is FATAL, never a silent fallback.
# W117 incident 2026-11-05: a window may only bench the server it spawned. The caller exports
# BENCH_OWNER_PID (pid it booted); a listener mismatch is FATAL, never a silent fallback.
# Group-aware: llama-server forks (wrapper -> server child holds the listener); ownership =
# same process group (W117-ppskip run2 false FATAL: listener 3394229 vs wrapper 3394227).
if [ -n "${BENCH_OWNER_PID:-}" ]; then
    _opl=$(ps -o pgid= "$BENCH_OWNER_PID" 2>/dev/null | tr -d ' ')
    _lpl=$(ps -o pgid= "$PORT_PID"   2>/dev/null | tr -d ' ')
    _own=0
    [ "$PORT_PID" = "$BENCH_OWNER_PID" ] && _own=1
    # session clause: a setsid'd window puts wrapper+profiler+server in ONE session even when
    # nsys gives the app a new pgid. Strangers (prod, side services, other users) live in other
    # sessions -> fail-closed preserved (winharness selftest proves the unrelated-pid refusal).
    _so=$(ps -o sid= "$BENCH_OWNER_PID" 2>/dev/null | tr -d ' '); _sl=$(ps -o sid= "$PORT_PID" 2>/dev/null | tr -d ' ')
    { [ -n "$_so" ] && [ "$_so" = "$_sl" ]; } && _own=1
    { [ -n "$_opl" ] && [ "$_opl" = "$_lpl" ]; } && _own=1
    # W123f (mirrors harness a776e1e): profiler wrappers (nsys) put the server in a NEW pgroup;
    # accept our pid anywhere in the listener ancestor chain. Strictly additive.
    _cur=$PORT_PID
    while [ "${_cur:-0}" -gt 1 ] 2>/dev/null; do
      [ "$_cur" = "$BENCH_OWNER_PID" ] && { _own=1; break; }
      _cur=$(awk '{print $4}' /proc/$_cur/stat 2>/dev/null) || break
      [ -n "$_cur" ] || break
    done
    # profiler-mark clause (W123h): nsys moves the app subtree into its OWN session/pgroup and
    # may reparent via nsys-launcher, breaking pid/pgid/sid/ancestor proofs. Accept instead if
    # ANY listener ancestor's cmdline carries BENCH_OWNER_MARK - the window's unique rundir path
    # handed to `nsys profile -o`, which no stranger (prod, :8094/:<coder-port>, other users) can hold.
    if [ "$_own" = 0 ] && [ -n "${BENCH_OWNER_MARK:-}" ]; then
      _cur=$PORT_PID
      while [ "${_cur:-0}" -gt 1 ] 2>/dev/null; do
        if tr '\0' ' ' < /proc/$_cur/cmdline 2>/dev/null | grep -qF -- "$BENCH_OWNER_MARK"; then _own=1; break; fi
        # env survives exec AND setsid reparenting: the boot env carries the mark to the server itself
        if tr '\0' '\n' < /proc/$_cur/environ 2>/dev/null | grep -qF -- "$BENCH_OWNER_MARK"; then _own=1; break; fi
        _cur=$(awk '{print $4}' /proc/$_cur/stat 2>/dev/null) || break
        [ -n "$_cur" ] || break
      done
    fi
    if [ "$_own" = 0 ]; then
        echo "FATAL: port $PORT listener is pid $PORT_PID but the bench caller spawned $BENCH_OWNER_PID (pgid $_opl vs $_lpl) - refusing to measure a server we did not boot"
        exit 1
    fi
fi
# W117 incident 2026-11-05: a window may only bench the server it spawned. The caller exports
# ownership: single block above (a W117-era duplicate here silently vetoed
# profiler-wrapped servers even after the block above accepted - removed 2026-11-05 W123j).
# server.log lives in the run dir only when llama-launch created it; when benching a
# server started elsewhere, recover the log from the process' own fds.
if [ ! -f "$SLOG" ]; then
    RESOLVED=$(ls -l /proc/$PORT_PID/fd 2>/dev/null | grep -oE '/[^ ]*server\.log' | head -1 || true)
    if [ -n "$RESOLVED" ] && [ -f "$RESOLVED" ]; then
        echo "note: $SLOG absent; reading timings from $RESOLVED"
        SLOG="$RESOLVED"
    else
        echo "WARNING: no server log for pid $PORT_PID - tgbench will fall back to wall-clock decode"
    fi
fi
OTHER=$(ss -ltnpH 2>/dev/null | grep -oP 'llama-server[^ ]* --model \K\S+' | sort -u | while read -r m; do
    [ "$m" = "$PORT_MODEL" ] || echo "$m"
done)
if [ -n "$OTHER" ]; then
    echo "WARNING: other server(s) listening on different port(s):"
    echo "$OTHER" | sed 's/^/    /'
    echo "          stopping them frees RAM + GPU VRAM for this arm"
fi

########## PP ##########
if [ "${SKIP_PP:-0}" = "1" ]; then
    echo "== PP: skipped (SKIP_PP=1) =="
else
    echo "== PP: warmup (untimed) =="
    SALT=$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')
    jq -n --arg s "warmup-$(date +%s%N)-$SALT hello world warmup." \
      '{prompt: $s, max_tokens: 1, temperature: 1.0, stream: false}' \
      | curl -s "http://127.0.0.1:$PORT/completion" --data-binary @- -o /dev/null
    echo "== PP: ${PP_TOKENS}-token nonce prompt =="
    nvidia-smi dmon -s pucm > dmon.csv 2>/dev/null &
    DMON=$!
    pcm_start pp
    NUMA_BEFORE=$(numastat -c 2>/dev/null || true)
    B=$(( PP_TOKENS * BYTES_PER_TOKEN ))
    SIZE=$(stat -c%s "$PPBENCH_CORPUS")
    # W5 defect (pinned as w7's verdict gate): a RANDOM offset + RANDOM nonce made the
    # pp prompt differ byte-wise between arms (prompt_n 27186 vs 25267 last window), so
    # pp tok/s was never comparable and the gate always denied the verdict. Deterministic
    # by RUNDIR instead: both arms of one run get identical bytes; KV-cache carry-over
    # does not apply because each arm is a fresh server process (and the warmup above
    # stays random, so no cross-run prefix reuse is implied). PP_OFF overrides for ad-hoc.
    # Seed on the PARENT run dir: bench_all is called per arm (RUNDIR=$RUN/<arm>), so
    # a RUNDIR-derived seed is by construction DIFFERENT per arm - last take's "fix"
    # still produced 23546 vs 28504 prompt_n. dirname is the shared run identity.
    OFF=${PP_OFF:-$(( $(basename "$(dirname "$RUNDIR")" | cksum | cut -d' ' -f1) % (SIZE - B) ))}
    NONCE="ppb-$(basename "$(dirname "$RUNDIR")") |"
    tail -c +$((OFF+1)) "$PPBENCH_CORPUS" | head -c "$B" | iconv -f utf-8 -t utf-8 -c - | \
      jq -Rs --arg nonce "$NONCE" '{prompt: ($nonce + .), max_tokens: 1, temperature: 1.0, stream: false}' > body_pp.json
    curl -s "http://127.0.0.1:$PORT/completion" -H "Content-Type: application/json" --data-binary @body_pp.json -o resp_pp.json
    jq '.timings | {prompt_n, prompt_per_second, prompt_ms}' resp_pp.json
    kill $DMON 2>/dev/null; wait $DMON 2>/dev/null
    NUMA_AFTER=$(numastat -c 2>/dev/null || true)
    parse() { echo "$1" | awk '{r=tolower($1);s=0;for(i=2;i<NF;i++)s+=$i; r~/^numa_miss/&&(m+=s); r~/^local_node/&&(l+=s)} END{print l+0,m+0}'; }
    pcm_stop pp
    read -r l1 o1 <<< "$(parse "$NUMA_BEFORE")"; read -r l2 o2 <<< "$(parse "$NUMA_AFTER")"
    dl=$((l2-l1)); do_=$((o2-o1)); tot=$((dl+do_))
    if [ "$tot" -gt 0 ]; then upi=$(awk -v l=$dl -v o=$do_ 'BEGIN{printf "%.4f", o/(l+o)}'); fi
    printf "numastat: local=%s other=%s upi_ratio=%s\n" "$dl" "$do_" "${upi:-unk}" > numastat.csv
    cat numastat.csv

fi
########## TG ##########
echo "== TG: $TG_MODE ${TG_NPTS}pts/${TG_NGEN}gen x${TG_RUNS} (live per-trial) =="
nvidia-smi dmon -s pucm > dmon_tg.csv 2>/dev/null &
DMON_TG=$!
pcm_start tg
python3 "$PPBENCH/tgbench.py" "$PORT" "$SLOG" "$TG_MODE" "$TG_NPTS" "$TG_NGEN" "$TG_RUNS"
RC=$?
kill $DMON_TG 2>/dev/null; wait $DMON_TG 2>/dev/null
pcm_stop tg
mv -f tgbench_${TG_MODE}_${TG_NPTS}.csv "tg_${TG_MODE}_${TG_NPTS}_${TG_NGEN}_${TG_RUNS}.csv" 2>/dev/null || true
echo "bench_all: done. artifacts: $(ls -1 | tr '\n' ' ')"
