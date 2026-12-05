"""Every line of the World of Commodore slides fits where slides.s draws it.

The limits are slides.s's layout, in pixels: a title starts at x 32 and must
leave the slide counter, right-aligned at 608, its room (470); a bullet's
text starts at 56 and ends by 608 (552); a panel line is centred in a
576-pixel panel with a margin (556); a plain line runs from 32 to 608 (576).
"""

import pytest
from amiga_env import font
from conftest import REPO

SLIDES = REPO / "examples" / "woc-slides"
FONTS = SLIDES / "fonts"
BOLD, REGULAR = "AtkinsonHyperlegible-Bold.ttf", "AtkinsonHyperlegible-Regular.ttf"
# prefix: (kind, face, size, limit); "" is a plain line
KINDS = {
    "# ": ("title", BOLD, 32, 470),
    "* ": ("bullet", REGULAR, 21, 552),
    "! ": ("panel", BOLD, 27, 556),
    "": ("plain", REGULAR, 21, 576),
}


@pytest.fixture(scope="module")
def advances():
    faces = {(face, size) for _, face, size, _ in KINDS.values()}
    return {key: font.build(FONTS / key[0], key[1]).advances for key in faces}


def _lines():
    text = (SLIDES / "slides.txt").read_text(encoding="ascii")
    return [line for line in text.rstrip("\0\n").splitlines() if line]


def _kind(line: str) -> tuple[str, str]:
    prefix = line[:2] if line[:2] in KINDS else ""
    return prefix, line[len(prefix) :]


def test_there_are_slides():
    assert any(line.startswith("# ") for line in _lines())


@pytest.mark.parametrize("line", _lines())
def test_each_line_fits_its_width(line, advances):
    prefix, text = _kind(line)
    kind, face, size, limit = KINDS[prefix]

    width = font.text_width(text, advances[(face, size)])

    assert width <= limit, f"{kind} line is {width} px, over {limit}: {line}"
