# design/patches — how to use

Everything forks from `8d20584` (prod engine tip on `leakhunt-borrow`). No builds were run here
(host-only `g++ -fsyntax-only` passed on every touched TU); review line-by-line before dispatching
windows (STATUS §8 doctrine).

- `0001..0004-*.patch` — the stacked C+B sequence (`git am` onto 8d20584 reproduces branch
  `fnfl-spec/cascade-subst`: 0001/0002 = clean cherry-picks of cascade-t5b `9833570`+`28ea287`,
  0003 = J10-C substitution variant, 0004 = B metrics fill stacked on C).
- `C_full_vs_8d20584.diff` — one flat diff of the whole cascade-subst cascade work (8d20584..d501935).
- `standalone-B/0001-*.patch` + `B_standalone_vs_8d20584.diff` — the **recommended first window**:
  metrics fill alone at 8d20584 = branch `fnfl-spec/metrics-fill` commit `123f220`
  (+69/−8, 5 files). Independent of cascade; STATUS §8 queues B before C.
- Branches exist locally in `~/workspace/llms/forks/fnfl-v100` (object store shared by all clones):
  `fnfl-spec/cascade-subst` (tip `f230af0`), `fnfl-spec/metrics-fill` (tip `123f220`). Nothing
  pushed. Worktrees: `<internal-notes>/worktree` and `<internal-notes>/<internal-notes>`.
- `../DESIGN.md` — full design with file:line anchors, semantics decisions, EV math, window plan.
- `../../tools/subset-audit/subset_audit.py` — Task A CPU-only audit (see DESIGN.md §A for the runbook).
