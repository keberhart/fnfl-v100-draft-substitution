#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# pairgate-replay.sh - CPU verdict-law replay bench (ZERO GPU, ZERO prod, seconds).
# Why: the w226 arc proved that bar/fixture bugs get caught only by burning full prod-down window
# takes. Verdict laws are pure Python over saved run-dir artifacts, so they replay offline against
# (a) REAL run dirs and (b) a synthetic mutation battery. LAW (added 2026-12-03, lab decision on
# VRAM-gate churn): ANY bar/law amendment passes this replay against the newest real run dirs AND
# the battery BEFORE the next dispatch; a full-arm take is for measurement, never fixture debugging.
#
# Usage:
#   ./pairgate-replay.sh                                  # real dirs + battery for w226's law
#   ./pairgate-replay.sh <script.sh> <rundir> [...]       # replay one window's law on given dirs
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="${1:-$HERE/w226_adaptive_pair.sh}"
BASENAME=$(basename "$SCRIPT"); BASENAME="${BASENAME%.sh}"

PY=$(mktemp /tmp/pgr-law.XXXX.py)
awk '/^_pgout=\$\(python3/{f=1;next} f&&/^PY$/{f=0} f' "$SCRIPT" > "$PY"
[ -s "$PY" ] || { echo "REPLAY: could not extract pairgate heredoc from $SCRIPT"; exit 2; }

grade() { # grade <rundir>
  local rd="$1"
  [ -f "$rd/summary.tsv" ] || { echo "  SKIP $rd (no summary.tsv)"; return; }
  python3 "$PY" "$rd/summary.tsv" "$rd" 2>&1 | grep -E "^PAIRGATE|^vrambar" | cut -c1-300
}

if [ "$#" -gt 1 ]; then
  shift
  for rd in "$@"; do echo "== $rd"; grade "$rd"; done
  rm -f "$PY"; exit 0
fi

