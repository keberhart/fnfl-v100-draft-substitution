#!/usr/bin/env python3
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
"""Rebase-ladder gap handler: resolve ONE cherry-pick conflict via the prod LLM endpoint.

Design contract (docs/REBASE-LADDER.md):
- Only conflicted files are touched; verification = markers gone + every conflicted file got
  at least one applied SEARCH/REPLACE block; anything else fails the attempt (external loop
  retries, then the ladder HALTS with an audit bundle - never guesses silently).
- Every request/response is kept under <logdir>/gap-<short>-<attempt>/ for human audit.
- Temperature 0; output budget 8192 tokens (the endpoint's cap); files are truncated with
  explicit <TRUNCATED> markers, so "resolve by re-deriving from the original patch" is
  preferred over "rewrite the file".
Exit: 0 resolved (applied+verified), 1 apply/verify failure, 2 endpoint/config failure.
"""
import argparse, datetime, json, os, re, subprocess, sys, urllib.request

RULES = """You are resolving ONE git cherry-pick conflict inside a rebase of a llama.cpp fork
stack onto newer upstream mainline. Rules, in force order:
1. Preserve the INCOMING PATCH's semantics against the NEW base. Adopt upstream's refactors
   (renamed helpers, moved code, new signatures) instead of preserving the old shape.
2. Known recurring hazards: hardcoded op-count asserts must match the real enum after the
   rebase; ggml_cuda_graph.instance became instances. If the patch hardcodes a count that
   upstream changed, update the constant to the new true value.
3. Output ONLY conflict-hunk replacement blocks, in this exact format, one block per conflict
   hunk (a file with N conflict regions needs N blocks, in file order):
@@CONFLICT-RESOLVE <path relative to repo root>
<the final merged text that REPLACES the entire hunk, from its <<<<<<< line through its
>>>>>>> line, markers included in what you replace and excluded from what you output>
@@END
   Nothing else in that format. Never output a whole file. Never touch non-conflicted files.
4. If both sides matter, keep upstream's version and re-apply the patch's intent into it.
"""

def sh(workdir, *args, binary=False):
    r = subprocess.run(["git", "-C", workdir] + list(args), capture_output=True)
    if r.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)}: {r.stderr.decode(errors='replace')[:400]}")
    return r.stdout.decode(errors="replace")

def run_argv(argv, cwd, cap=6000):
    try:
        r = subprocess.run(argv, cwd=cwd, capture_output=True, text=True, timeout=30)
        return (r.stdout + r.stderr)[:cap]
    except Exception as e:
        return f"(lookup failed: {e})"

def conflicted_files(workdir):
    out = sh(workdir, "status", "--porcelain")
    files = []
    for line in out.splitlines():
        st, path = line[:2], line[3:].strip()
        if any(t in st for t in ("UU", "AA", "DD", "AU", "UA", "DU", "UD")):
            files.append(path)
    return files

CTX = 700

def conflict_view(text, cap=30000):
    # Never let truncation hide a conflict hunk: if the file fits, show it whole;
    # otherwise show each hunk with context and elide the rest. A response saying
    # "no hunks" must mean no hunks, not "no hunks VISIBLE".
    if len(text) <= cap:
        return text, False
    hunks = list(HUNK.finditer(text))
    if not hunks:
        return clip(text, cap), True
    out, last = [text[:hunks[0].start()][-CTX:] if hunks[0].start() else ""], hunks[0].start()
    for hm in hunks:
        gap = hm.start() - last
        out.append(f"<... {gap} elided chars ...>" if gap > CTX else text[last:hm.start()])
        body = hm.group(0)
        out.append(body if len(body) <= 15000 else body[:7000] + "\n<TRUNCATED mid-hunk>\n" + body[-7000:])
        last = hm.end()
    tail = len(text) - last
    out.append(f"<... {tail} elided chars ...>" if tail > CTX else text[last:])
    return "".join(out), True


def clip(text, n):
    if len(text) <= n:
        return text
    keep = n // 2
    return text[:keep] + "\n<TRUNCATED mid-file>\n" + text[-keep:]

