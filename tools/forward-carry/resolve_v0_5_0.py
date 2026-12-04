#!/usr/bin/env python3
"""Resolve the v0.5.0 forward-carry conflicts in a carried worktree (pass --worktree).

Run it on a checkout whose HEAD is the auto-carried tree (carry.py --apply), and every conflict
block is replaced by the merged text below. Each conflict block (diff3 style: <<<<<<< v0.5.0 /
||||||| v0.4.0 / ======= prod / >>>>>>>)
is replaced, in file order, by the merged text in MERGED[file]. The merge rule is stated per
file in docs/methodology/FORWARD-CARRY-V0.5.0.md; in short: keep upstream's structure wherever
it changed a data layout or an API (owner-partitioned checkpoint book, std::vector checkpoint
bookkeeping, the thinking-budget parameters and accounting), and keep our lineage's features
wherever they are additive (census out-params, cascade/subst/chain hooks, state blob API,
adaptive controllers).
"""
import argparse
import os
import re

ap = argparse.ArgumentParser()
ap.add_argument("--worktree", required=True, help="checkout of the carried tree (the branch off the target tag)")
WT = None

BLOCK = re.compile(
    r"<<<<<<< v0\.5\.0\n(.*?)\|\|\|\|\|\|\| v0\.4\.0\n(.*?)=======\n(.*?)>>>>>>> prod\n",
    re.S,
)

