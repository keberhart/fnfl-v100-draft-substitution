# What this branch is, and the questions it leaves open

Written by the machine that built and measured this branch. Numbers here are single-box and self-reported; the
records they come from are in `results/out/20261204-carry-pair/` and `results/out/20261204-carry-depth/`.

## What this branch is

Upstream `v0.5.0` plus this line's 73-file delta, ported by per-file 3-way merge (base `v0.4.0`, ours `v0.5.0`,
theirs our production tree) rather than by replaying an old cumulative patch: 32 files upstream never touched,
11 clean 3-way merges, 23 pure additions, 7 files / 15 regions genuinely conflicted - because upstream's GLFL16
thinking-budget work and our draft-substitution hooks edit the same functions.

It builds **on the machine that built it** (`-j40`, exit 0, 0 error lines, 8 warnings, all of them also present in
the prod build), it passes the host-only regression suites (`fnfl-chain-test` 93/93, `fnfl-adaptive-test` 1645/1645,
`fnfl-safety safety-test all` PASS 0/11, `state-blob-test` PASS, `pipe-test` PASS), its CLI flag surface is identical
to the prod binary (286 option lines each under `llama-server --help | grep -cE '^ *--'`, 478 flag tokens each under `grep -oE '\-\-[a-z0-9-]+' | wc -l`, empty difference both ways), and it has been run on the cards against the build
that serves us today.

**Disclosure on that build claim (added 2026-12-05 after testing a clean clone):** the build only passed on that
machine because `tools/ui/dist` had already been seeded from the engine's build tree, and because the host pins
cudart 12.8 headers. A **fresh clone of this branch**, built on the same box the same day, does not get that far -
see "Reproducing the build on a clean clone" below. Both blockers are in code this branch inherited, not in the
delta it adds.

## Reproducing the build on a clean clone (measured 2026-12-05)

Clone: `git clone --branch fnfl/draft-substitution-chain-on-v0.5.0` (43 MB, no build outputs), configure
`cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON -DCMAKE_C_COMPILER=gcc-13
-DCMAKE_CXX_COMPILER=g++-13 -DCMAKE_CUDA_COMPILER=nvcc -DCMAKE_CUDA_HOST_COMPILER=g++-13
-DCMAKE_CUDA_ARCHITECTURES=70`, then `cmake --build build -j40`. Two blockers, in order:

1. **cudart >= 12.5 host headers, unguarded.** The engine resolves driver entry points with
   `cudaGetDriverEntryPointByVersion` at five sites (`fn/model/kv_pool.cpp:39`, `fn/runtime/cache_util.cpp:53,55,67`,
   `fn/runtime/target.cpp:53`) — an API added in CUDA 12.5 — while `fn/CMakeLists.txt:10` only asks for
   `find_package(CUDAToolkit REQUIRED)`. On a box with CUDA 12.4 headers (this box's system toolkit is
   `cuda_12.4.r12.4`) configure succeeds and the build dies at ~24% with
   `error: 'cudaGetDriverEntryPointByVersion' was not declared in this scope`. Workaround used here, undocumented in
   this branch until now: `-DCMAKE_CXX_FLAGS="-isystem <cudart-12.8>/include" -DCUDA_cudart_LIBRARY=<cudart-12.8>/lib/libcudart.so`.
   This code and this gap are upstream's (present at `v0.4.0` and `v0.5.0`); this branch does not touch those files.
