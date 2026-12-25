import unittest

import audio_files as af

MPEG_1, MPEG_2, MPEG_25 = 0xFB, 0xF3, 0xE3


def sound(version=MPEG_1, bitrate=9, mono=False, name=b"", at=0, count=None, padding=0):
    head = bytes([0xFF, version, bitrate << 4 | padding << 1, 0xC0 if mono else 0])
    length = af.frame(head, 0).length
    body = bytearray(head + bytes(length - 4))
    if name == b"VBRI":
        body[at:at + 18] = name + bytes(10) + (count or 0).to_bytes(4, "big")
    elif name:
        body[at:at + 12] = name + (0 if count is None else 1).to_bytes(4, "big") + (count or 0).to_bytes(4, "big")
    return bytes(body)


def tag(length, footer=False):
    size = bytes(length >> shift & 0x7F for shift in (21, 14, 7, 0))
    return b"ID3\4\0" + bytes([0x10 if footer else 0]) + size + b"\xff" * length + (b"3DI" + bytes(7) if footer else b"")


def describe(data):
    reads = []

    def read(start):
        reads.append(start)
        return data[start:start + af.READ], len(data)

    return af.describe(*af.find_audio(read)), reads


class HeaderTests(unittest.TestCase):
    def test_xing_and_info_at_the_place_of_each_version_and_channel_count(self):
        for version, mono, at in (
            (MPEG_1, False, 36), (MPEG_1, True, 21), (MPEG_2, False, 21), (MPEG_2, True, 13), (MPEG_25, True, 13),
        ):
            with self.subTest(version=version, mono=mono):
                rest = sound(version, mono=mono) * 50
                self.assertEqual(af.frame(rest, 0).tag_offset, at)
                self.assertFalse(describe(sound(version, mono=mono, name=b"Xing", at=at) + rest)[0].constant)
                self.assertTrue(describe(sound(version, mono=mono, name=b"Info", at=at) + rest)[0].constant)

    def test_a_header_after_a_checksum(self):
        first = sound(MPEG_1 - 1, name=b"Xing", at=38)
        self.assertFalse(describe(first + sound(MPEG_1 - 1) * 50)[0].constant)

    def test_vbri_is_variable(self):
        for version in (MPEG_1, MPEG_2):
            for mono in (False, True):
                first = sound(version, mono=mono, name=b"VBRI", at=36, count=1000)
                audio = describe(first + sound(version, mono=mono) * 50)[0]
                samples, rate = (1152, 44100) if version == MPEG_1 else (576, 22050)
                self.assertEqual(audio, af.Audio(False, round(1_000_000 * samples / rate)))

    def test_the_length_of_a_variable_file_comes_from_its_frame_count(self):
        rest = sound() * 50
        self.assertEqual(describe(sound(name=b"Xing", at=36, count=38281) + rest)[0], af.Audio(False, 999993))
        self.assertEqual(describe(sound(name=b"Xing", at=36) + rest)[0], af.Audio(False, None))

    def test_a_count_in_an_info_header_is_the_length_the_player_reports(self):
        rest = sound() * 50
        self.assertEqual(describe(sound(name=b"Info", at=36, count=38281) + rest)[0], af.Audio(True, 999993))
        self.assertEqual(describe(sound(name=b"Info", at=36) + rest)[0], describe(rest)[0])

    def test_info_before_frames_of_different_bitrates_is_variable(self):
        first = sound(name=b"Info", at=36)
        self.assertFalse(describe(first + sound() * 3 + sound(bitrate=10) * 30)[0].constant)

    def test_info_in_a_frame_of_another_bitrate_is_constant(self):
        self.assertTrue(describe(sound(bitrate=5, name=b"Info", at=36) + sound() * 50)[0].constant)


class BitrateTests(unittest.TestCase):
    def test_equal_frames_are_constant_and_the_size_gives_the_length(self):
        padded = sound(padding=0) + sound(padding=1) * 24
        audio = describe(padded * 40)[0]
        self.assertTrue(audio.constant)
        self.assertAlmostEqual(audio.length, 1000 * 1152 / 44.1, delta=30)

    def test_different_bitrates_are_variable(self):
        self.assertFalse(describe(sound() * 4 + sound(bitrate=5) * 50)[0].constant)

    def test_what_cannot_be_read_is_variable(self):
        for data in (b"", b"\x01" * 20000, sound() * 2, sound() * 4 + b"\x01" * 20000, bytes(20000)):
            self.assertEqual(describe(data)[0], af.Audio(False, None))


class StartTests(unittest.TestCase):
    def test_a_tag_longer_than_the_first_bytes_is_skipped_by_a_second_read(self):
        audio, reads = describe(tag(58937) + sound() * 50)
        self.assertTrue(audio.constant)
        self.assertEqual(reads, [0, 58947])

    def test_a_short_tag_needs_no_second_read(self):
        audio, reads = describe(tag(300, footer=True) + sound() * 50)
        self.assertTrue(audio.constant)
        self.assertEqual(reads, [0])

    def test_a_tag_is_not_part_of_the_length(self):
        plain = describe(sound() * 50)[0]
        self.assertEqual(describe(tag(9000) + tag(200) + sound() * 50)[0], plain)
        self.assertEqual(describe(tag(300, footer=True) + sound() * 50)[0], plain)

    def test_zeros_before_the_sound_are_skipped(self):
        self.assertEqual(describe(bytes(20000) + sound() * 50)[0], describe(sound() * 50)[0])

    def test_a_header_behind_a_long_tag_is_found(self):
        self.assertFalse(describe(tag(58937) + sound(name=b"Xing", at=36) + sound() * 50)[0].constant)


if __name__ == "__main__":
    unittest.main()
