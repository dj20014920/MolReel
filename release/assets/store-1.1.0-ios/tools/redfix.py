#!/usr/bin/env python3
"""Remove the baked-in red outline from a guide photo and draw a soft amber highlight in its place.
usage: redfix.py <in.jpg> <out.jpg>   (library use: fix(path_in, path_out) -> number of boxes)"""
import sys
from PIL import Image, ImageDraw, ImageFilter

AMBER = (245, 166, 35)

def is_red(p):
    r, g, b = p
    return r > 205 and g < 115 and b < 115 and r - g > 110

def clusters(mask_pts):
    pts = set(mask_pts)
    seen, out = set(), []
    for p in mask_pts:
        if p in seen:
            continue
        stack, comp = [p], []
        seen.add(p)
        while stack:
            x, y = stack.pop()
            comp.append((x, y))
            for dx in (-2, -1, 0, 1, 2):
                for dy in (-2, -1, 0, 1, 2):
                    q = (x + dx, y + dy)
                    if q in pts and q not in seen:
                        seen.add(q)
                        stack.append(q)
        out.append(comp)
    return out

def fix(src, dst, quality=92):
    im = Image.open(src).convert("RGB")
    w, h = im.size
    px = im.load()
    red = [(x, y) for y in range(h) for x in range(w) if is_red(px[x, y])]
    boxes, strokes = [], []
    for comp in clusters(red):
        xs = [c[0] for c in comp]
        ys = [c[1] for c in comp]
        bw, bh = max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
        if bw >= 60 and bh >= 30 and len(comp) / (bw * bh) < 0.4:
            boxes.append((min(xs), min(ys), max(xs), max(ys)))
            strokes.extend(comp)
    if not boxes:
        im.save(dst, quality=quality)
        return 0
    mask = set()
    for x, y in strokes:
        for dx in range(-3, 4):
            for dy in range(-3, 4):
                if 0 <= x + dx < w and 0 <= y + dy < h:
                    mask.add((x + dx, y + dy))
    orig = im.copy().load()

    def scan(x, y, dx, dy, limit=24):
        for k in range(1, limit):
            nx, ny = x + dx * k, y + dy * k
            if not (0 <= nx < w and 0 <= ny < h):
                return None
            if (nx, ny) not in mask:
                return k, orig[nx, ny]
        return None

    for x, y in mask:
        l, r_ = scan(x, y, -1, 0), scan(x, y, 1, 0)
        u, d_ = scan(x, y, 0, -1), scan(x, y, 0, 1)
        best = None
        for a, b in ((l, r_), (u, d_)):
            if a and b:
                span = a[0] + b[0]
                if best is None or span < best[0]:
                    t = a[0] / span
                    best = (span, tuple(int(a[1][i] + (b[1][i] - a[1][i]) * t) for i in range(3)))
        if best is None:
            cand = [c for c in (l, r_, u, d_) if c]
            if not cand:
                continue
            best = (0, min(cand, key=lambda c: c[0])[1])
        px[x, y] = best[1]

    base = im.convert("RGBA")
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ld, gd = ImageDraw.Draw(layer), ImageDraw.Draw(glow)
    inside = Image.new("L", (w, h), 0)
    idr = ImageDraw.Draw(inside)
    for x0, y0, x1, y1 in boxes:
        pad = 2
        box = (x0 - pad, y0 - pad, x1 + pad, y1 + pad)
        r = min((y1 - y0) // 2, 38)
        gd.rounded_rectangle(box, r, outline=AMBER + (255,), width=10)
        ld.rounded_rectangle(box, r, outline=AMBER + (255,), width=4)
        idr.rounded_rectangle(box, r, fill=255)
    glow = glow.filter(ImageFilter.GaussianBlur(10))
    # keep the glow outside the ring so the screen content inside stays untouched
    ga = glow.getchannel("A")
    ga = Image.composite(Image.new("L", (w, h), 0), ga.point(lambda v: int(v * 0.8)), inside)
    glow.putalpha(ga)
    out = Image.alpha_composite(Image.alpha_composite(base, glow), layer).convert("RGB")
    out.save(dst, quality=quality)
    return len(boxes)

if __name__ == "__main__":
    print(fix(sys.argv[1], sys.argv[2]))
