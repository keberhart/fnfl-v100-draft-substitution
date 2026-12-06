# STATUS — fnfl-speculative

> Note (2026-12-06): flag spellings in this dated record are pre-rename. `--fnfl-cascade-*` / `--fnfl-adaptive-*` / `--fnfl-pc` are now the canonical `--fnfl-draft-chain-*` / `--fnfl-draft-depth-*` / `--fnfl-state-cache` (ladder rung s10); the old spellings remain deprecated aliases - see docs/methodology/NAMING.md.


**STATE: LIVE — CUTOVER EXECUTED 2026-12-03 10:2xZ (operator direct-path ruling): launcher installed (v7751f339), prod serving candidate build-spec2 f57254d4 with gate R2 substitute(3,1); operator restart of llama-launch pending, post-restart verification = STATUS §18. Prior: verdict `SUBST PAYS` (§10).**

as_of: 2026-12-03 10:30Z (UTC)

> **RESUME HERE if your context was compacted or you are a new session on this project:** read §9
> (approved plan + build rails) and §10 (window VERDICT SUBST PAYS + ladder awaiting lab decision);
> check live state with `~/bin/runstat -a`
> and
> `cat ~/logs/_misc/waitfor-RESUME.md ~/logs/task-RESULTS/*.md 2>/dev/null`, and `git -C
> <internal-notes> log --oneline -5` + `git -C <internal-notes>/worktree status`
> (worktree = branch `fnfl-spec/cascade-subst` if it exists). Never re-do steps marked DONE.

## 1. Worktree setup (2026-12-03)

