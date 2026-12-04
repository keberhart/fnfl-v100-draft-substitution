#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# pairgate-sched-replay.sh - CPU verdict-law replay bench for w227's PAIRGATE-SCHED law
# (ZERO GPU, ZERO prod, seconds). Same doctrine as pairgate-replay.sh (added 2026-12-03 after the w226
# arc): a verdict law is pure Python over saved run-dir artifacts, so it replays offline against a synthetic
# mutation battery BEFORE any prod-down take. This bench extracts the REAL law out of the draft script (it is
# never a copy of it) and drives it with synthetic run dirs.
#
# Usage:
#   ./pairgate-sched-replay.sh                                  # battery against the shipped draft
#   ./pairgate-sched-replay.sh <script.sh>                      # battery against another copy
#   ./pairgate-sched-replay.sh <script.sh> <rundir> [...]       # replay the law on real run dirs
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="${1:-$HERE/w227_sched_pair.sh.draft}"
[ -f "$SCRIPT" ] || SCRIPT="$HERE/w227_sched_pair.sh"

PY=$(mktemp /tmp/pgs-law.XXXX.py)
awk '/^_pgout=\$\(python3/{f=1;next} f&&/^PY$/{f=0} f' "$SCRIPT" > "$PY"
[ -s "$PY" ] || { echo "REPLAY: could not extract the pairgate heredoc from $SCRIPT"; exit 2; }
grep -q "PAIRGATE-SCHED" "$PY" || { echo "REPLAY: extracted law is not PAIRGATE-SCHED - wrong script?"; exit 2; }
echo "law extracted from $SCRIPT ($(wc -l < "$PY") lines)"

if [ "$#" -gt 1 ]; then
  shift
  for rd in "$@"; do
    echo "== $rd"; python3 "$PY" "$rd/summary.tsv" "$rd" 2>&1 | grep -E "^PAIRGATE|^vrambar" | cut -c1-320
  done
  rm -f "$PY"; exit 0
fi

