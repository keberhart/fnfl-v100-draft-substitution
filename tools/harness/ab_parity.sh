#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# VENDOR PROVENANCE: snapshot of ~/ppbench/ab_parity.sh at e39b079eb98b98e923340188d84a8de8 (copied 2026-10-25T20:48:34+00:00, read-only upstream of this copy; edit here freely, never in place there).
# Its CTL_MD5 pin 406430ad616c5b66a47965f67801bd9c is STALE. At Wave-M retarget use <internal-notes>/fork-7fe450e1 MD5SUMS (live fork binary md5 b86b6c32... 2026-10-25; c13a55b5... is the main-shim build, not the fork). Paths must move to <internal-notes>,frozen}.
# ab_parity.sh - MERGE-PARITY GATE (protocol step that precedes every patch validation).
# Arms differ ONLY by binary: frozen stage-1 control (build/) vs merged branch tip
# (build-qsa/), identical configs, no env deltas, default (mask) path on both sides.
# Bar (exact/refactor class = BYTE PARITY): greedy out_sha per trial must match across
# arms. Plus a decode band: merged kernel changes (e.g. #30517 MMVQ) may legitimately
# move speed - inside +/-5% of the control is a clean pass; beyond +-10% is investigated,
# never quoted from a light run. Guards: control md5 preflight (aborts if the frozen
# binary changed), no QSA env on either side, no gather-engagement in either log.
# Light by default (LAUNCHES=1 -> 2 launches). Refuses while a server is up; ESTIMATE=1
# is read-only. Ends leaving the cards free for the user to relaunch prod.
set -euo pipefail

CTL=${CTL:-$HOME/llama.cpp/main-shim/build/bin/llama-server}
CTL_MD5=${CTL_MD5:-406430ad616c5b66a47965f67801bd9c}
MRG=${MRG:-$HOME/llama.cpp/main-shim/build-qsa/bin/llama-server}
CFG_CTL=${CFG_CTL:-$HOME/config/llama-launch/iq3-parity-ctl.json}
CFG_MRG=${CFG_MRG:-$HOME/config/llama-launch/iq3-parity-merged.json}
NAME=ab-merge-parity-$(date +%Y%m%d-%H%M%S)
PPROOT=$HOME/logs/pp/$NAME
LAUNCHES=${LAUNCHES:-1}      # light gate: 1 -> 2 launches (ctl, mrg)
CTX=${CTX:-32768}
RUNS=${RUNS:-4}
NGEN=${NGEN:-192}
MIN_TRIALS=${MIN_TRIALS:-2}

[ -x "$CTL" ] && [ -x "$MRG" ] || { echo "missing binary: $CTL or $MRG"; exit 2; }
[ -f "$CFG_CTL" ] && [ -f "$CFG_MRG" ] || { echo "missing configs"; exit 2; }
real=$(md5sum "$CTL" | cut -d' ' -f1)
[ "$real" = "$CTL_MD5" ] || { echo "ABORT: control binary md5 is $real, expected $CTL_MD5."; \
    echo "the frozen control changed - a merge-parity gate against it is meaningless."; exit 2; }
echo "control md5 verified ($CTL_MD5); merged md5: $(md5sum "$MRG" | cut -d' ' -f1)"
if pgrep -x llama-server >/dev/null && [ "${FORCE:-0}" != 1 ] && [ "${ESTIMATE:-0}" != 1 ]; then
    echo "refusing to start: a llama-server is already up (the gate needs both cards):"
    pgrep -ax llama-server | sed 's/^/    /'
    echo "  stop prod yourself, rerun, relaunch prod afterwards. FORCE=1 to override anyway."
    exit 1
fi
if [ "${ESTIMATE:-0}" = 1 ]; then
    echo "arms   : ctl=control binary, mrg=merged tip binary; identical configs/env, mask path both"
    echo "shape  : ctx=$CTX RUNS=$RUNS NGEN=$NGEN greedy, launches=$LAUNCHES (alternating, ctl last-only cycle)"
    echo "estimate: ~12 min/launch x $((2*LAUNCHES)) = ~$((24*LAUNCHES)) min total"
    echo "guards : control md5, env-zero (no QWEN4EXP_*), no gather engagement in either log, sha byte-parity, decode band"
    echo; echo "[estimate only - nothing launched]"; exit 0
