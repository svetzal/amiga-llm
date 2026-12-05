"""Converting a TrueType font into the 2-bit planar glyph set a 68000 program
includes."""

import struct

import pytest
from amiga_env import cli, font
from conftest import REPO

BOLD = REPO / "examples" / "woc-slides" / "fonts" / "AtkinsonHyperlegible-Bold.ttf"


def _glyph(data: bytes, code: int) -> tuple[int, int, int, int]:
    """(offset, words, advance, x offset) of a character in a .fnt file."""
    at = struct.calcsize(font.HEADER) + (code - font.FIRST) * struct.calcsize(font.ENTRY)
    return struct.unpack_from(font.ENTRY, data, at)


class TestPacking:
    @pytest.mark.parametrize(
        ("coverage", "expected"), [(0, 0), (42, 0), (43, 1), (127, 1), (128, 2), (212, 2), (255, 3)]
    )
    def test_coverage_is_quantised_to_four_levels(self, coverage, expected):
        assert font.level(coverage) == expected

    def test_each_row_and_word_holds_the_low_level_bit_then_the_high_one(self):
        coverage = bytes([255, 170, 85, 0] + [0] * 12 + [0] * 15 + [255])

        packed = font.pack_rows(coverage, words=1, height=2)

        assert packed == struct.pack(">HHHH", 0b1010 << 12, 0b1100 << 12, 0x0001, 0x0001)

    def test_coverage_of_the_wrong_size_is_refused(self):
        with pytest.raises(ValueError, match="not 16 x 2"):
            font.pack_rows(bytes(31), words=1, height=2)

    def test_the_header_and_table_are_big_endian_words_and_a_long_offset(self):
        assert font.table(9, [(956, 1, 8, -1)]) == bytes.fromhex(
            "0009 0020 005f 000003bc 0001 0008 ffff"
        )


@pytest.fixture(scope="module")
def bold():
    return font.build(BOLD, 32)


class TestConverting:
    def test_the_header_names_95_characters_from_space(self, bold):
        assert struct.unpack_from(font.HEADER, bold.data) == (bold.height, 32, 95)

    def test_the_space_has_no_ink_but_moves_the_pen(self, bold):
        offset, words, advance, _ = _glyph(bold.data, ord(" "))

        assert words == 0
        assert advance == bold.advances[ord(" ")] > 0
        assert offset == _glyph(bold.data, ord("!"))[0]

    def test_glyph_data_follows_the_table_back_to_back_to_the_end(self, bold):
        end = font.TABLE
        for code in range(font.FIRST, font.FIRST + font.COUNT):
            offset, words, _, xoff = _glyph(bold.data, code)
            assert offset == end
            assert xoff <= 0
            end += bold.height * words * 4

        assert end == len(bold.data)

    def test_a_wide_glyph_takes_more_than_one_word_a_row(self, bold):
        assert _glyph(bold.data, ord("W"))[1] == 2

    def test_text_width_adds_the_advances(self, bold):
        expected = bold.advances[ord("H")] + bold.advances[ord("i")]

        assert font.text_width("Hi", bold.advances) == expected

    def test_a_size_below_one_pixel_is_refused(self):
        with pytest.raises(SystemExit, match="at least 1"):
            font.build(BOLD, 0)

    def test_a_file_that_is_not_a_font_is_named(self, tmp_path):
        (tmp_path / "x.ttf").write_text("not a font")

        with pytest.raises(SystemExit, match="x.ttf as a TrueType font"):
            font.build(tmp_path / "x.ttf", 12)

    def test_the_command_writes_the_file(self, tmp_path):
        out = tmp_path / "fonts" / "title.fnt"

        cli.main(["font", str(BOLD), "32", str(out)])

        assert out.read_bytes() == font.build(BOLD, 32).data
