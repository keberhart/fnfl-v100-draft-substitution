#!/usr/bin/env python3
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
"""fnfl-speculative census: harvest acceptance stats from prod server.log eras, provenance-gated.

Observational census over the engine's unconditional `FNFL request:` lines (runtime.cpp) in
~/logs/llama/flash-iq3/<stamp>/server.log. NO engine calls, NO prod contact.

Two things this adds over <internal-notes>/tools/cascade/prod_tg_track.py:
  1. PROVENANCE gate: each launch dir is labelled from its own launch header (`binary: ... git:<branch>@<sha>`)
     and the engine's `FNFL settings:` line (d N, draft attention); only eras matching --ref (default
     leakhunt-borrow@8d20584, the project baseline) enter the headline census. Other eras print as context.
  2. ACCEPTANCE SHAPE: per-band histograms of accepted-drafts-per-request-median (0..spec_d) and the
     chain-completion fraction P(acc==spec_d) - the reachability quantity that bound w203's cascade row.
     Marginal value of one extra verify row per depth band is read off the delta between eras with
     different d (documented, not invented).

Bands by DELIVERED tokens per the fnfl-repetition rule: short <300, mid 300..799, deep 800..1499,
xdeep >=1500. Observational era-to-era reading only; causal numbers stay in paired windows.

Usage: census.py [--logs GLOB] [--ref SUBSTR] [--all] [--out DIR]
  --out writes: census.tsv (per-era x band summary), acceptance_hist.tsv (histogram), census.json
"""
import argparse, glob, json, os, re, statistics as st
from collections import defaultdict

HDR_RE = re.compile(r"^binary:\s+(\S+)\s+sha256:(\S{16})\S*\s+git:(\S+)")
REQ_RE = re.compile(
    r"FNFL request: ended (\w+); steps (\d+) \(bootstrap (\d+), speculative (\d+), generate (\d+)\); "
    r"tokens (\d+); tokens a speculative step ([\d.]+); accepted drafts a speculative step ([\d.]+); "
    r"step wall ms median ([\d.]+) p90 ([\d.]+).*?depth before a step (\d+)\.\.(\d+); "
    r"end-of-generation cuts (\d+); .*?: ([\d.]+) tokens/s \(all tokens\)")
SET_RE = re.compile(r"FNFL settings: (.{0,200})")
D_RE = re.compile(r"\bd (\d),")
ATTN_RE = re.compile(r"draft attention (\w+)")
# J12 adaptive lines (engine formats verified against w226 real boot logs 2026-12-03). The engine prints
# the cascade line then the adaptive line per request, so both attach to the LAST `FNFL request:` line
# (same attribution rule w226's census_harvest uses).
CASC_RE = re.compile(r"FNFL cascade: mode \w+; band \w+; order (\d+); spec_d (\d+); substituted steps (\d+) of (\d+) speculative; cascade tokens accepted (\d+)")
ADAPT_RE = re.compile(r"FNFL adaptive: policy window (\d+), cooldown (\d+), margin (\d+) per-mille; d used, speculative steps 1:(\d+) 2:(\d+) 3:(\d+) 4:(\d+); policy changes: spec_d (\d+), cascade gate (\d+)")

BANDS = [("short", 0, 300), ("mid", 300, 800), ("deep", 800, 1500), ("xdeep", 1500, 10**9)]

def band(n):
    for name, lo, hi in BANDS:
        if lo <= n < hi:
            return name
    return "?"

