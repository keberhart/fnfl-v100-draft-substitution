# MEASUREMENTS-0.6.0 — what was tested, and what it measured

Every number below is printed by a measurement record from a paired-window run on our box (one engine
booted at a time, prod taken down for the window, controls re-booted inside the same generation). Exact
values are copied from the run's `run/summary.tsv` / `run/notes.tsv`; the curated subsets are in
`results/` on this branch. Throughput is either the harness median over repeated legs (`pp24k_med`,
`tg300_med`, band medians) or the engine's own per-request census (`derived tok/s = 1000 x tokens-a-
speculative-step / step-wall-ms-median`).

**What "density" means here.** Three different densities are varied, and the tables label which one a row
belongs to:
- **quant density** — the stored format of the weights (our production asset is a custom Q8_PLE build:
  IQ3-era expert groups with a Q8_0 54.4 GB host embedding table; upstream's own asset uses IQ4_NL there).
- **draft density** — speculation depth (`spec_d` 2 / 3 / 4) and draft source (MTP pass vs host-built
  chain links, substitution vs append).
- **posture density** — the armed knob set: gate `3/1` vs engine-default `2/2`, anti-loop armed vs dark,
  draft-KV regime, `--threads-http`, context regime (`-np 2`, `-c 376832`, 262144 cells a slot).

**Prose types used by the instruments.** `wiki prose slice` = the pinned 47,616-id wiki ledger used for
perplexity. `short band` = ordinary chat-length prose prompts (n=16-21 per arm). `xdeep` = long-form
self-feeding prose legs (24,576-token budget; each leg's prompt is the previous leg's committed output
plus a constant re-summarize instruction). `tg300` = 300-token generations. `nat-*` = natural-depth runs
that stop at EOS (nat-1 705 tok/eos, nat-3 373, nat-r2 157, nat-r5 21). `mass-fill` = the acceptance
census over a saturated fill (up to 152,516 accepted drafts a run).

---

## A. Perplexity on the pinned wiki slice

One shared scoring front-end (`fnfl-drive`, md5 `cfee70f19c49f485015f24e7d2302363`), engine swapped per
arm; corpus md5 `7febde92cd90244296eec97ebd74bed7` (47,616 ids → 47,615 scored positions).

| arm | engine | quant density | PPL | mean logp | scored positions | top-1 | record |
|---|---|---|---|---|---|---|---|
| `P_C` | carry-0.6.0 (this branch, `cd1a53e`) | Q8_0 host table + IQ3-era expert groups, Q8 draft KV (auto) | **2.925287** | −1.073392465 | 47,615 | 34,865 (73.22%) | `results/20261214-ppl-postcutover/w275-ppl.tsv` |
| `P_I` | 0.5.0-era ladder engine (previous production) | same asset, Q8_0 host table | **2.925287** | −1.073392465 | 47,615 | 34,865 (73.22%) | same |
| delta | decided in advance: `PPL_candidate − PPL_incumbent ≤ +0.02` | | **+0.000000** | 0.000000000 | 0 | +0.00 pts | same |
| `FDRY_C` | carry-0.6.0, dry gate (deliberately wrong token ids) | | 248320.000000 | −12.422473516 | 2,047 | 0 (0.00%) | same |
| `FDRY_I` | 0.5.0-era engine, dry gate | | 248320.000000 | −12.422473516 | 2,047 | 0 (0.00%) | same |
| `P_Q8` | 0.5.0-era ladder engine, at its own cutover (2026-11-25) | Q8_0 host table | **2.925287** | −1.073392465 | 47,615 | 34,865 (73.22%) | `results/20261214-ppl-postcutover/w275-ppl.tsv` (`cross-era-witness`; full-precision line from that run's `run/P_Q8/ppl.tsv` — its summary line prints the compact face `2.9253`) |
| `P_REF` | 0.5.0-era engine asked to load the **IQ4_NL** host table over our asset | IQ4_NL (upstream's density) | refused at the load gate | — | — | — | same |
| `FXXS` | 0.5.0-era line | IQ3_XXS expert groups + shared Q8_0 draft | 2.9392 | — | — | — | `results/20261125-pleq8-ppl/w191-density-arms.tsv` |
| `FQ8N` | 0.5.0-era line, IQ4_NL host-table variant of the asset | IQ4_NL | no PPL line (refused arm) | — | — | — | same |
| `W1` / `W2` | the 0.4.0-era pinned-slice configuration family (w187) | its own asset, original / Q8-final variant | 3.3029 / 3.3040 | — | — | — | same |
| `P` / `S` | 0.4.0-era line | IQ3E experts + Q8 draft (that era's production asset) / Swift IQ3_S as shipped, no requant, no graft | 3.3054 / 3.3585 | — | — | — | `results/20261125-pleq8-ppl/w131-w146-density-arms.tsv` |
| `X` | 0.4.0-era line, **full-wiki corpus instead of the pinned slice** | that era's production asset | 4.0802 | — | — | — | same |

**Comparability caveat.** Only the `P_C` / `P_I` / `P_Q8` rows share one corpus, one front-end and one
scoring shape, so only those are directly comparable. The other rows are quoted to show how the asset
families differ; each was measured on its own era's corpus and build.

The dry gate rows are the instrument's own control: a correct front-end over a wrong corpus must print a
PPL near the vocabulary size, and both arms passed it before any real pass was trusted. `P_REF` is the
datum behind rungs r11-r13: upstream's IQ4_NL host placement **load-refuses** our asset
(`GGUF tensor 'per_layer_token_embd.weight' (iq4_nl, placed Q8_0): the host table's format is fixed`),
which is why the host table became asset-driven instead of format-fixed.

