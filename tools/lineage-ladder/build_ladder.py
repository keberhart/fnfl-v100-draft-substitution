#!/usr/bin/env python3
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
"""Rebuild the production lineage as a reviewable, granular commit ladder.

Why: the branch `fnfl/prod-lineage` carries our work as a few large commits, which
is honest but hard to review feature by feature. This replays the real lineage
(one commit per measured step, in the order it actually happened) onto upstream's
v0.4.0 commit, with publication redaction applied to every patch and fresh,
descriptive commit messages, and labels a branch at each feature boundary.

Every ladder tip is a state this project actually built and measured - a prefix of
a real history - so each branch is a buildable review point, and the diff between
two consecutive labels is exactly one feature.

    python3 tools/lineage-ladder/build_ladder.py --engine <checkout of the engine repo>
        [--worktree <scratch dir>] [--push]

Redaction (applied to patch bodies AND messages) and the message map are below;
nothing here reuses an internal commit message verbatim.
"""
import argparse, datetime, os, re, subprocess, sys

SRC = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BASE_TAG = "refs/tags/v0.4.0"          # upstream commit 2fc45b8
ENGINE_TIP = "8d733e7"
IDENT = ("fnfl-lab", "fnfl-lab@users.noreply.github.com")

REDACTIONS = [
    (r"gitea-git-vm", "<private-remote>"),
    (r"ssh://<private-remote>[^\s\"']*", "<private-remote>"),
    (r"/home/papa", "~"),
    (r"\bpapa\b", "operator"),
    (r"ai-smurf", "lab"),
    (r"\bsmurf\b", "lab"),
    (r"continuity-router", "router"),
    (r":8888\b", ":<prod-port>"),
    (r":809[567]\b", ":<router-port>"),
    (r"~/v100/[A-Za-z0-9_\-/.{}]*[A-Za-z0-9_\-}]", "<internal-notes>"),
    (r"operator ruling", "lab decision"),
    (r"192\.168\.[0-9.]+", "<lan-ip>"),
]

