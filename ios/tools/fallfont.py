"""Makes KWRain-Regular.ttf and KWSnow-Regular.ttf, the fonts that let rain and snow fall in the widgets. Run: python3 fallfont.py (needs fontTools).

A clock in this font shows nothing, but it lowers what stands behind it in the same line, a little with every second,
and at the full minute it starts again. Fonts for handwriting join their letters in the same way. Many clocks in one line,
each a moment later than the one before, add up to many small steps. The letters r and s are rain and snow that repeat
after exactly that way, so the jump back at the full minute can't be seen. See Falling.swift."""
import math
from pathlib import Path
from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

EM = 1200
# How far a clock moves in a minute, in units, and how high the pattern is. A second must be a whole number of units.
RAIN, SNOW = 1980, 1320
UP, DOWN = 3, 4                 # em of rain above and below the line
OUT = Path(__file__).parent.parent / "kWeatherWidgets/Fonts"
DIGITS = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]


def noise(i, k):
    v = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
    return v - math.floor(v)


def oval(pen, x, y, r):
    """A circle of eight curves."""
    k = 1 / math.cos(math.pi / 8)
    pen.moveTo((round(x + r), round(y)))
    for i in range(8):
        m, e = -(i + 0.5) * math.pi / 4, -(i + 1) * math.pi / 4
        pen.qCurveTo((round(x + r * k * math.cos(m)), round(y + r * k * math.sin(m))), (round(x + r * math.cos(e)), round(y + r * math.sin(e))))
    pen.closePath()


def rain():
    """Thin lines. One em, about 100 points, is the width."""
    pen, p = TTGlyphPen(None), EM / 100
    for row in range(-3, 2):
        for i in range(15):
            x, y = (i * 4 % 15 + 0.2 + 0.6 * noise(i, 5)) / 15 * EM, (row + (i + 0.2 + 0.6 * noise(i, 1)) / 15) * RAIN
            half, r = (4 + 2.4 * noise(i, 3)) * p, 0.5 * p
            if y - half < -DOWN * EM or y + half > UP * EM: continue
            pen.moveTo((round(x - r), round(y - half)))
            pen.lineTo((round(x - r), round(y + half)))
            pen.lineTo((round(x + r), round(y + half)))
            pen.lineTo((round(x + r), round(y - half)))
            pen.closePath()
    return pen.glyph()


def snow():
    """Flakes. One em is about 75 points, and two em are the width."""
    pen, p = TTGlyphPen(None), EM / 75
    for row in range(-4, 3):
        for i in range(15):
            y, r = (row + (i * 0.618 + 0.25 * noise(i, 5)) % 1) * SNOW, (1 + 1.3 * noise(i, 1)) * p
            if y - r < -DOWN * EM or y + r > UP * EM: continue
            oval(pen, (i + 0.1 + 0.8 * noise(i, 3)) / 15 * 2 * EM, y, r)
    return pen.glyph()


def make(name, letter, strip, wide, minute):
    glyphs = {".notdef": TTGlyphPen(None).glyph(), "space": TTGlyphPen(None).glyph(), "colon": TTGlyphPen(None).glyph()}
    glyphs[letter] = strip
    for n in DIGITS:
        glyphs |= {n: TTGlyphPen(None).glyph(), n + ".ten": TTGlyphPen(None).glyph(), n + ".unit": TTGlyphPen(None).glyph()}
    widths = {n: (wide * EM if n == letter else 0) for n in glyphs}

    fb = FontBuilder(EM, isTTF=True)
    fb.setupGlyphOrder(list(glyphs))
    fb.setupCharacterMap({32: "space", 58: "colon", ord(letter): letter} | {48 + i: n for i, n in enumerate(DIGITS)})
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({n: (w, getattr(fb.font["glyf"][n], "xMin", 0) or 0) for n, w in widths.items()})
    fb.setupHorizontalHeader(ascent=UP * EM, descent=-DOWN * EM)
    fb.setupNameTable({"familyName": name, "styleName": "Regular", "psName": name + "-Regular", "fullName": name + " Regular", "uniqueFontIdentifier": name + "-Regular"})
    fb.setupOS2(sTypoAscender=UP * EM, sTypoDescender=-DOWN * EM, sTypoLineGap=0, usWinAscent=UP * EM, usWinDescent=DOWN * EM)
    fb.setupPost()
    second = minute // 60
    fea = "@D = [" + " ".join(DIGITS) + "];\n@T = [" + " ".join(n + ".ten" for n in DIGITS) + "];\n@U = [" + " ".join(n + ".unit" for n in DIGITS) + "];\n"
    fea += """
lookup TEN { sub @D by @T; } TEN;
lookup UNIT { sub @D by @U; } UNIT;
feature ccmp {
    # The last two digits are the seconds. Two digits before another colon are minutes.
    lookup SECONDS { ignore sub colon @D' @D colon; sub colon @D' lookup TEN @D; } SECONDS;
    lookup UNITS { sub @T @D' lookup UNIT; } UNITS;
} ccmp;
"""
    # Half the way higher, so that many clocks together stay near the line.
    fea += "feature curs {\n" + "".join(f"    pos cursive {n} <anchor 0 0> <anchor 0 0>;\n" for n in ["colon", letter] + DIGITS)
    for i, n in enumerate(DIGITS):
        fea += f"    pos cursive {n}.ten <anchor 0 0> <anchor 0 {minute // 2 - 10 * i * second}>;\n    pos cursive {n}.unit <anchor 0 0> <anchor 0 {-i * second}>;\n"
    addOpenTypeFeaturesFromString(fb.font, fea + "} curs;\n")
    fb.save(OUT / f"{name}-Regular.ttf")


make("KWRain", "r", rain(), 1, RAIN)
make("KWSnow", "s", snow(), 2, SNOW)
