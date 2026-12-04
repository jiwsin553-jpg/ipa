"""Draw the Kal IA logo and icon catalogue using Pillow."""

import json
from pathlib import Path

from PIL import Image, ImageDraw


ASSETS = Path(__file__).resolve().parents[1] / "KalIA" / "Resources" / "Assets.xcassets"
INK = (16, 19, 16, 255)
LIME = (184, 245, 106, 255)
WHITE = (245, 247, 245, 255)


def manifest(folder, images=None):
    info = {"info": {"author": "xcode", "version": 1}}
    if images is not None:
        info["images"] = images
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps(info, indent=2) + "\n", encoding="utf-8")


def emblem(side, tint, background):
    image = Image.new("RGBA", (side, side), background)
    overlay = Image.new("RGBA", (side, side))
    draw = ImageDraw.Draw(overlay)

    def rect(x, y, w, h, r, fill):
        scale = side / 1024
        draw.rounded_rectangle(tuple(round(value * scale) for value in (x, y, x + w, y + h)),
                               radius=round(r * scale), fill=fill)

    # The original brief calls for a B monogram. A lightning-shaped cutout carries the energy motif.
    transparent = (0, 0, 0, 0)
    rect(294, 254, 132, 524, 31, tint)
    rect(297, 254, 413, 262, 126, tint)
    rect(297, 481, 448, 297, 146, tint)
    rect(425, 356, 157, 63, 31, transparent)
    scale = side / 1024
    bolt = [(554, 476), (439, 611), (498, 611), (476, 714), (614, 572), (547, 572)]
    draw.polygon([(round(x * scale), round(y * scale)) for x, y in bolt], fill=transparent)
    image.alpha_composite(overlay)
    return image


manifest(ASSETS)
for name, tint in (("Mark", LIME), ("MarkMono", WHITE), ("MarkWidget", LIME)):
    folder = ASSETS / (name + ".imageset")
    manifest(folder, [{"filename": name + ".png", "idiom": "universal"}])
    emblem(1024, tint, (0, 0, 0, 0)).resize((320, 320), Image.Resampling.LANCZOS).save(folder / (name + ".png"))

app = ASSETS / "AppIcon.appiconset"
manifest(app, [{"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}])
emblem(2048, LIME, INK).resize((1024, 1024), Image.Resampling.LANCZOS).convert("RGB").save(app / "AppIcon.png")

food = ASSETS / "BrazilianMeal.imageset"
manifest(food, [{"filename": "BrazilianMeal.jpg", "idiom": "universal"}])