Reading the delta: a **zero** PPL delta prices the accepted TEXT-SHIFT (see table D) as sampling-path
drift in free generation/speculation, not as a change in the engine's teacher-forced cross-entropy.

## B. Prompt processing (PP) and generation (TG) throughput, production regime

All rows: two V100 32 GB cards in layer-split, `-np 2`, `-c 376832`, 262,144 cells a slot, Q8 draft KV
regime as witnessed on the arm, medians over repeated legs.

| window (era) | arm / posture | PP 24k median (t/s) | TG 300 median (t/s) | long-form prose legs (derived tok/s) | acceptance (tok/step) | peak VRAM MiB (card 0/1) |
|---|---|---|---|---|---|---|
| `w274` 2026-12-14 (0.6.0 cutover) | **R0 incumbent control** (0.5.0-era engine, live posture) | **3472.06** | **280.75** | 233.34 | 3.845 | 31330 / 31372 |
| `w274` | **R1 candidate** (carry-0.6.0, same posture) | **3393.12** (−2.3%) | **281.15** (+0.41 tok/s on the xdeep band, n=7/7) | 244.19 | 3.732 | **30796 / 30806** |
| `w271` 2026-12-13 (0.6.0 re-anchor suite) | R0 candidate at live posture verbatim | 3413.72 | 282.48 | — | 3.737 | — |
| `w271` | R1 candidate + `--fnfl-draft-kv-format f16` (previous regime, for parity) | 3397.29 | 281.81 | — | 3.736 | — |
| `w271` | R2 candidate at upstream-default posture (anti-loop off) | 3393.16 | 290.62 | — | 3.769 | — |
| `w272` 2026-12-13 (2×2 arm A) | R0 3/1 gate + anti-loop **armed** | 3416.17 | 282.65 | 280.84 | 2.751 | 30992 / 30996 |
| `w272` | R1 3/1 gate + anti-loop **dark** | 3399.70 | 290.83 | **290.85** (+10.02) | 2.802 | — |
| `w272` | R2 engine-default 2/2 gate + armed | 3398.59 | 281.92 | 280.17 (−0.67) | 2.761 | — |
| `w273` 2026-12-14 (2×2 arm B) | R0 armed | 3411.78 | 281.37 | 281.20 | 3.729 | — |
| `w273` | R1 dark at gate 3/1 | 3396.27 | 284.76 | 278.19 (−3.01) | 3.658 | — |
| `w273` | R2 dark at gate 2/2 | 3389.50 | 288.10 | 280.07 (−1.13) | 3.658 | — |
| `w200` 2026-11-26 (0.5.0 era) | IQ3E-Q8D experts + Q8_0 host table, real traffic | 3544.32 | 240.36 (tg1k) | — | 2.159 | 29606 / 29604 |
| `w193`/`w195` 2026-11-25 (0.5.0 era) | same asset, IQ3 experts + Q8_0 host table | 3550.17 / 3561.31 | 236.33 / 236.57 | — | 2.186 | 29560 / 29558 |

