#!/usr/bin/env python3
"""Rebuild our fork lineage as a cherry-pickable stack on the v0.5.0 base.

Model. The v0.4.0-era ladder is a linear stack: each rung branched from the previous rung's
tip. For each rung we replay only that rung's OWN commits onto the growing series tree:

    base   = the rung's historical parent tree
    theirs = parent + this rung's kept commits (synthetic commit, built in a scratch worktree)
    ours   = the series tree as built so far (v0.5.0 + earlier rungs)

merged with git merge-file (diff3). A conflict therefore means "this rung collided with the
v0.4.0 -> v0.5.0 base drift, or with an earlier rung" - never "we lost a feature".

Excluded commits are named per rung, with the reason in the rung's commit message, so a
cherry-picker can see what was deliberately not carried.

Acceptance test at the end: compare the top of the stack against the already-resolved whole
delta branch (fnfl/draft-substitution-chain-on-v0.5.0) over code paths. Every differing file
must be explainable by a named exclusion.

Nothing here dispatches a card, touches a GPU, or modifies a running server.
"""
import argparse, datetime, json, os, shutil, subprocess, sys

REPO = os.environ.get("FNFL_PUB_REPO", os.path.expanduser("~/v100/publish/fnfl-lab-pub"))
SERIES_WT = os.environ.get("SERIES_WT", os.path.expanduser("~/v100/publish/series-0.5.0"))
SERIES_BRANCH = os.environ.get("SERIES_BRANCH", "fnfl/lineage-0.5.0")
SCRATCH = os.path.expanduser("~/.hermes/cache/scratch/series-scratch")
BASE_TAG = "refs/tags/v0.5.0"
LEGACY_BASE = "refs/tags/v0.4.0"
CARRIED = "fnfl/draft-substitution-chain-on-v0.5.0"
CODE_PATHS = ["fn", "common", "tools", "src", "server", "examples", "include", "scripts"]
DRY = "--dry" in sys.argv

# (id, feature, rung branch, historical parent, excluded commits {sha: reason})
RUNGS = [
    ("s1", "prompt-state-cache", "fnfl/prompt-state-cache", LEGACY_BASE, {
        "df3ffb9": "disclosure notice commit - replaced by the one-line machine declaration convention",
        "698a1cb": "cudaGetDriverEntryPointByVersion shim - superseded (net zero; v0.5.0 needs the real 12.5 guard, rung s10)",
        "06a3da3": "drop the shim again - the pair is net zero, carried by s10's configure-time guard",
    }),
    ("s2", "ple-host-embedding-table-q8", "fnfl/ple-host-embedding-table-q8", "fnfl/prompt-state-cache", {}),
    ("s3", "kernel-tests + expert profile map_hint + fault-site instrumentation", "fnfl/checkpoint-fair-share",
     "fnfl/ple-host-embedding-table-q8", {
        "abfacb8": "checkpoint book self-eviction - superseded: upstream v0.5.0 books checkpoints per owner",
        "b9e48a6": "checkpoint book cross-slot balancing - superseded by the same upstream mechanism",
    }),
    ("s4", "vision-projector-host-streaming", "fnfl/vision-projector-host-streaming", "fnfl/checkpoint-fair-share", {}),
    ("s5", "vision-arena-leak-fixes", "fnfl/vision-arena-leak-fixes", "fnfl/vision-projector-host-streaming", {}),
    ("s6", "draft-step-telemetry + draft substitution modes", "fnfl/draft-step-telemetry", "fnfl/vision-arena-leak-fixes", {}),
    ("s7", "adaptive-draft-depth + draft subset coverage audit tool", "fnfl/adaptive-draft-depth", "fnfl/draft-step-telemetry", {}),
    ("s8", "draft-substitution-chain (host-built chain + band gate)", "fnfl/draft-substitution-chain", "fnfl/adaptive-draft-depth", {
        "a096312": "provenance headers in source files - moved to its own rung (s9) so it can be skipped cleanly",
    }),
]

def git(*a, cwd=REPO, check=True):
    r = subprocess.run(["git"] + list(a), cwd=cwd, capture_output=True, text=True)
    if check and r.returncode:
        sys.exit(f"git {' '.join(a)} failed: {r.stderr.strip()[:400]}")
    return r.stdout.strip()

def blob(rev, path, cwd=REPO):
    r = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=cwd, capture_output=True, text=True)
    return None if r.returncode else r.stdout