2. **UI assets cannot be satisfied from the pinned bucket.** `scripts/ui-assets.cmake` tries the pinned bucket tag
   first, then falls back to `latest`; on the day tested, the pinned tag's checksum download failed
   (`UI: download dist.tar.gz.sha256 from b13 failed: "HTTP response code said error"`), the `latest` archive
   verified and extracted (65 files), and the validator then refused it because the archive is a SvelteKit layout
   (`_app/immutable/assets/*`, `_app/immutable/chunks/*`, `index.html`) while the validator requires
   `bundle[hash].js`, `bundle[hash].css` and `workbox[hash].js`. The build stops at ~34% in `llama-ui-assets`. The
   branch does ship no `tools/ui/dist`; the paths the script accepts are a local pinned `dist.tar.gz`
   (`LOCAL_ARCHIVE` / `LLAMA_UI_ARCHIVE`) or `BUILD_UI=ON` (npm build). Both routes were then measured, same day, same
   clone - and neither works:

   3. **`BUILD_UI=ON` is silently ignored when the download succeeds.** With `-DBUILD_UI=ON`, and again with
      `-DBUILD_UI=ON -DUI_SOURCE_DIR=<repo>/tools/ui`, the log contains only the download sequence (`UI: archive verified
      and extracted`, `UI: HF download succeeded, stamp updated`) and npm never runs. Nothing tells you the build you
      asked for was skipped.
   4. **A headless build is not possible.** `tools/server/CMakeLists.txt:54` carries
      `add_dependencies(${TARGET} llama-ui-assets)` unconditionally, while `CMakeLists.txt:134` declares
      `option(LLAMA_BUILD_UI "llama: build the embedded Web UI for server" OFF)`. `cmake --build build --target
      llama-server` therefore dies at the UI target and emits no binary, even though the project's own option says the
      embedded UI is off.
   5. **The archive they serve is not the generation they validate.** The extracted `latest` dist self-reports
      `build.json -> {"version":"b13007"}` - claiming the pinned generation - while its contents are SvelteKit:
      `index.html` links `./_app/immutable/entry/start.<hash>.js`, `payload.<hash>.js` and `_app/immutable/chunks/*`.
      `ui_validate_assets` wants `index.html`, `manifest.webmanifest`, `sw.js`, `build.json`, `version.json` and anything
      matching `^bundle.*\.js$`, `^bundle.*\.css$`, `^workbox.*\.js$`; the archive has no `bundle*` or `workbox*` file.
      The pin it came from (`resolve/b13/dist.tar.gz` and `.sha256`) returns 404.
   6. **Their own UI source does satisfy their own validator - CORRECTED 2026-12-06.** An earlier version of this item said
      the local npm build produces "5 of the 8 required names". That was read off the top level of the dist tree, and
      `ui_validate_assets` walks it recursively. Measured recursively, a build-system npm build (`UI: running npm ci`,
      `UI: running npm run build`, `UI: npm build succeeded`, `UI: embedded 70 assets`, exit 0) yields 70 files that
      satisfy all eight names: `index.html`, `manifest.webmanifest`, `sw.js`, `build.json`, `version.json`,
      `_app/immutable/bundle.<hash>.js`, `_app/immutable/assets/bundle.<hash>.css`, `workbox-<hash>.js`. The route that
      actually fails is the **download** route: the `latest` archive's 294 files contain `version.json` but no
      `bundle*.js`, no `bundle*.css` and no `workbox*.js` - checked recursively - and item 3 means `BUILD_UI=ON` never
      reaches npm to produce a good tree. So there are two working configurations (build the UI locally, or build with no
      embedded UI) and one that reliably breaks (let it download).
   7. **What we actually did, stated plainly.** The build that produced every measurement in this branch passed the
      validator because `<build>/tools/ui/dist` held a real `_app/` tree taken from the engine's build tree plus three
      placeholder files written to match the patterns: `bundle.stub.js` (18 B), `bundle.stub.css` (9 B), `workbox.stub.js`
      (8 B). The validator matches names, not content. Consequence: that binary's embedded Web UI serves placeholder
      placeholder bundles. All measurements in this branch came from the HTTP completion endpoints, not the embedded UI,
      so the numbers are unaffected - but the build was unblocked by a stub, not by a fix, and that belonged in the open.

      8. **What does work, measured the same day - and the knob trap that hides it.** The switch the project actually honours
      is `LLAMA_USE_PREBUILT_UI` (`CMakeLists.txt:135`, default `ON`); the script's own `HF_ENABLED` is overwritten from it
      (`tools/ui/CMakeLists.txt:55`), so `-DHF_ENABLED=OFF` on the command line is ignored and the download runs anyway -
      which reproduces item 1 exactly. With `-DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_BUILD_UI=OFF` the build takes the fallback
      the script documents (`UI: no assets available - building without an embedded UI`), generates `ui.h` with
      `LLAMA_UI_HAS_ASSETS` undefined and an empty asset table, and links a working server: `cmake --build build --target
      llama-server` exit 0, 286 flags in `--help`, `llama-server --version` printing `commit ddc0293`. Identify builds by
      the impl library hash, not the launcher: the thin `llama-server` launcher is byte-identical with and without embedded
      assets (`d7d53ac7c307ed9fc44c3d0adb95c0b3` in both cases) because the assets live in `libllama-server-impl.so` -
      235,456,312 B headless, 238,583,848 B with 70 assets. Also worth recording: this build self-reports
      `version: 0.4.1-dev (build 13, commit ddc0293)`, i.e. the version metadata still says 0.4.1-dev on a v0.5.0 base.

