#!/usr/bin/env python3
"""Reuse requested iOS marketing images without presenting them as Android captures."""
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1]
out = root / "release/assets/store/play-shared"
out.mkdir(parents=True, exist_ok=True)
records = []
for language in ("en", "ko"):
    font_path = "/System/Library/Fonts/AppleSDGothicNeo.ttc" if language == "ko" else "/System/Library/Fonts/Avenir Next.ttc"
    face = ImageFont.truetype(font_path, 56, index=6 if language == "ko" else 2)
    caption = ("iOS 화면 예시입니다\nAndroid 화면과 설정 방법은 다릅니다." if language == "ko"
               else "iOS screen example\nAndroid interface and setup differ.")
    # Exclude slide 3: its Shortcuts setup is not available on Android.
    for number in (1, 2):
        source = root / f"release/assets/store/ios-{language}-{number:02}.png"
        shot = Image.open(source).convert("RGB")
        assert shot.size == (1320, 2868)
        background, ink = ("#181818", "#ffffff") if number == 1 else ("#f7f7f7", "#202020")
        image = Image.new("RGB", (1800, 3200), background)
        image.paste(shot, (240, 20))  # Original poster pixels, no crop or rescaling.
        draw = ImageDraw.Draw(image)
        draw.multiline_text((900, 2920), caption, font=face, fill=ink, anchor="ma", align="center", spacing=12)
        destination = out / f"shared-{language}-{number:02}.png"
        image.save(destination)
        records.append({"asset": str(destination.relative_to(root)), "source": str(source.relative_to(root)),
                        "sourceSHA256": hashlib.sha256(source.read_bytes()).hexdigest(),
                        "sourcePlatform": "iOS", "androidCapture": False,
                        "method": "Original poster copied unchanged onto 1800x3200 (9:16) canvas; visible iOS-example disclosure added outside poster.",
                        "status": "Shared marketing draft; Google Play acceptance not verified."})
(out / "provenance.json").write_text(json.dumps(records, ensure_ascii=False, indent=2) + "\n")
print(f"Prepared {len(records)} explicitly labeled shared images; no Android screenshots fabricated.")
