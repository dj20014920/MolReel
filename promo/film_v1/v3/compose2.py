"""Multi-shot green-screen composite for the privacy-film reel.

usage: compose2.py plan.json out.mp4 [t_from t_to]   (optional range renders only those output seconds)
plan keys:
  fps, duration, zoom (crop zoom, anchored bottom-centre), sources {name: {video, track}},
  shots: [{t0, t1, src, st0}]  -- footage shots, src time = st0 + (t - t0)
         [{t0, t1, insert: ui_name_or_seq, bg_src, bg_st}] -- full-frame screen insert over blurred footage
  screen: [{t0, t1, ui | seq [[t, ui]] | video {file, overlay, dt}}]  screen content by output time
  bright: [[t, level]]  screen brightness multiplier (piecewise linear)
  ui_dir, captions: {hook: png, subs: [{t0, t1, png}]}
"""
import json, subprocess, sys
import cv2
import numpy as np

plan = json.load(open(sys.argv[1]))
OUT = sys.argv[2]
RANGE = (float(sys.argv[3]), float(sys.argv[4])) if len(sys.argv) > 4 else None
W, H = 1080, 1920
SW, SH = 780, 1688            # screen raster (2x of 390x844)
FPS = plan["fps"]
UI_DIR = plan["ui_dir"]
ZOOM = plan.get("zoom", 1.0)


def interp(pts, t):
    return float(np.interp(t, [p[0] for p in pts], [p[1] for p in pts]))


class Src:
    def __init__(self, video, track):
        cap = cv2.VideoCapture(video)
        self.fps = cap.get(cv2.CAP_PROP_FPS)
        self.frames = []
        while True:
            ok, f = cap.read()
            if not ok:
                break
            self.frames.append(f)
        self.Q = np.array([o["quad"] for o in json.load(open(track))["frames"]], np.float32) if track else None

    def at(self, st):
        i = int(np.clip(round(st * self.fps), 0, len(self.frames) - 1))
        return i, self.frames[i]


SRC = {k: Src(v["video"], v.get("track")) for k, v in plan["sources"].items()}
VID = {}


def vid(file):
    if file not in VID:
        VID[file] = Src(file, None)
    return VID[file]


_cache = {}
def ui(name):
    if name not in _cache:
        im = cv2.imread(f"{UI_DIR}/{name}.png", cv2.IMREAD_UNCHANGED)
        if im is None:
            raise SystemExit(f"missing ui {name}")
        if im.shape[2] == 3:
            im = np.dstack([im, np.full(im.shape[:2], 255, np.uint8)])
        if im.shape[1] != SW:
            im = cv2.resize(im, (SW, SH), interpolation=cv2.INTER_AREA)
        _cache[name] = im.astype(np.float32)
    return _cache[name]


def over(dst, src, x=0, y=0, alpha=1.0):
    h, w = src.shape[:2]
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(dst.shape[1], x + w), min(dst.shape[0], y + h)
    if x1 <= x0 or y1 <= y0:
        return
    s = src[y0 - y:y1 - y, x0 - x:x1 - x]
    a = s[:, :, 3:4] / 255.0 * alpha
    dst[y0:y1, x0:x1] = dst[y0:y1, x0:x1] * (1 - a) + s[:, :, :3] * a


def cover(f, w, h):
    fh, fw = f.shape[:2]
    s = max(w / fw, h / fh)
    r = cv2.resize(f, (int(fw * s + 1), int(fh * s + 1)), interpolation=cv2.INTER_AREA)
    oy = (r.shape[0] - h) // 2; ox = (r.shape[1] - w) // 2
    return r[oy:oy + h, ox:ox + w].astype(np.float32)