def scan(path):
    git = None; settings = None; d = None; attn = None
    rows = []
    last_req = None       # adaptive/cascade lines follow their request line: attribute to the last one
    with open(path, errors="replace") as f:
        for line in f:
            if git is None:
                m = HDR_RE.search(line)
                if m: git = m.group(3)
            if line.startswith("FNFL settings:") or settings is None:
                m = SET_RE.search(line)
                if m and settings is None and "draft" in m.group(1):
                    settings = m.group(1)
                    md = D_RE.search(settings);  d = int(md.group(1)) if md else None
                    ma = ATTN_RE.search(settings); attn = ma.group(1) if ma else None
            m = REQ_RE.search(line)
            if m:
                spec = int(m.group(4))
                if spec == 0:
                    continue
                last_req = dict(
                    ended=m.group(1), tokens=int(m.group(6)), T=float(m.group(7)),
                    acc=float(m.group(8)), wall=float(m.group(9)), wall_p90=float(m.group(10)),
                    depth=(int(m.group(11)) + int(m.group(12))) // 2, cuts=int(m.group(13)),
                    tps=float(m.group(14)), spec=spec)
                rows.append(last_req)
                continue
            m = CASC_RE.search(line)
            if m and last_req is not None:
                last_req["casc"] = dict(order=int(m.group(1)), fired=int(m.group(3)), spec=int(m.group(4)), hits=int(m.group(5)))
                continue
            m = ADAPT_RE.search(line)
            if m and last_req is not None:
                last_req["adapt"] = dict(d=[int(m.group(i)) for i in range(4, 8)],
                                         chg_spec=int(m.group(8)), chg_gate=int(m.group(9)))
    return git, d, attn, rows

