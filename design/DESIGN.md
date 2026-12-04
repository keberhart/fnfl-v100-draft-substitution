# fnfl-speculative design phase (STATUS §8 steps A/B/C)

Child sa-0-e45ce1fd, 2026-12-03. Design-only: no builds, no GPU, no prod contact, no pushes.
All file:line anchors at `8d20584` (= prod engine tip on `leakhunt-borrow`) unless marked
`[branch]` = at my prototype branch lines. Anything unverified is labeled UNVERIFIED.

## Branches / commits produced (repo operator/v100-fnfl via ~/workspace/llms/forks/fnfl-v100)

| Branch | Base | Commits | What |
|---|---|---|---|
| `fnfl-spec/cascade-subst` (worktree `<internal-notes>/worktree`) | 8d20584 | `0e45560`+`088d524` (clean cherry-picks of cascade-t5b `9833570`+`28ea287`, **zero conflicts**), `d501935` (J10-C substitution variant), `f230af0` (B stacked) | C + B-on-C |
| `fnfl-spec/metrics-fill` (worktree `<internal-notes>/<internal-notes>`) | 8d20584 | `123f220` | standalone B (69+, 8-, 5 files) |

Host-only verification: `g++ -fsyntax-only -std=c++17` clean on `fn/runtime/runtime.cpp`,
`fn/glue/fnfl_glue.cpp`, `tools/server/server-context.cpp` **on both branches**. Full build,
tests, and windows remain the parent's (STATUS §8 doctrine).

Patch exports: `design/patches/` (`git format-patch` 0001-0004 + `standalone-B/` + plain diffs).

---

## A. Draft-subset semantics (re-verified at 8d20584)

