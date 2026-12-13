// E3 (fnfl-scheduling STATUS §6.1): the node CPU selection + affinity-sandwich standalone unit — no engine,
// no GPU, no httplib: fn/runtime/node_affinity.h is header-only host code (the fnfl-wait-test precedent,
// g++ -std=c++17 -I <repo root> fn/runtime/node_affinity_test.cpp; cmake target fnfl-node-test).
//
// Drives the REAL helpers the engine and the HTTP seam call: parse_cpu_list, numa_nodes, node_cpus
// (selection: process affinity mask ∩ /sys/devices/system/node/nodeN/cpulist — this box exposes that file,
// not the per-CPU cpuN/numa_node symlink), pick_node_cpu, and the affinity_scope sandwich the HTTP
// ThreadPool construction rides — set, spawn children (they inherit the narrowed mask: this is the
// httplib::ThreadPool mechanism proven here with plain std::thread), restore the saved mask verbatim.
//
// build: g++ -std=c++17 -I <repo root> fn/runtime/node_affinity_test.cpp -o node_affinity_test

#include "fn/runtime/node_affinity.h"

#include <sched.h>
#include <algorithm>
#include <cstdio>
#include <fstream>
#include <thread>
#include <vector>

using fn::runtime::affinity_scope;
using fn::runtime::node_cpus;
using fn::runtime::numa_nodes;
using fn::runtime::parse_cpu_list;
using fn::runtime::pick_node_cpu;

static int fails = 0;

#define CHECK(cond)                                                                                                    \
    do {                                                                                                               \
        if (!(cond)) {                                                                                                 \
            ++fails;                                                                                                   \
            printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond);                                                     \
        }                                                                                                              \
    } while (0)

static std::vector<int32_t> mask_cpus() { // this thread's affinity mask as an ascending CPU list
    cpu_set_t mask;
    CPU_ZERO(&mask);
    std::vector<int32_t> out;
    if (sched_getaffinity(0, sizeof(mask), &mask) != 0) {
        return out;
    }
    for (int32_t c = 0; c < CPU_SETSIZE; ++c) {
        if (CPU_ISSET(c, &mask)) {
            out.push_back(c);
        }
    }
    return out;
}

static std::vector<int32_t> read_cpulist(int32_t node) { // the raw sysfs list, for an independent comparison
    std::ifstream f("/sys/devices/system/node/node" + std::to_string(node) + "/cpulist");
    std::string line;
    if (!f || !std::getline(f, line)) {
        return {};
    }
    return parse_cpu_list(line);
}

