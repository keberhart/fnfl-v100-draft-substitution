// fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
// In this fork line this file was authored or modified by an AI coding agent under human
// direction. Upstream authorship and the MIT license still cover everything not written
// here; measurements in results/ are single-box and self-reported. Not a warranty.
// fn/runtime/ppl.cpp
// FNFL PPL arm (SPEC-ple-q8-patch.md section 6): one model load, one token ledger, one forced teacher-forced
// pass over it (model-test run_pass's shape: B cycling 1..4, both cards' logits kept every round), FP64
// cross-entropy at every position (logsumexp over the full vocabulary, card 0's shard then card 1's),
// exp(-mean) = PPL. No sampler, no draft use, no generation: teacher forcing only, so the number measures
// the model and the token stream and nothing else -- the instrument that judges the PLE table swap and any
// later tensor promotion (the warabii engine cannot host the XXS asset, so FNFL-side PPL is the only path).
// Dry (zero weights): every logit equal, so PPL = the vocabulary size: the plumbing self-check.
//
// Run: fnfl-drive ppl IDS OUT [real|dry] [--model GGUF]
// Writes OUT/ppl.json and OUT/ppl.tsv (pos, next, top1, correct, logp); one summary line to stdout.

#include "fn/kernels/head/head.h"
#include "fn/model/model.h"
#include "fn/runtime/runtime.h"
#include "fn/runtime/target_cmds.h"

#include <cuda_runtime.h>

#include <cmath>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <future>
#include <memory>
#include <sstream>
#include <string>
#include <vector>

namespace {

namespace rt = fn::runtime;
namespace md = fn::model;

constexpr int32_t V  = fn::head::n_vocab;       // 248,320
constexpr int32_t VC = fn::head::n_vocab_card;  // 124,160 a card
constexpr int32_t R  = fn::round::max_rows;     // 5

bool cuda_ok(cudaError_t e, const char * what) {
    if (e != cudaSuccess) {
        fprintf(stderr, "ppl: %s: %s\n", what, cudaGetErrorString(e));
        return false;
    }
    return true;
}

// the IDs file (target_cmds.cpp read_ids's tolerant scan: every integer in the file, JSON or plain)
bool read_ids(const std::string & path, std::vector<int32_t> & out) {
    std::ifstream f(path);
    if (!f) {
        fprintf(stderr, "ppl: cannot read %s\n", path.c_str());
        return false;
    }
    std::stringstream ss;
    ss << f.rdbuf();
    const std::string s = ss.str();
    out.clear();
    long v = -1;
    for (const char ch : s) {
        if (ch >= '0' && ch <= '9') {
            v = (v < 0 ? 0 : v) * 10 + (ch - '0');
        } else {
            if (v >= 0) {
                out.push_back(static_cast<int32_t>(v));
            }
            v = -1;
        }
    }
    if (v >= 0) {
        out.push_back(static_cast<int32_t>(v));
    }
    return !out.empty();
}

struct pos_stat {
    double logp;   // log P(next | logits) at this position
    int32_t top1;  // the greedy token over the whole vocabulary (the lower ID on a tie)
};

// one row's stats: its logits at pinned[b * VC] (card 0) and pinned[R * VC + b * VC] (card 1);
// the row at position p predicts the ledger's token p + 1 (given here as next)
pos_stat row_stat(const float * pinned, int32_t b, int32_t next) {
    const float * l0 = pinned + size_t(b) * VC;
    const float * l1 = pinned + size_t(R) * VC + size_t(b) * VC;
    double m = -HUGE_VAL;
    for (int32_t i = 0; i < VC; ++i) {
        m = std::max(m, double(l0[i]));
    }
    for (int32_t i = 0; i < VC; ++i) {
        m = std::max(m, double(l1[i]));
    }
    double s = 0.0;
    for (int32_t i = 0; i < VC; ++i) {
        s += std::exp(double(l0[i]) - m);
    }
    for (int32_t i = 0; i < VC; ++i) {
        s += std::exp(double(l1[i]) - m);
    }
    const double logz = m + std::log(s);
    const double lt = double(next < VC ? l0[next] : l1[next - VC]);
    int32_t top = 0;
    double topv = -HUGE_VAL;
    for (int32_t i = 0; i < VC; ++i) {
        if (double(l0[i]) > topv) {
            topv = double(l0[i]);
            top = i;
        }
    }
    for (int32_t i = 0; i < VC; ++i) {
        if (double(l1[i]) > topv) {
            topv = double(l1[i]);
            top = VC + i;
        }
    }
    return {lt - logz, top};
}

}  // namespace

