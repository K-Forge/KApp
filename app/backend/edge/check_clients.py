#!/usr/bin/env python3
"""Compare the phones' routes in routes.json with what the Kotlin and Swift clients really call.

Fails when a client calls an operation that is not marked `phone`, when an operation marked `phone` is called by
neither client, and when a call is written in a way this script cannot read, so that a new style of call is noticed
instead of skipped.

    python3 app/backend/edge/check_clients.py
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
ROUTES = ROOT / "app/backend/edge/routes.json"
KOTLIN = ROOT / "app/frontend/mobile/kotlin/app/src/main"
SWIFT = ROOT / "app/frontend/mobile/swift/KApp"

METHODS = "get|post|put|patch|delete"
# Swift helpers that take only a path and always read.
SWIFT_READERS = ("conditionalRequest", "read")


def kotlin_calls(source: str, where: str):
    """Retrofit annotations: `@GET("api/...")`."""
    calls, problems = [], []
    for match in re.finditer(r"@(GET|POST|PUT|PATCH|DELETE|HTTP)\b(\s*\(\s*\"([^\"]*)\")?", source):
        method, literal = match.group(1), match.group(3)
        if method == "HTTP" or literal is None:
            problems.append(f"{where}: an @{method} whose path is not written as a text")
            continue
        calls.append((method, literal, where))
    if re.search(r"@Url\b|Request\.Builder\(\)[^\n]*\"/?(api|auth)/", source):
        problems.append(f"{where}: a request built by hand or with @Url")
    return calls, problems


def swift_literals(source: str):
    """Every text literal with its start, with each interpolation `\\(...)` replaced by `\\x00name\\x00`."""
    i, n = 0, len(source)
    while i < n:
        if source.startswith("//", i):
            end = source.find("\n", i)
            i = n if end < 0 else end
            continue
        if source[i] != '"':
            i += 1
            continue
        start, i, text = i, i + 1, ""
        while i < n and source[i] not in '"\n':
            if source.startswith("\\(", i):
                depth, j = 1, i + 2
                while j < n and depth:
                    depth += {"(": 1, ")": -1}.get(source[j], 0)
                    j += 1
                text += "\0" + source[i + 2:j - 1] + "\0"
                i = j
            elif source[i] == "\\":
                i += 2
            else:
                text += source[i]
                i += 1
        i += 1
        yield start, text


def swift_calls(source: str, where: str):
    calls, problems = [], []
    constants = dict(re.findall(r"static\s+let\s+(\w+)\s*=\s*\"((?:api|auth)/[^\"]*)\"", source))
    for start, text in swift_literals(source):
        for name, value in constants.items():
            text = text.replace(f"\0Self.{name}\0", value)
        path = re.sub(r"\0[^\0]*\0", "{}", text).lstrip("/")
        if not re.match(r"(api|auth)/", path):
            continue
        before = source[max(0, start - 120):start]
        if re.search(r"static\s+let\s+\w+\s*=\s*$", before):
            continue
        method = re.search(rf"\.({METHODS})\s*,\s*$", before)
        if method:
            calls.append((method.group(1).upper(), path, where))
        elif re.search(rf"\b({'|'.join(SWIFT_READERS)})\(\s*$", before):
            calls.append(("GET", path, where))
        else:
            line = source.count("\n", 0, start) + 1
            problems.append(f"{where}:{line}: a path whose method cannot be told")
    return calls, problems


def segments(path: str):
    path = path.split("?")[0].strip("/")
    return [("{}" if part.startswith("{") else part) for part in path.split("/")]


def compare(phone, calls):
    """`phone` is a list of "METHOD /path"; `calls` of (method, path, where)."""
    routes = [(key, key.split(" ", 1)[0], segments(key.split(" ", 1)[1])) for key in phone]
    used, problems = set(), []
    for method, path, where in calls:
        asked = segments(path)
        matches = [(key, parts) for key, verb, parts in routes
                   if verb == method and len(parts) == len(asked)
                   and all(p == "{}" or p == a for p, a in zip(parts, asked))]
        if not matches:
            problems.append(f"{where}: calls {method} /{'/'.join(asked)}, which is not marked phone")
            continue
        # The route written with the most literal segments is the one the call means.
        used.add(min(matches, key=lambda m: m[1].count("{}"))[0])
    problems += [f"routes.json: {key} is marked phone and no client calls it" for key in phone if key not in used]
    return problems


def main() -> int:
    operations = json.loads(ROUTES.read_text(encoding="utf-8"))["operations"]
    phone = [key for key, entry in operations.items() if entry["access"] == "phone"]
    calls, problems = [], []
    for folder, pattern, read in ((KOTLIN, "*.kt", kotlin_calls), (SWIFT, "*.swift", swift_calls)):
        found = 0
        for file in sorted(folder.rglob(pattern)):
            new, bad = read(file.read_text(encoding="utf-8"), str(file.relative_to(ROOT)))
            calls += new
            problems += bad
            found += len(new)
        if not found:
            problems.append(f"{folder.relative_to(ROOT)}: no call found, so nothing was compared")
    problems += compare(phone, calls)
    for problem in problems:
        print(problem)
    print(f"{len(calls)} calls of the clients, {len(phone)} routes open to the phones, {len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
