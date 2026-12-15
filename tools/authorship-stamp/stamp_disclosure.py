#!/usr/bin/env python3
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
"""Generate the machine-authorship disclosure for this repository.

Why this script exists in the repo: the disclaimer is not hand-written prose
about "some AI was involved", it is a computed inventory. Run it and you can see
exactly which files an AI agent authored or modified, which files are upstream
code verbatim, and which files carry a disclosure header.

    python3 tools/authorship-stamp/stamp_disclosure.py            # write manifest
    python3 tools/authorship-stamp/stamp_disclosure.py --stamp     # insert headers
    python3 tools/authorship-stamp/stamp_disclosure.py --check     # verify stamped set

Classification basis (all from git, nothing from memory):
  BASE  = commit tagged in AUTHORSHIP.json `base_commit` (upstream v0.4.0 tree by default; --base takes any
          upstream commit, e.g. refs/tags/v0.5.0 for the carried branch)
  DELTA = patches/cumulative/*.patch, the verified v0.4.0 -> production delta
          (AUTHORSHIP_DELTA_MODE=git drops the patch inventory and classifies purely base->HEAD, which is
          correct for a branch cut from a later tag; AUTHORSHIP_BASE_TREE / AUTHORSHIP_ENGINE_* relabel the
          manifest so it never claims a base it does not have)
  HEAD  = this branch
Classes:
  upstream_verbatim : present at BASE, unchanged since, not in DELTA
  fork_modified     : present at BASE and changed (in DELTA, or changed in HEAD)
  fork_added        : not present at BASE (written for this fork line)
Headers are inserted only in source-ish files (c/cc/cpp/h/hpp/py/sh/CMakeLists.txt)
that are fork_modified or fork_added. Data files (.tsv .md5 .json .gz .patch .diff
.md) are listed in the manifest instead, because a comment would corrupt checksum
files, patch files and machine-parsed records.
"""
import argparse, datetime, json, os, re, subprocess, sys

SRC = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))   # holds patches/cumulative
REPO = os.environ.get("FNFL_PUB_REPO") or SRC   # tree being stamped
BASE_DEFAULT = "refs/tags/v0.4.0"   # the real upstream commit (2fc45b8), our branch ancestor
UPSTREAM_TAG_COMMIT = "2fc45b8"
DELTA_GLOB = "patches/cumulative"
CODE_EXT = {"c", "cc", "cpp", "cxx", "h", "hpp", "hxx"}
COMMENT = {
    "c": "//", "cc": "//", "cpp": "//", "cxx": "//", "h": "//", "hpp": "//", "hxx": "//",
    "py": "#", "sh": "#", "txt": "#", "cmake": "#", "": "#",
}
MARK = "fnfl-lab machine-authorship notice"
SELF_ARTIFACTS = {"NOTICE", "AUTHORSHIP.json"}
NO_DATA = {".tsv", ".md5", ".sha256", ".json", ".gz", ".patch", ".diff", ".md", ".csv",
           ".png", ".jpg", ".svg", ".log"}


def git(*args, cwd=REPO):
    r = subprocess.run(["git"] + list(args), cwd=cwd, capture_output=True, text=True)
    if r.returncode:
        sys.exit(f"git {' '.join(args)} failed: {r.stderr.strip()}")
    return r.stdout


def ext(path):
    name = path.rsplit("/", 1)[-1]
    if name == "CMakeLists.txt":
        return "cmake"
    return name.rsplit(".", 1)[-1].lower() if "." in name else ""


def delta_paths():
    # git mode: classification comes purely from the base->HEAD diff, which is what a branch based on a LATER
    # upstream tag needs (the patch inventory describes the v0.4.0 delta and would mis-file files this branch
    # did not change against its own base).
    if os.environ.get("AUTHORSHIP_DELTA_MODE") == "git":
        return set()
    out = set()
    for name in sorted(os.listdir(os.path.join(SRC, DELTA_GLOB))):
        if not name.endswith(".patch"):
            continue
        for line in open(os.path.join(SRC, DELTA_GLOB, name), encoding="utf-8", errors="replace"):
            if line.startswith("diff --git "):
                out.add(line.split(" b/")[-1].strip())
    out.discard(".gitignore")          # publishing repo keeps its own ignore file
    return out


def classify(base, head):
    base_files = {p for p in git("ls-tree", "-r", "--name-only", base).splitlines() if p}
    head_files = {p for p in git("ls-tree", "-r", "--name-only", head).splitlines() if p}
    dl = delta_paths()

    modified = dl | {p for p in head_files & base_files if file_changed(base, head, p)}
    added = head_files - base_files
    verbatim = base_files - modified
    # the disclosure artifacts this script itself writes are not authored code; excluding them
    # keeps the counts stable every time the generator is re-run
    added -= SELF_ARTIFACTS
    modified -= SELF_ARTIFACTS
    return verbatim, modified, added, dl


