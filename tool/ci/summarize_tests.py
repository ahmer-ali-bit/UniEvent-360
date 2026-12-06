"""Turn `flutter test --reporter json` into readable check annotations.

CI cannot download the raw job log, so every failing test is published as an
annotation (title = test name, message = the first lines of its error).
"""

import json
import sys

def main(path: str) -> int:
    names: dict[int, str] = {}
    failures: list[tuple[str, str]] = []
    ok = 0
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
                test = ev["test"]
                names[test["id"]] = test.get("name", "")
            elif t == "testDone":
                if ev.get("result") == "success" and not ev.get("hidden"):
                    ok += 1
            elif t == "error":
                name = names.get(ev.get("testID"), "unknown test")
                text = " ".join((ev.get("error") or "").split())
                failures.append((name, text[:900]))

    print(f"passed={ok} failed={len(failures)}")
    for name, err in failures:
        title = f"FAILED {name}"[:120].replace("::", ":")
        msg = err.replace("::", ":")
        print(f"::error title={title}::{msg}")
    return 0 if not failures else 1

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
