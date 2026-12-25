#!/usr/bin/env python3
"""Build Sakina's reciters, verse times and radio stations, and the page a person reviews them on."""

from __future__ import annotations

import argparse
import base64
import hashlib
import html
import json
import re
import sys
import threading
import time
import unicodedata
import urllib.request
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import quote

import audio_files

RELEASE = "2026.12.97"
TIMING_URL = f"https://cdn.mp3quran.net/timings/{RELEASE}/recitations/{{}}.json"
ANSWERS = {
    "recitations-ar.json": "https://api.mp3quran.net/v4/recitations?all=true&locale=ar",
    "recitations-en.json": "https://api.mp3quran.net/v4/recitations?all=true&locale=en",
    "radios.json": "https://api.mp3quran.net/v4/radios?all=true&locale=en",
}
USER_AGENT = "content-builder/1.0"

REPO = Path(__file__).resolve().parents[2]
RECITERS_PATH = "tools/quran/reciters.json"
STATIONS_PATH = "tools/quran/stations.json"
AUDIO_PATH = "tools/quran/audio.json"
RESOURCES = "Packages/SakinaKit/Sources/SakinaKit/Resources"
TEXT_PATH = f"{RESOURCES}/quran-simple.txt"
TEXT_SHA256 = "f3268cfe7a400add8a8024fe23368d66f58cc8baa51773fe94e323625c66344b"
PAGES_PATH = f"{RESOURCES}/quran-pages.json"
REVIEW_PATH = "docs/content-review/2026-12-quran.html"

SURAH_COUNT = 114
LONGEST_OVERRUN = 1000
LARGEST_DIFFERENCE = 1000
SECONDS_BETWEEN_REQUESTS = 0.2
REQUESTS_AT_ONCE = 5
FOLDED_LETTERS = str.maketrans({"ء": None, "ٱ": "ا", "ى": "ي", "ة": "ه", "ı": "i"})
HAFS = "hafs_an_asim"
NATIONAL_DETAIL = {"ar": "إذاعة القرآن الكريم", "en": "Quran radio"}
RECITER_DETAIL = {"ar": "تلاوة متواصلة", "en": "Continuous recitation"}


class ContentError(Exception):
    pass


@dataclass(frozen=True)
class Reciter:
    id: str
    name: dict[str, str]
    aliases: list[str]
    audio: str
    lengths: list[int]
    timings: list[list[list[int]] | None]
    problems: dict[int, tuple]
    recitation: int
    sha256: str
    radio: int | None
    stream: str | None


def read_pinned(path: Path, sha256: str) -> str:
    data = path.read_bytes()
    actual = hashlib.sha256(data).hexdigest()
    if actual != sha256:
        raise ContentError(f"{path.name} has SHA-256 {actual}, expected {sha256}")
    return data.decode("utf-8")


def parse_quran(text: str) -> list[list[str]]:
    surahs: list[list[str]] = []
    for line in text.split("\n"):
        if not line or line.startswith("#"):
            continue
        surah, _, verse = line.split("|", 2)
        if int(surah) > len(surahs):
            surahs.append([])
        surahs[-1].append(verse)
    return surahs


def verse_counts(text: str) -> list[int]:
    return [len(verses) for verses in parse_quran(text)]


def timing_problem(entries: list[list[int]], verse_count: int, length: int) -> tuple | None:
    verses = [number for number, _, _ in entries if number > 0]
    if not verses:
        return ("none",)
    if verses[0] != 1:
        return ("start", verses[0])
    for number, following in zip(verses, verses[1:]):
        if following - number not in (0, 1):
            return ("jump", number, following)
    if verses[-1] != verse_count:
        return ("end", verses[-1], verse_count)
    for number, start, end in entries:
        if end <= start:
            return ("empty", number)
    for (number, _, end), (following, start, _) in zip(entries, entries[1:]):
        if start < end:
            return ("overlap", number, following)
    if entries[-1][2] > length + LONGEST_OVERRUN:
        return ("long", entries[-1][2], length)
    return None


def audio_problem(audio: dict, surah: int, length: int) -> tuple | None:
    if surah in audio["variable"]:
        return ("variable",)
    actual = audio["lengths"][surah - 1]
    if abs(actual - length) > LARGEST_DIFFERENCE:
        return ("length", actual, length)
    return None


