#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# REBASE-LADDER - deterministic weekly replay of the wave-M stack onto current mainline.
# The process is a pipeline: replay -> build -> checks -> trial branch + marker + wake.
# LLM intelligence is used ONLY at conflict gaps (gap_handler.py). CPU-only by
# construction: builds compile, never allocate GPU memory. Never touches prod lifecycle.
# Spec: docs/REBASE-LADDER.md. Where this script and the box disagree, the box wins.
set -euo pipefail

REPO=$HOME/v100/main
STACK=${STACK:-wave-m-base}
BASE=${BASE:-origin/master}
LADDER_ROOT=$HOME/v100/ladder
LOGROOT=$HOME/logs/ladder
TMUX_TARGET=${LADDER_TMUX:-}
GAP_ATTEMPTS=${LADDER_GAP_ATTEMPTS:-2}
MODE=${1:-}
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
WORK=$LADDER_ROOT/$STAMP
BUILD=$WORK/build
LOGDIR=$LOGROOT/$STAMP
GATE_BUILD=1
GATE_PUSH=1
GATE_SWEEP=0

shift 2>/dev/null || true
while [ $# -gt 0 ]; do
    case $1 in
        -t) TMUX_TARGET=$2; shift 2;;
        --no-build) GATE_BUILD=0; shift;;
        --no-push) GATE_PUSH=0; shift;;
        --sweep) GATE_SWEEP=1; shift;;
        --stack) STACK=$2; shift 2;;
        --base) BASE=$2; shift 2;;
        *) echo "unknown arg: $1"; exit 64;;
    esac
done

wake() {
    # Mechanical agent wake per PLAN 3-ADDENDUM 4b: inject one line into the target pane.
    local tgt=$TMUX_TARGET
    [ -n "$tgt" ] || return 0
    tmux send-keys -t "$tgt" -l "$1" 2>/dev/null && tmux send-keys -t "$tgt" Enter 2>/dev/null || true
}

marker() {
    # $1 filename word (done|stuck|fail)  $2 status text  $3 detail
    local kind=$1 status=$2 detail=$3 f
    f=$WORK/ladder-$kind-$STAMP.md
    {
        echo "# ladder-$kind $STAMP"
        echo "status: $status"
        echo "base: $(git -C "$REPO" rev-parse "$BASE")"
        echo "stack: $STACK tip $(git -C "$REPO" rev-parse "$STACK")"
        echo "trial workdir: $WORK"
        echo "log: $LOGDIR/run.log"
        echo "branch: $([ -e "$WORK/trial" ] && git -C "$WORK/trial" rev-parse --short HEAD 2>/dev/null || echo none)"
        echo "conflicts: ${CONFLICTS:-?} resolved-by-handler: ${HANDLED:-?}"
        echo ""
        echo "$detail"
    } > "$f"
    echo "MARKER: $f"
}

on_err() {
    local rc=$?
    mkdir -p "$WORK" 2>/dev/null || true
    marker fail "FAILED rc=$rc at step: ${STEP:-startup}" "see $LOGDIR/run.log tail"
    wake "LADDER-STUCK: $STAMP rc=$rc step=${STEP:-startup} marker=$WORK read log=$LOGDIR/run.log"
    exit "$rc"
}
trap on_err ERR

step() { STEP=$1; echo "############ $1 ($(date -u +%FT%TZ))"; }

case $MODE in
  selftest)
    rc=0
    bash -n "$0" && echo "OK bash -n"
    python3 -m py_compile "$REPO/harness/ladder/gap_handler.py" && echo "OK py_compile"
    [ -d "$REPO/harness/resolutions" ] && echo "OK resolutions dir"
    # synthetic gap_handler apply test (no LLM): S/R block must apply onto a fixture file
    tmp=$(mktemp -d)
    mkdir -p "$tmp/x"
    printf 'alpha\n<<<<<<< HEAD path=f\nbeta-fork\nbeta-head\n=======\nbeta-fork\nbeta-main\n>>>>>>> incoming-C\n' > "$tmp/x/f.txt"
    cat > "$tmp/x/prompt_out.txt" <<'EOF'
