"""Tell from the first bytes of an MP3 file whether its bitrate is constant, and how long it is."""

from __future__ import annotations

from collections.abc import Callable, Iterator
from dataclasses import dataclass

READ = 8192
ENOUGH = 4096
MOST_READS = 16

BITRATES = {
    True: (32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320),
    False: (8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160),
}
RATES = {3: (44100, 48000, 32000), 2: (22050, 24000, 16000), 0: (11025, 12000, 8000)}
LAYER_3 = 1
MONO = 3
VBRI_OFFSET = 36


@dataclass(frozen=True)
class Frame:
    bitrate: int
    rate: int
    samples: int
    length: int
    tag_offset: int


@dataclass(frozen=True)
class Audio:
    constant: bool
    length: int | None


def tag_length(data: bytes) -> int:
    if data[:3] != b"ID3" or len(data) < 10:
        return 0
    size = 0
    for byte in data[6:10]:
        size = size << 7 | byte & 0x7F
    return 10 + size + (10 if data[5] & 0x10 else 0)


def find_audio(read: Callable[[int], tuple[bytes, int]]) -> tuple[int, int, bytes]:
    start = 0
    data, size = read(start)
    for _ in range(MOST_READS):
        skipped = 0
        while skipped < len(data):
            step = tag_length(data[skipped:]) or len(data) - skipped - len(data[skipped:].lstrip(b"\0"))
            if not step:
                break
            skipped += step
        if len(data) - skipped >= ENOUGH or start + max(skipped, len(data)) >= size:
            return start + skipped, size, data[skipped:]
        start += skipped
        data, _ = read(start)
    return start, size, data


def frame(data: bytes, at: int) -> Frame | None:
    if at < 0 or at + 4 > len(data) or data[at] != 0xFF or data[at + 1] & 0xE0 != 0xE0:
        return None
    version, layer = data[at + 1] >> 3 & 3, data[at + 1] >> 1 & 3
    bitrate, rate = data[at + 2] >> 4, data[at + 2] >> 2 & 3
    if version not in RATES or layer != LAYER_3 or bitrate in (0, 15) or rate == 3:
        return None
    first = version == 3
    mono = data[at + 3] >> 6 == MONO
    checked = not data[at + 1] & 1
    bits, hertz = BITRATES[first][bitrate - 1] * 1000, RATES[version][rate]
    samples = 1152 if first else 576
    side = (17 if mono else 32) if first else (9 if mono else 17)
    return Frame(
        bitrate=bits,
        rate=hertz,
        samples=samples,
        length=samples // 8 * bits // hertz + (data[at + 2] >> 1 & 1),
        tag_offset=4 + side + (2 if checked else 0),
    )


def first_frame(data: bytes) -> int | None:
    for at in range(len(data)):
        found = frame(data, at)
        following = found and frame(data, at + found.length)
        if following and following.rate == found.rate:
            return at
    return None


def frames(data: bytes, at: int) -> Iterator[Frame]:
    while found := frame(data, at):
        yield found
        at += found.length


def header(data: bytes, at: int, first: Frame) -> tuple[str, int | None] | None:
    end = at + first.length
    if data[at + VBRI_OFFSET:at + VBRI_OFFSET + 4] == b"VBRI":
        count = at + VBRI_OFFSET + 14
        return "VBRI", int.from_bytes(data[count:count + 4], "big")
    for name in ("Xing", "Info"):
        place = at + first.tag_offset
        if data[place:place + 4] != name.encode():
            place = data.find(name.encode(), at + 4, end)
        if place >= 0:
            has_count = data[place + 7] & 1
            return name, int.from_bytes(data[place + 8:place + 12], "big") if has_count else None
    return None


def describe(start: int, size: int, data: bytes) -> Audio:
    at = first_frame(data)
    if at is None:
        return Audio(constant=False, length=None)
    first = frame(data, at)
    found = header(data, at, first)
    counted = round(found[1] * first.samples * 1000 / first.rate) if found and found[1] else None
    if found and found[0] != "Info":
        return Audio(constant=False, length=counted)
    if found:
        at += first.length
    read = list(frames(data, at))
    reached = at + sum(item.length for item in read)
    bitrates = {item.bitrate for item in read}
    if len(read) < 3 or len(bitrates) != 1 or reached < min(len(data) - 3, size - start - 128):
        return Audio(constant=False, length=None)
    return Audio(constant=True, length=counted or round((size - start - at) * 8000 / bitrates.pop()))
