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
  (Spellings as measured then; since the 2026-12-06 rename (s10) these are deprecated aliases of the
  canonical `--fnfl-draft-chain-*` / `--fnfl-draft-depth-*` / `--fnfl-state-cache` - see NAMING.md.)
- Host-only regression suites (they are `EXCLUDE_FROM_ALL`, so they must be built explicitly):
  `fnfl-chain-test` **93 pass / 0 fail**, `fnfl-adaptive-test` **1645 pass / 0 fail**,
  `fnfl-safety safety-test all` **PASS (0 of 11 cases failed, including the thinking-budget wire case)**,
  `fnfl-safety state-blob-test` **PASS (0 failures)** - our prompt-cache blob format, bounds and magic guards,
  `fnfl-safety pipe-test` **PASS**.

That is a compile, a link and a host-level test pass. It is **not** a run on the cards and **not** a
measurement.

## What a correct carry still needs (and what we will not fake)

1. Merge the 7 files. **Done** - 15 regions resolved, each decision recorded above and in the commit.
2. **Full build.** **Done** (`-j40`, exit 0, all targets, `llama-server` linked).
3. **Run on the cards.** **Done** 2026-12-04 in the paired binary-pair window `w236_carry_pair` (four takes;
   the passing one `w236d`, run dir `out/20261204-124636-w236_carry_pair`), against the live prod build at a
   byte-identical config. **The first two takes failed on a capacity decision, and that is a finding:**

   The carry initially kept this lineage's `host_class` gate `(single && name == "prefill checkpoints (PF1)")`,
   which was sized for the v0.4.0 regime of ONE shared book of 8 checkpoints. v0.5.0 gives each slot its own
   book of `prefill_checkpoints_per_slot(n_cells)` entries - 33 a slot at the live pool, so 2 slots x 33 = 66
   books x 59.1 / 59.1 MiB = 7.623 GiB - and held on the cards that over-subscribes both V100s, failing later
   at the arena: `load: prefill arena (PB1): cudaMalloc of 1285944576 bytes on device 0: out of memory`.
   Shrinking the pool a whole 16384-cell rung did not help, so it was not a pool-size accident. Upstream
   v0.5.0 places this class in pinned host memory in every mode; **with the per-slot book that placement is
   what makes the shape fit on 2x32 GiB**, and it leaves more room, not less: the load-gate `free` lines came
   out `1.067 / 0.989 GiB` for the prod build and `1.514 / 1.436 GiB` for the carried build. The carry now
   takes upstream's placement (`17bfae6`); the `(single && PF1)` gate stays on the v0.4.0-line branch, where
   it was measured.

   Paired result (same config, same stems, same rails, inside-window pairing): the carried build is inside
   ~1% of the prod build on every throughput and acceptance rail (pp24k 3458.62 vs 3499.5, tg1k 306.94 vs
   308.56, cacc 2.592 vs 2.58, crate 307.28 vs 308.89, identical 26/13/26 sample counts), boots ~9 s slower
   (32 s vs 23 s), and uses ~440 MiB less VRAM per card (peak 31434 vs 31872). Where the two **differ in kind**
   is the checkpoint resume: the prod build resumed a 57,271-token return from rung 49152
   (`8161 tokens processed (57270 kept by the shell, 43 new; 2.517 s)`) while the carried build produced no
   large resumed prefill at all and its return leg reported a 1-token step from a shallow rung (99/104/157).
   The `2521 ms` vs `188 ms` cell is therefore a difference in what the engine did, not a measured speedup, and
   it is written that way. On the small cache-return leg the carried arm did strictly better in the expected
   way - it returned from a rung and processed 1 new token where the prod build re-evaluated all 156 tokens
   (`89 ms` vs `166 ms`).
3. **Re-measure on the box.** Our headline numbers are v0.4.0-line numbers. v0.5.0 edits the same step
   path, so the draft-substitution gains - and whether the partitioned checkpoint book preserves the
   prompt-end resume behaviour - must be re-measured in paired windows before any number is quoted in a
   PR against v0.5.0.

4. **Is draft substitution still worth it on the carried base?** **Done** 2026-12-04 in the paired flag-pair
   window `w237_carry_depth` (run dir `out/20261204-132122-w237_carry_depth`): ONE binary (the carried build),
   two configs - the live ungated chain-3 posture against the same binary with the cascade quintet removed, which
   is the paid MTP draft path at `--fnfl-spec-d 3`. The quintet is genuinely live on prod, so the control is not a
   fiction (52 chain-witness lines on the chain arm, 0 on the incumbent arm). Result: decode `308.11` vs `247.81`
   tokens/s (**+24.3%**), acceptance `2.592` vs `2.109` (**+22.9%**), chain verification wall `-7.6%`, prefill and
   VRAM unmoved. Recorded against us: the chain arm's minimum-concurrency rail came in 13.0% lower and boot is 6 s
   slower. These are the first substitution numbers measured on a v0.5.0 base and they are a **different axis** from
   the `+9.98 / +4.84` and `12.26%` rows in `docs/methodology/UPSTREAM-PR-DRAFT.md`, which compare ungated chain
   drafting against a fixed 3-of-1 draft gate; the document labels them as such.

2, 3 and 4 are done, and the carried branch is now **published, with the resume difference named inside it**:
`fnfl/draft-substitution-chain-on-v0.5.0` (head `bc113d6`, base upstream tag `v0.5.0` = `765d857`; 3 commits -
the carry, the open-questions doc plus the two run records, and the machine-authorship disclosure). The unresolved
resume difference is stated in `docs/methodology/CARRY-V0.5.0-OPEN-QUESTIONS.md` on that branch, in the branch's own
commit messages, and in its `NOTICE`: this branch publishes **no** resume improvement, because the prod build
resumed a 57,271-token return from rung 49152 while this build reported 15 shallow resumes (rungs 99 / 104 / 157,
1 new token each) and no large resumed prefill at all - and the leg timers (2,517 s vs 188 ms) are therefore
different kinds of work, not a 13x result. Publishing it labelled, rather than holding it until the mechanism is
explained, was the operator's call.

A pull request against upstream can now take either base: the v0.4.0-line lineage, or this carried branch against
`v0.5.0`. `docs/methodology/UPSTREAM-PR-DRAFT.md` says so out loud rather than hiding it.
