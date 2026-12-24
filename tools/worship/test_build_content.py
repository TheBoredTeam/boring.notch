import copy
import hashlib
import html
import json
import os
import re
import subprocess
import sys
import tempfile
import unicodedata
import unittest
from dataclasses import replace
from itertools import zip_longest
from pathlib import Path
from unittest import mock

import build_content as bc

REPO = Path(__file__).resolve().parents[2]
FIXTURE = REPO / "Packages/SakinaKit/Tests/SakinaKitTests/Fixtures/tanzil-passages.txt"
INPUTS = os.environ.get("WORSHIP_INPUTS")

THREE_SURAHS = (
    "بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ\r\n"
    "{قُلْ هُوَ اللَّهُ أَحَدٌ * اللَّهُ الصَّمَدُ * لَمْ يَلِدْ وَلَمْ يُولَدْ * وَلَمْ يَكُن لَّهُ كُفُوًا أَحَدٌ}\r\n\r\n"
    "بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ\r\n"
    "{قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ * مِن شَرِّ مَا خَلَقَ * وَمِن شَرِّ غَاسِقٍ إِذَا وَقَبَ"
    " * وَمِن شَرِّ النَّفَّاثَاتِ فِي الْعُقَدِ * وَمِن شَرِّ حَاسِدٍ إِذَا حَسَدَ}\r\n\r\n"
    "بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ\r\n"
    "(قُلْ أَعُوذُ بِرَبِّ النَّاسِ * مَلِكِ النَّاسِ * إِلَهِ النَّاسِ * مِن شَرِّ الْوَسْوَاسِ الْخَنَّاسِ"
    " * الَّذِي يُوَسْوِسُ فِي صُدُورِ النَّاسِ * مِنَ الْجِنَّةِ وَالنَّاسِ)"
)
AFTER_PRAYER_1 = (
    "أَسْتَغْفِرُ اللَّهَ (ثَلَاثًا)، اللَّهُمَّ أَنْتَ السَّلَامُ، وَمِنْكَ السَّلَامُ،"
    " تَبَارَكْتَ يَا ذَا الجَلَالِ وَالإِكْرَامِ"
)
AFTER_PRAYER_4 = (
    "سُبْحَانَ اللَّهُ، وَالحَمْدُ لِلَّهِ، وَاللَّهُ أَكْبَرُ (ثَلَاثًا وَثَلَاثِينَ مَرَّةً)\r\n"
    "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ المُلْكُ وَلَهُ الحَمْدُ"
    " وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ (مَرَّةً وَاحِدَةً)"
)
AFTER_PRAYER_7 = (
    "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ المُلْكُ وَلَهُ الحَمْدُ، يُحْيِي وَيُمِيتُ"
    " وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ\r\n(بَعْدَ صَلَاةِ المَغْرِبِ وَالصُّبْحِ)"
)

AFTER_PRAYER_8 = (
    "اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا، وَرِزْقًا طَيِّبًا، وعَمَلًا مُتَقَبَّلًا"
    "\r\n(بَعْدَ السَّلَامِ مِنْ صَلَاةِ الفَجْرِ)"
)
REFUGE = "أَعُوذُ بِاللَّهِ مِنَ الشَّيْطَانِ الرَّجِيمِ"

STEP_ON_PAGE = re.compile(
    r'<div class="step" id="(?P<id>[^"]+)"><div class="head"><strong>الخطوة (?P<place>\d+) من (?P<total>\d+)</strong>'
    r'.*?<div class="dhikr">(?P<text>.*?)</div>'
    r'<dl class="facts"><dt>العدد</dt><dd>(?P<count>\d+)</dd>'
    r'<dt>المصدر</dt><dd>(?P<ar>.*?)<br><span class="ltr">(?P<en>.*?)</span></dd></dl>',
    re.DOTALL,
)
PHRASE_ON_PAGE = re.compile(r'<span class="phrase">(.*?)</span>', re.DOTALL)


def nfc(text):
    return unicodedata.normalize("NFC", text)


def tanzil():
    return bc.parse_quran(FIXTURE.read_text(encoding="utf-8"))


