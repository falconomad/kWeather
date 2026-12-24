"""Makes what moves around the characters of the widgets: rain, snow, wind, mist, light in the rays of the sun and stars
that twinkle. They are vector drawings that move by themselves, one kind of shape each.
Android moves them on its drawing thread, in step with the screen, and stops when the widget is out of sight.
Run it in this folder: python3 fall.py. The iPhone app draws the same idea in Falling.swift."""
import math
import re
from pathlib import Path

HERE = Path(__file__).parent
RES = HERE.parent / "app/src/main/res"
NOTE = '<?xml version="1.0" encoding="utf-8"?>\n<!-- Made by tools/fall.py. -->\n'
# Under a dark and a bright sky. Without a dark one there is a single layout.
DARK = {"rain": "#8CFFFFFF", "snow": "#D9FFFFFF", "wind": "#99FFFFFF", "mist": "#66FFFFFF"}
BRIGHT = {"rain": "#992F78C4", "snow": "#D94A8BD0", "wind": "#802F78C4", "mist": "#BFFFFFFF", "stars": "#FFFFFFFF", "light": "#99FFF7CC", "heat": "#66FFF7CC"}


def noise(i, k):
    v = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
    return v - math.floor(v)


def sway(left, right, time):
    """To and fro."""
    return (f'                <objectAnimator android:propertyName="translateX" android:valueFrom="{left:.1f}" android:valueTo="{right:.1f}" android:valueType="floatType"\n'
            f'                    android:duration="{time}" android:repeatCount="infinite" android:repeatMode="reverse"\n'
            f'                    android:interpolator="@android:interpolator/accelerate_decelerate" />\n')


def round_trip(value, points, time, phase):
    """A line through (moment, value) that begins again and again. It starts in the middle, at the phase, so that the sky is never empty."""
    def at(t):
        for (a, u), (b, v) in zip(points, points[1:]):
            if a <= t <= b:
                return u + (v - u) * (t - a) / (b - a)
    phase = min(max(phase, 0.004), 0.996)
    # The jump back to the start is a very short piece of the line. Nothing can be seen at that moment.
    line = [(0, at(phase))] + [(t - phase, v) for t, v in points if t > phase] + [(t - phase + 1.001, v) for t, v in points if t < phase - 0.001] + [(1, at(phase))]
    keys = "".join(f'                        <keyframe android:fraction="{t:.4f}" android:value="{v:.2f}" />\n' for t, v in line)
    return (f'                <objectAnimator android:duration="{time}" android:repeatCount="infinite" android:interpolator="@android:interpolator/linear">\n'
            f'                    <propertyValuesHolder android:propertyName="{value}" android:valueType="floatType">\n{keys}'
            f'                    </propertyValuesHolder>\n                </objectAnimator>\n')


def write(name, kind, width, height, shapes, size=None):
    """Every shape: where it stands, its outline, and the movements of its place and of its opacity."""
    groups = targets = ""
    for i, (x, y, outline, places, fades) in enumerate(shapes):
        groups += (f'            <group android:name="g{i}" android:translateX="{x:.1f}" android:translateY="{y:.1f}">\n'
                   f'                <path android:name="p{i}" android:fillAlpha="0" android:fillColor="#FFFFFF" android:pathData="{outline}" />\n            </group>\n')
        for target, moves in ((f"g{i}", places), (f"p{i}", fades)):
            if not moves: continue
            targets += f'    <target android:name="{target}">\n        <aapt:attr name="android:animation">\n            <set>\n' + moves + '            </set>\n        </aapt:attr>\n    </target>\n'
    (RES / f"drawable/move_fall_{name}.xml").write_text(
        NOTE + '<animated-vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt">\n'
        '    <aapt:attr name="android:drawable">\n'
        f'        <vector android:width="{width:.2f}dp" android:height="{height:.2f}dp" android:viewportWidth="{width:.2f}" android:viewportHeight="{height:.2f}">\n'
        + groups + '        </vector>\n    </aapt:attr>\n' + targets + '</animated-vector>\n')
    place = f"{size}dp" if size else "match_parent"
    for end, tint in (("", BRIGHT[kind]), ("_dark", DARK.get(kind))):
        if not tint: continue
        (RES / f"layout/fall_{name}{end}.xml").write_text(NOTE + f'''<ProgressBar xmlns:android="http://schemas.android.com/apk/res/android"
    style="@style/Character"
    android:layout_width="{place}"
    android:layout_height="{place}"
    android:indeterminateDrawable="@drawable/move_fall_{name}"
    android:indeterminateTint="{tint}"
    android:indeterminateTintMode="multiply" />
''')


def place_of(cast):
    """The part of the stage that a character covers, in percent: left, top, width, height."""
    return (float(v) * 100 for v in re.search(
        rf"^\s*{cast.upper()}\(.*?([\d.]+)f, ([\d.]+)f, ([\d.]+)f, ([\d.]+)f\)", (HERE.parent / "app/src/main/java/com/falconomad/kweather/Cast.java").read_text(), re.M).groups())


def rain(name, count, time):
    """Thin lines from the cloud to where the ground would be. The drawing covers the same part of the stage as the character."""
    left, top, width, height = place_of(name)
    high, low = 32 - top, min(97 - top, height) - 6
    shapes = []
    for i in range(count):
        x = 22 - left + (i + 0.2 + 0.6 * noise(i, 1)) / count * 60
        half, whole = 3 + 2 * noise(i, 3), round(time * (0.92 + 0.16 * noise(i, 4)))
        phase = i * 0.618 % 1
        outline = f"M-0.5,{-half:.1f}a0.5,0.5 0 0 1 1,0V{half:.1f}a0.5,0.5 0 0 1 -1,0Z"
        shapes.append((x, high, outline, round_trip("translateY", [(0, high), (1, low)], whole, phase),
                       round_trip("fillAlpha", [(0, 0), (0.05, 0), (0.12, 1), (0.6, 1), (0.95, 0), (1, 0)], whole, phase)))
    write(name, "rain", width, height, shapes)


