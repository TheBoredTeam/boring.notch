import copy
import hashlib
import json
import tempfile
import unittest
from pathlib import Path

import build_content as bc

REPO = Path(__file__).resolve().parents[2]
VERSES = 4
LENGTH = 40_000
GOOD = [[-1, 0, 900], [0, 1000, 4000], [1, 5000, 9000], [2, 9000, 15000], [3, 16000, 22000], [4, 23000, 39000]]


def with_entries(*entries):
    return [list(entry) for entry in entries]


class VerseRuleTests(unittest.TestCase):
    def test_a_good_timing_passes(self):
        self.assertIsNone(bc.timing_problem(GOOD, VERSES, LENGTH))

    def test_a_verse_repeated_right_after_itself_passes(self):
        entries = with_entries([1, 0, 1000], [2, 1000, 2000], [2, 2100, 3000], [3, 3000, 4000], [4, 4000, 5000])
        self.assertIsNone(bc.timing_problem(entries, VERSES, LENGTH))

    def test_a_missing_verse_fails(self):
        self.assertEqual(bc.timing_problem([e for e in GOOD if e[0] != 3], VERSES, LENGTH), ("jump", 2, 4))
        self.assertEqual(bc.timing_problem([e for e in GOOD if e[0] != 1], VERSES, LENGTH), ("start", 2))
        self.assertEqual(bc.timing_problem([e for e in GOOD if e[0] != 4], VERSES, LENGTH), ("end", 3, 4))
        self.assertEqual(bc.timing_problem([], VERSES, LENGTH), ("none",))

    def test_a_jump_back_fails(self):
        entries = with_entries(
            [1, 0, 1000], [2, 1000, 2000], [1, 2000, 3000], [2, 3000, 4000], [3, 4000, 5000], [4, 5000, 6000]
        )
        self.assertEqual(bc.timing_problem(entries, VERSES, LENGTH), ("jump", 2, 1))

    def test_an_overlap_or_an_entry_without_length_fails(self):
        overlap = copy.deepcopy(GOOD)
        overlap[3][1] = 8999
        self.assertEqual(bc.timing_problem(overlap, VERSES, LENGTH), ("overlap", 1, 2))
        empty = copy.deepcopy(GOOD)
        empty[2][2] = empty[2][1]
        self.assertEqual(bc.timing_problem(empty, VERSES, LENGTH), ("empty", 1))

    def test_an_end_more_than_a_second_after_the_length_fails(self):
        self.assertIsNone(bc.timing_problem(GOOD, VERSES, 38_000))
        self.assertEqual(bc.timing_problem(GOOD, VERSES, 37_999), ("long", 39_000, 37_999))


class BuildTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.inputs = Path(folder.name)
        self.counts = bc.verse_counts((REPO / bc.TEXT_PATH).read_text(encoding="utf-8"))
        self.recitation = {
            "id": 7,
            "code": "some-reciter/r1",
            "reciter": {"name": "A Reciter"},
            "riwayahs": [{"code": "hafs_an_asim"}],
            "coverage": {"complete": True},
            "audio": {"base": "https://example.org/a/", "files": {"original": "{surah:03d}.mp3"}},
        }
        self.radio = {
            "id": 70,
            "stream_url": "https://example.org/radio",
            "category": {"code": "reciters"},
            "recitation": {"code": "some-reciter/r1"},
            "riwayah": {"code": "hafs_an_asim"},
        }
        self.timing = {"release": bc.RELEASE, "recitation_id": 7, "surahs": {}}
        for surah, count in enumerate(self.counts, 1):
            self.timing["surahs"][str(surah)] = {
                "word_timings": {
                    "duration_ms": count * 1000,
                    "alignment": {"text_source": {"edition": "hafs"}},
                },
                "ayah_timings": {"ayahs": [[n, (n - 1) * 1000, n * 1000] for n in range(1, count + 1)]},
            }
        self.audio = {"some-reciter/r1": {"variable": [], "lengths": [count * 1000 for count in self.counts]}}
        self.stations = json.loads((REPO / "tools/quran/stations.json").read_text(encoding="utf-8"))

    def config(self):
        arabic = copy.deepcopy(self.recitation)
        arabic["reciter"]["name"] = "قارئ"
        files = {
            "recitations-en.json": {"data": [self.recitation]},
            "recitations-ar.json": {"data": [arabic]},
            "radios.json": {"data": [self.radio]},
            "timing-7.json": self.timing,
        }
        hashes = {}
        for name, value in files.items():
            data = json.dumps(value).encode()
            (self.inputs / name).write_bytes(data)
            hashes[name] = hashlib.sha256(data).hexdigest()
        reciter = {"id": "some-reciter/r1", "radio": 70, "sha256": hashes.pop("timing-7.json"),
                   "name": {"ar": "القارئ", "en": "The Reciter"}, "aliases": ["قارئ", "A Reciter", "Reciter"]}
        return {"answers": hashes, "reciters": [reciter]}

    def build(self, config=None):
        return bc.build(self.inputs, config or self.config(), self.stations, self.audio, REPO)

    def fails(self, message, config=None):
        with self.assertRaisesRegex(bc.ContentError, message):
            self.build(config)

    def test_a_wrong_hash_stops_the_build(self):
        config = self.config()
        config["reciters"][0]["sha256"] = "0" * 64
        self.fails("timing-7.json", config)
        config = self.config()
        config["answers"]["radios.json"] = "0" * 64
        self.fails("radios.json", config)

    def test_a_warsh_recitation_stops_the_build(self):
        self.recitation["riwayahs"] = [{"code": "warsh_an_nafi"}]
        self.fails("Hafs")

    def test_a_warsh_station_or_a_station_of_another_recitation_stops_the_build(self):
        self.radio["riwayah"] = {"code": "warsh_an_nafi"}
        self.fails("station 70")
        self.radio["riwayah"] = {"code": "hafs_an_asim"}
        self.radio["recitation"] = {"code": "some-reciter/r2"}
        self.fails("station 70")

    def test_an_address_without_https_stops_the_build(self):
        self.radio["stream_url"] = "http://example.org/radio"
        self.fails("https")

    def test_a_surah_without_a_length_stops_the_build(self):
        self.timing["surahs"]["50"]["word_timings"]["duration_ms"] = None
        self.fails("surah 50")

    def test_an_alias_of_two_reciters_stops_the_build(self):
        config = self.config()
        config["reciters"].append(config["reciters"][0])
        self.fails("alias", config)

    def test_aliases_that_differ_only_in_marks_and_letter_forms_are_the_same(self):
        for one, other in (
            ("أحمد", "احمد"), ("مصطفى", "مصطفي"), ("بليلة", "بليله"), ("إسراء", "اسرا"), ("مُحَمَّد", "محمد"),
            ("محـمد", "محمد"), ("عبد الله", "عبدالله"), ("Mu'aiqly", "Muaiqly"), ("Sālim", "salim"),
        ):
            self.assertEqual(bc.folded(one), bc.folded(other))
        self.assertNotEqual(bc.folded("الشريم"), bc.folded("الشريمي"))

    def test_the_name_comes_from_the_list_and_keeps_the_source_spelling_as_an_alias(self):
        files = self.build()
        reciter = json.loads(files[f"{bc.RESOURCES}/recitations.json"])[0]
        station = json.loads(files[f"{bc.RESOURCES}/stations.json"])[-1]
        self.assertEqual(reciter["name"], {"ar": "القارئ", "en": "The Reciter"})
        self.assertEqual(station["name"], reciter["name"])
        self.assertEqual(reciter["aliases"], ["القارئ", "The Reciter", "قارئ", "A Reciter", "Reciter"])

    def test_a_source_name_that_is_not_an_alias_stops_the_build(self):
        config = self.config()
        config["reciters"][0]["aliases"] = ["قارئ", "Reciter"]
        self.fails("A Reciter", config)

    def test_two_runs_give_identical_files(self):
        self.assertEqual(self.build(), self.build())

    def test_a_failing_surah_keeps_its_length_and_loses_its_verses(self):
        self.timing["surahs"]["67"]["ayah_timings"]["ayahs"][4][0] = 2
        files = self.build()
        reciter = json.loads(files[f"{bc.RESOURCES}/recitations.json"])[0]
        timing = json.loads(files[f"{bc.RESOURCES}/timing-some-reciter-r1.json"])
        self.assertEqual(reciter["withoutVerses"], [67])
        self.assertEqual(reciter["lengths"], [count * 1000 for count in self.counts])
        self.assertIsNone(timing[66])
        self.assertEqual(timing[67][0], [1, 0, 1000])
        self.assertIn("بعد الآية 4 تأتي الآية 2", files[bc.REVIEW_PATH])

    def test_a_surah_rejected_without_a_jump_back_stops_the_build(self):
        del self.timing["surahs"]["67"]["ayah_timings"]["ayahs"][3]
        self.fails("surah 67")

    def test_a_jump_back_after_another_problem_passes(self):
        entries = self.timing["surahs"]["67"]["ayah_timings"]["ayahs"]
        entries[4][0], entries[5][0] = 6, 5
        self.assertIn("بعد الآية 4 تأتي الآية 6", self.build()[bc.REVIEW_PATH])

    def test_a_variable_bitrate_and_another_length_lose_the_verses_with_their_own_reason(self):
        self.timing["surahs"]["67"]["ayah_timings"]["ayahs"][4][0] = 2
        audio = self.audio["some-reciter/r1"]
        audio["variable"] = [4, 67]
        audio["lengths"][3] = None
        audio["lengths"][32] += 362_000
        audio["lengths"][35] += 1000
        audio["lengths"][36] -= 1001
        files = self.build()
        reciter = json.loads(files[f"{bc.RESOURCES}/recitations.json"])[0]
        timing = json.loads(files[f"{bc.RESOURCES}/timing-some-reciter-r1.json"])
        page = files[bc.REVIEW_PATH]
        self.assertEqual(reciter["withoutVerses"], [4, 33, 37, 67])
        self.assertEqual(reciter["lengths"], [count * 1000 for count in self.counts])
        self.assertEqual([surah for surah, entries in enumerate(timing, 1) if entries is None], [4, 33, 37, 67])
        self.assertIn("4. النساء: معدل بت متغيّر", page)
        self.assertIn('33. الأحزاب: المشغّل يحسب طوله <span class="ltr">7:15</span>', page)
        self.assertIn("بعد الآية 4 تأتي الآية 2", page)
        for line in ("سابقة: 1", "متغيّر: 1", "مختلف: 2"):
            self.assertIn(f"{line}</li>", page)

    def test_a_reciter_with_only_variable_files_gets_one_line_and_keeps_the_station(self):
        self.audio["some-reciter/r1"]["variable"] = list(range(1, 115))
        files = self.build()
        self.assertIn("كل السور تعمل بلا آيات: معدل بت متغيّر", files[bc.REVIEW_PATH])
        self.assertIn("reciter-some-reciter", files[f"{bc.RESOURCES}/stations.json"])

    def test_a_reciter_without_facts_about_the_files_stops_the_build(self):
        self.audio["some-reciter/r1"]["lengths"].pop()
        self.fails("audio files")
        self.audio = {}
        self.fails("audio files")

    def test_stations_are_national_first_and_a_reciter_without_a_radio_has_none(self):
        config = self.config()
        path = f"{bc.RESOURCES}/stations.json"
        national = ["cairo", "jordan", "algeria", "sharjah", "qatar", "saudi-arabia", "kuwait"]
        self.assertEqual([s["id"] for s in json.loads(self.build(config)[path])], [*national, "reciter-some-reciter"])
        config["reciters"][0]["radio"] = None
        self.assertEqual([s["id"] for s in json.loads(self.build(config)[path])], national)


if __name__ == "__main__":
    unittest.main()