fi

wait_health(){ local hp=$1 t=0; while [ $t -lt 900 ]; do
    curl -sf "http://127.0.0.1:$hp/health" >/dev/null 2>&1 && return 0
    sleep 3; t=$((t+3)); done; return 1; }

read_metrics(){
python3 - "$1" "$MIN_TRIALS" <<'PY'
import csv, glob, os, statistics, sys
run = sys.argv[1]
files = sorted(glob.glob(os.path.join(run, "tg_*.csv")), key=os.path.getmtime)
if not files:
    print("valid=0 of 0 dec_med=na gpu_med=na pp_med=na tg_med=na ok=no shas="); raise SystemExit
rows = list(csv.DictReader(open(files[-1])))
mintr = int(sys.argv[2])
def f(v):
    try: return float(v)
    except (TypeError, ValueError): return None
ok = [r for r in rows if (f(r.get("tg_tok")) or 0) > 1 and (f(r.get("spec_steps")) or 0) > 0]
def med(k):
    v = [f(r[k]) for r in ok if f(r.get(k)) is not None]
    return f"{statistics.median(v):.2f}" if v else "na"
shas = ",".join(r.get("out_sha", "-") for r in rows)
print(f"valid={len(ok)} of {len(rows)} dec_med={med('dec_ms_step')} gpu_med={med('gpu_ms_step')} "
      f"pp_med={med('pp_tps')} tg_med={med('tg_tps')} ok={'yes' if len(ok) >= mintr else 'no'} shas={shas}")
PY
}