def pieces(set_id, number, raw, count):
    return [(p.slug, nfc(p.text), p.count) for p in bc.split_entry(set_id, number, "slug", raw, count, tanzil())]


def quran_data_source(surah_names, page_starts):
    names = ",\n".join(f"[0, 7, 5, 1, '{ar}', \"{en}\", 'x', 'Meccan']" for ar, en in surah_names)
    rows = ", ".join(f"[{surah}, 1]" for surah in page_starts)
    return f"QuranData.Sura = [\n// [start]\n[],\n{names}\n];\nQuranData.Page = [\n// [sura, aya]\n[],\n{rows}\n];"


def small_plan():
    morning, evening, after_prayer = bc.CHAPTERS
    decision = bc.Point(
        "كلمة في [[morning-1-opening]]", ("morning-1-opening",), "الآن", "السبب", "الاقتراح",
        evidence=(("morning-1-opening", "ذِكْرُ"), ("second-1", "6404")),
        question="هل هي مطبوعة؟", marked=(("morning-1-opening", "ذِكْرُ"),),
    )
    unchecked = bc.Point("بلا مقارنة", bc.UNCHECKED, "الآن", "السبب", "الاقتراح")
    return {
        "CHAPTERS": (
            replace(morning, entries=morning.entries[:3]), replace(evening, entries=evening.entries[:3]), after_prayer
        ),
        "REMINDERS": ("afterPrayer-4-subhanallah", "afterPrayer-4-hamd"),
        "DECISIONS": (decision, unchecked),
        "CHOICES": (),
        "CHANGES": ("تقسيم [[afterPrayer-1-salam]]",),
        "UNUSED_ERRORS": (),
        "REMOVED": (),
        "VOWELS": {},
        "SOURCES": {},
        "SURAH_NAMES": {},
    }


def small_inputs(chapters):
    ayah = tanzil()[2, 255]
    raw = {
        "opening": ("ذِكْرُ اللَّهِ", 1), "kursi": (f"{REFUGE}\r\n{{{ayah}}}", 1), "surahs": (THREE_SURAHS, 3),
        "istighfar-salam": (AFTER_PRAYER_1, 1), "la-mani": ("ذِكْرٌ ثَانٍ", 1), "mukhlisin": ("ذِكْرٌ ثَالِثٌ", 1),
        "tasbih": (AFTER_PRAYER_4, 1), "tahlil-yuhyi": (AFTER_PRAYER_7, 10), "ilm-nafi": (AFTER_PRAYER_8, 1),
    }
    book = {
        chapter.book_title: {
            "Adhkar": [
                {"Text": raw[entry.slug][0], "Count": raw[entry.slug][1], "Reference": " ".join(entry.citation)}
                for entry in chapter.entries
            ]
        }
        for chapter in chapters
    }
    second = [
        {
            "order": order, "content": "ذِكْرَ اللَّهِ", "count": 1, "count_description": "", "fadl": "",
            "source": "البخاري 6404، مسلم 2693، أحمد 9/ 8، الحاكم 7/ 6",
        }
        for order in (1, 2, 4, 5, 6, 27, 28)
    ]
    return {
        "hisn": json.dumps(book), "second": json.dumps(second), "quran": FIXTURE.read_text(encoding="utf-8"),
        "quran-data": quran_data_source([("ا", "A'a")] * 114, [1] * 603 + [112, 115]),
    }


def build_small(out):
    plan = small_plan()
    with tempfile.TemporaryDirectory() as folder:
        arguments, pinned = [f"--out={out}"], {}
        for name, text in small_inputs(plan["CHAPTERS"]).items():
            path = Path(folder) / name
            path.write_text(text, encoding="utf-8")
            pinned[name] = hashlib.sha256(path.read_bytes()).hexdigest()
            arguments.append(f"--{name}={path}")
        with mock.patch.multiple(bc, PINNED=pinned, **plan):
            bc.main(arguments)


def shown(markup):
    return html.unescape(re.sub(r"</?mark>", "", markup))


