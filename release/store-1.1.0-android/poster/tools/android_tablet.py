#!/usr/bin/env python3
"""Android tablet posters from real 1600x2560 emulator captures. 10-inch 1440x2560, 7-inch 1080x1920 (Play needs 16:9 or 9:16) (same art scaled).
usage: android_tablet.py <outdir>"""
import sys
from pathlib import Path
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent))
import poster_lib as P
from android_phone_copy import COPY

TAB = Path("/Users/dj/Desktop/몰릴/release/store-1.1.0-android/poster/raw-tablet")
OUT = Path(sys.argv[1]); (OUT / "10in").mkdir(parents=True, exist_ok=True); (OUT / "7in").mkdir(exist_ok=True)
W, H = 1440, 2560

for lang in ("ko", "en"):
    c = COPY[lang]
    home = Image.open(TAB / f"{lang}-home.png").convert("RGB")
    pick = Image.open(TAB / f"{lang}-picker.png").convert("RGB")
    disc = Image.open(TAB / f"{lang}-disclosure.png").convert("RGB")
    jobs = [(1, True, P.split_dim(home, 0.62, 0.30)), (2, False, pick), (3, True, home), (4, False, disc)]
    for n, dark, shot in jobs:
        head, sub = c[n]
        out = OUT / "10in" / f"tablet10-{lang}-0{n}.png"
        P.render(W, H, lang, head, sub, shot, dark, out, phone_frac=0.96, bez_frac=0.02, outer_frac=0.05, text_scale=1.3,
                 inner_frac=0.035, top_two=0.47, top_one=0.47, tag=c["tag"] if n == 1 else None)
        Image.open(out).resize((1080, 1920), Image.LANCZOS).save(OUT / "7in" / f"tablet7-{lang}-0{n}.png", optimize=True)
print(sorted(p.name for p in OUT.rglob("*.png")))