def goes_back(entries: list[list[int]]) -> bool:
    verses = [number for number, _, _ in entries if number > 0]
    return any(following < number for number, following in zip(verses, verses[1:]))


def https(address: str) -> str:
    if not address.startswith("https://"):
        raise ContentError(f"{address} is not an https address")
    return quote(address, safe=":/?&=%")


def by_key(answer: str, key: str) -> dict:
    return {item[key]: item for item in json.loads(answer)["data"]}


def station_address(code: str, radio: dict) -> str:
    facts = (
        radio["category"]["code"],
        (radio["recitation"] or {}).get("code"),
        (radio["riwayah"] or {}).get("code"),
    )
    if facts != ("reciters", code, HAFS):
        raise ContentError(f"station {radio['id']} is not {code} in Hafs: {facts}")
    return https(radio["stream_url"])


def read_reciter(
    entry: dict, inputs: Path, recitations: dict[str, dict], radios: dict, counts: list[int], audio: dict[str, dict]
) -> Reciter:
    code = entry["id"]
    if code not in audio or len(audio[code]["lengths"]) != SURAH_COUNT:
        raise ContentError(f"{code} has no facts about its audio files in {AUDIO_PATH}")
    recitation = recitations["en"][code]
    if [riwayah["code"] for riwayah in recitation["riwayahs"]] != [HAFS]:
        raise ContentError(f"{code} is not a Hafs recitation")
    if not recitation["coverage"]["complete"] or recitation["audio"]["files"]["original"] != "{surah:03d}.mp3":
        raise ContentError(f"{code} does not have all surahs under the usual file names")

    file = json.loads(read_pinned(inputs / f"timing-{recitation['id']}.json", entry["sha256"]))
    if (file["release"], file["recitation_id"]) != (RELEASE, recitation["id"]):
        raise ContentError(f"{code} has the timings of another release or recitation")

    lengths, timings, problems = [], [], {}
    for surah in range(1, SURAH_COUNT + 1):
        times = file["surahs"].get(str(surah))
        length = times and times["word_timings"]["duration_ms"]
        if not length:
            raise ContentError(f"{code} has no length for surah {surah}")
        if times["word_timings"]["alignment"]["text_source"]["edition"] != "hafs":
            raise ContentError(f"{code} is not timed on the Hafs text in surah {surah}")
        entries = times["ayah_timings"]["ayahs"]
        problem = timing_problem(entries, counts[surah - 1], length)
        if problem:
            if not goes_back(entries):
                raise ContentError(
                    f"{code} fails surah {surah} for another reason than a jump back, "
                    f"which the review page does not say: {problem}"
                )
        problem = problem or audio_problem(audio[code], surah, length)
        if problem:
            problems[surah] = problem
        lengths.append(length)
        timings.append(None if problem else entries)

    radio = entry["radio"]
    name = entry["name"]
    aliases = list(dict.fromkeys([name["ar"], name["en"], *entry["aliases"]]))
    for language in ("ar", "en"):
        source = recitations[language][code]["reciter"]["name"]
        if source not in aliases:
            raise ContentError(f"{code} is {source} at the source, which is not one of its aliases")
    return Reciter(
        id=code,
        name=name,
        aliases=aliases,
        audio=https(recitation["audio"]["base"]),
        lengths=lengths,
        timings=timings,
        problems=problems,
        recitation=recitation["id"],
        sha256=entry["sha256"],
        radio=radio,
        stream=station_address(code, radios[radio]) if radio else None,
    )


def folded(name: str) -> str:
    letters = unicodedata.normalize("NFD", name.casefold())
    kept = "".join(letter for letter in letters if unicodedata.category(letter) in ("Ll", "Lo", "Nd"))
    return kept.translate(FOLDED_LETTERS)


def check_aliases(reciters: list[Reciter]) -> None:
    owners: dict[str, int] = {}
    for index, reciter in enumerate(reciters):
        for alias in reciter.aliases:
            if owners.setdefault(folded(alias), index) != index:
                raise ContentError(f"the alias {alias} belongs to two reciters")


def to_json(value: object) -> str:
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")) + "\n"


def list_json(items: list[dict]) -> str:
    return "[\n" + ",\n".join(to_json(item).strip() for item in items) + "\n]\n"