def own_commits(parent, rung):
    return git("log", "--format=%h", "--reverse", f"{parent}..{rung}").splitlines()

def touched_files(parent, synthetic):
    out = []
    for p in CODE_PATHS:
        out += git("diff", "--name-only", parent, synthetic, "--", p).splitlines()
    return sorted(set(out))

def build_synth(parent, rung, excluded):
    """parent + this rung's kept commits, in original order, in a scratch worktree."""
    shutil.rmtree(SCRATCH, ignore_errors=True)
    git("worktree", "add", "--detach", SCRATCH, parent)
    kept = [c for c in own_commits(parent, rung) if c not in excluded]
    for c in kept:
        r = subprocess.run(["git", "cherry-pick", "--allow-empty", c], cwd=SCRATCH, capture_output=True, text=True)
        if r.returncode:
            subprocess.run(["git", "cherry-pick", "--abort"], cwd=SCRATCH, capture_output=True)
            shutil.rmtree(SCRATCH, ignore_errors=True)
            sys.exit(f"cherry-pick {c} onto {parent} failed: {r.stderr.strip()[:300]}")
    sha = git("rev-parse", "HEAD", cwd=SCRATCH)
    kept_msgs = [git("log", "-1", "--format=%h %s", c, cwd=SCRATCH) for c in kept]
    shutil.rmtree(SCRATCH, ignore_errors=True)
    git("worktree", "prune")
    return sha, kept, kept_msgs

def merge_one(base_txt, ours_txt, theirs_txt):
    import tempfile
    def w(t):
        f = tempfile.NamedTemporaryFile("w", delete=False); f.write(t); f.close(); return f.name
    b, o, t = w(base_txt or ""), w(ours_txt or ""), w(theirs_txt or "")
    r = subprocess.run(["git", "merge-file", "-L", "ours-SERIES", "-L", "base-LEGACY-PARENT",
                        "-L", "theirs-LEGACY-RUNG", "-p", o, b, t], capture_output=True, text=True)
    for p in (b, o, t): os.unlink(p)
    return r.stdout, (0 if r.returncode == 0 else r.returncode)

