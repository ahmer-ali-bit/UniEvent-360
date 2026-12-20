"""Turn a failing `flutter test` log into readable GitHub check annotations.

Usage: python3 tool/ci/annotate_failures.py <log>

The log is produced by the plain (expanded) reporter. For every failure the
first meaningful lines of the exception block are published as an annotation,
so the cause can be read through the GitHub API (logs themselves are not
reachable from every environment).
"""

import re
import sys

FAILED = re.compile(r"^\s*\d\d:\d\d \+\d+ (?:-\d+ )?: (.+?) \[E\]")
CAUGHT = "EXCEPTION CAUGHT"
MARKERS = (
    "Expected:",
    "Actual:",
    "Which:",
    "The following ",
    "Bad state:",
    "No element",
    "was thrown",
)

def main(path: str) -> int:
    try:
        lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    except OSError:
        return 0

    failures = []
    current = None
    block = []
    for line in lines:
        m = FAILED.match(line)
        if m:
            if current:
                failures.append((current, block))
            current, block = m.group(1).strip(), []
            continue
        if current is None:
            continue
        if len(block) < 400:
            block.append(line)

    if current:
        failures.append((current, block))

    print(f"failures={len(failures)}")
    for name, block in failures:
        keep = [ln.strip() for ln in block if any(mk in ln for mk in MARKERS)]
        detail = " | ".join(dict.fromkeys(keep))[:1100] or "no detail in the log"
        print(f"::error title=FAILED {name}::{detail}")
        print(f"FAILED {name}\n  {detail}\n")
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