def med(xs): return round(st.median(xs), 3) if xs else 0.0

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--logs", default=os.path.expanduser("~/logs/llama/flash-iq3/*/"))
    ap.add_argument("--ref", default="leakhunt-borrow@8d20584")
    ap.add_argument("--all", action="store_true", help="also census non-matching eras (context)")
    ap.add_argument("--out", default=None)
    a = ap.parse_args()

    eras = []
    for d_ in sorted(glob.glob(a.logs)):
        log = os.path.join(d_, "server.log")
        if not os.path.exists(log): continue
        git, d, attn, rows = scan(log)
        eras.append(dict(dir=os.path.basename(d_.rstrip("/")), git=git or "git:?", d=d, attn=attn, rows=rows))

    main_eras  = [e for e in eras if a.ref in (e["git"] or "")]
    other_eras = [e for e in eras if a.ref not in (e["git"] or "")]
    pool = main_eras + (other_eras if a.all else [])

    tsv, hrows, jdata = [], [], {"ref": a.ref, "eras_main": [], "eras_other": [], "bands": {}}
    for e in pool:
        tag = "MAIN" if e in main_eras else "ctx"
        jdata["eras_main" if tag == "MAIN" else "eras_other"].append(
            dict(dir=e["dir"], git=e["git"], d=e["d"], attn=e["attn"], n_requests=len(e["rows"])))
        byb = defaultdict(list)
        for r in e["rows"]: byb[band(r["tokens"])].append(r)
        for bname, _, _ in BANDS:
            rs = byb.get(bname, [])
            if not rs: continue
            tsv.append("\t".join(str(x) for x in (
                tag, e["dir"], e["git"], e["d"], e["attn"], bname, len(rs),
                med([r["tokens"] for r in rs]), med([r["T"] for r in rs]), med([r["acc"] for r in rs]),
                med([r["wall"] for r in rs]), med([r["tps"] for r in rs]), med([r["depth"] for r in rs]))))
            # acceptance histogram per band (rounded median, whole pool per era-band)
            hist = defaultdict(int)
            dmax = e["d"] or 4
            for r in rs: hist[int(round(r["acc"]))] += 1
            n = len(rs)
            comp = sum(v for k, v in hist.items() if k >= dmax) / n
            hrows.append("\t".join(str(x) for x in (tag, bname, dmax, n) +
                                   tuple(hist.get(k, 0) for k in range(0, 5)) + (round(comp, 4),)))
            key = (tag == "MAIN", bname)
            b = jdata["bands"].setdefault(bname, {"n": 0, "acc_hist": defaultdict(int),
                                                  "T": [], "acc": [], "tps": [], "wall": []})
            if key[0]:
                b["n"] += n
                for k, v in hist.items(): b["acc_hist"][k] += v
                b["T"] += [r["T"] for r in rs]; b["acc"] += [r["acc"] for r in rs]
                b["tps"] += [r["tps"] for r in rs]; b["wall"] += [r["wall"] for r in rs]

    for bname, b in jdata["bands"].items():
        dmax_all = max([e["d"] or 4 for e in main_eras] or [4])
        n = b["n"] or 1
        jdata["bands"][bname] = dict(
            n=b["n"], T_med=med(b["T"]), acc_med=med(b["acc"]), tps_med=med(b["tps"]),
            wall_med=med(b["wall"]),
            acc_hist={str(k): b["acc_hist"].get(k, 0) for k in range(0, 5)},
            chain_completion=round(sum(v for k, v in b["acc_hist"].items() if k >= dmax_all) / n, 4))

    if a.out:
        os.makedirs(a.out, exist_ok=True)
        hdr = "tag\tdir\tgit\tspec_d\tattn\tband\tn\ttokens_med\tT_med\tacc_med\twall_med\ttps_med\tdepth_med"
        open(os.path.join(a.out, "census.tsv"), "w").write(hdr + "\n" + "\n".join(tsv) + "\n")
        open(os.path.join(a.out, "acceptance_hist.tsv"), "w").write(
            "tag\tband\tspec_d\tn\tacc0\tacc1\tacc2\tacc3\tacc4\tchain_completion\n" + "\n".join(hrows) + "\n")
        # J12 adaptive harvest (only when any era carries adaptive lines): aggregates per era-band +
        # per-request detail so a change row's acceptance can be compared with a no-change row's.
        arws, adet = [], []
        for e in pool:
            tag = "MAIN" if e in main_eras else "ctx"
            byb = defaultdict(list)
            for r in e["rows"]: byb[band(r["tokens"])].append(r)
            for bname, _, _ in BANDS:
                rs = [r for r in byb.get(bname, []) if "adapt" in r]
                if not rs: continue
                dh = [0, 0, 0, 0]
                for r in rs:
                    for i in range(4): dh[i] += r["adapt"]["d"][i]
                    adet.append("\t".join(str(x) for x in (
                        tag, e["dir"], bname, r["tokens"], round(r["acc"], 3), r["spec"],
                        r["adapt"]["chg_spec"], r["adapt"]["chg_gate"], *r["adapt"]["d"], round(r["tps"], 1))))
                chg_sum = [r["adapt"]["chg_spec"] + r["adapt"]["chg_gate"] for r in rs]
                acc_changed = [r["acc"] for r in rs if r["adapt"]["chg_spec"] + r["adapt"]["chg_gate"] > 0]
                acc_steady  = [r["acc"] for r in rs if r["adapt"]["chg_spec"] + r["adapt"]["chg_gate"] == 0]
                fields = [tag, e["dir"], bname, len(rs)] + dh + [
                    sum(r["adapt"]["chg_spec"] for r in rs), sum(r["adapt"]["chg_gate"] for r in rs),
                    med(chg_sum), med(acc_changed or [0]), med(acc_steady)]
                arws.append("\t".join(str(x) for x in fields))
        if arws:
            open(os.path.join(a.out, "adaptive.tsv"), "w").write(
                "tag\tdir\tband\tn_adapt\td1\td2\td3\td4\tchg_spec\tchg_gate\tchg_med\tacc_med_changed\tacc_med_unchanged\n"
                + "\n".join(arws) + "\n")
            open(os.path.join(a.out, "adaptive_detail.tsv"), "w").write(
                "tag\tdir\tband\ttokens\tacc\tspec_d\tchg_spec\tchg_gate\td1\td2\td3\td4\ttps\n"
                + "\n".join(adet) + "\n")
            n_chg = sum(1 for l in adet if l.split("\t")[6] != "0" or l.split("\t")[7] != "0")
            print(f"J12 adaptive rows: {len(adet)} requests carried adaptive lines, {n_chg} carried >=1 policy change")
        json.dump(jdata, open(os.path.join(a.out, "census.json"), "w"), indent=1)
        print(f"wrote census.tsv + acceptance_hist.tsv" + (" + adaptive.tsv + adaptive_detail.tsv" if arws else "") + f" + census.json to {a.out}")

    print(f"MAIN eras (git ref contains '{a.ref}'): {len(main_eras)}  requests: {sum(len(e['rows']) for e in main_eras)}")
    print(f"other eras seen: {len(other_eras)}")
    for bname in ("short", "mid", "deep", "xdeep"):
        b = jdata["bands"].get(bname)
        if not b or not isinstance(b, dict) or not b.get("n"): continue
        print(f"{bname:5s} n={b['n']:5d} T={b['T_med']:.2f} acc={b['acc_med']:.2f} "
              f"tps={b['tps_med']:.1f} wall={b['wall_med']:.2f} chain_completion={b['chain_completion']:.3f} "
              f"hist={b['acc_hist']}")

if __name__ == "__main__":
    main()