Boot cost went the other way at the cutover: **19 s candidate vs 26 s incumbent**, PLE warm 3.6 s vs
3.7 s, and 534 / 566 MiB less VRAM a card — that gain is upstream's KV diet (`--fnfl-draft-kv-format`,
`--fnfl-index-format`), not ours. PP got 2.3% slower and generation got slightly faster; the pairgate
verdict printed for the cutover was `TEXT-SHIFT (primary band xdeep: R1 d_acc/step=-0.054 d_tok/s=+0.41)`.

## C. Draft acceptance at different draft densities

`acceptance` here is the engine's own census: *tokens per speculative step* and *accepted drafts per
step*, printed per request (`FNFL request:` lines), plus the mass-fill census.

| window | draft density / mode | prose type | tokens per speculative step | accepted drafts per step | generation rate |
|---|---|---|---|---|---|
| `w201` 2026-11-26 | `spec_d 2` | budgeted prose leg (45 steps) | 2.186 | 1.186 | — |
| `w201` | `spec_d 3` | same | 2.765 | 1.765 | — |
| `w201` | `spec_d 4` | same | 3.032 | 2.032 | — |
| `w201` | census acceptance (`cacc`) 1.700 / 2.375 / 2.581 across depths 2 / 3 / 4 | short prose | — | — | — |
| `w203` 2026-11-26 | draft chain **off** vs **on** (append), gate 3/1 | budgeted prose leg | 2.765 both | 2.375 off → **2.433 on** | 262.76 tok/s (off arm) |
| `w240` 2026-12-06 | published series vs control vs chain-off | short prose | — | 2.580 control / **2.592 published series** / 2.109 chain-off | — |
| `w274` cutover | candidate vs incumbent, both armed, `spec_d 3` | short + long-form | 3.732 candidate / 3.845 incumbent | — | 281.15 / 280.75 (tg300) |
| published census (`results/out/20261203-acceptance-census/`) | `spec_d 3`, bands short / mid / deep | chat prose | `acc_med` 2.152 / 2.263 / 2.256 / 2.080 / 2.175 | chain completion 0.0–0.4 | 220.25 / 231.455 / 230.5 / 218.545 / 224.415 t/s |

Natural-depth prose behaviour at `spec_d 3` (same window family): nat-1 ran 705 tokens to EOS, nat-3 373,
nat-r2 157, nat-r5 21 — the acceptance census bands short/mid/deep are keyed on exactly this kind of
prose length, and acceptance per step rises with draft depth while the per-step verify cost rises with it.

## D. Draft veto: what the gate costs and what it prevents

The veto is the engine refusing a **paid draft pass** whose substitution token has no mass in the target
row. Out-of-subset chain proposals always have zero target mass, so without the veto they free-accept;
the veto truncates at that row (the same shape as an end-of-generation cut), sets a one-step cooldown so
the chain hook cannot livelock, and never lets a vetoed token enter the chain table — so the table cannot
learn a vetoed transition. Engine census lines per request look like:

```
FNFL cascade: mode append; band short; order 4; spec_d 3; widened steps 0 of 24 speculative;
cascade tokens accepted 0; table entries 146 of 150000 a order; table bytes ~4 K
```

and the chain line carries `free N vetoed M`. The settings line states the armed posture verbatim:
`(gate order >= 3, lead >= 1)` + `cascade veto subset` + `cycle brake window 192 min 8 replay 2`.

