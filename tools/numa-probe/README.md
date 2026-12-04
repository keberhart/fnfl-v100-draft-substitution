# tools/numa-probe — CPU-only affinity/inheritance proofs (fnfl-scheduling E3)

| probe | question it answers | green verdict |
|---|---|---|
| `probe_affinity.c` | Do explicit `pthread_setaffinity_np` calls **escape** a `numactl --cpunodebind=` mask? | YES -> launcher blanket masks cannot deliver engine pins (STATUS §6) |
| `probe_httppool.cpp` | Does `httplib::ThreadPool` confine workers to the **constructing thread's** affinity? | YES -> the `--fnfl-http-node` sandwich (save/narrow/construct/restore) is sound (STATUS §6.1) |

Run: `./run.sh [build-dir]` (default `<internal-notes>/worktree-sched/build-wait`; needs
`vendor/cpp-httplib/libcpp-httplib.a` from a fork build). Scratch under `~/logs/_misc/numa-probe-*`
(removed on exit). No GPU, no prod, no window; never touches :<prod-port>.

History: both first ran 2026-12-03 during the E3 draft gate. The httppool probe's first take hung:
`httplib::ThreadPool::~ThreadPool` is `= default` — `shutdown()` must be called before destruction
(httplib's own server teardown does call it, `httplib.cpp:9211`). Green outputs recorded in
`STATUS.md` §7.