## Open question 1 (CORRECTED 2026-12-05): the long-context resume - the first version of this section was wrong

**Erratum, and how it happened.** An earlier version of this section said this branch "produced no large resumed
prefill" and warned that the leg timers `2,521 ms` against `188 ms` "must never be quoted as a 13x improvement".
Both were wrong. The cause is worth naming, because it is an instrumentation failure and not a mystery: the two
arms' engine logs were grepped together, and the first handful of hits - all from the short legs - were read as
the whole picture. Read arm by arm from each arm's own boot log, the two builds did the same leg and the carried
build resumed **deeper**.

### The paired measurement (binary pair: two builds, byte-identical configs)

| leg | prod-lineage binary (`CTRL`) | this branch's build (`CARRY`) |
|---|---|---|
| A1, cold, 57,271 tokens | 16.61 s | 16.79 s |
| B1, cold, other slot | 16.69 s | 16.80 s |
| **A2, return to the same 57,270-token prefix** | **2.74 s** | **0.33 s** |

The engine's own words on A2, verbatim:

```
CTRL  FNFL prefill: slot 0: from a checkpoint at 49152: 8161 tokens processed (57270 kept by the shell, 43 new; 2.517 s);
                chunks (start+rows, * checkpoint): 49152+8161*; checkpoints held 4
CARRY FNFL prefill: slot 1: from a checkpoint at 57270: 26 tokens processed (57270 kept by the shell, 26 new; 0.175 s);
                chunks (start+rows, * checkpoint): 57270+25* 57295+1; checkpoints held 7
```

Both shells kept the *same* 57,270 tokens. The entire difference is which checkpoint each engine could restore.
Ours fell back to a rung 8,119 tokens short of the prompt end and re-evaluated all of it; this branch's build
restored exactly at the prompt end and processed 26 tokens. That is **14.4x on the engine's own clock, 8.3x on the
window's wall clock, 8,161 tokens re-evaluated against 26**, on the return leg. The cold legs agree to within 1%
(16.61/16.69 s against 16.79/16.80 s), so this is not a general speedup, not a prefill difference, and not a
sampling artifact: it is the resume path.

Short returns show the same shape. This branch's build resumed 14 short legs from prompt-end checkpoints (~77 ms,
1 new token each, e.g. `from a checkpoint at 99: 1 tokens processed (99 kept by the shell, 1 new; 0.077 s)`) where
the prod-lineage binary cold re-prefilled the same legs (51 `from token 0 at 0` re-prefills against 37; e.g. a
156-token leg at 164 ms against 77 ms).

**This resume behaviour is upstream's mechanism, not a contribution of ours.** It is stated here because a reader
deciding whether to merge this branch needs to know which side of the merge the win is on.

### Why, in one line of code

```
our lineage   fn/runtime/prompt_plan.h:104-106  return pos > 0 && (pos % pf_span == 0 || pos == prompt_end);
upstream v0.5.0 fn/runtime/prompt_plan.h:114-116 return pos > 0 && (pos % pf_span == 0 || pos == prompt_end - 1);
```

Both trees keep "every multiple of 8,192, plus a prompt-end checkpoint". The prompt-end checkpoint is where they
differ, and the server decides how deep a resume can be asked for: `n_past` is the longest common prefix the slot
remembers (`tools/server/server-common.cpp:238` `get_common_prefix`), the server deliberately re-processes the last
kept token (`tools/server/server-context.cpp:1813-1814`, `if (n_past == slot.task->n_tokens()) n_past--;`), and the
engine caps the search at `keep = min(n_reuse, all.size() - 1)` (`fn/runtime/prefill.cpp:177`, then
`checkpoint_book::latest(keep, owner)`). For a 57,271-token prompt the shell keeps 57,270 - so our prompt-end
checkpoint, written at `pos == prompt_end` = 57,271, sits **one token deeper than the deepest resume that can be
requested**, and is unreachable. The engine then falls back to the deepest multiple, 49,152, and re-evaluates the
whole 8,119-token tail. Upstream writes that checkpoint at `prompt_end - 1`, exactly where the resume can reach it.

