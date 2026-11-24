#!/usr/bin/env python3
"""Galaxy/Android phone posters (1080x1920) from the 1.1.0 emulator captures. usage: android_phone.py <outdir>"""
import sys
from pathlib import Path
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent))
import poster_lib as P

RAW = Path("/Users/dj/Desktop/몰릴/release/store-1.1.0-android/raw")
OUT = Path(sys.argv[1]); OUT.mkdir(parents=True, exist_ok=True)
W, H = 1080, 1920

COPY = {
    "ko": {
        "tag": "예시 화면",
        1: (["사생활 보호 필름", "대신 *앱*으로."], ["앱을 열 때마다 화면이 알아서 어두워져서", "옆 사람 눈에 덜 띄어요."]),
        2: (["들키기 싫은 앱만", "*쏙* 골라요."], ["어둡게 할 앱을 목록에서", "눌러 고르면 끝이에요."]),
        3: (["얼마나 어둡게 할지,", "*직접* 정해요."], ["막대를 밀어서", "마음에 드는 밝기를 골라 주세요."]),
        4: (["필요한 권한은", "*딱 하나*예요."], ["어떤 앱이 열렸는지만 보고,", "화면 속 내용은 읽지 않아요."]),
    },
    "en": {
        "tag": "Illustration",
        1: (["Privacy film?", "Try an *app*."], ["Your screen dims on its own when you open an app,", "so people nearby see less."]),
        2: (["Dim only the apps", "you *choose*."], ["Pick them from the list,", "and you’re done."]),
        3: (["You decide", "how *dark*."], ["Slide the bar to the", "brightness you like."]),
        4: (["Just *one*", "permission."], ["It only sees which app is open,", "never what’s on your screen."]),
    },
}

for lang in ("ko", "en"):
    c = COPY[lang]
    home = Image.open(RAW / f"{lang}-1-home.png").convert("RGB")
    pick = Image.open(RAW / f"{lang}-3-picker.png").convert("RGB")
    disc = Image.open(RAW / f"{lang}-2-disclosure.png").convert("RGB")
    jobs = [
        (1, True, P.split_dim(home, 0.60, 0.40)),
        (2, False, pick),
        (3, True, home),
        (4, False, disc),
    ]
    for n, dark, shot in jobs:
        head, sub = c[n]
        P.render(W, H, lang, head, sub, shot, dark, OUT / f"android-{lang}-0{n}.png",
                 phone_frac=0.76, inner_frac=0.085, outer_frac=0.115, top_two=0.335, top_one=0.27, tag=c["tag"] if n == 1 else None)
print(sorted(p.name for p in OUT.iterdir()))
