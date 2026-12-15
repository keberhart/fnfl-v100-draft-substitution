#!/usr/bin/env python3
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
"""Verify the published branch against upstream v0.4.0 and against the engine
tree that actually runs in production. This is the check behind the claims in
NOTICE / docs/methodology/AUTHORSHIP.md; run it instead of trusting them.

    python3 tools/authorship-stamp/verify_published_tree.py [--engine-rev 3e637cf]

Checks, in order:
 1. base commit tree == upstream v0.4.0 tree (upstream tag v0.4.0 = 2fc45b8)
 2. base + patches/cumulative/*.patch reproduces the engine production source
 3. published branch = base + delta + disclosure headers + redactions, verified
    file by file (strip our 4-line notice prefix, compare blob content)
Scratch worktrees are created under the system temp dir and removed.
"""
import argparse, os, subprocess, sys, tempfile

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ENGINE_DEFAULT = None   # pass --engine <path-to-production-engine-worktree> to run checks 2 and 3
BASE = "refs/tags/v0.4.0"          # the upstream commit this branch descends from
UPSTREAM_TAG_COMMIT = "2fc45b8"
DELTA_GLOB = "patches/cumulative"
MARK = "fnfl-lab machine-authorship notice"
# paths the publishing lane itself writes: they are not engine code, so a git-mode comparison
# (branch cut from a later upstream tag, no patch inventory) excludes them from check 2/3
PUBLISH_LANE = ("docs/methodology/", "results/", "tools/authorship-stamp/", ".githooks/",
                "patches/", "NOTICE", "AUTHORSHIP.json", "README.md", ".gitignore")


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
    inv = os.path.join(REPO, DELTA_GLOB)
    if not os.path.isdir(inv):
        return out            # a branch cut from a later tag has no v0.4.0 patch inventory
    for name in sorted(os.listdir(inv)):
        if name.endswith(".patch"):
            for line in open(os.path.join(REPO, DELTA_GLOB, name), encoding="utf-8", errors="replace"):
                if line.startswith("diff --git "):
                    out.append(line.split(" b/")[-1].strip())
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--engine", default=ENGINE_DEFAULT,
                    help="checkout of the production engine repo (needed for checks 2 and 3)")
    ap.add_argument("--engine-rev", default="3e637cf")
    args = ap.parse_args()
    head = git("rev-parse", "HEAD").strip()
    # git mode: a branch cut from a later upstream tag has no patch inventory - its delta is its commits
    git_mode = os.environ.get("AUTHORSHIP_DELTA_MODE") == "git"
    base = os.environ.get("AUTHORSHIP_BASE_REF") or BASE
    base_tag = os.environ.get("AUTHORSHIP_BASE_TAG") or "v0.4.0"
    if git_mode:
        files = [p for p in git("diff", "--name-only", base, "HEAD").splitlines()
                 if p and not p.startswith(PUBLISH_LANE)]
    else:
        files = [p for p in delta_files() if p != ".gitignore"]

    # 1. base tree equals the upstream tag tree (needs `git fetch --tags upstream` first)
    tags = git("tag", "-l", base_tag).split()
    if not tags:
        print(f"[1] skipped: upstream tag {base_tag} not fetched (run: git fetch --tags upstream)")
    else:
        up = git("rev-parse", f"refs/tags/{base_tag}^{{commit}}").strip()
        bt = git("rev-parse", f"{base}^{{tree}}").strip()
        ut = git("rev-parse", f"{up}^{{tree}}").strip()
        ok = bt == ut and (git_mode or up.startswith(UPSTREAM_TAG_COMMIT))
        print(f"[1] upstream tag {base_tag} = {up[:7]} | base tree == upstream {base_tag} tree: {bt == ut} "
              f"(base={bt[:10]} upstream={ut[:10]}, {ok})")

    # 2. base + delta reproduces the engine production source
    tmp = tempfile.mkdtemp(prefix="fnfl-verify-")
    wt = os.path.join(tmp, "wt")
    git("worktree", "add", "--detach", wt, head if git_mode else base)
    if not git_mode:
        for name in sorted(os.listdir(os.path.join(REPO, DELTA_GLOB))):
            if name.endswith(".patch"):
                subprocess.run(["git", "apply", "--exclude=.gitignore",
                                os.path.join(REPO, DELTA_GLOB, name)], cwd=wt,
                               capture_output=True, text=True)
    if not args.engine:
        print("[2] skipped: --engine <production engine checkout> not given")
        print("[3] skipped: --engine <production engine checkout> not given")
        print(f"published head: {head}")
        return

    same = diff = 0
    diffed = []
    for p in files:
        fp = os.path.join(wt, p)                      # apply touches the working tree, not HEAD
        a = None
        if os.path.isfile(fp):
            a = open(fp, encoding="utf-8", errors="replace").read()
        b = blob(args.engine, args.engine_rev, p)
        if a is None or b is None:
            diff += 1
            diffed.append(p)
        elif a.rstrip("\n") == b.rstrip("\n"):
            same += 1
        else:
            diff += 1
            diffed.append(p)
    print(f"[2] base+delta vs engine {args.engine_rev}: checked={len(files)} identical={same} "
          f"differing={diff} (expected: the redaction-only set only)")
    for p in diffed[:10]:
        print("      differs:", p)
    subprocess.run(["git", "worktree", "remove", "--force", wt], cwd=REPO, capture_output=True)
    os.rmdir(tmp)

    # 3. published branch content: strip notice prefix, compare to engine where the
    #    file exists in the engine tree
    import json
    manifest_path = os.path.join(REPO, "AUTHORSHIP.json")
    if not os.path.isfile(manifest_path):
        sys.exit("AUTHORSHIP.json missing - run stamp_disclosure.py first")
    stamped = json.load(open(manifest_path))["headers_added"]
    eng_same = eng_diff = fork_only = unstamped = 0
    for p in stamped:
        text = blob(REPO, "HEAD", p)
        if text is None:
            unstamped += 1
            continue
        if not any(MARK in line for line in text.split("\n")[:12]):
            unstamped += 1
            continue
        lines = text.split("\n")
        i = 1 if lines[0].startswith("#!") else 0
        stripped = "\n".join(lines[:i] + lines[i + 4:])
        b = blob(args.engine, args.engine_rev, p)
        if b is None:
            fork_only += 1
        elif stripped.rstrip("\n") == b.rstrip("\n"):
            eng_same += 1
        else:
            eng_diff += 1
    print(f"[3] published stamped files vs engine: identical_after_stripping_notice={eng_same} "
          f"redaction_or_other={eng_diff} fork-only tooling (not in engine tree)={fork_only} "
          f"total_stamped={len(stamped)} missing_header_in_published_blob={unstamped}")
    print("reproduce: git fetch --tags upstream && python3 "
          "tools/authorship-stamp/stamp_disclosure.py --check")
    print(f"published head: {head}")


if __name__ == "__main__":
    main()
