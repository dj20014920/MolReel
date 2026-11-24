#!/usr/bin/env python3
"""MolReel 1.1.0 App Store posters (1320x2868). Real simulator screens inside a phone frame, headline + sub above."""
import re, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

S = Path("/private/tmp/claude-501/-Users-dj-Desktop---/37833253-f913-4cf7-aa8d-ffc9cbc1fa04/scratchpad/shots")
OUT = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)
W, H = 1320, 2868
AMBER_D, AMBER_L = (242, 177, 76), (194, 122, 18)

def font(lang, size, heavy):
    if lang == "ko":
        return ImageFont.truetype("/System/Library/Fonts/AppleSDGothicNeo.ttc", size, index=6 if heavy else 2)
    f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    f.set_variation_by_name("Heavy" if heavy else "Medium")
    return f

def parse(line):
    parts = re.split(r"(\*[^*]+\*)", line)
    return [(p.strip("*"), p.startswith("*")) for p in parts if p]

def draw_line(d, y, line, lang, size, heavy, base, accent, max_w=1180):
    while True:
        f = font(lang, size, heavy)
        segs = parse(line)
        w = sum(d.textlength(t, font=f) for t, _ in segs)
        if w <= max_w or size < 40: break
        size -= 4
    x = (W - w) / 2
    sw = 1 if (heavy and lang == "ko") else 0
    for t, acc in segs:
        d.text((x, y), t, font=f, fill=accent if acc else base, stroke_width=sw, stroke_fill=accent if acc else base)
        x += d.textlength(t, font=f)
    return size

def background(dark):
    if dark:
        bg = Image.new("RGB", (W, H), (0, 0, 0))
        glow = Image.new("L", (W, H), 0)
        ImageDraw.Draw(glow).ellipse((W / 2 - 760, 1250, W / 2 + 760, 2650), fill=70)
        glow = glow.filter(ImageFilter.GaussianBlur(260))
        return Image.composite(Image.new("RGB", (W, H), (120, 78, 20)), bg, glow)
    bg = Image.new("RGB", (W, H))
    top, bot = (255, 255, 255), (243, 240, 235)
    px = ImageDraw.Draw(bg)
    for y in range(H):
        t = y / H
        px.line((0, y, W, y), fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    return bg

def rounded_mask(size, r):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), r, fill=255)
    return m

def phone(shot, width, dark_bg):
    """Screenshot -> framed phone image with alpha."""
    bez = 20
    sc = width / shot.width
    screen = shot.resize((width, round(shot.height * sc)), Image.LANCZOS).convert("RGB")
    pw, ph = width + 2 * bez, screen.height + 2 * bez
    frame = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    fd = ImageDraw.Draw(frame)
    fd.rounded_rectangle((0, 0, pw - 1, ph - 1), 150, fill=(24, 24, 26, 255), outline=(78, 78, 84, 255) if dark_bg else (60, 60, 64, 255), width=4)
    frame.paste(screen, (bez, bez), rounded_mask(screen.size, 128))
    return frame

def place(canvas, ph, top, dark_bg):
    x = (W - ph.width) // 2
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    a = ph.getchannel("A").point(lambda v: 90 if v else 0) if not dark_bg else ph.getchannel("A").point(lambda v: 0)
    sh.paste(Image.new("RGBA", ph.size, (30, 20, 5, 255)), (x, top + 36), a)
    sh = sh.filter(ImageFilter.GaussianBlur(40))
    canvas.alpha_composite(sh)
    canvas.alpha_composite(ph, (x, top))
    return x

def crescent(size, color):
    s = size * 4
    m = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(m)
    d.ellipse((0, 0, s, s), fill=255)
    d.ellipse((s * 0.28, -s * 0.06, s * 1.12, s * 0.78), fill=0)
    m = m.resize((size, size), Image.LANCZOS)
    img = Image.new("RGBA", (size, size), color + (255,))
    img.putalpha(m)
    return img

def header(canvas, head, sub, lang, dark):
    d = ImageDraw.Draw(canvas)
    base = (255, 255, 255) if dark else (17, 17, 19)
    subc = (170, 170, 176) if dark else (96, 96, 104)
    accent = AMBER_D if dark else AMBER_L
    y = 175
    hs = 132 if lang == "en" else 124
    for line in head:
        used = draw_line(d, y, line, lang, hs, True, base, accent)
        y += int(used * 1.2)
    y += 34
    for line in sub:
        draw_line(d, y, line, lang, 54, False, subc, subc, max_w=1180)
        y += 78

def pill(canvas, text, lang, dark, right_x, y):
    d = ImageDraw.Draw(canvas)
    f = font(lang, 38, False)
    w = int(d.textlength(text, font=f)) + 56
    box = (right_x - w, y, right_x, y + 68)
    d.rounded_rectangle(box, 34, fill=(255, 255, 255, 26) if dark else (0, 0, 0, 14), outline=(255, 255, 255, 70) if dark else (0, 0, 0, 40), width=2)
    d.text((box[0] + 28, y + 12), text, font=f, fill=(210, 210, 214) if dark else (90, 90, 96))