def recitations_json(reciters: list[Reciter]) -> str:
    return list_json([
        {
            "id": reciter.id,
            "name": reciter.name,
            "aliases": reciter.aliases,
            "audio": reciter.audio,
            "lengths": reciter.lengths,
            "withoutVerses": list(reciter.problems),
        }
        for reciter in reciters
    ])


def stations_json(national: list[dict], reciters: list[Reciter]) -> str:
    stations = []
    for station in national:
        kind = "stream" if "stream" in station else "page"
        stations.append({
            "id": station["id"], "name": station["name"], "detail": NATIONAL_DETAIL, kind: https(station[kind]),
        })
    for reciter in reciters:
        if reciter.stream:
            stations.append({
                "id": f"reciter-{reciter.id.split('/')[0]}",
                "name": reciter.name,
                "detail": RECITER_DETAIL,
                "stream": reciter.stream,
            })
    return list_json(stations)


STYLE = """\
:root{color-scheme:light dark;--bg:#f7f5f0;--card:#fffefb;--ink:#23211d;--soft:#6b665c;--line:#e2ddd1;--accent:#1d6b57;--accent-bg:#e4f0ea;--warn:#8a5200;--warn-bg:#fbeed6}
@media (prefers-color-scheme:dark){:root{--bg:#141513;--card:#1d1f1c;--ink:#ecebe5;--soft:#a5a398;--line:#33352f;--accent:#7fcab1;--accent-bg:#1c302a;--warn:#f0bd6c;--warn-bg:#352a17}}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%;scroll-padding-top:12px}
body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.75 -apple-system,"SF Arabic","Segoe UI","Noto Sans Arabic",Tahoma,sans-serif;overflow-wrap:anywhere}
main{max-width:760px;margin:0 auto;padding:28px 16px 80px}
h1{font-size:28px;line-height:1.4;margin:0 0 8px}
h2{font-size:22px;margin:52px 0 6px;padding-top:18px;border-top:2px solid var(--line)}
h3{font-size:18px;line-height:1.6;margin:0}
p{margin:8px 0}
a{color:var(--accent)}
nav{display:flex;flex-wrap:wrap;gap:8px;margin:18px 0}
nav a{border:1px solid var(--line);border-radius:99px;padding:5px 14px;text-decoration:none;background:var(--card);font-size:15px}
.soft{color:var(--soft);font-size:15px}
.card{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:16px;margin:14px 0}
.point{border-inline-start:5px solid var(--warn)}
dl{margin:10px 0 0}
dt{color:var(--soft);font-size:14px;margin-top:8px}
dd{margin:0}
.head{display:flex;flex-wrap:wrap;gap:6px 10px;align-items:baseline;justify-content:space-between}
.quran{font-family:"Geeza Pro","Al Nile","Noto Naskh Arabic","Traditional Arabic",serif;font-size:25px;line-height:2.1;margin:0}
.tag{display:inline-block;border-radius:7px;padding:1px 9px;font-size:14px;background:var(--accent-bg);color:var(--accent)}
.tag.ask{background:var(--warn-bg);color:var(--warn)}
.warning{background:var(--warn-bg);border-radius:10px;padding:8px 12px;margin:12px 0 0}
.ltr{direction:ltr;unicode-bidi:isolate}
.names{columns:2;column-gap:24px;font-size:15px;padding-inline-start:34px;margin:12px 0}
.surahs{margin:10px 0 0;padding-inline-start:22px;font-size:16px}
.heard{display:flex;gap:10px;align-items:center;margin-top:14px;padding-top:12px;border-top:1px solid var(--line);font-weight:600}
.heard input{width:20px;height:20px;flex:none;accent-color:var(--accent)}
.notice{direction:ltr;text-align:left;white-space:pre-wrap;font:12px/1.55 ui-monospace,Menlo,monospace;color:var(--soft)}
@media (min-width:640px){.names{columns:3}}
@media print{body{background:#fff}.card{break-inside:avoid}}"""