int fnfl_ppl(const fnfl_target_args & a) {
    const bool dry = a.mode == "dry";
    std::vector<int32_t> ids;
    if (!read_ids(a.ids, ids)) {
        return 2;
    }
    for (int32_t t : ids) {
        if (t < 0 || t >= V) {
            fprintf(stderr, "ppl: id %d outside the vocabulary\n", t);
            return 2;
        }
    }
    constexpr int32_t cells = 65536;  // rollback-test mu1's slots (joint-kl's)
    const int32_t n = std::min<int32_t>(int32_t(ids.size()), cells - 8);
    if (n < 2) {
        fprintf(stderr, "ppl: the IDs file is too short to score\n");
        return 2;
    }
    if (int32_t(ids.size()) > n) {
        fprintf(stderr, "ppl: %d of %zu IDs scored (a slot holds %d cells)\n", n, ids.size(), cells);
    }

    auto m = std::make_unique<md::model>();
    fnfl_target_args aa = a;
    aa.n_slots = 1;
    if (dry) {
        if (!fnfl_load_dry(aa, cells, *m)) {
            return 1;
        }
    } else if (!fnfl_load(aa, cells, *m, "ppl")) {
        return 1;
    }

    rt::draft_options dopt;
    if (!fnfl_draft_settings(a, false, "ppl", dopt)) {
        return 1;
    }
    rt::engine_config c;
    c.model_path = a.model_path;
    c.n_ctx_slot = cells;
    c.draft      = dopt;
    c.eog        = {248046};
    c.timeout_s  = 120.0;
    c.joint      = false;  // forced rounds on the target's own graphs; no joint machinery
    rt::engine e;
    std::string err;
    if (!e.init(std::move(m), c, err)) {
        fprintf(stderr, "ppl: engine: %s\n", err.c_str());
        return 1;
    }
    printf("ppl: %s\n", e.settings().c_str());

    rt::target & t = e.test_target(0);
    if (!t.reset(err)) {
        fprintf(stderr, "ppl: reset: %s\n", err.c_str());
        return 1;
    }
    t.set_prompt(std::vector<int32_t>(ids.begin(), ids.begin() + n));

    // two pinned double buffers (R rows, both cards' shards): the next round launches while the host
    // finishes the previous round's rows (the logits stay valid only to the next round's head, FC-HEAD2,
    // hence the copy first)
    float * pinned[2] = {nullptr, nullptr};
    if (!cuda_ok(cudaMallocHost(&pinned[0], size_t(R) * V * 4), "pinned 0") ||
        !cuda_ok(cudaMallocHost(&pinned[1], size_t(R) * V * 4), "pinned 1")) {
        return 1;
    }
    auto free_pin = [](float * p) { cudaFreeHost(p); };
    std::unique_ptr<float, decltype(free_pin)> p0(pinned[0], free_pin), p1(pinned[1], free_pin);

    std::vector<float> logp(size_t(n), 0.0f);
    std::vector<int32_t> top1(size_t(n), -1);
    struct infl {
        int32_t buf, pos;
        std::future<pos_stat> f;
    };
    std::vector<infl> pend;
    pend.reserve(2 * R);

    double sum_logp = 0.0;
    int64_t scored = 0, top1_hits = 0, rounds = 0, err_words = 0;
    const int32_t cycle[4] = {1, 2, 3, 4};  // model-test's pass: B cycles 1..4 (batch invariance banked)
    int32_t pos = 0, buf = 0;
    size_t ci = 0;
    while (pos < n) {
        const int32_t B = std::min(cycle[ci++ % 4], n - pos);
        rt::round_result r;
        if (!t.forced(B, r, err)) {
            fprintf(stderr, "ppl: round at position %d (B %d): %s\n", pos, B, err.c_str());
            return 1;
        }
        ++rounds;
        for (int32_t c2 = 0; c2 < 2; ++c2) {
            for (int32_t i = 0; i < fn::round::max_err; ++i) {
                err_words += r.err[c2][i] != 0u ? 1 : 0;
            }
        }
        // retire the in-flight rows reading the buffer about to be overwritten
        for (size_t i = 0; i < pend.size();) {
            if (pend[i].buf == buf) {
                const pos_stat s = pend[i].f.get();
                const int32_t p = pend[i].pos;
                logp[size_t(p)] = float(s.logp);
                top1[size_t(p)] = s.top1;
                sum_logp += s.logp;
                ++scored;
                top1_hits += s.top1 == ids[size_t(p) + 1] ? 1 : 0;
                pend.erase(pend.begin() + int64_t(i));
            } else {
                ++i;
            }
        }
        for (int32_t c2 = 0; c2 < 2; ++c2) {
            if (!cuda_ok(cudaSetDevice(t.card(c2).c.device), "device") ||
                !cuda_ok(cudaMemcpy(pinned[buf] + size_t(c2) * R * VC, t.card(c2).logits, size_t(B) * VC * 4,
                                    cudaMemcpyDeviceToHost),
                         "logits")) {
                return 1;
            }
        }
        for (int32_t b = 0; b < B && pos + b + 1 < n; ++b) {
            pend.push_back({buf, pos + b, std::async(std::launch::async, row_stat, pinned[buf], b,
                                                     ids[size_t(pos + b) + 1])});
        }
        buf ^= 1;
        pos += B;
    }
    for (auto & in : pend) {
        const pos_stat s = in.f.get();
        logp[size_t(in.pos)] = float(s.logp);
        top1[size_t(in.pos)] = s.top1;
        sum_logp += s.logp;
        ++scored;
        top1_hits += s.top1 == ids[size_t(in.pos) + 1] ? 1 : 0;
    }

    const double mean = scored ? sum_logp / double(scored) : 0.0;
    const double ppl = std::exp(-mean);
    printf("ppl: %lld rounds, %lld scored positions, mean logp %.9f, PPL %.6f, top1 matches %lld (%.2f%%)%s\n",
           static_cast<long long>(rounds), static_cast<long long>(scored), mean, ppl,
           static_cast<long long>(top1_hits), 100.0 * double(top1_hits) / double(std::max<int64_t>(scored, 1)),
           err_words ? "  ROUND ERROR WORDS" : "");

    if (!a.out_dir.empty()) {
        std::error_code ec;
        std::filesystem::create_directories(a.out_dir, ec);
        if (FILE * tf = fopen((a.out_dir + "/ppl.json").c_str(), "w")) {
            fprintf(tf, "{\"ids\":\"%s\",\"model\":\"%s\",\"dry\":%s,\"n_ids\":%zu,\"scored\":%lld,"
                        "\"rounds\":%lld,\"err_words\":%lld,\"mean_logp\":\"%.12g\",\"ppl\":\"%.12g\","
                        "\"top1_matches\":%lld}\n",
                    a.ids.c_str(), a.model_path.c_str(), dry ? "true" : "false", ids.size(),
                    static_cast<long long>(scored), static_cast<long long>(rounds),
                    static_cast<long long>(err_words), mean, ppl, static_cast<long long>(top1_hits));
            fclose(tf);
        }
        if (FILE * tf = fopen((a.out_dir + "/ppl.tsv").c_str(), "w")) {
            fprintf(tf, "pos\tnext\ttop1\tcorrect\tlogp\n");
            for (int32_t p = 0; p + 1 < n; ++p) {
                fprintf(tf, "%d\t%d\t%d\t%d\t%.9f\n", p, ids[size_t(p) + 1], top1[size_t(p)],
                        top1[size_t(p)] == ids[size_t(p) + 1] ? 1 : 0, logp[size_t(p)]);
            }
            fclose(tf);
        }
    }

    // one uniform metric line the harness grep (PPL = X +/- Y) finds on every arm
    if (dry) {
        const bool ok = scored > 0 && std::fabs(ppl - double(V)) <= 1e-3 * double(V);
        printf("ppl dry: PPL = %.6f +/- 0.000000 against the vocabulary %d -> %s\n", ppl, V,
               ok ? "PASS" : "FAIL");
        return ok ? 0 : 1;
    }
    printf("ppl: PPL = %.4f +/- 0.000000 (scored %lld rounds %lld err %lld)\n", ppl,
           static_cast<long long>(scored), static_cast<long long>(rounds),
           static_cast<long long>(err_words));
    return err_words == 0 ? 0 : 1;
}
