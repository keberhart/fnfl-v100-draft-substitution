// fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
// In this fork line this file was authored or modified by an AI coding agent under human
// direction. Upstream authorship and the MIT license still cover everything not written
// here; measurements in results/ are single-box and self-reported. Not a warranty.
// E3b live proof (CPU-only, no GPU, no prod): httplib::ThreadPool worker inheritance of the
// CONSTRUCTING thread's affinity (the --fnfl-http-node sandwich mechanism).
#include "httplib.h"
#include <sched.h>
#include <pthread.h>
#include <cstdio>
#include <atomic>
#include <chrono>
#include <thread>
#include <vector>

static void say(const char * s) { std::printf("%s\n", s); std::fflush(stdout); }
static std::vector<int> allowed() {
    cpu_set_t g; CPU_ZERO(&g);
    sched_getaffinity(0, sizeof(g), &g);
    std::vector<int> v;
    for (int c = 0; c < 64; ++c) if (CPU_ISSET(c, &g)) v.push_back(c);
    return v;
}

int main() {
    setvbuf(stdout, nullptr, _IONBF, 0);
    auto a0 = allowed();
    std::printf("stage1 main affinity: n=%zu min=%d max=%d\n", a0.size(), a0.front(), a0.back());

    cpu_set_t saved; CPU_ZERO(&saved); sched_getaffinity(0, sizeof(saved), &saved);
    cpu_set_t n1; CPU_ZERO(&n1);
    for (int c = 12; c <= 23; ++c) CPU_SET(c, &n1);
    if (pthread_setaffinity_np(pthread_self(), sizeof(n1), &n1) != 0) { perror("narrow"); return 2; }
    auto a1 = allowed();
    std::printf("stage2 narrowed: n=%zu min=%d max=%d\n", a1.size(), a1.front(), a1.back());

    std::atomic<int> tasks{0}, offnode{0}, lo_min{99}, hi_max{-1};
    {
        httplib::ThreadPool pool(4, 12);           // construct under narrowed affinity
        std::printf("stage3 pool constructed\n");
        for (int i = 0; i < 24; ++i) {
            pool.enqueue([&]{
                auto a = allowed();
                if (!a.empty()) {
                    if (a.front() < lo_min) lo_min = a.front();
                    if (a.back()  > hi_max) hi_max = a.back();
                    if (a.front() < 12 || a.back() > 23) offnode.fetch_add(1);
                }
                tasks.fetch_add(1);
            });
        }
        for (int w = 0; w < 50 && tasks.load() < 24; ++w)
            std::this_thread::sleep_for(std::chrono::milliseconds(100));
        std::printf("stage4 tasks=%d worker affinity lo_min=%d hi_max=%d offnode=%d\n",
                    tasks.load(), lo_min.load(), hi_max.load(), offnode.load());
        pool.shutdown();                     // explicit shutdown BEFORE destruction
        std::printf("stage4b shutdown returned\n");
    }                                        // destructor
    std::printf("stage5 pool destroyed\n");

    sched_setaffinity(0, sizeof(saved), &saved);
    auto a2 = allowed();
    std::printf("stage6 main restored: n=%zu\n", a2.size());
    bool pass = tasks.load() == 24 && offnode.load() == 0 && lo_min.load() >= 12 && hi_max.load() <= 23;
    std::printf(pass ? "E3b INHERITANCE PROOF: PASS\n" : "E3b INHERITANCE PROOF: FAIL\n");
    return pass ? 0 : 1;
}
