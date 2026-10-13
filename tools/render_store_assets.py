#!/usr/bin/env python3
"""Frame unmodified, real MolReel UI captures; never redraw or retouch app controls."""
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "release/assets/store"
OUT.mkdir(parents=True, exist_ok=True)
CAPTURES = ROOT / "release/captures/ios"
SOURCES = {
    "en": ["09A2A58A-D405-46FA-AA99-43E4627E4A86.png", "CBEDCD73-8E74-4AA7-A2B3-171F88D5A16F.png", "B833F456-6E4F-4CC0-89EA-27A91D98307B.png"],
    "ko": ["A983D251-8E8E-468A-BC7F-59E33A0429D8.png", "A248E3BF-B53D-41F3-A5A2-0BB8BD92523C.png", "B58DA9EA-DFA3-42C3-B249-CB9344B8B460.png"],
}
COPY = {
    "en": [
        ("Reels from friends.\nLess brightness.", "After a Reel alert, open Instagram to dim.\nLeave Instagram to restore.", "iPhone: any Instagram entry within 45 seconds of a Reel alert\nmay dim—even after that alert is cleared."),
        ("Pick your\nkind of dim.", "A slider. Precise +/− controls.\nYour target, from 1–100%.", "15% by default. Already dimmer? Your screen stays as it is.\nSelecting a target does not change the screen immediately."),
        ("Ready-made shortcuts.\nA clear setup guide.", "Import. Enable. Allow permissions.\nThen check the flow with a real Reel alert.", "iOS 27+ and manual Shortcuts setup required.\nScreen shows an example after setup; no sender selection."),
    ],
    "ko": [
        ("친구가 보낸 릴스,\n밝기는 낮게.", "릴스 알림 뒤 Instagram에 들어가면 낮추고,\n나가면 이전 밝기로 돌아갑니다.", "iPhone은 알림 뒤 45초 안에 직접 Instagram을 열어도 적용될 수\n있습니다. 알림을 지운 경우도 포함하며, 발신자는 구분하지 않습니다."),
        ("내가 고르는\n화면 밝기.", "슬라이더와 1% 단위 +/- 조절.\n1–100% 중 내 밝기를 고르세요.", "기본값은 15%. 이미 더 어두우면 그대로 유지합니다.\n목표 밝기를 고르는 것만으로 화면이 바뀌지는 않습니다."),
        ("만들 필요 없이,\n안내대로 연결.", "단축어 추가 · 활성화 · 권한 허용.\n마지막으로 실제 릴스 알림으로 확인하세요.", "iOS 27 이상과 직접 단축어 설정이 필요합니다.\n설정을 마친 예시 화면이며, 보낸 사람 선택 기능은 없습니다."),
    ],
}

def font(language, size, bold=False):
    path = "/System/Library/Fonts/AppleSDGothicNeo.ttc" if language == "ko" else "/System/Library/Fonts/Avenir Next.ttc"
    index = (6 if bold else 0) if language == "ko" else (2 if bold else 7)
    return ImageFont.truetype(path, size, index=index)


def text(draw, xy, value, language, size, color, bold=False, spacing=12):
    face = font(language, size, bold)
    box = draw.multiline_textbbox(xy, value, font=face, spacing=spacing)
    if box[2] > 1240:
        raise ValueError(f"Text exceeds safe width: {value}")
    draw.multiline_text(xy, value, font=face, fill=color, spacing=spacing)
    return box


