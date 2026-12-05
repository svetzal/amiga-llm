"""Convert a TrueType font into a 2-bit anti-aliased planar glyph set.

`amiga-env font SOURCE.ttf SIZE OUT.fnt` renders the printable ASCII
characters (32 to 126) at SIZE pixels and writes a file a 68000 program
includes with INCBIN. Every value is big-endian:

    word height, word first character (32), word count (95)
    count x { long offset from the file start, word words per row,
              word advance, word x offset }
    glyph data: rows x words x (level bit 0 word, level bit 1 word)

The height is the font's ascent plus descent; each glyph has that many
rows, drawn with its baseline where Pillow puts it for the "la" anchor.
Coverage 0 to 255 is quantised to levels 0 to 3. The program ORs the two
level bits into planes 0 and 1 and makes the ink mask (L0 | L1) itself. A
glyph with no ink (the space) has 0 words and no data; its advance still
counts. The x offset is the glyph's left overhang (0 or less): the program
starts drawing that many pixels left of the pen.

The rendering is Pillow's FreeType rasteriser, so a different FreeType can
move a pixel. The advances, which layout checks use, are whole pixels.
"""

import struct
from collections.abc import Mapping
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FIRST, COUNT = 32, 95
HEADER = ">HHH"
ENTRY = ">lHHh"
TABLE = struct.calcsize(HEADER) + COUNT * struct.calcsize(ENTRY)
LEVELS = 3  # the highest coverage level, two bits


@dataclass(frozen=True)
class GlyphSet:
    data: bytes  # the .fnt file
    height: int
    advances: Mapping[int, int]  # character code to advance in pixels


def level(coverage: int) -> int:
    """Coverage 0 to 255 as a level 0 to 3."""
    return round(coverage * LEVELS / 255)


def pack_rows(coverage: bytes, words: int, height: int) -> bytes:
    """A glyph's planar data from its coverage, one byte a pixel, rows of
    `words` x 16 pixels: per row and word, the level bit 0 word, then bit 1."""
    width = words * 16
    if len(coverage) != width * height:
        raise ValueError(f"{len(coverage)} coverage bytes is not {width} x {height}")
    out = bytearray()
    for y in range(height):
        for word in range(words):
            low = high = 0
            for bit in range(16):
                found = level(coverage[y * width + word * 16 + bit])
                if found & 1:
                    low |= 0x8000 >> bit
                if found & 2:
                    high |= 0x8000 >> bit
            out += struct.pack(">HH", low, high)
    return bytes(out)


def table(height: int, entries: list[tuple[int, int, int, int]]) -> bytes:
    """The header and the glyph table: (offset, words, advance, x offset) a glyph."""
    out = struct.pack(HEADER, height, FIRST, COUNT)
    for entry in entries:
        out += struct.pack(ENTRY, *entry)
    return out


def text_width(text: str, advances: Mapping[int, int]) -> int:
    """Pixels the pen moves drawing text, as the program adds the advances."""
    return sum(advances[ord(c)] for c in text)


def build(source: Path, size: int) -> GlyphSet:
    """Render the font at `size` pixels into a glyph set."""
    if size < 1:
        raise SystemExit(f"a font size is a whole number of pixels, at least 1, not {size}")
    try:
        face = ImageFont.truetype(str(source), size)
    except OSError as error:
        raise SystemExit(f"cannot read {source} as a TrueType font: {error}") from error
    ascent, descent = face.getmetrics()
    height = ascent + descent
    entries, data, advances = [], bytearray(), {}
    for code in range(FIRST, FIRST + COUNT):
        char = chr(code)
        advances[code] = round(face.getlength(char))
        left, _, right, _ = face.getbbox(char, anchor="la")
        xoff = min(left, 0)
        width = max(right - xoff, 0) if char != " " else 0
        words = (width + 15) // 16
        entries.append((TABLE + len(data), words, advances[code], xoff))
        if words:
            data += pack_rows(_coverage(face, char, words * 16, height, xoff), words, height)
    return GlyphSet(table(height, entries) + bytes(data), height, advances)


def _coverage(face: ImageFont.FreeTypeFont, char: str, width: int, height: int, xoff: int):
    image = Image.new("L", (width, height), 0)
    ImageDraw.Draw(image).text((-xoff, 0), char, font=face, fill=255, anchor="la")
    return image.tobytes()


def write(source: Path, size: int, out: Path) -> GlyphSet:
    glyphs = build(source, size)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(glyphs.data)
    print(f"Wrote {out}: {source.name} {size} px, height {glyphs.height}, {len(glyphs.data)} bytes")
    return glyphs
