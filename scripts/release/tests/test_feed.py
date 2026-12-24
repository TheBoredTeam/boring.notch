#!/usr/bin/env python3
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from feed import next_build, signature, version_from_tag  # noqa: E402

ROOT = Path(__file__).resolve().parents[3]
URL = "https://example.com/Sakina.dmg"


def item(version: str, build: str, extra: str = "", signed: str = 'sparkle:edSignature="abc"') -> str:
    return f"""<item>
        <sparkle:version>{build}</sparkle:version>
        <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
        {extra}
        <enclosure url="{URL}" length="42" {signed}/>
    </item>"""


class FeedTests(unittest.TestCase):
    def feed(self, *items: str) -> Path:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        path = Path(folder.name) / "appcast.xml"
        path.write_text(
            '<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">'
            f"<channel>{''.join(items)}</channel></rss>",
            encoding="utf-8",
        )
        return path

    def test_reads_the_version_from_a_release_tag(self) -> None:
        self.assertEqual(version_from_tag("v0.1.0"), "0.1.0")
        for tag in ("0.1.0", "v0.1", "v0.1.0-beta.1", "v01.0.0", "main", "v1.2.3\n"):
            with self.subTest(tag=tag), self.assertRaises(ValueError):
                version_from_tag(tag)

    def test_first_release_is_newer_than_the_hand_installed_build(self) -> None:
        floor = int((ROOT / ".github" / "build-number").read_text())
        self.assertGreater(floor, 271)
        self.assertEqual(next_build(ROOT / "updater" / "appcast.xml", floor, "0.1.0"), floor)

    def test_build_number_goes_past_every_published_build(self) -> None:
        feed = self.feed(item("0.1.0", "273"), item("0.2.0", "280"), item("0.1.1", "274"))
        self.assertEqual(next_build(feed, 273, "0.3.0"), 281)
        self.assertEqual(next_build(feed, 300, "0.3.0"), 300)

    def test_a_published_version_is_not_released_twice(self) -> None:
        with self.assertRaisesRegex(ValueError, "already in the feed"):
            next_build(self.feed(item("0.1.0", "273")), 273, "0.1.0")

    def test_a_damaged_feed_stops_the_release(self) -> None:
        with self.assertRaisesRegex(ValueError, "invalid build number"):
            next_build(self.feed(item("0.1.0", "beta")), 273, "0.2.0")

    def test_returns_the_signature_of_the_newest_update(self) -> None:
        feed = self.feed(item("0.1.0", "273"), item("0.2.0", "274", signed='sparkle:edSignature="new"'))
        self.assertEqual(signature(feed, "0.2.0", 274, URL, 42), "new")

    def test_rejects_a_feed_that_does_not_match_the_release(self) -> None:
        good = self.feed(item("0.2.0", "274"))
        beta = self.feed(item("0.2.0", "274", extra="<sparkle:channel>beta</sparkle:channel>"))
        unsigned = self.feed(item("0.2.0", "274", signed=""))
        cases = (
            (self.feed(), "0.2.0", 274, URL, 42, "empty"),
            (good, "0.2.0", 275, URL, 42, "build number"),
            (good, "0.3.0", 274, URL, 42, "version"),
            (good, "0.2.0", 274, URL + "x", 42, "download"),
            (good, "0.2.0", 274, URL, 43, "size"),
            (beta, "0.2.0", 274, URL, 42, "channel"),
            (unsigned, "0.2.0", 274, URL, 42, "not signed"),
        )
        for *arguments, message in cases:
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                signature(*arguments)


if __name__ == "__main__":
    unittest.main()