def main():
    log_dir = os.path.expanduser("~/logs/_misc/series-0.5.0"); os.makedirs(log_dir, exist_ok=True)
    report = {"built": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%SZ"),
              "base": git("rev-parse", "--short", BASE_TAG), "dry_run": DRY, "rungs": []}
    if DRY:
        for rid, name, rung, parent, excl in RUNGS:
            own = own_commits(parent, rung)
            print(f"{rid} {name[:44]:46s} commits={len(own)} kept={len(own)-len(excl)} excluded={[k for k in excl]}")
            print(f"   parent: {parent}")
        return
    if not os.path.isdir(SERIES_WT):
        git("worktree", "add", "-b", SERIES_BRANCH, SERIES_WT, BASE_TAG)
    resume = "--resume" in sys.argv
    done_ids = set()
    if resume:
        for line in git("log", "--format=%s", "HEAD", cwd=SERIES_WT).splitlines():
            if line[:2] in ("s1","s2","s3","s4","s5","s6","s7","s8","s9","s10"): done_ids.add(line.split(":")[0])
    for rid, name, rung, parent, excl in RUNGS:
        if rid in done_ids:
            print(f"{rid} already committed on {SERIES_BRANCH}, skipping"); continue
        synth, kept, kept_msgs = build_synth(parent, rung, excl)
        files = touched_files(parent, synth)
        rows, conflicts = [], []
        for f in files:
            b_txt, t_txt = blob(parent, f), blob(synth, f)
            ours = blob("HEAD", f, cwd=SERIES_WT)
            wp = os.path.join(SERIES_WT, f)
            cur = open(wp).read() if os.path.exists(wp) else ""
            if t_txt is None:
                rows.append((f, "removed-by-rung")); continue
            merged, nc = merge_one(b_txt or "", ours or "", t_txt)
            if os.path.dirname(wp): os.makedirs(os.path.dirname(wp), exist_ok=True)
            if nc and cur != (ours or "") and "<<<<<<<" not in cur:
                open(wp, "w").write(cur); rows.append((f, "resolved-manually")); continue
            open(wp, "w").write(merged)
            rows.append((f, "clean" if nc == 0 else f"conflict({nc})"))
            if nc: conflicts.append(f)
        if conflicts:
            # never commit conflict markers: stop, let the operator/agent resolve, then --resume
            report["rungs"].append({"id": rid, "feature": name, "status": "conflicts-unresolved",
                                    "kept": kept, "excluded": excl, "files": len(files),
                                    "conflicts": conflicts, "rows": rows})
            open(os.path.join(log_dir, "series-rebuild-state.json"), "w").write(json.dumps(report, indent=1))
            print(f"{rid} CONFLICTS in {len(conflicts)} file(s): {conflicts}")
            print("markers are in the worktree; resolve them, then re-run with --resume")
            sys.exit(2)
        resolved = [f for f, v in rows if v == "resolved-manually"]
        msg = (f"{rid}: {name}\n\n"
               f"Replayed {len(kept)} commit(s) from the {rung} rung, in original order, onto the v0.5.0 series\n"
               f"tree (merge base: {parent}).\n\nCommits in this rung:\n"
               + "\n".join(f"  {m}" for m in kept_msgs) + "\n"
               + ("\nDeliberately NOT carried:\n" + "\n".join(f"  {k}: {v}" for k, v in excl.items()) if excl else "")
               + f"\n\nMerge verdict: {sum(1 for _,v in rows if v=='clean')} clean / {len(conflicts)} conflicted "
                 f"of {len(files)} code files.\n"
               + (f"Hand-resolved against the base drift ({len(resolved)} file(s)), decision recorded per file:\n"
                  + "\n".join(f"  {f}\n" for f in resolved) if resolved else "")
               + "No card, no measurement, no serving behaviour chosen by this commit.\n")
        open("/tmp/msg_series.txt", "w").write(msg)
        git("add", "-A", cwd=SERIES_WT)
        if git("diff", "--cached", "--name-only", cwd=SERIES_WT):
            subprocess.run(["git", "-c", "user.name=fnfl-lab", "-c", "user.email=fnfl-lab@users.noreply.github.com",
                            "-c", "commit.gpgsign=false", "commit", "-q", "-F", "/tmp/msg_series.txt"],
                           cwd=SERIES_WT, capture_output=True, text=True)
        report["rungs"].append({"id": rid, "feature": name, "head": git("rev-parse", "--short", "HEAD", cwd=SERIES_WT),
                                "kept": kept, "excluded": excl, "files": len(files),
                                "conflicts": conflicts, "rows": rows})
        print(f"{rid} {name[:38]:40s} files={len(files):3d} conflicts={len(conflicts):2d} head={report['rungs'][-1]['head']}")
        for c in conflicts: print("       CONFLICT", c)
    # acceptance: top of stack == carried whole-delta branch. Two checks, because a diff that "looked empty"
    # once misled us: compare raw, then compare with comments and whitespace normalised, and print both counts.
    import re, difflib
    raw = git("diff", "--name-only", SERIES_BRANCH, CARRIED, "--", *CODE_PATHS, cwd=SERIES_WT)
    files = raw.split()
    def _blob(rev, path):
        r = subprocess.run(["git", "show", f"{rev}:{path}"], cwd=SERIES_WT, capture_output=True, text=True)
        return r.stdout if r.returncode == 0 else ""
    def _strip(s, path):
        if path.endswith((".cpp", ".h", ".cu", ".cuh")):
            s = re.sub(r"/\*.*?\*/", "", s, flags=re.S); s = re.sub(r"//[^\n]*", "", s)
        elif path.endswith(".py"):
            s = re.sub(r"#[^\n]*", "", s)
        return [x for x in (re.sub(r"\s+", " ", l).strip() for l in s.splitlines()) if x]
    code_diff = [f for f in files if _strip(_blob(SERIES_BRANCH, f), f) != _strip(_blob(CARRIED, f), f)]
    report["acceptance"] = {"raw_differing_files": len(files), "raw_list": files,
                            "code_differing_after_normalisation": len(code_diff), "code_list": code_diff,
                            "byte_identical_over_code_paths": len(files) == 0}
    print(f"\n=== acceptance vs {CARRIED}: raw differing {len(files)}, "
          f"code-differing after comment/whitespace normalisation {len(code_diff)}")
    for f in files: print("   ", f)
    if not files: print("(empty — byte-identical over code paths)")
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    p = os.path.join(log_dir, f"series-rebuild-{stamp}.json")
    open(p, "w").write(json.dumps(report, indent=1)); print("manifest:", p)

main()
