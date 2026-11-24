"""v7.MOV 의 옛 자막을 지우고 새 자막을 입힌다 (영상만, 소리는 별도).

사용:
  python render.py preview in.MOV masks.npz captions.json out_dir 40 100 260
  python render.py full    in.MOV masks.npz captions.json out.mp4
"""
import json, subprocess, sys, os
import numpy as np
import cv2
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H = 1080, 1920
BAND_Y0, BAND_H = 50, 520            # masks.py 의 밴드
HERE = os.path.dirname(os.path.abspath(__file__))
F_XB = HERE + "/fonts/Pretendard-ExtraBold.otf"
F_B = HERE + "/fonts/Pretendard-Bold.otf"
COL = {"w": (255, 255, 255), "y": (255, 224, 64), "k": (20, 20, 24)}
SS = 2                                # 슈퍼샘플링


# ---------------------------------------------------------------- 자막 PNG
def _measure(font, runs):
    return sum(font.getlength(t) for t, _ in runs)

def _shadow(alpha_img, blur, opacity, dy):
    sh = Image.new("RGBA", alpha_img.size, (0, 0, 0, 0))
    a = alpha_img.split()[3].point(lambda v: int(v * opacity))
    sh.putalpha(a)
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    out = Image.new("RGBA", alpha_img.size, (0, 0, 0, 0))
    out.paste(sh, (0, dy), sh)
    return out