def steps_on_page(page, set_id):
    section = page.split(f'<h2 id="{set_id}">')[1].split("<h2 ")[0]
    return [{key: shown(value) for key, value in step.groupdict().items()} for step in STEP_ON_PAGE.finditer(section)]


def steps_in_app(steps):
    return [
        {
            "id": step["id"], "place": str(place), "total": str(len(steps)), "text": step["text"],
            "count": str(step["count"]), "ar": step["source"]["ar"], "en": step["source"]["en"],
        }
        for place, step in enumerate(steps, start=1)
    ]


def not_reviewed(content, page):
    found = []
    for set_id, steps in content["sets"].items():
        pairs = zip_longest(steps_in_app(steps), steps_on_page(page, set_id), fillvalue={})
        for place, (ours, reviewed) in enumerate(pairs, start=1):
            found += [f"{set_id} {place} {key}" for key in {**ours, **reviewed} if ours.get(key) != reviewed.get(key)]
    texts = {step["id"]: step["text"] for steps in content["sets"].values() for step in steps}
    phrases = [texts.get(step_id) for step_id in content["reminders"]] + content["tasbeeh"]
    pairs = zip_longest(phrases, map(shown, PHRASE_ON_PAGE.findall(page)))
    return found + [f"phrase {place}" for place, (ours, reviewed) in enumerate(pairs, start=1) if ours != reviewed]


def files_in(folder):
    return {str(p.relative_to(folder)): p.read_bytes() for p in sorted(folder.rglob("*")) if p.is_file()}


