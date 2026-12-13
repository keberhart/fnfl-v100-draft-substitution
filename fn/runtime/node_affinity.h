#pragma once

// E3 (fnfl-scheduling STATUS §6.1, --fnfl-engine-node / --fnfl-http-node): NUMA node-derived CPU selection
// for the engine's OWN pins, and the affinity sandwich the HTTP ThreadPool construction rides.
//
// Selection reads the process affinity mask (sched_getaffinity) and intersects it with the node's CPU list
// (/sys/devices/system/node/nodeN/cpulist — this box exposes that file, NOT the per-CPU cpuN/numa_node
// symlink: node 0 is 0-11,24-35, node 1 is 12-23,36-47, verified live 2026-12-03), keeping the ascending
// order (deterministic; the sysfs-read pattern of the cache_report.cpp physical_cores topology). Pins apply
// through the existing cache::pin_thread (fn/runtime/cache_util.h); the HTTP side uses affinity_scope (set
// -> construct -> restore): httplib pool threads inherit the constructing thread's affinity (source-verified
// mechanism; live readback rides the E3 window with taskset -pc).
//
// Off bars (the knob pattern): every caller guards on node >= 0; with the knobs off nothing here runs, so
// off is today's behaviour exactly (the engine binds nothing today — STATUS §6: pure unpinned drift).
// Never --membind anything: this header touches CPU affinity only, the launcher's prefer:1 memory valve
// stays untouched. Trap (STATUS §6 probes): an explicit setaffinity ESCAPES a launcher mask — that is the
// delivery mechanism, engine-side is the only place the split is expressible.
//
// The unit fn/runtime/node_affinity_test.cpp drives these REAL helpers (selection, pick, sandwich) with
// pure pthread: no engine, no GPU, no httplib.

#ifndef _GNU_SOURCE
#define _GNU_SOURCE 1 // cpu_set_t / CPU_ISSET / sched_getaffinity are the glibc GNU API; define before any
                      // system header this file pulls (units include this header first)
#endif

#include <sched.h>
#include <cstdint>
#include <fstream>
#include <string>
#include <vector>

namespace fn::runtime {

// parse a sysfs CPU range list ("0-11,24-35", single ids allowed) into an ascending CPU list; empty on a
// missing or unreadable file
inline std::vector<int32_t> parse_cpu_list(const std::string & text) {
    std::vector<int32_t> out;
    size_t i = 0;
    while (i < text.size()) {
        if (text[i] == ',') {
            ++i;
            continue;
        }
        size_t j = i;
        while (j < text.size() && text[j] >= '0' && text[j] <= '9') {
            ++j;
        }
        if (j == i) {
            break; // anything unexpected ends the parse (never guess the rest of the list)
        }
        const int32_t a = std::stoi(text.substr(i, j - i));
        int32_t b = a;
        if (j < text.size() && text[j] == '-') {
            ++j;
            size_t k = j;
            while (k < text.size() && text[k] >= '0' && text[k] <= '9') {
                ++k;
            }
            if (k == j) {
                break;
            }
            b = std::stoi(text.substr(j, k - j));
            j = k;
        }
        for (int32_t cpu = a; cpu <= b && cpu < CPU_SETSIZE; ++cpu) {
            out.push_back(cpu);
        }
        i = j;
    }
    return out;
}

// the box's NUMA nodes as exposed by sysfs (node directories with a readable cpulist)
inline std::vector<int32_t> numa_nodes() {
    std::vector<int32_t> out;
    for (int32_t node = 0; node < 64; ++node) {
        std::ifstream f("/sys/devices/system/node/node" + std::to_string(node) + "/cpulist");
        std::string line;
        if (f && std::getline(f, line) && !parse_cpu_list(line).empty()) {
            out.push_back(node);
        }
    }
    return out;
}

// candidate CPUs of NUMA node `node`: inside the process's affinity mask ∩ the node's cpulist, ascending
// (deterministic). Empty: the node has no CPU in the mask (or sysfs exposes no such node) — every caller
// treats empty as "no pin" (never a fallback to a wrong-node core).
inline std::vector<int32_t> node_cpus(int32_t node) {
    std::vector<int32_t> out;
    if (node < 0) {
        return out;
    }
    std::ifstream f("/sys/devices/system/node/node" + std::to_string(node) + "/cpulist");
    std::string line;
    if (!f || !std::getline(f, line)) {
        return out;
    }
    cpu_set_t mask;
    CPU_ZERO(&mask);
    if (sched_getaffinity(0, sizeof(mask), &mask) != 0) {
        return out;
    }
    for (const int32_t cpu : parse_cpu_list(line)) {
        if (cpu >= 0 && cpu < CPU_SETSIZE && CPU_ISSET(cpu, &mask)) {
            out.push_back(cpu);
        }
    }
    return out;
}

// the idx-th candidate of node `node` (-1: none): the decode pin takes idx 0, the cache service's pair
// takes 0 (service) and 1 (decode) the way the legacy cores[0][0]/cores[0][1] pair did
inline int32_t pick_node_cpu(int32_t node, size_t idx) {
    const std::vector<int32_t> cpus = node_cpus(node);
    return idx < cpus.size() ? cpus[idx] : -1;
}

// the affinity sandwich (server-http.cpp's --fnfl-http-node seam, and the engine's test-side twin): save
// this thread's affinity, narrow it to `cpus`, restore verbatim on scope exit. Anything THIS thread
// spawns while the scope is open inherits the narrowed mask (the httplib ThreadPool mechanism); the
// constructing thread's own mask is exactly restored. A failed save/set (or an empty candidate set) marks
// ok() false and changes nothing.
class affinity_scope {
  public:
    explicit affinity_scope(const std::vector<int32_t> & cpus) {
        CPU_ZERO(&saved_);
        ok_ = !cpus.empty() && sched_getaffinity(0, sizeof(saved_), &saved_) == 0;
        if (!ok_) {
            return;
        }
        cpu_set_t set;
        CPU_ZERO(&set);
        for (const int32_t c : cpus) {
            if (c >= 0 && c < CPU_SETSIZE) {
                CPU_SET(c, &set);
            }
        }
        ok_ = sched_setaffinity(0, sizeof(set), &set) == 0;
    }
    affinity_scope(const affinity_scope &)            = delete;
    affinity_scope & operator=(const affinity_scope &) = delete;
    ~affinity_scope() {
        if (ok_) {
            sched_setaffinity(0, sizeof(saved_), &saved_); // verbatim restore
        }
    }
    bool ok() const { return ok_; }

  private:
    cpu_set_t saved_;
    bool      ok_ = false;
};

} // namespace fn::runtime
