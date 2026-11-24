#!/usr/bin/env python3
"""iPad 13-inch (2064x2752) posters: same art as the iPhone set, real iPhone-app captures in a phone frame. usage: ipad.py <outdir>"""
import sys
from pathlib import Path
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent))
import poster_lib as P

SHOTS = Path("/private/tmp/claude-501/-Users-dj-Desktop---/37833253-f913-4cf7-aa8d-ffc9cbc1fa04/scratchpad/shots")
OUT = Path(sys.argv[1]); OUT.mkdir(parents=True, exist_ok=True)
W, H = 2064, 2752
src = open(Path(__file__).parent / "make_posters.py", encoding="utf-8").read()
ns = {}
exec(src[src.index("COPY = {"):src.index("def dim(img):")], ns)
COPY = ns["COPY"]

for lang in ("ko", "en"):
    c = COPY[lang]
    light_pick = Image.open(SHOTS / f"flow-{lang}-light-picker.png").convert("RGB")
    jobs = [
        (1, True, P.split_dim(light_pick, 0.64, 0.58)),
        (2, False, light_pick),
        (3, True, Image.open(SHOTS / f"flow-{lang}-dark-name.png").convert("RGB")),
        (4, False, Image.open(SHOTS / f"flow-{lang}-light-home.png").convert("RGB")),
    ]
    for n, dark, shot in jobs:
        head, sub = c[n]
        P.render(W, H, lang, head, sub, shot, dark, OUT / f"ipad-{lang}-0{n}.png", phone_frac=0.56,
                 top_two=(0.445 if n == 1 else 0.405), top_one=0.33, tag=c["tag"] if n == 1 else None)
print(sorted(p.name for p in OUT.iterdir()))
