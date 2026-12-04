# `tools/census/` — observational acceptance census from prod logs

| tool | what / how | why it exists |
|---|---|---|
| `census.py` | parses `FNFL request:` lines from `~/logs/llama/flash-iq3/*/server.log` **provenance-gated by each launch's own `git:<branch>@<sha>` header**; per-era x band medians + acceptance histograms + chain-completion fractions. `python3 census.py --all --out ../../out/<run>` → `census.tsv`, `acceptance_hist.tsv`, `census.json`. Zero prod contact (reads logs only). | Rank-1 of the project: where the d3 accept chain dies. The server's per-position Prometheus counters are shipped but never fed at `leakhunt-borrow` (see STATUS §6), so the request lines are currently the ONLY acceptance telemetry. Banding (short/mid/deep/xdeep by delivered tokens) follows the fnfl-repetition rule that mixed medians have been wrong four times. |

Observational reading only: era-to-era, content mix varies; causal numbers stay in paired windows
(same doctrine as `<internal-notes>/tools/cascade/prod_tg_track.py`, which this extends, not
replaces). `FNFL request:` fields are PER-REQUEST MEDIANS over that request's speculative steps.

Admission test (drawer rule): it decides a claim about a served model from its logs, CPU-only —
belongs here rather than in `~/bin` because its banding + provenance gate are this project's shape.
