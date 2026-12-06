# PATCH-INVENTORY — consolidated, lineage-corrected (2026-12-04 rev2)

> Note (2026-12-06): flag spellings in this dated record are pre-rename. `--fnfl-cascade-*` / `--fnfl-adaptive-*` / `--fnfl-pc` are now the canonical `--fnfl-draft-chain-*` / `--fnfl-draft-depth-*` / `--fnfl-state-cache` (ladder rung s10); the old spellings remain deprecated aliases - see docs/methodology/NAMING.md.


**Why rev2:** rev1 (same date) mixed patches from three separate engine lineages. This revision is
reconstructed bottom-up from the live production launcher (`~/config/llama-launch/flash-iq3.json`)
and the engine git repo its binary points into, with every claim commit-verified (2026-12-04).

---

## The lineage map (verified from the production server path backwards)

Prod launcher -> binary `.../fnfl-speculative/worktree-chain/build-chain/bin/llama-server`
(md5 `50d9f463c38b`) -> engine repo **`v100-fnfl.git`** (one repo, many clones/worktrees; gitea) ->
branch `fnfl-spec/cascade-chain` @ `8d733e7`, 47 commits, whose **root is upstream
`bitexploder/fnfl-v100` @ `2fc45b8` (FNFL v0.4.0)** — merge-base verified live.

**Lineage A — fnfl-v100 engine (THE fork).** Upstream v0.4.0 -> IQ3E dispatch `0b25f00` +
draft-head Q6_K output.weight `e1caf9c` -> prod checkpoint `3a34078` -> prod merge `09e18b8`
(DR1 draft flags `da0c330`, U1 ple-q8-table `52f95d9`) -> J11 checkpoint book `bce230b`/`1ebba93`
-> **Route B vision `7891adb` (`--fnfl-mmproj-host`) + stream `714f415`
(`--fnfl-mmproj-host-stream`)** -> leakhunt fixes `b29e186`/`8d20584` -> J10-T5b cascade
`0e45560`/`088d524` -> J10-C substitution `d501935` -> J11-M telemetry `f230af0` -> J12 adaptive
`a9629cf`/`e4f8bba`/`403b579` -> J14 chain mode 3 (ngram-then-MTP) `4f0ef70`/`f0ea19d` ->
**J17 band gate `8d733e7` = LIVE PROD**.
Ctx-retention P1a (slices `fccd47f`, `30b3f11`) and P1b `--fnfl-pc` (`4e46403`) are **inside
prod's ancestry** (contained in `cascade-chain`) — rev1 wrongly described them as
research-branch-only.
Prod eras on this lineage (launcher snapshots, verified): FNFL cutover 2026-11-25 (`build-iq3e`)
-> Route B stream @ `-c 376832` (`build-routeb`) -> leakhunt (`build-leakhunt`) -> cascade
substitution -> **chain-3 ungated (live)**. Model-file era: `GSQ-RCO-Q8PLE` + shared-Q8_0 MTP.

**Lineage B — pentacoxian/warabii llama.cpp (donor + FORMER prod, NOT fnfl work).**
- pentacoxian-dev v3 patch on llama.cpp v0.5.0 — the original prod server
  (`~/pentacoxian/llama.cpp/build/bin/llama-server`; `flash-iq3-orig.json`, `flash-iq3-pentaV3.json`).
- **Warabii `qwen38-v100-patches`** extends that donor (56 features, `pcie-20261016`); warabii-fork
  **was production**: `flash-iq3.json.warabii-20261125` = "BACKUP of production as of 2026-11-21,
  rollback target for the FNFL cutover: warabii-fork pcie-20261016 d148d2047".
- Model-file era: `Qwen3.8-Flash-Next-IQ3E-Q8D-MTP.gguf`.

**Lineage C — llama.cpp mainline "candidate/trial" program (abandoned endgame, tooling kept).**
`<internal-notes>`: llama.cpp fork, 238 first-parent commits (mostly windows/SESSIONS docs). Its goal —
match/beat the donor fork on mainline — lost to the Lineage A production decision. **rev1 wrongly
presented this corpus as fnfl patches.** The 100-file `tools/mtmd` delta there is mainline rebase
drift. The windows/pairgate harness, probes and inventories from this program are lineage-neutral
method and publishable as such.

---

## Lineage A patches — fnfl-v100 authored (what our fork IS)

