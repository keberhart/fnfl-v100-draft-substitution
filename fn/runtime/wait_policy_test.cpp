// E2 (fnfl-scheduling plan-of-record): the wait policy's standalone unit — no engine, no GPU, no llama libs:
// fn/runtime/wait_policy.h is header-only pure integer schedule math (the fnfl-adaptive-test precedent).
// It drives the REAL helpers (the arm-the-real-helper rule): wait_policy_nap_ns is the exact decision
// target::wait consults, fnfl_arm_wait_policy is the exact bind engine::init / engine::step call.
//
// Covers: off-invariance (off => pure spin for every check count, zero sleeps, unarmed zero shape),
// the legacy one-card schedule's bounds (unchanged whatever the knob says), the knob's spin boundary and
// doubling bounds, and the arming helper's field bindings.
//
// build: g++ -std=c++17 -I <repo root> fn/runtime/wait_policy_test.cpp -o wait_policy_test

#include "fn/runtime/wait_policy.h"

#include <cstdio>

using fn::runtime::fnfl_arm_wait_policy;
using fn::runtime::wait_policy;
using fn::runtime::wait_policy_nap_ns;

static int fails = 0;

#define CHECK(cond)                                                                                                    \
    do {                                                                                                               \
        if (!(cond)) {                                                                                                 \
            ++fails;                                                                                                   \
            printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond);                                                    \
        }                                                                                                              \
    } while (0)

// mirrors target::wait's knob branch exactly (the doubling target.cpp runs after the decision returns non-zero)
static int64_t engine_nap(const wait_policy & p, int64_t checks, int64_t & nap_ns) {
    if (wait_policy_nap_ns(p, false, checks) == 0) {
        return 0;
    }
    const int64_t n = nap_ns;
    nap_ns          = std::min(nap_ns * 2, p.nap_cap);
    return n;
}