some prose ignored
@@CONFLICT-RESOLVE f.txt
beta-fork
beta-main
@@END
EOF
    # the applier inside gap_handler.py is exercised via --selftest-apply
    if python3 "$REPO/harness/ladder/gap_handler.py" --selftest-apply "$tmp/x/prompt_out.txt" "$tmp/x/f.txt"; then
        if [ ! -s "$tmp/x/f.txt" ] || grep -q '=======' "$tmp/x/f.txt"; then echo "FAIL fixture still has markers"; rc=1; else echo "OK gap_handler fixture"; fi
    else echo "FAIL gap_handler fixture apply"; rc=1; fi
    rm -rf "$tmp"
    # negative fixture: block count must equal hunk count (pins the flaw class: 2 hunks, 1 block)
    tmp2=$(mktemp -d); mkdir -p "$tmp2/y"
    printf 'x\n<<<<<<< HEAD y=f2\nleft1\n======\nright1\n>>>>>>> C1\nmiddle\n<<<<<<< HEAD y=f2\nleft2\n==== ====\nright2\n>>>>>>> C2\n' > "$tmp2/y/f2.txt"
    printf 'prose\n@@CONFLICT-RESOLVE f2.txt\nmerged1\n@@END\n' > "$tmp2/y/resp.txt"
    if python3 "$REPO/harness/ladder/gap_handler.py" --selftest-apply "$tmp2/y/resp.txt" "$tmp2/y/f2.txt" >/dev/null 2>&1; then
        echo "FAIL negative fixture was accepted"; rc=1
    else echo "OK negative fixture rejected (hunk/block mismatch)"; fi
    rm -rf "$tmp2"
    # concurrent-run lock test
    [ ! -d /tmp/v100-ladder.lock ] && echo "OK lock absent (no run in flight)"
    [ $rc -eq 0 ] && echo "SELFTEST PASS" || echo "SELFTEST FAIL"
    exit $rc;;
  plan)
    mkdir -p "$LOGDIR"
    git -C "$REPO" fetch -q origin
    mb=$(git -C "$REPO" merge-base "$BASE" "$STACK")
    n=$(git -C "$REPO" rev-list --count "$mb..$STACK")
    behind=$(git -C "$REPO" rev-list --count "$mb..$BASE")
    echo "plan: stack $STACK ($n commits) rebases onto $BASE ($(git -C "$REPO" rev-parse --short "$BASE")), base moved +$behind"
    echo "commits:"; git -C "$REPO" log --oneline "$mb..$STACK" | tac
    echo "(plan is read-only; run executes in $LADDER_ROOT/<stamp>)"
    exit 0;;
  run) ;;
  *) echo "usage: ladder.sh <plan|run|selftest> [-t session.pane] [--no-build] [--no-push] [--sweep] [--stack ref] [--base ref]"; exit 64;;
esac

# ---- run mode ----
[ -d /tmp/v100-ladder.lock ] && { echo "another ladder run in flight (/tmp/v100-ladder.lock); refusing"; exit 75; }
mkdir -p /tmp/v100-ladder.lock "$LOGDIR" "$WORK"
exec > >(tee -a "$LOGDIR/run.log") 2>&1
rmdir_hook() { rmdir /tmp/v100-ladder.lock 2>/dev/null || true; }
trap 'rmdir_hook' EXIT
trap 'on_err' ERR

cd "$REPO"
step "replay"
git fetch -q origin
base_sha=$(git rev-parse "$BASE")
mb=$(git merge-base "$BASE" "$STACK")
echo "base=$base_sha merge_base=$mb behind=$(git rev-list --count "$mb..$BASE")"
git worktree add --detach "$WORK/trial" "$BASE" >/dev/null 2>&1 || git worktree add --detach "$WORK/trial" "$base_sha"
git -C "$WORK/trial" switch -c "ladder-$STAMP" --detach 2>/dev/null || true
cd "$WORK/trial"

conflicts=0; handled=0; unresolved=0
    export CONFLICTS=0 HANDLED=0