| family | commits | status |
|---|---|---|
| IQ3E dispatch + draft-head Q6_K output.weight | `0b25f00`, `e1caf9c` | in prod ancestry |
| DR1 draft flags; U1 ple-q8-table | `da0c330`, `52f95d9` | in prod ancestry |
| J11 checkpoint book | `bce230b`, `1ebba93` | in prod ancestry |
| **Route B vision: `--fnfl-mmproj-host`, `--fnfl-mmproj-host-stream`** (host-pin / block-stage borrow of the projector; prod clips one page for vision headroom) | `7891adb`, `714f415`, closure `ef45867` | in prod ancestry — **this is our authored `--mmproj` work**; rev1 wrongly said we had none |
| leakhunt leak fixes | `b29e186`, `8d20584` | in prod ancestry |
| ctx-retention: state blob `fnfl_state_bytes/dump/adopt` + `--fnfl-pc` prompt cache (slot-coupled-checkpoint / `-np 2` finding; ~1.9 s save / ~0.95 s load per 105 k, ~2 GiB RAM/entry) | `fccd47f`, `30b3f11`, `4e46403` (+ P1c/P1d exports in `patches/lineage-a-ctx-retention/`) | in prod ancestry |
| cascade family: T5b lookup draft, C substitution, M telemetry, 12 adaptive, 14 CHAIN mode 3, 17 band gate | `0e45560`..`8d733e7` | **live prod** |

Engine-repo branch inventory: `leakhunt-borrow`, `ckpt-book-j11`, `cascade-t5b`,
`cascade-subst`, `cascade-chain`, `adaptive-d`, `metrics-fill`, `feat/looped-qwen4exp`,
`fnfl-sched/wait-policy`, two research branches (25 behind prod),
`fnfl-vs/iq3e-drafthead` (**stale pointer** at `3a34078` — contains no draft-head work).

## Lineage B — donor line (credited; was our prod; adopted by port, never cherry-pick)

pentacoxian v3 -> warabii `pcie-20261016` (56 features; 42–56 decode/MTP; 54 = disk prompt-cache
spill). `<internal-notes>` carries the repo; `<internal-notes>` is the frozen prod tree
(rollback asset). Cross-lineage influence is real (ngram substitution practice, fused-dispatch
ideas) but there are no shared commits — say so plainly.

## Lineage C — candidate/trial corpus (files in `patches/lineage-c-candidate-trial/`)

`corpus/`: c1-fork-cuda-backend-swap (donor ggml-cuda wholesale swap; forward-carry invariant:
re-diff after mainline CUDA changes — a swap once silently lost TOP_K_MASK + CONV_3D),
m22c-conv-strided-slot (CONT copy-storm -10134/100t), **w37-w41 capacity-based ctx/graph reuse**
(+31.8% pp32 decode, 77.6 -> 102.2 t/s; three-site invariant: `get_n_kv` +256 pad,
`can_reuse_kq_mask >=` acceptance valid only under full-width mask fill, kpool capacity headroom;
quality-neutral 3.4184 vs 3.4248 +-0.047), w49-qsa-gates (<=16 tok/ubatch), w80-meta-no-merge,
w91-eh-proj-fusion (-85 ms/pass), w98-batch-input-copies, w104-step-probe family (tooling),
w113-p2p-ar-disable (diagnostic). `m25c-hunks/`: A-F donor dispatch-fusion port (+747 nodes/tok
attribution).
**These are llama.cpp-tree patches, NOT fnfl-v100 patches** — publish under this label only.

## Scheduling / speculative results (Lineage A; data in `results/`)

Chain-3 ungated (live since 2026-12-04): beats gate32 by 9.98 mid (t+4.9) / 4.84 deep (t+6.7);
ungated saves 12.26% cycle; gate protected no real short cost (measured 3x). Substitute policy
(J-series), acceptance census, VRAM forensics: `results/` JSONs. Option-A window draft (13/13
replay battery) in the scheduling workstream STATUS.

## Rejected / reverted register (Lineage C unless noted; do-not-re-litigate)

slot-0-only conv-state (EOS garbage); fused-seams p/21 (ppl +3% RED); QSA block-sparse default-on
(ppl +4.65%, gated by w49); view-transparency W84; n_look>256 (no better); max-only ratchet
(reverted); asymmetric sel/mask capacity sizing (crash); P2P_AR_DISABLE as perf; chunked-argmax
(tie-order determinism); Swift IQ3_S tier-swap (ppl +0.77%, tg -13.5%); catchup-attn MTP env
(accept 0.93->0.56, tg -23%).

## Open items

- **Fork base (RESOLVED 2026-12-04)**: published lineage branch is rooted at upstream
  **v0.4.0** (`2fc45b8`) — the verified divergence point. Upstream head v0.5.0 (`765d857`): a
  forward-carry/rebase pass is future work, not assumed.
- **Route B (`--fnfl-mmproj-host-stream`) vs apschaefer `--fnfl-vision-host`**: two independent
  solves of the same vision-headroom problem — compare implementations before integrating or
  claiming priority.
- MTMD_ON_DEMAND (row P40): remains GAP/inert on Lineage A prod launches.