int main() {
    // 1. off-invariance: an unarmed policy (target::wait's null wait_pol_ stands in for this shape) and an
    //    off-armed one both answer 0 (spin) for every check count: the two-card wait raw-spins, zero sleeps
    wait_policy off;
    fnfl_arm_wait_policy(off, false, 64, 5, 50);
    CHECK(off.spin_now);
    CHECK(off.max_nap_ns == 0); // the regression guard against un-arming: the unarmed zero shape
    for (int64_t c = 0; c <= 100000; ++c) {
        CHECK(wait_policy_nap_ns(off, false, c) == 0);
    }
    wait_policy def; // the struct's default shape (never armed): also pure spin everywhere
    for (int64_t c = 0; c <= 1000; ++c) {
        CHECK(wait_policy_nap_ns(def, false, c) == 0);
    }

    // 2. the legacy one-card quiet schedule: 64 checks spin (checks 1..64), nap from check 65; the knob's
    //    schedule fields cannot move it (the knob only re-shapes the two-card path)
    CHECK(wait_policy_nap_ns(off, true, 1) == 0);
    CHECK(wait_policy_nap_ns(off, true, 64) == 0);
    CHECK(wait_policy_nap_ns(off, true, 65) == 5000);
    wait_policy big; // absurd knob values: legacy branch untouched
    fnfl_arm_wait_policy(big, true, 100000, 1000, 100000);
    CHECK(wait_policy_nap_ns(big, true, 64) == 0);
    CHECK(wait_policy_nap_ns(big, true, 65) == 5000);

    // 3. the knob path (two cards): spin boundary at the configured count, naps from the floor, doubling to
    //    the cap, staying at the cap
    wait_policy on;
    fnfl_arm_wait_policy(on, true, 10, 20, 160);
    CHECK(!on.spin_now);
    CHECK(on.spin == 10);
    CHECK(on.nap_floor == 20000); // us -> ns in the arming helper
    CHECK(on.nap_cap == 160000);
    CHECK(on.max_nap_ns == 160000);
    for (int64_t c = 1; c <= 10; ++c) {
        CHECK(wait_policy_nap_ns(on, false, c) == 0);
    }
    CHECK(wait_policy_nap_ns(on, false, 11) == 20000);
    CHECK(wait_policy_nap_ns(on, false, 1000) == 20000); // the decision is the floor's gate; the doubling is the caller's
    int64_t nap_ns = on.nap_floor;
    const int64_t want[6] = { 20000, 40000, 80000, 160000, 160000, 160000 };
    for (int64_t i = 0; i < 6; ++i) {
        CHECK(engine_nap(on, 11 + i, nap_ns) == want[i]);
    }

    // 4. knob == the legacy schedule exactly: with 64/5/50 the two-card path lands on the 1-card quiet shape
    wait_policy mirror;
    fnfl_arm_wait_policy(mirror, true, 64, 5, 50);
    CHECK(wait_policy_nap_ns(mirror, false, 64) == 0);
    CHECK(wait_policy_nap_ns(mirror, false, 65) == 5000);
    nap_ns = mirror.nap_floor;
    const int64_t legacy_want[5] = { 5000, 10000, 20000, 40000, 50000 };
    for (int64_t i = 0; i < 5; ++i) {
        CHECK(engine_nap(mirror, 65 + i, nap_ns) == legacy_want[i]);
    }
    CHECK(engine_nap(mirror, 70, nap_ns) == 50000); // stays capped

    // 5. the arming helper's bindings: every engine_config knob reaches its policy field (the J12 w226 defect
    //    class: an un-armed policy stays inert whatever the settings line prints), and a rebind resets the
    //    per-request tallies while leaving no lagging state to lose
    wait_policy b;
    fnfl_arm_wait_policy(b, false, 1, 1000, 1);
    CHECK(!b.on && b.spin == 1 && b.nap_floor == 1000000 && b.nap_cap == 1000);
    CHECK(b.spin_now && b.max_nap_ns == 0); // off rebind: back to the pure-spin shape
    fnfl_arm_wait_policy(b, true, 7, 3, 9);
    CHECK(b.on && b.spin == 7 && b.nap_floor == 3000 && b.nap_cap == 9000);
    CHECK(!b.spin_now && b.max_nap_ns == 9000);
    b.rounds_slept = 5;
    b.naps         = 9;
    fnfl_arm_wait_policy(b, true, 7, 3, 9); // config-drift rebind
    CHECK(b.rounds_slept == 0 && b.naps == 0); // tallies reset at the bind (per-request)

    // 6. the backoff GATE matrix (target::wait's real helper, wait_policy_use; parent-gate ruling, STATUS §5).
    //    (single, ex_service, knob) — the prod-shape finding: steady prod is two-card with NO expert cache
    //    service (dormant pool), so 2-card + knob ON + no ex_service MUST back off (the pre-fix gate left the
    //    knob inert there); OFF must NEVER back off on the two-card path; the legacy one-card branch is
    //    unchanged whatever the knob says.
    wait_policy goff, gon;
    fnfl_arm_wait_policy(goff, false, 64, 5, 50);
    fnfl_arm_wait_policy(gon, true, 64, 5, 50);
    printf("gate matrix (single,ex_service,knob -> backoff):\n");
    struct gm { bool single, ex; const wait_policy * p; bool want; const char * why; };
    const gm rows[] = {
        { false, false, &goff, false, "2-card, knob OFF, no ex_service (prod shape): NEVER back off" },
        { false, true,  &goff, false, "2-card, knob OFF, ex_service set: NEVER back off" },
        { false, false, &gon,  true,  "2-card, knob ON, no ex_service (prod-shape arm): MUST back off (the gate fix)" },
        { false, true,  &gon,  true,  "2-card, knob ON, ex_service set: back off (eaac730 behavior kept)" },
        { true,  true,  &goff, true,  "1-card quiet legacy (ex_service set), knob OFF: back off (pre-E2 behavior)" },
        { true,  true,  &gon,  true,  "1-card quiet legacy, knob ON: unchanged by the knob" },
        { true,  false, &goff, false, "1-card, no ex_service, knob OFF: never backed off (pre-E2)" },
        { true,  false, &gon,  false, "1-card, no ex_service, knob ON: legacy branch unchanged regardless" },
    };
    for (const gm & r : rows) {
        const bool got = wait_policy_use(r.single, r.ex, *r.p);
        printf("  single=%d ex_service=%d knob=%s -> backoff=%d (want %d) %s\n", r.single, r.ex,
               r.p->on ? "ON" : "OFF", got, r.want, got == r.want ? "ok" : "MISMATCH");
        CHECK(got == r.want);
    }
    // the gate is inert-consistent with the schedule: off on the two-card path means wait_policy_use false
    // AND wait_policy_nap_ns 0 at every check count (sections 1 + this one together: the knob-off wait is
    // the raw-pause spin with no backoff branch entered at all)
    CHECK(!wait_policy_use(false, false, goff) && wait_policy_nap_ns(goff, false, 100) == 0);

    if (fails == 0) {
        printf("FNFL wait-policy unit: PASS (off-invariance, legacy bounds, knob schedule, arming bindings, "
               "backoff gate matrix)\n");
        return 0;
    }
    printf("FNFL wait-policy unit: FAIL (%d checks)\n", fails);
    return 1;
}