NAV = (
    ("text", "نص القرآن"), ("basmalah", "البسملة"), ("times", "أوقات الآيات"), ("reciters", "القرّاء"),
    ("national", "إذاعات الدول"), ("continuous", "إذاعات القرّاء"), ("sources", "المصادر"),
)
PROBLEMS = {
    "none": "لا أوقات للآيات",
    "start": "تبدأ بالآية {}",
    "jump": "بعد الآية {} تأتي الآية {}",
    "end": "تنتهي عند الآية {} من {}",
    "empty": "وقت الآية {} بلا طول",
    "overlap": "الآية {1} تبدأ قبل نهاية الآية {0}",
    "long": "آخر آية تنتهي بعد نهاية التسجيل",
    "variable": "معدل بت متغيّر",
    "length": "المشغّل يحسب طوله {}، والأوقات لتسجيل طوله {}",
}


def reason(kind: str, *values: int) -> str:
    if kind == "length":
        values = tuple(ltr(f"{value // 60000}:{value // 1000 % 60:02d}") for value in values)
    return PROBLEMS[kind].format(*values)


def ltr(text: str) -> str:
    return f'<span class="ltr">{html.escape(text)}</span>'


def link(address: str, text: str | None = None) -> str:
    return f'<a href="{html.escape(address)}" class="ltr">{html.escape(text or address)}</a>'


def facts(pairs: list[tuple[str, str]]) -> str:
    return "<dl>" + "".join(f"<dt>{name}</dt><dd>{value}</dd>" for name, value in pairs) + "</dl>"


def title(name: dict[str, str]) -> str:
    return f'<h3>{html.escape(name["ar"])} <span class="ltr soft">{html.escape(name["en"])}</span></h3>'


HEARD = '<label class="heard"><input type="checkbox"> سمعتها، وهي هذه الإذاعة</label>'


def basmalah_card(surah: int, name: str, verse: str) -> str:
    words = verse.split(" ")
    return (
        f'<article class="card"><h3>{surah}. {name}</h3>'
        + facts([
            ("البسملة، أول أربع كلمات", f'<p class="quran">{" ".join(words[:4])}</p>'),
            ("الآية 1 بعدها", f'<p class="quran">{" ".join(words[4:])}</p>'),
        ])
        + "</article>"
    )


def reciter_card(reciter: Reciter, names: list[dict[str, str]]) -> str:
    shown = SURAH_COUNT - len(reciter.problems)
    tag = "" if shown == SURAH_COUNT else " ask"
    surahs = "".join(
        f"<li>{surah}. {html.escape(names[surah - 1]['ar'])}: {reason(*problem)}</li>"
        for surah, problem in reciter.problems.items()
    )
    without = f'<p>سور تعمل بلا آيات:</p><ul class="surahs">{surahs}</ul>' if surahs else ""
    if not shown and len(set(reciter.problems.values())) == 1:
        without = f"<p>كل السور تعمل بلا آيات: {reason(*reciter.problems[1])}</p>"
    return (
        f'<article class="card" id="{reciter.id.split("/")[0]}"><div class="head">{title(reciter.name)}'
        f'<span class="tag{tag}">الآيات في {shown} من {SURAH_COUNT}</span></div>'
        + without
        + facts([
            ("الصوت", link(f"{reciter.audio}001.mp3")),
            ("رقم التلاوة عند المصدر", f"{ltr(reciter.id)} ({reciter.recitation})"),
            ("SHA-256 لملف الأوقات", ltr(reciter.sha256)),
        ])
        + "</article>"
    )


def national_card(station: dict) -> str:
    plays = "stream" in station
    pairs = [("عنوان البث" if plays else "الصفحة", link(https(station.get("stream") or station["page"]), station.get("stream") or station["page"]))]
    if plays:
        pairs.append(("الموقع الرسمي", link(station["official"])))
    pairs += [("مصدر العنوان", html.escape(station["origin"])), ("كيف تأكدنا", html.escape(station["method"]))]
    if plays:
        pairs.append(("نتيجة المقارنة مع المشغّل الرسمي", html.escape(station["score"])))
    pairs.append(("الشروط", html.escape(station["terms"])))
    if "usage" in station:
        pairs.append(("استهلاك الإنترنت", html.escape(station["usage"])))
    warning = f'<p class="warning">{html.escape(station["warning"])}</p>' if "warning" in station else ""
    return (
        f'<article class="card{" point" if warning else ""}" id="{station["id"]}"><div class="head">{title(station["name"])}'
        f'<span class="tag">{"تعمل داخل التطبيق" if plays else "تفتح الصفحة الرسمية"}</span></div>'
        + facts(pairs) + warning + (HEARD if plays else "") + "</article>"
    )


