"""Precise per-frame screen quad: robust line fit on each side of the green region.
usage: track3.py video out.json
Corners are intersections of the four fitted edge lines (perspective-correct, sub-pixel).
Points near rounded corners and points in finger dents are excluded from each fit.
"""
import json, sys
import cv2
import numpy as np

def green_mask(f):
    b, g, r = [f[:, :, k].astype(np.int16) for k in range(3)]
    return ((g - np.maximum(r, b)) > 22) & (g > 45)

def screen_region(f):
    m = green_mask(f).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    n, lab, st, _ = cv2.connectedComponentsWithStats(m)
    k = 1 + int(np.argmax(st[1:, cv2.CC_STAT_AREA]))
    blob = (lab == k).astype(np.uint8)
    cnts, _ = cv2.findContours(blob, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    c = max(cnts, key=cv2.contourArea)
    filled = np.zeros_like(blob)
    cv2.drawContours(filled, [c], -1, 1, -1)  # fills interior holes (glare, drawn artifacts)
    return filled, c[:, 0, :].astype(np.float32)

def order(box):
    s = box.sum(1); d = np.diff(box, axis=1).ravel()
    return np.array([box[np.argmin(s)], box[np.argmin(d)], box[np.argmax(s)], box[np.argmax(d)]], np.float32)

def fit_quad(pts, prev=None):
    hull = cv2.convexHull(pts)
    rect = order(cv2.boxPoints(cv2.minAreaRect(hull)))
    lines = []
    for i in range(4):
        a, b = rect[i], rect[(i + 1) % 4]
        v = b - a; L = np.linalg.norm(v); u = v / L
        nrm = np.array([-u[1], u[0]])
        rel = pts - a
        t = rel @ u / L
        d = np.abs(rel @ nrm)
        sel = pts[(t > 0.14) & (t < 0.86) & (d < 5)]
        if len(sel) < 30:
            sel = pts[(t > 0.1) & (t < 0.9) & (d < 9)]
        line = cv2.fitLine(sel.reshape(-1, 1, 2), cv2.DIST_HUBER, 0, 0.01, 0.01).ravel()
        # second pass: drop points far from the first fit
        p0, dv = line[2:], line[:2]
        dd = np.abs((sel - p0) @ np.array([-dv[1], dv[0]]))
        sel2 = sel[dd < 1.5]
        if len(sel2) > 20:
            line = cv2.fitLine(sel2.reshape(-1, 1, 2), cv2.DIST_HUBER, 0, 0.01, 0.01).ravel()
        lines.append(line)
    q = []
    for i in range(4):  # corner i = intersection of side (i-1) and side i
        l1, l2 = lines[(i - 1) % 4], lines[i]
        A = np.array([[l1[0], -l2[0]], [l1[1], -l2[1]]])
        rhs = np.array([l2[2] - l1[2], l2[3] - l1[3]])
        s = np.linalg.solve(A, rhs)
        q.append([l1[2] + s[0] * l1[0], l1[3] + s[0] * l1[1]])
    return np.array(q, np.float32)

if __name__ == "__main__":
    cap = cv2.VideoCapture(sys.argv[1]); fps = cap.get(cv2.CAP_PROP_FPS)
    out = []; i = 0
    while True:
        ok, f = cap.read()
        if not ok:
            break
        filled, pts = screen_region(f)
        q = fit_quad(pts)
        # IoU between the quad polygon and the filled green region (sanity metric)
        poly = np.zeros_like(filled); cv2.fillConvexPoly(poly, np.round(q * 16).astype(np.int32), 1, cv2.LINE_AA, 4)
        inter = (poly & filled).sum(); uni = (poly | filled).sum()
        out.append({"t": round(i / fps, 3), "quad": q.round(3).tolist(), "iou": round(float(inter / uni), 4)})
        i += 1
    json.dump({"fps": fps, "frames": out}, open(sys.argv[2], "w"))
    ious = np.array([o["iou"] for o in out])
    print("frames", len(out), "iou min/median", ious.min().round(4), np.median(ious).round(4))
    Q = np.array([o["quad"] for o in out])
    jit = np.abs(np.diff(Q, 2, axis=0)).max(axis=(1, 2))
    print("2nd-diff corner jitter px: median", np.median(jit).round(3), "p95", np.percentile(jit, 95).round(3), "max", jit.max().round(3))