COPY = {
    "ko": {
        "tag": "예시 화면",
        1: (["사생활 보호 필름", "대신 *앱*으로."], ["앱을 열 때마다 화면이 알아서 어두워져서", "옆 사람 눈에 덜 띄어요."]),
        2: (["들키기 싫은 앱만", "*쏙* 골라요."], ["인스타그램, 스레드, 틱톡, 엑스…", "목록에서 눌러 고르면 끝이에요."]),
        3: (["아이콘 하나면 *충분해요*."], ["홈 화면에 만든 이 아이콘으로 열면", "처음부터 어두운 화면이에요."]),
        4: (["얼마나 어둡게 할지,", "딱 한 번만 *정해 두세요*."], ["설정 맨 위 검색창에 ‘화이트 포인트’를 입력하고", "마음에 드는 밝기를 골라 주세요."]),
        "label": "인스타그램",
    },
    "en": {
        "tag": "Illustration",
        1: (["Privacy film?", "Try an *app*."], ["Your screen dims on its own when you open an app,", "so people nearby see less."]),
        2: (["Dim only the apps", "you *choose*."], ["Instagram, Threads, TikTok, X…", "Tap to choose from the list, and you’re done."]),
        3: (["One *icon* is", "all it takes."], ["Open the app from this icon on your", "Home Screen and it starts dim."]),
        4: (["Choose how dark,", "just *once*."], ["Search “White Point” at the top of Settings", "and pick a level you like."]),
        "label": "Instagram",
    },
}

def dim(img):
    r = img.convert("RGB")
    dark = Image.new("RGB", r.size, (10, 8, 6))
    out = Image.blend(r, dark, 0.74)
    return out

def make(lang):
    c = COPY[lang]
    # 1: hero split
    shot = Image.open(S / f"flow-{lang}-light-picker.png").convert("RGB")
    split = shot.copy()
    cut = int(shot.width * 0.64)
    split.paste(dim(shot.crop((cut, 0, shot.width, shot.height))), (cut, 0))
    d = ImageDraw.Draw(split)
    d.rectangle((cut - 4, 0, cut + 4, shot.height), fill=AMBER_D)
    r = 74
    cy = 1500
    d.ellipse((cut - r, cy - r, cut + r, cy + r), fill=(20, 20, 22), outline=AMBER_D, width=8)
    d.pieslice((cut - r + 14, cy - r + 14, cut + r - 14, cy + r - 14), 90, 270, fill=(255, 255, 255))
    slides = [
        (1, True, split, 800),
        (2, False, Image.open(S / f"flow-{lang}-light-picker.png"), 790),
        (3, True, Image.open(S / f"flow-{lang}-dark-name.png"), 790),
        (4, False, Image.open(S / f"flow-{lang}-light-home.png"), 790),
    ]
    for n, dark, img, top in slides:
        canvas = background(dark).convert("RGBA")
        head, sub = c[n]
        header(canvas, head, sub, lang, dark)
        if len(head) == 1:
            top = 650
        ph = phone(img, 1010, dark)
        x = place(canvas, ph, top, dark)
        if n == 1:
            pill(canvas, c["tag"], lang, True, x + ph.width - 30, top - 82)
        if n == 3:
            # floating Home Screen icon: real Instagram icon from the capture + the moon the app adds to the name
            ig = img.convert("RGB").crop((95, 495, 232, 632)).resize((300, 300), Image.LANCZOS)
            tile = Image.new("RGBA", (300, 300), (0, 0, 0, 0))
            tile.paste(ig, (0, 0), rounded_mask((300, 300), 68))
            ty = top + 1500 if len(head) == 2 else top + 1560
            glow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
            ImageDraw.Draw(glow).rounded_rectangle((510, ty, 810, ty + 300), 68, fill=AMBER_D + (150,))
            canvas.alpha_composite(glow.filter(ImageFilter.GaussianBlur(50)))
            canvas.alpha_composite(tile, (510, ty))
            d = ImageDraw.Draw(canvas)
            f = font(lang, 46, False)
            label = c["label"]
            lw = d.textlength(label, font=f)
            x0 = (W - (lw + 58)) / 2
            d.text((x0, ty + 326), label, font=f, fill=(255, 255, 255))
            canvas.alpha_composite(crescent(40, AMBER_D), (int(x0 + lw + 16), ty + 336))
        canvas.convert("RGB").save(OUT / f"ios-{lang}-0{n}.png", optimize=True)

for lang in ("ko", "en"):
    make(lang)
print("ok", sorted(p.name for p in OUT.iterdir()))
