# w104-step-probe-family (TOOLING)
**Status:** TOOLING — compiled into both candidate and fork-dbg builds; ships probes only.
**Base:** trial working tree + fork-src working tree · md5s trial `5cdefe0b…`, fork ELF `62a8c11c…`
## Description & justification
Five silent windows were caused by probes that appeared not to fire. Root causes fixed and
probe surface unified here:
1. Harness env chain: multi-var `ARM_*_ENV` ";"-split dropped the LAST element (`tr` output
   missing trailing newline / `${VAR//;/ }` single-argv). Fixed `${VAR//;/$'\n'}` in w80 + w100.
   (Prior multi-env windows only ever applied their FIRST var — relevant when re-reading old logs.)
2. `envcheck`: `/proc/<pid>/environ` grep per arm (w100_envcheck_census.sh) — proves env landed.
3. `STEPDBG`: boot-time print inside `llama_step_timing_enabled()` (trial) confirming getenv.
4. `every` honoring `=1` (trial) — dense per-ubatch dumps.
5. fork probe upgraded with `llama_step_timing_every()` + `last_g/last_n` fields → apples-to-apples
   phase dumps. CAVEAT: fork printf still divides by 200.0 → multiply fork values by 200/every.
## Diffs
`trial-probes.patch` (uncommitted: STEPDBG + every=1; earlier probe code is in committed
history e.g. fba32a0c2), `fork-probe-upgrade.patch` (fork-src).
## How tested / usage
See USAGE.md probe table + recipes; parse samples in evidence/.
## Results (enabled)
w104 first live dumps; w110 per-pp1024 phase parity (build/alloc equal both trees);
w111 node census (kernel parity, +6816 launches) — the instruments that closed the wave.
## Raw evidence
`evidence/`: envcheck files, STEPDBG proof, `w110-step-dumps-F-S.json.gz`,
`w111-node-trace-{F,S}.log.gz` (~10 MB raw originals also in run dir 20261104-183221-w14).
