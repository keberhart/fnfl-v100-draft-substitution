#!/usr/bin/env python3
# fnfl-lab machine-authorship notice (machine generated, see NOTICE and docs/methodology/AUTHORSHIP.md).
# In this fork line this file was authored or modified by an AI coding agent under human
# direction. Upstream authorship and the MIT license still cover everything not written
# here; measurements in results/ are single-box and self-reported. Not a warranty.
"""Credential-shape gate: block secrets before they ever reach a commit.

Trigger (fired 2026-11-28): a purged file in this repo carried a plaintext username/password in
telnet write() calls, and it had to be scrubbed out of git history afterwards. History scrubbing
is expensive; blocking the commit is free.

Scans the STAGED diff only (added lines), reports the offending line with the value REDACTED, and
exits non-zero on any hit. Skips .githooks/ so the gate's own patterns cannot self-trip.
"""
import re
import subprocess

PATTERNS = [
    # key = "value" style assignments with a quoted literal
    re.compile(r"(?i)\b(pass(word|wd)|passphrase|secret|api[_ -]?key|auth[_ -]?token"
               r"|access[_ -]?token|client[_ -]?secret|private[_ -]?key)"
               r"\b\s*[=:]\s*[\"']([^\"']{3,})[\"']"),
    # telnet/interactive credential stuffing: write("...") right after a Password: prompt
    re.compile(r"(?i)read_until\(\s*[\"']password"),
    # unquoted shell password passing
    re.compile(r"(?i)\bsshpass\s+(-p|--password)\s+\S{3,}"),
    # key material
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
]

# .githooks: gate self-trip. tools/ui/, vendor/: verbatim upstream snapshot
# content already public upstream; test fixtures there carry fake key shapes.
EXCLUDE_DIRS = (".githooks/", "tools/ui/", "vendor/")


def staged_added_lines():
    files = subprocess.run(["git", "diff", "--cached", "--name-only", "--diff-filter=ACM"],
                           capture_output=True, text=True).stdout.split()
    files = [f for f in files if not f.startswith(EXCLUDE_DIRS)]
    hits = []
    for f in files:
        diff = subprocess.run(["git", "diff", "--cached", "-U0", "--", f],
                              capture_output=True, text=True).stdout
        for line in diff.splitlines():
            if line.startswith("+") and not line.startswith("+++"):
                hits.append((f, line[1:]))
    return hits


def main():
    findings = 0
    for path, line in staged_added_lines():
        for pat in PATTERNS:
            m = pat.search(line)
            if m:
                findings += 1
                redacted = line.strip()
                if m.lastindex:
                    secret = m.group(m.lastindex)
                    redacted = redacted.replace(secret, f"[REDACTED len={len(secret)}]")
                print(f"  credential shape ({pat.pattern[:28]}...) in {path}: {redacted[:110]}")
                break
    if findings:
        print(f"cred_scan: {findings} credential-shaped line(s) in the staged diff.")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
