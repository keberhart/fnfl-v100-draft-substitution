# Patch layout

Three ways to consume the same work, from most authoritative to most readable:

| path | what it is | verified? |
|---|---|---|
| `cumulative/lineage-source-delta-v0.4.0-to-prod-tip.patch` | **One replayable delta** covering our entire lineage: upstream tag `v0.4.0` (`2fc45b8`) -> our production lineage tip (engine tree of `3e637cf`, source commit `8d733e7`) | applied onto a clean `v0.4.0` checkout, blob-by-blob against the production tree: **1,419 of 1,439 source files byte-identical, 19 differ by redaction strings only** (listed below), **1 excluded** (`.gitignore` - the publishing repo keeps its own) |
| `features/<name>/*.patch` | Per-feature dossiers (11 features) for review and selective adoption | individually applicable only where a feature has no cross-feature prior; see `docs/methodology/NAMING.md` for the dependency story |
| `lineage/00NN-*.patch` | The chronological history of the lineage, code-only | **reading aid, not a replay script**: the lineage is not linear (it contains a merge, and one fix landed twice on two branches), so replaying this series onto `v0.4.0` conflicts partway |

## How to apply

```bash
git clone https://github.com/bitexploder/fnfl-v100 fnfl && cd fnfl
git checkout v0.4.0
git apply /path/to/lineage-source-delta-v0.4.0-to-prod-tip.patch
```

Feature dossiers apply onto `v0.4.0` in the numbered order inside each dossier; features that build
on each other (draft substitution -> chain -> band gate; projector host-pin -> streaming -> leak
fixes) must be applied in the order given in `docs/methodology/NAMING.md`.

## The branch carries the code, not only the patches

`fnfl/prod-lineage` is `git log` from upstream's own `v0.4.0` commit (`2fc45b8`) through our work,
so a clone-and-build of that branch builds the engine we actually run - you do not have to apply
the cumulative delta yourself. `cumulative/` is still the reviewable one-file view of the same
change set, and it is what the verifier replays.

Check it rather than trusting this table:

```bash
git fetch --tags upstream
python3 tools/authorship-stamp/stamp_disclosure.py --check
python3 tools/authorship-stamp/verify_published_tree.py --engine <checkout of the production engine>
```

Recorded output (2026-12-04): `[1] True` (branch base is upstream's `v0.4.0` commit, tree hash
identical), `[2] checked=73 identical=54 differing=19`, `[3] identical_after_stripping_notice=44 redaction_or_other=12 fork-only_tooling=21 total_stamped=77`, and the whole-tree check `1,439 source files / 1,419 byte-identical / 19 redaction-differ / 1 excluded`. The 4-line disclosure header described in `docs/methodology/AUTHORSHIP.md` is the only content difference in the 44.

## What is deliberately excluded

Build outputs and generated artifacts (`build-*/`, `*.o`, `*.a`, `__pycache__/`, `*.pyc`) are not
published: they are not source. Model weights and quantized GGUF files are never in git.

## Publication redactions (the 7 differing files)

Public copies differ from our internal ones only in strings that identify our private
infrastructure — branch codenames in comments, a `--server` help-text example port, and a scratch
path in a JSON metadata field: `fn/runtime/state_blob.h`, `fn/runtime/state_blob.cpp`, `tools/subset-audit/subset_audit.py`,
`design/report.json`, `design/DESIGN.md`, `design/patches/0001-*`, `design/patches/0002-*`.
No logic differs. See `docs/methodology/NAMING.md` for how our internal codenames map to the
published feature names.
