#!/usr/bin/env python3
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
"""Forward-carry: move our production lineage onto a newer upstream tag.

Method: per-file 3-way merge, never hunk replay. Hunk replay (`git apply` of a
v0.4.0 delta onto v0.5.0) fails on context drift and silently drops nothing,
which is the safe failure mode but not a usable one. Instead, for every file our
lineage touched, merge three known-good states:

    base  = the file at the divergence tag      (upstream v0.4.0)
    ours  = the file at the target tag          (upstream v0.5.0)
    theirs= the file in our production tree     (engine 3e637cf)

`git merge-file` (diff3 style) merges the two independent change sets and marks
only the regions where both sides edited the same text. Everything that merges
cleanly is provably "upstream's new work + our work". Everything that conflicts
is written out with conflict markers and listed in the manifest for a human (or a
careful agent, with the resolution recorded) to decide.

    python3 tools/forward-carry/carry.py --target refs/tags/v0.5.0 \
        --engine <production engine checkout> --engine-rev 3e637cf [--apply]

With --apply the merged content is written into the current worktree and a
manifest is written to the path given by --manifest.
"""
import argparse, datetime, json, os, subprocess, sys, tempfile

SRC = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))   # holds patches/cumulative
REPO = os.environ.get("FNFL_CARRY_REPO") or SRC   # tree being carried
DELTA_GLOB = "patches/cumulative"
MARK = "fnfl-lab machine-authorship notice"


def git(*a, cwd=REPO, check=True):
    r = subprocess.run(["git"] + list(a), cwd=cwd, capture_output=True, text=True)
    if check and r.returncode:
        sys.exit(f"git {' '.join(a)} failed: {r.stderr.strip()}")
    return r.stdout


def blob(cwd, rev, path):
    r = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=cwd, capture_output=True, text=True)
    return None if r.returncode else r.stdout


def delta_files():
    out = []
    for name in sorted(os.listdir(os.path.join(SRC, DELTA_GLOB))):
        if name.endswith(".patch"):
            for line in open(os.path.join(SRC, DELTA_GLOB, name), encoding="utf-8", errors="replace"):
                if line.startswith("diff --git "):
                    out.append(line.split(" b/")[-1].strip())
    return [p for p in out if p != ".gitignore"]


def merge_one(base_txt, ours_txt, theirs_txt):
    d = tempfile.mkdtemp(prefix="carry-")
    b, o, t = (os.path.join(d, n) for n in ("base", "ours", "theirs"))
    for path, txt in ((b, base_txt), (o, ours_txt), (t, theirs_txt)):
        open(path, "w", encoding="utf-8").write(txt)
    # git merge-file edits <current> (ours) in place; rc = number of conflicts
    r = subprocess.run(["git", "merge-file", "-L", "ours-TARGET", "-L", "base-DIVERGENCE",
                        "-L", "theirs-fnfl-production", "-p", o, b, t], capture_output=True, text=True)
    merged = r.stdout
    conflicts = int(r.returncode) if r.returncode > 0 else 0
    for f in (b, o, t):
        os.remove(f)
    os.rmdir(d)
    return merged, conflicts


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--target", default="refs/tags/v0.5.0")
    ap.add_argument("--base", default="refs/tags/v0.4.0")
    ap.add_argument("--engine", required=True)
    ap.add_argument("--engine-rev", default="3e637cf")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--manifest", default="carry-manifest.json")
    args = ap.parse_args()

    files = delta_files()
    up_changed = set(git("diff", "--name-only", args.base, args.target).split())   # needs the tags in this repo
    manifest = {  # noqa
        "generated_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
        "generator": "tools/forward-carry/carry.py",
        "base": args.base, "target": args.target, "production": args.engine_rev,
        "delta_files": len(files),
        "untouched_by_upstream": [], "clean_merges": [], "conflicts": [], "skipped": [],
        "added_by_fork": [],
    }
    written = 0
    for p in files:
        base = blob(REPO, args.base, p)
        ours = blob(REPO, args.target, p)
        theirs = blob(args.engine, args.engine_rev, p)
        if theirs is None:
            manifest["skipped"].append({"path": p, "why": "not in production tree"})
            continue
        if base is None and ours is None:
            # added by our lineage after the divergence point: nothing to merge, take production
            manifest["added_by_fork"].append(p)
            if args.apply:
                full = os.path.join(REPO, p)
                os.makedirs(os.path.dirname(full), exist_ok=True)
                open(full, "w", encoding="utf-8").write(theirs)
                written += 1
            continue
        if ours is None and base is not None:
            manifest["skipped"].append({"path": p, "why": "deleted by upstream target - needs a human"})
            continue
        if base is None:
            # file our lineage added: nothing of upstream's to merge with
            manifest.setdefault("added_by_fork", []).append(p)
            if args.apply:
                full = os.path.join(REPO, p)
                os.makedirs(os.path.dirname(full), exist_ok=True)
                open(full, "w", encoding="utf-8").write(theirs)
                written += 1
            continue
        if p not in up_changed:
            manifest["untouched_by_upstream"].append(p)      # take production verbatim
            if args.apply:
                full = os.path.join(REPO, p)
                os.makedirs(os.path.dirname(full), exist_ok=True)
                open(full, "w", encoding="utf-8").write(theirs)
                written += 1
            continue
        merged, conflicts = merge_one(base, ours, theirs)
        if conflicts == 0:
            manifest["clean_merges"].append(p)
        else:
            manifest["conflicts"].append({"path": p, "regions": conflicts})
        if args.apply:
            full = os.path.join(REPO, p)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            open(full, "w", encoding="utf-8").write(merged)
            written += 1
    manifest["applied_files"] = written
    manifest["counts"] = {
        "added_by_fork": len(manifest["added_by_fork"]),
        "untouched_by_upstream": len(manifest["untouched_by_upstream"]),
        "clean_merges": len(manifest["clean_merges"]),
        "conflicts": len(manifest["conflicts"]),
        "skipped": len(manifest["skipped"]),
    }
    open(os.path.join(REPO, args.manifest), "w").write(json.dumps(manifest, indent=1) + "\n")
    print(json.dumps(manifest["counts"]))
    for c in manifest["conflicts"]:
        print(f"  conflict ({c['regions']} region): {c['path']}")
    for s in manifest["skipped"]:
        print(f"  skipped: {s['path']} - {s['why']}")
    print(f"manifest: {args.manifest}  applied={written}")


if __name__ == "__main__":
    main()
