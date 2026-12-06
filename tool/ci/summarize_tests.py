"""Parse `flutter test --reporter json` output and print readable failures.

Used by CI: every failing test becomes a check-run annotation so the failure
can be read through the GitHub API without downloading the raw log.
"""

import json
import sys

def main(path: str) -> int:
    names: dict[int, str] = {}
    suites: dict[int, str] = {}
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
            if t == "suite":
                suites[ev["suite"]["id"]] = ev["suite"].get("path", "")
            elif t == "testStart":
                test = ev["test"]
                names[test["id"]] = test.get("name", "")
            elif t == "testDone":
                if ev.get("result") == "success" and not ev.get("hidden"):
                    ok += 1
            elif t == "error":
                name = names.get(ev.get("testID"), "unknown test")
                err = (ev.get("error") or "").strip().splitlines()
                failures.append((name, err[0] if err else "error"))

    print(f"passed={ok} failed={len(failures)}")
    for name, err in failures:
        print(f"FAILED :: {name} :: {err[:300]}")
    for name, err in failures[:8]:
        msg = f"{name} :: {err}".replace("\n", " ").replace("::", ":")[:900]
        print(f"::error title=Test failed::{msg}")
    return 0 if not failures else 1

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
