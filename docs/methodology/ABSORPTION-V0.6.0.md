# ABSORPTION-V0.6.0 — which of this fork's patches are already in the upstream mainline

Method (reproducible): upstream squashes every release into one commit, so this is a **tree-vs-tree**
comparison, never a branch merge — `merge-base(v0.6.0, our 0.5.0 line) = v0.1.0`. For each feature:
symbol census with `git grep -c -F -e <symbol> refs/tags/v0.6.0 -- fn common tools`, a file diffstat, and
reading the upstream code wherever presence is claimed. Verdicts: ABSORBED / ABSORBED-DIVERGED /
OURS-ONLY / THEIRS-ONLY.

```
git fetch --tags                      # in a clone of upstream
git grep -c -F -e cascade_mode refs/tags/v0.5.0 -- fn   # 0 hits
git grep -c -F -e cascade_mode refs/tags/v0.6.0 -- fn   # present
```

## Headline

**v0.5.0 carried no draft-chain code at all; v0.6.0 carries the whole subsystem, with this fork's own
rung labels still inside upstream's comments** — `common/arg.cpp` help text reads `FNFL (J10-T5b/J14)`,
`FNFL (J10-C/J14)`, `FNFL (J14)`; `common/common.h` comments say `cascade_ngram = 4  // F16P4 (s6/s8)`
and `cascade_mode = 3 // F16P4 (s6/s8)`. Upstream's release notes credit the speculative-draft and
state-cache work to `@keberhart`, and upstream adopted our canonical flag spellings (the old spellings
survive as deprecated aliases — our s10 law).

## Per-patch verdict

| our patch (0.5.0-era rung) | state in upstream v0.6.0 | evidence |
|---|---|---|
| s1 engine state blob + RAM state cache | ABSORBED (rewritten in upstream's own style) | upstream has `fn/runtime/state_blob.cpp`, `state_cache.{cpp,h}` + test + a new `ck_pool`; labels it `F16P3 (s1, --fnfl-state-cache)`; `--fnfl-state-cache` present |
| s2 PLE host embedding table, IQ4_NL → Q8_0 + IQ3 dispatch fix | PRESENT, semantics ours to re-verify | `ple_row_bytes` 9 hits upstream (12 ours); `--fnfl-ple-table` / `--fnfl-ple-warm` present; upstream's table describes *their* asset format, so this branch carries r11–r13 |
| s3 expert-profile map_hint | OURS-ONLY (renamed surface upstream) | `map_hint` 0 hits in v0.6.0 (15 in our 0.5.0 line); upstream `profiles.h` differs — re-verify before re-landing |
| s4 vision projector host pin + streaming | ABSORBED (credited @keberhart) | `--fnfl-mmproj-host`, `--fnfl-mmproj-host-stream`, `--fnfl-mmproj-host-chunk` in v0.6.0 `arg.cpp`; new `fn/vision/borrow.{cpp,h}` |
| s5 vision borrow-arena leak fixes | ABSORBED-DIVERGED | `unborrow` 11 hits upstream (15 ours) |
| s6 draft-step telemetry + substitution modes off/append/substitute | ABSORBED | modes off/append/substitute/chain in v0.6.0 `arg.cpp` + Prometheus draft-acceptance counters |
| s7 adaptive draft depth + draft-subset coverage audit tool | ABSORBED | `fn/runtime/adaptive_depth.{h,test}` + `tools/adaptive-sim/{sim,gen_test}.py` (new upstream) |
| s8 host-built draft chain (mode 3) + generation-count band gate | ABSORBED | `chain_mode` in `runtime.cpp`; new upstream `cascade_chain.{h,test}` |
| s9 provenance headers | publishing lane, not upstream | this branch stamps its own (`NOTICE`, `AUTHORSHIP.json`) |
| s10 canonical flag names (`--fnfl-draft-chain-*`, `--fnfl-draft-depth-*`) | ADOPTED upstream | `--fnfl-draft-chain-depth` 9 hits, `--fnfl-draft-chain-mode` 9, `--fnfl-draft-depth-max` 5; `--fnfl-cascade-*` kept as deprecated aliases |
| PR0a configure-time CUDA-runtime-header guard | PRESENT verbatim in the tag | upstream README "Build guards & defaults … contributed by @keberhart, #6 & #7"; PR #6 stays open upstream as a courtesy, closing it loses nothing |
| PR0b UI-assets-optional (a failing embedded-UI asset tree is fatal only when an embedded UI was asked for) | PRESENT verbatim in the tag | same; PR #7 open as a courtesy |
| PR0c server UI-knob forwarding (held upstream) | still the only carrier of its fix | keep open |
| experts ladder widened to the production formats + staged placement table | **OURS-ONLY** | `experts_ladder.cu` differs +203/−45 against the tag; the staged table is our prompt-tune artifact → this branch's r7–r10 |
| draft-chain veto + cycle brake (anti-loop pair) | **OURS-ONLY** | `cascade_veto` 0 upstream / 41 in our tree; `cascade_cycle_brake` 0 upstream / 26 → this branch's r1–r3 |
| engine/HTTP node placement witness | **OURS-ONLY** | `--fnfl-engine-node` / `--fnfl-http-node` absent from v0.6.0 `arg.cpp` → r5 |
| two-card completion-wait backoff | **OURS-ONLY** | `--fnfl-wait-backoff` absent upstream → r4 |
| `--threads-http` settings-line witness | **OURS-ONLY** | `--threads-http` exists upstream (1 hit) but is not witnessed on the settings line → r6 |

## THEIRS-ONLY (upstream's own work that our 0.5.0 line does not have)

- KV memory diet: `--fnfl-draft-kv-format` and `--fnfl-index-format` (12 hits each upstream, 0 ours) —
  Q8 draft KV, F16 index, 16-cell ring, VMM tails. This is where part of the 0.6.0 VRAM gain comes from.
- IQ3_XXS expert-pair support in `profiles.h` (+41-line region) and the newer experts codec era.
- Vision changes: 16-image limit, splice alignment, vision size regions.

## Consequence for the carry shape

A full replay of our 0.5.0 ladder onto v0.6.0 was measured and **rejected**: byte-replay of all 19
ladder-era commits onto the tag fails (`git apply --reverse --check` per commit) because upstream
rewrote the same regions (new `fn/runtime/ck_pool`, rewritten `runtime.cpp`, new experts codec era).
The machinery is already upstream, so a replay would buy only re-conflict risk. What this branch does
instead: adopt upstream's base, re-land only the ours-only deltas semantically, and re-prove each with
its own CPU test plus a paired measurement window.
