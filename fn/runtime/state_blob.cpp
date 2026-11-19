// P1 (lab-ctxcp): the state blob's wire format, host-only (see fn/runtime/state_blob.h).
#include "fn/runtime/state_blob.h"

#include <algorithm>
#include <cstring>

namespace fn::runtime {

const std::vector<const char *> & ctx_class_names() {
    // verbatim from fn/model/state.cpp's reservations, the order target::clear_slot's list walks
    // (minus "draft round (DR1)": rewind zeroes it deliberately, so it never travels); the draft
    // index classes travel with the KV (target::rewind keeps "the draft index with the KV")
    static const std::vector<const char *> names = {
        "target KV (K0)",
        "target index keys and summaries",
        "target index keys (ME6)",
        "draft index keys (ME6)",
        "draft KV (F16)",
        "GDN state",
        "convolution histories",
    };
    return names;
}

bool ctx_part_cell_linear(const std::string & name) {
    const auto suffix = [&](const char * s) {
        const size_t ls = std::strlen(s);
        return name.size() >= ls && name.compare(name.size() - ls, ls, s) == 0 &&
               (name.size() == ls || name[name.size() - ls - 1] == ' ');
    };
    // a bare "K" is not a row part's name in any reservation (they are "L<l> K"); requiring a
    // delimiter keeps the rule about names, not about letters
    const auto wname = [&](const char * s) {
        const size_t ls = std::strlen(s);
        return name.size() > ls && name[name.size() - ls - 1] == ' ' &&
               name.compare(name.size() - ls, ls, s) == 0;
    };
    return wname("K") || wname("V") || wname("keys") || wname("scales");
}

bool ctx_blob_plan(std::vector<ctx_blob_sec> & secs, int64_t & total,
                   const std::vector<const model::buffer_class *> & classes, int64_t cells, int64_t n,
                   int64_t state_bytes, std::string & err) {
    secs.clear();
    total = 0;
    if (cells < 1 || n < 1 || n > cells) {
        err = "state blob: n " + std::to_string(n) + " outside 1 .. cells " + std::to_string(cells);
        return false;
    }
    if (state_bytes < 0) {
        err = "state blob: negative state bytes";
        return false;
    }
    if (classes.size() != ctx_class_names().size()) {
        err = "state blob: " + std::to_string(classes.size()) + " classes for " +
              std::to_string(ctx_class_names().size()) + " names";
        return false;
    }
    int64_t off = 0; // from the blob's start; the table reserves ctx_blob_table_bytes(n_secs),
    // so the plan runs in two passes: sections first (to count), then offsets with the table sized.
    const auto emit = [&](int32_t cls, int32_t part, int32_t card, int64_t cap, int64_t bytes) {
        if (bytes < 0) {
            bytes = 0;
        }
        secs.push_back(ctx_blob_sec{cls, part, card, cap, bytes, -1});
    };
    // the state sections first: a checkpoint's bytes, a card (single-card engines dump card 0 twice
    // only when the model says so - the dump layer passes what the engine holds per card)
    const int32_t cards = state_bytes > 0 ? 2 : 0;
    for (int32_t c = 0; c < cards; ++c) {
        emit(ctx_cls_state, 0, c, state_bytes, state_bytes);
    }
    const auto & names = ctx_class_names();
    for (size_t i = 0; i < classes.size(); ++i) {
        const model::buffer_class * bc = classes[i];
        if (bc == nullptr) {
            continue; // class absent on this engine
        }
        const bool want_linear = names[i] && (std::strstr(names[i], "KV") || std::strstr(names[i], "keys"));
        (void) want_linear; // the per-part rule owns the decision; the class is only a hint
        for (size_t p = 0; p < bc->parts.size(); ++p) {
            for (int32_t c = 0; c < 2; ++c) {
                const int64_t cap = bc->parts[p].bytes[c];
                if (cap <= 0) {
                    continue;
                }
                int64_t bytes = cap;
                if (ctx_part_cell_linear(bc->parts[p].name)) {
                    if (cap % cells != 0) {
                        err = std::string("state blob: ") + names[i] + " / " + bc->parts[p].name + " card " + std::to_string(c) +
                              " (" + std::to_string(cap) + ") is not a whole number of rows over " +
                              std::to_string(cells) + " cells";
                        return false;
                    }
                    bytes = cap / cells * n;
                }
                if (bytes > 0) {
                    emit(int32_t(i), int32_t(p), c, cap, bytes);
                }
            }
        }
    }
    // offsets, with the table reserved ahead of the payload
    off = int64_t(ctx_blob_align(ctx_blob_table_bytes(int32_t(secs.size()))));
    for (auto & s : secs) {
        off = int64_t(ctx_blob_align(off));
        s.offset = off;
        off += s.bytes;
    }
    total = off;
    return true;
}

void ctx_blob_write(uint8_t * dst, const ctx_blob_head & head, const std::vector<ctx_blob_sec> & secs) {
    ctx_blob_head h = head;
    h.n_secs = int32_t(secs.size());
    std::memcpy(dst, &h, sizeof h);
    if (!secs.empty()) {
        std::memcpy(dst + sizeof(ctx_blob_head), secs.data(), sizeof(ctx_blob_sec) * secs.size());
    }
}

bool ctx_blob_read(const uint8_t * blob, int64_t total, ctx_blob_head & head, std::vector<ctx_blob_sec> & secs,
                   std::string & err) {
    std::memcpy(&head, blob, sizeof head);
    secs.clear();
    if (head.magic != ctx_blob_magic || head.version != ctx_blob_version) {
        err = "state blob: not a state blob (magic/version)";
        return false;
    }
    if (head.n_secs < 0 || total < ctx_blob_table_bytes(head.n_secs)) {
        err = "state blob: total under the header table";
        return false;
    }
    secs.resize(size_t(head.n_secs));
    if (head.n_secs > 0) {
        std::memcpy(secs.data(), blob + sizeof(ctx_blob_head), sizeof(ctx_blob_sec) * size_t(head.n_secs));
    }
    int64_t prev = ctx_blob_table_bytes(head.n_secs);
    for (const auto & s : secs) {
        if (s.bytes < 0 || s.offset < prev || (s.offset & (ctx_sec_align - 1)) != 0 || s.offset + s.bytes > total) {
            err = "state blob: section table is not monotone and inside the total";
            return false;
        }
        prev = s.offset + s.bytes;
    }
    for (size_t i = 1; i < secs.size(); ++i) {
        for (size_t j = 0; j < i; ++j) {
            if (secs[i].cls == secs[j].cls && secs[i].part == secs[j].part && secs[i].card == secs[j].card) {
                err = "state blob: duplicate (cls, part, card)";
                return false;
            }
        }
    }
    if (head.cells < 1 || head.n < 1 || head.n > head.cells) {
        err = "state blob: header n outside 1 .. cells";
        return false;
    }
    return true;
}

bool ctx_blob_adopt_check(const ctx_blob_head & head, const std::vector<ctx_blob_sec> & secs,
                          const std::vector<const model::buffer_class *> & classes, int64_t cells, ctx_kv_fmt fmt,
                          int64_t state_bytes, std::string & err) {
    if (ctx_kv_fmt(head.fmt) != fmt) {
        err = "state blob: format-bound (dump fmt " + std::to_string(head.fmt) + ", engine " +
              std::to_string(int32_t(fmt)) + ")";
        return false;
    }
    if (head.cells != cells) {
        err = "state blob: a slot's cells " + std::to_string(head.cells) + " into an engine of " +
              std::to_string(cells);
        return false;
    }
    if (head.state_bytes != state_bytes) {
        err = "state blob: a checkpoint's bytes " + std::to_string(head.state_bytes) + " into " +
              std::to_string(state_bytes);
        return false;
    }
    if (classes.size() != ctx_class_names().size()) {
        err = "state blob: class count";
        return false;
    }
    for (const auto & s : secs) {
        if (s.cls == ctx_cls_state) {
            if (s.bytes != s.cap || s.cap != state_bytes || s.card > 1) {
                err = "state blob: a state section is not the engine's checkpoint size";
                return false;
            }
            continue;
        }
        if (s.cls < 0 || size_t(s.cls) >= classes.size() || classes[size_t(s.cls)] == nullptr ||
            s.part < 0 || size_t(s.part) >= classes[size_t(s.cls)]->parts.size() || (s.card != 0 && s.card != 1)) {
            err = "state blob: section (cls, part, card) is not reserved here";
            return false;
        }
        const int64_t cap = classes[size_t(s.cls)]->parts[size_t(s.part)].bytes[s.card];
        if (cap != s.cap || s.bytes > s.cap) {
            err = std::string("state blob: ") + ctx_class_names()[size_t(s.cls)] + " capacity moved (" +
                  std::to_string(s.cap) + " into " + std::to_string(cap) + ")";
            return false;
        }
    }
    return true;
}

bool ctx_blob_self_test(std::string & report) {
    int32_t    failed = 0;
    const auto line   = [&](const char * name, bool ok, const std::string & detail = "") {
        report += std::string("state-blob-test: ") + name + ": " + (ok ? "PASS" : "FAIL") +
                  (detail.empty() ? "" : " (" + detail + ")") + "\n";
        failed += ok ? 0 : 1;
    };

    // the part classifier over the real part names of state.cpp
    {
        const bool ok = ctx_part_cell_linear("L10 K") && ctx_part_cell_linear("L10 V") &&
                        ctx_part_cell_linear("K scales") && ctx_part_cell_linear("V scales") &&
                        ctx_part_cell_linear("L7 keys") &&
                        !ctx_part_cell_linear("L7 summaries") && !ctx_part_cell_linear("L1 PLE") &&
                        !ctx_part_cell_linear("checkpoint 3") && !ctx_part_cell_linear("indexer k_proj copy") &&
                        !ctx_part_cell_linear("K") && !ctx_part_cell_linear("select depth") &&
                        !ctx_part_cell_linear("xK"); // "K" alone is a whole word only after a space
        line("cell-linear part names", ok);
    }

    // a small engine: 4 cells; a 256-byte-per-cell K (4 x 256), a non-linear summaries table (40),
    // an odd-celled part that must refuse the prefix rule (100 bytes over 4 cells is not whole)
    const auto mk = [](const char * name, int64_t b0, int64_t b1 = 0) {
        model::buffer_class bc;
        bc.name    = name;
        bc.parts.push_back(model::part{"L0 K", {b0, b1}});
        bc.parts.push_back(model::part{"L0 summaries", {40, 0}});
        return bc;
    };
    model::buffer_class odd;
    odd.name = "odd";
    odd.parts.push_back(model::part{"L0 V", 110, 0});

    std::vector<ctx_blob_sec> secs;
    int64_t                   total = 0, stb = 96;
    std::string               err;
    {
        std::vector<const model::buffer_class *> cls{nullptr, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr};
        const bool none      = ctx_blob_plan(secs, total, cls, 4, 1, 0, err) && secs.empty() && total >= 0;
        const bool full      = ctx_blob_plan(secs, total, cls, 4, 1, stb, err) && secs.size() == 2 &&
                       secs[0].cls == ctx_cls_state && secs[0].bytes == stb;
        line("state-only plan and empty plan", none && full, err);
    }
    {
        model::buffer_class kv = mk("target KV (K0)", 4 * 256);  // card 0
        std::vector<const model::buffer_class *> cls{&kv, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr};
        const bool pfx = ctx_blob_plan(secs, total, cls, 4, 3, stb, err);
        int64_t kbytes = -1, sumbytes = -1;
        for (const auto & s : secs) {
            if (s.cls == 0 && s.part == 0) {
                kbytes = s.bytes; // 3 of 4 cells of a 1024-byte part
            }
            if (s.cls == 0 && s.part == 1) {
                sumbytes = s.bytes; // the summaries table travels whole
            }
        }
        const bool ok = pfx && kbytes == 3 * 256 && sumbytes == 40 &&
                        total > ctx_blob_table_bytes(int32_t(secs.size()));
        // offsets: increasing, aligned, inside the total
        bool shape = true;
        int64_t prev = ctx_blob_table_bytes(int32_t(secs.size()));
        for (const auto & s : secs) {
            shape = shape && s.offset >= prev && (s.offset & 63) == 0 && s.offset + s.bytes <= 1 << 30;
            prev = s.offset + s.bytes;
        }
        line("prefix = cells-fraction, tables whole, offsets monotone", ok && shape && !err.empty() == false, err);

        // adopt round trip: write, read back, adopt-check against the same engine
        std::vector<uint8_t> blob(size_t(total + 8192), 0);
        ctx_blob_head        h;
        h.cells = 4;
        h.n     = 3;
        h.key   = 0xabcd;
        h.fmt   = int32_t(ctx_kv_fmt::resident_q8);
        h.state_bytes = stb;
        h.cur   = 2;
        h.gdn_steps   = 1;
        ctx_blob_write(blob.data(), h, secs);
        ctx_blob_head  h2;
        std::vector<ctx_blob_sec> s2;
        const bool rt = ctx_blob_read(blob.data(), total, h2, s2, err) && h2.n == 3 && h2.key == 0xabcd &&
                        s2.size() == secs.size() && std::memcmp(s2.data(), secs.data(), sizeof(ctx_blob_sec) * s2.size()) == 0;
        const bool ac = ctx_blob_adopt_check(h2, s2, cls, 4, ctx_kv_fmt::resident_q8, stb, err);
        const bool fmt_no = !ctx_blob_adopt_check(h2, s2, cls, 4, ctx_kv_fmt::resident_bf16, stb, err);
        const bool cap_no = !ctx_blob_adopt_check(h2, s2, cls, 6, ctx_kv_fmt::resident_q8, stb, err); // cells moved
        model::buffer_class kv6 = mk("target KV (K0)", 6 * 256);
        std::vector<const model::buffer_class *> cls6{&kv6, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr};
        const bool cap2 = !ctx_blob_adopt_check(h2, s2, cls6, 4, ctx_kv_fmt::resident_q8, stb, err); // part cap moved
        line("write/read round trip; adopt accepts; fmt/cells/cap refuse", rt && ac && fmt_no && cap_no && cap2,
             err);

        // refuse the non-whole prefix at plan time
        const bool odd_ok = !ctx_blob_plan(secs, total, std::vector<const model::buffer_class *>{
                                                           nullptr, nullptr, &odd, nullptr, nullptr, nullptr,
                                                           nullptr},
                                                       4, 3, 0, err); // odd "L0 V": 100 over 4 cells -> refuse
        line("a cell-linear part with rows over no whole bytes refuses", odd_ok, err);

        // n bounds
        const bool nb = !ctx_blob_plan(secs, total, cls, 4, 0, stb, err) &&
                        !ctx_blob_plan(secs, total, cls, 4, 5, stb, err);
        line("n outside 1 .. cells refuses", nb);
    }

    // header guards: bad magic, bad table
    {
        std::vector<uint8_t> b(4096, 0);
        ctx_blob_head        h;
        h.cells       = 4;
        h.n           = 2;
        h.state_bytes = 8;
        ctx_blob_sec   s[2] = {{ctx_cls_state, 0, 0, 8, 8, 320}, {ctx_cls_state, 0, 1, 8, 8, 64}}; // second before first
        ctx_blob_write(b.data(), h, {s[0], s[1]});
        ctx_blob_head h2;
        std::vector<ctx_blob_sec> s2;
        const bool bad_order = !ctx_blob_read(b.data(), 1024, h2, s2, err); // offsets not monotone
        b[0] ^= 0xff;
        const bool bad_magic = !ctx_blob_read(b.data(), 1024, h2, s2, err);
        line("table and magic guards bite", bad_order && bad_magic);
    }

    report += std::string("state-blob-test: ") + (failed ? "FAIL " : "PASS ") + std::to_string(failed) +
              " failure(s)\n";
    return failed == 0;
}

}  // namespace fn::runtime
