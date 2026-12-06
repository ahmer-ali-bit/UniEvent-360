"""Turn `flutter test --reporter json` into readable check annotations.

CI cannot download the raw job log, so every failing test is published as an
annotation: title = the test name, message = its error plus the first lines of
what the test printed (the widget exception is printed, not returned).
"""

import json
import sys

SKIP = (
    "Warning: At least one test in this suite creates an HttpClient",
    "★★★",
)

def useful(text: str) -> bool:
    return bool(text.strip()) and not text.lstrip().startswith(SKIP)

def main(path: str) -> int:
    names: dict[int, str] = {}
    printed: dict[int, list[str]] = {}
    failures: list[tuple[str, str]] = []
    ok = 0
    current: int | None = None

    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.strip()
            if not line.startswith("{"):
                continue
            try:
                ev = json.loads(line)
            except json.JSONDecodeError:
                continue
            t = ev.get("type")
            if t == "testStart":
                current = ev["test"]["id"]
                names[current] = ev["test"].get("name", "")
                printed.setdefault(current, [])
            elif t == "testDone":
                if ev.get("result") == "success" and not ev.get("hidden"):
                    ok += 1
            elif t == "print" and current is not None:
                printed.setdefault(current, []).append(ev.get("message", ""))
            elif t == "error":
                tid = ev.get("testID")
                name = names.get(tid if tid is not None else (current or -1), "unknown test")
                error = " ".join((ev.get("error") or "").split())
                body = [ln.strip() for ln in printed.get(tid, []) if useful(ln)]
                detail = " | ".join(body[:6])
                failures.append((name, f"{error} {detail}".strip()[:900]))

    print(f"passed={ok} failed={len(failures)}")
    for name, err in failures:
        title = f"FAILED {name}"[:110].replace("::", ":")
        print(f"::error title={title}::{err.replace('::', ':')}")
    return 0 if not failures else 1

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