TD=$(mktemp -d /tmp/pgs-batt.XXXX)
gen() { # gen <case> <mutation-flag>
  python3 - "$TD/$1" "$1" "$2" <<'PY'
import sys, os
d, case, mut = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(d, exist_ok=True)
ARMS = ("R0", "R1", "R2")
BANDS = ("short", "mid", "deep", "xdeep")
# baseline shape: split AND wait observed, control clean, no bar breaches, R1 accept improved
place = {"R0": (3, 56, 0, 0, 56, 0), "R1": (3, 56, 20, 30, 6, 0), "R2": (3, 56, 0, 0, 56, 0)}
tel   = {"R0": (0, 0, 0, 0, 0, 0, 0), "R1": (4, 0, 1, 0, 0, 0, 0), "R2": (0, 0, 0, 0, 12, 480, 210)}
tps   = {"R0": 180.0, "R1": 180.5, "R2": 180.4}
acc   = {"R0": 2.00, "R1": 2.05, "R2": 2.01}
p90   = {"R0": 22.60, "R1": 21.00, "R2": 22.00}
med   = {"R0": 14.50, "R1": 14.40, "R2": 14.50}
rep4  = {"R0": 10.0, "R1": 10.0, "R2": 10.0}
mfill = 1
vram  = 31000
census_ok = True
if mut == "neutral":       acc = {"R0": 2.00, "R1": 2.00, "R2": 2.00}
if mut == "wall":          tps["R1"] = 178.0                       # mid band tok/s < control - 1.0
if mut == "tail":          p90["R1"] = 25.5                        # +2.9 ms p90 regression
if mut == "inert_split":   tel["R1"] = (0, 0, 1, 0, 0, 0, 0); place["R1"] = (3, 56, 0, 0, 56, 0)
if mut == "inert_wait":    tel["R2"] = (0, 0, 0, 0, 0, 0, 0)
if mut == "contam":        place["R0"] = (3, 56, 6, 0, 50, 0)      # control arm shows confined threads
if mut == "text":          rep4["R1"] = 10.4                       # |d| > 0.05
if mut == "hard":          vram = 32500                            # above the 32400 HARD ceiling
if mut == "mfill":         mfill = 0
if mut == "noband":        census_ok = False
if mut == "prec_hard":     tel["R1"] = (0, 0, 1, 0, 0, 0, 0); place["R1"] = (3, 56, 0, 0, 56, 0); vram = 32500
if mut == "prec_contam":   tel["R2"] = (0, 0, 0, 0, 0, 0, 0); place["R0"] = (3, 56, 1, 1, 54, 0)
with open(f"{d}/summary.tsv", "w") as f:
    for a in ARMS:
        ps = place[a]
        cells = [("survives_" + a, 1), ("fitstate_" + a, 1), ("mfill_" + a, mfill),
                 ("mfill_drafts_" + a, 120), ("mfill_dtok_" + a, 300), ("mfill_acc_" + a, 90),
                 ("mfill_posrows_" + a, 8), ("peak0_" + a + "_mib", vram - 200),
                 ("peak1_" + a + "_mib", vram), ("peak_" + a + "_mib", vram),
                 ("rep4_" + a, rep4[a]), ("greedy_md5_" + a, "9237ab31139ec08de3d1ea29d023ab3e"),
                 ("place_samples_" + a, ps[0]), ("place_threads_" + a, ps[1]),
                 ("place_node1_" + a, ps[2]), ("place_node0_" + a, ps[3]),
                 ("place_wide_" + a, ps[4]), ("place_mixed_" + a, ps[5]), ("place_bad_" + a, 0),
                 ("sched_pin_" + a, tel[a][0]), ("sched_pinfail_" + a, tel[a][1]),
                 ("sched_http_" + a, tel[a][2]), ("sched_httpfail_" + a, tel[a][3]),
                 ("wait_lines_" + a, tel[a][4]), ("wait_naps_" + a, tel[a][5]),
                 ("wait_rounds_" + a, tel[a][6])]
        for k, v in cells:
            f.write(f"{k}\t{v}\n")
    for a in ARMS:
        f.write(f"tokps_{a}_mid\t{tps[a]}\n")
for a in ARMS:
    with open(f"{d}/census_{a}.tsv", "w") as f:
        if census_ok:
            f.write("band\tn\ttoks\tT\tacc\twall\ttps\tcreq\tfired\tspec\thits\tareq\td1\td2\td3\td4\tchg\tchg_gate\tmaxchg\n")
            for b in BANDS:
                f.write(f"{b}\t8\t400\t3.0\t{acc[a]}\t14.5\t{tps[a]}\t8\t60\t240\t40\t8\t0\t20\t120\t0\t3\t0\t1\n")
    with open(f"{d}/sched_latency_{a}.tsv", "w") as f:
        if census_ok:
            f.write("band\tn\twall_med\twall_p90\n")
            for b in BANDS:
                f.write(f"{b}\t8\t{med[a]}\t{p90[a]}\n")
    with open(f"{d}/{a}.vram.csv", "w") as f:
        for _ in range(24):
            f.write(f"{vram - 200};{vram}\n")
PY
}
declare -A EXPECT=(
  [clean_pay]="PAIRGATE-SCHED verdict SCHED PAYS" [neutral]="verdict SCHED NEUTRAL"
  [wall]="verdict SCHED COSTS" [tail]="verdict SCHED COSTS"
  [inert_split]="verdict SCHED INERT" [inert_wait]="verdict SCHED INERT"
  [contam]="verdict CONTROL-CONTAMINATED" [text]="verdict TEXT-SHIFT"
  [hard]="verdict HARD-VRAM-FAIL" [mfill]="verdict METRICS-FILL-FAIL"
  [noband]="verdict NO-CENSUS-BAND" [prec_hard]="verdict HARD-VRAM-FAIL"
  [prec_contam]="verdict CONTROL-CONTAMINATED"
)
fail=0
for c in clean_pay neutral wall tail inert_split inert_wait contam text hard mfill noband prec_hard prec_contam; do
  gen "$c" "$c"
  out=$(python3 "$PY" "$TD/$c/summary.tsv" "$TD/$c" 2>&1)
  v=$(printf '%s\n' "$out" | grep -E "^PAIRGATE-SCHED" | head -1)
  exp="${EXPECT[$c]}"
  if printf '%s' "$v" | grep -qF "$exp"; then
    detail=$(printf '%s\n' "$out" | grep -E "^placement\+telemetry" | head -1 | grep -oE "INERT: [^|]{0,90}|CONTROL-CONTAMINATION: [^|]{0,60}" | head -1)
    echo "OK   $c -> ${v#PAIRGATE-SCHED }${detail:+ | $detail}" | cut -c1-200
  else
    echo "FAIL $c -> expected '$exp' got '${v:0:160}'"
    printf '%s\n' "$out" | head -4 | sed 's/^/     /' | cut -c1-200
    fail=1
  fi
done
rm -rf "$TD"
[ "$fail" = 0 ] && echo "BATTERY: 13/13 verdict branches correct (law extracted live from the draft)" || echo "BATTERY: FAILURES"
exit $fail