def file_changed(base, head, p):
    a = git("rev-parse", f"{base}:{p}").strip()
    b = git("rev-parse", f"{head}:{p}").strip()
    return a != b


def header_lines(path):
    c = COMMENT.get(ext(path), "#")
    return [
        f"{c} {MARK} (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).",
        f"{c} In this fork line this file was authored or modified by an AI coding agent under human",
        f"{c} direction. Upstream authorship and the MIT license still cover everything not written",
        f"{c} here; measurements in results/ are single-box and self-reported. Not a warranty.",
    ]


def stamp(paths):
    n = 0
    for p in sorted(paths):
        e = ext(p)
        if e not in CODE_EXT and e not in {"py", "sh", "cmake"}:
            continue
        if os.path.splitext(p)[1].lower() in NO_DATA:
            continue
        full = os.path.join(REPO, p)
        if not os.path.isfile(full):
            continue
        data = open(full, "rb").read()
        text = data.decode("utf-8", errors="replace")
        if any(MARK in line for line in text.splitlines()[:12]):
            continue
        lines = text.split("\n")
        insert_at = 0
        if lines and lines[0].startswith("#!"):
            insert_at = 1
        header = header_lines(p)
        new = "\n".join(lines[:insert_at] + header + lines[insert_at:])
        open(full, "wb").write(new.encode("utf-8"))
        n += 1
    return n


NOTICE_BODY = """
## Who wrote this

A large part of the code, documentation, patch files and measurement records in this
repository was written by an **AI coding agent** (an autonomous LLM agent running on a
developer's machine), under human direction. The commits are authored as `fnfl-lab`.

**What the human did:** chose the goals and the hypotheses, provided and maintained the
hardware (a two-card Tesla V100 server), started and stopped the measurement runs, reviewed
the results, decided what was worth publishing, redacted private infrastructure details, and
chose to publish this at all. The human is the responsible party for this publication.

**What the agent did:** wrote and edited engine source code, wrote and ran the measurement
harness, produced the numbers in `results/`, reconstructed patch lineage from repository
history and launcher configs, wrote the documentation, and generated this notice and the
per-file disclosure headers.

## What that means for you, practically

1. **The numbers are single-box and self-reported.** Every measurement in `results/` came from
   scripts the agent ran on one specific machine (two Tesla V100 32 GB cards, PCIe, no NVLink,
   one model, specific quant files, specific build flags). They are reproducible-looking, not
   independently replicated. Treat them as a starting point, not as established fact.
2. **An LLM can state something plausible that is simply wrong.** Where a claim matters, this
   repo points at a file you can check instead of asking you to trust prose: `AUTHORSHIP.json`
   (which files an agent wrote or modified), `tools/authorship-stamp/verify_published_tree.py`
   (re-derives the provenance claims from upstream v0.4.0 and the engine tree), and
   `results/` for measurements.
3. **Attribution was reconstructed, not witnessed.** Lineage and patch authorship were derived
   from git history, launcher configs and dated snapshots. That reconstruction can contain
   errors. If you find one, open an issue: a machine-authored claim carries no human vouching.
4. **Upstream authorship is unchanged.** The MIT license and bitexploder's authorship cover
   everything in the v0.4.0 base tree. Disclosure headers were inserted only in the
   {headers} files this fork line authored or modified; data files (`results/` checksums,
   TSV records) and patch files are listed in `AUTHORSHIP.json` instead of carrying comments.
5. **No warranty.** This is experimental inference-engine work on a specific box. Do not treat
   it as safe for anything you care about not breaking.

Machine generated by `{generator}` on {stamp_utc}. Regenerate it, and the file inventory it
summarizes, with:

    git fetch --tags upstream
    python3 {generator} --check
"""


