"""Makes the snow and rain of the widgets: vector drawings that move by themselves, one kind of shape each.
Android moves them on its drawing thread, in step with the screen, and stops when the widget is out of sight.
Run it in this folder: python3 fall.py. The iPhone app draws the same idea in Falling.swift."""
import math
import re
from pathlib import Path

HERE = Path(__file__).parent
RES = HERE.parent / "app/src/main/res"
NOTE = '<?xml version="1.0" encoding="utf-8"?>\n<!-- Made by tools/fall.py. -->\n'
DARK = {"rain": "#8CFFFFFF", "snow": "#D9FFFFFF"}
BRIGHT = {"rain": "#992F78C4", "snow": "#D94A8BD0"}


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
            targets += f'    <target android:name="{target}">\n        <aapt:attr name="android:animation">\n            <set>\n' + moves + '            </set>\n        </aapt:attr>\n    </target>\n'
    (RES / f"drawable/move_fall_{name}.xml").write_text(
        NOTE + '<animated-vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt">\n'
        '    <aapt:attr name="android:drawable">\n'
        f'        <vector android:width="{width:.2f}dp" android:height="{height:.2f}dp" android:viewportWidth="{width:.2f}" android:viewportHeight="{height:.2f}">\n'
        + groups + '        </vector>\n    </aapt:attr>\n' + targets + '</animated-vector>\n')
    place = f"{size}dp" if size else "match_parent"
    for end, tint in (("", BRIGHT[kind]), ("_dark", DARK[kind])):
        (RES / f"layout/fall_{name}{end}.xml").write_text(NOTE + f'''<ProgressBar xmlns:android="http://schemas.android.com/apk/res/android"
    style="@style/Character"
    android:layout_width="{place}"
    android:layout_height="{place}"
    android:indeterminateDrawable="@drawable/move_fall_{name}"
    android:indeterminateTint="{tint}"
    android:indeterminateTintMode="multiply" />
''')


def rain(name, count, time):
    """Thin lines from the cloud to where the ground would be. The drawing covers the same part of the stage as the character."""
    left, top, width, height = (float(v) * 100 for v in re.search(
        rf"^\s*{name.upper()}\(.*?([\d.]+)f, ([\d.]+)f, ([\d.]+)f, ([\d.]+)f\)", (HERE.parent / "app/src/main/java/com/falconomad/kweather/Cast.java").read_text(), re.M).groups())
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


rain("rain", 14, 640)
rain("storm", 14, 560)
rain("drizzle", 8, 820)
snow("snow", 168, 120, 14)
snow("snow_wide", 440, 440, 44, 440)
