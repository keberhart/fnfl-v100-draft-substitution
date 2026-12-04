# Forward-carry status: our lineage onto upstream v0.5.0

Our line diverged at upstream `v0.4.0` (`2fc45b8`). Upstream has since published `v0.5.0`
(`765d857`). To offer our work as a pull request that upstream can actually merge, the lineage has
to be carried onto `v0.5.0`. This is the honest state of that work, produced by
`tools/forward-carry/carry.py` (per-file 3-way merge: base = v0.4.0, ours = v0.5.0, theirs =
production; never hunk replay).

```
73 lineage files:
  32  upstream did not touch the file          -> production content, verbatim
  11  clean 3-way merges                       -> upstream's new work + ours, no decisions needed
  23  pure additions by our lineage            -> copied
   7  genuine conflicts (15 regions)           -> need a decision, a build, and a measurement
```

Clean merges already cover: `common/arg.cpp`, `common/common.h`, `fn/CMakeLists.txt`,
`fn/kernels/samp/samp.cu`, `fn/loader/run_load.cpp`, `fn/model/state.h`, `fn/runtime/target.h`,
`fn/tools/fnfl_drive.cpp`, `tools/server/server-common.h`, `tools/server/server-context.cpp`,
`tools/server/server-task.cpp`.

## The 7 conflicted files, and why they conflict

Upstream's v0.5.0 added the GLFL16 **thinking budget** (reasoning-token accounting, `think_add` /
`think_forced` / `think_extra`, `think_cut`, `step_rest`) in exactly the functions where this line
added **draft substitution** (cascade token, substitution hook, chain hook, draft/chain census). Both
sides edited the same text.

| file | regions | what must be decided |
|---|---|---|
| `fn/fnfl.h` | 1 | `fnfl_step_result` needs both field sets: upstream's `think_add/think_forced/think_extra` **and** our `d/a/chain/chain_committed/chain_gated`. Additive; low risk. |
| `fn/runtime/runtime.h` | 1 | `step()`'s signature: upstream appends `const fn::think::tracker *`, we append `cascade_token`, `subst`, `chain`. Also upstream declares `draft_level`/`think_cut`/`step_rest`, which our side does not have. A single signature must carry all of them. |
| `fn/runtime/runtime.cpp` | 5 | the hot path. Upstream calls `runtime::step(..., &x.think)` and does thinking-budget bookkeeping per emitted token; we call it with cascade/subst/chain arguments, re-arm adaptive controllers, and write draft/chain census instead. Both bodies must coexist; the ordering of census vs budget accounting is a semantic choice. |
| `fn/glue/fnfl_glue.cpp` | 2 | upstream adds `think_of()` + `fnfl_think_utf8_entry()` and calls `think_of` after each step; we add the `fnfl_state_*` blob API and extend the step call with census outputs. Additive, but the step call line is shared. |
| `fn/runtime/prefill.cpp` | 4 | **the hard one.** Upstream rewrote the checkpoint selection rule (empty / oldest / prompt-end keep rule); we rewrote the *same function* for fair sharing (owner-first eviction, dominant-owner balance). Also upstream's `prefiller::save()` vs our split `state_copy_out()` + `save()`, and the `ck_gdn_steps_` write that our version moved. |
| `fn/runtime/prefill.h` | 1 | `ck_gdn_steps_` as `std::vector` (upstream) vs fixed array + `adopted_index_` (ours). Pick the array, keep both features. |
| `fn/model/state.cpp` | 1 | `host_class()`: upstream ignores `single`; we gate `prefill checkpoints (PF1)` on `single` and add `vision host weights (VIS1B)`. Take ours, verify it does not undo whatever upstream's change was for. |

## What a correct carry needs (and what we will not fake)

1. Merge the 7 files by hand, keeping both features' semantics.
2. **Build it.** A merged C++ file that does not compile is not a contribution; the build has to be
   clean before a PR exists.
3. **Re-measure on the box.** Our headline numbers were measured on the v0.4.0 lineage. v0.5.0
   changes the same step path, so the draft-substitution gains must be re-measured in paired windows
   against the carried tree before any number is quoted in a PR against v0.5.0.

Until 2 and 3 are done, the WIP merge (`fnfl/forward-carry-v0.5.0-wip`, with conflict markers left
intact) stays **local and unpublished**. A pull request today therefore targets the v0.4.0 lineage
semantics, and `docs/methodology/UPSTREAM-PR-DRAFT.md` says so out loud rather than hiding it.
