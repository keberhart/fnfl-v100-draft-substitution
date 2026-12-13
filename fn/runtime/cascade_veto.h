#pragma once

// J19 stage-1 (docs/J19-cascade-veto.md, STATUS 34 F1): the cascade veto's host-decidable core.
// F1: the verify accept test `u*q(x) < p(x)` (fn/kernels/samp/samp.cu:1015, :1933) becomes `0 < 0` false ->
// ACCEPT-1 when the target row carries no mass for the candidate (wx=0) AND the draft carries none (qx=0).
// A cascade (ngram) proposal outside the draft subset ALWAYS has qx=0: that slice is decidable host-side,
// without the kernel's kept-list mass bit (stage-2). This header is the pure host-side half: no target, no
// CUDA - a test can drive it directly; the engine half is engine::step_cut_veto in runtime.cpp, which wires
// the truncation to target::cut exactly like step_cut's EOG cut.

#include <algorithm>
#include <cstdint>
#include <vector>

namespace fn::runtime {

// --fnfl-cascade-veto (canonical --fnfl-draft-chain-veto): off (0, default: today's behaviour exactly - no
// decision, no truncation, census witness may still count) | subset (1: a cascade proposal row whose token is
// NOT in the draft subset is cut out of the step, the EOG precedent). 2 reserved for the stage-2 mass rule.
constexpr int32_t veto_off = 0;
constexpr int32_t veto_subset = 1;

// Subset membership (built once per engine from model::read_draft_subset's IDs, sorted; 65536 ints).
struct subset_membership {
    std::vector<int32_t> ids; // sorted
    void build(std::vector<int32_t> v) {
        ids = std::move(v);
        std::sort(ids.begin(), ids.end());
        ids.erase(std::unique(ids.begin(), ids.end()), ids.end());
    }
    bool contains(int32_t tok) const {
        return std::binary_search(ids.begin(), ids.end(), tok);
    }
    bool ready() const { return !ids.empty(); }
};

// Which proposal indices of a step are cascade (lookup) rows. Modes (engine_config::cascade_mode):
//   1 append: the single appended row at d-1 (after the MTP prefix); 2 substitute: the replaced last slot d-1;
//   3 chain: links 0 .. chain_k-1 (the whole draft is cascade). `cascade` is the step's flag (step_info::cascade):
//   false means no cascade token fired this step, whatever the mode. d/chain_k are the step's own counts.
inline bool cascade_proposal_is_cascade(int32_t mode, bool cascade, int32_t d, int32_t chain_k, int32_t j) {
    if (!cascade || j < 0 || j >= d) {
        return false;
    }
    if (mode == 3) {
        return chain_k >= 1 && j < chain_k;
    }
    if (mode == 2 || mode == 1) {
        return j == d - 1;
    }
    return false;
}

// The livelock guard (brief contract C3): a vetoed step arms the slot's cooldown; while armed the chain hook
// must return k 0 and the substitute hook must skip (the step takes its arm's incumbent path); a step that
// commits without a veto clears it. One-step cooldown, per slot - a repeat veto of the same context is
// impossible by construction.
struct veto_state {
    int32_t cooldown = 0;
    bool cooling() const { return cooldown > 0; }
    void arm() { cooldown = 1; }
    void clear() { cooldown = 0; }
    // called once per step at close: the vetoed step arms, a clean step clears (the engine passes veto_fired
    // from its own step_cut_veto decision)
    void step_done(bool veto_fired) {
        cooldown = veto_fired ? 1 : 0;
    }
};

// The stage-1 veto decision for one verify row (pure): row index j (1-based: out[0] is the step's own token,
// out[j] is proposal j-1). Returns true = cut out (the row is a cascade proposal whose token is outside the
// subset and the veto is armed). The cooldown never blocks a cut: the guard lives at PROPOSE time (the hooks),
// not at cut time - a token that reached verify was proposed legitimately.
inline bool cascade_row_vetoed(int32_t veto_mode, int32_t mode, bool cascade, int32_t d, int32_t chain_k,
                               int32_t j, int32_t tok, const subset_membership & subset) {
    if (veto_mode != veto_subset || !subset.ready()) {
        return false; // off: the veto decides nothing (census may still count the free-accept slice)
    }
    return cascade_proposal_is_cascade(mode, cascade, d, chain_k, j - 1) && !subset.contains(tok);
}

// The free-accept witness (J18): a COMMITTED cascade row outside the subset - the host-decidable slice of F1,
// counted whether or not the veto is armed (off: "how much free-accept is live"; on: what the veto let stand,
// which is zero for the subset slice by construction).
inline bool cascade_row_free_accepted(int32_t mode, bool cascade, int32_t d, int32_t chain_k, int32_t j,
                                      int32_t tok, const subset_membership & subset) {
    if (!subset.ready()) {
        return false;
    }
    return cascade_proposal_is_cascade(mode, cascade, d, chain_k, j - 1) && !subset.contains(tok);
}

} // namespace fn::runtime