def write_notice(manifest):
    body = NOTICE_BODY.format(
        headers=manifest["counts"]["headers_added"],
        generator=manifest["generator"],
        stamp_utc=manifest["generated_utc"],
    )
    text = (
        "# NOTICE - machine-generated work in this repository\n\n"
        "Counts below are computed from git by the generator named at the bottom of this file; "
        "they are not hand-maintained.\n\n"
        f"- upstream {manifest['base_tag']} files carried verbatim: {manifest['counts']['upstream_verbatim']}\n"
        f"- files this fork line modified: {manifest['counts']['fork_modified']}\n"
        f"- files this fork line added: {manifest['counts']['fork_added']}\n"
        f"- files carrying a disclosure header: {manifest['counts']['headers_added']}\n"
        # the base label must be resolved from the base actually used: a branch cut from a later tag
        # (e.g. v0.6.0) must not print the v0.4.0 commit that the hardcoded default names
        f"- branch base (upstream commit): {manifest['base_commit']} = {git('rev-parse', manifest['base_commit'] + '^{commit}')[:7]}\n"
        + body
    )
    open(os.path.join(REPO, "NOTICE"), "w").write(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stamp", action="store_true")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--base", default=BASE_DEFAULT)
    args = ap.parse_args()

    head = git("rev-parse", "HEAD").strip()
    verbatim, modified, added, dl = classify(args.base, head)
    stampable = {p for p in (modified | added) if ext(p) in CODE_EXT | {"py", "sh", "cmake"}
                 and os.path.splitext(p)[1].lower() not in NO_DATA}

    if args.stamp:
        print(f"headers inserted: {stamp(stampable)}")
        head = git("rev-parse", "HEAD").strip()

    stamped = []
    for p in sorted(stampable):
        full = os.path.join(REPO, p)
        if os.path.isfile(full) and any(MARK in line for line in open(full, encoding="utf-8", errors="replace").read().splitlines()[:12]):
            stamped.append(p)

    manifest = {
        "generated_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
        "generator": "tools/authorship-stamp/stamp_disclosure.py",
        "base_commit": args.base,
        "base_tag": os.environ.get("AUTHORSHIP_BASE_TAG") or "v0.4.0",
        "base_tree": os.environ.get("AUTHORSHIP_BASE_TREE") or "upstream fnfl-v100 v0.4.0 (upstream tag v0.4.0, commit 2fc45b8)",
        "published_head": head,
        "engine_production_tip": os.environ.get("AUTHORSHIP_ENGINE_TIP") or "3e637cf",
        "engine_production_source_commit": os.environ.get("AUTHORSHIP_ENGINE_SOURCE_COMMIT") or "8d733e7",
        # upstream_verbatim is NOT enumerated: on a branch cut from a tag it is the whole tree (~1400 paths),
        # which turned a 1-file PR into a 1,500-line JSON file and defeated the point of a small PR. The count
        # is kept, and "everything not listed here is upstream's" is the same claim in fewer bytes.
        "classes": {
            "fork_modified": sorted(modified),
            "fork_added": sorted(added),
        },
        "counts": {
            "upstream_verbatim": len(verbatim),
            "fork_modified": len(modified),
            "fork_added": len(added),
            "headers_added": len(stamped),
        },
        "headers_added": sorted(stamped),
        "delta_files_excluded": [".gitignore"],
        # measured 2026-12-04 by applying patches/cumulative/ onto v0.4.0 and comparing
        # blob-by-blob against the production tree (1439 source files: 1419 identical, 19 here,
        # .gitignore excluded). Re-measure with: verify_published_tree.py --engine <engine>
        "redaction_only_differences_vs_engine": [
            "design/DESIGN.md",
            "design/patches/0001-J10-T5b-cascade-lookup-draft-after-the-MTP-chain-fnf.patch",
            "design/patches/0002-J10-T5b-cascade-fields-on-the-fnfl_config-load-struc.patch",
            "design/patches/C_full_vs_8d20584.diff",
            "design/patches/README.md",
            "design/report.json",
            "docs/J17-band-conditional-chain.md",
            "fn/fnfl.h",
            "fn/glue/fnfl_glue.cpp",
            "fn/runtime/adaptive_depth.h",
            "fn/runtime/cascade_ngram.h",
            "fn/runtime/prefill.cpp",
            "fn/runtime/prefill.h",
            "fn/runtime/runtime.h",
            "fn/runtime/state_blob.cpp",
            "fn/runtime/state_blob.h",
            "fn/runtime/target.h",
            "tools/adaptive-sim/sim.py",
            "tools/subset-audit/subset_audit.py",
        ],
        "disclosure_artifacts_excluded_from_counts": sorted(SELF_ARTIFACTS),
        "note": ("fork_added/fork_modified includes measurement records under results/ and patch files "
                 "under patches/; those are agent-generated data and carry no header because a comment "
                 "would corrupt checksums, patch format or machine-parsed records."),
    }
    out = os.path.join(REPO, "AUTHORSHIP.json")  # written into the tree being stamped
    open(out, "w").write(json.dumps(manifest, indent=1) + "\n")
    write_notice(manifest)
    print(f"wrote AUTHORSHIP.json  {json.dumps(manifest['counts'])}")
    if args.check:
        missing = sorted(stampable - set(stamped))
        print(f"stampable={len(stampable)} stamped={len(stamped)} unstamped={len(missing)}")
        for p in missing[:20]:
            print("  unstamped:", p)


if __name__ == "__main__":
    main()
