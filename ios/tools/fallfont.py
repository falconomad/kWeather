"""Makes the fonts that let the weather move in the widgets: KWRain, KWSnow and KWCalm. Run: python3 fallfont.py (needs fontTools).

A clock in this font shows nothing, but it moves what stands behind it in the same line, a little with every second, and
after a few minutes it starts again. Fonts for handwriting join their letters in the same way. Many clocks in one line,
each a moment later than the one before, add up to many small steps. The letters are tall patterns that repeat after
exactly that way, so the jump back can't be seen.

  KWRain   r rain, w slanted stripes: what they uncover of a level line runs sideways, as wind
  KWSnow   s flakes
  KWCalm   moves up, and slowly. b slanted bands for mist, sunlight and stars that twinkle

See Falling.swift."""
import math
from pathlib import Path
from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

EM = 1200
# How far a clock moves in a second, in units (up if negative), and after how many minutes it starts again: 1, 2, 5 or 10.
# Falling.swift needs the same minutes. The pattern is as high as the whole way.
RAIN, SNOW, CALM = (9, 5), (6, 5), (-5, 5)
UP, DOWN = 3, 4                 # em of rain above and below the line
OUT = Path(__file__).parent.parent / "kWeatherWidgets/Fonts"
DIGITS = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]


def way(speed):
    return abs(speed[0]) * speed[1] * 60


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
    """Thin long lines that get thinner towards both ends. One em, about 100 points, is the width.
    A line that moves along itself shows a step only at its ends, and these are almost nothing."""
    pen, p, count = TTGlyphPen(None), EM / 100, 14
    for row in range(-3, 3):
        for i in range(count):
            x, y = (i * 5 % count + 0.2 + 0.6 * noise(i, 5)) / count * EM, (row + (i + 0.2 + 0.6 * noise(i, 1)) / count) * way(RAIN)
            half, r = (11 + 5 * noise(i, 3)) * p, 0.55 * p
            if y - half < -DOWN * EM or y + half > UP * EM: continue
            for j, (across, along) in enumerate([(0, -1), (-1, -0.2), (-1, 0.1), (0, 1), (1, 0.1), (1, -0.2)]):
                (pen.lineTo if j else pen.moveTo)((round(x + across * r), round(y + along * half)))
            pen.closePath()
    return pen.glyph()


def snow():
    """Flakes. One em is about 75 points, and two em are the width."""
    pen, p = TTGlyphPen(None), EM / 75
    for row in range(-4, 3):
        for i in range(15):
            y, r = (row + (i * 0.618 + 0.25 * noise(i, 5)) % 1) * way(SNOW), (1 + 1.3 * noise(i, 1)) * p
            if y - r < -DOWN * EM or y + r > UP * EM: continue
            oval(pen, (i + 0.1 + 0.8 * noise(i, 3)) / 15 * 2 * EM, y, r)
    return pen.glyph()


def cut(shape, edge, side):
    """What is left of a shape above a height, or below it if the side is -1."""
    left = []
    for (x, y), (u, v) in zip(shape, shape[1:] + shape[:1]):
        if (y - edge) * side >= 0: left.append((x, y))
        if (y - edge) * (v - edge) < 0: left.append((x + (u - x) * (edge - y) / (v - y), edge))
    return left


def stripes(high, slope, parts):
    """Slanted stripes from the left to the right edge. Every part: where it begins and how high it is, in parts of the pattern."""
    pen = TTGlyphPen(None)
    for row in range(-8, 8):
        for start, size in parts:
            low, top = (row + start) * high, (row + start + size) * high
            shape = [(0, low), (0, top), (EM, top + slope * EM), (EM, low + slope * EM)]
            for edge, side in ((-DOWN * EM, 1), (UP * EM, -1)): shape = cut(shape, edge, side)
            for i, (x, y) in enumerate(shape): (pen.lineTo if i else pen.moveTo)((round(x), round(y)))
            if shape: pen.closePath()
    return pen.glyph()


def make(name, letters, wide, speed):
    glyphs = {".notdef": TTGlyphPen(None).glyph(), "space": TTGlyphPen(None).glyph(), "colon": TTGlyphPen(None).glyph()}
    glyphs |= letters
    for n in DIGITS:
        glyphs |= {n: TTGlyphPen(None).glyph(), n + ".ten": TTGlyphPen(None).glyph(), n + ".unit": TTGlyphPen(None).glyph(), n + ".minute": TTGlyphPen(None).glyph()}
    widths = {n: (wide * EM if n in letters else 0) for n in glyphs}

    fb = FontBuilder(EM, isTTF=True)
    fb.setupGlyphOrder(list(glyphs))
    fb.setupCharacterMap({32: "space", 58: "colon", **{ord(n): n for n in letters}} | {48 + i: n for i, n in enumerate(DIGITS)})
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({n: (w, getattr(fb.font["glyf"][n], "xMin", 0) or 0) for n, w in widths.items()})
    fb.setupHorizontalHeader(ascent=UP * EM, descent=-DOWN * EM)
    fb.setupNameTable({"familyName": name, "styleName": "Regular", "psName": name + "-Regular", "fullName": name + " Regular", "uniqueFontIdentifier": name + "-Regular"})
    fb.setupOS2(sTypoAscender=UP * EM, sTypoDescender=-DOWN * EM, sTypoLineGap=0, usWinAscent=UP * EM, usWinDescent=DOWN * EM)
    fb.setupPost()
    second, minutes = speed
    fea = "@D = [" + " ".join(DIGITS) + "];\n@T = [" + " ".join(n + ".ten" for n in DIGITS) + "];\n@U = [" + " ".join(n + ".unit" for n in DIGITS) + "];\n@M = [" + " ".join(n + ".minute" for n in DIGITS) + "];\n"
    fea += """
lookup TEN { sub @D by @T; } TEN;
lookup UNIT { sub @D by @U; } UNIT;
lookup MINUTE { sub @D by @M; } MINUTE;
feature ccmp {
    # The digit before the seconds. Before another colon it is an hour.
    lookup MINUTES { ignore sub @D' colon @D @D colon; sub @D' lookup MINUTE colon @D @D; } MINUTES;
    # The last two digits are the seconds. Two digits before another colon are minutes.
    lookup SECONDS { ignore sub colon @D' @D colon; sub colon @D' lookup TEN @D; } SECONDS;
    lookup UNITS { sub @T @D' lookup UNIT; } UNITS;
} ccmp;
"""
    # Half the way higher, so that many clocks together stay near the line.
    fea += "feature curs {\n" + "".join(f"    pos cursive {n} <anchor 0 0> <anchor 0 0>;\n" for n in ["colon", *letters] + DIGITS)
    for i, n in enumerate(DIGITS):
        fea += f"    pos cursive {n}.ten <anchor 0 0> <anchor 0 {30 * minutes * second - 10 * i * second}>;\n    pos cursive {n}.unit <anchor 0 0> <anchor 0 {-i * second}>;\n"
        fea += f"    pos cursive {n}.minute <anchor 0 0> <anchor 0 {-(i % minutes) * 60 * second}>;\n"
    addOpenTypeFeaturesFromString(fb.font, fea + "} curs;\n")
    fb.save(OUT / f"{name}-Regular.ttf")


make("KWRain", {"r": rain(), "w": stripes(way(RAIN), 1, [(0, 0.13), (0.36, 0.09), (0.66, 0.11)])}, 1, RAIN)
make("KWSnow", {"s": snow()}, 2, SNOW)
make("KWCalm", {"b": stripes(way(CALM), -1, [(0, 0.28), (0.5, 0.24)])}, 1, CALM)
