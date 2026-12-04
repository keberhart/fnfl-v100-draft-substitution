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
   7  genuine conflicts (15 regions)           -> decided (see the merge decisions below); build and measurement pending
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

## The merge decisions (carried out 2026-12-04 on `fnfl/forward-carry-v0.5.0-wip`, local only)

Rule applied everywhere: **take upstream's structure** where v0.5.0 changed a data layout or an API,
**keep our feature** where it is additive.

| file | decision |
|---|---|
| `fn/fnfl.h` | `fnfl_step_result` carries both: `think_add/think_forced/think_extra` **and** `d/a/chain/chain_committed/chain_gated`. |
| `fn/runtime/runtime.h` | one `step()` signature carrying `after_draft, cascade_token, subst, chain, think` (all defaulted), plus upstream's `draft_level`/`think_cut`/`step_rest`. |
| `fn/runtime/runtime.cpp` | our cascade/adaptive arm block + the call passes `&x.think` as the last argument; `step_leave` runs upstream's thinking accounting **and** our draft/chain census + adaptive observers; both alone and joint lanes updated. |
| `fn/glue/fnfl_glue.cpp` | upstream's `think_of()` / `fnfl_think_utf8_entry()` kept beside our `fnfl_state_bytes/dump/adopt`; the step call carries the census out-params and then calls `think_of`. |
| `fn/runtime/prefill.h` | upstream's `std::vector<int32_t> ck_gdn_steps_` (their init sizes it) plus our `adopted_index_`, sized with the same book. |
| `fn/runtime/prefill.cpp` | **upstream's owner-partitioned checkpoint book wins outright** (see the finding below); upstream's entry validation and `size_t` indexing in `save()`; our `state_copy_out` keeps its `q` parameter (the merged body's redeclaration was a bug, fixed); our adopt path now bounds the entry with `book_.entries()` because upstream removed `pf_max_checkpoints`. |
| `fn/model/state.cpp` | our host placement kept (`PF1` host only in single-card mode) + `VIS1B`. Upstream un-gated `PF1`; we do **not** take that silently - our VRAM budget was measured with the gate in place, and un-gating moves checkpoint bytes onto the cards. |

### Finding worth telling upstream: our checkpoint fair-sharing fix is already theirs

v0.5.0 changed `checkpoint_book` to one book per owner with `per_owner` reserved entries
(`entry = owner * per_owner + k`, `owned()` guards the scan). That is structurally the fix our
checkpoint fair-sharing work made by eviction policy: an owner can no longer be starved by another
owner, because the entries are partitioned. So **the fair-sharing change should not be offered
against v0.5.0** without first re-testing whether the two-slot eviction it fixed still occurs under
the partitioned book. That is a measurement question, and it may delete one PR from the ladder.

## Build and host-test status (2026-12-04, carried tree)

Configure mirrors the production build (`gcc-13`/`g++-13`, `nvcc` with `CMAKE_CUDA_HOST_COMPILER=g++-13`,
`CMAKE_CUDA_ARCHITECTURES=70`, `-isystem <cudart 12.8>/include`, `CUDA_cudart_LIBRARY` pinned, Release,
`BUILD_SHARED_LIBS=ON`), then `nice -n 19 cmake --build build-carry -j40`:

- **Build exit 0, 100% of targets built, zero `error:` lines** in the log. Warnings: 8, all
  `-Wmissing-field-initializers` on `expert_profile::map_hint` - the same warning shape the production
  build emits.
- Only failure in the first pass was `llama-ui-assets` (`missing required asset(s):
  bundle[hash].js/.css, workbox[hash].js`): the prebuilt WebUI bundle is not in a fresh build directory.
  Seeding the three stub assets from the production build's `tools/ui/dist` fixed it. UI plumbing, not the merge.
- `llama-server` linked from the carried tree (`6f8abb80f8d1`; production binary is `50d9f463c38b` -
  different base tree, as expected).
- **Flag surface identical to production: 408 flags each, empty diff in both directions.** That is the
  cheap proof the carry dropped no feature: `--fnfl-cascade-ngram/-mode/-chain/-chain-min-gen/-lead/
  -min-order/-cap`, `--fnfl-adaptive-*`, `--fnfl-cascade-adaptive` and `--fnfl-pc` all exist on a v0.5.0 base.
- Host-only regression suites (they are `EXCLUDE_FROM_ALL`, so they must be built explicitly):
  `fnfl-chain-test` **93 pass / 0 fail**, `fnfl-adaptive-test` **1645 pass / 0 fail**,
  `fnfl-safety safety-test all` **PASS (0 of 11 cases failed, including the thinking-budget wire case)**,
  `fnfl-safety state-blob-test` **PASS (0 failures)** - our prompt-cache blob format, bounds and magic guards,
  `fnfl-safety pipe-test` **PASS**.

That is a compile, a link and a host-level test pass. It is **not** a run on the cards and **not** a
measurement.

## What a correct carry still needs (and what we will not fake)

1. Merge the 7 files. **Done** - 15 regions resolved, each decision recorded above and in the commit.
2. **Full build.** **Done** (`-j40`, exit 0, all targets, `llama-server` linked). A **smoke run on the
   cards** is not done: production is resident on both V100s, so loading the carried binary means pausing
   serving, which is the operator's call, not a background chore.
3. **Re-measure on the box.** Our headline numbers are v0.4.0-line numbers. v0.5.0 edits the same step
   path, so the draft-substitution gains - and whether the partitioned checkpoint book preserves the
   prompt-end resume behaviour - must be re-measured in paired windows before any number is quoted in a
   PR against v0.5.0.

2 is done; 3 is not, so the carried branch stays **local and unpublished** until it has run on the cards (or the
operator chooses to publish it as build-and-test-verified only). A pull request today
therefore targets the v0.4.0 lineage semantics, and `docs/methodology/UPSTREAM-PR-DRAFT.md` says so out
loud rather than hiding it.
