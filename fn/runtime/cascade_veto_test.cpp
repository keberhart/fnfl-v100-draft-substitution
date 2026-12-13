// J19 stage-1: CPU-only test for the veto core (fn/runtime/cascade_veto.h). Header-only, no GPU, no libs.
// Covers: off-invariance (mode off decides nothing); the subset rule per cascade mode (append d-1, substitute
// d-1, chain 0..k-1); non-cascade proposals NEVER vetoed (MTP rows untouched); the cooldown guard one-step
// shape; the free-accept witness counting; subset membership after build.

#include "fn/runtime/cascade_veto.h"

#include <cstdio>
#include <vector>

using fn::runtime::cascade_proposal_is_cascade;
using fn::runtime::cascade_row_free_accepted;
using fn::runtime::cascade_row_vetoed;
using fn::runtime::subset_membership;
using fn::runtime::veto_state;
using fn::runtime::veto_off;
using fn::runtime::veto_subset;

static int g_fail = 0;
static void expect(bool ok, const char * what) {
    if (!ok) {
        ++g_fail;
        std::fprintf(stderr, "FAIL: %s\n", what);
    }
}

int main() {
    subset_membership sm;
    expect(!sm.ready(), "empty subset: not ready (the veto cannot fire on an unbuilt book)");
    sm.build({10, 30, 20, 30, 5}); // unsorted + a duplicate
    expect(sm.ready() && sm.contains(5) && sm.contains(30) && !sm.contains(7),
           "build: sorts + dedups, binary_search correct");

    // mode doctrine: chain 3 links d=3: rows 1..3 (proposals 0..2); substitute: proposal d-1 only;
    // append: the appended row d-1 only; MTP proposals never cascade rows.
    expect(cascade_proposal_is_cascade(3, true, 3, 3, 0) && cascade_proposal_is_cascade(3, true, 3, 3, 2),
           "chain: all k links are cascade rows");
    expect(!cascade_proposal_is_cascade(3, true, 3, 2, 2),
           "chain: links beyond chain_k are not rows of this step");
    expect(cascade_proposal_is_cascade(2, true, 3, 0, 2) && !cascade_proposal_is_cascade(2, true, 3, 0, 1),
           "substitute: the replaced last slot only");
    expect(cascade_proposal_is_cascade(1, true, 3, 0, 2) && !cascade_proposal_is_cascade(1, true, 3, 0, 0),
           "append: the appended row only");
    expect(!cascade_proposal_is_cascade(3, false, 3, 3, 0),
           "no cascade flag: no cascade rows (the k==0 fallback step is all-MTP)");

    // the veto decision: armed subset mode
    const int32_t insub = 10, outsub = 77;
    expect(cascade_row_vetoed(veto_subset, 3, true, 3, 3, 3, outsub, sm),
           "chain row 3 outside the subset -> vetoed");
    expect(!cascade_row_vetoed(veto_subset, 3, true, 3, 3, 3, insub, sm),
           "chain row 3 inside the subset -> stands (subject to the kernel's own rejection)");
    expect(!cascade_row_vetoed(veto_off, 3, true, 3, 3, 3, outsub, sm),
           "off: the veto decides nothing (today's behavior, byte for byte)");
    expect(cascade_row_vetoed(veto_subset, 3, true, 3, 3, 1, outsub, sm),
           "chain row 1 (first link) outside the subset -> vetoed");
    expect(!cascade_row_vetoed(veto_subset, 3, true, 3, 3, 4, outsub, sm),
           "row 4 is the bonus (proposal 3 does not exist) -> NEVER vetoed");
    expect(!cascade_row_vetoed(veto_subset, 3, true, 3, 3, 0, outsub, sm),
           "row 0 is the step's own token -> never a proposal row");
    expect(!cascade_row_vetoed(veto_subset, 2, true, 3, 0, 1, outsub, sm),
           "substitute: an MTP row is never vetoed");
    expect(cascade_row_vetoed(veto_subset, 2, true, 3, 0, 3, outsub, sm),
           "substitute: the replaced slot outside the subset -> vetoed");

    // the witness counts the free-accept slice in BOTH veto states (off: the measurement; on: zero for this slice)
    expect(cascade_row_free_accepted(3, true, 3, 3, 2, outsub, sm),
           "witness: committed cascade row outside the subset counts as free-accept");
    expect(!cascade_row_free_accepted(3, true, 3, 3, 2, insub, sm),
           "witness: an in-subset cascade row is not host-decidable (stage-2 territory)");

    // the cooldown guard (C3): veto arms, a clean step clears, cooling blocks re-arming a chain in between
    veto_state vs;
    expect(!vs.cooling(), "init: not cooling");
    vs.step_done(true);
    expect(vs.cooling(), "a vetoed step arms the cooldown");
    vs.step_done(true);
    expect(vs.cooling(), "the guard holds while vetoes keep firing (the hooks must already be dark)");
    vs.step_done(false);
    expect(!vs.cooling(), "a step committed without veto clears it");

    if (g_fail == 0) {
        std::printf("cascade_veto_test: ALL PASS (J19 stage-1 core)\n");
        return 0;
    }
    std::printf("cascade_veto_test: %d FAILED\n", g_fail);
    return 1;
}