def continuous_card(reciter: Reciter) -> str:
    if not reciter.stream:
        return ""
    return (
        f'<article class="card">{title(reciter.name)}'
        + facts([
            ("عنوان البث", link(reciter.stream)),
            ("مصدر العنوان", f"قائمة إذاعات {ltr('mp3quran.net')}، رقم {reciter.radio}، برواية حفص عن عاصم"),
        ])
        + HEARD + "</article>"
    )


def review_html(text: str, names: list[dict[str, str]], national: list[dict], reciters: list[Reciter]) -> str:
    surahs = parse_quran(text)
    notice = "\n".join(line for line in text.split("\n") if line.startswith("#"))
    counts = "".join(
        f'<li>{html.escape(name["ar"])} <span class="soft">{len(verses)}</span></li>'
        for name, verses in zip(names, surahs, strict=True)
    )
    kinds = Counter(problem[0] for reciter in reciters for problem in reciter.problems.values())
    without = kinds.total()
    parts = [
        f"""<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>مراجعة القرآن والإذاعات في سكينة</title>
<style>
{STYLE}
</style>
</head>
<body>
<main>
<h1>مراجعة القرآن والإذاعات في سكينة</h1>
<p>هنا نص القرآن والقرّاء والإذاعات كما ستظهر في التطبيق. لن يصدر التطبيق قبل موافقتك.</p>
<p>المطلوب منك: اسمع كل إذاعة وعلّم المربع تحتها، وراجع أسماء القرّاء. العلامات لا تُرسل ولا تُحفظ، فاكتب لنا الإذاعات التي لم تتأكد منها. روابط <span class="ltr">m3u8</span> تعمل في <span class="ltr">Safari</span>.</p>
<nav>{"".join(f'<a href="#{anchor}">{label}</a>' for anchor, label in NAV)}</nav>

<h2 id="text">نص القرآن</h2>
<p>النص كله من ملف مشروع تنزيل، بلا أي تغيير. كل آية تظهر في التطبيق تأتي من هذا الملف وحده.</p>""",
        '<article class="card">' + facts([
            ("النسخة", ltr("Tanzil Quran Text (Simple, Version 1.1)")),
            ("المصدر", link("https://tanzil.net")),
            ("SHA-256", ltr(TEXT_SHA256)),
            ("العدد", f"{len(surahs)} سورة، {sum(map(len, surahs))} آية"),
        ]) + "</article>",
        f"""<h3>عدد آيات كل سورة</h3>
<ol class="names">{counts}</ol>

<h2 id="basmalah">البسملة</h2>
<p>يضع ملف تنزيل البسملة في أول الآية 1 من كل سورة، إلا الفاتحة، فالبسملة فيها هي الآية 1 نفسها، والتوبة، فلا بسملة في أولها. إذا كان للبسملة وقت وحدها في التسجيل، عرضها التطبيق في سطر وحدها ثم عرض بقية الآية. وإذا لم يكن لها وقت، ظهرت الآية 1 كما هي في الملف.</p>
<p>نفصلها بعدد كلماتها الأربع، لا بمقارنة الحروف، لأن الملف يزيد فيها علامة واحدة في سورتي التين والقدر. وهذه سورة العلق بينهما للمقارنة:</p>""",
        "".join(basmalah_card(surah, names[surah - 1]["ar"], surahs[surah - 1][0]) for surah in (95, 96, 97)),
        f"""
<h2 id="times">أوقات الآيات</h2>
<p>الأوقات من إصدار {ltr(RELEASE)} في {ltr("mp3quran.net")}. حُسبت آليًا وقد تخطئ، والتطبيق يقول ذلك. لم نسمع التسجيلات لنتأكد منها.</p>
<p>تظهر الآيات مع السورة إذا مرّت أوقاتها بهذه الشروط، وإلا عملت السورة صوتًا بلا آيات:</p>
<ul>
<li>تبدأ بالآية 1 وتنتهي بآخر آية، وكل آية هي التالية لما قبلها أو تكرار لها مباشرة.</li>
<li>كل وقت ينتهي بعد بدايته، ولا تبدأ آية قبل نهاية ما قبلها.</li>
<li>لا تنتهي آخر آية بعد نهاية التسجيل بأكثر من ثانية.</li>
<li>لا يختلف طول الملف كما يحسبه المشغّل عن الطول المسجّل مع الأوقات بأكثر من ثانية.</li>
<li>معدل البت في الملف ثابت. إذا كان متغيّرًا، فقد يخطئ المشغّل في الموضع بعد التقديم أو الترجيع، فتظهر آية غير التي تُتلى.</li>
</ul>
<p>من {len(reciters) * SURAH_COUNT} تسجيلًا، {without} بلا آيات:</p>
<ul>
<li>في أوقاتها رجوع إلى آية سابقة: {without - kinds["variable"] - kinds["length"]}</li>
<li>معدل البت في ملفها متغيّر: {kinds["variable"]}</li>
<li>طول ملفها عند المشغّل مختلف: {kinds["length"]}</li>
</ul>

<h2 id="reciters">القرّاء</h2>
<p class="soft">عددهم {len(reciters)}، وكلهم برواية حفص عن عاصم. الأسماء بالكتابة المعتادة، وقد تختلف عن كتابة {ltr("mp3quran.net")}.</p>""",
        "".join(reciter_card(reciter, names) for reciter in reciters),
        '\n<h2 id="national">إذاعات الدول</h2>\n<p>تظهر بهذا الترتيب، وتحت كل اسم «إذاعة القرآن الكريم».</p>',
        "".join(map(national_card, national)),
        f"""
<h2 id="continuous">إذاعات القرّاء</h2>
<p>تلاوة متواصلة من {ltr("mp3quran.net")}. سياسة الموقع تسمح باستخدام روابطه، وتذكر {ltr("qurango.net")} معه: {link("https://www.mp3quran.net/eng/privacy")}</p>
<p class="ltr soft">“we allow any visitor or developer to copy any material or use any link on the websites”</p>""",
        "".join(map(continuous_card, reciters)),
        f"""
<h2 id="sources">المصادر</h2>
<ul>
<li>نص القرآن وأسماء السور: {link("https://tanzil.net", "Tanzil Project")}. رخصة {ltr("CC BY 3.0")}. غيّرنا إملاء ستة أسماء سور للعرض.</li>
<li>التسجيلات والأوقات وإذاعات القرّاء: {link("https://www.mp3quran.net", "mp3quran.net")}. الأوقات داخل التطبيق، والصوت يأتي من الموقع عند التشغيل.</li>
</ul>
<pre class="notice">{html.escape(notice, quote=False)}</pre>
</main>
</body>
</html>
""",
    ]
    return "\n".join(parts)


