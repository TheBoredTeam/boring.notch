#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from collections.abc import Iterator
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SAME_IN_ARABIC = Path(__file__).with_name("same_in_arabic.txt")
PLACEHOLDER = re.compile(r"%#@\w+@|%arg|%(?:\d+\$)?[-+ 0#]*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j)?[@a-zA-Z]|%%")


def units(node: object) -> Iterator[dict]:
    if isinstance(node, dict):
        if "stringUnit" in node:
            yield node["stringUnit"]
        for value in node.values():
            yield from units(value)


def has_words(text: str) -> bool:
    return any(character.isalpha() for character in PLACEHOLDER.sub("", text))


def problem(key: str, entry: dict, same_in_arabic: set[str]) -> str | None:
    if entry.get("extractionState") == "stale" or entry.get("shouldTranslate") is False:
        return None
    localizations = entry.get("localizations", {})
    english = {unit.get("value", "") for unit in units(localizations.get("en", {}))} or {key}
    if not any(has_words(text) for text in english) or english <= same_in_arabic:
        return None
    arabic = list(units(localizations.get("ar", {})))
    if not arabic or any(not unit.get("value", "").strip() for unit in arabic):
        return "missing"
    if any(unit["value"] in english and has_words(unit["value"]) for unit in arabic):
        return "still English"
    if any(unit.get("state") != "translated" for unit in arabic):
        return "not reviewed"
    return None


def check(catalog: Path, same_in_arabic: set[str]) -> list[tuple[str, str]]:
    strings = json.loads(catalog.read_text(encoding="utf-8"))["strings"]
    found = ((key, problem(key, entry, same_in_arabic)) for key, entry in sorted(strings.items()))
    return [(key, reason) for key, reason in found if reason]


def one_line(text: str) -> str:
    text = " ".join(text.split()).replace("|", "\\|")
    return text if len(text) <= 100 else text[:99] + "…"


def main() -> int:
    parser = argparse.ArgumentParser(description="List strings that still need Arabic.")
    parser.add_argument("catalogs", nargs="*", type=Path, help="defaults to every catalog in the app")
    parser.add_argument("--strict", action="store_true", help="fail when a string needs Arabic")
    args = parser.parse_args()

    catalogs = args.catalogs or sorted((ROOT / "boringNotch").rglob("*.xcstrings"))
    if not catalogs:
        print("error: no string catalogs found", file=sys.stderr)
        return 2
    names = {line for line in SAME_IN_ARABIC.read_text(encoding="utf-8").splitlines() if line}

    lines: list[str] = []
    total = 0
    for catalog in catalogs:
        problems = check(catalog, names)
        total += len(problems)
        if problems:
            lines += ["", f"### {catalog.name}", "", "| String | Arabic |", "|---|---|"]
            lines += [f"| {one_line(key)} | {reason} |" for key, reason in problems]
    report = "\n".join([f"## Strings that still need Arabic: {total}", *lines])
    print(report)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as file:
            file.write(report + "\n")
    return 1 if args.strict and total else 0


if __name__ == "__main__":
    raise SystemExit(main())