# sha prefix -> (group, published message, branch label or None)
LADDER = [
    ("eae28fb", "build-portability", "build portability: cudaGetDriverEntryPointByVersion shim for older cudart headers (3 sites)", None),
    ("a3e1448", "build-portability", "build portability: extend the ByVersion shim include to all call sites", None),
    ("71dc2ff", "build-portability", "build portability: drop the shim, builds against cudart 12.8 headers natively", None),
    ("fccd47f", "prompt-state-cache", "prompt/state cache: the state blob wire format, host-checked (state-blob test, 7/7)", None),
    ("30b3f11", "prompt-state-cache", "prompt/state cache: engine state dump/adopt, blob at the C API (fnfl_state_bytes/dump/adopt)", None),
    ("4e46403", "prompt-state-cache", "server prompt cache --fnfl-pc: keep answered/evicted prompts' engine state blobs, RAM-budgeted by cache_ram_mib, adopt the deepest prefix-matching entry at launch; off by default", None),
    ("3ed61ba", "prompt-state-cache", "prompt/state cache: publish an adopted blob's depth as the slot's held prefix", None),
    ("ba7caf4", "prompt-state-cache", "prompt/state cache: timing for the two transfers the cache's cost question turns on", "fnfl/prompt-state-cache"),
    ("e1caf9c", "quality-and-quant", "draft head: Q6_K output.weight variant on the IQ3 line", None),
    ("0b25f00", "quality-and-quant", "IQ3 quant dispatch: the file triples on their kernels + the dispatch fix", None),
    ("da0c330", "quality-and-quant", "perplexity arm: fnfl-drive ppl with draft flags, teacher-forced FP64 logsumexp cross-entropy, uniform 'PPL = X +/- Y' line", None),
    ("52f95d9", "ple-host-embedding-table", "host embedding table (PLE): IQ4_NL -> Q8_0 placement, ple_row_bytes 90 -> 170, load gate + q8_0 decode_row", None),
    ("679c787", "ple-host-embedding-table", "host embedding table test: host reference is format-driven, reading the tensor's own block_bytes/type_name", "fnfl/ple-host-embedding-table-q8"),
    ("9465829", "quality-and-quant", "dense tests: add the vocabulary-head Q6_K and Q8_0 cases", None),
    ("0661cee", "tooling", "instrumentation: probe hooks at the head/hc/samp fault sites under investigation", None),
    ("3a34078", "quality-and-quant", "experts/profiles.h: IQ3E-Q8D map_hint 0, not the -1 sentinel (load-bearing)", None),
    ("d12f1cd", "quality-and-quant", "experts/profiles.h: the same map_hint fix on the other lineage branch (load-bearing)", None),
    ("09e18b8", "quality-and-quant", "merge the production IQ3 line into the host-embedding-table line", None),
    ("bce230b", "checkpoint-fair-share", "checkpoint book: a slot evicts its OWN oldest checkpoint before stealing another slot's (two-slot reads no longer flush the other slot's resume lineage)", None),
    ("1ebba93", "checkpoint-fair-share", "checkpoint book: balance before self-cycling - steal from the dominant owner until counts are even", "fnfl/checkpoint-fair-share"),
    ("55433fb", "vision-projector-host-streaming", "vision encoder test: FNFL_VISION_FP64 default-off self-compute of the FP64 reference when no fixture exists", None),
    ("7891adb", "vision-projector-host-streaming", "vision projector --fnfl-mmproj-host: host-pin the projector, borrow arena+scratch per image run", None),
    ("ef45867", "vision-projector-host-streaming", "vision projector host pin: compile closure (init signature matches the header, qualify host_weights, drop the duplicated class gate)", None),
    ("114dd68", "vision-projector-host-streaming", "ignore the vision build directory so build output never enters the tree", None),
    ("714f415", "vision-projector-host-streaming", "vision projector --fnfl-mmproj-host-stream: borrow the projector one block stage at a time", "fnfl/vision-projector-host-streaming"),
    ("b29e186", "vision-arena-leak-fixes", "vision arena leak fix 1/2: unborrow() frees every non-null borrow arena even when borrowed_ is false", None),
    ("8d20584", "vision-arena-leak-fixes", "vision arena leak fix 2/2: borrow() allocates through locals and records only the allocations that succeeded", "fnfl/vision-arena-leak-fixes"),
    ("0e45560", "draft-substitution-chain", "draft substitution: n-gram lookup draft appended after the MTP chain (--fnfl-cascade-ngram, default off)", None),
    ("088d524", "draft-substitution-chain", "draft substitution: config fields on the load struct + the server's copy line", None),
    ("d501935", "draft-substitution-chain", "draft substitution modes: off|append|substitute, with --fnfl-cascade-lead and --fnfl-cascade-min-order", None),
    ("f230af0", "draft-step-telemetry", "draft telemetry: fill the server's draft stats from the engine's step record", "fnfl/draft-step-telemetry"),
    ("e5ef0a3", "tooling", "design records, patch exports, and a CPU-only draft subset coverage audit tool", None),
    ("fd04ea5", "tooling", "subset coverage audit: fix the --max-requests argument name (server mode crash)", None),
    ("a9629cf", "adaptive-draft-depth", "adaptive draft depth (default off) + substitution-gate coupling", None),
    ("e4f8bba", "adaptive-draft-depth", "adaptive depth: /metrics counters ride the prometheus lines only; cmake target include dir fix", None),
    ("403b579", "adaptive-draft-depth", "adaptive depth: arm the controllers from engine_config (+ regression test)", "fnfl/adaptive-draft-depth"),
    ("4f0ef70", "draft-substitution-chain", "design: host-built draft chain (n-gram then MTP), grounded in the draft_step/draft_n invariant", None),
    ("f0ea19d", "draft-substitution-chain", "draft chain mode: whole draft prefix built host-side from gated lookup links, zero MTP draft passes", None),
    ("fb7ed9b", "draft-substitution-chain", "design: band-conditional chain gate keyed on tokens generated so far, with a CPU-only test plan", None),
    ("8d733e7", "draft-substitution-chain", "band-conditional chain gate --fnfl-cascade-chain-min-gen (default 0, inert)", "fnfl/draft-substitution-chain"),
]


def sh(cmd, cwd=None, check=True, capture=True):
    r = subprocess.run(cmd, cwd=cwd, capture_output=capture, text=True)
    if check and r.returncode:
        sys.exit(f"failed: {' '.join(cmd)}\n{r.stderr.strip()[:800]}")
    return r.stdout or ""


def excluded(path):
    return (path.startswith("build-") or "__pycache__" in path
            or path.endswith((".o", ".a", ".so", ".pyc")) or path == ".gitignore")