echo "== BASELINE: $BASENAME law against newest REAL run dirs"
while IFS= read -r rd; do echo "-- $rd"; grade "$rd/run"; done < <(ls -dt "$HERE"/out/*-"$BASENAME" 2>/dev/null | head -3)

echo "== SYNTHETIC BATTERY (python-generated mutants; each row is one verdict branch)"
TD=$(mktemp -d /tmp/pgr-batt.XXXX)
gen() { # gen [d1 d2 d3 chg cg r2tps rep4r2 mfill pk1r1 series]
  python3 - "$TD" "${1:-}" "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}" "${7:-}" "${8:-}" "${9:-}" "${10:-clean}" <<'PY'
import sys
td, d1, d2, d3, chg, cg, r2tps, rep4r2, mfill, pk1r1, series = (sys.argv + ['']*11)[1:12]
d1, d2, d3, chg, cg = d1 or '12', d2 or '10', d3 or '180', chg or '0', cg or '0'
r2tps, rep4r2, mfill, pk1r1 = r2tps or '211', rep4r2 or '985.81', mfill or '1', pk1r1 or '31200'
hdr = "band\tn\ttoks_med\tT_med\tacc_med\twall_med\ttps_med\tcasc_reqs\tcasc_fired\tcasc_spec\tcasc_hits\tadapt_reqs\tadapt_d1\tadapt_d2\tadapt_d3\tadapt_d4\tadapt_changes\tadapt_changes_gate\tadapt_maxchg_req"
def row(b,n,acc,tps,areq,d1,d2,d3,d4,chg,cg,mx):
    return f"{b}\t{n}\t500\t2.1\t{acc}\t14.1\t{tps}\t1\t10\t25\t15\t{areq}\t{d1}\t{d2}\t{d3}\t{d4}\t{chg}\t{cg}\t{mx}"
def w(a, t): open(f"{td}/census_{a}.tsv","w").write("\n".join([hdr, t])+"\n")
w("R0", row("mid",10,2.10,210,0,0,0,0,0,0,0,0))
w("R1", row("mid",10,2.12,212,10,d1,d2,d3,0,chg,cg,3))
w("R2", row("mid",10,2.11,r2tps,10,12,10,180,0,2,1,2))
cells=[]
for a in ("R0","R1","R2"):
    cells += [f"mfill_{a}\t{mfill if a=='R2' else 1}", f"mfill_drafts_{a}\t900", f"mfill_dtok_{a}\t2700",
              f"mfill_acc_{a}\t2000", f"mfill_posrows_{a}\t4",
              f"rep4_{a}\t{rep4r2 if a=='R2' else '985.81'}", f"greedy_md5_{a}\t9237ab31139ec08de3d1ea29d023ab3e",
              f"peak0_{a}_mib\t31000", f"peak1_{a}_mib\t{pk1r1 if a=='R1' else 31200}"]
open(td+"/summary.tsv","w").write("\n".join(cells)+"\n")
def series_vals(kind):
    if kind == "warm":  return [32150,32150] + [31000]*70
    if kind == "sust":  return [31000]*15 + [32200]*10 + [31000]*47
    if kind == "hard":  return [31000]*4 + [32500] + [31000]*67
    return [31000]*72
arm_series = {"warm":"R2", "sust":"R2", "hard":"R1"}.get(series)
for a in ("R0","R1","R2"):
    vals = series_vals(series) if a == arm_series else [31000]*72
    open(f"{td}/{a}.vram.csv","w").write("0;0\n" + "\n".join(f"31000;{v}" for v in vals) + "\n")
PY
}
case_() { local name="$1" expect="$2"; shift 2; gen "$@"; local got; got=$(grade "$TD" | tr '\n' '|')
  if [[ "$got" == *"$expect"* ]]; then echo "PASS  $name -> $expect"; else echo "FAIL  $name -> expected '$expect' got: $got"; fi; }
# gate first: the w230 band-gate law REUSES the KNEE_GAIN/KNEE_T thresholds, so its python would otherwise
# route to the knee battery; GATE_BANDS is the gate ladder's own marker and w226-w229 carry none of it
# (grep-verified 2026-12-04: no GATE_BANDS in any of them), so no existing battery changes routing.
# knee next: a KNEE-law window (w229) also carries the literal PAIRGATE-CHAIN in its verdict print.
if grep -q "GATE_BANDS" "$PY"; then BATTERY=gate; elif grep -q "KNEE_GAIN" "$PY"; then BATTERY=knee; elif grep -q "PAIRGATE-CHAIN" "$PY"; then BATTERY=chain; elif grep -q "PAIRGATE-DEPTH" "$PY"; then BATTERY=depth; else BATTERY=adaptive; fi
if [ "$BATTERY" = adaptive ]; then
case_ "settled (observed, zero changes)"    "ADAPTIVE SAFE"
case_ "never-observed (arming failure)"     "ADAPTIVE INERT" 0 0 0
case_ "over-bound changes"                  "ADAPTIVE COSTS" 12 10 180 200 50
case_ "wall breach"                         "ADAPTIVE COSTS" 12 10 180 0 0 199
case_ "text-shift"                          "TEXT-SHIFT"     12 10 180 0 0 211 990.00
case_ "metrics-fill-fail"                   "METRICS-FILL-FAIL" 12 10 180 0 0 211 985.81 0
case_ "warm transient reported only"        "warm transient" 12 10 180 0 0 211 985.81 1 31200 "warm"
case_ "sustained breach disqualifies"       "SUSTAINED >32100" 12 10 180 0 0 211 985.81 1 31200 "sust"
case_ "hard ceiling HARD-VRAM-FAIL"         "HARD-VRAM-FAIL" 12 10 180 0 0 211 985.81 1 31200 "hard"
fi

# ---- DEPTH-profile battery (auto-selected when the window's law is PAIRGATE-DEPTH, e.g. w227) ----
gen_depth() { # gen_depth [r1tps r2tps r1acc r2acc specd1 specd2 mfill greedy_shift series]
  python3 - "$TD" "${1:-}" "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}" "${7:-}" "${8:-}" "${9:-}" <<'PY'
import sys
td, r1tps, r2tps, r1acc, r2acc, sd1, sd2, mfill, gshift, series = (sys.argv + ['']*10)[1:11]
r1tps, r2tps, r1acc, r2acc = r1tps or '210.5', r2tps or '209', r1acc or '2.11', r2acc or '2.09'
sd1, sd2, mfill, gshift = sd1 or '4', sd2 or '2', mfill or '1', gshift or '0'
hdr = "band\tn\ttoks_med\tT_med\tacc_med\twall_med\ttps_med\tcasc_reqs\tcasc_fired\tcasc_spec\tcasc_hits\tadapt_reqs\tadapt_d1\tadapt_d2\tadapt_d3\tadapt_d4\tadapt_changes\tadapt_changes_gate\tadapt_maxchg_req"
def row(b,n,acc,tps,areq=0,d4=0,chg=0):
    return f"{b}\t{n}\t500\t2.1\t{acc}\t14.1\t{tps}\t1\t10\t25\t15\t{areq}\t0\t0\t180\t{d4}\t{chg}\t0\t0"
def w(a, rows): open(f"{td}/census_{a}.tsv","w").write("\n".join([hdr]+rows)+"\n")
w("R0", [row("mid",10,2.10,210)])
w("R1", [row("mid",10,float(r1acc),float(r1tps))])
w("R2", [row("mid",10,float(r2acc),float(r2tps))])
cells=[]
greedy_ok = "9237ab31139ec08de3d1ea29d023ab3e"
for a,sd in (("R0","3"),("R1",sd1),("R2",sd2)):
    gm = "ffffffffffffffffffffffffffffffff" if (gshift=='1' and a=='R1') else greedy_ok
    cells += [f"mfill_{a}\t{mfill if a=='R2' else 1}", f"mfill_drafts_{a}\t900", f"mfill_dtok_{a}\t2700",
              f"mfill_acc_{a}\t2000", f"mfill_posrows_{a}\t4", f"rep4_{a}\t985.81",
              f"greedy_md5_{a}\t{gm}",
              f"peak0_{a}_mib\t31000", f"peak1_{a}_mib\t31200", f"specd_{a}\t{sd}", f"adapt_reqs_{a}\t0"]
open(td+"/summary.tsv","w").write("\n".join(cells)+"\n")
def series_vals(kind):
    if kind == "warm":  return [32150,32150] + [31000]*70
    if kind == "sust":  return [31000]*15 + [32200]*10 + [31000]*47
    if kind == "hard":  return [31000]*4 + [32500] + [31000]*67
    return [31000]*72
arm_series = {"warm":"R2", "sust":"R2", "hard":"R1"}.get(series)
for a in ("R0","R1","R2"):
    vals = series_vals(series) if a == arm_series else [31000]*72
    open(f"{td}/{a}.vram.csv","w").write("0;0\n" + "\n".join(f"31000;{v}" for v in vals) + "\n")
PY
}
case_depth() { local name="$1" expect="$2"; shift 2; gen_depth "$@"; local got; got=$(grade "$TD" | tr '\n' '|')
  if [[ "$got" == *"$expect"* ]]; then echo "PASS  $name -> $expect"; else echo "FAIL  $name -> expected '$expect' got: $got"; fi; }
if [ "$BATTERY" = depth ]; then
  case_depth "flat plateau (no arm pays)"        "DEPTH FLAT" 210 209 2.10 2.09
  case_depth "d4 pays acc+tps"                   "DEPTH PAYS" 212 209 2.12 2.09
  case_depth "acc pays but tps eats wall"        "DEPTH COSTS" 212 205.5 2.12 2.09
  case_depth "spec-d contract broken"            "violations" 210 209 2.10 2.09 2 4
  case_depth "greedy differs (lossless law)"     "TEXT-SHIFT" 210 209 2.10 2.09 4 2 1 1
  case_depth "warm transient reported only"      "warm transient" 210 209 2.10 2.09 4 2 1 0 warm
  case_depth "sustained breach disqualifies"     "SUSTAINED >32100" 210 209 2.10 2.09 4 2 1 0 sust
  case_depth "hard ceiling HARD-VRAM-FAIL"       "HARD-VRAM-FAIL" 210 209 2.10 2.09 4 2 1 0 hard
fi
gen_chain() { # gen_chain [r1tps r2tps r1acc r2acc steps1 steps2 len1 len2 avoid1 avoid2 mfill greedy_shift series dark]
  python3 - "$TD" "${1:-}" "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}" "${7:-}" "${8:-}" "${9:-}" "${10:-}" "${11:-}" "${12:-}" "${13:-}" "${14:-}" <<'PY'
import sys
td, r1tps, r2tps, r1acc, r2acc, st1, st2, ln1, ln2, av1, av2, mfill, gshift, series, dark = (sys.argv + ['']*15)[1:16]
r1tps, r2tps, r1acc, r2acc = r1tps or '210.5', r2tps or '209', r1acc or '2.11', r2acc or '2.09'
st1, st2, ln1, ln2 = st1 or '40', st2 or '18', ln1 or '3', ln2 or '1'
av1, av2, mfill, gshift, dark = av1 or st1, av2 or st2, mfill or '1', gshift or '0', dark or '0'
hdr = "band\tn\ttoks_med\tT_med\tacc_med\twall_med\ttps_med\tcasc_reqs\tcasc_fired\tcasc_spec\tcasc_hits\tadapt_reqs\tadapt_d1\tadapt_d2\tadapt_d3\tadapt_d4\tadapt_changes\tadapt_changes_gate\tadapt_maxchg_req"
def row(b, n, acc, tps, casc=True, areq=10 if dark == '1' else 0):
    c = ("1", "10", "25", "15") if casc else ("0", "0", "0", "0")
    d = ("12", "40", "120", "4") if dark == '1' else ("0", "0", "0", "0")
    return "\t".join([b, str(n), "500", "2.1", str(acc), "14.1", str(tps), *c, str(areq), *d, "1" if dark == '1' else "0", "0", "0"])
def w(a, rows): open(f"{td}/census_{a}.tsv", "w").write("\n".join([hdr] + rows) + "\n")
w("R0", [row("mid", 10, 2.10, 210)])
w("R1", [row("mid", 10, float(r1acc), float(r1tps), casc=False)])
w("R2", [row("mid", 10, float(r2acc), float(r2tps), casc=False)])
def bootlog(a, mode, knob, steps, longest, avoided):
    lines = [f"cascade lookup on (J10-T5b: order 4, cap 150000 a order; mode {mode}"
             + (f", chain length {knob} (gate order >= 3, lead >= 1)" if mode == "chain" else ", substitute gate order >= 3, lead >= 1)")
             + "; adaptive depth off (J12: window 64, cooldown 64, margin 50 per-mille), gate coupling off)"]
    if mode == "substitute":
        lines.append("FNFL cascade: requests 9, steps 140, substituted 88, lookup hits 79; speculative steps 140")
    elif steps:
        links = [0, 0, 0, 0, 0]
        rem, first = steps, 0
        for L in range(longest, 0, -1):
            take = rem if L == longest else max(0, rem // 2)
            links[L] = take; rem -= take; first = first or L
        lines.append(f"FNFL chain: steps {steps}, links 1:{links[1]} 2:{links[2]} 3:{links[3]} 4:{links[4]}; committed {steps}; mtp passes avoided {avoided}")
    open(f"{td}/{a}.boot.log", "w").write("\n".join(lines) + "\n")
bootlog("R0", "substitute", 0, 0, 0, 0)
bootlog("R1", "chain", 3, int(st1), int(ln1), int(av1))
bootlog("R2", "chain", 1, int(st2), int(ln2), int(av2))
cells = []
greedy_ok = "9237ab31139ec08de3d1ea29d023ab3e"
for a, stp, avd in (("R0", 0, 0), ("R1", st1, av1), ("R2", st2, av2)):
    gm = "ffffffffffffffffffffffffffffffff" if (gshift == '1' and a == 'R1') else greedy_ok
    cells += [f"mfill_{a}\t{mfill if a == 'R2' else 1}", f"mfill_drafts_{a}\t900", f"mfill_dtok_{a}\t2700",
              f"mfill_acc_{a}\t2000", f"mfill_posrows_{a}\t4", f"rep4_{a}\t985.81", f"greedy_md5_{a}\t{gm}",
              f"peak0_{a}_mib\t31000", f"peak1_{a}_mib\t31200", f"specd_{a}\t3", f"adapt_reqs_{a}\t0",
              f"chain_lines_{a}\t{stp}", f"chain_steps_{a}\t{stp}", f"chain_committed_{a}\t{stp}", f"chain_avoided_{a}\t{avd}"]
open(td + "/summary.tsv", "w").write("\n".join(cells) + "\n")
def series_vals(kind):
    if kind == "warm":  return [32150, 32150] + [31000] * 70
    if kind == "sust":  return [31000] * 15 + [32200] * 10 + [31000] * 47
    if kind == "hard":  return [31000] * 4 + [32500] + [31000] * 67
    return [31000] * 72
arm_series = {"warm": "R2", "sust": "R2", "hard": "R1"}.get(series)
for a in ("R0", "R1", "R2"):
    vals = series_vals(series) if a == arm_series else [31000] * 72
    open(f"{td}/{a}.vram.csv", "w").write("0;0\n" + "\n".join(f"31000;{v}" for v in vals) + "\n")
PY
}
case_chain() { local name="$1" expect="$2"; shift 2; gen_chain "$@"; local got; got=$(grade "$TD" | tr '\n' '|')
  if [[ "$got" == *"$expect"* ]]; then echo "PASS  $name -> $expect"; else echo "FAIL  $name -> expected '$expect' got: $got"; fi; }
if [ "$BATTERY" = chain ]; then
  case_chain "chain pays (acc + tps, observed)"      "CHAIN PAYS" 212 209 2.12 2.09 40 18 3 1
  case_chain "chain flat (no arm pays)"              "CHAIN FLAT" 210 209 2.10 2.09 40 18 3 1
  case_chain "chain costs (wall breach)"             "CHAIN COSTS" 208.5 209 2.12 2.09 40 18 3 1
  case_chain "CHAIN INERT (mode 3, zero chain lines)" "CHAIN INERT" 210 209 2.10 2.09 0 0 3 1
  case_chain "chain longer than its knob"            "CHAIN-CONTRACT-FAIL" 212 209 2.12 2.09 40 18 4 1
  case_chain "chain steps without avoided drafts"    "CHAIN-CONTRACT-FAIL" 212 209 2.12 2.09 40 18 3 1 5 18
  case_chain "greedy differs (lossless law)"         "TEXT-SHIFT" 210 209 2.10 2.09 40 18 3 1 40 18 1 1
  case_chain "adaptive rows ride an arm (dark law)"  "ADAPTIVE-DARK-VIOLATION" 210 209 2.10 2.09 40 18 3 1 40 18 1 0 clean 1
  case_chain "metrics-fill fail"                     "METRICS-FILL-FAIL" 210 209 2.10 2.09 40 18 3 1 40 18 0
  case_chain "warm transient reported only"          "warm transient" 210 209 2.10 2.09 40 18 3 1 40 18 1 0 warm
  case_chain "sustained breach disqualifies"         "SUSTAINED >32100" 210 209 2.10 2.09 40 18 3 1 40 18 1 0 sust
  case_chain "hard ceiling HARD-VRAM-FAIL"           "HARD-VRAM-FAIL" 210 209 2.10 2.09 40 18 3 1 40 18 1 0 hard
fi
# ---- KNEE battery (auto-selected when the law is a KNEE ladder, e.g. w229_knee_sweep.sh) ----
# The knee law measures PAIRED per-request deltas (request i of an arm vs request i of R0, per band:
# short <150, mid 150..399, deep 400..1199, xdeep >=1200 tok; a band counts when min(n_R0,n_arm)>=2;
# POS = mean>=5.0 and t=mean/(sd/sqrt(n))>=2.0), read from each arm's <arm>.boot.log with the paired()
# regex. Boot logs below copy the real FNFL request/chain field layout
# (out/20261203-165429-w228_cascade_chain/run/R0.boot.log / R1.boot.log). CHAIN_REQ: R1=3, R2=2, so R2
# witnesses carry ONLY links 1:/2:. Census tsvs exist for the rails (dark/specd), the wall datum and the
# med_census comparison - they must NOT drive the verdict. case_knee also asserts the output contract:
# >=9 lines, verdict on line 1 (PAIRGATE*), vrambar on line 9 (note-slicing detail 2-8 / vrambar 9).
gen_knee() { # gen_knee <case-key>
  python3 - "$TD" "${1:-}" <<'PY'
import sys
td, case = sys.argv[1], sys.argv[2]
BANDS = ("short", "mid", "deep", "xdeep")
ARMS = ("R0", "R1", "R2")
KNOB = {"R0": 0, "R1": 3, "R2": 2}
TOKS = {"short": [60, 80, 100, 110, 120, 140],
        "mid":   [150, 200, 250, 300, 350, 390],
        "deep":  [400, 500, 700, 900, 1100, 1199],
        "xdeep": [1200, 1300, 1400, 1500, 1800, 2000]}
BASE = {"short": 230.0, "mid": 215.0, "deep": 205.0, "xdeep": 195.0}
FLAT  = [0.1, -0.1, 0.0, 0.0, -0.1, 0.1]         # paired mean +0.00
NEAR0 = [0.05, -0.05, 0.05, -0.05, 0.0, 0.0]     # paired mean +0.00 (tiny spread)
NEG   = [-0.5, -0.7, -0.6, -0.6, -0.5, -0.7]     # paired mean -0.60
NEGM  = [-0.2, -0.3, -0.2, -0.2, -0.3, -0.2]     # paired mean -0.24
POS6  = [5.5, 6.5, 6.0, 6.0, 6.5, 5.5]           # mean +6.0 sd 0.55 -> t +26.8 (POS: mean>=5, t>=2)
POS7  = [6.5, 7.5, 7.0, 7.0, 7.5, 6.5]           # mean +7.0 -> t +31.3
POS8  = [7.5, 8.5, 8.0, 8.0, 8.5, 7.5]           # mean +8.0 -> t +35.8
POS2  = [1.5, 2.5, 2.0, 2.0, 2.5, 1.5]           # mean +2.0: under the +5 bar (UNCLEAR feed)
WIDE  = [15.0, -4.0, 12.0, -3.0, 9.0, 5.0]       # mean +5.67 but sd 7.84 -> t +1.8 < 2: POS-bar miss on spread
ALL6 = 6
WIT = {"R0": [],
       "R1": ["FNFL chain: steps 120, links 1:40 2:30 3:25 4:0; committed 95; mtp passes avoided 120",
              "FNFL chain: steps 18, links 1:6 2:8 3:4 4:0; committed 21; mtp passes avoided 18"],
       "R2": ["FNFL chain: steps 90, links 1:40 2:50 3:0 4:0; committed 88; mtp passes avoided 90",
              "FNFL chain: steps 12, links 1:5 2:7 3:0 4:0; committed 10; mtp passes avoided 12"]}
CASES = {
  # 1: chain3 pays from deep up (~0 short, ~0 mid, +6 deep, +7 xdeep) -> LOCATED at deep, monotone YES. R2 pays nowhere.
  "located-mono-yes": dict(d1={"short": FLAT, "mid": [0.1] * 6, "deep": POS6, "xdeep": POS7},
                           d2={"short": NEG, "mid": FLAT, "deep": NEGM, "xdeep": FLAT}),
  # 2: chain3 pays at mid (+8) then DEEP DIPS to +2 -> LOCATED but monotone NO.
  "located-mono-no":  dict(d1={"short": FLAT, "mid": POS8, "deep": POS2, "xdeep": POS6},
                           d2={"short": NEG, "mid": FLAT, "deep": NEGM, "xdeep": FLAT}),
  # 3: chain never beats the live substitute control on any sampled band.
  "no-knee": dict(d1={b: NEG for b in BANDS}, d2={b: NEGM for b in BANDS}),
  # 4: positives exist but under the bar: mean +2 (R1 deep) and +5.7 with t 1.8 (R2 mid, deliberate spread).
  "knee-unclear": dict(d1={"short": FLAT, "mid": FLAT, "deep": POS2, "xdeep": FLAT},
                       d2={"short": FLAT, "mid": WIDE, "deep": FLAT, "xdeep": FLAT}),
  # 5: leg plan broke: R1 carries ONE deep request, R2 carries none -> no band has paired samples on both arms.
  "knee-unmeasurable": dict(d1={b: FLAT for b in BANDS}, d2={b: FLAT for b in BANDS},
                            nreq={"R1": {"short": 0, "mid": 0, "deep": 1, "xdeep": 0},
                                  "R2": {"short": 0, "mid": 0, "deep": 0, "xdeep": 0}}),
  # 6: rail: mode-3 arm R1 with not a single 'FNFL chain:' witness line -> never observed.
  "chain-inert": dict(d1={b: FLAT for b in BANDS}, d2={b: NEGM for b in BANDS}, wit_r1=[]),
  # 7: rail (gen_chain shape): R2 with knob 2 reports a chain link of length 3 -> contract broken.
  "chain-contract": dict(d1={b: FLAT for b in BANDS}, d2={b: FLAT for b in BANDS},
                         wit_r2=["FNFL chain: steps 60, links 1:10 2:15 3:4 4:0; committed 60; mtp passes avoided 60"]),
  # 8: rail (gen_chain dark shape): census rows on R1 carry adaptive activity (areq/d1..d4/changes).
  "adaptive-dark": dict(d1={b: FLAT for b in BANDS}, d2={b: NEGM for b in BANDS}, dark=True),
  # 9: census median on short says -8 tok/s (wall datum fires on it), paired says 0.0; ladder is paired-based,
  #    so the verdict lands on KNEE UNCLEAR (paired +2 deep), NOT NO KNEE. Median is a datum, not the measure.
  "median-divergence": dict(d1={"short": NEAR0, "mid": FLAT, "deep": POS2, "xdeep": NEGM},
                            d2={"short": FLAT, "mid": FLAT, "deep": NEGM, "xdeep": FLAT},
                            census_tp={"R1": {"short": BASE["short"] - 8.0}}),
}
if case not in CASES:
    print(f"gen_knee: unknown case {case}"); sys.exit(2)
c = CASES[case]
nreq = c.get("nreq", {})
wit = {"R0": WIT["R0"], "R1": c.get("wit_r1", WIT["R1"]), "R2": c.get("wit_r2", WIT["R2"])}
dark = c.get("dark", False)
census_tp = c.get("census_tp", {})
hdr = "band\tn\ttoks_med\tT_med\tacc_med\twall_med\ttps_med\tcasc_reqs\tcasc_fired\tcasc_spec\tcasc_hits\tadapt_reqs\tadapt_d1\tadapt_d2\tadapt_d3\tadapt_d4\tadapt_changes\tadapt_changes_gate\tadapt_maxchg_req"
def crow(b, n, acc, tps, casc, areq=0, d=(0, 0, 0, 0), chg=0):
    cc = ("1", "10", "25", "15") if casc else ("0", "0", "0", "0")
    return "\t".join([b, str(n), "500", "2.1", str(acc), "14.1", str(tps), *cc, str(areq), *[str(x) for x in d], str(chg), "0", "0"])
CENSUS = {"R0": {}, "R1": {}, "R2": {}}
for a in ARMS:
    acc = {"R0": 2.10, "R1": 2.11, "R2": 2.09}[a]
    rows = []
    for b in BANDS:
        tps = census_tp.get(a, {}).get(b, BASE[b] + {"R0": 0.0, "R1": 0.2, "R2": -0.3}[a])
        CENSUS[a][b] = tps
        areq, d, chg = (10, (12, 40, 120, 4), 1) if (dark and a == "R1") else (0, (0, 0, 0, 0), 0)
        rows.append(crow(b, 8, acc, tps, a == "R0", areq, d, chg))
    open(f"{td}/census_{a}.tsv", "w").write("\n".join([hdr] + rows) + "\n")
def bootlog(a):
    mode = "substitute" if a == "R0" else "chain"
    lines = [("cascade lookup on (J10-T5b: order 4, cap 150000 a order; mode " + mode
              + (f", chain length {KNOB[a]} (gate order >= 3, lead >= 1)" if mode == "chain" else ", substitute gate order >= 3, lead >= 1)")
              + "; adaptive depth off (J12: window 64, cooldown 64, margin 50 per-mille), gate coupling off)")]
    lines += wit[a]
    T = {"R0": 3.500, "R1": 3.400, "R2": 3.400}[a]
    ac = {"R0": 2.500, "R1": 2.600, "R2": 2.450}[a]
    dl = {"R0": {}, "R1": c.get("d1", {}), "R2": c.get("d2", {})}[a]
    for b in BANDS:
        for i in range(nreq.get(a, {}).get(b, ALL6)):
            toks = TOKS[b][i]
            tps = round(BASE[b] + dl.get(b, [0.0] * 6)[i], 2)
            span = toks / tps
            steps = max(2, toks // 3)
            lines.append(f"FNFL request: ended budget; steps {steps} (bootstrap 1, speculative {steps - 1}, generate 0); "
                         f"tokens {toks}; tokens a speculative step {T:.3f}; accepted drafts a speculative step {ac + i * 0.01:.3f}; "
                         f"step wall ms median 12.840 p90 13.006 (host clock around each step, all steps); host waits a step: "
                         f"speculative 3.00, bootstrap and generate 1.00; ms from a step's start to its waits, medians: draft step 1.039, "
                         f"verify 12.652, catch-up 12.855 (speculative), the one round 0.079 (bootstrap and generate); "
                         f"depth before a step {105 + i * 7}..{105 + i * 7 + toks}; end-of-generation cuts 0; decode span {span:.4f} s "
                         f"(the bootstrap's start to the last step's end; steps' own wall {span * 0.999:.4f} s): {tps:.2f} tokens/s (all tokens), "
                         f"{(toks - 1) / span:.2f} tokens/s ((tokens - 1) / span: the server's predicted_per_second definition); "
                         f"closing check checked; joint rounds 0; slot {i % 2}")
    open(f"{td}/{a}.boot.log", "w").write("\n".join(lines) + "\n")
for a in ARMS:
    bootlog(a)
import re as _re
WRE = _re.compile(r"steps (\d+).*?committed (\d+); mtp passes avoided (\d+)")
def wsum(a):
    li = st = cm = av = 0
    for ln in wit[a]:
        m = WRE.search(ln)
        li += 1; st += int(m.group(1)); cm += int(m.group(2)); av += int(m.group(3))
    return li, st, cm, av
cells = []
for a in ARMS:
    li, st, cm, av = wsum(a)
    cells += [f"mfill_{a}\t1", f"mfill_drafts_{a}\t900", f"mfill_dtok_{a}\t2700", f"mfill_acc_{a}\t2000", f"mfill_posrows_{a}\t4",
              f"rep4_{a}\t985.81", f"greedy_md5_{a}\t9237ab31139ec08de3d1ea29d023ab3e",
              f"peak0_{a}_mib\t31000", f"peak1_{a}_mib\t31200", f"specd_{a}\t3", f"adapt_reqs_{a}\t0",
              f"chain_lines_{a}\t{li}", f"chain_steps_{a}\t{st}", f"chain_committed_{a}\t{cm}", f"chain_avoided_{a}\t{av}"]
    for b in BANDS:
        cells += [f"n_{b}_{a}\t8", f"med_{b}_{a}\t{CENSUS[a][b]}"]
open(td + "/summary.tsv", "w").write("\n".join(cells) + "\n")
open(td + "/notes.tsv", "w").write(f"knee_battery\t{case}\nfixture\tsynthetic CPU-only replay fixture, never a real take\n")
for a in ARMS:
    open(f"{td}/{a}.vram.csv", "w").write("0;0\n" + "\n".join("31000;31000" for _ in range(72)) + "\n")
PY
}
case_knee() { # case_knee <name> <case-key> <expect> [expect...] ; asserts >=9 out lines, verdict on 1, vrambar on 9
  local name="$1" key="$2"; shift 2
  gen_knee "$key"
  local out rc; out=$(python3 "$PY" "$TD/summary.tsv" "$TD" 2>&1); rc=$?
  local lines; lines=$(printf '%s\n' "$out" | grep -vc '^[[:space:]]*$')
  local first ninth; first=$(printf '%s\n' "$out" | sed -n '1p'); ninth=$(printf '%s\n' "$out" | sed -n '9p')
  local ok=1 why=""
  [ "$rc" -eq 0 ] || { ok=0; why="$why python-rc=$rc"; }
  [ "$lines" -ge 9 ] || { ok=0; why="$why lines=$lines(<9)"; }
  [[ "$first" == PAIRGATE* ]] || { ok=0; why="$why line1-not-verdict"; }
  [[ "$ninth" == vrambar* ]] || { ok=0; why="$why line9-not-vrambar"; }
  local e
  for e in "$@"; do [[ "$out" == *"$e"* ]] || { ok=0; why="$why missing:'$e'"; }; done
  if [ "$ok" -eq 1 ]; then
    echo "PASS  $name -> $* (output lines: $lines, verdict L1, vrambar L9)"
  else
    echo "FAIL  $name -> expected '$*'$why got: $(printf '%s\n' "$out" | cut -c1-300 | tr '\n' '|')"
  fi; }
if [ "$BATTERY" = knee ]; then
  case_knee "KNEE LOCATED, chain3 monotone YES" located-mono-yes "KNEE LOCATED: R1 (chain 3)" "crosses +5 tok/s at the deep band" "monotone across bands: YES"
  case_knee "KNEE LOCATED but monotone NO (mid peak, deep dip)" located-mono-no "KNEE LOCATED: R1 (chain 3)" "crosses +5 tok/s at the mid band" "monotone across bands: NO"
  case_knee "NO KNEE (no band beats the control)" no-knee "NO KNEE (chain mode never beats the live substitute control on any sampled band)"
  case_knee "KNEE UNCLEAR (+2 under bar; +5.7 with t 1.8 spread)" knee-unclear "KNEE UNCLEAR"
  case_knee "KNEE UNMEASURABLE (leg plan broke)" knee-unmeasurable "KNEE UNMEASURABLE"
  case_knee "CHAIN INERT (mode-3 arm, zero witness)" chain-inert "CHAIN INERT"
  case_knee "CHAIN-CONTRACT-FAIL (R2 knob 2 shows link 3)" chain-contract "CHAIN-CONTRACT-FAIL"
  case_knee "ADAPTIVE-DARK-VIOLATION (census rides the arm)" adaptive-dark "ADAPTIVE-DARK-VIOLATION"
  case_knee "paired-vs-median divergence (median -8 must NOT force NO KNEE)" median-divergence "KNEE UNCLEAR" "census-median -8.00"
fi
# ---- GATE battery (auto-selected when the law carries the J17 band-gate ladder, e.g. w230_band_gate.sh, w231_low_gate.sh) ----
# The gate ladder measures the same paired request deltas as the knee law but reads them against GATE_BANDS
# (mid/deep/xdeep must clear +5 tok/s with t>=2.0) under a short-band cost limit (-5.0), and prices the J17
# gate datum through cells the window harvest writes: chain_gated_R1/R2, chain_gate_lines_R1/R2,
# chain_gate_first_R1/R2. Witness format (w230 chain_harvest regex; the "; gate N_gen G; gated-out steps S"
# tail is OPTIONAL - pre-J17 lines, the real shape in out/20261204-023830-w229_knee_sweep/run/R1.boot.log,
# must parse as gate-unseen measurement, not a crash):
#   FNFL chain: steps N, links 1:a 2:b 3:c 4:d; committed m; mtp passes avoided p; gate N_gen G; gated-out steps S
# Request-line shape copied from that same w229 artifact. THE ARM TABLE IS READ FROM THE WINDOW UNDER TEST
# (its MINGEN_REQ): w230 prices 0/256/512, w231 prices 0/128/64, w232 prices 0/96/32, w233 prices 0/0/32 -
# the fixtures' witness gate N_gen values and the expected verdict text are derived from those numbers, so ONE
# battery prices every gate window. UNGATED ARM SHAPE (w233: MINGEN_REQ "R1": 0 = the knob is ABSENT on a LIVE
# chain arm): the generator models it - R1's settings clause carries NO ', chain min-gen' tail and R1's witnesses
# carry NO '; gate ...' clause (the real shape in out/20261204-023830-w229_knee_sweep/run/R1.boot.log); the
# harvest then records chain_gated 0 / chain_gate_lines 0 / chain_gate_first -1 and the law must still NAME the
# paying arm (case ungated-1 proves it). CHAIN_REQ
# 0/3/3 in both (chain depths 1 and 2 are CLOSED - the window's CHAIN-PAIR guard bars them; the pairgate rail
# refuses a witness link deeper than the armed depth 3). Output contract: >=9 lines, verdict on line 1 (PAIRGATE-*),
# vrambar as the LAST line - the gate law adds a "gate:" datum to the knee law's 9 lines, so vrambar lands on
# line 10 for the gate windows (9 for the knee law); the battery asserts the shape, not a hardcoded position.
# Arm-table extraction (the parametrization; GATE battery only - the knee/chain laws carry no MINGEN_REQ):
# MG1/MG2 = the window's own MINGEN_REQ numbers (parsed from the extracted law $PY). Extraction failure
# aborts - the gate battery refuses to run against an unreadable arm table.
if [ "$BATTERY" = gate ]; then
MG1=$(sed -n 's/.*MINGEN_REQ *= *{[^{}]*"R1": *\([0-9]\{1,\}\).*/\1/p' "$PY" | head -1)
MG2=$(sed -n 's/.*MINGEN_REQ *= *{[^{}]*"R2": *\([0-9]\{1,\}\).*/\1/p' "$PY" | head -1)
if [ -z "$MG1" ] || [ -z "$MG2" ]; then
  echo "FAIL: gate battery cannot read the min-gen arm table (MINGEN_REQ) from $SCRIPT"; rm -rf "$TD"; rm -f "$PY"; exit 2
fi
GEN2=$((MG2 + 5))   # the both-pay R2 earliest chained gen (witnesses sit just past the armed R2 threshold)
# R1GS = the R1 gated-out-step count the fixtures/expectations use: 47+41=88 when the R1 threshold is ARMED, 0
# when R1 is the UNGATED arm (required min-gen 0 - knob absent, no gate datum emitted).
if [ "$MG1" = "0" ]; then R1GS=0; else R1GS=88; fi
fi
gen_gate() { # gen_gate <case-key>
  python3 - "$TD" "${1:-}" "$MG1" "$MG2" <<'PY'
import sys, re
td, case = sys.argv[1], sys.argv[2]
mg1, mg2 = int(sys.argv[3]), int(sys.argv[4])   # the armed thresholds of the window under test
BANDS = ("short", "mid", "deep", "xdeep")
ARMS = ("R0", "R1", "R2")
TOKS = {"short": [60, 80, 100, 110, 120, 140],
        "mid":   [150, 200, 250, 300, 350, 390],
        "deep":  [400, 500, 700, 900, 1100, 1199],
        "xdeep": [1200, 1300, 1400, 1500, 1800, 2000]}
BASE = {"short": 230.0, "mid": 215.0, "deep": 205.0, "xdeep": 195.0}
FLAT = [0.1, -0.1, 0.0, 0.0, -0.1, 0.1]        # paired mean 0.0 (band present but flat)
NEG  = [-0.5, -0.7, -0.6, -0.6, -0.5, -0.7]
NEGM = [-0.2, -0.3, -0.2, -0.2, -0.3, -0.2]
POS6 = [5.5, 6.5, 6.0, 6.0, 6.5, 5.5]          # mean +6.0, t +26.8
POS7 = [6.5, 7.5, 7.0, 7.0, 7.5, 6.5]          # mean +7.0, t +31.3
POS8 = [7.5, 8.5, 8.0, 8.0, 8.5, 7.5]          # mean +8.0, t +35.8
POS2 = [1.5, 2.5, 2.0, 2.0, 2.5, 1.5]          # positive but under +5 (unclear, not costs)
WIDE = [15.0, -4.0, 12.0, -3.0, 9.0, 5.0]      # mean +5.67 but t 1.8: under the bar on spread
SHORTNEG = [-8.0, -7.5, -8.0, -8.5, -7.5, -8.0]  # mean -7.9: past the -5.0 short-cost limit
ALL6 = 6
# Default J17 witnesses, PLACED RELATIVE TO THE ARMED THRESHOLDS read from the window's own arm table (argv
# mg1/mg2 - w230: 256/512, w231: 128/64): a chain arm's first chained gen must sit just past its threshold.
# The generator emulates the window's chain_harvest on these lines, so the cells it writes (chain_gated /
# chain_gate_lines / chain_gate_first) are exactly what the window's harvest would record:
# R1: gated 47+41=88, firstgen mg1+2; R2: gated 101+52=153, firstgen mg2+5. Links max 3 == armed depth 3.
# mg1 == 0 (the UNGATED arm, w233): R1's lines carry NO gate clause at all - the harvest records gated 0 /
# firstgen -1, exactly what the window's chain_harvest writes for the real ungated arm.
WIT = {
  "R0": [],
  "R1": ([f"FNFL chain: steps 40, links 1:12 2:10 3:18 4:0; committed 39; mtp passes avoided 40",   # ungated shape
          f"FNFL chain: steps 22, links 1:8 2:9 3:5 4:0; committed 21; mtp passes avoided 22"] if mg1 == 0
         else [f"FNFL chain: steps 40, links 1:12 2:10 3:18 4:0; committed 39; mtp passes avoided 40; gate N_gen {mg1 + 2}; gated-out steps 47",
               f"FNFL chain: steps 22, links 1:8 2:9 3:5 4:0; committed 21; mtp passes avoided 22; gate N_gen {mg1 + 5}; gated-out steps 41"]),
  "R2": [f"FNFL chain: steps 46, links 1:14 2:11 3:21 4:0; committed 44; mtp passes avoided 46; gate N_gen {mg2 + 5}; gated-out steps 101",
         f"FNFL chain: steps 26, links 1:9 2:10 3:7 4:0; committed 25; mtp passes avoided 26; gate N_gen {mg2 + 92}; gated-out steps 52"],
}
CASES = {
  "both-pay":      dict(d1={"short": FLAT, "mid": POS6, "deep": POS7, "xdeep": POS6},   # pays 3 bands, best +7.0
                        d2={"short": FLAT, "mid": POS8, "deep": POS7, "xdeep": POS6}),  # pays 3 bands, best +8.0 -> named arm
  "ungated-1":     dict(d1={"short": FLAT, "mid": POS8, "deep": POS7, "xdeep": POS6},   # the UNGATED arm (default ungated witnesses):
                        d2={"short": FLAT, "mid": POS6, "deep": POS6, "xdeep": POS6}),  # pays 3 bands, best +6.0 - the law must still NAME the ungated arm (best +8.0) despite its missing gate datum
  "one-pays":      dict(d1={"short": FLAT, "mid": POS8, "deep": POS6, "xdeep": POS6},
                        d2={b: NEGM for b in BANDS},                                    # never crosses +5
                        wit_r2=[f"FNFL chain: steps 30, links 1:9 2:8 3:13 4:0; committed 29; mtp passes avoided 30; gate N_gen {mg2 + 7}; gated-out steps 0",
                                f"FNFL chain: steps 16, links 1:6 2:5 3:5 4:0; committed 16; mtp passes avoided 16; gate N_gen {mg2 + 21}; gated-out steps 0"]),  # zero-gated arm must be surfaced
  "short-costs":   dict(d1={"short": SHORTNEG, "mid": POS8, "deep": POS6, "xdeep": POS7},  # pays on GATE_BANDS, short band -7.9 past the -5.0 limit
                        d2={"short": FLAT, "mid": POS2, "deep": FLAT, "xdeep": NEGM}),
  "unclear":       dict(d1={"short": FLAT, "mid": FLAT, "deep": POS2, "xdeep": FLAT},
                        d2={"short": NEGM, "mid": WIDE, "deep": FLAT, "xdeep": NEGM}),  # positive bands, none clears +5/t-bar
  "costs":         dict(d1={b: NEG for b in BANDS}, d2={b: NEGM for b in BANDS}),       # no band beats the control
  "unmeasurable":  dict(d1={b: FLAT for b in BANDS}, d2={b: FLAT for b in BANDS},       # leg plan broke: R1 carries only one
                        nreq={"R1": {"short": 0, "mid": 0, "deep": 1, "xdeep": 0},      # deep request, R2 carries none ->
                              "R2": {"short": 0, "mid": 0, "deep": 0, "xdeep": 0}}),    # every band None-paired on some arm
  "chain-inert":   dict(d1={b: FLAT for b in BANDS}, d2={b: NEGM for b in BANDS}, wit_r1=[]),  # mode chain but ZERO witness lines
  # Chain 1/2 are closed in the w230 arm table (CHAIN/CMODE guard refuses them at the window level); in the
  # pairgate law every chain arm carries depth-3 identity, and the contract rail refuses an arm whose
  # witness shows a link deeper than its armed depth: here R2 (knob 3) reports a link 4.
  "chain-contract": dict(d1={b: FLAT for b in BANDS}, d2={b: FLAT for b in BANDS},
                         wit_r2=[f"FNFL chain: steps 64, links 1:20 2:25 3:12 4:7; committed 61; mtp passes avoided 64; gate N_gen {mg2 + 2}; gated-out steps 26"]),
  "pre-j17":       dict(d1={"short": FLAT, "mid": POS7, "deep": POS6, "xdeep": POS6},
                        d2={b: FLAT for b in BANDS},
                        wit_r1=["FNFL chain: steps 40, links 1:12 2:10 3:18 4:0; committed 39; mtp passes avoided 40",
                                "FNFL chain: steps 22, links 1:8 2:9 3:5 4:0; committed 21; mtp passes avoided 22"]),  # real w229 pre-gate witness lines: no "; gate ..." tail
  "metrics-fill":  dict(d1={"short": FLAT, "mid": POS7, "deep": POS6, "xdeep": POS6}, d2={b: FLAT for b in BANDS}, mfill_r2="0"),
  "text-shift":    dict(d1={"short": FLAT, "mid": POS7, "deep": POS6, "xdeep": POS6}, d2={b: FLAT for b in BANDS}, greedy_shift=True),
  "adaptive-dark": dict(d1={b: FLAT for b in BANDS}, d2={b: NEGM for b in BANDS}, dark=True),
}
c = CASES[case]
wit = dict(WIT); wit.update({k[4:].upper(): v for k, v in c.items() if k.startswith("wit_")})
dark = c.get("dark", False); mfill = {"R0": "1", "R1": "1", "R2": c.get("mfill_r2", "1")}
greedy = dict.fromkeys(ARMS, "9237ab31139ec08de3d1ea29d023ab3e")
if c.get("greedy_shift"): greedy["R1"] = "ffffffffffffffffffffffffffffffff"
nreq = {a: dict.fromkeys(BANDS, ALL6) for a in ARMS}
for a, d in (c.get("nreq") or {}).items(): nreq[a].update(d)
def band_of(toks):
    if 150 <= toks <= 390: return "mid"
    if 400 <= toks <= 1199: return "deep"
    if toks >= 1200: return "xdeep"
    return "short"
hdr = "band\tn\ttoks_med\tT_med\tacc_med\twall_med\ttps_med\tcasc_reqs\tcasc_fired\tcasc_spec\tcasc_hits\tadapt_reqs\tadapt_d1\tadapt_d2\tadapt_d3\tadapt_d4\tadapt_changes\tadapt_changes_gate\tadapt_maxchg_req"
def crow(b, n, tm, T, acc, wall, tps, casc, areq=0, d=(12,120,480,4), chg=0):
    return [b, n, tm, T, f"{acc:.2f}", f"{wall:.1f}", f"{tps:.1f}", 1 if casc else 0,
            10 if casc else 0, 25 if casc else 0, 15 if casc else 0, areq, *d, chg, 0, 0]
with open(f"{td}/summary.tsv", "w") as f:
    def w(k, v): f.write(f"{k}\t{v}\n")
    T = {"R0": 3.500, "R1": 3.400, "R2": 3.400}
    ac = {"R0": 2.500, "R1": 2.600, "R2": 2.450}
    for a in ARMS:  # census rows (medians): never strong enough alone to fire WALL-LAW breaches
        rows = [crow(b, 8, 220, T[a], {"R0":2.10,"R1":2.11,"R2":2.09}[a], 12.8,
                     BASE[b] + {"R0":0.0,"R1":0.2,"R2":-0.3}[a], casc=(a=="R0"),
                     areq=10 if (dark and a=="R1") else 0,
                     d=(12,40,120,4) if (dark and a=="R1") else (12,120,480,4),
                     chg=1 if (dark and a=="R1") else 0) for b in BANDS]
        open(f"{td}/census_{a}.tsv", "w").write("\n".join([hdr] + ["\t".join(map(str, r)) for r in rows]) + "\n")
        for b in BANDS:
            w(f"n_{b}_{a}", 8); w(f"med_{b}_{a}", BASE[b] + {"R0":0.0,"R1":0.2,"R2":-0.3}[a])
    GRE = re.compile(r"FNFL chain: steps (\d+), links 1:(\d+) 2:(\d+) 3:(\d+) 4:(\d+); committed (\d+); "
                     r"mtp passes avoided (\d+)(?:; gate N_gen (-?\d+); gated-out steps (\d+))?")  # gate tail OPTIONAL (pre-J17)
    for a in ARMS:  # emulate the window's chain_harvest -> the cells the gate verdict reads through cell()
        lines = steps = committed = avoided = gated = seen = 0; gfirst = None
        for ln in wit[a]:
            m = GRE.search(ln)
            if not m: continue
            g = m.groups(); lines += 1; steps += int(g[0]); committed += int(g[5]); avoided += int(g[6])
            if g[7] is not None:
                seen += 1; gated += int(g[8])
                gv = int(g[7])
                if gv >= 0 and (gfirst is None or gv < gfirst): gfirst = gv
        w(f"chain_lines_{a}", lines); w(f"chain_steps_{a}", steps)
        w(f"chain_committed_{a}", committed); w(f"chain_avoided_{a}", avoided)
        w(f"chain_gated_{a}", gated); w(f"chain_gate_lines_{a}", seen)
        w(f"chain_gate_first_{a}", -1 if gfirst is None else gfirst)
        for s in ("mfill", "mfill_drafts", "mfill_dtok", "mfill_acc", "mfill_posrows"):
            w(f"{s}_{a}", {"mfill": mfill[a], "mfill_drafts": 900, "mfill_dtok": 2700, "mfill_acc": 2000, "mfill_posrows": 4}[s])
        w(f"rep4_{a}", 985.81); w(f"greedy_md5_{a}", greedy[a])
        w(f"peak0_{a}_mib", 31000); w(f"peak1_{a}_mib", 31200); w("peak", 31200)
        w(f"specd_{a}", 3); w(f"adapt_reqs_{a}", 0)
    w("notes.tsv", f"gate_battery\t{case}\tsynthetic fixture (no run happened); real w230 evidence lives in the real run dirs\n")
    with open(f"{td}/vram.csv", "w") as g:  # clean series: vrambar line must read OK
        g.write("\n".join("31000;31000" for _ in range(72)))
    MODE = {"R0": "mode substitute, substitute gate order >= 3, lead >= 1",
    "R1": (f"mode chain, chain length 3 (gate order >= 3, lead >= 1)" if mg1 == 0 else f"mode chain, chain length 3 (gate order >= 3, lead >= 1), chain min-gen {mg1}"),  # mg1==0: NO min-gen clause - the real w229 R1 declaration
            "R2": f"mode chain, chain length 3 (gate order >= 3, lead >= 1), chain min-gen {mg2}"}
    def bootlog(a):
        dl = c.get("d" + a[1:], {})
        with open(f"{td}/{a}.boot.log", "w") as g:  # self-declaration + witnesses + request lines
            g.write("FNFL settings: fnfl speculative OFF (fn runtime owns the cascade)\n")
            g.write("FNFL settings: cascade lookup on (J10-T5b: order 4, cap 150000 a order; %s); "
                    "adaptive depth off (J12: window 64, cooldown 64, margin 50 per-mille), gate coupling off\n" % MODE[a])
            g.write("FNFL settings: adaptive-d 0 (cascade depth 3 = J10-T5b: order 4, cap 150000 a order, the same lookup in force)\n")
            for ln in wit[a]: g.write(ln + "\n")
            for b in BANDS:
                for i in range(nreq[a][b]):
                    toks = TOKS[b][i % len(TOKS[b])]; steps = 45 + i * 7; span = (toks + 1) / (BASE[b] + sum(dl.get(b, [0.0]*6))/6)
                    g.write(f"FNFL request: ended budget; steps {steps} (bootstrap 1, speculative {steps - 1}, generate 0); "
                            f"tokens {toks}; tokens a speculative step {T[a]:.3f}; accepted drafts a speculative step "
                            f"{ac[a] + i * 0.01:.3f}; step wall ms median 12.840 p90 13.006 (host clock around each step, all steps); "
                            f"host waits a step: speculative 3.00, bootstrap and generate 1.00; ms from a step's start to its waits, "
                            f"medians: draft step 1.039, verify 12.652, catch-up 12.855 (speculative), the one round 0.079 "
                            f"(bootstrap and generate); depth before a step {105 + i * 7}..{105 + i * 7 + toks}; end-of-generation cuts 0; "
                            f"decode span {span:.4f} s (the bootstrap's start to the last step's end; steps' own wall {span * 0.999:.4f} s): "
                            f"{BASE[b] + dl.get(b, [0.0]*6)[i]:.2f} tokens/s (all tokens), {(toks - 1) / span:.2f} tokens/s "
                            f"((tokens - 1) / span: the server's predicted_per_second definition); closing check checked; joint rounds 0; slot {i % 2}\n")
    for a in ARMS: bootlog(a)
print(f"gate fixture case: {case}")
PY
}
case_gate() { # case_gate <name> <case-key> <expect> [expect...]; contract: >=9 lines, verdict on line 1, vrambar LAST (line 10 under the gate law: the gate: datum added one line vs the knee law)
  local name="$1" key="$2"; shift 2
  local gerr; gerr=$(gen_gate "$key" 2>&1) || { echo "FAIL  $name -> fixture generator crashed: $(printf '%s\n' "$gerr" | tail -1)"; return; }
  local out rc; out=$(python3 "$PY" "$TD/summary.tsv" "$TD" 2>&1); rc=$?
  local lines; lines=$(printf '%s\n' "$out" | grep -vc '^[[:space:]]*$')
  local first last vpos; first=$(printf '%s\n' "$out" | sed -n '1p')
  last=$(printf '%s\n' "$out" | grep -v '^[[:space:]]*$' | tail -1)
  vpos=$(printf '%s\n' "$out" | grep -v '^[[:space:]]*$' | grep -m1 -n '^vrambar' | cut -d: -f1)
  local ok=1 why=""
  [ "$rc" -eq 0 ] || { ok=0; why="$why python-rc=$rc"; }
  [ "$lines" -ge 9 ] || { ok=0; why="$why lines=$lines(<9)"; }
  [[ "$first" == PAIRGATE* ]] || { ok=0; why="$why line1-not-verdict"; }
  [[ "$last" == vrambar* ]] || { ok=0; why="$why last-line-not-vrambar"; }
  [ "$vpos" = "$lines" ] || { ok=0; why="$why vrambar-not-last-line"; }
  local e
  for e in "$@"; do [[ "$out" == *"$e"* ]] || { ok=0; why="$why missing:'$e'"; }; done
  if [ "$ok" -eq 1 ]; then
    echo "PASS  $name -> $* (output $lines lines: verdict L1, vrambar L$vpos)"
  else
    echo "FAIL  $name -> expected '$*'$why got: $(printf '%s\n' "$out" | cut -c1-300 | tr '\n' '|')"
  fi; }
if [ "$BATTERY" = gate ]; then
case_gate "GATE PAYS: both thresholds pay, short band neutral -> better arm named with its gated count" both-pay \
  "GATE PAYS: R2 (chain 3, min-gen $MG2)" "from the mid band (paired +8.0" "refused 153 steps" "earliest chained step at gen $GEN2" "R1 min-gen $MG1 gated $R1GS steps"
case_gate "GATE PAYS: only R1 crosses; zero-gated R2 surfaced as gated 0 / paying bands NONE" one-pays \
  "GATE PAYS: R1 (chain 3, min-gen $MG1)" "refused $R1GS steps" "gated 0 steps, paying bands NONE"
case_gate "GATE PAYS BUT SHORT COSTS: pays mid+, short band -7.9 past the -5.0 limit" short-costs \
  "GATE PAYS BUT SHORT COSTS: R1 (min-gen $MG1)" "short band costs -7.9" "short_ok NO"
case_gate "GATE UNCLEAR: bands positive but nothing clears +5 tok/s / t>=2" unclear \
  "GATE UNCLEAR" "bands positive but under the +5 tok/s / t>=2 bar"
case_gate "GATE COSTS: no sampled band beats the live substitute control" costs \
  "GATE COSTS (the gated chain never beats the live substitute control on any sampled band)"
case_gate "GATE UNMEASURABLE: leg plan broke - a band missing paired samples on an arm" unmeasurable \
  "UNMEASURABLE (no band carries paired samples on every arm - the leg plan broke)"
case_gate "CHAIN INERT rail: mode-chain arm with zero witness lines" chain-inert \
  "CHAIN INERT" "ZERO 'FNFL chain:' request lines"
case_gate "CHAIN-CONTRACT-FAIL rail: witness link 4 deeper than the arm's closed-depth-3 identity" chain-contract \
  "CHAIN-CONTRACT-FAIL" "observed chain length 4 exceeds its knob 3"
case_gate "harvest tolerance: pre-J17 witness line without '; gate ...' tail still grades as measurement" pre-j17 \
  "GATE PAYS: R1 (chain 3, min-gen $MG1)" "refused 0 steps (earliest chained step at gen -1)" "R1 min-gen $MG1: firstgen -1, gated-out steps 0"
case_gate "METRICS-FILL-FAIL rail outranks a paying gate ladder" metrics-fill "METRICS-FILL-FAIL"
case_gate "TEXT-SHIFT rail: greedy md5 differs on a paying arm" text-shift "TEXT-SHIFT"
case_gate "ADAPTIVE-DARK-VIOLATION rail: census adaptive rows ride a chain arm" adaptive-dark "ADAPTIVE-DARK-VIOLATION"
if [ "$MG1" = "0" ]; then
case_gate "UNGATED CHAIN ARM (w233 shape): required min-gen 0 = knob ABSENT - settings line carries no min-gen clause, witnesses carry no gate clause, the law grades gated 0 / firstgen -1 and still NAMES the better arm" ungated-1 \
  "GATE PAYS: R1 (chain 3, min-gen 0)" "refused 0 steps (earliest chained step at gen -1)" "R2 min-gen $MG2 gated 153 steps" "R1 min-gen 0: firstgen -1, gated-out steps 0"
fi
fi
rm -rf "$TD"; rm -f "$PY"
echo "pairgate-replay done"
