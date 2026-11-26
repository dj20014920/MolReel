"""Print finger coverage and fingertip position (390x844 pt screen coords) over time. usage: fingertip.py video track.json [step]"""
import sys, json, cv2, numpy as np
cap = cv2.VideoCapture(sys.argv[1]); fps = cap.get(cv2.CAP_PROP_FPS)
Q = np.array([o["quad"] for o in json.load(open(sys.argv[2]))["frames"]], np.float32)
step = int(sys.argv[3]) if len(sys.argv) > 3 else 3
R = np.float32([[0, 0], [390, 0], [390, 844], [0, 844]])
i = 0
while True:
    ok, f = cap.read()
    if not ok: break
    if i % step == 0:
        Hm = cv2.getPerspectiveTransform(Q[i], R)
        s = cv2.warpPerspective(f, Hm, (390, 844)).astype(np.int16)
        gd = s[:, :, 1] - np.maximum(s[:, :, 0], s[:, :, 2])
        fin = (gd < 30).astype(np.uint8)
        fin[:12] = 0; fin[:, :6] = 0; fin[:, -6:] = 0; fin[-6:] = 0
        fin[:40, 140:250] = 0  # notch
        n, lab, st, _ = cv2.connectedComponentsWithStats(fin, 8)
        if n > 1:
            k = 1 + np.argmax(st[1:, cv2.CC_STAT_AREA]); area = st[k, cv2.CC_STAT_AREA]
            ys, xs = np.where(lab == k)
            # tip: point of the blob farthest from where it enters (blob centroid of the edge-touching pixels)
            edge = (xs < 10) | (xs > 380) | (ys > 834)
            ex, ey = (xs[edge].mean(), ys[edge].mean()) if edge.any() else (390, 844)
            d = (xs - ex) ** 2 + (ys - ey) ** 2; j = np.argmax(d)
            print(f"{i / fps:5.2f}s area {area:6d} tip ({xs[j]:3d},{ys[j]:3d}) enter ({ex:.0f},{ey:.0f})")
        else:
            print(f"{i / fps:5.2f}s none")
    i += 1