def build(inputs: Path, config: dict, national: list[dict], audio: dict[str, dict], repo: Path) -> dict[str, str]:
    text = read_pinned(repo / TEXT_PATH, TEXT_SHA256)
    names = json.loads((repo / PAGES_PATH).read_text(encoding="utf-8"))["surahs"]
    answers = {name: read_pinned(inputs / name, config["answers"][name]) for name in ANSWERS}
    recitations = {language: by_key(answers[f"recitations-{language}.json"], "code") for language in ("ar", "en")}
    radios = by_key(answers["radios.json"], "id")
    counts = verse_counts(text)
    reciters = [read_reciter(entry, inputs, recitations, radios, counts, audio) for entry in config["reciters"]]
    check_aliases(reciters)
    files = {
        f"{RESOURCES}/recitations.json": recitations_json(reciters),
        f"{RESOURCES}/stations.json": stations_json(national, reciters),
        REVIEW_PATH: review_html(text, names, national, reciters),
    }
    for reciter in reciters:
        files[f"{RESOURCES}/timing-{reciter.id.replace('/', '-')}.json"] = to_json(reciter.timings)
    return files


request_turn = threading.Lock()


def wait_for_turn() -> None:
    with request_turn:
        time.sleep(SECONDS_BETWEEN_REQUESTS)


class PacedRedirects(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *arguments):
        wait_for_turn()
        return super().redirect_request(*arguments)


