import json, sys, cv2, numpy as np
from track3 import screen_region
plan = json.load(open(sys.argv[1])); EXP = plan.get("expand", 1.015)
SW, SH = 780, 1688; RAD = 88
sm = np.zeros((SH, SW), np.uint8)
cv2.rectangle(sm, (RAD, 0), (SW - RAD, SH), 255, -1); cv2.rectangle(sm, (0, RAD), (SW, SH - RAD), 255, -1)
for cx, cy in [(RAD, RAD), (SW - RAD, RAD), (RAD, SH - RAD), (SW - RAD, SH - RAD)]: cv2.circle(sm, (cx, cy), RAD, 255, -1)
R = np.float32([[0, 0], [SW, 0], [SW, SH], [0, SH]])
for name, src in plan["sources"].items():
    cap = cv2.VideoCapture(src["video"]); Q = np.array([o["quad"] for o in json.load(open(src["track"]))["frames"]], np.float32)
    rows = []
    i = 0
    while True:
        ok, f = cap.read()
        if not ok: break
        b, g, r = [f[:, :, k].astype(np.int16) for k in range(3)]
        green = ((g - np.maximum(r, b)) > 40).astype(np.uint8)
        filled, _ = screen_region(f)
        q = Q[i]; c = q.mean(0); q = c + (q - c) * EXP
        Hm = cv2.getPerspectiveTransform(R, q.astype(np.float32))
        w = cv2.warpPerspective(sm, Hm, (f.shape[1], f.shape[0])) > 127
        leak = int((green.astype(bool) & ~w).sum())            # green visible outside our screen
        hsv = cv2.cvtColor(f, cv2.COLOR_BGR2HSV)
        gb = green.astype(bool)
        skin = ((hsv[:, :, 0] < 25) | (hsv[:, :, 0] > 160)) & (hsv[:, :, 1] > 30) & (hsv[:, :, 2] > 45) & ~gb
        dark = (hsv[:, :, 2] < 55) & ~gb
        over = int((w & ~filled.astype(bool) & ~skin & ~dark).sum())   # visible overspill (compose keeps skin/dark)
        if i in (0, 60, 120, 93):
            vis = f.copy(); vis[w & ~filled.astype(bool) & ~skin & ~dark] = (0, 0, 255); vis[gb & ~w] = (255, 0, 255)
            cv2.imwrite(f'tc_{name}_{i}.png', vis)
        area = int(filled.sum())
        rows.append((i, leak, over, area))
        i += 1
    a = np.array(rows)
    print(name, 'frames', len(a), 'leak px median/p95/max', np.median(a[:,1]), np.percentile(a[:,1],95).round(), a[:,1].max(), '| over px median/p95/max', np.median(a[:,2]), np.percentile(a[:,2],95).round(), a[:,2].max(), '| area', np.median(a[:,3]))
    worst = a[np.argsort(-(a[:,1] + a[:,2]))[:5]]
    print('  worst frames (i, leak, over):', [(int(x[0]), int(x[1]), int(x[2])) for x in worst])