| window | posture | short-band tok/s | long-form tok/s | acceptance | engine counters: vetoed / brake-suppressed / free-accept | harness verdict comment |
|---|---|---|---|---|---|---|
| `w249` 2026-12-09 (0.5.0 era) | dark | — | — | 3.640 | 0 / 0 / **132** | veto armed mid-window: 146 vetoed, 0 free, acceptance 3.563 |
| `w250` 2026-12-09 (anti-loop cutover) | dark control | — | — | 3.640 | 0 / 0 / 132 | armed arms: 146 vetoed, 0 free, acceptance 3.563 / 3.449 |
| `w272` 2026-12-13 | **armed** (gate 3/1) | 217.51 | 280.84 | 2.751 | 354 / 11,880 / **0** | `2X2 POSTURE PAYS` — dark is 224.62 / 290.85 (+7.11 / **+10.02**) |
| `w272` | dark (gate 3/1) | 224.62 | 290.85 | 2.802 | 0 / 0 / 334 | the armed stack is the only price; the gate constant is inert (2/2 armed: −0.47 / −0.67) |
| `w273` 2026-12-14 | **armed** (gate 3/1) | 219.04 | **281.20** | 3.729 | 360 / 17,632 / **0** | `2X2B LOOP-LEG COSTS` — on loop-prone long-form prose the dark arms *lose* 3.01 / 1.13 tok/s |
| `w273` | dark (gate 3/1, then gate 2/2) | 222.46 / 223.10 | 278.19 / 280.07 | 3.658 | 0 / 0 / 340 / 327 | dark is faster on ordinary prose, slower on loop-prone prose |
| `w274` cutover | candidate armed | +6.92 tok/s vs incumbent (n=16/16) | +0.41 tok/s (n=7/7) | 3.732 | 360 vetoed / 17,632 brake-suppressed / 0 free | `PAIRGATE-CUTOVER-060 verdict TEXT-SHIFT (primary band xdeep: R1 d_acc/step=-0.054 d_tok/s=+0.41)` |
| `w274` | incumbent control armed | — | — | 3.845 | 223 / 30,986 / 0 | loop-leg bar: candidate 244.19 vs control 233.34, bar −48.43 → within bar |

**What the vetoes do *not* do.** On the 2×2 arms the generated text was byte-identical across postures
(repetition audit 65,658 distinct n-grams / 5,589 repeats, 941.58 per 1k words over 69,732 words — same on
every arm) and **no request crossed the loop class on any arm** (`loopsteps=0`; max request chain steps
7,157 armed vs 8,095 dark, against a 47,036-step dark loop record from an earlier generation). The armed
pair costs roughly 7 tok/s on ordinary short prose and buys back 1-3 tok/s on long-form prose that tends
to loop. `cascade_free` is 0 on every armed arm — that is a law the harness enforces, not an observation:
if a veto-armed arm still shows free-accepts, the gate is not doing its job.

**The accepted TEXT-SHIFT, priced.** The cutover's text drifted on the free-generation path (4-gram
repetition rate 938.54 vs 953.89 per 1k words; greedy digests differ), which is why the cutover carried a
deferred perplexity bar. Table A pays it: **zero** PPL difference, identical mean logp, identical
teacher-forced top-1 count on the pinned slice. The numerics gate on the same window found **499 of 499**
visible legs bitwise-identical to the incumbent's own bank, so the drift is confined to the sampling path.

## Reproducing any of this

- The fork-only code is provable without a GPU: `cmake --build build --target fnfl-veto-test
  fnfl-cycle-test fnfl-wait-test fnfl-node-test fnfl-chain-test` (rungs r1-r5).
- The engine prints its own census for any arm once the knobs are armed: run the server with
  `--fnfl-draft-chain-mode chain --fnfl-draft-chain-ngram 4 --fnfl-draft-chain-veto subset
  --fnfl-draft-chain-cycle-window 192` and read the `FNFL request:` / `FNFL chain:` / `FNFL cascade:`
  lines and the `llamacpp:fnfl_chain_free_total`, `llamacpp:fnfl_chain_veto_total` Prometheus counters.
  Setting the veto to `off` and the window to `0` reproduces upstream's behaviour byte-for-byte.
- Perplexity: `llama-ppl`-style scoring of the pinned wiki ledger through the same front-end, with the
  dry-corpus control first (a wrong corpus must print a PPL near the vocabulary size, and the score must
  be reported from the engine's own `ppl:` line, not from the arm's exit code).
