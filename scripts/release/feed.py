#!/usr/bin/env python3
from __future__ import annotations

import argparse
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

SPARKLE = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
TAG_RE = re.compile(r"^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$")


def items(feed: Path) -> list[ET.Element]:
    channel = ET.parse(feed).getroot().find("channel")
    if channel is None:
        raise ValueError(f"{feed} is not an update feed")
    return channel.findall("item")


def build_of(item: ET.Element) -> int:
    value = item.findtext(f"{SPARKLE}version") or ""
    if not re.fullmatch(r"[1-9][0-9]*", value):
        raise ValueError(f"The feed has an invalid build number: {value!r}")
    return int(value)


def version_from_tag(tag: str) -> str:
    if not TAG_RE.fullmatch(tag):
        raise ValueError(f"Release tags look like v1.2.3, not {tag!r}")
    return tag[1:]


def next_build(feed: Path, floor: int, version: str) -> int:
    published = items(feed)
    if any(item.findtext(f"{SPARKLE}shortVersionString") == version for item in published):
        raise ValueError(f"Version {version} is already in the feed")
    return max([floor, *(build_of(item) + 1 for item in published)])


def choose(current: Path, new: Path, version: str) -> str:
    published = items(current)
    if any(item.findtext(f"{SPARKLE}shortVersionString") == version for item in published):
        return "current"
    newest_published = max((build_of(item) for item in published), default=0)
    if newest_published >= max((build_of(item) for item in items(new)), default=0):
        raise ValueError(f"The feed already offers a build as new as version {version}")
    return "new"


def signature(feed: Path, version: str, build: int, url: str, length: int) -> str:
    newest = max(items(feed), key=build_of, default=None)
    if newest is None:
        raise ValueError("The feed is empty")
    enclosure = newest.find("enclosure")
    if enclosure is None:
        raise ValueError("The newest update has no download")
    actual = {
        "build number": build_of(newest),
        "version": newest.findtext(f"{SPARKLE}shortVersionString"),
        "download": enclosure.get("url"),
        "size": enclosure.get("length"),
        "channel": newest.findtext(f"{SPARKLE}channel"),
    }
    expected = {
        "build number": build,
        "version": version,
        "download": url,
        "size": str(length),
        "channel": None,
    }
    for name, value in expected.items():
        if actual[name] != value:
            raise ValueError(f"The feed has {name} {actual[name]!r}, expected {value!r}")
    signed = enclosure.get(f"{SPARKLE}edSignature")
    if not signed:
        raise ValueError("The newest update is not signed")
    return signed


def main() -> int:
    parser = argparse.ArgumentParser(description="Read and check the Sakina update feed.")
    commands = parser.add_subparsers(dest="command", required=True)

    tag = commands.add_parser("version")
    tag.add_argument("tag")

    build = commands.add_parser("next-build")
    build.add_argument("feed", type=Path)
    build.add_argument("floor", type=int)
    build.add_argument("version")

    choice = commands.add_parser("choose")
    choice.add_argument("current", type=Path)
    choice.add_argument("new", type=Path)
    choice.add_argument("version")

    signed = commands.add_parser("signature")
    signed.add_argument("feed", type=Path)
    signed.add_argument("version")
    signed.add_argument("build", type=int)
    signed.add_argument("url")
    signed.add_argument("length", type=int)

    args = parser.parse_args()
    try:
        if args.command == "version":
            print(version_from_tag(args.tag))
        elif args.command == "next-build":
            print(next_build(args.feed, args.floor, args.version))
        elif args.command == "choose":
            print(choose(args.current, args.new, args.version))
        else:
            print(signature(args.feed, args.version, args.build, args.url, args.length))
    except (ValueError, ET.ParseError, OSError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