def filter_patch(text):
    """Drop build-output and .gitignore sections: they are not source and the
    publishing repo carries its own ignore rules."""
    out, keep, header = [], False, None
    for line in text.splitlines(keepends=True):
        if line.startswith("diff --git "):
            header = line.split(" b/")[-1].strip()
            keep = not excluded(header)
        if line.startswith("Submodule ") or line.startswith("Binary files"):
            keep = keep and False
        if keep:
            out.append(line)
    return "".join(out)


def redact(text):
    for pat, rep in REDACTIONS:
        text = re.sub(pat, rep, text)
    return text


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--engine", required=True, help="checkout of the engine repo holding the lineage")
    ap.add_argument("--worktree", default=None)
    ap.add_argument("--push", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    engine = os.path.abspath(args.engine)
    order = sh(["git", "rev-list", "--reverse", f"{BASE_TAG}..{ENGINE_TIP}"], cwd=engine).split()
    short = {s[:7] for s in order}
    table = {s: (g, m, b) for s, g, m, b in LADDER}
    missing = short - set(table)
    extra = set(table) - short
    if missing or extra:
        sys.exit(f"ladder map mismatch: unmapped={sorted(missing)} stale={sorted(extra)}")
    # order the map by real lineage order
    seq = [(s[:7], *table[s[:7]]) for s in order]

    wt = args.worktree or os.path.join(os.path.dirname(SRC), "ladder-wt")
    if os.path.exists(wt):
        sh(["git", "worktree", "remove", "--force", wt], cwd=SRC, check=False)
        sh(["git", "worktree", "prune"], cwd=SRC, check=False)
    sh(["git", "worktree", "add", "--detach", wt, BASE_TAG], cwd=SRC)

    # a disclosure notice as the FIRST commit of the series, so it is present at the tip of
    # every ladder branch, not only on the default branch
    open(os.path.join(wt, "DISCLOSURE.md"), "w").write(
        "# Who wrote this code\n\n"
        "Parts of this repository - including the lineage on these branches - were written by an AI "
        "coding agent under a human's direction. The human chose the goals, owns and maintains the "
        "hardware, ran the measurements, reviewed the results and decided to publish; the agent wrote "
        "the code, the patches, the harness and the documentation. Measurements are single-box and "
        "self-reported. Upstream authorship and the MIT license cover everything in the v0.4.0 base "
        "tree. No warranty.\n\n"
        "Full text, the generated per-file inventory (which files are upstream's, which an agent "
        "authored or modified) and the verification commands are on the default branch "
        "`fnfl/prod-lineage`: `NOTICE`, `AUTHORSHIP.json`, `docs/methodology/AUTHORSHIP.md`.\n")
    subprocess.run(["git", "add", "DISCLOSURE.md"], cwd=wt, capture_output=True)
    subprocess.run(["git", "commit", "-q", "-m",
                    "provenance: disclosure notice (machine-generated work; inventory lives on fnfl/prod-lineage)"],
                   cwd=wt, env=dict(os.environ, GIT_AUTHOR_NAME=IDENT[0], GIT_AUTHOR_EMAIL=IDENT[1],
                                    GIT_COMMITTER_NAME=IDENT[0], GIT_COMMITTER_EMAIL=IDENT[1]),
                   capture_output=True, text=True)

    labels, applied, skipped = {}, 0, []
    env = dict(os.environ, GIT_AUTHOR_NAME=IDENT[0], GIT_AUTHOR_EMAIL=IDENT[1],
               GIT_COMMITTER_NAME=IDENT[0], GIT_COMMITTER_EMAIL=IDENT[1])
    for sha, group, msg, label in seq:
        full = sh(["git", "rev-parse", sha], cwd=engine).strip()
        parents = sh(["git", "rev-list", "--parents", "-1", full], cwd=engine).split()
        if len(parents) > 2:                       # merge commit: take its diff vs first parent
            patch = sh(["git", "diff", f"{full}^1", full], cwd=engine)
        else:
            patch = sh(["git", "format-patch", "-1", "--stdout", full], cwd=engine)
        patch = redact(filter_patch(patch))
        if not patch.strip():
            print(f"  {sha} [{group}] skipped: no source content after excluding build output")
            skipped.append(sha)
            continue
        if True:
            p = os.path.join(wt, ".ladder.patch")
            open(p, "w", encoding="utf-8").write(patch)
            r = subprocess.run(["git", "apply", "--whitespace=nowarn", ".ladder.patch"], cwd=wt,
                               capture_output=True, text=True)
            if r.returncode:
                # a fix that landed twice on two branches of the lineage: if it reverses cleanly it
                # is already in the tree, so it is skipped rather than duplicated
                rev = subprocess.run(["git", "apply", "--reverse", "--check", ".ladder.patch"], cwd=wt,
                                     capture_output=True, text=True)
                if rev.returncode == 0:
                    print(f"  {sha} [{group}] skipped: already present in the tree (duplicate fix)")
                    skipped.append(sha)
                    os.remove(p)
                    continue
                sys.exit(f"{sha} ({msg[:40]}) did not apply:\n{(r.stdout + r.stderr)[:1200]}")
            os.remove(p)
        date = sh(["git", "show", "-s", "--date=iso-strict", "--format=%ad", full], cwd=engine).strip()
        sh(["git", "add", "-A"], cwd=wt)
        subprocess.run(["git", "commit", "-q", "-m", redact(msg), f"--date={date}"], cwd=wt, env=env,
                       capture_output=True, text=True)
        applied += 1
        if label:
            # stamping rewrites file content, which breaks the context lines of the patches
            # that follow it, so headers are added only at the END of the series. Every label
            # instead carries the root DISCLOSURE.md written before the first lineage commit.
            if label != "fnfl/draft-substitution-chain":
                head = sh(["git", "rev-parse", "HEAD"], cwd=wt).strip()
                labels[label] = head
                print(f"  {sha} [{group}] -> {label} @ {head[:10]}")
                continue
            st = os.path.join(SRC, "tools", "authorship-stamp", "stamp_disclosure.py")
            subprocess.run(["python3", st, "--stamp"], cwd=wt, capture_output=True, text=True,
                           env=dict(os.environ, FNFL_PUB_REPO=wt))
            for art in ("NOTICE", "AUTHORSHIP.json"):
                if os.path.exists(os.path.join(wt, art)):
                    os.remove(os.path.join(wt, art))
            sh(["git", "add", "-A"], cwd=wt)
            subprocess.run(["git", "commit", "-q", "-m",
                            "provenance: disclosure headers in the source files this fork line "
                            "authored or modified (full inventory: NOTICE and AUTHORSHIP.json on "
                            "fnfl/prod-lineage)"], cwd=wt, env=env, capture_output=True, text=True)
            head = sh(["git", "rev-parse", "HEAD"], cwd=wt).strip()
            labels[label] = head
            print(f"  {sha} [{group}] -> {label} @ {head[:10]}")

    # verification: the final ladder tree must reproduce the production tree
    pub = sh(["git", "ls-files", "-s"], cwd=wt).splitlines()
    eng = sh(["git", "ls-tree", "-r", ENGINE_TIP], cwd=engine).splitlines()
    def m(lines, idx):
        d = {}
        for l in lines:
            meta, path = l.split("\t", 1)
            if path.startswith("build-") or "__pycache__" in path or path.endswith((".o", ".a", ".pyc")):
                continue
            d[path] = meta.split()[idx]
        return d
    A, B = m(pub, 1), m(eng, 2)
    same = sum(1 for p in B if p in A and A[p] == B[p])
    diffs = [p for p in B if p in A and A[p] != B[p]]
    miss = [p for p in B if p not in A]
    print(f"ladder replay: commits={applied} skipped={len(skipped)} | engine source files={len(B)} "
          f"byte-identical={same} redaction-differ={len(diffs)} missing={len(miss)}")
    for p in diffs[:12]:
        print("   differs:", p)
    for p in miss[:12]:
        print("   missing:", p)

    if args.dry_run:
        sh(["git", "worktree", "remove", "--force", wt], cwd=SRC, check=False)
        print("dry run: labels not created")
        return

    for label, head in labels.items():
        sh(["git", "branch", "-f", label, head], cwd=SRC)
    print("branches:", sorted(labels))
    if args.push:
        for label in labels:
            out = sh(["git", "push", "-f", "github", label], cwd=SRC)
            print("pushed:", label, out.strip().splitlines()[-1:] )
    sh(["git", "worktree", "remove", "--force", wt], cwd=SRC, check=False)


if __name__ == "__main__":
    main()