provenance = []
for language, filenames in SOURCES.items():
    for index, filename in enumerate(filenames):
        dark = index != 1
        bg, ink, secondary = ("#181818", "#f7f7f7", "#d5d5d5") if dark else ("#f7f7f7", "#202020", "#505050")
        canvas = Image.new("RGB", (1320, 2868), bg)
        draw = ImageDraw.Draw(canvas)
        icon_path = ROOT / "ios/App/ReelDim/Assets.xcassets/AppIcon.appiconset" / ("icon-dark-1024.png" if dark else "icon-1024.png")
        icon = Image.open(icon_path).convert("RGB").resize((124, 124), Image.Resampling.LANCZOS)
        icon_mask = Image.new("L", icon.size)
        ImageDraw.Draw(icon_mask).rounded_rectangle((0, 0, 123, 123), radius=28, fill=255)
        canvas.paste(icon, (88, 76), icon_mask)
        text(draw, (244, 105), "MolReel", "en", 54, ink, True)
        headline, body, note = COPY[language][index]
        headline_size = 99 if index == 2 else 112
        text(draw, (88, 252), headline, language, headline_size, ink, True, spacing=7)
        text(draw, (92, 546), body, language, 45, ink, spacing=16)
        text(draw, (92, 715), note, language, 28, secondary, spacing=13)

        source = CAPTURES / filename
        capture = Image.open(source).convert("RGB")
        assert capture.size == (1320, 2868), f"Unexpected capture dimensions: {source}"
        width = 880
        height = round(capture.height * width / capture.width)
        shot = capture.resize((width, height), Image.Resampling.LANCZOS)
        x, y, pad = 220, 858, 16
        shadow = Image.new("RGBA", canvas.size)
        ImageDraw.Draw(shadow).rounded_rectangle((x-pad, y-pad+20, x+width+pad, y+height+pad+20), radius=76, fill=(0, 0, 0, 90))
        canvas = Image.alpha_composite(canvas.convert("RGBA"), shadow.filter(ImageFilter.GaussianBlur(25))).convert("RGB")
        draw = ImageDraw.Draw(canvas)
        draw.rounded_rectangle((x-pad, y-pad, x+width+pad, y+height+pad), radius=76, fill="#111111", outline="#777777", width=3)
        mask = Image.new("L", (width, height))
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, width-1, height-1), radius=61, fill=255)
        canvas.paste(shot, (x, y), mask)
        destination = OUT / f"ios-{language}-{index+1:02}.png"
        canvas.save(destination)
        # ASC's required medium-display slot: uniform scale, with outer-background padding.
        medium = OUT / f"ios-{language}-{index+1:02}-medium.png"
        ImageOps.pad(canvas, (1206, 2622), method=Image.Resampling.LANCZOS, color=bg).save(medium)
        provenance.append({"asset": str(destination.relative_to(ROOT)), "source": str(source.relative_to(ROOT)), "sourceSHA256": hashlib.sha256(source.read_bytes()).hexdigest(), "method": "Actual simulator application screenshot; scaled uniformly and framed. No app UI pixels retouched; rounded frame masks outer corners.", "fixture": "Isolated configured UI example; not live Instagram integration evidence.", "size": list(canvas.size), "mediumAsset": str(medium.relative_to(ROOT)), "mediumSize": [1206, 2622], "mediumMethod": "Uniform whole-poster scaling with approximately two pixels of outer-background padding; app content is not cropped."})

# Google Play feature graphic is brand artwork, not an Android screenshot.
feature = Image.new("RGB", (1024, 500), "#181818")
draw = ImageDraw.Draw(feature)
logo = Image.open(ROOT / "ios/App/ReelDim/Assets.xcassets/AppIcon.appiconset/icon-dark-1024.png").convert("RGB").resize((320, 320), Image.Resampling.LANCZOS)
feature.paste(logo, (655, 90))
text(draw, (58, 55), "MolReel", "en", 34, "#d5d5d5", True)
text(draw, (55, 145), "Reels from friends.\nYour brightness.", "en", 58, "#ffffff", True, spacing=10)
text(draw, (58, 335), "Dim after a Reel alert. Restore on exit.", "en", 25, "#d5d5d5")
feature.save(OUT / "play-feature-1024x500.png")
(OUT / "provenance.json").write_text(json.dumps(provenance, indent=2) + "\n")
print(f"Rendered {len(provenance)} iOS slides and one Play feature graphic in {OUT}")
