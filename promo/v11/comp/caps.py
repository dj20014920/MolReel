"""White text + thick black outline captions (one style for hook and subs).
usage: caps.py captions.json out_dir"""
import json, sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
FONT = "/Users/dj/Desktop/몰릴/promo/recaption/fonts/Pretendard-ExtraBold.otf"
SS = 2

def render(lines, size, maxw=980, stroke_k=0.15, lh_k=1.34):
    size *= SS
    font = ImageFont.truetype(FONT, size)
    widest = max(font.getlength(l) for l in lines)
    if widest > maxw * SS:
        size = int(size * maxw * SS / widest); font = ImageFont.truetype(FONT, size)
    st = max(2, int(size * stroke_k)); lh = int(size * lh_k); pad = st + 30 * SS
    w = int(max(font.getlength(l) for l in lines)) + pad * 2; h = lh * len(lines) + pad * 2
    txt = Image.new("RGBA", (w, h), (0, 0, 0, 0)); d = ImageDraw.Draw(txt)
    for i, l in enumerate(lines):
        x = (w - font.getlength(l)) / 2; y = pad + i * lh
        d.text((x, y), l, font=font, fill=(255, 255, 255, 255), stroke_width=st, stroke_fill=(0, 0, 0, 255))
    a = txt.split()[3]
    sh = Image.new("RGBA", (w, h), (0, 0, 0, 0)); sh.putalpha(a.point(lambda v: int(v * 0.45)))
    sh = sh.filter(ImageFilter.GaussianBlur(8 * SS))
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0)); out.paste(sh, (0, 5 * SS), sh)
    out = Image.alpha_composite(out, txt)
    return out.resize((w // SS, h // SS), Image.LANCZOS)

if __name__ == "__main__":
    cfg = json.load(open(sys.argv[1])); od = sys.argv[2]; os.makedirs(od, exist_ok=True)
    render(cfg["hook"], cfg.get("hook_size", 84)).save(f"{od}/hook.png")
    for i, s in enumerate(cfg["subs"]):
        render(s["text"].split("\n"), s.get("size", cfg.get("sub_size", 76))).save(f"{od}/sub_{i:02d}.png")
    for k, v in cfg.get("extra", {}).items():
        render(v["text"].split("\n"), v["size"], stroke_k=0.16).save(f"{od}/{k}.png")
    print("ok", len(cfg["subs"]))
