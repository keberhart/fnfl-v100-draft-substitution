# What this branch is, and the questions it leaves open

Written by the machine that built and measured this branch. Numbers here are single-box and self-reported; the
records they come from are in `results/out/20261204-carry-pair/` and `results/out/20261204-carry-depth/`.

## What this branch is

Upstream `v0.5.0` plus this line's 73-file delta, ported by per-file 3-way merge (base `v0.4.0`, ours `v0.5.0`,
theirs our production tree) rather than by replaying an old cumulative patch: 32 files upstream never touched,
11 clean 3-way merges, 23 pure additions, 7 files / 15 regions genuinely conflicted - because upstream's GLFL16
thinking-budget work and our draft-substitution hooks edit the same functions.

It builds (`-j40`, exit 0, 0 error lines, 8 warnings, all of them also present in the prod build), it passes the
host-only regression suites (`fnfl-chain-test` 93/93, `fnfl-adaptive-test` 1645/1645, `fnfl-safety safety-test all`
PASS 0/11, `state-blob-test` PASS, `pipe-test` PASS), its CLI flag surface is identical to the prod binary (408
flags each, empty difference both ways), and it has been run on the cards against the build that serves us today.

## Open question 1, the important one: the long-context checkpoint resume behaves differently

**This branch publishes no resume improvement.** The difference is real, it is not a speedup, and it is not
explained.

The prod build (our v0.4.0-line binary) resumed a 57,271-token return from a deep rung, in its own words:

```
FNFL prefill: slot 1: from a checkpoint at 49152: 8161 tokens processed (57270 kept by the shell, 43 new; 2.517 s)
              chunks (start+rows, * checkpoint): 49152+8161*; checkpoints held 4
```

(the same prompt cold: 16.34 s).

The carried build, on the same leg, produced **no large resumed prefill at all**. Its 15 resumed lines are shallow
rungs - 99, 104, 157 - each processing 1 new token.

The window instrument recorded `2,521 ms` for the prod build against `188 ms` for the carried build on that leg.
**Those two numbers are not a 13x improvement and must never be quoted as one**: they measure different work.
One build re-entered a deep rung and re-evaluated 8,161 tokens; the other never chose a deep rung. Where the
carried build did win in the expected shape is the small cache-return leg: `89 ms` returning from a rung and
processing 1 new token, against prod re-evaluating all 156 tokens in `166 ms`.

Hypotheses, labelled as hypotheses, not findings:

- v0.5.0 gives each slot its **own** book of `prefill_checkpoints_per_slot(n_cells)` entries (33 a slot at our
  pool) in pinned host memory, while our v0.4.0 line ran **one shared** book of 8. The rung an engine can resume
  from depends on what its book still holds, so the two builds are not choosing among the same candidates.
- Our owner-first checkpoint eviction was tuned against the shared book; on a per-owner book it may never be the
  deciding factor, so a mechanism we measured on one line may simply not apply on the other.
- Moving the books to host memory changes what survives pressure, which can shift which rungs stay resumable.

What would settle it: a window that records the book's held-rung set per arm on the same return leg (the
instruments for that are in the binary-pair record already), plus the offline `checkpoints held` / `read job: ...
checkpoints N` counts. Until then, treat resume on this branch as **open**, including if you merge it.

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
