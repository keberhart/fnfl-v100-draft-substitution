#pragma once

// E2 (fnfl-scheduling STATUS plan-of-record, ~/v100/fnfl-scheduling): the decode thread's GPU-completion
// wait policy (fn/runtime/target.cpp target::wait). Today the two-card path raw-spins (_mm_pause polling
// the mapped-host completion records); the one-card expert-cache 'quiet' mode backs off: 64 pause checks,
// then nanosleep doubling 5 -> 50 us, PR_SET_TIMERSLACK=1 us.
//
// --fnfl-wait-backoff 1 moves the two-card path onto the SAME decision line with a configurable schedule;
// 0 (default) reproduces today's engine exactly: the decision function returns 0 for every check count
// (pure spin), no sleeps, no timerslack call (off-invariance by construction; the rollback is the knob).
// Whole host-side, pure integer schedule math: header-only, no device allocation, unit-testable straight
// against the fork headers (fn/runtime/wait_policy_test.cpp, the adaptive_depth.h precedent).

#include <algorithm>
#include <cstdint>

namespace fn::runtime {

// the legacy one-card quiet schedule, pre-E2 and unchanged by the knob: 64 spin checks, naps doubling
// 5000 ns to a 50000 ns ceiling
static constexpr int32_t k_wait_legacy_spin  = 64;
static constexpr int64_t k_wait_legacy_floor = 5000;
static constexpr int64_t k_wait_legacy_cap   = 50000;

// one slot's wait schedule (armed from engine_config by fnfl_arm_wait_policy, the J12 adaptive bind's
// shape; unarmed/off: spin == true for every check, the behaviour without the switches exactly)
struct wait_policy {
    bool     on      = false;  // --fnfl-wait-backoff 0|1 (0: the two-card path spins as before)
    int32_t  spin    = 64;     // --fnfl-wait-spin-iters 1..100000: raw-pause checks before the first nap
    int64_t  nap_floor = 5000; // --fnfl-wait-sleep-floor-us 1..1000: first nap, ns value = us * 1000
    int64_t  nap_cap   = 50000; // --fnfl-wait-sleep-cap-us 1..100000: the doubling's ceiling

    bool      spin_now = true; // off: true once armed, the pure-spin path every check
    int64_t   max_nap_ns = 0;  // the longest nap this schedule can take (0 off: target.cpp arms nothing)

    // per-request tallies (the wait's own telemetry line; the schedule memory is stateless, so nothing
    // carries across requests): rounds slept, naps taken. mutable: target::wait holds the policy through
    // a const pointer (the engine owns it) and only fills these on the hot path
    mutable int64_t rounds_slept = 0;
    mutable int64_t naps         = 0;
};

// the schedule decision — the REAL helper target::wait consults (the arm-the-real-helper rule;
// fn/runtime/wait_policy_test.cpp drives this function, not a copy of it): given the checks already spent
// in this wait, return the nap length in ns, 0 for a raw-pause check. legacy_single keeps the pre-E2
// one-card quiet behaviour identical whatever the knob says (the knob only moves the two-card path).
inline int64_t wait_policy_nap_ns(const wait_policy & p, bool legacy_single, int64_t checks) {
    if (legacy_single) {
        return checks <= k_wait_legacy_spin ? 0 : k_wait_legacy_floor; // target.cpp's own doubling follows
    }
    // spin_now (true when the policy is off): spin at every check count, whatever they are
    return (checks <= p.spin || p.spin_now) ? 0 : p.nap_floor;
}

// target::wait's backoff gate — the REAL decision helper (the arm-the-real-helper rule;
// fn/runtime/wait_policy_test.cpp's gate matrix drives this function, not a copy). Parent-gate ruling
// (STATUS §5): the two-card case is `!single && pol.on` — steady prod has NO expert cache service
// (dormant pool), so a gate that also demanded ex_service would leave --fnfl-wait-backoff inert in a
// prod-shape arm (the J12 take-1 inert class). The legacy one-card quiet branch stays `single &&
// ex_service` exactly as shipped before E2, unchanged whatever the knob says. Off-invariance: off =>
// the two-card term is false (today's raw-pause spin), and the one-card term is the pre-E2 expression.
inline bool wait_policy_use(bool single, bool ex_service, const wait_policy & p) {
    return (single && ex_service) || (!single && p.on);
}

// bind a slot's policy to the engine config (engine::init's bind + the per-step config-drift rebind, the
// fnfl_arm_adaptive precedent, adaptive_depth.h): policy fields follow the config; the tallies reset here
// (they are per-request). Lagging state deliberately absent: the schedule is stateless.
inline void fnfl_arm_wait_policy(wait_policy & p, bool on, int32_t spin, int64_t nap_floor_us,
                                 int64_t nap_cap_us) {
    p.on        = on;
    p.spin      = spin;
    p.nap_floor = nap_floor_us * 1000; // knobs are microseconds, naps are nanoseconds
    p.nap_cap   = nap_cap_us * 1000;
    p.spin_now  = !on;
    p.max_nap_ns = on ? std::max(p.nap_floor, p.nap_cap) : 0;
    p.rounds_slept = 0;
    p.naps         = 0;
}

} // namespace fn::runtime