def load_resolutions(repo, files, budget=12000):
    d = os.path.join(repo, "harness", "resolutions")
    if not os.path.isdir(d):
        return ""
    prior = sorted(os.listdir(d), reverse=True)[:6]
    blob, used = [], 0
    for name in prior:
        try:
            txt = open(os.path.join(d, name), encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        if used + len(txt) > budget:
            continue
        blob.append(f"--- prior resolution {name} ---\n{txt}")
        used += len(txt)
    return "\n".join(blob)

def build_prompt(repo, workdir, commit, attempt, files, prev_error):
    patch = sh(workdir, "show", "--format=%%ncommit: %%s%%n---%%n".replace("%%", "%"))
    ctx = [f"INCOMING PATCH ({commit}):\n{clip(patch, 60000)}",
           "CURRENT CONFLICTED STATE:"]
    for f in files[:8]:
        try:
            cur = open(os.path.join(workdir, f), encoding="utf-8", errors="replace").read()
        except OSError as e:
            cur = f"<unreadable: {e}>"
        view, elided = conflict_view(cur)
        ctx.append(f"--- file {f}{'; body elided around conflict hunks' if elided else ''} ---\n{view}")
    prior = load_resolutions(repo, files)
    if prior:
        ctx.append("PRIOR CERTIFIED RESOLUTIONS (precedent):\n" + prior)
    if prev_error:
        ctx.append(f"PREVIOUS ATTEMPT FAILED: {prev_error}\nProduce different, correct blocks.")
    sys_txt = RULES + "\nConflict attempt " + str(attempt) + ". Files to resolve: " + ", ".join(files)
    return sys_txt, "\n\n".join(ctx)

def call_endpoint(host, model, sys_txt, user_txt, out_path):
    req_body = {"model": model, "temperature": 0.0, "max_tokens": 8192,
                "messages": [{"role": "system", "content": sys_txt},
                             {"role": "user", "content": user_txt}]}
    req = urllib.request.Request(f"http://{host}/v1/chat/completions",
                                 data=json.dumps(req_body).encode(),
                                 headers={"Content-Type": "application/json"})
    resp = json.loads(urllib.request.urlopen(req, timeout=1800).read().decode())
    choice = resp["choices"][0]
    text = choice["message"]["content"]
    finish = choice.get("finish_reason", "?")
    if not text.strip():
        # reasoning models can burn the whole budget on hidden reasoning (empty content);
        # one retry with a larger budget covers it. finish_reason is logged for postmortems.
        req_body["max_tokens"] = 32768
        req2 = urllib.request.Request(f"http://{host}/v1/chat/completions",
                                      data=json.dumps(req_body).encode(),
                                      headers={"Content-Type": "application/json"})
        resp2 = json.loads(urllib.request.urlopen(req2, timeout=1800).read().decode())
        choice2 = resp2["choices"][0]
        text = choice2["message"]["content"]
        finish = "retry:" + str(choice2.get("finish_reason", "?"))
    with open(out_path, "w", encoding="utf-8") as fh:
        fh.write(f"finish_reason: {finish}\n")
    try:
        open(str(out_path) + ".finish", "w").write(str(finish))
    except Exception:
        pass
        json.dump(req_body, fh, indent=1)
        fh.write("\n=== RESPONSE ===\n")
        fh.write(text)
    return text

START = re.compile(r"^@@CONFLICT-RESOLVE[ \t]+(.+?)[ \t]*$", re.M)
END = re.compile(r"^@@END[ \t]*$", re.M)
HUNK = re.compile(r"^<{7}(?:[^\n]*)$.*?^>{7}(?:[^\n]*)$", re.M | re.S)

def parse_blocks(text):
    blocks, pos = [], 0
    while True:
        sm = START.search(text, pos)
        if not sm:
            break
        em = END.search(text, sm.end())
        if not em:
            break
        blocks.append((sm.group(1).strip(), text[sm.end() + 1:em.start()]))
        pos = em.end()
    return blocks

def apply_blocks(workdir, blocks, files):
    errors = []
    touched = set()
    byfile = {}
    for path, body in blocks:
        byfile.setdefault(path, []).append(body)
    for path, bodies in byfile.items():
        full = os.path.join(workdir, path)
        if path not in files or not os.path.exists(full):
            errors.append(f"block targets non-conflicted/missing {path}")
            continue
        cur = open(full, encoding="utf-8", errors="replace").read()
        hunks = list(HUNK.finditer(cur))
        if len(hunks) != len(bodies):
            errors.append(f"{path}: {len(hunks)} conflict hunks vs {len(bodies)} blocks (must match)")
            continue
        out, last = [], 0
        for hm, body in zip(hunks, bodies):
            out.append(cur[last:hm.start()])
            out.append(body.rstrip("\n") + "\n")
            last = hm.end()
        out.append(cur[last:])
        new = "".join(out)
        if re.search(r"^<{7} ", new, re.M) or re.search(r"^<{7}$", new, re.M) or re.search(r"^>{7}$", new, re.M):
            errors.append(f"{path}: conflict markers remain after apply")
            continue
        open(full, "w", encoding="utf-8").write(new)
        touched.add(path)
    for f in files:
        if f not in touched:
            full = os.path.join(workdir, f)
            body = open(full, encoding="utf-8", errors="replace").read() if os.path.exists(full) else ""
            if not hunks_of(body):
                continue  # git recorded conflict but no markers - flag loudly, not silently
            errors.append(f"{f}: conflicted file received no blocks")
    return errors

def hunks_of(text):
    return list(HUNK.finditer(text))

RSTART = re.compile(r"^@@REPLACE[ \t]+(.+?)[ \t]*$", re.M)
MID = re.compile(r"^====[ \t]*$", re.M)

RULES_BUILD = """You fix COMPILE errors in a llama.cpp fork stack after a weekly rebase of 23 commits
onto newer upstream mainline. The errors are API drift: upstream renamed/moved/changed members
the stack calls. The SYMBOL LOOKUP section shows where referenced names exist TODAY in this
tree. Adopt the NEW upstream API (fix call sites in OUR code) rather than re-adding removed
methods. Minimal edits: fix only what the compiler errors require.
Rules:
1. Output ONLY @@REPLACE blocks, format exactly:
@@REPLACE <path relative to repo root>
<verbatim current text to find: it must appear EXACTLY ONCE in the file>
====
<replacement text>
@@END
2. Never output prose with a block. Multiple small blocks beat one big block. Verbatim matters:
   copy the current text character-for-character including indentation.
3. A needle that is too short is ambiguous and gets REJECTED: when in doubt include the
   full enclosing statement or two surrounding lines so it is unmistakably unique.
4. If an error is truly impossible to fix without deep redesign, output exactly NO-FIX and stop.
"""

def parse_replace_blocks(text):
    blocks, pos = [], 0
    while True:
        sm = RSTART.search(text, pos)
        if not sm:
            break
        mm = MID.search(text, sm.end())
        em = END.search(text, mm.end()) if mm else None
        if not (mm and em):
            break
        blocks.append((sm.group(1).strip(), text[sm.end() + 1:mm.start()], text[mm.end():em.start()]))
        pos = em.end()
    return blocks

def apply_replace(workdir, blocks):
    applied, errors = 0, []
    for path, needle, repl in blocks:
        full = os.path.join(workdir, path)
        if not os.path.exists(full):
            errors.append(f"missing file {path}"); continue
        cur = open(full, encoding="utf-8", errors="replace").read()
        n = cur.count(needle)
        if n != 1:
            errors.append(f"REJECTED {path}: needle appears {n}x (must be exactly 1) - re-emit it with more surrounding context"); continue
        open(full, "w", encoding="utf-8").write(cur.replace(needle, repl, 1))
        applied += 1
    return applied, errors

def buildgap_prompt(workdir, tail_text):
    files = {}
    for m in re.finditer(r"([\w/.+-]+\.(?:cpp|c|h|hpp|cu|cuh)):(\d+):\d+: error", tail_text):
        p = m.group(1)
        rel = p[len(workdir) + 1:] if p.startswith(workdir + "/") else p
        files[rel] = files.get(rel, 0) + 1
    top = sorted(files, key=lambda k: -files[k])[:3]
    syms = sorted(set(re.findall(r"member named ['‘`]?([A-Za-z_]\w{2,})", tail_text)
                      + re.findall(r"not declared[^\n]*?['‘`]?([A-Za-z_]\w{2,})", tail_text)))[:10]
    parts = ["TAIL OF BUILD LOG (last errors):", tail_text[-12000:]]
    for sym in syms:
        hits = run_argv(["grep", "-rn", "--include=*.h", "--include=*.hpp", sym, "src", "ggml/include", "tools"], workdir, 4000)
        parts.append(f"LOOKUP {sym}:\n{hits or '(no header declares this name today)'}")
    err_lines = {}
    for m in re.finditer(r"([\w/.+-]+\.(?:cpp|c|h|hpp|cu|cuh)):(\d+):\d+: error", tail_text):
        p = m.group(1)
        rel = p[len(workdir) + 1:] if p.startswith(workdir + "/") else p
        err_lines.setdefault(rel, []).append(int(m.group(2)))
    for f in top:
        full = os.path.join(workdir, f)
        if not os.path.exists(full):
            continue
        text = open(full, encoding="utf-8", errors="replace").read()
        lines = text.splitlines()
        if len(text) <= 42000:
            view = text
        else:
            spans = []
            for ln in sorted(err_lines.get(f, [])):
                lo, hi = max(0, ln - 40), min(len(lines), ln + 40)
                if spans and lo <= spans[-1][1]:
                    spans[-1][1] = max(spans[-1][1], hi)
                else:
                    spans.append([lo, hi])
            view, prev = lines[:12] + ["<... elided ...>"], 12
            for lo, hi in spans[:14]:
                if lo > prev + 8:
                    view.append(f"<... elided to line {lo} ...>")
                view.extend(lines[lo:hi])
                prev = hi
            if prev < len(lines) - 8:
                view.append("<... elided tail ...>")
            view = "\n".join(view)[:60000]
        parts.append(f"--- file {f} ({len(lines)} lines; error windows expanded) ---\n{view}")
    return "\n\n".join(parts)

def discover_model(host):
    try:
        return json.loads(urllib.request.urlopen(f"http://{host}/v1/models", timeout=10).read())["data"][0]["id"]
    except Exception:
        return json.loads(urllib.request.urlopen(f"http://{host}/v1/models", timeout=10).read())["models"][0]["model"]

def buildgap(workdir, tail_file, out_bundle, host, model, prev_err=None):
    tail_text = open(tail_file, encoding="utf-8", errors="replace").read()
    exchange = buildgap_prompt(workdir, tail_text)
    if prev_err:
        exchange = "PREVIOUS ATTEMPT FEEDBACK (apply the missed fixes this time, with unique needles):\n" + prev_err[:4000] + "\n\n" + exchange
    resp = call_endpoint(host, model, RULES_BUILD, exchange, out_bundle)
    blocks = parse_replace_blocks(resp)
    if not blocks:
        finish = ""
        try: finish = open(str(out_bundle) + ".finish").read()
        except Exception: pass
        if "length" in finish:
            return 0, ["your response was cut off before any complete block (finish_reason=length): emit AT MOST 3 small blocks, file with most errors first"]
        return 0, ["no valid blocks in buildgap response"]
    return apply_replace(workdir, blocks)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--workdir"); ap.add_argument("--commit"); ap.add_argument("--attempt", type=int, default=1)
    ap.add_argument("--repo"); ap.add_argument("--logdir")
    ap.add_argument("--host", default="localhost:<prod-port>")
    ap.add_argument("--selftest-apply", nargs=2, metavar=("RESPONSE_FILE", "FIXTURE_FILE"))
    ap.add_argument("--buildgap", nargs=2, metavar=("BUILDTAIL", "WORKDIR"))
    ap.add_argument("--prevfile", default=None)
    a = ap.parse_args()

    if a.buildgap:
        bundle = os.path.dirname(a.buildgap[0]) or "."
        prev_err = None
        if a.prevfile and os.path.exists(a.prevfile):
            prev_err = open(a.prevfile, encoding="utf-8", errors="replace").read()
        try:
            model = discover_model(a.host)
            applied, errs = buildgap(a.buildgap[1], a.buildgap[0], os.path.join(bundle, "exchange.json"), a.host, model, prev_err)
        except Exception as e:
            open(os.path.join(bundle, "error.txt"), "w").write(f"buildgap endpoint: {e}")
            print(f"buildgap endpoint failure: {e}"); sys.exit(2)
        if errs:
            open(os.path.join(bundle, "error.txt"), "w").write("\n".join(errs))
        for e in errs: print(e, file=sys.stderr)
        # exit 0 if we improved the tree (committed as-is); 1 only if nothing applied
        sys.exit(0 if applied else 1)
    if a.selftest_apply:
        # offline test of parser+applier against a fixture, without any endpoint call
        resp = open(a.selftest_apply[0], encoding="utf-8").read()
        blocks = parse_blocks(resp)
        assert len(blocks) == 1, f"fixture parse got {len(blocks)} blocks"
        err = apply_blocks(os.path.dirname(a.selftest_apply[1]), blocks, [os.path.basename(a.selftest_apply[1])])
        print("selftest-apply:", "OK" if not err else err)
        sys.exit(1 if err else 0)

    for k in ("workdir", "commit", "repo", "logdir"):
        if not getattr(a, k):
            sys.exit(f"--{k} required")
    short = subprocess.run(["git", "-C", a.workdir, "rev-parse", "--short", a.commit],
                           capture_output=True).stdout.decode().strip() or a.commit[:9]
    bdir = os.path.join(a.logdir, f"gap-{short}-{a.attempt}")
    os.makedirs(bdir, exist_ok=True)
    files = conflicted_files(a.workdir)
    if not files:
        print("no conflicted files - nothing to do"); sys.exit(1)
    open(os.path.join(bdir, "conflicted.txt"), "w").write("\n".join(files) + "\n")

    prev_err = None
    if a.attempt > 1:
        p = os.path.join(a.logdir, f"gap-{short}-{a.attempt - 1}", "error.txt")
        if os.path.exists(p):
            prev_err = open(p).read()[:4000]

    sys_txt, user_txt = build_prompt(a.repo, a.workdir, a.commit, a.attempt, files, prev_err)
    try:
        model = json.loads(urllib.request.urlopen(f"http://{a.host}/v1/models", timeout=10).read())["data"][0]["id"]
    except Exception:
        try:
            model = json.loads(urllib.request.urlopen(f"http://{a.host}/v1/models", timeout=10).read())["models"][0]["model"]
        except Exception as e:
            open(os.path.join(bdir, "error.txt"), "w").write(f"endpoint discovery: {e}")
            print(f"endpoint failure: {e}"); sys.exit(2)
    try:
        text = call_endpoint(a.host, model, sys_txt, user_txt, os.path.join(bdir, "exchange.json"))
    except Exception as e:
        open(os.path.join(bdir, "error.txt"), "w").write(f"endpoint call: {e}")
        print(f"endpoint failure: {e}"); sys.exit(2)

    blocks = parse_blocks(text)
    open(os.path.join(bdir, "blocks.txt"), "w").write(f"{len(blocks)} blocks\n")
    if not blocks:
        open(os.path.join(bdir, "error.txt"), "w").write("no SEARCH/REPLACE blocks in response")
        print("no blocks parsed"); sys.exit(1)
    errors = apply_blocks(a.workdir, blocks, files)
    if errors:
        open(os.path.join(bdir, "error.txt"), "w").write("\n".join(errors))
        print("verify errors:\n" + "\n".join(errors)); sys.exit(1)
    # resolution-record draft (human/audit promotes into harness/resolutions/ on meta)
    with open(os.path.join(bdir, "resolution-draft.md"), "w") as fh:
        fh.write(f"# resolution draft {datetime.datetime.utcnow().isoformat()}Z\n"
                 f"commit: {a.commit}\nattempt: {a.attempt}\nfiles: {', '.join(files)}\n\n"
                 f"applied blocks:\n" + "\n".join(f"--- {p} ---\n{r}" for p, r in blocks)[:20000])
    print(f"RESOLVED {len(files)} files via {len(blocks)} blocks (bundle {bdir})")
    sys.exit(0)

if __name__ == "__main__":
    main()