def screen_at(t):
    scr = np.zeros((SH, SW, 3), np.float32)
    for ev in plan["screen"]:
        if not (ev["t0"] <= t < ev["t1"]):
            continue
        if "ui" in ev:
            over(scr, ui(ev["ui"]))
        elif "seq" in ev:
            over(scr, ui([u for (tt, u) in ev["seq"] if tt <= t][-1]))
        elif "video" in ev:
            v = vid(ev["video"])
            _, f = v.at((t - ev["t0"] + ev.get("dt", 0)) % (len(v.frames) / v.fps))
            scr[:] = cover(f, SW, SH)
            if ev.get("overlay"):
                over(scr, ui(ev["overlay"]))
        elif "slide" in ev:  # vertical slide-in of an overlay ui (control centre pull-down)
            p = np.clip((t - ev["t0"]) / ev.get("dur", 0.25), 0, 1)
            p = 1 - (1 - p) ** 3
            if ev.get("base"):
                over(scr, ui(ev["base"]))
            im = ui(ev["slide"])
            over(scr, im, 0, int(-SH * (1 - p)), p)
    for ev in plan.get("taps", []):  # touch feedback, coords in 390x844 points
        k = (t - ev["t"]) / 0.32
        if 0 <= k < 1:
            ov = scr.copy()
            cv2.circle(ov, (int(ev["x"] * 2), int(ev["y"] * 2)), int(34 + 40 * k), (255, 255, 255), -1, cv2.LINE_AA)
            a = 0.45 * (1 - k)
            scr = scr * (1 - a) + ov * a
    scr = scr * interp(plan["bright"], t)
    for ev in plan["screen"]:
        if ev.get("split") and ev["t0"] <= t < ev["t1"]:
            # right half: privacy film seen head-on = less light (~60-85% transmittance), a bit flatter
            p = np.clip((t - ev.get("t_split", ev["t0"])) / 0.35, 0, 1)
            xs = int(SW * (1 - 0.5 * p))
            r = scr[:, xs:]
            g = r.mean(2, keepdims=True)
            scr[:, xs:] = (r * 0.8 + g * 0.2) * 0.62 + 4
            scr[:, max(0, xs - 2):xs + 2] = 255
            for lab, x in (("lab_nofilm", SW // 4), ("lab_film", SW * 3 // 4)):
                im = ui(lab) if False else LAB[lab]
                over(scr, im, x - im.shape[1] // 2, 150, p)
    return scr


LAB = {k: cv2.resize(cv2.imread(plan.get("lab_dir", "caps") + f"/{k}.png", cv2.IMREAD_UNCHANGED), None, fx=0.95, fy=0.95, interpolation=cv2.INTER_AREA).astype(np.float32) for k in ("lab_nofilm", "lab_film")}
RAD = 88
smask = np.zeros((SH, SW), np.uint8)
cv2.rectangle(smask, (RAD, 0), (SW - RAD, SH), 255, -1)
cv2.rectangle(smask, (0, RAD), (SW, SH - RAD), 255, -1)
for cx, cy in [(RAD, RAD), (SW - RAD, RAD), (RAD, SH - RAD), (SW - RAD, SH - RAD)]:
    cv2.circle(smask, (cx, cy), RAD, 255, -1)
SRC_RECT = np.float32([[0, 0], [SW, 0], [SW, SH], [0, SH]])


def zoom_frame(f, q=None, crop=None):
    """crop [x0, y0, h] (source px, 9:16 box) scaled to 1080x1920; transform quad likewise."""
    fh, fw = f.shape[:2]
    x0, y0, ch = crop if crop else (0, 0, fh)
    cw = ch * 9 / 16
    z = H / ch
    M = np.float32([[z, 0, -x0 * z], [0, z, -y0 * z]])
    out = cv2.warpAffine(f, M, (W, H), flags=cv2.INTER_LANCZOS4)
    if q is not None:
        q = (q - [x0, y0]) * z
    return out, q


def footage(shot, t):
    src = SRC[shot["src"]]
    st = shot["st0"] + (t - shot["t0"]) * shot.get("rate", 1.0)
    i, f = src.at(st)
    fz, q = zoom_frame(f, src.Q[i].copy(), plan['sources'][shot['src']].get('crop'))
    c = q.mean(0); q = c + (q - c) * plan.get("expand", 1.015)
    scr = screen_at(t)
    Hm = cv2.getPerspectiveTransform(SRC_RECT, q.astype(np.float32))
    warped = cv2.warpPerspective(scr, Hm, (W, H), flags=cv2.INTER_LINEAR)
    wmask = cv2.warpPerspective(smask, Hm, (W, H), flags=cv2.INTER_LINEAR).astype(np.float32) / 255
    fb, fg, fr = [fz[:, :, k].astype(np.int16) for k in range(3)]
    gd = (fg - np.maximum(fr, fb)).astype(np.float32)
    # soft chroma key: 1 = green screen, 0 = anything else (finger, notch, bezel)
    key = np.clip((gd - 14.0) / 32.0, 0, 1)
    inside = wmask > 0.5
    # small non-green specks fully inside the screen (Veo marks, glare dots) count as screen, not occluders
    nong = ((gd < 22) & inside).astype(np.uint8)
    n, lab, st, _ = cv2.connectedComponentsWithStats(nong, 8)
    ring = inside & ~cv2.erode(inside.astype(np.uint8), np.ones((25, 25), np.uint8)).astype(bool)
    touch = np.zeros(n, bool); touch[np.unique(lab[ring & (nong > 0)])] = True
    speck = (st[:, cv2.CC_STAT_AREA] < 2500) & ~touch
    speck[0] = False
    key = np.where(speck[lab] & inside, 1.0, key)
    key = cv2.GaussianBlur(key, (9, 9), 2.2)  # source chroma is 4:2:0 at 720p -> soften blocky key edges
    m = (wmask * key)[:, :, None]
    fo = fz.astype(np.float32)
    g_lim = (fo[:, :, 2] + fo[:, :, 0]) * 0.5  # classic despill: green capped at mean(R, B)
    near = cv2.dilate((wmask > 0.01).astype(np.uint8), np.ones((141, 141), np.uint8)) > 0
    hue = cv2.cvtColor(fz, cv2.COLOR_BGR2HSV)[:, :, 0]
    near &= (hue > 22) & (hue < 95) & (fo[:, :, 1] > fo[:, :, 0])  # yellow-to-green tinted pixels only (spill)
    fo[:, :, 1] = np.where(near, np.minimum(fo[:, :, 1], g_lim), fo[:, :, 1])
    lum = cv2.cvtColor(fz, cv2.COLOR_BGR2GRAY).astype(np.float32)
    refl = np.clip(lum - 205, 0, 255)[:, :, None] * 0.2
    warped = cv2.GaussianBlur(warped, (3, 3), 0.6) + refl
    return fo * (1 - m) + warped * m


def insert(shot, t):
    src = SRC[shot["bg_src"]]
    _, f = src.at(shot["bg_st"] + (t - shot["t0"]))
    bg, _ = zoom_frame(f, None, plan['sources'][shot['bg_src']].get('crop'))
    bg = cv2.GaussianBlur(bg, (0, 0), 22).astype(np.float32) * 0.45
    scr = screen_at(t)
    p = np.clip((t - shot["t0"]) / 0.22, 0, 1); p = 1 - (1 - p) ** 3
    sc = 0.57 + 0.03 * p + 0.02 * (t - shot["t0"]) / max(0.1, shot["t1"] - shot["t0"])
    w, h = int(SW * sc / 0.722), int(SH * sc / 0.722)  # 0.722 * 1.0 -> fills ~1.0 width
    w = int(W * sc); h = int(w * SH / SW)
    im = cv2.resize(scr, (w, h), interpolation=cv2.INTER_AREA)
    mk = cv2.resize(smask, (w, h), interpolation=cv2.INTER_AREA).astype(np.float32)
    x, y = (W - w) // 2, int(H * 0.625 - h / 2)
    sh = np.zeros((H, W), np.float32)
    cv2.rectangle(sh, (x + 10, y + 30), (x + w - 10, y + h + 10), 1, -1)
    sh = cv2.GaussianBlur(sh, (0, 0), 30)[:, :, None]
    bg = bg * (1 - 0.55 * sh)
    rgba = np.dstack([im, mk])
    over(bg, rgba, x, y, p)
    return bg


caps = plan["captions"]
hook = cv2.imread(caps["hook"], cv2.IMREAD_UNCHANGED).astype(np.float32) if caps.get("hook") else None
subs = [(s["t0"], s["t1"], cv2.imread(s["png"], cv2.IMREAD_UNCHANGED).astype(np.float32), s.get("cy", plan.get("sub_cy", 470))) for s in caps["subs"]]
HOOK_CY = plan.get("hook_cy", 190)
_y = np.arange(H, dtype=np.float32)
SCRIM = (1 - 0.55 * np.clip(1 - _y / 560, 0, 1) ** 1.4)[:, None, None]


def put_center(out, img, cx, cy, scale=1.0, alpha=1.0):
    if scale != 1.0:
        img = cv2.resize(img, None, fx=scale, fy=scale, interpolation=cv2.INTER_LINEAR)
    h, w = img.shape[:2]
    over(out, img, int(cx - w / 2), int(cy - h / 2), alpha)


def pop(k):
    if k >= 6:
        return 1.0, 1.0
    return [0.86, 0.97, 1.05, 1.03, 1.01, 1.0][k], min(1.0, (k + 1) / 3)


n_out = int(round(plan["duration"] * FPS))
frames_idx = range(n_out) if RANGE is None else range(int(RANGE[0] * FPS), int(RANGE[1] * FPS))
ff = None
if not OUT.endswith("/"):
    ff = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", f"{W}x{H}",
                           "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "17",
                           "-pix_fmt", "yuv420p", OUT], stdin=subprocess.PIPE)
rng = np.random.default_rng(1)
for n in frames_idx:
    t = n / FPS
    shot = [s for s in plan["shots"] if s["t0"] <= t < s["t1"]][-1]
    out = insert(shot, t) if "insert" in shot else footage(shot, t)
    out *= SCRIM
    if hook is not None:
        put_center(out, hook, W / 2, HOOK_CY, plan.get("hook_scale", 1.0))
    for (t0, t1, im, cy) in subs:
        if t0 <= t < t1:
            s, a = pop(int((t - t0) * FPS))
            put_center(out, im, W / 2, cy, s * plan.get("sub_scale", 1.0), a)
    out += rng.normal(0, 1.6, out.shape).astype(np.float32)
    o8 = np.clip(out, 0, 255).astype(np.uint8)
    if ff:
        ff.stdin.write(o8.tobytes())
    else:
        cv2.imwrite(f"{OUT}f_{n:04d}.jpg", o8, [cv2.IMWRITE_JPEG_QUALITY, 88])
    if n % 48 == 0:
        print(f"{t:5.2f}s", flush=True)
if ff:
    ff.stdin.close(); ff.wait()
print("done", OUT)
