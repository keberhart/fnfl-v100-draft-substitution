# Lineage ladder: reviewable branches, one per feature

> Note (2026-12-06): flag spellings in this dated record are pre-rename. `--fnfl-cascade-*` / `--fnfl-adaptive-*` / `--fnfl-pc` are now the canonical `--fnfl-draft-chain-*` / `--fnfl-draft-depth-*` / `--fnfl-state-cache` (ladder rung s10); the old spellings remain deprecated aliases - see docs/methodology/NAMING.md.


`fnfl/prod-lineage` carries the whole production line as a handful of large commits. Honest, but
hard to review feature by feature. These branches replay the same work as the **real commit series**
- one commit per measured step, in the order it actually happened - starting from upstream's own
`v0.4.0` commit (`2fc45b8`), and label a branch at each feature boundary:

| branch | what its tip adds | ladder commits from `v0.4.0` |
|---|---|---|
| `fnfl/prompt-state-cache` | state blob wire format, engine dump/adopt at the C API, `--fnfl-pc` server prompt cache (RAM-budgeted), adopted-blob depth plumbing, transfer timing (plus 2 build-portability commits at the start of the lineage) | 8 ladder commits |
| `fnfl/ple-host-embedding-table-q8` | host embedding table IQ4_NL -> Q8_0, `ple_row_bytes` 90 -> 170, format-driven host reference in the test | 13 |
| `fnfl/checkpoint-fair-share` | a slot evicts its own oldest checkpoint before stealing another slot's; balance before self-cycling | 18 |
| `fnfl/vision-projector-host-streaming` | `--fnfl-mmproj-host`, its compile closure, `--fnfl-mmproj-host-stream` block-stage borrowing, `FNFL_VISION_FP64` test knob | 22 |
| `fnfl/vision-arena-leak-fixes` | `unborrow()` frees every non-null arena; `borrow()` records only successful allocations | 24 |
| `fnfl/draft-step-telemetry` | the server's draft stats filled from the engine's step record | 28 |
| `fnfl/adaptive-draft-depth` | default-off adaptive draft depth + substitution-gate coupling, `/metrics` fix, controller arming fix | 33 |
| `fnfl/draft-substitution-chain` | n-gram lookup draft after the MTP chain, substitution modes, host-built chain mode, band-conditional gate | 43 (tip) |

**Every tip is a state this project actually built and ran** (a prefix of the real history), so each
branch is a buildable review point, and `git diff <previous label>..<label>` is that feature's diff
alone - which is what a reviewer, or a pull request, should look at.

Every ladder branch also carries `DISCLOSURE.md` at its root: it is the **first commit** of the
series, so the "who wrote this" notice is present wherever you land. Per-file disclosure headers are
added at the **end** of the series (on `fnfl/draft-substitution-chain` and `fnfl/prod-lineage`),
because stamping mid-series would change file content and break the context lines of the patches
that follow.

## How they are built (auditable, not asserted)

```bash
python3 tools/lineage-ladder/build_ladder.py --engine <checkout of the engine repo> [--push]
```

For each commit of the real lineage, oldest first: export it, drop build-output and `.gitignore`
sections, apply the publication redaction pass, commit it under the `fnfl-lab` identity with a
**fresh, descriptive message** (no internal commit message is reused verbatim; internal codenames
stay in `NAMING.md`), and label the branch when a feature ends there. Commit dates follow the
original chronology.

Recorded result (2026-12-04): 36 commits replayed, 4 skipped - 2 were build-output/`.gitignore`
-only commits, 2 were the same `map_hint` fix that landed twice on two branches of the lineage
(detected by a clean reverse-apply check, so it is not duplicated). Against the production tree:
**1,439 source files, 1,419 byte-identical, 19 differing by redaction strings only, 1 excluded**
(`.gitignore`). Gate over each branch's full history: 0 hits for private hosts, ports, identities or
internal paths, and 0 build-output files.

## Redaction note

Both the ladder and the publication tree use the same redaction pass, which also rewrites internal
internal build-tree and notes directory references inside code comments and design records to `<internal-notes>`
(53 files corrected on 2026-12-04). Ladder tip and `fnfl/prod-lineage` are byte-identical on the
engine source.