int main() {
    const std::vector<int32_t> allowed = mask_cpus();
    CHECK(!allowed.empty());
    printf("process affinity: %zu CPUs\n", allowed.size());

    // 1. range-list parsing: the exact sysfs shapes plus the degenerate ones
    CHECK(parse_cpu_list("0-11,24-35") == std::vector<int32_t>({0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 24, 25, 26,
                                                                27, 28, 29, 30, 31, 32, 33, 34, 35}));
    CHECK(parse_cpu_list("12") == std::vector<int32_t>({12}));
    CHECK(parse_cpu_list("").empty());
    CHECK(parse_cpu_list("garbage").empty());
    CHECK(parse_cpu_list("5-").empty()); // a truncated range ends the parse (never guess the rest)

    // 2. selection: every node sysfs exposes has candidates; they are exactly the mask CPUs on the node's
    //    cpulist, ascending (deterministic); the nodes' CPU sets are disjoint; unknown nodes and the knob's
    //    off spelling (-1) select nothing.
    const std::vector<int32_t> nodes = numa_nodes();
    CHECK(!nodes.empty()); // a box exposing no NUMA info would select nothing; this box exposes node 0 and 1
    printf("nodes seen:");
    for (const int32_t n : nodes) {
        printf(" %d", n);
    }
    printf("\n");
    CHECK(std::find(nodes.begin(), nodes.end(), 0) != nodes.end()); // this box's map (STATUS §6): node 0 =
    CHECK(std::find(nodes.begin(), nodes.end(), 1) != nodes.end()); // 0-11,24-35; node 1 = 12-23,36-47 (V100s)
    for (const int32_t n : nodes) {
        const std::vector<int32_t> got = node_cpus(n);
        CHECK(!got.empty());
        CHECK(std::is_sorted(got.begin(), got.end()));
        std::vector<int32_t> want;
        for (const int32_t cpu : read_cpulist(n)) {
            if (std::find(allowed.begin(), allowed.end(), cpu) != allowed.end()) {
                want.push_back(cpu);
            }
        }
        CHECK(got == want); // mask ∩ cpulist, nothing else
        printf("  node %d: %zu candidate CPUs, first %d last %d\n", n, got.size(), got.front(), got.back());
    }
    CHECK(std::find(node_cpus(1).begin(), node_cpus(1).end(), 12) != node_cpus(1).end()); // the box's map holds
    CHECK(node_cpus(-1).empty());
    CHECK(node_cpus(99).empty()); // an unexposed node selects nothing (never a wrong-node fallback)
    for (size_t i = 0; i < nodes.size(); ++i) {
        for (size_t j = i + 1; j < nodes.size(); ++j) {
            const std::vector<int32_t> a = node_cpus(nodes[i]), b = node_cpus(nodes[j]);
            for (const int32_t c : a) {
                CHECK(std::find(b.begin(), b.end(), c) == b.end()); // nodes' CPU sets are disjoint
            }
        }
    }

    // 3. pick_node_cpu: idx 0 is the first candidate, idx beyond the set gives -1 (callers treat -1 as
    //    "no pin", the cache::pin_thread shape)
    const int32_t node = 1; // the knob's live target on this box (node 1 carries the V100s)
    const std::vector<int32_t> target = node_cpus(node);
    CHECK(!target.empty());
    CHECK(pick_node_cpu(node, 0) == target[0]);
    if (target.size() > 1) {
        CHECK(pick_node_cpu(node, 1) == target[1]);
        CHECK(pick_node_cpu(node, 1) != pick_node_cpu(node, 0)); // the service/decode pair lands on two CPUs
    }
    CHECK(pick_node_cpu(node, target.size()) == -1);
    CHECK(pick_node_cpu(-1, 0) == -1);

    // 4. the sandwich (the --fnfl-http-node mechanism, proven with plain threads): save, narrow to the
    //    node's CPUs, spawn children — each child's OWN sched_getaffinity reads the narrowed set (the
    //    httplib ThreadPool threads inherit the constructing thread's affinity the same way) — then the
    //    scope exits and the saved mask is restored verbatim; a later child inherits the restored mask.
    const int32_t n_kids = 4;
    int kids_exact = 0;
    {
        affinity_scope scope(target);
        CHECK(scope.ok());
        CHECK(mask_cpus() == target); // narrowed exactly to the node's CPUs
        std::vector<std::thread> kids;
        for (int32_t k = 0; k < n_kids; ++k) {
            kids.emplace_back([&] { kids_exact += mask_cpus() == target ? 1 : 0; });
        }
        for (std::thread & t : kids) {
            t.join();
        }
    }
    CHECK(kids_exact == n_kids); // every spawned child inherited the narrowed mask exactly
    CHECK(mask_cpus() == allowed); // the saved mask restored verbatim on scope exit

    int late = 0;
    {
        std::thread t([&] { late = mask_cpus() == allowed ? 1 : 0; });
        t.join();
    }
    CHECK(late == 1); // a thread created after the restore inherits the restored (original) mask

    // 5. degenerate shapes change nothing: an empty candidate set (an unexposed node) marks ok() false and
    //    leaves the mask untouched — every engine/HTTP caller treats !ok() as "no pin"
    {
        affinity_scope scope(node_cpus(99));
        CHECK(!scope.ok());
        CHECK(mask_cpus() == allowed);
    }

    // 6. WIRING CONTRACT (w238 take-2 post-mortem): the settings line is the window's gate, so every E3 knob
    //    must travel the WHOLE chain or the engine's own witness contradicts its CLI knobs and a correctly
    //    built window refuses a healthy arm. --fnfl-http-node parsed into params.fnfl and was consumed by
    //    the HTTP seam, but the fnfl -> load-params copy line (the witness's source, fn/glue/fnfl_glue.cpp
    //    "http node %d") was missing: the sandwich ran while the witness printed "http node -1" (arm abort,
    //    fitstate=3). This audit drives the same grep the parent gate runs, so the suite fails where the
    //    window would. Patterns are the shipped source lines; counts are exact.
    {
        auto count_hits = [](const char * pat, const char * file) -> int {
            char cmd[512];
            snprintf(cmd, sizeof(cmd), "grep -cE '%s' '%s' 2>/dev/null || true", pat, file);
            FILE * p = popen(cmd, "r");
            if (!p) return -1;
            int n = -1;
            if (fscanf(p, "%d", &n) != 1) n = -1;
            pclose(p);
            return n;
        };
        // guard: the audit must not run vacuously from a stray cwd
        const int sanity = count_hits("add_opt", "common/arg.cpp");
        CHECK(sanity > 100); // a real tree, not an empty grep from the wrong directory
        if (sanity > 100) {
            CHECK(count_hits("\"--fnfl-engine-node\"", "common/arg.cpp")            == 1); // parsed
            CHECK(count_hits("\"--fnfl-http-node\"", "common/arg.cpp")              == 1); // parsed
            CHECK(count_hits("params_base\\.fnfl\\.engine_node", "tools/server/server-context.cpp") == 1); // fnfl -> load-params copy
            CHECK(count_hits("params_base\\.fnfl\\.http_node", "tools/server/server-context.cpp")   == 1); // fnfl -> load-params copy (the line w238 take-2 proved was MISSING)
            CHECK(count_hits("params\\.fnfl\\.http_node", "tools/server/server-http.cpp")           >= 1); // consumed by the HTTP seam
            CHECK(count_hits("params\\.config\\.http_node", "fn/glue/fnfl_glue.cpp")               == 1); // witness reads the copied value
            CHECK(count_hits("params\\.config\\.engine_node", "fn/glue/fnfl_glue.cpp")             == 1); // engine-side binding
            // E4 (20261207): the --threads-http WITNESS. The knob itself is upstream (--threads-http ->
            // params_base.n_threads_http, consumed by the HTTP seam as max(n_parallel+4, hardware_concurrency-1)
            // when < 1), but the settings line never printed it, so a cap arm was indistinguishable from the
            // control to the window's witness law (CONTROL-CONTAMINATED refusal). Like E3, the witness rides a
            // fnfl_load_params COPY (fnfl.h field + the server-context copy line): if the copy is missing the
            // pool shrinks while the witness prints "http threads -1" - the w238 take-2 mutant class, caught
            // here by exact-count greps on every link of the chain: parse, copy, consume, print.
            CHECK(count_hits("\"--threads-http\"", "common/arg.cpp") == 1); // parsed (upstream knob)
            CHECK(count_hits("params\\.n_threads_http = value", "common/arg.cpp") == 1); // bound to the parsed params
            CHECK(count_hits("lp\\.n_threads_http = params_base\\.n_threads_http", "tools/server/server-context.cpp") == 1); // fnfl -> load-params copy (the witness's source)
            CHECK(count_hits("auto n_threads_http = params\\.n_threads_http", "tools/server/server-http.cpp") == 1); // consumed by the HTTP seam (same common_params object)
            CHECK(count_hits("params\\.n_threads_http", "fn/glue/fnfl_glue.cpp") == 1); // witness reads the copied value
            CHECK(count_hits("http threads %d \\(E4", "fn/glue/fnfl_glue.cpp") == 1); // the witness clause is shipped in the settings-line fprintf
        } else {
            printf("note: wiring-contract audit skipped (not run from the repo root)\n");
        }
    }

    if (fails == 0) {
        printf("FNFL node-affinity unit: PASS (range-list parse, selection mask∩cpulist ascending, disjointness, "
               "pick bounds, sandwich inherit+restore semantics, degenerate no-op, E3 wiring-contract audit, "
               "E4 --threads-http witness audit)\n");
        return 0;
    }
    printf("FNFL node-affinity unit: FAIL (%d checks)\n", fails);
    return 1;
}
