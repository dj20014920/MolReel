"""Sub-pixel screen tracking.
For each side of the green screen, cast scanlines perpendicular to the previous edge estimate,
locate the green->bezel transition with linear interpolation of a continuous greenness map,
then fit the side robustly. Sides that are mostly hidden by a finger are carried from the
previous frame and moved with the visible sides.
usage: track4.py video out.json
"""
import json, sys
import cv2
import numpy as np
from track3 import screen_region, fit_quad

NS = 48            # scanlines per side
SPAN = 14          # search +/- px around the predicted edge

def greenness(f):
    b, g, r = [f[:, :, k].astype(np.float32) for k in range(3)]
    return cv2.GaussianBlur(g - np.maximum(r, b), (3, 3), 0.7)

def side_points(G, a, b, inward):
    """Return sub-pixel edge points along segment a->b. inward: unit normal pointing into the screen."""
    pts = []
    h, w = G.shape
    for t in np.linspace(0.16, 0.84, NS):
        p = a + (b - a) * t
        s = np.arange(-SPAN, SPAN + 1, 0.5, dtype=np.float32)
        xy = p[None, :] + s[:, None] * inward[None, :]
        if xy[:, 0].min() < 0 or xy[:, 1].min() < 0 or xy[:, 0].max() >= w - 1 or xy[:, 1].max() >= h - 1:
            pts.append(None); continue
        xy = xy.astype(np.float32)
        v = cv2.remap(G, xy[:, 0].reshape(1, -1).copy(), xy[:, 1].reshape(1, -1).copy(), cv2.INTER_LINEAR).ravel()
        inside = np.median(v[-8:]); outside = np.median(v[:8])
        if inside - outside < 25:          # no clean green->dark transition (occluded)
            pts.append(None); continue
        thr = (inside + outside) / 2
        # last crossing from outside to inside going inward
        idx = np.where((v[:-1] < thr) & (v[1:] >= thr))[0]
        if len(idx) == 0:
            pts.append(None); continue
        k = idx[-1]
        frac = (thr - v[k]) / max(1e-6, v[k + 1] - v[k])
        pts.append(xy[k] + (xy[k + 1] - xy[k]) * frac)
    return pts

def robust_line(P):
    P = np.array(P, np.float32)
    best = None
    for _ in range(3):
        line = cv2.fitLine(P.reshape(-1, 1, 2), cv2.DIST_HUBER, 0, 0.01, 0.01).ravel()
        d = np.abs((P - line[2:]) @ np.array([-line[1], line[0]]))
        keep = d < max(0.8, np.median(d) * 2.5)
        best = (line, keep.sum())
        if keep.all():
            break
        P = P[keep]
        if len(P) < 8:
            break
    return best

def intersect(l1, l2):
    A = np.array([[l1[0], -l2[0]], [l1[1], -l2[1]]])
    rhs = np.array([l2[2] - l1[2], l2[3] - l1[3]])
    s = np.linalg.solve(A, rhs)
    return np.array([l1[2] + s[0] * l1[0], l1[3] + s[0] * l1[1]], np.float32)

def line_from(a, b):
    v = (b - a) / np.linalg.norm(b - a)
    return np.array([v[0], v[1], a[0], a[1]], np.float32)

cap = cv2.VideoCapture(sys.argv[1]); fps = cap.get(cv2.CAP_PROP_FPS)
out = []; prev = None; i = 0
while True:
    ok, f = cap.read()
    if not ok:
        break
    G = greenness(f)
    if prev is None:
        _, pts = screen_region(f); prev = fit_quad(pts)
    q = prev.copy()
    c = q.mean(0)
    lines, ok_side = [], []
    for s in range(4):
        a, b = q[s], q[(s + 1) % 4]
        mid = (a + b) / 2
        n = np.array([-(b - a)[1], (b - a)[0]]); n /= np.linalg.norm(n)
        if np.dot(c - mid, n) < 0:
            n = -n
        P = [p for p in side_points(G, a, b, n) if p is not None]
        good = False
        if len(P) >= 10:
            line, nin = robust_line(P)
            # points must cover both halves of the side (the notch or a finger can hide the middle/one end)
            u = (b - a) / np.linalg.norm(b - a)
            proj = (np.array(P) - a) @ u / np.linalg.norm(b - a)
            good = nin >= 8 and proj.min() < 0.35 and proj.max() > 0.65
        lines.append(line if good else line_from(a, b)); ok_side.append(good)
    newq = np.array([intersect(lines[(k - 1) % 4], lines[k]) for k in range(4)], np.float32)
    if not all(ok_side):
        # hidden side: move the previous edge with the motion of the corners on fully visible sides
        vis = [k for k in range(4) if ok_side[(k - 1) % 4] and ok_side[k]]
        if vis:
            shift = (newq[vis] - prev[vis]).mean(0)
            for s in range(4):
                if not ok_side[s]:
                    lines[s] = line_from(prev[s] + shift, prev[(s + 1) % 4] + shift)
            newq = np.array([intersect(lines[(k - 1) % 4], lines[k]) for k in range(4)], np.float32)
        else:
            newq = prev.copy()
    out.append({"t": round(i / fps, 3), "quad": newq.round(3).tolist(), "sides": [bool(x) for x in ok_side]})
    prev = newq; i += 1

Q = np.array([o["quad"] for o in out])
# light centred smoothing (no lag): [1,2,1]/4
Qs = Q.copy(); Qs[1:-1] = (Q[:-2] + 2 * Q[1:-1] + Q[2:]) / 4
for o, qq in zip(out, Qs):
    o["quad"] = qq.round(3).tolist()
json.dump({"fps": fps, "frames": out}, open(sys.argv[2], "w"))
jit = np.abs(np.diff(Qs, 2, axis=0)).max(axis=(1, 2))
hid = sum(1 for o in out if not all(o["sides"]))
print("frames", len(out), "frames with hidden side", hid)
print("2nd-diff jitter px: median", np.median(jit).round(3), "p95", np.percentile(jit, 95).round(3), "max", jit.max().round(3))