class PinnedInputs(unittest.TestCase):
    def test_a_file_with_the_pinned_hash_is_read(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "a.json"
            path.write_bytes("نص".encode())
            pinned = hashlib.sha256("نص".encode()).hexdigest()
            self.assertEqual(bc.read_pinned(path, pinned), "نص")

    def test_a_wrong_hash_stops_the_build_and_writes_nothing(self):
        with tempfile.TemporaryDirectory() as folder:
            wrong = Path(folder) / "wrong.json"
            wrong.write_text("{}", encoding="utf-8")
            out = Path(folder) / "out"
            out.mkdir()
            arguments = [f"--{name}={wrong}" for name in ("hisn", "second", "quran", "quran-data")]
            with self.assertRaisesRegex(bc.ContentError, "SHA-256"):
                bc.main([*arguments, f"--out={out}"])
            self.assertEqual(list(out.iterdir()), [])


class Splits(unittest.TestCase):
    def test_the_three_surahs_become_three_steps_with_tanzil_text(self):
        for set_id, number, count in (("morning", 3, 3), ("evening", 3, 3), ("afterPrayer", 5, 1)):
            steps = bc.split_entry(set_id, number, "slug", THREE_SURAHS, count, tanzil())
            self.assertEqual([(s.slug, s.count) for s in steps], [("ikhlas", count), ("falaq", count), ("nas", count)])
            for step, surah in zip(steps, (112, 113, 114)):
                lines = [
                    line.split("|")[2]
                    for line in FIXTURE.read_text(encoding="utf-8").splitlines()
                    if line.startswith(f"{surah}|")
                ]
                self.assertEqual(step.text.split("\n"), lines)

    def test_after_prayer_1_becomes_istighfar_three_times_then_salam(self):
        self.assertEqual(
            pieces("afterPrayer", 1, AFTER_PRAYER_1, 1),
            [
                ("istighfar", nfc("أَسْتَغْفِرُ اللَّهَ"), 3),
                ("salam", nfc("اللَّهُمَّ أَنْتَ السَّلَامُ، وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الجَلَالِ وَالإِكْرَامِ"), 1),
            ],
        )

    def test_after_prayer_4_becomes_33_33_33_and_1(self):
        self.assertEqual(
            pieces("afterPrayer", 4, AFTER_PRAYER_4, 1),
            [
                ("subhanallah", nfc("سُبْحَانَ اللَّهِ"), 33),
                ("hamd", nfc("الحَمْدُ لِلَّهِ"), 33),
                ("takbir", nfc("اللَّهُ أَكْبَرُ"), 33),
                (
                    "tahlil",
                    nfc(
                        "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ المُلْكُ وَلَهُ الحَمْدُ"
                        " وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ"
                    ),
                    1,
                ),
            ],
        )

    def test_the_bracket_about_the_prayer_becomes_only_after(self):
        (step,) = bc.split_entry("afterPrayer", 7, "tahlil-yuhyi", AFTER_PRAYER_7, 10, tanzil())
        self.assertEqual((step.count, step.only_after), (10, ("fajr", "maghrib")))
        self.assertTrue(nfc(step.text).endswith(nfc("قَدِيرٌ")))

    def test_an_unexpected_bracket_stops_the_build(self):
        with self.assertRaises(bc.ContentError):
            bc.split_entry("afterPrayer", 7, "tahlil-yuhyi", AFTER_PRAYER_7.replace("المَغْرِبِ", "العِشَاءِ"), 10, tanzil())
        with self.assertRaises(bc.ContentError):
            bc.split_entry("morning", 20, "x", "سُبْحَانَ اللَّهِ (ثَلَاثًا)", 1, tanzil())

    def test_text_after_a_final_bracket_stops_the_build(self):
        for number, raw in (
            (4, AFTER_PRAYER_4.replace("\r\n", " زِيَادَة\r\n")), (4, AFTER_PRAYER_4 + " زِيَادَة"),
            (7, AFTER_PRAYER_7 + " زِيَادَة"), (8, AFTER_PRAYER_8 + " زِيَادَة"),
        ):
            with self.subTest(number), self.assertRaisesRegex(bc.ContentError, "after the note"):
                bc.split_entry("afterPrayer", number, "slug", raw, 1, tanzil())

    def test_a_tasbih_without_its_and_stops_the_build(self):
        with self.assertRaisesRegex(bc.ContentError, "expected .* to start with"):
            bc.split_entry("afterPrayer", 4, "slug", AFTER_PRAYER_4.replace("وَالحَمْدُ لِلَّهِ،", "الحَمْدُ لِلَّهِ،"), 1, tanzil())

    def test_every_word_tanzil_spells_differently_is_listed(self):
        ayah = tanzil()[2, 255]
        raw = f"{REFUGE}\r\n{{{ayah.replace('شَاءَ', 'شَاء').replace('عِندَهُ', 'عِنْدَهُ')}}}"
        (step,) = bc.split_entry("morning", 2, "kursi", raw, 1, tanzil())
        self.assertIn("«شَاءَ» بدل «شَاء»", step.changes[-1])
        self.assertIn("«عِندَهُ» بدل «عِنْدَهُ»", step.changes[-1])
        surahs = bc.split_entry("morning", 3, "surahs", THREE_SURAHS, 3, tanzil())
        self.assertNotIn("إِلَٰهِ", surahs[0].changes[-1])
        self.assertIn(nfc("«إِلَٰهِ» بدل «إِلَهِ»"), nfc(surahs[2].changes[-1]))

    def test_an_untouched_entry_keeps_its_exact_code_points(self):
        raw = "اللَّهُمَّ بِكَ أَصْبَحْنَا"
        (step,) = bc.split_entry("morning", 5, "bika", raw, 1, tanzil())
        self.assertEqual([ord(c) for c in step.text], [ord(c) for c in raw])


class Sources(unittest.TestCase):
    RAW = "من قالها كذا. أحمد 4/ 337 والنسائي في عمل اليوم والليلة برقم 4 وابن السني برقم 68 وحسنه ابن باز"

    def test_english_uses_the_collection_names(self):
        source = bc.source_pair(("أحمد 4/ 337 والنسائي في عمل اليوم والليلة برقم 4 وابن السني برقم 68",), self.RAW)
        self.assertEqual(source["ar"], "أحمد 4/ 337 والنسائي في عمل اليوم والليلة برقم 4 وابن السني برقم 68")
        self.assertEqual(source["en"], "Ahmad, an-Nasa’i (Amal al-Yawm wal-Laylah), Ibn as-Sunni")

    def test_an_unknown_collection_stops_the_build(self):
        for unknown in ("الدارمي 1/ 2", "أحمد 4/ 337 والدارمي 1/ 2", "وأبو موقوف 4/ 321", "أحمد 4/ 337 وحسنه ابن باز"):
            with self.subTest(unknown), self.assertRaisesRegex(bc.ContentError, "unknown source"):
                bc.source_pair((unknown,), unknown)

    def test_a_citation_that_is_not_in_the_book_stops_the_build(self):
        with self.assertRaisesRegex(bc.ContentError, "not in the book"):
            bc.source_pair(("أحمد 4/ 338",), self.RAW)


    def test_the_space_missing_after_mawarid_is_added(self):
        raw = 'وابن السني برقم 41 وابن حبان "موارد"رقم 2361 وحسن ابن باز'
        source = bc.source_pair(('ابن السني برقم 41 وابن حبان "موارد"', "رقم 2361"), raw)
        self.assertEqual(source, {"ar": 'ابن السني برقم 41 وابن حبان "موارد" رقم 2361', "en": "Ibn as-Sunni, Ibn Hibban"})
        self.assertIn(' "موارد" رقم 2361', bc.source_pair(bc.CITATIONS["nimah"], " ".join((*bc.CITATIONS["nimah"], raw)))["ar"])


class References(unittest.TestCase):
    def test_a_difference_on_one_side_only_is_reported(self):
        here, there = bc.reference_differences(
            "النسائي برقم 24، أبو داود 4/ 319", "صحيح البخاري: 6404، صحيح مسلم: 2693، النسائي، برقم 24، وأبي داود، 4/319"
        )
        self.assertEqual((here, there), ((), ("البخاري", "6404", "مسلم", "2693")))

    def test_different_numbers_are_reported_on_both_sides(self):
        self.assertEqual(
            bc.reference_differences("وأبو داود 4/ 418 والتّرمذي 5/ 465", "وأبو داود، 4/ 318، برقم 1531، والترمذي، 5/ 465"),
            (("4/ 418",), ("4/ 318", "1531")),
        )

    def test_a_book_title_on_one_side_only_is_reported(self):
        self.assertEqual(
            bc.reference_differences("انظر: الزوائد 10/ 120", "انظر: مجمع الزوائد (10/120)، وضعيف الترغيب والترهيب برقم: 396"),
            ((), ("ضعيف الترغيب والترهيب", "396")),
        )

    def test_the_same_reference_in_another_style_has_no_difference(self):
        self.assertEqual(bc.reference_differences("ابن ماجة 2/ 331", "وابن ماجه، 2/331"), ((), ()))


class SecondCopy(unittest.TestCase):
    def test_equal_words_in_another_spelling_style_do_not_count(self):
        result = bc.compare("لَا إِلَهَ إِلَّا هُوَ، وَالحَمْدُ", "لاَ إِلَهَ إِلاَّ هُوَ وَالْحَمْدُ")
        self.assertFalse(result.letters or result.conflicts or result.missing_here)

    def test_the_place_of_the_tanween_does_not_count(self):
        for ours, theirs in (("عِلْمًا", "عِلْماً"), ("رَبًّا", "رَبَّاً")):
            with self.subTest(ours):
                self.assertEqual(bc.compare(ours, theirs), bc.Comparison())

    def test_a_different_letter_is_reported(self):
        result = bc.compare("خَيْرَ مَا بَعْدَهُ", "خَيْرَ مَا بَعْدَهَا")
        self.assertEqual([(nfc(a), nfc(b)) for a, b in result.letters], [(nfc("بَعْدَهُ"), nfc("بَعْدَهَا"))])

    def test_marks_are_sorted_by_which_copy_has_them(self):
        conflict = bc.compare("وَشِرْكِهِ", "وَشَرَكِهِ")
        self.assertEqual(len(conflict.conflicts), 1)
        self.assertIn("الشين", conflict.conflicts[0][2])
        self.assertIn("الراء: عندنا سكون، وفي الثانية فتحة", conflict.conflicts[0][2])
        self.assertEqual(len(bc.compare("عَبْدُك", "عَبْدُكَ").missing_here), 1)
        self.assertEqual(len(bc.compare("أَمْسَيْنَا", "أمسينا").missing_there), 1)

    def test_a_missing_word_is_reported(self):
        self.assertEqual(len(bc.compare("سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", "سُبْحَانَ اللَّهِ").letters), 1)


class Decisions(unittest.TestCase):
    def test_only_the_vowels_change(self):
        text = "خَلَقْتَنِي وَأَنَا عَبْدُك، وَأَنَا"
        self.assertEqual(bc.revowel(text, "عَبْدُك،", "عَبْدُكَ،"), "خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا")

    def test_a_changed_letter_is_refused(self):
        with self.assertRaisesRegex(bc.ContentError, "more than vowels"):
            bc.revowel("بِسْمِ اللَّهِ الذِي", "الذِي", "الَّتِي")

    def test_a_word_that_is_missing_or_repeated_is_refused(self):
        for text in ("بِسْمِ اللَّهِ", "الذِي الذِي"):
            with self.assertRaisesRegex(bc.ContentError, "once"):
                bc.revowel(text, "الذِي", "الَّذِي")

    def test_a_decision_on_an_unknown_step_is_refused(self):
        with mock.patch.object(bc, "REMOVED", ("morning-99-none",)):
            with self.assertRaisesRegex(bc.ContentError, "unknown steps"):
                bc.with_decisions({}, {})

    def test_a_surah_to_respell_must_be_in_the_file(self):
        with self.assertRaisesRegex(bc.ContentError, "not in the file"):
            bc.usual_names([{"ar": "الفاتحة", "en": "Al-Faatiha"}])


class QuranPages(unittest.TestCase):
    def test_the_sentinel_after_the_last_page_is_dropped(self):
        surahs, pages = bc.parse_quran_data(quran_data_source([("ا", "A'a")] * 114, [1] * 603 + [112, 115]))
        self.assertEqual((len(surahs), len(pages), pages[-1]), (114, 604, 112))
        self.assertEqual(surahs[0], {"ar": "ا", "en": "A'a"})


class SmallBuild(unittest.TestCase):
    def build(self, seed):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        run = subprocess.run(
            [sys.executable, "-c", "import sys, test_build_content as t; t.build_small(sys.argv[1])", folder.name],
            check=True, cwd=Path(__file__).parent, env={**os.environ, "PYTHONHASHSEED": seed},
            capture_output=True, text=True,
        )
        self.printed = run.stdout
        return files_in(Path(folder.name))

    def test_two_runs_give_identical_files(self):
        first = self.build("1")
        self.assertEqual(sorted(first), sorted([bc.ADHKAR_PATH, bc.PAGES_PATH, bc.REVIEW_PATH]))
        for seed in ("2", "3"):
            self.assertEqual(first, self.build(seed))
        sets = json.loads(first[bc.ADHKAR_PATH])["sets"]
        self.assertEqual({k: len(v) for k, v in sets.items()}, {"morning": 5, "evening": 5, "afterPrayer": 14})

    def test_the_hashes_the_app_checks_are_printed(self):
        files = self.build("1")
        self.assertEqual(self.printed.splitlines(), [
            f"{hashlib.sha256(files[path]).hexdigest()}  {name}"
            for path, name in ((bc.ADHKAR_PATH, "adhkar.json"), (bc.PAGES_PATH, "quran-pages.json"))
        ])

    def test_points_link_to_step_numbers_and_mark_their_words(self):
        page = self.build("1")[bc.REVIEW_PATH].decode()
        self.assertIn('كلمة في <a href="#morning-1-opening">الخطوة 1 في الصباح</a>', page)
        self.assertIn("<mark>ذِكْرُ</mark>", page)
        self.assertIn("هل هي مطبوعة؟", page)

    def test_a_step_without_a_second_copy_must_be_listed(self):
        with mock.patch.object(bc, "UNCHECKED", bc.UNCHECKED[1:]), tempfile.TemporaryDirectory() as folder:
            with self.assertRaisesRegex(bc.ContentError, "no second copy"):
                build_small(folder)

    def test_a_quote_that_is_not_in_the_second_copy_stops_the_build(self):
        plan = small_plan()
        wrong = replace(plan["DECISIONS"][0], evidence=(("second-1", "9999"),))
        with mock.patch(f"{__name__}.small_plan", lambda: {**plan, "DECISIONS": (wrong, plan["DECISIONS"][1])}):
            with tempfile.TemporaryDirectory() as folder, self.assertRaisesRegex(bc.ContentError, "9999"):
                build_small(folder)


class CommittedPage(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.page = (REPO / bc.REVIEW_PATH).read_text(encoding="utf-8")

    def part(self, start, end):
        begin = self.page.index(start)
        return self.page[begin:self.page.index(end, begin)]

    def test_the_general_approval_leaves_out_the_points_only_the_book_settles(self):
        self.assertEqual([n for n, p in enumerate(bc.DECISIONS + bc.CHOICES, start=1) if p.question], [4, 5, 8])
        intro = self.part("<h1>", "<nav>")
        self.assertIn("إلا النقاط 4 و5 و8", intro)
        for number in range(1, 17):
            card = self.part(f'id="p{number}"', "</article>")
            self.assertEqual("السؤال، وجوابه" in card, number in bc.OPEN_POINTS)
            self.assertEqual("مفتوحة، تنتظر" in card, number in bc.OPEN_POINTS)

    def test_every_step_without_a_second_copy_is_in_point_4(self):
        point = self.part('id="p4"', "</article>")
        self.assertEqual(len(bc.UNCHECKED), 8)
        for step_id in bc.UNCHECKED:
            self.assertIn(f'href="#{step_id}"', point)
            step = self.part(f'id="{step_id}"', '<div class="dhikr">')
            self.assertIn('href="#p4"', step)
        self.assertEqual(self.page.count("ليس فيها هذا الذكر"), 8)

    def test_the_tahlil_shows_the_references_only_the_second_copy_has(self):
        for part in (self.part('id="p7"', "</article>"), self.part('id="morning-19-tahlil-10"', "</article>")):
            self.assertIn("6404", part)
            self.assertIn("2693", part)

    def test_the_salawat_card_names_the_books_only_the_second_copy_has(self):
        for step_id in ("morning-24-salawat", "evening-22-salawat"):
            only = self.part(f'id="{step_id}"', "</article>").split("في النسخة الثانية وحدها:")[1]
            self.assertIn("ضعيف الترغيب والترهيب، 396، السلسلة الضعيفة، 5788", only)

    def test_the_introduction_sends_the_reader_to_every_change(self):
        self.assertNotIn("في نقطتين فقط", self.page)
        self.assertNotIn("إلا اثنين", self.page)
        self.assertIn('href="#changes"', self.part('id="decisions"', "<article"))
        changes = self.part('id="changes"', "<h3>")
        for note in ("بعد السلام من صلاة الفجر", "وأبو موقوف 4/ 321", "و«انظر…»"):
            self.assertIn(note, changes)

    def test_both_vowels_of_point_2_are_corrected(self):
        step = nfc(self.part('id="evening-4-mulk"', "<dl"))
        self.assertIn(nfc("وَشَرِّ مَا بَعْدَهَا"), step)
        self.assertIn(nfc("رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ"), step)
        self.assertNotIn(nfc("وَشَرَّ"), step)
        self.assertNotIn(nfc("رَبَّ"), step)

    def test_the_removed_opening_is_nowhere(self):
        self.assertNotIn('id="morning-1-opening"', self.page)
        self.assertNotIn("#morning-1-opening", self.page)

    def test_the_page_counts_and_numbers_steps_one_way(self):
        self.assertIn("14 خطوة من 8 أذكار", self.page)
        self.assertIn("25 خطوة من 23 ذكرًا", self.page)
        self.assertNotRegex(self.page, r"رقم 4 في|ذكر المساء رقم|الذكر \d")
        self.assertNotIn("[[", self.page)

    def test_the_content_choices_are_on_the_page(self):
        self.assertIn("آخر آيتين من سورة البقرة", self.part('id="p16"', "</article>"))
        self.assertIn("129", self.part('id="morning-10-hasbi"', "</article>"))
        self.assertIn("موارد", self.part('id="changes"', "<h3>"))


class CommittedAdhkar(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.content = json.loads((REPO / bc.ADHKAR_PATH).read_text(encoding="utf-8"))
        cls.page = (REPO / bc.REVIEW_PATH).read_text(encoding="utf-8")

    def setUp(self):
        self.changed = copy.deepcopy(self.content)
        self.morning = self.changed["sets"]["morning"]
        self.index = next(n for n, step in enumerate(self.morning) if step["id"] == "morning-9-afini")
        self.step, self.next_step = self.morning[self.index:self.index + 2]

    def assert_noticed(self, *keys):
        places = [f"morning {self.index + 1 + offset} {key}" for offset, key in keys]
        self.assertEqual(not_reviewed(self.changed, self.page), places)

    def swap(self, values, key, old, new):
        self.assertIn(old, values[key])
        values[key] = values[key].replace(old, new, 1)

    def test_every_text_count_and_source_is_on_the_review_page_in_order(self):
        self.assertEqual(not_reviewed(self.content, self.page), [])

    def test_a_changed_letter_is_noticed(self):
        self.swap(self.step, "text", "بَدَنِي", "بَدَلِي")
        self.assert_noticed((0, "text"))

    def test_a_changed_vowel_is_noticed(self):
        self.swap(self.step, "text", "بَدَنِي", "بَدْنِي")
        self.assert_noticed((0, "text"))

    def test_a_changed_count_is_noticed(self):
        self.step["count"] += 1
        self.assert_noticed((0, "count"))

    def test_a_changed_source_digit_is_noticed(self):
        self.swap(self.step["source"], "ar", "4/ 324", "4/ 325")
        self.assert_noticed((0, "ar"))

    def test_reviewed_counts_at_the_wrong_steps_are_noticed(self):
        self.step["count"], self.next_step["count"] = self.next_step["count"], self.step["count"]
        self.assert_noticed((0, "count"), (1, "count"))

    def test_reviewed_steps_in_the_wrong_order_are_noticed(self):
        self.morning[self.index:self.index + 2] = [self.next_step, self.step]
        self.assertIn(f"morning {self.index + 1} text", not_reviewed(self.changed, self.page))

    def test_a_missing_step_is_noticed(self):
        count = len(self.morning)
        self.morning.pop()
        self.assertIn(f"morning {count} text", not_reviewed(self.changed, self.page))

    def test_a_changed_tasbeeh_phrase_is_noticed(self):
        self.changed["tasbeeh"][0] = "سبحن الله"
        self.assertEqual(not_reviewed(self.changed, self.page), [f"phrase {len(self.changed['reminders']) + 1}"])


@unittest.skipUnless(INPUTS, "set WORSHIP_INPUTS to the folder with asellam/, seen/ and tanzil/")
class WholeBuild(unittest.TestCase):
    def build(self, seed):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        out = Path(folder.name)
        root = Path(INPUTS or "")
        subprocess.run(
            [
                sys.executable, str(REPO / "tools/worship/build_content.py"),
                f"--hisn={root / 'asellam/hisn.json'}", f"--second={root / 'seen/ar.json'}",
                f"--quran={root / 'tanzil/quran-simple.txt'}", f"--quran-data={root / 'tanzil/quran-data.js'}",
                f"--out={out}",
            ],
            check=True, env={**os.environ, "PYTHONHASHSEED": seed}, capture_output=True,
        )
        return files_in(out)

    def test_two_runs_give_identical_files_and_match_the_repository(self):
        first, second = self.build("1"), self.build("2")
        self.assertEqual(len(first), 3)
        self.assertEqual(first, second)
        for path, data in first.items():
            self.assertEqual((REPO / path).read_bytes(), data, path)

    def test_the_sets_have_the_planned_sizes(self):
        path = "Packages/SakinaKit/Sources/SakinaKit/Resources/adhkar.json"
        sets = json.loads(self.build("1")[path])["sets"]
        self.assertEqual({k: len(v) for k, v in sets.items()}, {"morning": 25, "evening": 23, "afterPrayer": 14})


if __name__ == "__main__":
    unittest.main()