for c in $(git -C "$REPO" rev-list --reverse "$mb..$STACK"); do
    short=$(git -C "$REPO" rev-parse --short "$c")
    subject=$(git -C "$REPO" log -1 --format=%s "$c")
    echo "PICK $short $subject"
    if git -c user.name=ladder -c user.email=ladder@lab cherry-pick -x "$c" >>"$LOGDIR/run.log" 2>&1; then
        continue
    fi
    # cherry-pick can fail empty ("nothing to commit") - that's a clean skip, not a conflict
    if git -C "$WORK/trial" status --porcelain | grep -q '^UU\|^AA\|^DD\|^AU\|^UA\|^DU\|^UD'; then
        conflicts=$((conflicts+1)); export CONFLICTS=$conflicts
        echo "CONFLICT $short"
        n=0
        while [ $n -lt "$GAP_ATTEMPTS" ]; do
            n=$((n+1))
            echo "GAPHANDLER $short attempt=$n"
            if python3 "$REPO/harness/ladder/gap_handler.py" \
                 --workdir "$WORK/trial" --commit "$c" --attempt "$n" \
                 --repo "$REPO" --logdir "$LOGDIR" >>"$LOGDIR/run.log" 2>&1; then
                git add -A && git -c user.name=ladder -c user.email=ladder@lab cherry-pick --continue --no-edit >>"$LOGDIR/run.log" 2>&1
                handled=$((handled+1)); export HANDLED=$handled; echo "GAPHANDLER OK $short attempt=$n"; break
            fi
            echo "GAPHANDLER FAILED attempt=$n"
        done
        if [ $handled -lt "$conflicts" ]; then
            unresolved=$((unresolved+1))
            git cherry-pick --abort 2>/dev/null || true
            marker stuck "HALTED: gap-handler exhausted on $short ($subject)" \
              "bundle: $LOGDIR/gap-$short-*/ read it, resolve manually or change the stack, then re-run. NOTHING pushed."
            wake "LADDER-STUCK: conflict $short unresolved marker=$WORK/ladder-stuck-$STAMP.md log=$LOGDIR/run.log"
            exit 2
        fi
    else
        # empty commit after rebase = already contained upstream: skip cleanly
        if git rev-parse HEAD >/dev/null 2>&1; then
            git -c user.name=ladder -c user.email=ladder@lab cherry-pick --skip >>"$LOGDIR/run.log" 2>&1
            echo "SKIP-EMPTY $short"
        else
            marker stuck "HALTED: cherry-pick $short failed non-conflict" "$(cat "$LOGDIR/run.log" | tail -20)"
            exit 2
        fi
    fi
done
echo "replay done: conflicts=$conflicts handled-by-gap-handler=$handled"

step "hazards"
# 10c catalogue: GG_OP_COUNT hardcodings vs the real enum count; cuda graph field rename class.
ops_count=$(awk '/GGML_OP_FIRST/{f=1} /GGML_OP_COUNT/{exit} f && /GGML_OP_[A-Z0-9_]+,/ {n++} END{print n}' ggml/include/ggml.h 2>/dev/null || echo "?")
asserts=$(grep -rn "GG_OP_COUNT\|GGML_OP_COUNT *[=!<>]" ggml/src ggml/include src 2>/dev/null | grep -v "include/ggml.h:" | head -5 || true)
echo "hazards (recorded, non-fatal; the build is the ultimate gate): enum op count now $ops_count; assert/expect sites:"; echo "${asserts:-  (none found)}"

