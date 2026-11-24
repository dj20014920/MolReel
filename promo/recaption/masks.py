"""v7.MOV 에 구워진 옛 자막의 픽셀 마스크를 만든다 (밴드 y=50..570).

사용: python masks.py band.raw masks.npz
 - hook: 상단 3줄 고정 자막 (시간 표준편차가 ~0인 픽셀)
 - sub[t]: 하단 한 줄 자막. 색 휴리스틱(흰 속+검정 외곽 / 노랑 / 보라 말풍선) 을
   자막이 안 바뀌는 구간 안에서 교집합 → 배경 오탐 제거
"""
import sys
import numpy as np
import cv2

H, W = 520, 1080
HOOK_ROWS = 330          # 밴드 기준 0..330 = 영상 y 50..380
SUB_Y0, SUB_Y1 = 370, 500  # 밴드 기준 (영상 y 420..550)

a = np.fromfile(sys.argv[1], np.uint8).reshape(-1, H, W, 3)  # RGB
N = len(a)

# ---------- 상단 고정 자막 ----------
std = a.astype(np.float32).std(axis=0).mean(axis=2)
hook = np.zeros((H, W), bool)
hook[:HOOK_ROWS] = std[:HOOK_ROWS] < 3.0
hook = cv2.morphologyEx(hook.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
hook = cv2.dilate(hook, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13))).astype(bool)
hook[HOOK_ROWS + 10:] = False
print("hook px", hook.sum())

# ---------- 하단 자막: 프레임별 후보 ----------
k_out = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15))
def cand(fr):
    r, g, b = [fr[..., i].astype(np.int16) for i in range(3)]
    white = (np.minimum(np.minimum(r, g), b) >= 225)
    yellow = (r >= 235) & (g >= 190) & (b <= 90)
    dark = ((r + g + b) < 90).astype(np.uint8)
    near_dark = cv2.dilate(dark, k_out).astype(bool)
    purple = (b >= 200) & (r >= 55) & (r <= 150) & (g >= 45) & (g <= 125) & ((b - r) >= 80)
    m = ((white | yellow) & near_dark) | purple
    out = np.zeros((H, W), bool)
    out[SUB_Y0:SUB_Y1] = m[SUB_Y0:SUB_Y1]
    return out

C = np.stack([cand(a[t]) for t in range(N)])
cnt = C.sum(axis=(1, 2))
print("cand count head", cnt[:10], "...")

# ---------- 구간 분할: 이웃 프레임과 겹침(IoU) 이 낮으면 새 자막 ----------
# 팝 애니메이션(1~4프레임) 조각은 뒤따르는 긴 구간에 붙이고, 자막이 바뀌는 곳(긴 구간의 끝)에서 자른다.
# 17.33~19.4초 구간은 배경 흔들림으로 조각나서 수동 경계(398, 446)를 넣었다.
def iou(x, y):
    u = (x | y).sum()
    return 1.0 if u == 0 else (x & y).sum() / u
dil = [cv2.dilate(c.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool) for c in C]
starts = [0]
for t in range(1, N):
    if iou(C[t], dil[t - 1]) < 0.55 and iou(dil[t], C[t - 1]) < 0.55:
        starts.append(t)
starts.append(N)
runs = list(zip(starts, starts[1:]))
cuts = sorted({e for s0, e in runs if e - s0 >= 12} | {446, N})
bounds = [0] + cuts
print("segments", list(zip(bounds, bounds[1:])))

sub = np.zeros((N, H, W), bool)
k_fin = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13))
for b0, b1 in zip(bounds, bounds[1:]):
    has = np.where(cnt[b0:b1] > 800)[0] + b0     # 자막이 실제로 보이는 프레임
    if len(has) < 4:
        continue
    core = C[has].mean(axis=0) >= 0.6             # 대부분의 프레임에서 후보 → 고정 자막
    core = cv2.dilate(core.astype(np.uint8), k_fin).astype(bool)
    if core.sum() < 200:
        continue
    box = cv2.dilate(core.astype(np.uint8), np.ones((61, 61), np.uint8)).astype(bool)
    for t in range(b0, b1):
        if cnt[t] == 0:
            continue
        near = cv2.dilate((C[t] & box).astype(np.uint8), k_fin).astype(bool)
        sub[t] = core | near
    print(f"seg {b0}-{b1} ({b0/22.96:.2f}-{b1/22.96:.2f}s) text frames {len(has)} core px {core.sum()}")

np.savez_compressed(sys.argv[2], hook=hook, sub=np.packbits(sub, axis=2), bounds=np.array(bounds))
