#!/usr/bin/env python3
"""Build the two Korean guide pictures for the home shortcuts from real iPhone 16 Pro screenshots.

Input (owner's phone, iOS 27, taken during QA; only the automation card is used, never the address):
  reports/pro-qa-16pro-2026-11-27/shots/43-editor-leave.png           automation card, place not chosen yet
  reports/pro-qa-16pro-2026-11-27/shots/44-editor-leave-expanded.png  the same card opened
Output: ios/App/ReelDim/Assets.xcassets/homePlace_ko.imageset, homeSwitch_ko.imageset (900 px wide JPEG).

The automation switch is drawn in its "on" position: a real "on" screenshot also shows the chosen home address.
Other languages are made from these two with the image-translation run next to this script.
"""
import json
import pathlib
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parents[2]
SHOTS = ROOT / "reports/pro-qa-16pro-2026-11-27/shots"
ASSETS = ROOT / "ios/App/ReelDim/Assets.xcassets"
ORANGE = (240, 160, 40)
CARD = (30, 380, 1176, 690)


def ring(image, box, radius):
    draw = ImageDraw.Draw(image)
    x0, y0, x1, y1 = box
    for i in range(7):
        draw.rounded_rectangle([x0 - i, y0 - i, x1 + i, y1 + i], radius=radius + i, outline=ORANGE)


def save(image, name):
    folder = ASSETS / f"{name}_ko.imageset"
    folder.mkdir(exist_ok=True)
    width = 900
    image.resize((width, round(image.height * width / image.width)), Image.LANCZOS).save(
        folder / f"{name}_ko.jpg", quality=90)
    (folder / "Contents.json").write_text(json.dumps(
        {"images": [{"filename": f"{name}_ko.jpg", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}},
        indent=2) + "\n")


def main():
    closed = Image.open(SHOTS / "43-editor-leave.png").convert("RGB")
    opened = Image.open(SHOTS / "44-editor-leave-expanded.png").convert("RGB")

    place = closed.crop(CARD)
    ring(place, (258, 160, 394, 260), 34)
    save(place, "homePlace")

    top = closed.crop(CARD)
    ring(top, (678, 178, 752, 252), 38)
    rows = opened.crop((30, 680, 1176, 960))
    draw = ImageDraw.Draw(rows)
    draw.rounded_rectangle([898, 160, 1086, 242], radius=41, fill=(52, 199, 89))   # automation switch: on
    draw.rounded_rectangle([968, 166, 1080, 236], radius=35, fill=(255, 255, 255))
    ring(rows, (40, 150, 1106, 265), 30)
    both = Image.new("RGB", (top.width, top.height + rows.height + 30), (242, 242, 247))
    both.paste(top, (0, 0))
    both.paste(rows, (0, top.height + 30))
    save(both, "homeSwitch")


if __name__ == "__main__":
    main()