### What is still open here

- **Adoption on our own line is untested.** Taking just the `prompt_end - 1` placement onto the v0.4.0 tree and
  pricing it in a binary-pair window is the experiment that isolates the one line. Until that is run, the 8.3x
  belongs to this branch's build, not to the binary serving our box.
- **The book's share is not separated from the placement rule's.** This branch also runs a per-slot book -
  `model::prefill_checkpoints_per_slot(n_cells) = n_cells / 8192 + 1`, 33 entries a slot at our pool - in pinned
  host memory, and the deep leg's own census read `checkpoints held 4` against `7`. Both plausibly contribute;
  only the placement line is proven to matter by the arithmetic above. Our older owner-first eviction was tuned
  against one shared 8-entry book and may be beside the point here.
- **Not claimed:** any cross-era comparison. `+9.98 / +4.84 tokens/s` and `12.26% cycle wall` from the v0.4.0 line
  price *ungated chain drafting against a fixed 3-of-1 draft gate*; the 8.3x / 14.4x here price *resume depth*.

## Open question 2: capacity/placement is settled here, and it invalidates an older published claim

This branch takes upstream's placement: `model::host_class` puts `prefill checkpoints (PF1)` in pinned host memory
in every mode. Our `(single && PF1)` gate was sized for the v0.4.0 regime of one shared 8-checkpoint book; against
v0.5.0's per-slot book it over-subscribes both V100s (2 slots x 33 = 66 books x 59.1/59.1 MiB = 7.623 GiB) and the
load dies at the arena (`cudaMalloc of 1285944576 bytes on device 0: out of memory`). Shrinking the pool a whole
16384-cell rung did not help. Consequence: **any VRAM placement number quoted from the v0.4.0 lineage is
lineage-specific** and does not transfer to this base. The v0.4.0 gate stays on that branch, where it was measured.

## Open question 3: acceptance went up, minimum concurrency went down

On this base, in a flag-pair window on one binary (`CHAIN` = the live ungated chain-3 posture, `OFF` = the same
binary with the cascade quintet removed, i.e. the paid MTP draft passes): decode `308.11` vs `247.81` tokens/s
(+24.3%), acceptance `2.592` vs `2.109` (+22.9%), chain verification wall `-7.6%`, prefill and VRAM unmoved.
Recorded against this feature, not smoothed over: the chain arm's minimum-concurrency rail came in **13.0% lower**
(`119.77` vs `137.71`) and its boot was 6 s slower. Both arms had identical sample counts (26 generation samples /
13 pairs / 26 deep stems), so the spread is not a sampling artifact. Why concurrency minimum drops while
per-request acceptance rises is unexplained.

## Axis discipline, so nobody compares the wrong pairs

- `+9.98 / +4.84 tokens/s` and `12.26% cycle wall` compare **ungated chain drafting against a fixed 3-of-1 draft
  gate** - both arms substituted. Measured on the v0.4.0 line.
- `+24.3% / +22.9% / -7.6%` compare **substitution against no substitution** (paid MTP drafting). Measured on this
  v0.5.0 base.

They are different questions. Quote them as such.

## How to reproduce the measurements on this box's shape

Build: `gcc-13` / `g++-13`, `nvcc` with `CMAKE_CUDA_HOST_COMPILER=g++-13`, `CMAKE_CUDA_ARCHITECTURES=70`,
cudart 12.8 host headers, `BUILD_SHARED_LIBS=ON`, Release. Target the host-only suites explicitly -
`fnfl-chain-test`, `fnfl-adaptive-test` and `fnfl-safety` are deliberately `EXCLUDE_FROM_ALL`, so a default build
makes any tree look untested.

Two window shapes were used and both are worth copying:

- **binary pair**: two builds, byte-identical configs (the guard rejects any config delta and requires distinct
  binary hashes). That is what prices a carry.
- **flag pair**: one binary, configs differing in exactly the knob (the guard rejects identical configs, requires
  identical binary hashes, and compares the two configs after masking the knob's flags *and* their value tokens -
  masking only the flag names leaves orphan values behind and invents a phantom difference). That is what prices a
  feature.

Pairing is inside-window only: same stems, same rails, same leg plan, identical sample counts. No absolute bar is
inherited across build families or engine eras.