**Does the 65,536-ID head restrict what the draft may propose? YES, structurally.**
- The draft head is a re-sharded copy of half the subset per card, argmax/pick over the subset only:
  `fn/model/draft.h:10` ("card's re-sharded copy of half the draft subset and the greedy pick over
  the subset"), `draft.h:59` (`logits [4][32768]` "over this card's half of the subset"),
  `draft.h:85-88` (`draft_head_fill` from `output.weight` rows + subset), `draft.h:90-91`.
- `GGML_OP_DRAFT_PICK` candidates are "the rows of the draft vocabulary subset they came from"
  (`ggml/src/ggml-draft-pick.h:5`); mode 0 argmax / mode 1 rejection-sampler chain (:10-15);
  output layout `[0] token id, [1] subset row, [2] q(token), [3] p0, [4] n_q, [5] pick index,
  [6] chain-left-none` + q row of kept-list token ids/qs (:25-26).
- Sampled proposals (prod path: temp 1.0, top-k 20 — `target.cpp:695`:
  `dc_[c].sampled = v == 1 && o_.sample && o_.sampling.temp > 0.0f`) pick from the same candidates.

**Out-of-subset target token = hard chain break, by construction:**
- T0 (greedy): accept test `fn/kernels/samp/samp.cu:2097`
  (`d.tok[t+1] == d.argmax[t]`): the subset argmax can never equal an out-of-subset target argmax.
- T>0: exact rejection `u*q(x) < p(x)` (device `samp.cu:1015`; host mirror `samp_ref.cpp:368-369`).
  `q(x)` is read from the draft's kept list — `q_list[t]` is written by the draft pick only for
  draft rows (`samp.cu:978-987`, read `:990`); a token absent from the list gets `q = 0`
  (`samp.cu:994`; host `ref_q::at` `samp_ref.cpp:279`), so an out-of-subset token exists only in
  the residual `max(0, p − q)` (`samp_ref.cpp:296`, `:325`) and is emitted via the residual draw.
  There is no special rejection path needed: out-of-subset ≡ q=0 ≡ never draftable.
- Cost: every target-preferred out-of-subset token guarantees a chain break at that position
  (one already-paid verify row burned + lost continuation). Census chain completion 0.32 short →
  0.10 xdeep (STATUS §6) upper-bounds what any drafter can extend.

**File format + validation** (`fn/model/draft.cpp:1264-1288` `read_draft_subset`):
whitespace-separated integers (one per line in practice); each ID must be in `[0, 248320)`
(`fn::head::n_vocab`), unique, EOF-clean, exactly 65,536 (`fn::head::n_draft_vocab`); failure text
"ID ... out of range or repeated" / "N IDs, need 65536". `~/` paths expand against `$HOME`.
Knob `--fnfl-draft-subset` `common/arg.cpp:4204`.

**Provenance**: exactly one commit ever touched the file: `d3ca790 "FNFL v0.1.0"` (65,536 lines
imported). No selection script exists in the repo. `draft.h:90` names the external source
(`work/DR1/stageC/subset/draft-subset.ids`); STATUS §5.1 (lines 113-115) frames the subset head as
the fork's independent build of DMTP's draft-LM-head mitigation. Selection rule: **UNVERIFIED**.

**Composition measured** (audit run 2026-12-03, `out/subset-audit-test/subset_composition.json`):
unsorted on disk (first line 248044, last 55437). As an ID **set**: contiguous low block
`0..55448` = 55,449 IDs (84.6 % of the subset — low IDs = the frequent core of the Qwen vocab),
contiguous tail `248044..248319` = 276 IDs (vocabulary end: special/EOS zone), plus 9,811
scattered middle IDs. 7,652 set-runs; only two runs ≥ 50. Corrects the earlier forensic claim of
"50,188 contiguous runs" — that measured on-disk line adjacency, not ID adjacency.
Implication: out-of-subset exposure is concentrated in the middle ~183k-ID band; the audit below
measures whether prod traffic actually lives there.

**Coverage audit (CPU-only, parent-runnable)**: `tools/subset-audit/subset_audit.py` (new):
- Composition mode (no server, no GPU): `subset_audit.py` — done (numbers above).
- Traffic mode: `subset_audit.py --server http://127.0.0.1:<port>
  --windows "/home/operator/v100/windows/w2*.sh" --input <corpus.jsonl> [--max-requests 200 --sleep 0.3]`
  — sequential single `POST /tokenize` (route `tools/server/server.cpp:249`; vocab lookup only,
  w203-era light-call precedent), or fully offline `--tokenizer <HF dir>` (transformers; guarded
  import; the script refuses to run without a real tokenizer route — exit 3, never guesses).
- Output: overall coverage, per-band coverage using the census bands (short/mid/deep/xdeep —
  `tools/census/census.py:30-33`), top-60 out-of-subset IDs with frequency, full-coverage sample
  rate. `--input` accepts JSONL (`prompt`/`content`/`messages`); `--windows` harvests prompt
  strings from window rails.
- Reading the result: coverage = input-side ceiling of draftability; the accept-side truth needs
  the per-position census once B is built (paired). Response-side (generated tokens) coverage is
  **UNVERIFIED** — it needs the post-B window metrics or an authorized /completion echo.

---

## B. Metrics fill (standalone at `123f220`)

**Where the data already exists**: the step ledger. `step_info.kind == 2` carries `d` (proposals,
filled in `step_propose`, `runtime.cpp:150-177`) and `a` (accepted, set by `step_close`/`step_cut`
— `a = rv.n_out − 1` — the same value the `FNFL request:` line prints). No new measurement is
needed; only plumbing. Server-side everything else already exists but is dead: counters
`server_slot_stats` (`server-common.h:265-267`), `metrics.n_accepted_per_pos`
(`server-common.h:386`), `/metrics` text lines `draft_n_accepted_per_pos`
(`server-task.cpp:1650-1656`), Prometheus `llamacpp:spec_decode_num_accepted_tokens_per_pos_total`
(`server-task.cpp:1649-1654`), and the aggregation in `metrics_on_prediction`
(`server-context.cpp:2867-2869 @8d20584`, invoked once per slot reset — call site
`server-context.cpp:758`). The gap: `fnfl_step_result{tokens, n_tokens, end}` (`fn/fnfl.h:176-182
@8d20584`) carries no draft record, and `apply_step` bumped only `n_gen` — counters verified all-0 live.

**The patch** (5 files, +69/−8):
1. `fn/runtime/runtime.h`: `joint_step_out` gains `d/a`; `engine::step` gains optional
   `d_out/a_out`; private `step_leave` gains the same out-pointers.
2. `fn/runtime/runtime.cpp`: `step_leave` zeroes the outs on failure, writes `s.d/s.a` on
   `kind == 2`; `engine::step` (def [branch:1090]) and the `step_joint_body` leave lambda
   (`res[k].st = step_leave(..., &res[k].d, &res[k].a)` [branch:1302]) pass them; `step_leave` def
   [branch:1177].
3. `fn/fnfl.h`: `fnfl_step_result` gains `d/a`.
4. `fn/glue/fnfl_glue.cpp`: all three server paths copy `d/a` (`fnfl_step`, `fnfl_step_joint`,
   `fnfl_step_pipe` — glue lines 783-795, 806-830, 836-870 [branch]).
5. `tools/server/server-context.cpp`: `server_slot` gains `n_accepted_per_pos` vector (cleared at
   reset, next to `stats = {}` at `:143-146 @8d20584`); `apply_step` (after the `n_tokens < 1`
   check, `:1934 @8d20584`) accumulates `n_draft_tokens += d`, `n_draft_accepted += a`,
   `n_draft_verif_steps += min(d, a+1)`, and `n_accepted_per_pos[j] += (a > j)`;
   `metrics_on_prediction` merges the per-slot histogram into `metrics.n_accepted_per_pos`.

**Semantics chosen (documented, mainline-compatible)**: `n_draft_verif_steps` = draft tokens the
target actually ran rows over (accepted + first rejected). `n_accepted_per_pos[j]` = accepted count
at proposal position j — rides the already-shipped `/metrics` and Prometheus serialization: no
endpoint work needed; a window reads `curl :PORT/metrics | grep draft_`.

**Split (multi-box) path stays 0 by design**: split step stats cross the wire in the back-answer
record consumed at `leader::group_end` (`fn/runtime/stage.cpp:1719-1794`, via `engine::split_leave
@[branch:runtime.cpp:1469]`); it carries `next_d/next_prop` for front bootstrap but no d/a for the
completing step — extension deferred. Prod is single-box (`--fnfl-split-layer` default
"0: single box", `arg.cpp:4416-4418`; the w220 cutover rail carries no split flag) → the live
paths (`engine::step`, `engine::step_joint` for `-np 2`) are covered.

---

## C. Cascade SUBSTITUTION (J10 reopen, `d501935`)

**Rebase evidence**: cascade-t5b cherry-picks onto 8d20584 cleanly (zero conflicts; prod drift
`09e18b8..8d20584` touched `runtime.cpp` +92/−1 — Route B vision work — no overlap; diffs saved at
`<internal-notes>

**Why append failed (w203)**: the appended row costs a whole verify row (census row prices w201:
d2→d3 +1.13 ms, d3→d4 +2.46 ms) and must beat break-even `q > (T/1000)·C ≈ 0.55-0.60` tokens;
measured hit 15 % of widened steps → OFF won 10/13. Additionally verified this session: at prod
topology (`-np 2`, single box, two generating slots) `tu_decode` (`server-context.cpp:2218-2290
@8d20584`) routes steps through `engine::step_joint`, and the T5b append hook lived only in
`engine::step` — append cascade could not fire in prod shape at all (the w203 concurrency
suspicion, now code-verified).

**Mechanism (substitute)**: the gated candidate REPLACES the chain's last draft proposal
(`s.prop[d−1]`); `s.d` unchanged → the target verifies it on the d+1 rows already paid; zero new
row. Break-even collapses from row cost to **quality swap**:
- census marginals (prod d3): row2 ≈ 0.75, row3 ≈ 0.50, row4 ≈ 0.32 accepted tok/step. Substituted
  slot = draft 3 (row 4). Substitute pays iff the cascade candidate's acceptance at slot 3 exceeds
  the MTP's: absolute > 0.32 tok/step, or conditional (chain reached slot 2) > 0.32/0.50 ≈ **0.64**.
  Anything lower subtracts (the substitution discards an MTP proposal that would have been accepted
  64 % of the time it got the chance).
- Candidate timing (the design crux): the candidate's key needs the chain's own prefix, so it is
  computed **after** the draft fills proposals, via a `draft_subst_fn` hook (typedef
  `runtime.h` [branch:84-89]; called in `step_propose` [runtime.cpp:173-179]; `engine::cascade_subst`
  [runtime.cpp:576-603]): key = committed-ledger tail (≤ `cascade_ngram` tokens) ∘
  `s.prop[0 .. d−2]`. The table observes committed transitions only (`cascade_sync`/`observe`
  `runtime.cpp:549-566` [branch]) — a key containing speculative tokens has entries only where that
  same speculative continuation was previously verified and committed: the lookup rides on the MTP
  chain's proven continuations, never on unverified hopes.
- Gate: `cascade_lookup::lookup_subst` (`fn/runtime/cascade_ngram.h` [branch]): longest available
  key, requires key order ≥ `--fnfl-cascade-min-order` (default 2) **and** argmax lead
  (`entry.count`: +1 successor-seen, −1 rival-seen) ≥ `--fnfl-cascade-lead` (default 2); no
  fallback to a shorter key. Chains with `d < 2` are never substituted.
- Lanes: substitute hooks all three engine lanes — joint draft fill [branch runtime.cpp:1340-1347],
  per-member fallback draft [:1353-1358], joint-off alone loop [:1451-1458]; append mode remains
  the byte-identical T5b/w203 control (engine::step lane only).

**Acceptance semantics inherited — THE headline semantic risk.** At the substituted slot the verify
row tests the candidate against the draft's kept list: `q_list[t]` was written for the ORIGINAL
proposal (`samp.cu:978-987`), the candidate is read back with `qx = 0` when absent (`samp.cu:990,
994`) → accept test `u·0 < p(x)` accepts with probability ~1 while `p(x) > 0`; if the candidate
happens to sit in the kept list, a real `qx` ratio test runs. T5b's appended row inherited the same
question (its `q_list[d]` is never written — stale-vs-zero kernel state: UNVERIFIED, a build-window
forensics item). Consequence: substitution is proposal-source replacement with match-style
acceptance — not exact rejection at that slot; it biases committed tokens toward well-attested
continuations (mainline n-gram speculators do the same, without rejection). **Exact alternative
("coupon" scheme, deferred, needs device plumbing)**: write a synthetic q-list `{x: q = 1}` for the
substituted slot → accept w.p. `p(x)`, residual `max(0, p − q)` → output distribution exactly `p`.
Parent's decision: ship biased (cheap, T5b precedent) or build the coupon (exact, costs a
draft-pick/verify-kernel change).

**Telemetry shipped for the window** [branch]: settings line extended — `cascade lookup on/off
(J10-T5b: order K, cap C a order; mode append|substitute; substitute gate order ≥ M lead ≥ L)`
(`runtime.cpp:479-490`); per-request `FNFL cascade:` line, mode-aware, fires whenever the mode is
on and the cascade fired at least one step (`runtime.cpp:634-656`): mode, band (census band rule),
order, spec_d, fired steps / speculative steps, committed hits, table entries/cap/KiB → per-band
substitution rates parseable without `--fnfl-log-steps`. Counters `casc_sub`/`casc_sub_hit`
(`slot_rt`, `runtime.h`; accounting in `step_leave` [branch runtime.cpp:1205-1222]: a hit counts only if
the whole chain was accepted AND the candidate survived an EOS cut).

**Knobs** [branch `common/arg.cpp`, after `--fnfl-cascade-cap` ~4419-4460]:
`--fnfl-cascade-mode off|append|substitute` (default append; inert unless `--fnfl-cascade-ngram K`),
`--fnfl-cascade-lead 1..8` (default 2), `--fnfl-cascade-min-order 1..4` (default 2); server-only,
invalid values throw.

**Window plan (parent builds)**: three arms at prod shape: OFF | substitute (min-order 2, lead 2) |
substitute (min-order 3, lead 1), ideally with B built so `/metrics draft_n_accepted_per_pos`
gives per-row truth; decision: promote the substitute arm that beats OFF on wall_med per band;
append arm is only meaningful on a `-np 1` rail (it is inert at `-np 2`).
