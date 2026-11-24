"""Size-independent MolReel store poster renderer (same look as the iOS 1.1.0 set).
All sizes are given for a 1320-wide poster and scaled by W/1320."""
import re
from PIL import Image, ImageDraw, ImageFont, ImageFilter

AMBER_D, AMBER_L = (242, 177, 76), (194, 122, 18)
BASE = 1320.0

def font(lang, size, heavy):
    size = max(8, int(size))
    if lang == "ko":
        return ImageFont.truetype("/System/Library/Fonts/AppleSDGothicNeo.ttc", size, index=6 if heavy else 2)
    f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    f.set_variation_by_name("Heavy" if heavy else "Medium")
    return f

def parse(line):
    return [(p.strip("*"), p.startswith("*")) for p in re.split(r"(\*[^*]+\*)", line) if p]

def draw_line(d, W, y, line, lang, size, heavy, base, accent, max_w):
    while True:
        f = font(lang, size, heavy)
        segs = parse(line)
        w = sum(d.textlength(t, font=f) for t, _ in segs)
        if w <= max_w or size < 24:
            break
        size -= 3
    x = (W - w) / 2
    sw = 1 if (heavy and lang == "ko" and size > 60) else 0
    for t, acc in segs:
        c = accent if acc else base
        d.text((x, y), t, font=f, fill=c, stroke_width=sw, stroke_fill=c)
        x += d.textlength(t, font=f)
    return size

def background(W, H, dark):
    s = W / BASE
    if dark:
        bg = Image.new("RGB", (W, H), (0, 0, 0))
        glow = Image.new("L", (W, H), 0)
        ImageDraw.Draw(glow).ellipse((W / 2 - 760 * s, H * 0.44, W / 2 + 760 * s, H * 0.93), fill=70)
        glow = glow.filter(ImageFilter.GaussianBlur(260 * s))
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

def phone(shot, width, dark_bg, bez, outer_r, inner_r):
    sc = width / shot.width
    screen = shot.resize((width, round(shot.height * sc)), Image.LANCZOS).convert("RGB")
    pw, ph = width + 2 * bez, screen.height + 2 * bez
    frame = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    ImageDraw.Draw(frame).rounded_rectangle((0, 0, pw - 1, ph - 1), outer_r, fill=(24, 24, 26, 255),
                                            outline=(78, 78, 84, 255) if dark_bg else (60, 60, 64, 255), width=max(2, bez // 5))
    frame.paste(screen, (bez, bez), rounded_mask(screen.size, inner_r))
    return frame

def place(canvas, ph, top, dark_bg, shadow_dy):
    x = (canvas.width - ph.width) // 2
    if not dark_bg:
        sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        a = ph.getchannel("A").point(lambda v: 90 if v else 0)
        sh.paste(Image.new("RGBA", ph.size, (30, 20, 5, 255)), (x, top + shadow_dy), a)
        canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(shadow_dy)))
    canvas.alpha_composite(ph, (x, top))
    return x

def header(canvas, head, sub, lang, dark, text_scale=1.0):
    W = canvas.width
    s = W / BASE
    d = ImageDraw.Draw(canvas)
    base = (255, 255, 255) if dark else (17, 17, 19)
    subc = (170, 170, 176) if dark else (96, 96, 104)
    accent = AMBER_D if dark else AMBER_L
    s = s * text_scale
    y = 175 * s * (0.8 if text_scale > 1 else 1)
    hs = (132 if lang == "en" else 124) * s
    for line in head:
        used = draw_line(d, W, y, line, lang, hs, True, base, accent, W * 0.9)
        y += used * 1.2
    y += 34 * s
    for line in sub:
        draw_line(d, W, y, line, lang, 54 * s, False, subc, subc, W * 0.9)
        y += 78 * s
    return y

def pill(canvas, text, lang, dark, right_x, y):
    s = canvas.width / BASE
    d = ImageDraw.Draw(canvas)
    f = font(lang, 38 * s, False)
    w = int(d.textlength(text, font=f)) + int(56 * s)
    h = int(68 * s)
    box = (right_x - w, y, right_x, y + h)
    d.rounded_rectangle(box, h // 2, fill=(255, 255, 255, 26) if dark else (0, 0, 0, 14),
                        outline=(255, 255, 255, 70) if dark else (0, 0, 0, 40), width=2)
    d.text((box[0] + 28 * s, y + 12 * s), text, font=f, fill=(210, 210, 214) if dark else (90, 90, 96))

def dim(img):
    r = img.convert("RGB")
    return Image.blend(r, Image.new("RGB", r.size, (10, 8, 6)), 0.74)

def split_dim(shot, cut_frac, handle_y_frac):
    out = shot.convert("RGB").copy()
    cut = int(out.width * cut_frac)
    out.paste(dim(shot.crop((cut, 0, shot.width, shot.height))), (cut, 0))
    d = ImageDraw.Draw(out)
    t = max(3, out.width // 300)
    d.rectangle((cut - t, 0, cut + t, out.height), fill=AMBER_D)
    r = int(out.width * 0.061)
    cy = int(out.height * handle_y_frac)
    d.ellipse((cut - r, cy - r, cut + r, cy + r), fill=(20, 20, 22), outline=AMBER_D, width=max(4, r // 9))
    d.pieslice((cut - r + r // 5, cy - r + r // 5, cut + r - r // 5, cy + r - r // 5), 90, 270, fill=(255, 255, 255))
    return out

def render(W, H, lang, head, sub, screen, dark, out, *, phone_frac=0.765, top_two=0.279, top_one=0.227,
           bez_frac=0.0198, outer_frac=0.149, inner_frac=0.127, tag=None, text_scale=1.0):
    s = W / BASE
    canvas = background(W, H, dark).convert("RGBA")
    header(canvas, head, sub, lang, dark, text_scale)
    pw = int(W * phone_frac)
    bez = int(pw * bez_frac)
    ph = phone(screen, pw, dark, bez, int(pw * outer_frac), int(pw * inner_frac))
    top = int(H * (top_one if len(head) == 1 else top_two))
    x = place(canvas, ph, top, dark, int(36 * s))
    if tag:
        pill(canvas, tag, lang, True, x + ph.width - int(30 * s), top - int(82 * s))
    canvas.convert("RGB").save(out, optimize=True)
    return top, x, ph