declare -A M SHA
CTLOK=0; MRGOK=0
launch(){ # $1 = ctl|mrg ; $2 = launch index
  local arm=$1 idx=$2 cfg cfgname port pid rundir slog
  cfg=$([ "$arm" = mrg ] && echo "$CFG_MRG" || echo "$CFG_CTL")
  cfgname=$(basename "$cfg" .json)
  port=$(jq -r '.port' "$cfg")
  rundir=$PPROOT/$arm-$idx
  mkdir -p "$rundir"
  echo "---- launch $arm #$idx ($cfgname) -> $rundir ----"
  ~/bin/llama-launch "$cfgname" --quiet | sed 's/^/    /'
  pid=$(pgrep -f -- "--port $port" | head -1) || true
  [ -n "$pid" ] || { echo "BUG: no process matches --port $port"; return 1; }
  echo "  pid $pid on port $port, waiting for /health ..."
  if ! wait_health "$port"; then echo "FAILED health ($arm #$idx pid $pid)"; kill "$pid" 2>/dev/null || true; return 1; fi
  local envline; envline=$(tr '\0' '\n' < "/proc/$pid/environ" | grep -E '^QWEN4EXP_QSA' || true)
  if [ -n "$envline" ]; then echo "BUG: $arm arm carries QSA env [$envline] - arms must be default path"; kill "$pid" 2>/dev/null || true; return 1; fi
  echo "  live env: clean (no QWEN4EXP_QSA*)"

  SKIP_PP=${SKIP_PP:-1} TG_MODE=ctx$CTX TG_RUNS=$RUNS TG_NGEN=$NGEN TGBENCH_TEMP=${TGBENCH_TEMP:-0} \
    bash "$HOME/ppbench/bench_all.sh" "$port" "$rundir" || echo "bench_all exited $?"

  kill "$pid" 2>/dev/null || true
  for k in $(seq 1 30); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  kill -9 "$pid" 2>/dev/null || true
  for k in $(seq 1 24); do
    free=$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits | awk '{s+=$1} END {print s+0}')
    [ "${free:-99999}" -lt 4000 ] && break; sleep 5
  done
  echo "  after teardown: ${free:-?} MiB across both cards"

  slog=$(ls -t "$HOME"/logs/llama/"$cfgname"/*/server.log 2>/dev/null | head -1) || true
  if [ -n "$slog" ] && grep -q 'QSA gather engaged' "$slog"; then
      echo "BUG: $arm arm #$idx engaged gather on the default path"; return 1; fi
  M[$arm-$idx]=$(read_metrics "$rundir")
  echo "  $arm #$idx: ${M[$arm-$idx]}"
  return 0
}

mkdir -p "$PPROOT"
for i in $(seq 1 "$LAUNCHES"); do
  launch ctl "$i" || true
  launch mrg "$i" || true
done
echo
echo "=== $NAME summary ==="
join_arm(){ # ordered sha sequence across launches of one arm
  local a=$1 k; for k in $(seq 1 "$LAUNCHES"); do
    v=${M[$a-$k]:-}
    [[ "$v" == *"ok=yes"* ]] && sed -n 's/.*shas=\(.*\)/\1/p' <<<"$v" && echo
  done | paste -sd';' -
}
dec_arm(){ # median dec_med across usable launches of one arm
  local a=$1 k v d=()
  for k in $(seq 1 "$LAUNCHES"); do v=${M[$a-$k]:-}
    [[ "$v" == *"ok=yes"* ]] && d+=($(sed -n 's/.*dec_med=\([0-9.]*\).*/\1/p' <<<"$v"))
  done
  [[ ${#d[@]} -gt 0 ]] || { echo na; return; }
  printf '%s\n' "${d[@]}" | sort -n | awk '{a[NR]=$1} END{print (NR%2)?a[(NR+1)/2]:(a[NR/2]+a[NR/2+1])/2}'
}
CTLSHA=$(join_arm ctl); MRGSHA=$(join_arm mrg)
CTLDEC=$(dec_arm ctl); MRGDEC=$(dec_arm mrg)
CTLOK=0; MRGOK=0
[ "$CTLSHA" != "" ] && [ "$CTLDEC" != na ] && CTLOK=1
[ "$MRGSHA" != "" ] && [ "$MRGDEC" != na ] && MRGOK=1
echo "arm ctl: dec_med=$CTLDEC shas=$CTLSHA"
echo "arm mrg: dec_med=$MRGDEC shas=$MRGSHA"
echo
if [ "$CTLOK" != 1 ] || [ "$MRGOK" != 1 ]; then
  echo "VERDICT: RED - one arm produced no usable launch; artifacts in $PPROOT"
elif [ "$CTLSHA" != "$MRGSHA" ]; then
  echo "VERDICT: RED - merge changed greedy output. A merge must be byte-identical on the default"
  echo "         path; bisect the merged commits before anything else proceeds."
else
  GAIN=$(awk -v a="$CTLDEC" -v b="$MRGDEC" 'BEGIN{printf "%.1f", (a/b-1)*100}')
  echo "byte-parity holds across all launches; decode gain from medians: $GAIN% (not quotable from this run)"
  if awk -v g="$GAIN" 'BEGIN{exit !(g <= -10)}'; then
    echo "VERDICT: RED - merged build >10% SLOWER than control; suspect a merge regression, bisect."
  elif awk -v g="$GAIN" 'BEGIN{exit !(g >= 10)}'; then
    echo "VERDICT: AMBER - merged build >10% FASTER; plausible (#30517 MMVQ) but one light launch cannot"
    echo "         certify it. Note it; quote only after a full alternating run (LAUNCHES>=4)."
  elif awk -v g="$GAIN" 'BEGIN{exit !(g > -5 && g < 5)}'; then
    echo "VERDICT: GREEN - byte-parity across all trials, decode within +/-5% of control. Merge accepted."
  else
    echo "VERDICT: AMBER - byte-parity holds but the delta sits in the 5-10% drift zone; uncallable"
    echo "         from one launch. Parity itself passes; speed note reserved for a full run."
  fi
fi
echo "both cards are free now - relaunch prod yourself so its logs come back up in your terminal."