def read_range(opener: urllib.request.OpenerDirector, address: str, start: int) -> tuple[bytes, int, str]:
    wait_for_turn()
    end = start + audio_files.READ - 1
    request = urllib.request.Request(address, headers={"User-Agent": USER_AGENT, "Range": f"bytes={start}-{end}"})
    with opener.open(request, timeout=60) as response:
        place = re.fullmatch(r"bytes (\d+)-(\d+)/(\d+)", response.headers.get("Content-Range", ""))
        if response.status != 206 or not place or int(place[1]) != start:
            raise ContentError(f"{address} did not answer with the part from {start}")
        data = response.read(audio_files.READ)
        if len(data) != int(place[2]) - start + 1:
            raise ContentError(f"{address} answered with fewer bytes than it said")
        return data, int(place[3]), response.url


def download_audio_starts(path: Path, base: str) -> None:
    opener = urllib.request.build_opener(PacedRedirects)
    first = f"{base}001.mp3"
    address = read_range(opener, first, 0)[2]
    if not address.startswith("https://") or not address.endswith("/001.mp3"):
        raise ContentError(f"{first} leads to {address}")

    def read_start(surah: int) -> list:
        file = f"{address.removesuffix('001.mp3')}{surah:03d}.mp3"
        start, size, data = audio_files.find_audio(lambda place: read_range(opener, file, place)[:2])
        return [start, size, base64.b64encode(data).decode("ascii")]

    with ThreadPoolExecutor(REQUESTS_AT_ONCE) as pool:
        running = [pool.submit(read_start, surah) for surah in range(1, SURAH_COUNT + 1)]
        try:
            starts = [item.result() for item in running]
        except BaseException:
            pool.shutdown(cancel_futures=True)
            raise
    path.write_text(json.dumps(starts), encoding="ascii")


def audio_facts(starts: list[list]) -> dict:
    files = [audio_files.describe(start, size, base64.b64decode(data)) for start, size, data in starts]
    return {
        "variable": [surah for surah, file in enumerate(files, 1) if not file.constant],
        "lengths": [file.length for file in files],
    }


def audio_json(facts: dict[str, dict]) -> str:
    return "{\n" + ",\n".join(f"{json.dumps(code)}:{to_json(fact).strip()}" for code, fact in facts.items()) + "\n}\n"


def download(inputs: Path, codes: list[str]) -> None:
    def save(name: str, address: str) -> bytes:
        request = urllib.request.Request(address, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(request, timeout=120) as response:
            data = response.read()
        (inputs / name).write_bytes(data)
        print(f"{hashlib.sha256(data).hexdigest()}  {name}", flush=True)
        return data

    inputs.mkdir(parents=True, exist_ok=True)
    answers = {name: save(name, address) for name, address in ANSWERS.items()}
    recitations = by_key(answers["recitations-en.json"].decode("utf-8"), "code")
    for code in codes:
        number = recitations[code]["id"]
        save(f"timing-{number}.json", TIMING_URL.format(number))
    pin_audio(inputs, {code: recitations[code] for code in codes})


def pin_audio(inputs: Path, recitations: dict[str, dict]) -> None:
    facts = {}
    for code, recitation in recitations.items():
        path = inputs / f"audio-{recitation['id']}.json"
        if not path.exists():
            download_audio_starts(path, https(recitation["audio"]["base"]))
            print(f"read the start of 114 files  {code}", flush=True)
        facts[code] = audio_facts(json.loads(path.read_text(encoding="ascii")))
    data = audio_json(facts).encode()
    (REPO / AUDIO_PATH).write_bytes(data)
    print(f"{hashlib.sha256(data).hexdigest()}  audio.json")


def main(arguments: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inputs", type=Path, required=True, help="folder of the mp3quran.net files")
    parser.add_argument("--download", action="store_true", help="fill the folder, write audio.json and print the hashes, build nothing")
    parser.add_argument("--out", type=Path, default=REPO, help="folder to write the files under")
    options = parser.parse_args(arguments)
    config = json.loads((REPO / RECITERS_PATH).read_text(encoding="utf-8"))
    if options.download:
        download(options.inputs, [reciter["id"] for reciter in config["reciters"]])
        return
    national = json.loads((REPO / STATIONS_PATH).read_text(encoding="utf-8"))
    audio = json.loads(read_pinned(REPO / AUDIO_PATH, config["audio"]))
    for path, text in build(options.inputs, config, national, audio, REPO).items():
        target = options.out / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8", newline="\n")
        print(f"{hashlib.sha256(target.read_bytes()).hexdigest()}  {target.name}")


if __name__ == "__main__":
    try:
        main()
    except ContentError as error:
        sys.exit(f"error: {error}")
