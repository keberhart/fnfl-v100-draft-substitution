#!/usr/bin/env bash
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
# pin_audit.sh — check that every library/binary pin in a window script equals the md5sum on disk NOW.
set -uo pipefail
for W in "$@"; do
  echo "===== $W"
  # collect pin specs: either "path:hash" inside WH_PINS or VAR=${VAR:-hash} blocks
  grep -oE '[$]HOME/[^ ]+:[0-9a-f]{32}' "$W" | while read -r spec; do
    f=${spec%:*}; h=${spec##*:}; f=${f//\$HOME/$HOME}
    d=$(md5sum "$f" 2>/dev/null | cut -d' ' -f1)
    printf '  %-62s pin=%s disk=%s %s\n' "${f/#$HOME\//}" "${h:0:12}" "${d:0:12}" "$([ "$h" = "$d" ] && echo OK || echo MISMATCH)"
  done
  # BIN[i]/MD5[i] pairs
  grep -oE 'BIN\[[0-9]+\]="[^"]+"|MD5\[[0-9]+\]="[0-9a-f]{32}"' "$W" | paste - - | while read -r bp mp; do
    f=${bp#*=\"}; f=${f%\"}; f=${f//\$HOME/$HOME}; h=${mp#*=\"}; h=${h%\"}
    d=$(md5sum "$f" 2>/dev/null | cut -d' ' -f1)
    printf '  %-62s pin=%s disk=%s %s\n' "${f/#$HOME\//}" "${h:0:12}" "${d:0:12}" "$([ "$h" = "$d" ] && echo OK || echo MISMATCH)"
  done
  # VAR=${VAR:-hash} pins, resolved by sourcing nothing: just compare to the file named on the neighbouring line
  grep -nE '^(SERVER|DRIVE|IMPL|LLAMA|COMMON|GGML|GGMLBASE)_MD5=' "$W" | while read -r raw; do
    line=${raw#*:}   # strip the grep "NN:" prefix, else the case below never matches
    var=${line%%=*}; h=$(printf '%s' "$line" | grep -oE '[0-9a-f]{32}')
    case "$var" in
      SERVER_MD5) f=$HOME/workspace/llms/forks/fnfl-ppl/build-pleq8/bin/llama-server;;
      DRIVE_MD5)  f=$HOME/workspace/llms/forks/fnfl-ppl/build-pleq8/bin/fnfl-drive;;
      IMPL_MD5)   f=$HOME/workspace/llms/forks/fnfl-ppl/build-pleq8/bin/libllama-server-impl.so;;
      LLAMA_MD5)  f=$HOME/workspace/llms/forks/fnfl-ppl/build-pleq8/bin/libllama.so.0.4.1;;
      COMMON_MD5) f=$HOME/workspace/llms/forks/fnfl-ppl/build-pleq8/bin/libllama-common.so.0.4.1;;
      GGML_MD5)   f=$HOME/workspace/llms/forks/fnfl-ppl/build-pleq8/bin/libggml.so.0.24.0;;
      GGMLBASE_MD5) f=$HOME/workspace/llms/forks/fnfl-ppl/build-pleq8/bin/libggml-base.so.0.24.0;;
      *) f="";;
    esac
    [ -z "$f" ] && continue
    d=$(md5sum "$f" 2>/dev/null | cut -d' ' -f1)
    printf '  %-62s pin=%s disk=%s %s\n' "${f/#$HOME\//}" "${h:0:12}" "${d:0:12}" "$([ "$h" = "$d" ] && echo OK || echo MISMATCH)"
  done
done
