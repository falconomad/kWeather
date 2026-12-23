"""Makes the snow and rain of the widgets: small tiles that repeat without seams, twelve for one round.
Run it in this folder: python3 fall.py (needs Pillow). The iPhone app draws the same idea in Falling.swift."""
import math
from pathlib import Path
from PIL import Image, ImageDraw

RES = Path(__file__).parent.parent / "app/src/main/res"
W, H, FRAMES, FINE = 288, 320, 12, 4      # pixels, meant for three pixels per point
MILLISECONDS = {"drizzle": 100, "rain": 100, "snow": 165}
DARK = {"drizzle": "#73FFFFFF", "rain": "#73FFFFFF", "snow": "#BFFFFFFF"}
BRIGHT = {"drizzle": "#662F78C4", "rain": "#662F78C4", "snow": "#B36FA8DE"}
NOTE = '<?xml version="1.0" encoding="utf-8"?>\n<!-- Made by tools/fall.py. -->\n'


def noise(i, k):
    v = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
    return v - math.floor(v)


def shapes(kind, progress):
    """Middle, half width and half height of everything in one tile."""
    if kind == "snow":
        for i in range(4):
            near = noise(i, 1)
            chain = 2 if near > 0.5 else 3
            for k in range(chain):
                y = (noise(i, 2) + (k + progress) / chain) % 1
                x = (i + 0.2 + 0.6 * noise(i, 3)) / 4 * W + 18 * math.sin(2 * math.pi * (y + noise(i, 4)))
                r = 3.3 + 3.6 * near
                yield x, y * H, r, r
    else:
        columns = 5 if kind == "rain" else 3
        for i in range(columns):
            yield (i + 0.2 + 0.6 * noise(i, 1)) / columns * W, (i * 0.618 + 0.3 + progress) % 1 * H, 2, 12 + 8 * noise(i, 3)


def tile(kind, progress):
    mask = Image.new("L", (W * FINE, H * FINE), 0)
    draw = ImageDraw.Draw(mask)
    for x, y, a, b in shapes(kind, progress):
        for dx in (-W, 0, W):
            for dy in (-H, 0, H):
                box = [(x + dx - a) * FINE, (y + dy - b) * FINE, (x + dx + a) * FINE, (y + dy + b) * FINE]
                draw.rounded_rectangle(box, radius=a * FINE, fill=255)
    image = Image.new("RGBA", (W, H), (255, 255, 255, 0))
    image.putalpha(mask.resize((W, H), Image.LANCZOS))
    return image


for kind, time in MILLISECONDS.items():
    items = ""
    for i in range(FRAMES):
        tile(kind, i / FRAMES).save(RES / f"drawable-nodpi/fall_{kind}_{i:02}.webp", lossless=True)
        items += (f'    <item android:duration="{time}">\n'
                  f'        <bitmap android:src="@drawable/fall_{kind}_{i:02}" android:tileMode="repeat" />\n    </item>\n')
    (RES / f"drawable/move_fall_{kind}.xml").write_text(
        NOTE + '<animation-list xmlns:android="http://schemas.android.com/apk/res/android" android:oneshot="false">\n' + items + "</animation-list>\n")
    for end, tint in (("", BRIGHT[kind]), ("_dark", DARK[kind])):
        (RES / f"layout/fall_{kind}{end}.xml").write_text(NOTE + f'''<ProgressBar xmlns:android="http://schemas.android.com/apk/res/android"
    style="@style/Character"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:indeterminateDrawable="@drawable/move_fall_{kind}"
    android:indeterminateTint="{tint}"
    android:indeterminateTintMode="multiply" />
''')