if [ "$GATE_BUILD" = 1 ]; then
    step "build -j48 (CPU compile, prod untouched)"
    t0=$(date +%s)
    if ! cmake -S "$WORK/trial" -B "$BUILD" -DCMAKE_BUILD_TYPE=Release -DGGML_CUDA=ON \
         -DGGML_CUDA_ARCHITECTURES=70 -DLLAMA_BUILD_UI=OFF -DLLAMA_BUILD_TESTS=ON >>"$LOGDIR/run.log" 2>&1; then
        echo "cmake CONFIGURE failed" >> "$LOGDIR/build-tail.txt"; tail -40 "$LOGDIR/run.log" >> "$LOGDIR/build-tail.txt"
    else
        build_ok=0
        for gap_att in 1 2 3 4 5; do
            if cmake --build "$BUILD" -j48 --target llama-server llama-perplexity test-backend-ops >>"$LOGDIR/run.log" 2>&1; then
                build_ok=1; break
            fi
            echo "build attempt $gap_att failed" >> "$LOGDIR/run.log"
            if [ "$gap_att" = 5 ]; then
                tail -150 "$LOGDIR/run.log" > "$LOGDIR/build-tail.txt"
                marker stuck "BUILD FAILED on ladder-$STAMP after 2 build-gap attempts" \
                  "compiler tail: $LOGDIR/build-tail.txt; gap bundles: $LOGDIR/buildgap-*/exchange.json; a human/orchestrator adaptation is needed (the 80aab20fd class). NOTHING pushed."
                wake "LADDER-STUCK: build failed $STAMP marker=$WORK/ladder-stuck-$STAMP.md tail=$LOGDIR/build-tail.txt"
                exit 3
            fi
            mkdir -p "$LOGDIR/buildgap-$gap_att"
            tail -400 "$LOGDIR/run.log" > "$LOGDIR/buildgap-$gap_att/tail.txt"
            prev_gap=""
            [ -f "$LOGDIR/buildgap-$((gap_att - 1))/error.txt" ] && prev_gap="--prevfile $LOGDIR/buildgap-$((gap_att - 1))/error.txt"
            if python3 "$REPO/harness/ladder/gap_handler.py" --buildgap "$LOGDIR/buildgap-$gap_att/tail.txt" "$WORK/trial" $prev_gap >"$LOGDIR/buildgap-$gap_att/apply.out" 2>&1; then
                git -C "$WORK/trial" add -A
                git -C "$WORK/trial" commit -q -m "ladder: build-gap fix (attempt $gap_att, base $(git -C "$WORK/trial" rev-parse --short HEAD))"
                echo "buildgap attempt $gap_att applied; rebuilding" >> "$LOGDIR/run.log"
            else
                git -C "$WORK/trial" checkout -- . 2>/dev/null || true
                echo "buildgap attempt $gap_att invalid (reverted): $(head -3 "$LOGDIR/buildgap-$gap_att/apply.out" | tr "\n" " ")" >> "$LOGDIR/run.log"
            fi
        done
        [ "$build_ok" = 1 ] || { marker stuck "BUILD FAILED (internal)" "see run.log" ; exit 3 ; }
    fi
    echo "build rc=0 elapsed=$(( $(date +%s) - t0 ))s"
    "$BUILD/bin/llama-server" --version | head -2
    md5sum "$BUILD/bin/llama-server" "$BUILD/bin/llama-perplexity" | tee "$WORK/ladder-$STAMP.md5"
fi

if [ "$GATE_SWEEP" = 1 ] && [ -x "$BUILD/bin/test-backend-ops" ]; then
    cmake --build "$BUILD" --target test-backend-ops -j48 >>"$LOGDIR/run.log" 2>&1 || true
    step "test-backend-ops CPU sweep (CUDA hidden - hard guard while prod holds the cards)"
    if env CUDA_VISIBLE_DEVICES= "$BUILD/bin/test-backend-ops" -b CPU -j 40 --output csv \
            >"$LOGDIR/sweep.csv" 2>"$LOGDIR/sweep.log"; then
        awk -F',' 'NR>1{c[$(NF-1)]++} END{for(k in c) print k, c[k]}' "$LOGDIR/sweep.csv" | head -8
        echo "sweep rc=0 (csv: $LOGDIR/sweep.csv)"
    else
        rc=$?
        echo "sweep rc=$rc (log: $LOGDIR/sweep.log; csv: $LOGDIR/sweep.csv)"
        marker fail "test-backend-ops CPU sweep failed (rc=$rc)" \
          "check $LOGDIR/sweep.log tail and grep '^\[ FAIL' $LOGDIR/sweep.csv; nothing pushed. The weekly ritual must stop here - a candidate that fails ops parity does not ship."
        wake "LADDER-FAIL: $STAMP ops-sweep rc=$rc marker=$WORK/ladder-fail-$STAMP.md"
        exit 1
    fi
fi

if [ "$GATE_PUSH" = 1 ]; then
    step "push trial branch"
    git -C "$WORK/trial" push -q gitea "HEAD:refs/heads/ladder-trial-$STAMP"
    echo "pushed gitea ladder-trial-$STAMP"
fi

marker done "GREEN: $STACK replayed onto $(git rev-parse --short "$BASE")" \
  "trial gitea branch ladder-trial-$STAMP; build md5s in $WORK/ladder-$STAMP.md5; hazards noted above; operator/orchestrator merges by audit only - ladder never touches wave-m-base or meta."
wake "LADDER-DONE: $STAMP green base=$(git rev-parse --short "$BASE") conflicts=$conflicts/handled=$handled marker=$WORK/ladder-done-$STAMP.md - audit before merge"
echo "DONE $STAMP"
