#!/usr/bin/env python3
"""Catches a private declaration nothing uses, before a commit goes to main.

This is not `flutter analyze`: the SDK is not on this machine. It is the one
shape that has been failing the real gate (`unused_element`), and it has no
false positives to speak of. Everything else the analyzer catches is still
found by CI, which is why a risky change is now pushed to a scratch branch
first and only fast-forwarded to main once analyze is green.
"""
import re
import sys
from pathlib import Path

DECL = re.compile(
    r"^\s{0,8}(?:static\s+|final\s+|const\s+|late\s+)*[\w<>?,\s\.\[\]]*?\b(_[A-Za-z]\w*)\s*(?:=|;|\()",
)
FUN = re.compile(r"^\s{0,8}(?:@\w+\s*)*(?:[\w<>?,\s]+\s+)?([A-Za-z]\w*)\s*\([^;]*\)\s*(?:async\s*)?\{\s*$")
IMPORT = re.compile(r"^import\s+'([^']+)'")


def camel(name: str) -> str:
    return "".join(part.capitalize() for part in re.split(r"[_\-.]+", name) if part)


def check(path: Path) -> list[str]:
    text = path.read_text()
    lines = text.splitlines()
    problems: list[str] = []

    # a private name declared and never used again
    for number, line in enumerate(lines, start=1):
        match = DECL.match(line)
        if not match:
            continue
        name = match.group(1)
        if name in {"_", "_semanticsHandle"}:
            continue
        uses = len(re.findall(rf"\b{re.escape(name)}\b", text))
        if uses <= 1:
            problems.append(f"{path}:{number}: '{name}' is declared and never used (unused_element)")

    return problems


def main() -> int:
    roots = [Path("lib")]
    found: list[str] = []
    for root in roots:
        for path in sorted(root.rglob("*.dart")):
            found.extend(check(path))
    for problem in found:
        print(problem)
    print(f"{len(found)} problem(s)")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
