"""Render hook + subtitle PNGs with the v7-recaption style. usage: caps.py captions.json out_dir"""
import json, sys, os
sys.path.insert(0, "/Users/dj/Desktop/몰릴/promo/recaption")
import render as R  # noqa: E402

cfg = json.load(open(sys.argv[1]))
od = sys.argv[2]
os.makedirs(od, exist_ok=True)
R.render_hook(cfg["hook"]).save(f"{od}/hook.png")
for i, s in enumerate(cfg["subs"]):
    R.render_sub(s["runs"], s.get("style", "pill")).save(f"{od}/sub_{i:02d}.png")
R.render_sub([["필름 없음", "w"]], "pill").save(f"{od}/lab_nofilm.png")
R.render_sub([["필름 붙임", "y"]], "pill").save(f"{od}/lab_film.png")
print("ok", len(cfg["subs"]))