def render_hook(spec):
    size = 70 * SS
    font = ImageFont.truetype(F_XB, size)
    lines = spec["lines"]
    maxw = 940 * SS
    widths = [_measure(font, l) for l in lines]
    if max(widths) > maxw:                       # 가장 긴 줄이 화면 안에 들어오게
        size = int(size * maxw / max(widths)); font = ImageFont.truetype(F_XB, size)
        widths = [_measure(font, l) for l in lines]
    lh = int(size * 1.34)
    pad = 60 * SS
    cw, ch = W * SS, lh * len(lines) + pad * 2
    plate = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    fg = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    dp, df = ImageDraw.Draw(plate), ImageDraw.Draw(fg)
    for i, l in enumerate(lines):
        w = widths[i]; x = (cw - w) / 2; y = pad + i * lh
        if l[0][1] == "tag":                      # 노란 강조 박스 + 어두운 글씨
            px, py = 34 * SS, 8 * SS
            dp.rounded_rectangle([x - px, y + 2 * SS, x + w + px, y + lh - 2 * SS], radius=(lh - 4 * SS) // 2,
                                 fill=(255, 224, 64, 255))
            df.text((x, y + (lh - size) // 2 - 2 * SS), l[0][0], font=font, fill=COL["k"] + (255,))
        else:
            xx = x
            for t, c in l:
                df.text((xx, y + (lh - size) // 2 - 2 * SS), t, font=font, fill=COL[c] + (255,))
                xx += font.getlength(t)
    both = Image.alpha_composite(plate, fg)
    sh = _shadow(both, 10 * SS, 0.55, 5 * SS)
    out = Image.alpha_composite(sh, both)
    return out.resize((cw // SS, ch // SS), Image.LANCZOS)

def render_sub(runs, style):
    size = (52 if style == "bubble" else 56) * SS
    font = ImageFont.truetype(F_B, size)
    w = _measure(font, runs)
    px, py = 44 * SS, 22 * SS
    bw, bh = int(w + px * 2), int(size * 1.0 + py * 2)
    mg = 40 * SS
    cw, ch = bw + mg * 2, bh + mg * 2
    plate = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    fg = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    dp, df = ImageDraw.Draw(plate), ImageDraw.Draw(fg)
    fill = (255, 255, 255, 245) if style == "bubble" else (12, 12, 16, 150)
    dp.rounded_rectangle([mg, mg, mg + bw, mg + bh], radius=bh // 2, fill=fill)
    x = mg + px; y = mg + py - 6 * SS
    for t, c in runs:
        df.text((x, y), t, font=font, fill=COL[c] + (255,))
        x += font.getlength(t)
    both = Image.alpha_composite(plate, fg)
    if style == "bubble":
        sh = _shadow(plate, 12 * SS, 0.35, 6 * SS)
        both = Image.alpha_composite(sh, both)
    return both.resize((cw // SS, ch // SS), Image.LANCZOS)

def build_captions(cfg):
    hook = np.asarray(render_hook(cfg["hook"])).astype(np.float32)
    subs = []
    for s in cfg["subs"]:
        subs.append((s["f0"], s["f1"], np.asarray(render_sub(s["runs"], s["style"])).astype(np.float32)))
    return hook, subs


# ---------------------------------------------------------------- 영상 처리
def push_pull(f, known, levels=7):
    """known(1=살아있는 픽셀)만으로 매끈하게 구멍을 채움."""
    pyr = [(f * known[..., None], known)]
    for _ in range(levels):
        c, w = pyr[-1]
        pyr.append((cv2.pyrDown(c), cv2.pyrDown(w)))
    est = None
    for i in range(levels, -1, -1):
        c, w = pyr[i]
        cur = c / np.maximum(w, 1e-4)[..., None]
        if est is None:
            est = cur
        else:
            up = cv2.pyrUp(est, dstsize=(c.shape[1], c.shape[0]))
            a = np.clip(w * 4, 0, 1)[..., None]
            est = cur * a + up * (1 - a)
    return est

_k_hook = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (25, 25))
_k_sub = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (23, 23))
_y = np.arange(H, dtype=np.float32)
BLUR_W = np.clip((560 - _y) / 200.0, 0, 1)[:, None, None]            # 위쪽일수록 흐림(0~360 풀, 560에서 0)
SCRIM = (1 - 0.40 * np.clip(1 - _y / 520.0, 0, 1) ** 1.3)[:, None, None]  # 상단 어둡게(흰 천장 위 가독성)

def clean_frame(fr, hook_m, sub_m):
    """fr: HxWx3 uint8 RGB. 옛 자막 지우고 상단 그라데이션 블러 + 스크림."""
    band = fr[BAND_Y0:BAND_Y0 + BAND_H]
    mk = hook_m.copy()
    if sub_m is not None:
        mk |= cv2.dilate(sub_m.astype(np.uint8), _k_sub).astype(bool)
    f = band.astype(np.float32)
    filled = push_pull(f, (~mk).astype(np.float32))
    f[mk] = filled[mk]
    out = fr.astype(np.float32)
    out[BAND_Y0:BAND_Y0 + BAND_H] = f
    top = out[:600]
    blur = cv2.GaussianBlur(top, (0, 0), 14)
    top = top * (1 - BLUR_W[:600]) + blur * BLUR_W[:600]
    out[:600] = top
    out *= SCRIM
    return out

def overlay(out, img, cx, cy, scale=1.0, alpha=1.0):
    h, w = img.shape[:2]
    if scale != 1.0:
        img = cv2.resize(img, (max(1, int(w * scale)), max(1, int(h * scale))), interpolation=cv2.INTER_AREA if scale < 1 else cv2.INTER_LINEAR)
        h, w = img.shape[:2]
    x0, y0 = int(cx - w / 2), int(cy - h / 2)
    xa, ya = max(0, x0), max(0, y0); xb, yb = min(W, x0 + w), min(H, y0 + h)
    if xa >= xb or ya >= yb:
        return
    src = img[ya - y0:yb - y0, xa - x0:xb - x0]
    a = (src[..., 3:4] / 255.0) * alpha
    out[ya:yb, xa:xb] = out[ya:yb, xa:xb] * (1 - a) + src[..., :3] * a

def ease_pop(k):          # k: 팝 시작 후 프레임 수
    if k >= 6:
        return 1.0, 1.0
    s = [0.86, 0.97, 1.05, 1.03, 1.01, 1.0][k]
    a = min(1.0, (k + 1) / 3)
    return s, a

HOOK_CY, SUB_CY = 215, 478

def compose(out, t, hook_img, subs):
    overlay(out, hook_img, W / 2, HOOK_CY)
    for f0, f1, img in subs:
        if f0 <= t < f1:
            s, a = ease_pop(t - f0)
            overlay(out, img, W / 2, SUB_CY, s, a)

def load_masks(path):
    m = np.load(path)
    hook = cv2.dilate(m["hook"].astype(np.uint8), _k_hook).astype(bool)   # 외곽선 가장자리까지 넉넉히
    sub = np.unpackbits(m["sub"], axis=2)[:, :, :W].astype(bool)
    return hook, sub

def frames(path):
    p = subprocess.Popen(["ffmpeg", "-v", "error", "-i", path, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                         stdout=subprocess.PIPE, bufsize=W * H * 3 * 4)
    n = W * H * 3
    while True:
        b = p.stdout.read(n)
        if len(b) < n:
            break
        yield np.frombuffer(b, np.uint8).reshape(H, W, 3)
    p.wait()

def main():
    mode, src, mpath, cpath, dst = sys.argv[1:6]
    cfg = json.load(open(cpath))
    hook_m, sub_m = load_masks(mpath)
    hook_img, subs = build_captions(cfg)
    if mode == "preview":
        want = {int(x) for x in sys.argv[6:]}
        os.makedirs(dst, exist_ok=True)
        for t, fr in enumerate(frames(src)):
            if t in want:
                out = clean_frame(fr, hook_m, sub_m[t]); compose(out, t, hook_img, subs)
                cv2.imwrite(f"{dst}/f{t:03d}.png", np.clip(out, 0, 255).astype(np.uint8)[:, :, ::-1])
            if t > max(want):
                break
        return
    num, den = cfg["fps"]
    enc = subprocess.Popen(
        ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", f"{num}/{den}",
         "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "13", "-pix_fmt", "yuv420p",
         "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv",
         "-vf", "scale=out_color_matrix=bt709:out_range=tv", "-an", dst], stdin=subprocess.PIPE)
    for t, fr in enumerate(frames(src)):
        out = clean_frame(fr, hook_m, sub_m[t]); compose(out, t, hook_img, subs)
        enc.stdin.write(np.clip(out + 0.5, 0, 255).astype(np.uint8).tobytes())
        if t % 50 == 0:
            print("frame", t, flush=True)
    enc.stdin.close(); enc.wait()

if __name__ == "__main__":
    main()
