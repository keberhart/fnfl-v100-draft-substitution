# Upstream pull request - ready-to-paste text

Head branch: `keberhart/fnfl-v100-draft-substitution : fnfl/draft-substitution-chain`
Base branch: `bitexploder/fnfl-v100 : main`
Merge base: `2fc45b8` (your `v0.4.0` tag), so GitHub's three-dot diff shows **only our 36 commits /
73 source files** - none of your v0.5.0 work appears as a deletion. Expect GitHub to report the
merge as conflicted in 7 files; the reason and our plan are in the body.

---

## Title

```
Draft substitution: replace paid MTP draft passes with host-built chains (+ prompt cache, host-streamed vision projector, VRAM leak fixes)
```

## Body

```markdown
### What this is

Our production line of FNFL, diverged at your `v0.4.0` tag (`2fc45b8`), running on a two-card
Tesla V100 32 GB box (PCIe, no NVLink, layer-split, ~376k context, one model). Every change here
started as a measurement problem on that box, and every claim below points at a file in this repo
rather than asking you to take it on faith.

The headline feature is **draft substitution**: n-gram lookup tokens that either append after the
MTP draft chain, substitute into the chain's last draft slot, or - in chain mode - build the whole
draft prefix host-side so a step pays **zero** MTP draft passes. All modes are default-off flags.

### Measured on our box (paired windows, same build, alternating arms)

| comparison | mid band | deep band |
|---|---|---|
| ungated chain drafting vs a fixed 3-of-1 draft gate | +9.98 (t+4.9) | +4.84 (t+6.7) = 1.84% of a soak cycle |
| ungated vs gated soak-cycle wall time | 12.26% shorter | - |
| fixed gate's protection value | no real cost avoided in 3 paired repeats | - |
| chain drafting vs **no** substitution (paid MTP drafting), on the carried v0.5.0 base | tg1k +24.3%, acceptance +22.9%, chain wall -7.6%, prefill and VRAM unmoved | one paired window |

These are two different axes and should not be read as the same quantity. The `+9.98 / +4.84` and
`12.26%` rows compare **ungated chain drafting against a fixed 3-of-1 draft gate** (both arms substituted).
The last row compares **substitution against no substitution** and was measured on a binary built from your
`v0.5.0` tag with our 73-file delta merged, so it is the number a reviewer sitting on `main` can in principle
reproduce on their own tag. All of them are single-box and self-reported.

The raw window records are in `results/`, the harness that produced them is `tools/window-harness/`
and `tools/harness/`, and the ledger - including what we tried that did **not** work - is
`docs/methodology/PATCH-INVENTORY-CONSOLIDATED.md`.

### What is in the diff

> Flag spellings below are the canonical ones (rename merged 2026-12-06, ladder rung s10; the old
> `--fnfl-cascade-*` / `--fnfl-adaptive-*` / `--fnfl-pc` spellings remain as deprecated aliases - see
> NAMING.md). The already-submitted PR0a/0b are CMake-only and carry no flag names.

- **draft substitution chain** - `--fnfl-draft-chain-ngram`, `--fnfl-draft-chain-mode off|append|substitute`,
  `--fnfl-draft-chain-lead`, `--fnfl-draft-chain-min-order`, `--fnfl-draft-chain-min-gen` (default 0, inert)
- **prompt/state cache** - `--fnfl-state-cache`: engine state blob dump/adopt at the C API, RAM-budgeted
  server prompt cache (`cache_ram_mib`), adopted depth published as the slot's held prefix
- **checkpoint fair sharing** - a slot evicts its own oldest checkpoint before stealing another
  slot's; balance before self-cycling
- **host-streamed vision projector** - `--fnfl-mmproj-host`, `--fnfl-mmproj-host-stream`,
  `FNFL_VISION_FP64`, plus the borrow/unborrow VRAM leak fixes
- **host PLE embedding table** (IQ4_NL -> Q8_0), IQ3 quant dispatch fixes, default-off adaptive draft
  depth, draft-step telemetry, a CPU-only draft subset coverage audit tool

Internal codenames (J10-J17, Route B, U1, P1a-P1d, W-series) are only in
`docs/methodology/NAMING.md`; branch and feature names describe what the code does.

### How to review it feature by feature

`fnfl/prod-lineage` carries the lineage as a few large commits. I also published a **ladder** of
feature branches, each a real, buildable state in the order the work actually happened:

`fnfl/prompt-state-cache` -> `fnfl/ple-host-embedding-table-q8` -> `fnfl/checkpoint-fair-share` ->
`fnfl/vision-projector-host-streaming` -> `fnfl/vision-arena-leak-fixes` -> `fnfl/draft-step-telemetry`
-> `fnfl/adaptive-draft-depth` -> `fnfl/draft-substitution-chain`

`git diff <previous>..<next>` is one feature's delta. Details and the replay tool:
`docs/methodology/LINEAGE-LADDER.md`. For a one-file view, `patches/cumulative/` applies cleanly to a
`v0.4.0` checkout and reproduces our tree: 1,431 of 1,439 source files byte-identical, 7 differing by
redaction strings only, `.gitignore` excluded. `patches/features/` splits the same work into 12
per-feature dossiers.

### Please read before merging: this is a v0.4.0-line lineage, and it conflicts with v0.5.0

I ran a mechanical forward-carry of our 73 changed files onto your `v0.5.0`:

- 32 files you never touched (take ours verbatim), 11 clean 3-way merges, 23 pure additions
- **7 files genuinely conflict** (`fn/fnfl.h`, `fn/runtime/runtime.{h,cpp}`, `fn/glue/fnfl_glue.cpp`,
  `fn/runtime/prefill.{h,cpp}`, `fn/model/state.cpp`) because your GLFL16 thinking-budget work and
  our draft-substitution work edited the same functions - notably the checkpoint selection rule in
  `prefill.cpp`, where both sides rewrote the same function differently.

I am **not** going to hand you a guessed merge. The carry plan and the file-by-file conflict notes are
in `docs/methodology/FORWARD-CARRY-V0.5.0.md`. The carry has since been resolved, built at `-j40`, and
**run on our cards against the build that serves us today**, in a binary-pair window with byte-identical
configs. What that run found, in the parts that matter to you:

- The carried tree boots our live shape **only after** taking upstream v0.5.0's placement of the checkpoint
  books in pinned host memory. Our `(single && PF1)` gate was sized for ONE shared book of 8 checkpoints;
  v0.5.0 gives each slot its own book of `prefill_checkpoints_per_slot(n_cells)` entries - 33 a slot at our
  pool, so 2 slots x 33 = 66 books x 59.1/59.1 MiB = 7.623 GiB - and held on the cards that starves the
  prefill arena: `cudaMalloc of 1285944576 bytes on device 0: out of memory`. Dropping the pool a whole
  16384-cell rung did not help. Upstream's placement is what makes the shape fit on 2x32 GiB, and it leaves
  more room: `1.514 / 1.436 GiB` free against our prod build's `1.067 / 0.989 GiB`.
- With that taken, the carried build matches our prod build **inside ~1% on every throughput and acceptance
  rail**, boots ~9 s slower, and uses ~440 MiB less VRAM per card.
- **Draft substitution re-measured on the v0.5.0 base**, in a flag-pair window on the carried binary (live
  ungated chain-3 vs cascade off, i.e. the paid MTP draft passes at `--fnfl-spec-d 3`): decode
  `308.11` vs `247.81` tokens/s (**+24.3%**), acceptance `2.592` vs `2.109` (**+22.9%**), chain verification
  wall `-7.6%`, prefill and VRAM unmoved. Recorded against us: the chain arm's minimum-concurrency rail came
  in 13.0% lower, and boot is 6 s slower.
- Still open, and not claimed: the big-context checkpoint **resume** answers differently on the two builds -
  our prod build resumed a 57,271-token return from rung 49152 (`8161 tokens processed (57270 kept by the
  shell, 43 new; 2.517 s)`) while the carried build reported 1-token steps from shallow rungs. That is a
  difference in what the engine did, not a speedup, and the carried branch stays unpublished until it is
  either explained or stated in the branch itself.

**Option (b) now exists.** The carried branch is published: `fnfl/draft-substitution-chain-on-v0.5.0`
(head `bc113d6`), cut from your `v0.5.0` tag (`765d857`), 74 files, built at `-j40`, host suites green, run on our
cards against the build that serves us today. Compare it against your tag here:

```
https://github.com/bitexploder/fnfl-v100/compare/v0.5.0...keberhart:fnfl-v100-draft-substitution:fnfl/draft-substitution-chain-on-v0.5.0
```

Read its `docs/methodology/CARRY-V0.5.0-OPEN-QUESTIONS.md` before judging it. The short version: it makes **no
long-context resume claim**. Our v0.4.0-line build resumed a 57,271-token return from rung 49152
(`8161 tokens processed (57270 kept by the shell, 43 new; 2.517 s)`); the carried build reported 15 shallow resumes
(rungs 99 / 104 / 157, one new token each) and no large resumed prefill at all. The leg timer's `2,517 s` against
`188 ms` is **not** a 13x improvement - the two numbers are different kinds of work. Where the carried build did win
in the expected shape is a small return leg: 89 ms returning from a rung and processing 1 new token, against 166 ms
re-evaluating all 156 tokens. We do not yet know why the deep rung is not chosen, and the doc says so rather than
guessing in the code.

So the three ways to review this remain: (a) merge this PR as a v0.4.0-line lineage, (b) review the carried branch
against `v0.5.0` with its open questions stated, or (c) review it feature by feature from the ladder, one small PR at
a time.

### Authorship disclosure (please hold us to this)

Most of this code - and all of the harness, the patch files, the documentation and every number in
`results/` - was **written by an AI coding agent under a human's direction**, not handwritten by a
human programmer. The human chose the goals, owns and maintains the hardware, ran the measurements,
reviewed the results and decided to publish; the agent wrote the code and the prose. `NOTICE` and
`AUTHORSHIP.json` (generated from git: 1,364 files are yours, verbatim; 74 modified; 214 added) and a
four-line header in each of the 75 touched source files say the same thing at the point of contact
with the code. The measurements are single-box and self-reported; treat them as a starting point, not
as established fact. If something here is wrong, please say so - a machine-authored claim carries no
human vouching behind it.

### License and attribution

Your MIT license and authorship cover everything in the `v0.4.0` base tree; nothing in this PR claims
it. No model weights, quantized GGUF files or build outputs are included. No credentials, hostnames
or ports are included (a pre-commit gate enforces that; the publication redactions are listed in
`patches/README.md`).

### Co-existing forks

Two other forks are solving overlapping problems: `apschaefer/fnfl-v100-cpuvision-ablit` (host-CPU
vision encoder - an independent answer to the same headroom problem we attacked from the projector
side) and `random25252/fnfl-v100` (IQ3_S support and GPU-to-GPU write-collapse fixes, +13% decode on
X299). Worth cross-reading before either of us locks in a vision-host design.
```

---

## If you open the other two instead

Same shape, smaller diff, base `main`:

- `fnfl/prompt-state-cache` -> title: `Prompt/state cache: engine state blob dump/adopt + RAM-budgeted server prompt cache (--fnfl-pc)` - 8 commits, the earliest and most independent feature in the ladder, no dependency on the draft work.
- `fnfl/vision-projector-host-streaming` -> title: `Host-pinned, block-streamed vision projector (--fnfl-mmproj-host[-stream]) + borrow/unborrow VRAM leak fixes` - note that its ladder branch also carries the leak-fix commits, so say so in the first line.
