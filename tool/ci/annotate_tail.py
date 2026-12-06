"""Publish the tail of a failing log as chunked `::error::` annotations.

Workflow commands are capped at 4096 characters, so the text is split into
small chunks; `|` joins the lines because real newlines are not allowed.
"""

import pathlib
import sys

LIMIT = 3800


def main(path: str) -> int:
    text = pathlib.Path(path).read_text(errors="replace")
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    for i in range(0, len(lines), 8):
        chunk = " | ".join(lines[i : i + 8])[:LIMIT].replace("::", ":")
        print(f"::error title=log tail {i // 8 + 1}::{chunk}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
