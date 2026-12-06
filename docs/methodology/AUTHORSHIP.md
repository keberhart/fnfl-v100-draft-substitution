# Authorship and provenance

Companion to `NOTICE` (root) and `AUTHORSHIP.json` (per-file). `NOTICE` and `AUTHORSHIP.json` are
**generated**, not maintained by hand: `tools/authorship-stamp/stamp_disclosure.py` computes them
from git. This file explains what they mean and what they do not mean.

## Short version

An AI coding agent wrote most of the code changes, all of the measurement harness, all of the
patch files, most of the documentation and every measurement record in this repository. A human
directed the work, owns and maintains the hardware, approved the runs, reviewed the numbers,
decided what to publish, and is the responsible party. We publish this fact because it changes how
you should read the claims here, and because we would rather you know than have to guess.

## How the file inventory is derived

Nothing in `AUTHORSHIP.json` is remembered or typed by hand. It is computed from three inputs:

| input | what it establishes |
|---|---|
| `refs/tags/v0.4.0` (upstream commit `2fc45b8`, "FNFL v0.4.0") | the files that are bitexploder's, carried verbatim |
| `patches/cumulative/*.patch` | the files our production lineage changed, as a replayable delta |
| this branch (`fnfl/prod-lineage`) | the files that exist here and did not exist at the base |

Classes produced: **upstream_verbatim** (1364 files), **fork_modified** (74), **fork_added** (214).
Disclosure headers are inserted only in source-shaped files among the last two classes - 75 files
(`.c .cc .cpp .h .hpp .py .sh .cmake CMakeLists.txt`). Data-shaped files (`results/` TSV and md5
records, JSON reports, `.patch` and `.diff` files, Markdown) are listed in the manifest instead,
because a comment in a checksum file or a patch file breaks the format a reader would use to check it.

Regenerate everything with:

```bash
git fetch --tags upstream                      # fetch upstream's tag objects
python3 tools/authorship-stamp/stamp_disclosure.py --stamp --check
python3 tools/authorship-stamp/verify_published_tree.py --engine <your engine checkout>
```

## Verified provenance (what the checks returned)

Recorded on 2026-12-04, with `--engine` pointed at the private build tree that builds the binary actually
serving production (see `AUTHORSHIP.json` `published_head` for the branch tip these numbers belong
to; they move only when the change set moves, not when documentation moves):

```
[1] upstream tag v0.4.0 == 2fc45b8: True | base tree == upstream v0.4.0 tree: True
[2] base+delta vs engine 3e637cf: checked=73 identical=54 differing=19   (the redaction-only set)
[3] published stamped files vs engine: identical_after_stripping_notice=44
    redaction_or_other=12 fork-only tooling (not in engine tree)=21 total_stamped=77
```

Whole-tree cross-check (same day, comparing a `v0.4.0` + cumulative-delta checkout against the
production engine tree file by file): 1,439 source files, **1,419 byte-identical**, 19 differing by
redaction strings only, 1 excluded (`.gitignore`). Build outputs (`build-*/`, `*.o`, `*.a`,
`__pycache__/`) are excluded from both sides because they are not source.

Plain reading of those lines:

- Our branch descends from **upstream's own commit**, not from a copy of it: `git log` from
  `v0.4.0` to our tip is our work, and upstream's history is shared, not paraphrased.
- Applying `patches/cumulative/` onto a clean `v0.4.0` reproduces the engine source we run,
  **54 of 73 files byte-identical**; the 19 exceptions are publication redactions (private
  hostnames, ports, scratch paths, internal path references in comments) - the list is in
  `AUTHORSHIP.json` under `redaction_only_differences_vs_engine`. No logic differs.
- In the published branch, stripping the 4-line disclosure header from each stamped file gives
  content byte-identical to the production engine for **44** files, 12 differ only by those same
  redactions, and 21 are publishing-only tooling that never existed in the engine tree.

## What the disclosure header in the code says

```
// fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
// In this fork line this file was authored or modified by an AI coding agent under human
// direction. Upstream authorship and the MIT license still cover everything not written
// here; measurements in results/ are single-box and self-reported. Not a warranty.
```

It is deliberately short and deliberately placed at the top of the file: if you open a file in this
fork line, the first thing you read is that an agent wrote or changed it.

## Where agent authorship is *not* the story

- **The hardware work is human.** Selecting and running a two-card V100 server, keeping it stable,
  and deciding which measurements were worth a second run were not agent decisions.
- **Two lineages here are third-party human work.** The pentacoxian/warabii llama.cpp patch line
  (our production server before the FNFL cutover) and the llama.cpp-mainline candidate program
  published under `patches/dossiers/` carry other authors' code; `docs/methodology/PATCH-INVENTORY-CONSOLIDATED.md`
  keeps those lineages separate on purpose so nothing is credited to us by accident.
- **Rejected work is included.** `docs/methodology/PATCH-INVENTORY-CONSOLIDATED.md` lists what we
  tried that did not work. An agent generating only the wins would be the least useful version of
  this repository.

## What we are explicitly not claiming

- That these results reproduce on your hardware. Most will not, unchanged.
- That the reconstruction of which patch belongs to which lineage is flawless. It was derived from
  launcher configs, dated snapshots and git history, and it is the kind of archaeology an LLM can
  get confidently wrong.
- That review happened at human line-by-line depth. It happened at the level of results, diffs and
  accepted/rejected decisions.

If any of that matters to your use of this code, verify it yourself with the commands above; that
is why they are in the repository.