def snow(name, width, height, count, size=None):
    """Flakes that sink slowly and sway a little."""
    shapes = []
    for i in range(count):
        near = noise(i, 1)
        x, r = (i * 0.618 + 0.1 * noise(i, 3)) % 1 * width, 1.1 + 1.2 * near
        whole = round(height / (18 + 10 * near) * 1000)
        side = (5 + 4 * noise(i, 4)) * (-1) ** i
        outline = f"M{-r:.1f},0a{r:.1f},{r:.1f} 0 1 1 {2 * r:.1f},0a{r:.1f},{r:.1f} 0 1 1 {-2 * r:.1f},0Z"
        shapes.append((x, 0, outline, round_trip("translateY", [(0, -3), (1, height + 3)], whole, (i + noise(i, 2)) / count) + sway(x - side, x + side, round(1700 + 900 * noise(i, 5))),
                       round_trip("fillAlpha", [(0, 0), (0.02, 0), (0.12, 1), (0.75, 1), (0.98, 0), (1, 0)], whole, (i + noise(i, 2)) / count)))
    write(name, "snow", width, height, shapes, size)


def lines(name, kind, heights, length, thick, time):
    """Level lines that run to the right, two on every height. The drawing covers all the room around the character."""
    width, height, shapes, r = 165, 115, [], thick / 2
    for i in range(2 * len(heights)):
        long = length * (0.7 + 0.6 * noise(i, 1))
        outline = f"M0,{-r:.2f}h{long:.1f}a{r:.2f},{r:.2f} 0 0 1 0,{thick:.2f}h{-long:.1f}a{r:.2f},{r:.2f} 0 0 1 0,{-thick:.2f}Z"
        row, whole = i % len(heights), round(time * (0.92 + 0.16 * noise(i % len(heights), 4)))
        phase = (row * 0.618 + (i // len(heights)) * 0.5) % 1
        shapes.append((0, heights[row] * height, outline, round_trip("translateX", [(0, 2), (1, width - 2 - long)], whole, phase),
                       round_trip("fillAlpha", [(0, 0), (0.25, 1), (0.75, 1), (1, 0)], whole, phase)))
    write(name, kind, width, height, shapes)


def stars():
    """The same stars as in Falling.swift. One after the other gets dim for a moment."""
    width, height, shapes = 165, 115, []
    for i, (x, y, r) in enumerate([(0.06, 0.16, 1.1), (0.20, 0.04, 0.8), (0.40, 0.08, 1.0), (0.93, 0.44, 1.1), (0.03, 0.56, 0.9), (0.12, 0.86, 1.0), (0.88, 0.82, 0.8), (0.97, 0.68, 1.0), (0.62, 0.03, 0.8)]):
        outline = f"M{-r},0a{r},{r} 0 1 1 {2 * r},0a{r},{r} 0 1 1 {-2 * r},0Z"
        shapes.append((x * width, y * height, outline, "", round_trip("fillAlpha", [(0, 1), (0.55, 1), (0.7, 0.35), (0.8, 0.35), (1, 1)], round(6000 + 3000 * noise(i, 2)), i * 0.618 % 1)))
    write("stars", "stars", width, height, shapes)


def light(cast, kind, x, y, size, first=0, last=360, half=1.2):
    """Light that runs through the rays of the sun, as in the app: fourteen rays, every other one short."""
    left, top, width, height = place_of(cast)
    shapes = []
    for k in range(14):
        a = 90 + k * 360 / 14
        if not first <= a % 360 <= last and not first <= a % 360 - 360 <= last: continue
        near, far = 23.2 * size, (27.8 if k % 2 else 24.6) * size
        c, d, r = math.cos(math.radians(a)), -math.sin(math.radians(a)), half * size
        (u, v), (p, q) = (x + near * c, y + near * d), (x + far * c, y + far * d)
        outline = (f"M{u - r * d - x:.2f},{v + r * c - y:.2f}L{p - r * d - x:.2f},{q + r * c - y:.2f}A{r:.2f},{r:.2f} 0 0 0 {p + r * d - x:.2f},{q - r * c - y:.2f}"
                   f"L{u + r * d - x:.2f},{v - r * c - y:.2f}A{r:.2f},{r:.2f} 0 0 0 {u - r * d - x:.2f},{v + r * c - y:.2f}Z")
        shapes.append((x - left, y - top, outline, "", round_trip("fillAlpha", [(0, 0), (0.3, 1), (0.6, 0), (1, 0)], 5000, k / 14)))
    write(cast, kind, width, height, shapes)


rain("rain", 14, 640)
rain("storm", 14, 560)
rain("drizzle", 8, 820)
snow("snow", 168, 120, 14)
snow("snow_wide", 440, 440, 44, 440)
lines("wind", "wind", [0.13, 0.36, 0.63, 0.88], 38, 1.2, 2600)
lines("fog", "mist", [0.20, 0.47, 0.72, 0.95], 38, 2.5, 24000)
lines("cloud", "mist", [0.10, 0.94], 45, 1.5, 24000)
stars()
light("sun", "light", 50, 50, 1)
light("sunhot", "heat", 50, 50, 1, half=0.8)
light("suncloud", "light", 62.2, 38.7, 0.82, -45, 185)