* Project registered in `~/HUB/PROJECTS.tsv` (row `fnfl-speculative`, status LIVE) per STANDARD §2.
* Git repo initialized; remote `<private-remote>/REPO.git (verified reachable
  via `git ls-remote`; empty until first push — the operator created it per the seeded note).
* `.githooks/` (cred_scan + pre-commit) copied from `<internal-notes>` (STANDARD §8);
  `git config core.hooksPath .githooks` set on this clone. Docs repo for now: code gates join
  when code lands (trigger-driven ramp).
* Shape per STANDARD §3: `README.md`, `STATUS.md`, `docs/`, `out/`, `_archive/` (created when
  something retires). `.hermes.md` + `AGENTS.md` symlink carry the agent entry rules.

## 2. Source inventory (verified)

* `docs/2611.34776v1.pdf` → `2611.34776v1.txt` (1383 lines, pdftotext; benign syntax warnings on
  embedded fonts — text extracted cleanly). arXiv 2611.34776v1 [cs.CL] 2026-11-25, Tencent:
  **DFly2** — long-context speculative decoding by sharing the target model's natively sparse
  attention instead of keeping the drafter's own dense context cache. Code:
  github.com/Tencent/AngelSpec.
* `docs/2611.37561v1.pdf` → `2611.37561v1.txt` (2205 lines). arXiv 2611.37561v1 [cs.AI]
  2026-11-27, Alibaba Token Hub et al: **DMTP** — native MTP proposes the first token of each
  draft block, DFlash drafts the rest in parallel; fixes the "reject one first token, lose the
  whole block" failure mode of block drafters.
* `docs/Llama.cpp Speculative Decoding Tuning.pdf` → `.txt` (372 lines) — Gemini chat log
  (2026-12-01): llama.cpp spec-decode option surface (`--model-draft`, draft-mtp, draft-dflash2,
  draft-dspark, draft-lilicorr, n-gram variants), `--spec-draft-p-min`, draft-quant vs acceptance
  rate trade-off, SPEED-Bench. This is the "chat log from another model" the seeded note mentions
  (it IS the third PDF).
* The chat log references llama.cpp draft modes **newer than our fork's tree may carry** — the
  engine inventory (§3) must confirm which `--spec-*` options exist in `fnfl-v100` before any
  experiment is shaped.

## 3. Engine baseline — corrected lineage map (archaeology 2026-12-03, operator prompt)

**There is ONE git repo (`gitea operator/v100-fnfl.git`) with several clones, each worktree parked on
a different lineage point. "The engine clone" is meaningless without naming the branch.** Verified
live 2026-12-03 (merge-base/rev-list arithmetic across the clones):

* **PROD BASELINE = branch `leakhunt-borrow`, engine tip `8d20584`** (+"leakhunt 2/2"); binary
  `~/workspace/llms/forks/fnfl-routeb/build-leakhunt/bin/llama-server` md5
  `6cd623243a94bbb1ccf273d625a51da6` (verified by md5sum on disk; matches START-HERE). Clone
  `fnfl-routeb` worktree: `67c0268` = `8d20584` + chore(.hermes.md).
* The prod lineage **is reachable from every clone** (`leakhunt-borrow` ref present everywhere;
  same hashes). Prod's ancestry (oldest→newest): upstream main `2fc45b8` (FNFL v0.4.0) → IQ3E
  dispatch + **draft head Q6_K output.weight** `e1caf9c`/`0b25f00` → prod checkpoint
  `3a34078` (= `prod/iq3e-lineage`, rollback asset, fnfl-ppl clone) → prod merge `09e18b8`
  (brings in ppl arm `da0c330` DR1 draft flags, U1 ple-q8-table `52f95d9`) → J11 checkpoint book
  `bce230b`/`1ebba93` → Route B vision `7891adb` + stream `714f415` → leakhunt fixes
  `b29e186`/`8d20584`.
* **Any new spec-decode prototype branch forks from `8d20584` (leakhunt-borrow tip), NOT from
  `lab`/`lab-ctxcp`** (research tree, 25/20 commits BEHIND prod, 0 ahead — a fork cut
  from it would silently lack the Q8PLE-U1, J11, Route B vision and leak-fix patches). Pattern to
  copy: `feat/looped-qwen4exp` branched exactly off `8d20584`.
* **`fnfl-vs/iq3e-drafthead` does NOT contain draft-head work** — it is a stale pointer at
  `3a34078` (the 2026-11-25 prod checkpoint; 0 ahead). The real draft-related history is *inside*
  prod's ancestry: `e1caf9c` "draft head: Q6_K output.weight variant", `0b25f00` IQ3E dispatch
  fix, `da0c330` ppl-arm DR1 draft flags. Prior findings live in `<internal-notes>/`.
* **Prior spec-adjacent work to inventory first: branch `cascade-t5b`** (`28ea287`, 2 ahead of
  `09e18b8`, NOT in prod): `9833570` "J10-T5b: cascade lookup draft after the MTP chain
  (--fnfl-cascade-ngram, default off)" — an n-gram cascade drafter chained after the MTP head
  already exists on a branch; its live worktree is `~/workspace/llms/forks/fnfl-ppl`
  (`ckpt-book-j11` @ `cbd850c`). fnfl-speculative's first job may be to resurrect/finish this.
* Clone/worktree parking as found 2026-12-03: fnfl-v100 worktree on `prod/iq3e-lineage` (+64
  dirty build files; note: its `4a21df7` chore commit duplicates routeb's `67c0268` and is
  unpushed), fnfl-routeb on `leakhunt-borrow` (prod tip + chore), fnfl-ppl on `ckpt-book-j11`,
  fnfl-looped on `feat/looped-qwen4exp`. Do not check out branches in these clones (others'
  worktrees); read other branches via `git show`/`git diff` or your own worktree.
* llama.cpp-level speculative machinery (generic `--spec-*`/draft options in `common/arg.cpp`,
  `tools/server/*`) is present in the tree; full option inventory vs the PROD tree specifically:
  pending Phase-0 exploration record (§5).

## 4. Open bars before any window is spent

* Which draft modes compile and run on sm_70 with the FNFL split-every-layer layout.
* VRAM fit for any draft KV or draft model (`fitmap.py` verdict required; prod headroom
  ~1.067/0.989 GiB free per card at `-c 376832` with vision borrow).
* Baseline bars: prod tg numbers live in `<internal-notes>/STATUS.md` (§16 lineage) —
  every A/B reads against those, not a fresh number.

## 5. Phase-0 exploration record (subagent sa-0-b55337e1, 2026-12-03; baseline-corrected)

Authoritative full report (JSON, machine-readable): `out/20261203-phase0-exploration/phase0-report.json`.
Everything below was produced read-only (no builds, no GPU, no checkouts; refs via `git show`/`git grep <ref>`).
Baseline re-verified independently by the child: `leakhunt-borrow` tip `67c0268` = `8d20584` + agents-docs
commit (engine code identical); prod binary md5 matches.

### 5.1 Literature verdicts

* **DFly2** (arXiv 2611.34776, Tencent/AngelSpec, 2026-11-25): drafter with NO own KV/cache — shares the
  target's cached KV and reads the target indexer's top-k block selection ("Index sharing"). τ +10–31.5 %
  long-context, e2e 1.22–2.51x where self-caching drafters fall <1x, +62–81 % throughput at 64K (H20/vLLM,
  **trained** 3-layer MoE drafter). **Half of its thesis is already operational here**: our target is
  natively sparse (QSA indexer top-512 blocks, `docs/fnfl/engine.md:29-31`) and FNFL's sparse draft attention
  already reads the indexer's selection (`engine.md:86`); the target's last hidden state already conditions
  the MTP draft. What does NOT transfer: the trained drafter (no training rig; engine refuses off-shape
  files, `engine.md:18`), and KV sharing needs draft-kernel surgery (draft KV is F16 vs target q8,
  1 KB/token/card + 0.2 ms catch-up, `engine.md:135`). Research-only, ranked last.
* **DMTP** (arXiv 2611.37561, Alibaba Token Hub, 2026-11-27): MTP samples the block's FIRST token, injects
  its hidden state into a DFlash block drafter; T1 acceptance +5.4–16.6 pp, accepted length up to +35.6 %,
  throughput +11–24 % over DFlash, +0.40–0.55 ms/round. **Production draft IS DMTP's "Native MTP" baseline**
  (chained MTP d=1–4, exact rejection sampling, `engine.md:84-93`, `ggml-draft-pick.h`), and the fork already
  independently built DMTP's draft-LM-head mitigation (65,536-ID subset, sharded head 32,768 rows/card,
  `fn/model/draft.h:50-51`). No block drafter exists in FNFL (draft is serial by construction) — the DFlash
  side is new work. Transferable cheap: per-position acceptance decay, adaptive draft depth (descriptor
  already depth-dynamic, `engine.md:100`), accepted-length economics as the yardstick.
* **Gemini chat log**: methodology transfers (wall-clock judgement, small depth increments, per-position
  monitoring); the knobs do NOT — mainline spec implementation is REMOVED in this fork (see §5.2).

### 5.2 Engine inventory at `leakhunt-borrow` (the key structural finding)

* **Mainline llama.cpp spec is dead plumbing in this fork.** All `--spec-*`/ngram/synth options are still
  REGISTERED in `common/arg.cpp` (3924–4995), but `common/speculative.cpp` does not exist; the sole consumer
  of `params.speculative` in the whole tree is `tools/server/server-context.cpp:665` mapping `-md` to the MTP
  draft GGUF. `ggml/src/ggml-draft-pick.h:9-10`: mainline `draft()` "removed in FL2", replaced by
  `GGML_OP_DRAFT_PICK`. **In prod the only live mainline spec option is `-md`.**
* **Live spec stack is FNFL-native**: `--fnfl-draft-subset` (arg.cpp:4202), `--fnfl-spec-d 1..4` (4387),
  `--fnfl-draft-attention dense|sparse` (4431). MTP draft GGUF is a REQUIRED load input — speculation is the
  served path (`fn/fnfl.h:103`). Draft = layer-48 MTP block (own F16 draft KV, Q5_K sharded head, SP1 sampled
  + SP2 sparse variants); verify accepts T0 by argmatch, T>0 by exact speculative sampling; GDN versions make
  commit copy-free; "one graph serves every depth". Acceptance telemetry SHIPPED: Prometheus
  `llamacpp:spec_decode_num_accepted_tokens_per_pos_total` (`server-task.cpp:1649-1654`) + unconditional
  `FNFL request:` line.
* **Prod reference** (`~/config/llama-launch/flash-iq3.json`): build-leakhunt, Q8PLE model, `-np 2 -c 376832`,
  `-md mtp-...-shared-Q8_0.gguf`, `--fnfl-draft-subset`, **`--fnfl-spec-d 3`** (promoted by w202), **sparse**
  draft attention, temp 1.0 top-k 20; VRAM 31,760/32,768 MiB/card (override bar 32,100) ≈ 1.0 GiB/card
  headroom; host mlock 50.66 GiB.
* **`cascade-t5b` inventoried fully** (the drafter found in §3 archaeology): complete host-only n-gram
  lookup drafter (orders 1–4, cap 150k/order, lead-counted argmax, FNV keys from the PLE gather), hooked
  AFTER the MTP chain (`--fnfl-cascade-ngram 0..4`, default off), unit-tested, green build
  (`build-cascade1`), zero VRAM. **Already measured NEGATIVE as built — window w203 (2026-11-26):**
  OFF won 10/13 stems; cascade rows hit only 15 % of widened steps (+0.113 tok/step vs ~0.25 break-even at
  the measured +0.959 ms marginal row); structural cause named in the record: the cascade row is verified
  only after FULL MTP-chain acceptance — **reachability, not prediction, is the binding constraint.**
  J10 parked by lab decision 2026-11-26 (`<internal-notes>/STATUS.md` §7.3); reopen criterion
  named there: "only if the draft's token selection itself improves"; substitution variant NOT dispatched.
* Related closed history (fnfl-repetition J10/T-windows): replacement ngram vs MTP draft 0/20 samples
  (1.523 vs 2.616 accepted); w201 priced the verify row C=1.794 ms, d3 optimum (already prod), d4 net worse.

### 5.3 Box-native gate for every future drafter (memorize)

An extra verify row pays iff **q > (T/1000)·C** — accepted tokens/step from that row vs row cost. At prod
shape (T≈3.2 tok/step, C≈1.79 ms) that is **≈0.55–0.60 accepted tokens/step per row**. (w203's own marginal
price was 0.959 ms → be ≈0.25.) No window dispatches for a candidate that cannot clear this arithmetic on
paper first.

### 5.4 Ranked candidates (full detail in the JSON)

1. **Per-position acceptance census at prod d3** — harvest existing telemetry across depth bands; zero cost,
   zero code. Where does the chain die (T1 miss / mid-chain / saturation)? Feeds the J10 reopen criterion +
   DMTP first-token economics. Do NOT re-run the spec-d sweep (closed: w201/w202).
2. **Cascade resume ONLY as a fixed-reachability variant** (reorder/partial-chain gate, or the named
   substitution variant) — needs operator go (parked). Rebase is clean: merge-base `09e18b8` is in prod
   lineage; w203-clone paired window (~700 s prod-down budget proven).
3. **Draft-subset coverage audit** — how often accepted tokens fall outside the 65,536-ID head subset;
   attacks the reopen criterion directly; CPU-only, zero prod contact.
4. **Dense-vs-sparse draft-attention A/B at d3** — quantify what index sharing is worth HERE (arg help says
   the switch "expires at SP2's disposition" — a decision hook exists); shipped switch, zero VRAM delta.
5. **DFly2-style KV sharing prototype** — delete the draft-KV tier (~368 MB at -c 376832) + catch-up;
   research track, only after 1/3/4 produce the baseline acceptance numbers it would be judged against.
* **Blocked, do not attempt**: upstream ngram modes (implementation removed AND functional equivalent already
  measured negative); draft model on the 1650 (engine hardcodes 2 cards/arch70, draft is a full MoE block
  ≫4 GB, coder contention).

## 6. First work unit: log census of the prod accept chain (2026-12-03, operator go)

Tool: `tools/census/census.py` (drawer README beside it). Run dir: `out/20261203-acceptance-census/`
(`census.tsv`, `acceptance_hist.tsv`, `census.json`). Zero prod contact — pure log harvest; every era
labelled from its own launch header (`binary: ... git:<branch>@<sha>`), per the operator's instruction.

* **Sample**: 14 eras stamped `leakhunt-borrow@8d20584` (the baseline), **3,978 requests**, all
  `FNFL settings: ... draft on, attention sparse (SP2's switch), d 3` + subset head. 107 older eras
  kept as context rows only.
* **Live shape re-read** (never-carry-constants rule): settings line says `slots 2; cells 262144` per
  slot (`-np 2 -c 376832` pool), consistent.
* **Per-band medians (MAIN pool)**:

| band | n | T (tok/spec-step) | accepted drafts | tok/s | step wall ms | chain completion P(acc≥d) |
|---|---|---|---|---|---|---|
| short | 1458 | 3.15 | 2.31 | 228.5 | 14.18 | **0.322** |
| mid | 1406 | 3.08 | 2.09 | 214.4 | 14.19 | **0.130** |
| deep | 651 | 3.06 | 2.07 | 211.8 | 14.20 | **0.135** |
| xdeep | 463 | 3.06 | 2.06 | 209.8 | 14.19 | **0.099** |

* **Reading**: acceptance decays along the serial MTP chain — short traffic completes the full d3
  chain on 32% of requests, mid/deep ~13%, xdeep ~10%. Medians cluster at "2 drafts accepted"
  everywhere. This **confirms the DMTP first-token-dominance economics and quantifies the w203
  reachability bound**: a 4th row gated on full-chain acceptance fires only 10–32% of steps.
* **Gate arithmetic consistency** (rows priced by w201: marginal price d2→d3 = 1.13 ms, d3→d4 = 2.46
  ms; C=1.794 mean): implied marginal acceptance ≈ row2 ~0.75, row3 ~0.50, row4 ~0.32 accepted
  tok/step — row3 sits at the ~0.55–0.60 break-even at mean price and clearly pays at the 1.13 ms
  marginal price (why w201 found d3 optimal); **row4 is ~0.32 vs ~0.60 needed → dead as an extension,
  exactly as measured.** A zero-row-cost substitution (cascade REPLACES a predicted-to-fail MTP slot)
  would net its full acceptance — the reopening variant stays the right shape.
* **Telemetry gap found**: the per-position Prometheus counter
  `llamacpp:spec_decode_num_accepted_tokens_per_pos_total` is shipped but its fill site does not exist
  at `leakhunt-borrow` — `metrics.n_accepted_per_pos` has no writer in the tree (`server-context.cpp:2867`
  sums `slot.stats.n_draft_tokens`, which nothing fills); verified live: `/metrics` serves all
  `spec_decode_*` counters = 0 against a busy server. Per-step/per-position truth therefore needs
  either (a) a small metrics patch on a candidate branch (fill from the engine's step ledger) or (b)
  window instrumentation — logged as a prerequisite for finer census work.
* **Method caveat (honesty)**: request-line fields are per-request MEDIANS over that request's
  speculative steps; the histogram bands medians, not per-step chain lengths, so chain-completion here
  is "requests whose median chain ran to depth d", an era-level shape indicator, not a per-step rate.
  Paired windows remain the causal instrument.

## 7. Design-phase review + step-A audit (parent, 2026-12-03 07:30Z)

Child sa-0-e45ce1fd delivered branches `fnfl-spec/metrics-fill @ 123f220` (B, +69/-8, 5 files) and
`fnfl-spec/cascade-subst @ e5ef0a3` (C: clean cherry-picks of cascade-t5b + `d501935` substitution
variant + B stacked), design docs + patch exports in `worktree/design/`. Parent review verdicts:

* **B: APPROVED after read-through.** `fnfl_step_result.d/a` carried through all three glue paths
  (step, step_joint, step_pipe; split honestly 0 — wire record lacks d/a); `step_leave` reports
  `s.kind==2` d/a; `apply_step` accumulates draft counters + per-pos histogram;
  `metrics_on_prediction` merges. Off-state semantics unchanged (out-pointers default 0).
* **C causal finding VERIFIED by parent against the w203 run dir**: w203 arms booted
  `FNFL settings: slots 1` — the append hook lived only in `engine::step`, and prod (-np 2) routes
  generating slots through `engine::step_joint`. So append DID fire in w203 (its tallies are real)
  but **could never fire at prod's joint-lane topology**. w203 remains a valid append-semantics
  control; the joint-lane gap is a second, independent reason the shipped feature is dead weight at
  prod shape. Substitution variant hooks all three lanes (child: `[branch] runtime.cpp:1340-1358,
  1451-1458` — parent to re-verify at build review).
* **Semantic ruling on substituted-slot acceptance (biased-vs-coupon)**: the substitute stands in
  the chain's last slot; if it is not among the draft pick's kept-list tokens it carries q=0 →
  acceptance is match-style (target's own sampled token must agree; else target's token emitted via
  residual) — every emitted token remains a genuine target sample, but acceptance is biased toward
  n-gram continuation (repetition attractor). RULING: measure it in window 1 with the child's
  tallies (`casc_sub`, `casc_sub_hit`, order/lead breakdown + new B per-pos counters); audit ON-vs-OFF
  outputs for repeated n-grams. No coupon patch until the datum shows substitution actually pays.
* **Step-A audit RESULT (CPU-only, live `/tokenize`, 30 rate-limited calls; `out/20261203-subset-audit/`)**:
  on 115,126 real agent-traffic tokens (150k fixture), **99.28 % lie inside the draft subset**
  (192 distinct out-of-subset IDs, 0.72 % of tokens). Subset coverage of the vocabulary is 26.4 %
  but traffic coverage is ~1.0 — **out-of-subset chain breaks CANNOT explain the accept decay**
  (0.32→0.10 chain completion); sampling divergence at chain positions 2-3 dominates. Subset-head
  regeneration is therefore NOT the reopened J10's lever; response-side (generated-token) coverage
  remains UNMEASURED until B's metrics window.
* Build rails correction (measured, this box): the `fnfl` CMake preset names nonexistent compilers
  (`gcc-14`, `/usr/local/cuda-12.8`); the working quartet mirrors prod's `build-fnfl` cache:
  `gcc-13/g++-13`, `CMAKE_CUDA_COMPILER=/usr/bin/nvcc`, `CMAKE_CUDA_HOST_COMPILER=/usr/bin/g++-13`,
  cudart set `~/opt/cudart-12.8` **plus `-DCMAKE_CXX_FLAGS="-isystem ~/opt/cudart-12.8/include"`
  on the configure** (CMake 4.2 does not propagate the toolkit include to CXX targets; omitting it
  reddens kv_pool.cpp at cudaGetDriverEntryPointByVersion), ninja `~/1cat-llm/.venv/bin/ninja`, UI
  archive pinned from `build-fnfl/tools/ui/dist.tar.gz` + sha `42ba6aee…`, `LLAMA_UI_HF_BUCKET=`,
  **and seed the stub trio + root version.json (`bundle.stub.{js,css}`, `workbox.stub.js`,
  `version.json`) from `build-iq3e/tools/ui/dist` after the first UI-gate red** (STANDARD §7
  first-red-take rule). Configure green for
  `worktree-metrics/build-spec1` (log `~/logs/build/20261203-spec1-configure.log`).

## 10. w223 take-2 VERDICT: SUBST PAYS (rc=0, 2026-12-03 08:23Z; run `out/20261203-081520-w223_cascade_subst/`)

All three arms fitstate=1, 75/75 cells, greedy anchor `9237ab31…` held on R0 (lineage proof: same pack +
candidate binary reproduce the family anchor). Prod handed back healthy (verified `{"status":"ok"}` post-window).

**The numbers (vs R0 control, single binary f57254d4, all deltas same-build config-only):**

| arm | accept (tok/spec-step) | tg300 (tok/s) | mid-band deltas (n=24/24) | fired / hit |
|---|---|---|---|---|
| R0 control | 3.248 | 253.12 | — | — |
| R1 subst(2,2) | 3.317 (+0.069, +2.12 %) | 259.38 (+6.26, +2.47 %) | d_acc +0.069, d_tok/s +6.28 | 45.9 % / 87.1 % |
| R2 subst(3,1) | 3.335 (+0.087, +2.68 %) | 261.31 (+8.19, +3.24 %) | d_acc +0.087, d_tok/s +8.20 | 56.0 % / 92.1 % |

Short band positive too (R1 +0.027/+3.50; R2 +0.027/+3.71). Verdict line: `PAIRGATE-CASCADE verdict SUBST PAYS`.

**What this settles:**
* **J10's reopen is validated in mechanism AND magnitude**: the fired-rate barrier that killed w203's append
  (15 % of widened steps) is gone — substitution fires on 46-56 % of ALL speculative steps at the joint-lane
  prod shape, and 87-92 % of fired substitutes are committed (gate order>=2,lead>=2 or order>=3,lead>=1).
* **Losslessness question (the §7 biased-acceptance ruling) resolved empirically**: tg300 outputs are
  IDENTICAL across arms (rep4 985.81 for all three; +0.00 deltas; greedy md5 equal across arms) — substitution
  changes accepted-length/speed, not emitted text, at these legs. No repetition attractor observed.
* **Metrics fill permanent**: `metrics-fill` NON-ZERO on all 3 arms (drafts 6668-6742, accepted 5826-5852,
  3 per-pos rows). Future windows inherit per-position telemetry; the §6 census can upgrade to per-step truth.

**The asterisk (VRAM, hard-reported, bar NOT moved):** `vrambar-32100-per-card FAIL` — R1 card1 peak 32168,
R2 32126 vs bar 32100 (R0 31862 = the true prod-identical control). The cascade-ON candidate costs +264…+306
MiB on **card 1 only** vs the control (host cascade tables are ~4 KiB/request — the delta is device-side and
UNROOT-CAUSED). Prod headroom is ~1.0 GiB/card (load-accounting "free 1.067/0.989 GiB"), so 32168 fits under
the launcher's own 32768 ceiling with ~600 MiB to spare, but it erodes the override-bar margin to near zero.

**Proposed ladder (lab decision requested — nothing promoted without it):**
1. Root-cause the +264-306 MiB card-1 delta CPU-side first (diff candidate graph/instance accounting R0 vs
   cascade-ON boot logs; likely a substitution-path device buffer sized per ngram-order).
2. One confirmation window class: R0 vs R2 with `DEEP_TOKENS` override (deep/xdeep bands priced — those are
   exactly the bands where the §6 census says acceptance decays most, where substitution should shine) +
   fixed root-cause build if step 1 finds a trim.
3. If both green: promotion candidate = `--fnfl-cascade-mode substitute` default-off knob; prod cutover window
   (w220-class cutover with rollback) flips `--fnfl-cascade-ngram 4 --fnfl-cascade-mode substitute` on the
   launcher with the §5.3 gate permanently embedded as the keep/revert bar (+0.069/+0.087 tok/step floor).
* Deferred (not forgotten): dense-vs-sparse draft-attention A/B (rank-4) still queued behind this ladder.

## 11. Next actions (live status board; plan-of-record table is §9)

* **Done 2026-12-03**: rank-1 census (§6); design phase A/B/C (child, §7 review); step-A subset
  coverage audit (§7 — verdict: subset is NOT the bottleneck); B metrics-fill PROVEN IN WINDOW (§10,
  window-0 step retired — the fill was proved inside w223); C built; **w223 window complete: SUBST PAYS
  (§10)**; **VRAM delta ROOT-CAUSED (CPU-side, §12)**.
* **Ladder step 2 DONE (§13)**: take-3 confirmed — deep-band deltas 3.5-4x short-band; VRAM byte-equal.
* **STEP 3 AWAITING OPERATOR RULING**: `w224_cascade_cutover` proposal (§13) — draft next, parent gate,
  dispatch only on explicit ruling. dense-vs-sparse A/B (rank-4) still queued behind.
* Standing verification at any future window: re-read the live launcher shape; never carry constants.

## 20. J12 ADAPTIVE-DEPTH implemented (child `sa-0-d08fbdea` + full parent gate, 2026-12-03 11:2xZ)

Branch `fnfl-spec/adaptive-d` (fork `fd04ea5`, tip `e4f8bba`, PUSHED to gitea operator/v100-fnfl) in
`worktree-adaptive`, build `build-spec3` md5 032d17bc7b07. Controller `fn/runtime/adaptive_depth.h`
(190 lines, header-only, per-mille integers, zero device alloc - parent-verified by grep + full read):
* Economics rule (no magic thresholds): row j pays iff reach[j] > k_delta_ms[j]·(1000+ema_acc)/ema_wall;
  down-first, up needs full-runway (>=950‰) + next-row EV + probe-once-remember memory; warmup = 1 time
  constant; cooldown 64; bounds [1..4]. Parent sanity: at prod shape reproduces the w201 d3-optimum and
  the dead-4th-row (break-evens computed in header comments vs §6 census).
* Off-invariance (THE safety property): observe() early-returns when off; depth_or/order_or return config
  values verbatim; parent read the wiring diff - joint-lane + all fallbacks guarded, observations only on
  closed spec steps (kind==2); settings line now prints adaptive on/off (settings-proof law extension).
* Knobs (arg.cpp default margin 50‰ - the sim's plateau centre): --fnfl-adaptive-d 0(default),
  -window 64, -cooldown 64, -margin 50, --fnfl-cascade-adaptive 0. Telemetry: `FNFL adaptive:` per-request
  line + fnfl_adaptive_d_hist{1..4} + changes_total in /metrics.
* Parent re-runs: unit test recompiled+re-executed = 934 pass/0 fail (matches claim); sim 45-grid/15-robust
  structure verified; build md5 recorded; prod worktree + binary md5 f57254d4 untouched (child honored rules).
* Two real defects caught+fixed by the child's own tests (row-price off-by-one; EMA-seed flap -> warmup gate) -
  evidence the test suite bites.
Calibrated defaults sit on the robust plateau (anti-overfit law): 14/17 neighbors robust; margin 25 kept as variant.

w226_adaptive_pair DRAFTED + PARENT-GATED (parent, 2026-12-03 11:5xZ; `<internal-notes>/w226_adaptive_pair.sh`
@ windows 38df0c4; NOT dispatched - prod-down requires explicit lab decision). Single binary build-spec3
(pins re-hashed same day: llama-server 032d17bc7b07 + 5 libs + fnfl-drive 3813d5da), arms
R0 adaptive-off (= today's prod verbatim control: all three arms carry the live R2 cascade tuple copied from
the launcher, membership-checked - a new post-cutover precondition `_ensure_prod_shape` REFUSES if the launcher
lacks the cascade flags or already carries an adaptive flag) | R1 adaptive-on defaults (64/64/50 stated
explicitly) | R2 adaptive-on + cascade-adaptive-on. Bars implemented as PAIRGATE-ADAPTIVE: per-band tok/s
>= control - 1.0 (WALL LAW), genuine adaptation (d-hist >= 2 distinct depths, depth 3 ran, >= 1 policy change
else ADAPTIVE INERT), changes bounded changes <= spec/16+32 (FLAPPING -> COSTS), text-identity rep4 within
0.05 (else TEXT-SHIFT), metrics-fill + adapt_* strict cells (R0 bare = off-invariance witness), vrambar
three-tier law verbatim (HARD 32400 > INERT/COSTS/SAFE in verdict precedence; per-gate 32100 disqualification).
Settings proof extended: every arm must self-declare cascade AND adaptive state ("adaptive depth on|off (J12:
...), gate coupling on|off", real OFF format carries flag defaults - the w223 take-1 lesson applied up front).
Gate results: `bash -n` ok; `_selftest` rc=0; shellcheck -S warning clean; 3 negative controls fired (masked
--top-k mutant refused; adaptive-tuple R0-mutant trips the absence contract; coupling-stripped R2-mutant trips
the R2 contract); candidate `--help` carries all 5 adaptive knobs; witness fixtures discriminate 3x3; census
harvest + all 8 verdict branches unit-exercised on synthetic real-format logs. Quirks caught at the gate:
bash 5.3 unbraced `$ARR[0]` expansion, jq 1.8.1 `.args = (del(...))` mis-nest, one fixture group-index slip.
Window INSTALLS NOTHING (w225's install machinery stripped; handback note tells the parent to write the §20
verdict). Soak continues meanwhile as third witness. Dispatch line (canonical, only on operator go):
`~/bin/runbg w226 -- bash -c 'cd <internal-notes> && export PATH="/usr/bin:$PATH" WH_PROD_DOWN_DEADLINE=2700
WH_IDENTITY_ALLOW_MISSING="blk.48." WH_IDENTITY_ALLOW_SLOWER=1 WH_IDENTITY_CANDIDATE_EXTRA=~/models/
flash-next/test-xxs-q8tbl/Qwen3.8-Flash-Next-GSQ-RCO-Q8PLE-00002-of-00002.gguf DEEP_TOKENS=900 &&
`./orch2.sh $PWD/w226_adaptive_pair.sh'` then `~/bin/waitfor w226 -t 3600` in the same call.

TAKE-1 RESULT (dispatched 11:55Z pid 61202, rc=1 at 12:05Z, 631s; prod handed back CLEAN - pid 75555,
exe md5 f57254d4, R2 flags live, health ok): the metrics gate did its job and exposed an ENGINE DEFECT.
PAIRGATE-ADAPTIVE = **ADAPTIVE INERT**: all 40 request lines per ON arm printed
`d used, speculative steps 1:0 2:0 3:0 4:0; policy changes: spec_d 0, cascade gate 0`, while the engine's
own /metrics showed `fnfl_adaptive_d_hist{d=1} 13, {d=2} 10, {d=3} 6924, changes_total 23` (both ON arms,
identically). ROOT CAUSE (parent-verified in source): `adaptive_depth::on` defaults **false** and NOTHING
in the fork ever assigns it (grep: no `adapt_d.on`/`adapt_c.on` assignment anywhere; same for the cascade
coupling's `on`) - the config gate `c_.adaptive_d` opens the observe CALL SITES, but `observe()` early-returns
on `!on`, so the controller never arms: `depth_or` returns the config depth verbatim, `d_used` stays 0.
The 13 d1 + 10 d2 steps + 23 transitions are llama's own warm-phase draft-depth ramp (13+10=23 transitions,
identical on BOTH ON arms) recorded by the server decode loop's independent J12 histogram - not the policy.
Economically the ON arms were behaviorally IDENTICAL to today's prod: d_acc_step = +0.000 in every priced
band, rep4 993.62 bit-identical across all three arms, wall law clean (max |Δtok/s| 0.10), VRAM byte-equal
31782/31862 all arms, greedy anchor held, cascade tallies live (casc_spec 6947). So: adaptive-ON is
CONFIRMED SAFE-but-INERT at prod shape until the wiring is fixed. Off-invariance holds at every level
(R0: zero adaptive lines, no fnfl_adaptive /metrics rows). FIX (CPU-side, next): wire `adapt_d.on/window/
cooldown/margin` + `adapt_c.on` from engine_config at the slot-controller bind + regression test asserting
armed-from-config and off-invariance; build-spec4; w226 take-2 on the SAME script (gates unchanged -
strict adapt_* cells will arm the proof). Prod-down for take-2 requires a fresh lab decision.

ARMING FIX DONE + GATED (engine child 403b579 on fnfl-spec/adaptive-d, parent-reviewed and pushed to gitea):
`fnfl_arm_adaptive()` (adaptive_depth.h) copies the five config adaptive values into both slot controllers;
bound at engine::init slot loop beside the cascade bind (runtime.cpp:366) and re-armed on config drift in
step() beside the cascade rebind (:1147); lagging memory (EMAs/reach/cooldown) survives rebinds;
off-invariance by construction. Regression section 7 in adaptive_depth_test.cpp drives the REAL helper:
off-config reproduces take-1's all-zero inert shape; on-config flows observations (d_used[3]==steps - the
defect guard); rebind preserves memory. Suite **1645/0** parent-reproduced (was 934). New candidate
**build-spec4**: llama-server a27f2893647e540ebdce83b5350a60fc (impl 88b8d6ef, llama 171bbeb2, common
4c26d29f, ggml 6c1c9415, ggml-base 6c745e1a, fnfl-drive abf206bb); --help carries all five knobs; ldd
clean. Build-rail datum: configure MUST pin `-DCUDA_cudart_LIBRARY=$HOME/opt/cudart-12.8/lib/libcudart.so`
(system 12.4 reddens fnfl-drive's cudaGetDriverEntryPointByVersion link). w226 repinned to build-spec4 (windows 9b52e68/de4e191; `_selftest` rc=0 re-run after repin). TAKE-2 dispatch = same canonical line,
awaits fresh operator prod-down ruling.

TAKE-2 RESULT (dispatched 12:22Z pid 87264, rc=1 at 12:33Z under the strict adapt_changes cell, 631s; prod handed
back CLEAN pid 101464 md5 f57254d4 health ok): **ARMING GUARD PASSES** - ON arms now log real depth usage (39
adaptive request lines each; d-used warm probes 12 d1 + 10 d2 + ~6908 d3). The controller is SETTLED AT d3: zero
spec_d changes across all 40 legs - the economically correct hold on census-shape traffic (§13 plateau: d3 optimal).
R2's gate coupling fired genuinely (46 per-request cascade-gate changes; cascade fired 62.3% -> 64.1%, hits 3952 ->
3973) but COSTS: deep band -0.007 acc / -0.33 tok/s and peak1 32126 > 32100 (GATE-DISQUALIFICATION; R1 byte-equal
clean 31782/31862). Text identity exact (rep4 993.62 all arms), wall law OK, off-invariance holds (R0: zero lines,
no /metrics adaptive rows). HARNESS AMENDMENT (bar bug found by take-2, windows 6b6e7e3/4b5e220): demanding
changes>=1 conflated activity with correctness; INERT now means NEVER-OBSERVED (steps==0, the take-1 arming
signature); a settled arm grades SAFE with settled=YES reported; adapt_changes metric cells bare. Amended bar
re-graded take-2's real data to **ADAPTIVE SAFE (settled)**; 9-branch pairgate regression re-exercised; selftest
rc=0; shellcheck clean. J12 MEASURES-ONLY VERDICT: adaptive depth pays NOTHING at census shape (holding d3 is
already optimal) and costs nothing (R1); gate coupling pays slightly NEGATIVE. Graduation is now an operator
ruling about insurance value vs complexity - depth coupling OFF stays; whether the depth controller ships as
drift insurance (armed dark vs armed live vs closed) is the open question.

AMENDMENTS + GAP ANALYSIS (operator challenge 2026-12-03: VRAM-gate churn, fixture-bug cost, wrong-shape
testing, soak value - all accepted, all landed):
(1) VRAMBAR TRANSIENT LAW (windows bed9624/a296ee0...6464ec2 chain): bar read from probe SERIES as SUSTAINED
(>2 probes >32100 past warm window max(12,n/8)); PLE warm bloat (take-2 datum: 32126@probe8/72, steady
31770 = byte-equal control) reported as a datum, never gate action; HARD 32400 stays max-based, pre-verdict.
Replay of take-2 real data: GATE-QUALIFIED, warm transient reported. Skill law updated (vision-probes-borrow).
(2) FIXTURE COST: <internal-notes>/pairgate-replay.sh (6464ec2/a29ee09) - CPU bench replays ANY window's
pairgate law against newest REAL run dirs + 9-branch synthetic battery in seconds; LAW: bar amendments
pass the replay BEFORE any dispatch; full-arm takes measure, never debug fixtures. Battery 9/9 green.
(3) WRONG-SHAPE GAP: both w226 takes measured the controller on SYNTHETIC packs (40 forced legs); prod
traffic (513 soak requests, band-mixed) has NEVER been seen by an armed controller. tools/census/census.py
extended (e5c82be): cascade+adaptive line attribution + adaptive.tsv + per-request detail with
changed-vs-unchanged acceptance; validated 39/0 against w226 real logs, prod soak no-regression. The harvest
for a real-shape test exists NOW.
(4) J12 EXPLORATION STATUS - honest ledger. TESTED: arming correctness (1645/0 + live guard), off-invariance
(request-line + /metrics), text safety (rep4 bit-identical), wall law, behavior at census-shape synthetic
(d3 hold = correct, zero changes), gate coupling priced NEGATIVE (-0.33 deep, -0.007 acc). NEVER TESTED:
controller armed on REAL traffic shape; degraded-content legs where d3 is not optimal; context-pressure legs
(deep xdeep chats - the habitat where depth policy plausibly pays); indicator validity (do window/cooldown/
margin EMA signals fire at real need points?). VERDICT: branch is proven inert at the tested shape, NOT proven
dead. DECISIVE CHEAP TEST (soak-armed observation): arm adaptive-d ON (coupling stays OFF) in the prod
launcher, operator restart, passive census adaptive harvest days later - zero windows, zero prod-down.
Kill-or-bless: zero changes on real traffic => conclusively dead (nothing to exploit); fires correlated with
acceptance dips => indicators work on real shape, take-3 prices them; fires without dips => wrong indicators,
fix cheaply or kill. Soak's answered role: drift watch + this habitat test; dark soak buys nothing new.

## 19. CUTOVER VERIFIED LIVE (10:36Z boot) + literature mirror (operator-supplied Gemini analysis)

SOAK RE-HARVEST 11:36Z (parent, `out/20261203-soak-census/`, census.py --ref cascade-subst@fd04ea5;
183 requests in the cutover era 20261203-103602, up from 84 at first snapshot):

| band | n | acc tok/step (census §6 → now) | tg tok/s (§6 → now) | Δ tok/s | step wall (baseline 14.19-14.20) |
|---|---|---|---|---|---|
| short | 70 | 2.31 → **2.83** (chain compl 0.322→0.629) | 228.5 → **254.1** | **+11.2 %** | 14.06 |
| mid | 54 | 2.09 → 2.12 | 214.4 → 209.2 | −2.4 % | 14.19 |
| deep | 22 | 2.07 → 1.86 | 211.8 → 204.3 | −3.5 % | 14.05 |
| xdeep | 37 | 2.06 → 2.07 | 209.8 → 212.3 | +1.2 % | 14.08 |

Observational reading (era-level, content mix varies — not causal): short band strongly positive, xdeep
flat-positive, step wall unchanged in all bands (engine-side cost flat, consistent with §19 first-traffic
reading). mid/deep medians sit slightly below baseline; with n=54/22 and a different content mix this is
within observational noise, NOT a revert-tier trigger. Watch continues; causal verdict belongs to w226.

Post-restart battery GREEN: pid 9367 serving build-spec2 (md5 f57254d4); header git:fnfl-spec/cascade-subst@fd04ea5;
`cascade lookup on ... mode substitute, substitute gate order >= 3, lead >= 1`; settings slots 2 / d 3 / sparse kept;
/metrics fill live (24.8k draft / 17.3k accepted). FIRST REAL TRAFFIC: xdeep leg (24,576-token Hermes turn!) fired
3095/7942 spec steps substituted (39 %, 2264 cascade-accepted tokens); mid 47/201; step-wall medians 14.16-14.58 ms
vs census baseline 14.19-14.20 -> engine-side cost unchanged. The "slower tok/s" impression coincided with a
compaction-sized prompt (24.5k generated tokens in one request) - engine economics look normal; soak watch continues
(§18): band tok/s vs census 228.5/214.4/211.8/209.8 over the next hours; revert tier (a) if anomalous.

Literature mirror (docs/lit-mirror-hybrid-ngram-neural-20261203.md; operator/Gemini 2026-12-03), assessed:
* **Our niche is real**: MTP-first + post-rejection n-gram SLOT SUBSTITUTION is genuinely distinct from published
  hybrids - Talon (parallel competing drafters), Hybrid Spark (per-step drafter selection / tail-append), vLLM-NIM
  tiering (n-gram FIRST, neural fallback - our inverse), SpecInfer/EAGLE trees (branch masks). Substitution is the
  row-free choice for a fixed verify width - the exact reason J10-append died and subst lives (append needs a 4th row).
* **Their bias caveat is the §7 biased-coupon question - and our data already answers it**: substitution can only
  change acceptance odds vs the coupon slot, never inject unverified text (target still verifies every substituted
  token; greedy legs anchor-matched the family md5 across all arms); sampled-leg outputs were text-identical across
  OFF/subst arms in three windows. Theory says a distribution shift is *possible* in principle at temp>0; empirically
  undetected at our leg counts. Stays a monitored item via live fired/hit rates, not a blocker.
* **Direct feed to §14 adaptive-depth**: Hybrid Spark's calibrated per-step drafter selection is the published form
  of the operator's two-knob controller; the n-gram-FIRST ordering (vLLM tiering) is a natural third experiment
  once adaptive depth exists (which drafter anchors the chain, which backfills - band/workload dependent).
  Queued behind the soak watch.

## 18. CUTOVER EXECUTED (operator direct-path ruling 2026-12-03 10:2xZ): launcher installed, restart pending

Window protocol retired for this cutover after 5 prod-downs taught us the candidate is safe but the in-window
install plumbing carries harness quirks (w225 take-2 `installed config failed validation` - unreproducible
standalone; take-1 was a false DEFER from note-parsing; both left prod untouched via the fail-closed law).
DIRECT INSTALL (CPU-side, no prod-down):
* Launcher `~/config/llama-launch/flash-iq3.json` v7751f339 (was 3ea150ff): .binary ->
  build-spec2/bin/llama-server (candidate f57254d4), args 64->72 (+ `--fnfl-cascade-ngram 4
  --fnfl-cascade-mode substitute --fnfl-cascade-min-order 3 --fnfl-cascade-lead 1`), note updated with
  provenance + rollback point. Validated before mv (binary/flags/numactl/spec-d all present).
* Rollback point: `flash-iq3.json.pre-cascade-20261203-w225` (md5 3ea150ff = exact baseline config).
  Revert tiers: (a) drop 4 cascade flags = baseline economics on candidate binary; (b) restore snapshot =
  exact baseline (binary 6cd62324 too).
* PENDING: maintainer restarts `llama-launch flash-iq3` in tmux (infra restart is operator-run).
* INCIDENT (10:3xZ, recovered, prod never went down): first install pointed .binary at
  `~/workspace/llms/forks/fnfl-speculative/...` - does not exist: `~/workspace` = swift-build tree,
  `~/v100` = SEPARATE dir (build-leakhunt's workspace spelling misled me). llama-launch's `-x` check
  refused to start (correct fail-closed); the operator's rollback attempt stopped the old prod process
  but relaunch kept it alive - prod verified serving build-leakhunt (pid 6281, health ok) throughout.
  Launcher re-installed with REAL path `<internal-notes>/worktree/build-spec2/bin/llama-server`;
  `llama-launch --dry-run` GREEN (binary sha256 5a6ec158..., git:fnfl-spec/cascade-subst@fd04ea5, model ok).
  Lesson banked to memory+skill: never assume path aliases on this box; dry-run every launcher edit.
* PARENT VERIFICATION after restart (checklist): :<prod-port> health ok; serving binary path = build-spec2 (md5
  f57254d4); server.log header git fnfl-spec/cascade-subst; FNFL settings line `cascade lookup on ...
  mode substitute ... order >= 3, lead >= 1`; live /metrics spec counters non-zero + per-position rows 3;
  then a real-traffic soak watch (census bands) for fired/hit rates + tok/s vs §6 baselines (short 228.5,
  mid 214.4, deep 211.8, xdeep 209.8 tg tok/s; expect +2..4%). Any anomaly -> revert tier (a) first.
* Baseline definition update: baseline lineage (8d20584/leakhunt-borrow) remains the FORK POINT; prod pin is
  now f57254d4 (recorded in .hermes.md + memory). Future windows pin the candidate as prod family.

## 17. VRAM root-cause COMPLETE (child `sa-0-dd53097d` + parent verification): NO LEAK — warm-phase capture transient, config-independent

Child report `out/20261203-vram-forensics/{report.md,analysis.json}` (parent spot-verified: zero
cudaMalloc/backend-alloc hits in `fn/runtime/cascade_ngram.h` + cascade cpp; substitution tail vector is a
host RAII `std::vector` per step; fit-gate lines confirmed in notes.tsv; JSON valid):
* **Substitution path allocates ZERO device memory** (host-only tables 4-327 KiB; writes into the existing
  `s.prop[s.d-1]` buffer). Operator's old leak shape (vision `borrow()` loop) was fixed by b29e186/8d20584
  and is dormant in these arms ("host route... 0 weight or scratch MiB resident").
* **Spike vs counters: no correlation** (|r| < 0.35 all pairs). Decisive: w223t3 vs w224t2 have byte-identical
  counters yet 0 vs 3 spikes; the LARGEST spike (+398) hit a cascade-OFF arm; probe 9-10 (t 18-21 s) precede
  any cascade execution structurally. ON-skew not significant (Fisher p=0.273).
* **Serve loop leak-free**: end values byte-identical 12/12; uniform +116/card load->generate ladder.
* **Refinement (loud)**: the spike is REAL — the harness's own 32100 fit gate FAILs on warm peaks (96 graph
  captures at 19.5 s + a 3872-row all-eager job on card 1), including control arms. Quantized levels
  {32126, 32168}. **The cutover constraint is the warm peak, not the cascade config** — prod already
  carries this warm-peak behaviour; expect occasional fit-gate reddens in future windows regardless of
  candidate. Probe cadence corrected: 2 s (plateau evidence is dense, not sparse).
* Diagnostics D1-D4 designed (sub-second cudaMemGetInfo ON/OFF; malloc/free diff; arena census; LSAN
  balance test) - none needed for the cutover decision; bank for later if the warm peak ever matters.

CONSEQUENCE: the operator's pre-install blocker (root-cause) is CLEARED. Target gate per ruling: R2.
w224 per-gate + tie-break amendments committed (windows 42df8cf-lineage) so gate machinery matches the ruling.

## 16. Operator ruling (2026-12-03 ~09:40Z): NO take 4; target gate R2 ("I like MORE", R1/R2 difference is noise); VRAM ballooning must be ROOT-CAUSED before any install; correlate VRAM deltas with documented counters; subagent dispatched for the investigation.

Correlation pass (parent, all four completed takes, per-arm card-1 probe series):
* END-OF-RUN totals are BYTE-IDENTICAL on all 12 arm-runs: 31862, cascade ON or OFF, spike or no spike.
  A leak-per-iteration signature (allocate-more-each-loop-no-cleanup) would raise the END value in ON arms
  during the long flat leg pack; the plateau (samples 10..65, ~31770) is identical in every arm. This is
  the strongest available evidence AGAINST a substitution-path leak in the served-request loop.
* The spike is always at probe 9 (~1 boot phase: ple-warm/smoke start, BEFORE the leg pack): single-sample,
  returns to baseline next probe. Magnitudes: R0 {31862, 31862, 32168, 31862}, R1 {32168, 31862, 32126,
  31862}, R2 {32126, 31862, 32168, 32168}. NO monotonic correlation with fired/hit/accepted counts (R2
  spikes 3/4, R1 2/4, R0 1/4 - but R0's spike in w224t2 proves the event exists with cascade OFF entirely).
* Known limits: 10 s probe cadence can hide sub-~80 MiB/sample slow growth; the warm phase precedes any
  substitution step, so the spike cannot be a substitution-STEP cost - but substitution activity can
  modulate warm-phase graph/allocator capture (decision-variant capture runs AFTER settings; ON configs
  capture more variants). This is the candidate mechanism the child is dispatched to test/disprove.
* Per-gate + tie-break amendments stay in the script (uncommitted) - they encode the ruling (R2 preference
  unless disqualified; noise-tie handling) for whenever the diagnostic says all-clear.

## 15. w224 take-2 (09:13Z): law worked, launcher UNTOUCHED, bar proven miscalibrated

Fresh 3-arm pack green (all fitstate=1): fresh control confirms economics REPRODUCIBLE across windows —
primary short +0.027/+2.28(R1)/+2.34(R2); deep +0.097/+9.42 (R1), **+0.111/+8.03 (R2)** (vs take-3 deep
+0.111/+6.00 — accept delta identical to 3 decimals). Verdict line: SUBST PAYS.
VRAM: **the CONTROL arm itself peaked 32168** (>32100 bar) — warm-page-cache boot transient, identical to
the ON arms' (32126/32168). Proof the transient class is a property of prod shape + boot state, NOT of
cascade-ON. KEEP decision correctly DEFERRED on vrambar FAIL; launcher byte-identical (md5 3ea150ff…, no
snapshot, prod verified on build-leakhunt healthy).
BAR AMENDMENT (windows 42df8cf, parent): three-tier law — HARD ceiling 32400 any probe (600 MiB above
every peak ever seen in this family); attribution FAIL only when an ON arm breaches 32100 while R0 does
not; BAR-CALIBRATION note when R0 also breaches. Offline replay of take-2 data under the new law:
KEEP| R2. Take 3 dispatched 09:2xZ pid 200813 (same pack + amended bars); on KEEP it installs the cutover.
Lesson banked to skill: a bar that the control arm breaches is a bar bug, caught by keeping controls in
cutover windows.

## 14. Adaptive-depth design directive (operator, 2026-12-03) + queued design

Operator framing (recorded verbatim-in-substance): adaptive draft depth is a LAGGING indicator — use the
RECENT accept-rate stream to decide whether to extend depth, TCP-window style; there are now TWO depth
knobs to steer (GPU `--fnfl-spec-d` rows and the CPU cascade gate), and the correct knob is workload- and
depth-dependent; CAUTION: synthetic stems are easy for spec drafters to predict — policy must be validated
on real traffic (packs already carry real r2/r5 stems; the §6 census is real prod traffic).

Design sketch (queued, CPU-side first):
1. Policy table from existing data: per census band, the measured marginal value of each knob (row prices
   w201: d2->d3 +1.13 ms, d3->d4 +2.46 ms; cascade substitution row-free with fired/hit/accept deltas from
   w223 takes) defines a starting depth choice per band — the static "slow-start" init.
2. Engine-side lagging controller: per-slot sliding window of last-k spec-step accept counts (data already
   exists post-B: step ledger d/a; per-request medians already logged). Rule shape like AIMD: increase
   spec_d while recent accept-per-step > threshold_T1; decrease on < T2; cascade gate params adapt on
   hit-rate EMA (the two knobs compete for different token classes: cascade targets deterministic
   continuations, MTP targets semantic prediction — the controller should prefer cascade when hit-quality
   is high AND fired-rate high, MTP depth otherwise).
3. Anti-overfit law: thresholds must be fit on real-traffic eras (census), validated by a paired window on
   real stems only; synthetic tg1-6 rows remain comparability bridges, NOT policy inputs.
4. Prototype as default-off knob trio `--fnfl-adaptive-d 0|1` (+ window sizes), branch off the (post-w224)
   baseline; measure like w223 with the metrics-fill per-pos counters as the sensor.
Depends on: w224 outcome (baseline moves if cutover installs). Do NOT confuse with DMTP's per-position
acceptance (same data, different use: adaptive depth uses the TIME axis, §6 census uses the POSITION axis).

## 13. w223b take-3 CONFIRMATION (deep band, DEEP_TOKENS=900): SUBST PAYS HARDER (rc=0, 2026-12-03 08:44Z; run `out/20261203-083426-w223_cascade_subst/`)

All arms fitstate=1; anchor held; outputs again text-identical (rep4 993.62 all arms); metrics-fill green
all arms (drafts ~18k, accepted 15.6k-15.8k); prod handed back healthy.

| band | R1 subst(2,2) | R2 subst(3,1) | fired / hit (aggregates) |
|---|---|---|---|
| short | +0.027 acc, +2.10 tok/s | +0.027, +2.08 | R1 53.1% / 87.2% |
| **deep (new)** | **+0.097 acc, +9.36 tok/s** | **+0.111 acc, +6.00 tok/s** | R2 62.3% / 91.4% |

* **Mechanism story CONFIRMED**: the gain GROWS with band depth — deep-band accept deltas ~3.5-4x the short-band
  deltas, exactly where the §6 census says MTP chains decay. Deeper legs also raised the fired rate (53->62 %).
* **VRAM CLOSED**: take-3 peaks = **31782/31862 on ALL THREE arms, byte-equal**, bar OK. The take-2 32.1k burst
  was boot-conditional warm-up noise, not a cascade property (§12 stands, now double-confirmed).
* Gate-choice datum (honest ambiguity): R2 has the higher hit rate and the bigger deep accept delta, but its
  deep tok/s median (+6.00) sits below R1's (+9.36) — band medians are request-level and the substitution
  counterfactual is not decomposable. Resolution belongs to the cutover window itself (its legs price both
  gates at prod traffic shape); proposal below defaults to R2 gate (62.3% fired, 91.4% hit) with the
  keep/revert bar = per-band tok/s non-negative AND deep-band accept delta >= +0.097.

**STEP 3 PROPOSAL (lab decision required to dispatch): `w224_cascade_cutover`**
w220-class protocol: prod DOWN -> candidate (`build-spec2`, md5 f57254d4…, branch fnfl-spec/cascade-subst)
boots ONCE with launcher bits + `--fnfl-cascade-ngram 4 --fnfl-cascade-mode substitute
--fnfl-cascade-min-order 3 --fnfl-cascade-lead 1` -> full measurement pack (identity/anchor pack vs family
anchor; no OFF arm needed — OFF economics are now established by w223 takes 2-3) -> if keep-bars hold,
launcher flips the three cascade flags (backup file + rollback line in the JSON, the mmproj-host precedent)
-> prod relaunched on candidate binary -> post-cutover handback proof (:<prod-port> identity, health, metrics fill).
Revert path: launcher flags off returns to exact baseline economics; binary rollback to build-leakhunt pin.
Draft lives at <internal-notes>/w224_cascade_cutover.sh.draft; parent-gated as always; NOT dispatched without
an explicit operator prod-down + keep-decision ruling.

## 12. VRAM-delta root cause (CPU-side forensics of w223 take-2, 2026-12-03)

The `vrambar FAIL` was measured against a TRANSIENT, not a footprint:
* Static accounting is BYTE-identical across arms (graphs 116/74 MiB, frame 61.5, KV 3144.90,
  PLE pool 1275.0 x2, boot log MiB census identical).
* Per-sample card-1 probe series: all three arms sit at 31482 -> 31770 steady during the leg pack,
  slow identical creep to 31862 (KV pool filling — the known prod pattern). The cascade-ON arms show
  a ONE-SAMPLE transient at warm-up: R1 32168, R2 32126 at the 9th probe (during ple-warm/smoke start),
  back to 31770 by the next sample. R0's same-phase samples top at 31746.
* VERDICT: cascade-ON adds **no persistent VRAM**; the bar reddened on a ~390-490 MiB one-shot burst
  (first-activity transient, plausibly allocator workspace for the first substitution-carrying graph
  replays; exact allocation UNVERIFIED and not worth chasing while steady state matches the control).
  Steady-state peak in ON arms = 31862 = R0 exactly. The card-1 concern is downgraded from
  "+264-306 MiB footprint" to "warm-up burst within 600 MiB of the 32768 ceiling, same as prod".

## 9. APPROVED PLAN of execution (lab decision 2026-12-03 06:57Z)

> "Your current plan is approved. Run your CPU only audit, then work through the steps, **including
> reopening J10**. If a step provides results that inform or mutate the plan we can adapt from there."

This section is the authoritative plan of record; if context is lost, resume HERE (STATUS §8 board +
§9 plan +
`~/logs/_misc/waitfor-RESUME.md` during dispatched phases). Gates still apply per step: harness-template
windows only, wake contract, no endpoint contact during prod-down, every candidate must clear the §5.3
break-even arithmetic on paper before dispatch.

| step | what | kind | status |
|---|---|---|---|
| A | Draft-subset coverage audit: subset semantics in the engine (does the 65k head restrict drafted tokens), subset file composition, coverage of real token traffic | CPU-only | **DONE** — §7: subset covers 99.28% of traffic tokens; not the bottleneck (response-side coverage deferred to post-B telemetry) |
| B | Metrics fill: fork candidate branch off `8d20584`; fill `n_accepted_per_pos`/`n_draft_*` from the engine step ledger (fill-site design from step A's forensics) | branch + build (no prod) | **BUILD GREEN** `fnfl-spec/metrics-fill @ 123f220`, `build-spec1/bin/llama-server` md5 `31cb6d06e681722c9d9ea7dd1ce4808f` (sha256 `5e6efaf24e5e…`); takes: 1 UI gate (seeded stub trio), 2 kv_pool isystem gap (fixed in configure), 3 green. Proof of fill = window 0. |
| C | J10 REOPEN authorized: cascade **substitution** variant (lookup token REPLACES the last MTP draft slot, zero row cost — the variant named-but-not-dispatched by the 2026-11-26 ruling), rebased onto `8d20584` (merge-base `09e18b8` is in prod lineage); design gate from step A/C census data | branch + build + window | **BUILD GREEN** `fnfl-spec/cascade-subst` (code tip `f230af0`), `build-spec2/bin/llama-server` md5 `f57254d47bd1ffab7ac6f92897914334`; flags live in `--help` (mode default `append` = w203 parity control); subst hooks verified parent-side on all 3 lanes (`runtime.cpp:1127-1129` step, `1345+1353-1355` joint, `1451-1453` pipe). Window draft in progress. |
| D | Window 1 (combined): paired A/B on candidate build — arms baseline vs substitution (vs metrics-only if separable), clone of `w203_cascade_flag_pair.sh` rails, break-even gate from §5.3 embedded | window (authorized via this ruling) | **DISPATCHED 2026-12-03 (w223_cascade_subst)** — parent gate 8/8 GREEN: clone provenance vs w221 (190 cascade/metrics additions, guards intact); selftest rc=0 reproduced; MY external mutant (CASC[0] injected) -> `CASC/CASC_GATE DESYNC REJECTED` rc=1; 12/12 pins re-hashed live MATCH; arm arrays lockstep (BIN/CFG/CASC/CASC_GATE x3, single binary); canonical bits sourced from LIVE launcher at runtime (port pinned 8943, deadline 2700, dispatch env from w221/w220 verbatim); out/ clean; prod health `ok` pre-dispatch. Ratified: numactl `--preferred=1` parity (= live launcher); VRAM bar 32100/card (= launcher's own override bar, w220 precedent — w221's 30500 was text-only fit-shape calibration). Deep/xdeep bands empty at default legs (mid-band priced); 8 embedded py blocks compile; draft md5 `0a99dc31…`. |
| E | Adapt step: read window verdict; if substitution pays, propose promotion ladder; if not, decide between rank-4 dense-vs-sparse A/B and closing the cascade line for good | decision | **VERDICT: `SUBST PAYS`** (w223 take 2 rc=0, 2026-12-03 08:23Z) — see §10; promotion ladder proposed, awaiting lab decision (VRAM asterisk open) |

**w223 take-1 forensics (2026-12-03 08:12Z, rc=1)**: prod handed back clean (200 after 21 s, warm mmap kept).
Failure was a WINDOW bug (mine to own via the draft): the R0 settings-proof regex expected
`cascade lookup off … mode off`; the candidate actually prints `… mode append …` when off (flag default).
Correct R0 boot was aborted -> control empty -> metrics gate reddened the window. The settings-proof LAW
worked exactly as designed (fail-closed arm abort, prod untouched). Fix (parent, regex anchored on
`order 0`, verified 1/0 against real R0/R1 boot logs + selftest re-green) committed to the windows repo;
take 2 re-dispatched. PARTIAL DATUMS survive from take 1 and are PROMISING:
* **METRICS FILL PROVEN at prod shape** (mfill gates green on R1/R2): draft tokens ~6.7k, accepted ~5.85k,
  per-position rows 3 — the B patch fills `/metrics` live. The census-per-position goal is unblocked.
* **Substitution FIRES at the joint-lane prod shape** (the w203 dead-weight gap is closed):
  R1 fired 1173/2554 speculative steps (45.9 %) with 1022 committed hits (87.1 % of fired, 0.40 hits/spec-step);
  R2 fired 1423/2543 (56.0 %), 1310 hits (92.1 %, 0.52 hits/spec-step). Whether it PAYS needs the R0 control -> take 2.
* **VRAM watch**: R2 card1 peaked 32126 MiB in take 1 — 26 over the ratified 32100 per-card bar. Bar NOT moved;
  if take 2 reddens on it for R2 that is itself the datum (borderline arm at prod headroom); R0/R1 harvest stands.

Working branch designated: `fnfl-spec/cascade-subst` off `8d20584`, worktree `<internal-notes>/worktree`
(child creates it; parent reviews + commits + builds there). Build rails (skill `v100-window-ops` ->
`references/fork-build-recovery.md`, loaded 2026-12-03): configure quartet `-DCMAKE_CUDA_ARCHITECTURES=70`,
gcc-13/g++-13 pinned (g++-15 breaks the link), cudart set + `~/opt/cudart-12.8`; UI asset gate (pin
`LLAMA_UI_ARCHIVE` + seed the stub trio after the first red take); new flag plumbing order
common.h -> arg.cpp -> fnfl_glue -> fnfl_config field + server-context copy line (BOTH structs) +
SETTINGS-line print; new telemetry on its OWN stderr line (never widen `FNFL request:`); standalone
host-side unit before full build; commit to the named branch before dispatching the build (build scripts
refuse a dirty tree); build dir `build-spec1` beside the prod builds in the worktree checkout path.

Subagent doctrine: one live child at a time; child does research/design/CPU audit only (no builds,
no prod, no checkouts in others' worktrees); parent builds, reviews child patches line-by-line
(`bash -n`/`py_compile`/read), dispatches windows.

SOAK-ARMED OBSERVATION STAGED (12:5xZ): launcher edit DONE per operator go - flash-iq3.json 673a6278 ->
7ac8b2c1: binary build-spec4 a27f2893 (adaptive-d@403b579; R0 arm = prod-shape proven identical) + cfg VERBATIM
from take-2 proven cfg-R0 (R2 cascade) + --fnfl-adaptive-d 1 (coupling OFF), numactl/env/model unchanged,
dry-run OK; snapshot pre-adaptive-20261203 (673a6278). LIVE TRAP found+fixed en route: launcher file had
drifted to pre-cutover shape while pid 101464 serves cascade-live shape (next handback would have un-promoted
prod) - reconciled per promotion-gates rule 10 case A (record: HUB/LEDGER/20261203-j12-adaptive-soak-armed.md).
AWAITING OPERATOR RESTART (tmux llama-launch). Harvest staged: cron j12-adaptive-harvest bb3bdf3664b8 daily
07:00Z (~/.hermes/scripts/adaptive-harvest.sh, CPU-only; pre-restart dry run correctly reports no adaptive
lines yet). Operator note: samples may be sparse (work moves to another project for a while) - the harvest
just watches eras; sparse traffic is fine for the zero-changes/dead reading, dense needed only for fires.

SOAK-ARMED OBSERVATION LIVE 13:03Z: operator restarted; era 20261203-130331 = adaptive-d@403b579 (pid 120415,
exe a27f2893), settings line 'adaptive depth on ... gate coupling off' VERIFIED, R2 cascade + numactl live,
shim completion green. First harvest green (4 adaptive requests, d3-only, 0 changes - pipeline proven, datum
pending traffic). Operator plan: work moves to another project until that project needs a window, then returns -
harvest cron accumulates the kill-or-bless datum meanwhile (sparse traffic suffices for the zero-changes/dead
reading; fires need denser usage, and that project's own window dispatch is a natural prod-down moment if a
take-3 follows a positive reading).

SOAK-ARMED READING (14:59Z harvest, era 20261203-130331, multi-project real traffic): 571 adaptive requests
across ALL bands (short 213/mid 200/deep 85/xdeep 73), 177,933 spec steps used, d-histogram 1:1 2:0 3:177933
4:0, **zero policy changes** (spec_d 0, gate 0). Statistical note: a zero-claim needs no big n - 178k steps is
sufficient. READING: J12 dead under the current content mix; the lagging indicators (window 64, cooldown 64,
margin 50) never saw arbitrage. Controller stays available-dark (armed ON in prod costs nothing measured;
keep cron watching for content drift - a fire correlated with acceptance dips would reopen it with evidence).
WHY IT IS DEAD - the substitution already harvested the arbitrage (operator hypothesis CONFIRMED by data):
acceptance is now nearly FLAT across context bands (chain-complete short 26.3% / mid 10.5% / deep 22.4% /
xdeep 17.8%, acc med 2.09-2.30), fired 62% hits 91-92%: the ngram substitution cures the bad-draft-token
failure the depth knob existed to manage. Acceptance variance was the disease; subst is the cure; adaptive
depth is the redundant vaccine. ONE honest caveat: d4 post-subst economics are only weakly probed (controller
EV uses w201 PRE-subst wall prices; it never widened in 178k steps, but that is not a measured counterfactual).
NEXT EXPERIMENTS (ranked): J13 = depth re-sweep POST-subst (2-arm window d3 vs d4 on the substituted engine;
settles whether subst RAISED the optimum; cheap, first window candidate). J14 = PREDICTION ORDER - ngram-then-MTP
(mode 3 unimplemented; modes today 0 off / 1 append / 2 substitute): draft the prefix from the lookup chain
BEFORE spending MTP draft passes, MTP fills after the first lookup miss; evidence base: 91% substitute hit
quality + 62% fired + MTP draft passes are the GPU-expensive half of every spec step; biggest untested axis.
J15 (deprioritized): extension of substitution to the 38% never-fired steps = the phase-B gate-coupling knob,
already measured NEGATIVE (-0.33).

J13 WINDOW DRAFTED (w227_depth_resweep.sh, windows repo): 3 arms on the LIVE build-spec4 binary, ALL
ARMS ADAPTIVE-DARK (the launcher's --fnfl-adaptive-d 1 is STRIPPED from every arm cfg - a live controller
would confound the fixed depth); R0 = d3 verbatim control, R1 = d4, R2 = d2; adaptive-dark law gates the
census (any adaptive line = ADAPTIVE-DARK-VIOLATION); LOSSLESS LAW gate: greedy md5 must be IDENTICAL
across all three depth arms (speculative decode is lossless - a difference would indict the verify path).
Draft gate green: selftest rc=0, dry-run exact cmdlines, shellcheck clean, DEPTH battery 8/8 on the replay
bench (two synth bugs found by the gate and fixed: jq treats 0 as truthy so `0|not` silently stripped R0's
spec-d; a chained jq select re-bound `.` to the selected VALUE and orphaned flag values - binding law now
commented in _synth_cfg).

J13 MEASURED 15:32-15:43Z (w227_depth_resweep, run 20261203-153222, rc=0, 630 s) - VERDICT DEPTH COSTS;
J13 CLOSES WITH **d3 STILL THE OPTIMUM POST-SUBST**. Arms dark-verified (census adaptive rows = 0 on all
arms; settings " d 3/4/2," correct). Band deltas vs control: d4 short +0.356 acc/step but -0.97 tok/s;
d4 deep +0.414 / **-2.34 tok/s (wall-law breach)**; d2 short -0.412 / -5.86; d2 deep -0.733 / **-22.41**.
Pre-subst w201 said d3 optimal; post-subst d4 pays for its extra slot but NOT at the verify margin
(acc rises ~linearly with slots, each slot costs a verify row) and d2 collapses - the plateau is a sharp
local optimum, unchanged by substitution. LOSSLESS LAW HELD PERFECTLY: greedy md5 9237ab31139ec08de3d1ea
29d023ab3e IDENTICAL on all three arms (== family anchor; the substitute gate does not alter served text)
and rep4 993.62 identical. VRAMBAR TRANSIENT LAW PASSED LIVE (warm-only 32168 probes R0/R1 reported as
datum, never a disqualification; HARD ceiling 32400 clean) - the operator-ruled law worked end-to-end in
prod conditions. Synthesis contracts proven (d4/d2 arms carried exactly one spec-d pair; adaptive-dark
strip verified against the live launcher's --fnfl-adaptive-d 1). ECONOMIC CLOSED BOOK: the live shape
(d3 + substitute) harvests the whole speculative economics; adaptive depth (J12) and slot management
(J13) are BOTH redundant ON TOP of substitution - your hypothesis is now measured, not just consistent.
NEXT AND ONLY BIG UNTRIED AXIS: J14 PREDICTION ORDER (ngram-then-MTP, mode 3).
Prod relaunched build-spec4 a27f2893 d3 adaptive-ON (pid 233746) - soak continues untouched.

KNOB ATTRIBUTION (operator pushback 2026-12-03, code-verified): J12/J13 swept the MTP side ONLY -
s.prop[j]=draft argmax (runtime.cpp:164; the engine names s.prop[0..d-2] "the MTP prefix", :578). The ngram
side NEVER extends: lookup_subst returns ONE token written OVER a paid slot (s.prop[s.d-1]=tok, :610;
cascade_ngram.h:39 "REPLACE a paid MTP draft slot") - zero added rows, zero draft passes (why subst paid x5
without touching wall). No cascade CHAIN-DEPTH knob exists in the binary (only mode/ngram/min-order/lead/cap;
ngram 4 = KEY WIDTH, not depth), so deeper ngram chains and ngram-only steps have NO cost datum - the only
ngram-extension shape ever measured was mode 1 append (one extra row/step, lost to subst in J10). COST
ASYMMETRY: MTP extension = GPU draft passes + verify rows (priced, negative past d3); ngram extension =
host lookups (unpriced). UNMEASURED MECHANISM (code-visible): the subst key tail includes the MTP prefix
(:596-605), so widening to d4 injects a deeper, likelier-wrong MTP token into the lookup key - part of d4's
-2.34 tok/s may be substitution-quality pollution rather than pure row cost. An ngram-first design avoids
it. J14 (mode 3) is the only way to price the unpriced side.

J14 DEVELOPMENT + WINDOW AUTHORIZED (operator, 2026-12-03 ~16:2xZ, verbatim scope): "you are go for
development on J14. When development is complete you are also GO for the window... If the results justify
further development and testing because of positive outcomes you are GO for those tests. In the event of
negative results HOLD, let the system idle and shutdown and I will reassess after I wake and reapply power."
Operator is ASLEEP and unavailable to support: no escalation path, so on any negative or abnormal outcome
stop - no retries, no re-dispatch, no launcher edits, leave prod and the box clean and idle for reassessment.
DESIGN: docs/J14-mode3-chain.md (worktree-chain, branch fnfl-spec/cascade-chain @ 4f0ef70, forked from
adaptive-d 403b579). Mode 3 "chain": gated ngram links drafted HOST-SIDE as a prefix (stop at first miss),
draft_step NOT called (legal because draft_step writes speculative cells WITHOUT advancing draft_n() -
target.h:399-400 - and step_close's draft_catchup advances it by the accepted rows). New knob
--fnfl-cascade-chain 1..4 (default 3, only meaningful with --fnfl-cascade-mode 3). Deliberately excluded:
MTP-after-chain hybrid (would draft from unverified links), adaptive depth / gate coupling (arms run DARK).
Implementation child sa-0-095961df (CPU-only, worktree-chain only, no GPU, no prod, local commits) - parent
gates diff + suites, then builds build-chain, then drafts w228 (w227 lineage: R0 = live substitute control,
R1 = chain 3, R2 = chain 1 = the depth response of the side that never had a depth; PAIRGATE-CHAIN with the
observation-not-activity INERT rule, lossless greedy-identity law, adaptive-dark zero law, transient vrambar
law verbatim). Watch-shape corrected (SKILL.md step 5 + dispatch-supervision environment clause): dispatch as
its own call, brief file, then waitfor as its OWN background+notify call, end turn.

J14 DEVELOPED (2026-12-03 ~17:00Z). Engine: branch fnfl-spec/cascade-chain @ f0ea19d (pushed gitea; forked
from adaptive-d 403b579). Cascade CHAIN mode 3: gated ngram links are proposed HOST-SIDE as a prefix (stop at
first miss/gate failure) and the step then runs NO MTP draft passes - legal because draft_step writes
speculative cells WITHOUT advancing draft_n() (target.h:394-401) while step_close's draft_catchup advances it by
the accepted rows. New knob --fnfl-cascade-chain 1..4 (default 3, only meaningful with
--fnfl-cascade-mode chain|3); witness: per-request 'FNFL chain: steps N, links 1:a 2:b 3:c 4:d; committed m;
mtp passes avoided p' (absent when off), /metrics fnfl_chain_* rows, settings line 'mode chain, chain length L
(gate order >= X, lead >= Y)'. Suites at build: fnfl-chain-test 64/0 (drives the REAL wiring helper
fnfl_arm_cascade_chain, incl. the J12 take-1 dark-unless-armed guard), fnfl-adaptive-test 1645/0 unchanged.
Candidate family build-chain: llama-server bb3dcf876bf211489da46effbf8d8485 (reproduced by an independent
ninja run), impl 1ee6f2ba, llama 6e804ec6, common 01fe2ca0, ggml 46ba4747, ggml-base 4e4b34b3, fnfl-drive
4d6ed899. Prod remains build-spec4 a27f2893 @ 403b579, untouched.
WINDOW: <internal-notes>/w228_cascade_chain.sh (port 8947, cloned from w227 lineage): R0 = substitute control,
R1 = chain 3, R2 = chain 1; spec-d 3 CONSTANT on every arm (depth-constant guard), 3/1 gate parity guard,
adaptive-dark on all arms, FAMILY-DISJOINTNESS guard replaces w227's identity guard, lossless law
(greedy md5 identical across arms), transient vrambar law verbatim. Verdicts: CHAIN PAYS / CHAIN FLAT /
CHAIN COSTS / CHAIN INERT (mode-3 arm with zero chain lines = never observed = engine defect, per the
observation-not-activity law) / CHAIN-CONTRACT-FAIL / TEXT-SHIFT / ADAPTIVE-DARK-VIOLATION / HARD-VRAM-FAIL /
METRICS-FILL-FAIL. Chain witness is harvested from the arm's own request lines (chain_harvest) and priced on
the census bands as before.
Draft-gate findings (all caught before dispatch, none required a window): (1) the arm-signature mask did not
know the new knob -> masked signatures differed -> arm guard correctly refused; (2) two inherited guards still
asserted the J13 depth triple 3/4/2 -> replaced by DEPTH-CONSTANT + CHAIN-PAIR + GATE-PARITY guards;
(3) WH_PINS lacked prod-family rows -> the disjointness comparison had an empty side -> prod pins added (rule
21); (4) the mode-3 settings clause nests an extra closing paren -> witness regexes now require one-or-more
closing parens, proven by fixtures on real-format substitute AND chain lines; (5) a fixture regex double-counted
a closing brace - proven by a standalone probe before trusting it. Gates: bash -n, shellcheck clean, _selftest
rc=0 with negctl-adaptive-dark + negctl-chain-pairs + negctl-config-delta all firing, pairgate-replay CHAIN
battery 12/12 (w227 depth battery still 8/8, w226 adaptive battery still 9/9), DRY boot lines show the exact
mode/chain delta on the candidate binary.

J14 MEASURED - **CHAIN COSTS** (w228, era 20261203-165429, rc 0, 630 s, prod restored 200 pid 293289, family
untouched a27f2893). Arms all booted the J14 candidate (build-chain f0ea19d); the ONLY delta was cascade
mode/chain (spec-d 3 constant, gate 3/1 constant, adaptive dark). Both mode-3 arms FIRED (real measurements,
not INERT): R1 mode chain 3 and R2 mode chain 1 both produced chain steps; settings line proved mode + chain
length per arm; greedy md5 identical across all three arms == the family anchor (lossless law held);
rep4 identical (993.62); vrambar OK per-card (R1 peak1 32168 = warm PLE transient, reported only; hard
ceiling 32400 clean).
Band deltas vs R0 (the live substitute control), census n per band:
  short  R1 (chain 3): d_acc/step -0.083, d_tok/s **-3.78**   (n 16)
  deep   R1 (chain 3): d_acc/step +0.181, d_tok/s **+41.97**  (n 24)
  short  R2 (chain 1): d_acc/step -0.237, d_tok/s -11.69      (n 16)
  deep   R2 (chain 1): d_acc/step -1.501, d_tok/s -58.03      (n 24)
WALL-LAW breaches: R1.short -3.78, R2.short -11.69, R2.deep -58.03. No arm pays on the primary (short) band ->
verdict CHAIN COSTS. Reading for the operator's reassessment: (a) ngram-first drafting does NOT pay on short
requests - the chain steals work from the MTP draft whose acceptance the substitute was already harvesting;
(b) chain 1 is worse than chain 3 everywhere, so the harm is not "fewer ngram tokens" but replacing draft
tokens with a shallow host-side guess; (c) the ONE counter-signal is chain 3 on the DEEP band: +41.97 tok/s
with acceptance also up (+0.181/step) - by far the largest single-band gain measured in this campaign, and it
is exactly where a long continuation has the most boilerplate for the lookup chain to cover. It does not
qualify under the law (the primary band must pay, and R1.short breaches the wall), so it is recorded, not
promoted. Prod UNTOUCHED: substitute 3/1, spec-d 3, adaptive-ON dark controller, build-spec4 family.
HOLD per the operator's negative-result ruling: no further J14 development, no re-dispatch, no launcher edits.

J14 STATISTICAL CORRECTION (operator prompt, 2026-12-04, paired re-analysis of the w228 arm logs - the law's
band numbers are MEDIANS, which is what the verdict ladder consumes; request-by-request pairing is the honest
reading of effect size):
  deep  (n 24, 8 prompts x 3 reps): chain 3 paired mean +40.22 tok/s, sd 34.0, sem 6.9, t +5.8, 22/24 requests
        and 8/8 prompts positive, range +13.0..+66.0 across prompts. NOT noise.
        chain 1 paired mean -47.22, t -7.8, 0/24 and 0/8 negative. NOT noise.
  short (n 16 requests):            chain 3 paired mean -0.18 tok/s, sd 18.0, sem 4.5, t -0.0, 8/16 requests
        positive - STATISTICALLY INDISTINGUISHABLE FROM ZERO. The law's -3.78 was the band-median delta, and
        the WALL-LAW breach that produced CHAIN COSTS rests on that median, not on a paired effect.
        chain 1 -17.08, t -3.1, 3/16 positive - a real cost.
  mechanism (draft_n / draft_n_accepted in the .out timings, 24 deep requests per arm): control 813 draft
        passes / 627 accepted; chain 3 741 (-8.9%) / 644 (+2.6%); chain 1 551 (-32.3%) / 470 (-25.0%). Chain 3
        buys draft passes AND acceptance; chain 1 buys passes by destroying acceptance.
  Consequence for the record: J14 is not "prediction order does not pay". It is "prediction order pays on long
        generations and is free on short ones at chain length 3, and is harmful at chain length 1". The window
        verdict CHAIN COSTS remains correct AS A LAW OUTCOME (its primary-band rule is median-based and the
        primary band is the only band the ladder prices), and the promotion decision is the operator's.

## 21. J16 BAND-KNEE (w229_knee_sweep) — KNEE LOCATED at the mid band

Take 1 rc=1 at 105 s: blocked in orch2 PREFLIGHT by the golden `panepin_selftest.sh` (prod was running in a tmux
pane with no tee, so `prod_log()` could not resolve prod's log from the listener's own fds). Zero prod cost, zero
arms booted. Cleared by the operator's launcher relaunch at 02:34:40.
Take 2 (`out/20261204-023830-w229_knee_sweep`, 750 s, rc=1): all three arms completed (52 requests each,
`declared=93 missing=0`), harvest complete, and the run FAILED ONLY because the new PAIRGATE python crashed on
`f-string: NoneType` (census-median formatting when a band row is absent) -> `gates:"bad" problems:"error-scan=1"`.
Fixed (`_mc()` helper + None-safe print), battery re-proved 9/0, and the verdict was RE-HARVESTED OFFLINE from the
real artifacts: no re-dispatch was needed to obtain the measurement.

Verdict (re-harvested): `PAIRGATE-CHAIN verdict KNEE LOCATED: R1 (chain 3) crosses +5 tok/s at the mid band
(paired +23.4, t +3.1, 10/12) and is monotone across bands: YES`.
Arms R0 substitute control / R1 chain 3 / R2 chain 2, spec-d 3 constant, 3/1 gate constant, adaptive dark.

| band | R0 tok/s | R1 chain 3 paired | prompt-level (6 stems) | Δacc/step | R2 chain 2 paired | Δacc/step |
|---|---|---|---|---|---|---|
| short ~96   | 233.1 | -2.58 (sem 4.2, t -0.6, 8/16) | no .out legs | -0.042 | -5.47 (t -1.7) | -0.195 |
| mid ~256    | 269.4 | +23.45 (sem 7.6, t +3.1, 10/12) | +23.3, 6/6, t +5.2 | +0.056 | +1.35 (t +0.2) | -0.506 |
| deep ~900   | 256.1 | +36.51 (sem 9.6, t +3.8, 11/12) | +36.5, 6/6, t +7.5 | +0.205 | +10.41 (t +1.4) | -0.418 |
| xdeep ~1600 | 260.9 | +45.09 (sem 6.6, t +6.8, 12/12) | +45.1, 6/6, t +7.1 | +0.287 | +16.21 (t +2.2) | -0.422 |

Rails: greedy md5 identical on all three arms = family anchor 9237ab31139ec08de3d1ea29d023ab3e (lossless held);
rep4 994.37 per-1k identical; chain witness request lines 0 / 52 / 52 (measurement, not INERT); card-1 peaks
31862 MiB, hard ceiling 32400 untouched. Mechanism: chain 3 cuts MTP draft passes (mid 225->211, deep 842->764,
xdeep 1469->1302) while accepted tokens RISE; chain 2 cuts passes harder but loses acceptance - depth 3 is the only
depth in play. Traffic-weighted on the soak mix (195/195/80/84): ~+19 tok/s for unconditional chain 3.

Datum status: the knee is between the short band and mid (~200-256 generated tokens) and chain 3's gain grows
monotonically with continuation length. Next step is J17 (band-conditional chain: `--fnfl-cascade-chain-min-gen`,
design in worktree-chain `docs/J17-band-conditional-chain.md`), then a window over {0, 256, 512}. The knee is a
design datum, NOT a promotion.

## 22. J17 BAND GATE (w230_band_gate) — the gate works, and it is not free

Engine: `fnfl-spec/cascade-chain @ 8d733e7` = J14 chain mode + `--fnfl-cascade-chain-min-gen N` (default 0 =
inert). Gate `cascade_chain_gate_open` at `cascade_chain.h:110`, called once per step at `runtime.cpp:695` on the
engine's own `slot_rt::n_gen` (no invented counter, no wall time). Parent-gated suites: fnfl-chain-test 93/0
(64 J14 + 29 gate cases), fnfl-adaptive-test 1645/0, fnfl-safety PASS 0/10. Arms: R0 substitute control /
R1 chain 3 min-gen 256 / R2 chain 3 min-gen 512; `--fnfl-spec-d 3` and the 3/1 substitution gate constant; port 8949.

Take 1 (rc=1, 451 s) failed in the WINDOW, not the engine: `settings_proof`'s cascade clause ended at
`lead >= 1\)+;` while J17 appends `, min-gen 256` inside the outer paren — two healthy mode-3 boots were declared
settings-proof failures (fitstate=3, zero legs) even though `R1.boot.log` shows `mode chain, chain length 3 (gate
order >= 3, lead >= 1), min-gen 256` and `listening on http://0.0.0.0:8949`. Fixed to `\)+[^;]*;`, proven against
the three real boot logs of the failed take, and pinned by a new `_selftest` fixture (accepts the declaration with
and without the min-gen tail; still refuses a chain clause that declares no gate).

Take 2 (`out/20261204-033245-w230_band_gate`, 796 s) measured completely: 40 legs per arm, bands 4/12/12/12,
greedy md5 identical on all three arms (`9237ab31139ec08de3d1ea29d023ab3e`), specd 3 everywhere, adaptive dark,
per-card peaks 31782/31862 MiB (sustained bar 32100, hard ceiling 32400 untouched). Chain witnesses 52/52 with the
gate **refusing 3193 steps on R1 (first chained step at gen 257) and 5157 on R2 (gen 512)** — the knob did what it
was configured to do, witnessed rather than inferred.

Paired per-request deltas vs the substitute control (prompt-level in parentheses, 6 stems):

| band | R0 tok/s | R1 gate 256 | R2 gate 512 |
|---|---|---|---|
| short ~96   | 230.3 | **+0.96** (t +0.9, 10/16) | +0.69 (t +0.6, 11/16) |
| mid ~256    | 267.8 | -3.96 (t -1.4, 5/12; 2/6 stems, -10..+2) | -3.88 (t -1.4, 5/12) |
| deep ~900   | 254.5 | **+22.30** (t +2.8, 9/12; 6/6 stems +22.3, +14..+36) | +11.35 (t +2.5, 7/12; 5/6 stems) |
| xdeep ~1600 | 259.2 | **+38.05** (t +6.3, 12/12; 6/6 stems +38.0, +24..+59) | +25.20 (t +5.2, 12/12; 6/6 stems) |

Window verdict: `GATE PAYS: R1 (chain 3, min-gen 256) clears +5 tok/s from the deep band (paired +22.3, t +2.8,
9/12) with no material short-band cost (+1.0) while the gate refused 3193 steps (earliest chained step at gen 257);
other arm: R2 min-gen 512 gated 5157 steps, paying bands [deep, xdeep]`. Mechanism holds under the gate: deep
draft passes 842->800 with accepted tokens 618->627; xdeep 1469->1329 with accepted 1109->1146.

The cross-window comparison is the real datum. Traffic-weighted on the live soak mix (195 short / 195 mid / 80
deep / 84 xdeep, era 20261203-145918): unconditional chain 3 (w229) **+19.45 tok/s**, gate at 256 **+7.93**, gate
at 512 **+4.34**. A threshold of 256 excludes the mid band from chaining entirely — the gate opens at gen 257,
after a 256-token request is already finished — which is precisely where the mid band's measured +23.45 lived. Two
windows now show the short band statistically neutral (w229 -2.58 t -0.6; w230 gated +0.96 t +0.9), so what the
gate insures against is a cost we have never actually measured.

Also fixed in this cycle: `tg300_med` / `tg_samples` / `tg_pairs` (and `survives`, which ANDs on `$TG`) are dead
bars in the band lineage — `tokps` classifies generation samples by token BUDGET and this leg plan runs
96/256/900/1600, so no 300-token leg exists to fill them. w229 carried the same zeros and only escaped the metrics
gate because its pairgate crashed first. w230 now remaps them onto the deep-band cells (verified sufficient for
this run: 251.55 / 292.22 / 264.84 tok/s over 12 samples with 6 repeat pairs per arm) and notes the remap per arm.

Datum status: the gate is proven to function and is witnessed, but on measured traffic it costs throughput against
unconditional chain 3, which remains the best measured configuration (+19.45 tok/s weighted). No promotion, no
launcher change, no prod touch — that requires an lab decision.

## 23. J17 LOW GATE (w231_low_gate) — the threshold ladder is monotone; min-gen 64 is the best gated setting

Option A as ruled by the operator, then corrected by the operator before dispatch: "0 is the same as unconditional
and 256 has been tested. perhaps a shorter window is needed?" So w231 priced only the thresholds never priced
(**min-gen 128** and **min-gen 64**) and dropped the slowest leg: bands 96 / 256 / 900, with the 1600-token leg and
every bar that priced it removed (`n_xdeep_*`/`med_xdeep_*`, the `XDEEP_TOKENS != 1600` guard clause, the `tgx` loop
entry). Clone `w231_low_gate.sh` @ `591e973` (from w230, by a gated child), binary pins byte-identical to w230
(md5 multisets diff empty), port 8950, 12/0 gate battery after parametrizing the bench off the window's own
`MINGEN_REQ`.

**First clean exit in this window lineage: `rc=0 gates:"ok" problems:""` at 571 s** — the legacy-bar remap
(`tg300_med`/`tg_samples`/`tg_pairs` onto the deep band, noted per arm) is what let it pass its own metrics gate.

Witnessed gate behavior: R1 refused **1347** steps with its first chained step at **gen 129**; R2 refused **748**
steps at **gen 64**. Lossless held on all three arms: greedy md5 `9237ab31139ec08de3d1ea29d023ab3e` identical, rep4
994.37 identical, vrambar per-card 31782/31862 (bar 32100 sustained, ceiling 32400).

Paired per-request deltas vs the substitute control (prompt-level in parentheses, 6 stems):

| band | R0 tok/s | R1 gate 128 | R2 gate 64 |
|---|---|---|---|
| short ~96  | 233.4 | +0.18 (t +0.1, 10/16) | -0.90 (t -0.7, 6/16) |
| mid ~256   | 269.6 | **+8.35** (t +2.2, 9/12; 6/6 stems +8.3, +3..+12) | **+15.37** (t +2.9, 10/12; 6/6 stems +15.3, +11..+21) |
| deep ~900  | 256.3 | **+31.64** (t +3.5, 11/12; 6/6 stems +31.6, +21..+48) | **+34.68** (t +3.8, 12/12; 6/6 stems +34.6, +21..+51) |

Mechanism (per request, deduped .out): mid draft passes 225 -> 222 (gate 128) -> 218 (gate 64) with accepted tokens
flat at 180; deep 842 -> 779 -> 773 with accepted 618 -> 632 -> 633. Lower thresholds chain more of the request and
convert it into throughput without spending acceptance.

The full threshold ladder, same six prompts and repeats across w229/w230/w231, traffic-weighted over the three
bands w231 priced (195 short / 195 mid / 80 deep of the live soak mix):

| min-gen | short | mid | deep | weighted |
|---|---|---|---|---|
| 0 (ungated)   | -2.58 | +23.45 | +36.51 | **+14.87** |
| 64            | -0.90 | +15.37 | +34.68 | **+11.91** |
| 128           | +0.18 | +8.35  | +31.64 | **+8.92**  |
| 256           | +0.96 | -3.96  | +22.30 | **+2.55**  |
| 512           | +0.69 | -3.88  | +11.35 | **+0.61**  |

Monotone in the threshold on mid and deep. xdeep was deliberately not re-priced at 64/128 (leg dropped); there the
measured points are +45.09 (0), +38.05 (256), +25.20 (512).

Datum status: **min-gen 64 recovers ~95 % of the ungated deep-band gain and ~66 % of the mid-band gain while never
chaining the first 64 tokens of any request** — the best gated configuration measured, and roughly 3 tok/s of
traffic-weighted mean behind ungated chain 3, which remains the highest measured mean because the ungated short-band
penalty (-2.58, t -0.6) is within noise. Ungated remains the throughput winner; gate 64 is the risk-bounded
alternative. No promotion, no launcher change, no prod touch — the operator rules.

Instrumentation seam recorded honestly: the inherited median-based WALL-LAW in the window still prints breaches at
short R1 d_tok_s=-2.03 / R2 -2.01 while the paired statistics on the same band read -0.90 (t -0.7) and +0.18 (t +0.1),
and its deep census medians (+53.01 / +58.45) sit above the paired means (+31.64 / +34.68). The paired law (established
in §20's J14 correction) is the effect measure; the median wall line is kept as a legacy diagnostic, not a verdict.

## 24. J17 GATE CURVE (w232_gate_curve) — the curve is NOT monotone: 96 is dominated, and the short band has a noise floor

Operator ruling: "go ahead and complete the curve. Please test 32 and 96." w232 arms: substitute control /
chain 3 + **min-gen 96** / chain 3 + **min-gen 32**, same shortened leg plan as w231 (96 / 256 / 900; xdeep stays
dropped), same six prompts and repeats, same candidate binary family as w230/w231 (script md5 multisets diff empty),
port 8951, `85facfb`. Clean exit: **rc=0 gates:"ok" problems:""** at 630 s. Greedy md5 `9237ab31139ec08de3d1ea29d023ab3e`
identical on all arms (lossless), VRAM 31782/31862 steady with one R0 warm probe at 32168 (bar 32100 sustained,
ceiling 32400), gate witnessed: R1 refused **1115** steps (earliest chained step gen 96), R2 refused **391** (gen 32).

Control repeatability across w231/w232 (independent windows, same leg plan): mid 269.6 / 269.6, deep 256.3 / 256.3,
short 233.4 / 232.7 — so cross-window comparisons on this prompt set are sound.

Paired per-request deltas vs each window's own control (prompt-level in parentheses):

| min-gen | short ~96 | mid ~256 | deep ~900 | weighted (195/195/80) |
|---|---|---|---|---|
| 0 (w229)   | -2.58 (t -0.6)  | +23.45 (6/6)  | +36.51 (6/6)  | **+14.87** |
| 32 (w232)  | -1.61 (t -1.1, 3/16) | **+17.10** (t +2.9, 10/12; 6/6 stems +9..+23) | **+34.02** (12/12; 6/6) | **+12.22** |
| 64 (w231)  | -0.90 (t -0.7)  | +15.37 (10/12; 6/6) | +34.68 (12/12; 6/6) | **+11.90** |
| 96 (w232)  | -2.25 (t -1.6, 3/16) | +8.31 (t +1.7; 6/6 stems +0..+16) | +30.82 (11/12; 6/6) | **+7.76** |
| 128 (w231) | +0.18 (t +0.1)  | +8.35 (9/12; 6/6) | +31.64 (11/12; 6/6) | **+8.93** |
| 256 (w230) | +0.96 | -3.96 | +22.30 | +2.55 |
| 512 (w230) | +0.69 | -3.88 | +11.35 | +0.61 |

**min-gen 96 is strictly dominated.** It is worse than 64 on all three bands and worse than 128 on mid and deep.
Head-to-head inside one window, 32 vs 96: short +0.64 (t +0.4, noise), mid **+8.79** (t +3.4, 10/12), deep **+3.20**
(t +3.0, 8/12) — every real difference favors 32.

Two findings that the coverage table alone would have predicted wrongly:

1. **Mid-band gain is not proportional to chain coverage.** Coverage by construction is 88 % (32), 75 % (64), 62 % (96),
   50 % (128), yet measured mid gain is +17.10 / +15.37 / +8.31 / +8.35. The step from 96 to 64 is worth ~+7 tok/s on a
   request where the extra coverage is only 12 % of the token span, while the step from 128 to 96 buys nothing measurable
   on mid. Speculative value in this model is concentrated in the earlier stretch of a generation, not spread evenly.
2. **The short band has a noise floor of roughly +/-2.5 tok/s at this sample size** (16 requests, sd ~5.5-6.8). Gate 96
   refuses every short request by construction and still measures -2.25, and gate 0 measures -2.58 where chaining does
   happen. Every short-band number in this section (-2.58, -2.25, -1.61, -0.90, +0.18, +0.96) sits inside that floor, so
   short-band costs/benefits below ~2-3 tok/s are not resolvable with 4 short legs per arm.

Datum status: the ladder's best gated points are **32 (+12.22) and 64 (+11.90)**, statistically tied; ungated chain 3
remains the highest measured mean (+14.87 on these three bands, +19.45 including the xdeep leg priced in w229/w230).
No promotion, no launcher change, no prod touch — operator rules. If the short band's true effect matters to the
promotion decision, it needs a window with more short legs, not more thresholds.

## 25. What the gate costs, in seconds (no new window needed for the cost question)

Computed from the four measurement windows' own request-level logs and witnessed chain counters
(`scratch/soak_cost.py`, `scratch/soak_gap.py`), scaled to the live soak census 195 short / 195 mid / 80 deep
(+84 xdeep where priced). Control cycle: **546 s** of GPU work per 470-request cycle (short 81 s, mid 185 s, deep 282 s);
1062 s for the full 554-request cycle. Convention: positive = time LOST vs control.

| min-gen | short-band cost | mid+deep gain | net | net % of cycle | chained steps (in-window) | refused | s saved per chained step |
|---|---|---|---|---|---|---|---|
| 0 (w229)   | +0.73 | -49.92 | -50.65 | -9.3 % | 7464 | 0    | 0.00227 |
| 32 (w232)  | +0.45 | -43.96 | -44.41 | -8.1 % | 2694 | 391  | 0.00207 |
| 64 (w231)  | +0.25 | -43.48 | -43.73 | -8.0 % | 2483 | 748  | 0.00226 |
| 96 (w232)  | +0.64 | -35.69 | -36.33 | -6.6 % | 2286 | 1115 | 0.00210 |
| 128 (w231) | -0.05 | -36.45 | -36.39 | -6.7 % | 2109 | 1347 | 0.00236 |
| 256 (w230) | -0.27 | -19.98 | -19.71 | -3.6 % | 5180 | 3193 | 0.00246 |
| 512 (w230) | -0.20 | -9.33  | -9.14  | -1.7 % | 3816 | 5157 | 0.00215 |

xdeep, where priced (0 / 256 / 512): +75.9 / +66.4 / +45.9 s saved per 84-request xdeep set.

**The operator's proposed arithmetic checks out.** Seconds saved per chained step is 0.0021-0.0025 s across all six
arms - a ~2.2 ms unit price that does not depend on where in the request the step happens. So the price of any gate is
**refused steps x ~2.2 ms**, and the ladder becomes: gating at 32 costs **6.2 s per 470-request cycle (1.1 %)**, at 64
**6.9 s (1.3 %)**, at 96 or 128 **14.3 s (2.6 %)**, at 256 **30.9 s (5.7 %)**, at 512 **41.5 s (7.6 %)**; counting xdeep,
256 and 512 cost 40.5 s and 71.5 s. Cross-window *step counts* are not comparable (w229 ran 40 legs/arm, w231/w232 24);
the per-step ratio is the invariant, and it is what makes the pricing rule usable.

**Short-band chaining is not a cost worth a window.** Best contrast available - gate 32 (short requests chained from
gen 32) vs gate 96 (never chained), same window, same control, per-request paired: **-0.22 s ± 0.58 s per 195-request
short set**, i.e. indistinguishable from zero and if anything slightly favorable. Every other short-term reading sits in
+0.25 to +0.90 s with paired bars of ±0.4-1.4 s. Even the worst-case bound (~1.4 s) is 1.7 % of short work and 0.26 % of
the cycle.

Datum status: the open decision is not "does short chaining hurt" (answered: no measurable effect) but **ungated vs
min-gen 64**, which is 4.8 s per cycle on the mid band alone (ungated saves 14.8 ± 2.8 s, gate 64 saves 10.0 ± 3.9 s) -
roughly 27x the size of the short-band question, and currently measured cross-window rather than in one window.
A future window should price exactly that head-to-head with paired arms, not another threshold.

## 26. w233_farewell — the decision, taken paired: ungated chain 3 beats gate 32 by 1.84 % of cycle time

Operator ruling that shaped this window: "You are go for the window. Why no min-gen 32 or 96? If we are going to put this to bed, do we want to overkill and have it fully evaluated?" 32 entered the arm table (it superseded 64 in w232); 96 did not, because the harness carries one control + two chain arms and no window in this lineage has run a fourth. `w233_farewell.sh` @ `abad376`, port 8952, clone of w232 with **REPEATS 2 -> 4** (6 stems x 4 repeats x {mid 256, deep 900} = 48 generation legs per arm), MIN-GEN guard re-armed to *forbid* the knob on R1, `chain_gated_R1>0` bar removed (unsatisfiable on an ungated arm). Clean: **rc=0 gates:"ok" problems:""** at 690 s. Greedy md5 `9237ab31139ec08de3d1ea29d023ab3e` identical on all three arms; adaptive dark on all three; witness: R2 refused **631** steps with first chained step at **gen 32**, R1 ungated (gate datum reports gen 1, nothing refused), chain steps 6499 vs 6040.

Head-to-head, paired leg-for-leg against one control (prompt-level in parentheses):

| band | ungated vs control | gate 32 vs control | **ungated - gate 32** |
|---|---|---|---|
| short ~96 (n16) | +0.90 (t +0.2, 8/16) | -1.47 (t -1.3, 4/16) | +2.37 (t +0.6) - noise, both |
| mid ~256 (n24)  | **+34.66** (t +6.1, 20/24) | **+24.68** (t +5.8, 22/24) | **+9.98** (sd 10.0, sem 2.0, **t +4.9**, 22/24; 6/6 stems +0.4..+24.9) |
| deep ~900 (n24) | **+51.16** (24/24) | **+46.32** (24/24) | **+4.84** (sem 0.7, **t +6.7**, 24/24; 6/6 stems +1.4..+11.0) |

Mechanism: mid draft passes 223 -> 205 (ungated) vs 209 (gate 32), accepted tokens 180 -> 183 / 182. Deep 834 -> 730 / 735 with accepted 620 -> 646 / 645. The gate spends about 4 draft passes per mid request and about 5 per deep request, and acceptance is statistically the same either way.

Soak-cycle accounting on this window's own control (mix 195 short / 195 mid / 80 deep, control cycle 543 s; negative = time saved): ungated **-66.5 s (-12.26 %)**, gate 32 **-58.2 s (-10.72 %)**. **The gate at 32 costs 9.98 s per 470-request cycle (1.84 %), 5.5 s of it on the mid band alone.** The short-band exposure of ungating is **-0.82 s** (ungated measured slightly *faster* on short, inside noise, one-sem bar ~1.5 s) - the third independent measurement of "gating protects short requests from a cost that does not exist".

Datum status for promotion: **chain 3 ungated** (`--fnfl-cascade-mode chain --fnfl-cascade-chain 3 --fnfl-cascade-ngram 4 --fnfl-cascade-min-order 3 --fnfl-cascade-lead 1`, no gate knob) is the measured winner and the gap over the best gate is now paired and significant, not cross-window inference. `--fnfl-cascade-chain-min-gen 32` remains the fallback if a knob is wanted for any reason outside these measurements. No promotion, no launcher change, no prod touch - operator rules.

Scale caveat recorded honestly: absolute gains in this window (mid +34.7, deep +51.2) are larger than w229's (mid +23.5, deep +36.5) on the same prompts. The difference is within the noise of the two estimates (sem 5.7 vs 7.6) but the likelier cause is cache warmth across 48 legs per arm versus 24 - i.e. the single-shot windows probably *understate* sustained gains. The ordering between arms is what the ladder rests on, and that ordering is unchanged.

## 27. Paper draft opened (operator directive 2026-12-04: "write a paper about this type of speculative decoding")

- Draft v1 at `<internal-notes>/reports/SPEC-SUBSTITUTE-PAPER-DRAFT.md` (long-form report location per STANDARD §4): abstract, setting (fixed-width MTP verifier + row gate), mechanisms (cascade drafter, mode-2 substitution, mode-3 chain, min-gen gate, adaptive-depth controller), evaluation protocol, ALL results transcribed from §6/§10/§13/§19-§26 with exact numbers, discussion (reachability-not-prediction; substitution subsumes depth tuning; gating priced against a nonexistent cost), limitations, appendix plan, candidate titles.
- Related-Work section is a SKELETON pending a literature survey (running now; Talon / Hybrid Spark / vLLM-NIM tiering / Block-Prompt-Tuning / SpecDec++ / DFly2 / DMTP axes seeded from §19's lit mirror). Novelty delta drafted as: row-free insertion of gated n-gram proposals into a fixed-width neural verifier - slot displacement, then full draft-pass replacement - with production append-vs-substitute economics and a wall-clock-priced gate ladder. Closest prior art flagged to compare carefully: Block-Prompt Tuning (n-gram blocks filling fixed verify width), REST/LOOKAHEAD (append forms), Hybrid Spark (per-step drafter selection).
- Paper claims kept claim-safe: empirical losslessness (greedy anchor identical in every window; sampled legs text-identical) stated as measured, not proven; single-box/single-model limits in §8.

SURVEY RETURNED + INTEGRATED (2026-12-04, subagent sa-0-b936aaee, ~45 papers abs-verified; draft now v1.2): **every component idea is prior art.** New §6.5 (substitution family: Token Recycling 2408.08696, Relaxed SD 2412.01534, Double 2601.05524, ASD 2608.03447 — ASD is the closest published work to our SUBST), §6.8 (novelty = conjunction + production evidence ONLY), §6.9 (engagement obligations per paper: ASD/Double differentiate at the acceptance-rule level — our substitution is draft-side, acceptance stays strict match-or-residual; MagicDec 2408.11049 owns the length-knee idea, our band data = confirmation+extension; SmartSpec 2406.14066 owns goodput gating; DMTP owns MTP first-token seeding; name collisions cascade/DISCO/AdaSpec disambiguated). §0 disclosure added: machine-generated draft, agent roles, numbers-from-measurement-record, citations-fetched-not-recalled, human review pending. §9 references rebuilt with verification tiers [P]/[S]/[c]/[g] + traps section (2305.11171 TrueTeacher, 2412.01702 wrong-Qwen2.5, prompt-lookup has NO arXiv, Spalding has no 2018 arXiv — anchor Stern 1811.03115). Talon/Hybrid Spark classes still unresolved — no arXiv record found; flagged, not relied on.

## 28. CHAIN-3 CUTOVER STAGED (lab decision 2026-12-04): launcher flipped to ungated chain 3; restart pending

- Operator asked "we're already running chain-3?" — verified live that prod was still **substitute 3/1** on build-spec4 (a27f2893) — chain mode is not compiled into the adaptive-d family. Ruling given to promote anyway. Full install record + rollback: `HUB/LEDGER/20261204-chain3-cutover-staged.md`.
- Launcher now: build-chain 50d9f463c38b @ cascade-chain 8d733e7 (pushed, verified on gitea), `mode chain, chain 3, gate 3/1, NO min-gen` (w233 paired winner), adaptive family REMOVED (winner arms were adaptive-dark). Dry-run GREEN. Rollback snapshot `flash-iq3.json.pre-chain-20261204-w233` (7ac8b2c1 = exact substitute shape).
- AWAITING OPERATOR RESTART (tmux llama-launch). Post-restart checklist: :<prod-port> serving md5 50d9f463c38b; settings line `mode chain, chain length 3 (gate order >= 3, lead >= 1)` + `adaptive depth off`; /metrics `fnfl_chain_*` non-zero + chain witness request lines; soak census bands vs baselines (expect mid/deep gains per w229-w233 ordering; short inside noise floor). Revert tier (a): restore snapshot + restart.

CUTOVER VERIFIED LIVE (operator restart 2026-12-04 08:48Z, era 20261204-084841): pid 264207 serves build-chain md5 50d9f463c38b, header `git:fnfl-spec/cascade-chain@8d733e7`; settings line `cascade lookup on ... mode chain, chain length 3 (gate order >= 3, lead >= 1), min-gen 0); adaptive depth off`; /metrics `fnfl_chain_*` live with `gated_total 0`, `gate_min_gen 0`, no adaptive rows; first request witnesses `FNFL chain: steps 88, links 1:25 2:9 3:54 4:0; committed 140; mtp passes avoided 264; gate N_gen 12; gated-out steps 0` — ungated confirmed (chained from the first eligible step), majority of steps chaining at full depth 3. Health ok. Soak census watch continues (band tok/s vs §6 baselines 228.5/214.4/211.8/209.8 and §19 substitute-era numbers; revert tier (a) = restore snapshot on anomaly).
- Consequences to watch: (1) adaptive harvest cron will report zero adaptive lines (by design); (2) J12 controller now OUT of prod — drift insurance is gone, re-armable via launcher flags on the chain binary (the family carries the adaptive code); (3) future windows must re-derive prod-shape gates from the live launcher; (4) paper §Production-status line must update after handback proof (substitute = era 20261203-103602…pre-chain; chain-3 ungated = live from restart).