MERGED = {
    "fn/fnfl.h": [
        """    // GLFL16 thinking budget: the slot's last step's reasoning-token accounting (upstream v0.5.0)
    int32_t think_add[5] = {};
    uint32_t think_forced = 0;
    // IFR1 R3: the reasoning tokens tokens[i] added past the budget to finish a UTF-8 character
    int32_t think_extra[5] = {};
    // this fork line's step census (J11-M draft telemetry, J14 chain census, J17 band gate)
    int32_t d = 0;
    int32_t a = 0;
    int32_t chain = 0;
    int32_t chain_committed = 0;
    int32_t chain_gated = 0;
""",
    ],
    "fn/model/state.cpp": [
        # keep our lineage's host placement (PF1 host only in single-card mode) and add VIS1B;
        # upstream un-gated PF1 - a VRAM budget change we have not measured, so we do not silently take it
        """bool host_class(const std::string & name, bool single, bool kv_host) {
    return name == "vision staging (VIS1)" || name == "vision host weights (VIS1B)" ||
           (single && name == "prefill checkpoints (PF1)") ||
""",
    ],
    "fn/runtime/prefill.h": [
        # take upstream's vector bookkeeping (their init sizes it), keep our adopted-blob rows beside it
        """    std::vector<int32_t> ck_gdn_steps_;        // ME11: each checkpoint's live GDN records (the selector's k)
    // P1: the blob's index rows per adopted entry (applied by the begin that restores it; save clears)
    std::vector<int64_t> adopted_index_;
""",
    ],
    "fn/runtime/runtime.h": [
        """// eog: the end-of-generation IDs; think (GLFL16 thinking budget, null: none): the proposals cut by think_cut;
// cascade_token (J10-T5b, -1 off): a lookup row appended after the MTP chain while a row is free; subst (J10-C,
// null off): a hook allowed to replace the chain's last draft slot after the draft filled the chain; chain
// (J14, null off): the mode-3 hook that builds the whole draft prefix host-side, paying no MTP draft pass
bool step(target & t, int32_t budget, int32_t d_max, const std::vector<int32_t> & eog, step_info & s, std::string & err,
          const after_draft_fn * after_draft = nullptr, int32_t cascade_token = -1,
          const draft_subst_fn * subst = nullptr, const chain_propose_fn * chain = nullptr,
          const fn::think::tracker * think = nullptr);
// GLFL16 thinking budget. draft_level: the draft caught up to N when a generate round left it behind (a step of the
// budget's boundary or its forced close; the next draft step drafts from N). think_cut: s.d cut so the verify round
// emits no position the budget forces (fn::think::tracker::cap; 0: no proposal left). step_rest: the step after
// step_propose and think_cut: a generate round when no proposal is left (the drafted cells unused, rewritten by the
// next catch-up), else the verify round of the s.d proposals and step_close
bool draft_level(target & t, std::string & err);
void think_cut(const fn::think::tracker & think, step_info & s);
bool step_rest(target & t, int32_t budget, const std::vector<int32_t> & eog, std::chrono::steady_clock::time_point t0,
               step_info & s, std::string & err);
""",
    ],
    "fn/glue/fnfl_glue.cpp": [
        """// GLFL16 thinking budget: the slot's last step's accounting (the split's leader engine records its steps too)
static void think_of(const fnfl_engine * engine, int32_t slot, fnfl_step_result & result) {
    if (slot >= 0 && slot < engine->rt.n_slots()) {
        engine->rt.think_step(slot, result.think_add, result.think_forced, result.think_extra);
    }
}

uint32_t fnfl_think_utf8_entry(int32_t token, const char * bytes, size_t n) {
    return fn::think::utf8_entry(token, bytes, n);
}

// this fork line: the state blob for the server's prompt cache; the split pipe (TTTS1) does not carry
// blobs, and a refused slot says why in err (fnfl.h's contract)
int64_t fnfl_state_bytes(fnfl_engine * engine, int32_t slot, std::string & err) {
    if (engine == nullptr || slot < 0 || slot >= engine->rt.n_slots()) {
        err = "state bytes: no such slot";
        return -1;
    }
    if (engine->split != nullptr) {
        err = "state blob: the split pipe (TTTS1) does not carry blobs";
        return -1;
    }
    return engine->rt.prefill_driver().state_bytes(engine->rt.test_target(slot), err);
}

fnfl_status fnfl_state_dump(fnfl_engine * engine, int32_t slot, void * dst, int64_t bytes, std::string & err) {
    if (engine == nullptr || slot < 0 || slot >= engine->rt.n_slots() || dst == nullptr || bytes < 1) {
        err = "state dump: no such slot or buffer";
        return FNFL_BAD_REQUEST;
    }
    if (engine->split != nullptr) {
        err = "state blob: the split pipe (TTTS1) does not carry blobs";
        return FNFL_NOT_BUILT;
    }
    return engine->rt.prefill_driver().state_dump(engine->rt.test_target(slot),
                                                  static_cast<uint8_t *>(dst), bytes, err)
               ? FNFL_OK
               : FNFL_ERROR;
}

fnfl_status fnfl_state_adopt(fnfl_engine * engine, int32_t slot, const void * src, int64_t bytes,
                             const int32_t * pfx, int64_t n_pfx, std::string & err) {
    if (engine == nullptr || slot < 0 || slot >= engine->rt.n_slots() || src == nullptr || bytes < 1 ||
        pfx == nullptr || n_pfx < 1) {
        err = "state adopt: no such slot, blob or prefix";
        return FNFL_BAD_REQUEST;
    }
    if (engine->split != nullptr) {
        err = "state blob: the split pipe (TTTS1) does not carry blobs";
        return FNFL_NOT_BUILT;
    }
    // the engine (not the prefiller) takes the call: adopting is also telling the slot what depth it
    // now holds, and that lives with the slot (engine::state_adopt)
    const fnfl_status st =
        to_status(engine->rt.state_adopt(slot, src, bytes, std::vector<int32_t>(pfx, pfx + n_pfx)));
    if (st != FNFL_OK) {
        err = engine->rt.error();
    }
    return st;
}
""",
        """        think_of(engine, slot, result);  // GLFL16 (upstream)
        result.d = out.d;                // J11-M (0 on the split: group_end's wire record carries no draft stats yet)
        result.a = out.a;
""",
        """    const fnfl_status st = to_status(engine->rt.step(slot, result.tokens, result.n_tokens, result.end, &result.d,
                                                     &result.a, &result.chain, &result.chain_committed,
                                                     &result.chain_gated));
    think_of(engine, slot, result);
    return st;
""",
    ],
    "fn/runtime/prefill.cpp": [
        # upstream's owner-partitioned book header: keep their structure (each owner has its own
        # reserved entries), which subsumes our J11 owner-first eviction
        """    if (!owned(owner)) {
        return -1;
    }
    const int32_t lo = owner * per_;
    int32_t at = -1, end = -1, empty = -1, oldest = lo;
    for (int32_t i = lo; i < lo + per_; ++i) {
        const pf_checkpoint & c = e_[size_t(i)];
        if (c.pos == pos) {
            at = i;
""",
        # keep upstream's age scan (their named checkpoint ref)
        """        if (c.age < e_[size_t(oldest)].age) {
            oldest = i;
""",
        # keep upstream's keep rule (exact hit, then the prompt-end checkpoint, then empty, then oldest)
        """    if (at >= 0) {
        return at;
    }
    if (pos % pf_span != 0 && end >= 0) {
        return end; // the keep rule: one prompt-end checkpoint, the newest
    }
    return empty >= 0 ? empty : oldest;
""",
        """bool prefiller::state_copy_out(target & t, uint8_t * q, int32_t c, std::string & err) {
""",
        """    const int32_t steps = fn::round::gdn_steps(gsel); // ME11: k live records travel with the copy
    {
""",
        """        uint8_t * q = ck_[size_t(slot)][size_t(c)];
""",
    ],
    "fn/runtime/runtime.cpp": [
        """          std::string & err, const after_draft_fn * after_draft, int32_t cascade_token, const draft_subst_fn * subst,
          const chain_propose_fn * chain, const fn::think::tracker * think) {
""",
        """    // J10-T5b (cascade): off unless --fnfl-cascade-ngram names an order and --fnfl-cascade-mode is not off.
    // append (mode 1): the candidate is worth a lookup only while the chain can still widen (budget beyond the MTP
    // depth) and the slot has a pending token; it joins after the MTP chain as a new row. substitute (mode 2): no
    // candidate is looked up here (its key needs the draft's own prefix): the step carries the slot's substitution
    // hook, run once the draft filled the chain (cascade_subst).
    slot_rt & x = s_[size_t(slot)];
    // J12 (arming fix): re-arm the slot's controllers when the engine's adaptive config drifted since the last bind
    // (the cascade rebind is the precedent, same rule); the controllers' lagging memory survives the rebind, only the
    // policy fields follow the config. Steady state: this compare fails and nothing happens.
    if (x.adapt_d.on != c_.adaptive_d || x.adapt_d.window != c_.adaptive_window ||
        x.adapt_d.cooldown != c_.adaptive_cooldown || x.adapt_d.margin != c_.adaptive_margin ||
        x.adapt_c.on != c_.cascade_adaptive || x.adapt_c.window != c_.adaptive_window ||
        x.adapt_c.cooldown != c_.adaptive_cooldown) {
        fnfl_arm_adaptive(x.adapt_d, x.adapt_c, c_.adaptive_d, c_.adaptive_window, c_.adaptive_cooldown,
                          c_.adaptive_margin, c_.cascade_adaptive);
    }
    // J12: the depth this step runs with (adaptive off: c_.spec_d exactly, unchanged behaviour)
    const int32_t spec_d = x.adapt_d.depth_or(c_.spec_d);
    int32_t cascade_token = -1;
    if (c_.cascade_ngram > 0 && c_.cascade_mode != 0) {
        if (x.casc.order != c_.cascade_ngram) {
            x.casc.order = c_.cascade_ngram;
            x.casc.cap   = c_.cascade_cap;
            x.casc.subst_min_order = c_.cascade_min_order;
            x.casc.subst_lead      = c_.cascade_lead;
            x.casc.reset();
            x.casc_cursor = 0;
        }
        cascade_sync(x);
        if (c_.cascade_mode == 1 && std::min(max_spec_d, b - 1) > std::min(spec_d, b - 1)) {
            const ledger & l = x.t->slot();
            if (l.pending >= 0 && !l.tok.empty()) {
                const int32_t k = std::min(c_.cascade_ngram, int32_t(l.tok.size()));
                cascade_token = x.casc.lookup(l.tok.data() + l.tok.size() - size_t(k), k);
            }
        }
    }
    draft_subst_fn subst;
    if (c_.cascade_ngram > 0 && c_.cascade_mode == 2) {
        subst = [this, &x](target & t, step_info & st) { cascade_subst(x, t, st); };
    }
    // J14 (chain mode 3): the chain hook, the mode 3 counterpart of subst. Mode doctrine: exactly one cascade
    // mode fires a step, so no step ever carries two modes. The hook self-arms: a dark state returns 0 and the step
    // runs today's path unchanged.
    chain_propose_fn chain;
    if (c_.cascade_ngram > 0 && c_.cascade_mode == 3) {
        chain = [this, &x, &s](target & t, int32_t cap, int32_t * links) {
            const int32_t k = cascade_chain_step(x, t, cap, links, &s.chain_gated); // J17: the gate refusal rides the record
            if (k >= 1) {
                s.cascade_order = x.chain.last_order;
                s.cascade_lead  = x.chain.last_lead;
            }
            return k;
        };
    }
    // GLFL16 (upstream): the slot's thinking tracker rides the step call alongside this fork line's cascade hooks
    const bool ran = runtime::step(*s_[size_t(slot)].t, b, spec_d, eog(slot), s, err_, nullptr, cascade_token,
                                   subst ? &subst : nullptr, chain ? &chain : nullptr, &x.think);
    const run_status st   = step_leave(slot, ran, s, out, n_out, end, d_out, a_out, chain_out, chain_committed_out,
                                       chain_gated_out);
""",
        """    x.think_forced = 0;                       // GLFL16 (upstream)
    for (int32_t j = 0; j < max_step_tokens; ++j) {
        x.think_add[j] = 0;
        x.think_extra[j] = 0;
    }
    // J11-M (draft telemetry): a step reports no drafts unless its record says otherwise
    if (d_out != nullptr) {
        *d_out = 0;
    }
    if (a_out != nullptr) {
        *a_out = 0;
    }
    // J14 (chain census): a step reports no chain unless its record says otherwise
    if (chain_out != nullptr) {
        *chain_out = 0;
    }
    if (chain_committed_out != nullptr) {
        *chain_committed_out = 0;
    }
    // J17 (band gate census): the step record carries the refusal (1: chain-eligible and gate-closed)
    if (chain_gated_out != nullptr) {
        *chain_gated_out = s.chain_gated;
    }
""",
        """    // GLFL16 thinking budget (upstream): the step's tokens counted (each emitted token once: a rejected proposal
    // never is); FBH1 A3: counted without a budget too, when the request names the reasoning sequences
    for (int32_t j = 0; j < s.n_out && x.think.tracks(); ++j) {
        if (x.think.forced() == s.out[j]) {
            x.think_forced |= 1u << uint32_t(j);
        }
        const int32_t e0 = x.think.extra_n();
        x.think_add[j] = x.think.observe(s.out[j]);
        x.think_extra[j] = x.think.extra_n() - e0;
    }
    // J11-M: the step's draft stats ride out (kind 2: the speculative step's d proposals, a accepted)
    if (s.kind == 2) {
        if (d_out != nullptr) {
            *d_out = s.d;
        }
        if (a_out != nullptr) {
            *a_out = s.a;
        }
    }
    // J10-T5b / J10-C: the cascade's per-request account. J14: a chain step (s.chain_k > 0, only possible with
    // cascade on and mode 3) rides its OWN account instead - it must not inflate the append census (modes 0/1/2
    // never set chain_k: off-invariance by construction). A committed chain link is fn/runtime/cascade_chain.h's
    // verify rule: links accepted only if verified.
    if (s.chain_k > 0) {
        ++x.chain_steps;
        if (s.chain_k <= cascade_chain_max) {
            ++x.chain_hist[s.chain_k];
        }
        x.chain_committed += cascade_chain_committed(s.chain_k, s.a, s.n_out);
        x.chain_avoided += s.chain_avoided; // the draft passes the skipped draft_step(d) would have paid
        if (chain_out != nullptr) {
            *chain_out = s.chain_k;
        }
        if (chain_committed_out != nullptr) {
            *chain_committed_out = cascade_chain_committed(s.chain_k, s.a, s.n_out);
        }
    } else if (s.cascade) {
        if (c_.cascade_mode == 2) {
            ++x.casc_sub;
            if (s.a >= s.d && (!s.cut || s.n_out > s.d)) {
                ++x.casc_sub_hit;
            }
        } else {
            ++x.casc_widened;
            if (s.a >= s.d) {
                ++x.casc_hit;
            }
        }
    }
    // J12: the slot's controllers ride on the closed step's d/a ledger (off: observe returns 0 without touching state)
    if (s.kind == 2 && c_.adaptive_d) {
        x.adapt_d.observe(c_.spec_d, s.d, s.a, s.wall_s * 1e3);
    }
    if (s.kind == 2 && c_.cascade_adaptive) {
        const bool committed = s.cascade && s.a >= s.d && (!s.cut || s.n_out > s.d);
        x.adapt_c.observe(c_.cascade_min_order, s.cascade, committed);
    }
""",
        """        slot_rt & x = s_[size_t(slots[k])];
        // J10-C (substitute): the joint-off fallback gets the hook too (same reason as the joint lane)
        draft_subst_fn subst;
        if (c_.cascade_ngram > 0 && c_.cascade_mode == 2) {
            subst = [this, k, slots](target & t, step_info & st) { cascade_subst(s_[size_t(slots[k])], t, st); };
        }
        // J14 (chain mode 3): the alone lanes get the chain hook too (a chain-mode slot lands here when the frame has
        // no joint path); k >= 1 replaces the draft, k == 0 drafts alone as before
        chain_propose_fn chain;
        if (c_.cascade_ngram > 0 && c_.cascade_mode == 3) {
            chain = [this, k, slots, &s](target & t, int32_t cap, int32_t * links) {
                const int32_t kk = cascade_chain_step(s_[size_t(slots[k])], t, cap, links, &s.chain_gated);
                if (kk >= 1) {
                    s.cascade_order = s_[size_t(slots[k])].chain.last_order;
                    s.cascade_lead  = s_[size_t(slots[k])].chain.last_lead;
                }
                return kk;
            };
        }
        const int32_t dk = x.adapt_d.depth_or(c_.spec_d);  // J12 (off: c_.spec_d)
        const bool ran = runtime::step(*x.t, b[k], dk, eog(slots[k]), s, err_, nullptr, -1, subst ? &subst : nullptr,
                                       chain ? &chain : nullptr, &x.think);
""",
    ],
}


def main():
    global WT
    WT = os.path.abspath(ap.parse_args().worktree)
    for path, texts in MERGED.items():
        full = os.path.join(WT, path)
        src = open(full, encoding="utf-8").read()
        n = len(BLOCK.findall(src))
        if n != len(texts):
            print(f"SKIP {path}: {n} conflict blocks vs {len(texts)} merged texts")
            continue
        it = iter(texts)
        out = BLOCK.sub(lambda m: next(it), src)
        open(full, "w", encoding="utf-8").write(out)
        left = out.count("<<<<<<<") + out.count(">>>>>>>") + out.count("|||||||")
        print(f"{path}: resolved {n} regions, markers left {left}")
    print("done")


if __name__ == "__main__":
    main()
