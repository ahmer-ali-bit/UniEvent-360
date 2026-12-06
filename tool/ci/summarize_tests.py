"""Turn `flutter test --reporter json` into readable check annotations.

CI cannot download the raw job log, so every failing test is published as an
annotation: title = the test name, message = the interesting lines of what the
test printed (Flutter prints the widget exception instead of returning it).
"""

import json
import sys

# Lines worth showing to a human / an agent reading the annotation.
WANTED = (
    "Expected:",
    "Actual:",
    "Which:",
    "was thrown",
    "Bad state",
    "No element",
    "overflowed",
    "Failed assertion",
    "The following",
    "relevant error-causing widget",
    "Null check operator",
    "type '",
    "Unhandled exception",
    "[E]",
)

SKIP = (
    "Warning: At least one test in this suite creates an HttpClient",
    "★★★",
    "EXCEPTION CAUGHT BY",
    "════",
    "────",
)


def interesting(text: str) -> list[str]:
    out = []
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith(SKIP):
            continue
        if any(k in line for k in WANTED):
            out.append(line)
    return out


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
                printed[current].append(ev.get("message", ""))
            elif t == "error":
                tid = ev.get("testID")
                key = tid if tid is not None else (current if current is not None else -1)
                name = names.get(key, "unknown test")
                error = " ".join((ev.get("error") or "").split())
                lines: list[str] = []
                for chunk in printed.get(key, []):
                    lines.extend(interesting(chunk))
                detail = " | ".join(list(dict.fromkeys(lines))[:8])
                failures.append((name, f"{error} {detail}".strip()[:1200]))

    print(f"passed={ok} failed={len(failures)}")
    if not failures:
        return 0
    # GitHub keeps only ~10 annotations per step, so publish ONE annotation
    # that carries every failure: title = count, body = "name :: detail" lines.
    # Workflow commands are capped at 4096 chars each, so pack the failures
    # into a few short annotations instead of one giant one.
    cap = 900 if len(failures) <= 4 else 150
    lines = list(dict.fromkeys(f"- {name} :: {err[:cap]}" for name, err in failures))
    chunks: list[list[str]] = [[]]
    for line in lines:
        if sum(len(x) for x in chunks[-1]) + len(line) > 3400:
            chunks.append([])
        chunks[-1].append(line)
    for i, chunk in enumerate(chunks[:10]):
        title = f"{len(failures)} test failures ({i + 1}/{len(chunks)})"
            print(f"::error title={title}::" + " | ".join(chunk))
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
