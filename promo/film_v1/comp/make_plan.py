import json
S = '/private/tmp/claude-501/-Users-dj-Desktop---/dccd5c3a-3343-4366-bfd3-0811c66d1c32/scratchpad'
D = 20.0; DIM = 0.22
caps = {"hook": {"lines": [[["사생활 보호 필름", "w"]], [["사지 마세요", "tag"]]]},
  "subs": [
    {"t0": 0.25, "t1": 2.55, "runs": [["옆 사람 ", "w"], ["다 보고 있음", "y"]]},
    {"t0": 2.6, "t1": 4.4, "runs": [["밖에서 X 켜기 전", "w"]]},
    {"t0": 4.4, "t1": 5.5, "runs": [["밝기부터 ", "w"], ["↓↓↓", "y"]]},
    {"t0": 5.56, "t1": 7.45, "runs": [["나오면 또 ", "w"], ["밝기 ↑", "y"], [" 매번…", "w"]]},
    {"t0": 7.5, "t1": 10.1, "runs": [["필름은 ", "w"], ["집에서도 어두움", "y"]]},
    {"t0": 10.15, "t1": 12.5, "runs": [["어둡게 볼 ", "w"], ["앱만 골라두면", "y"]]},
    {"t0": 12.55, "t1": 14.95, "runs": [["열자마자 ", "w"], ["바로 어둡게", "y"]]},
    {"t0": 14.95, "t1": 15.82, "runs": [["나오면 ", "w"], ["원래 밝기", "y"]]},
    {"t0": 15.85, "t1": 17.45, "runs": [["아이폰 · 갤럭시 ", "w"], ["둘 다 OK", "y"]]},
    {"t0": 17.45, "t1": D, "runs": [["스토어에서 ", "w"], ["'몰릴'", "y"], [" 검색", "w"]]},
  ]}
json.dump(caps, open('captions.json', 'w'), ensure_ascii=False, indent=1)
cc_down = [[3.15 + i * 0.11, f'cc_{l}'] for i, l in enumerate([100, 90, 80, 70, 60, 50, 40, 30, 20, 12])]
cc_up = [[6.2 + i * 0.08, f'cc_{l}'] for i, l in enumerate([20, 30, 40, 50, 60, 70, 80, 90, 100])]
plan = {
 "fps": 24, "duration": D, "ui_dir": S + "/ui/ui2", "expand": 1.015,
 "sources": {
   "A": {"video": S + "/src/A.mp4", "track": "track_A.json", "crop": [72, 183, 1075]},
   "B": {"video": S + "/src/B.mp4", "track": "track_B.json", "crop": [56, 95, 1185]},
   "C": {"video": S + "/src/C.mp4", "track": "track_C.json", "crop": [100, 211, 985]}},
 "shots": [
   {"t0": 0.0, "t1": 2.55, "src": "C", "st0": 1.55},
   {"t0": 2.55, "t1": 4.6, "src": "B", "st0": 1.55},
   {"t0": 4.6, "t1": 7.45, "src": "A", "st0": 0.5},
   {"t0": 7.45, "t1": 10.1, "src": "A", "st0": 3.6},
   {"t0": 10.1, "t1": 12.5, "insert": True, "bg_src": "B", "bg_st": 4.0},
   {"t0": 12.5, "t1": 13.75, "src": "A", "st0": 0.45},
   {"t0": 13.75, "t1": 15.82, "src": "A", "st0": 2.5},
   {"t0": 15.82, "t1": D + 1, "src": "C", "st0": 4.3, "rate": 0.86}],
 "screen": [
   {"t0": 0, "t1": 2.8, "ui": "home_before"},
   {"t0": 2.8, "t1": 3.15, "slide": "cc_100", "dur": 0.3},
   {"t0": 3.15, "t1": 4.5, "seq": cc_down},
   {"t0": 4.5, "t1": 4.88, "ui": "home_before"},
   {"t0": 4.88, "t1": 5.9, "ui": "x_feed"},
   {"t0": 5.9, "t1": 6.2, "ui": "home_before"},
   {"t0": 6.2, "t1": 6.98, "seq": cc_up},
   {"t0": 6.98, "t1": 7.45, "ui": "home_before"},
   {"t0": 7.45, "t1": 10.1, "video": S + "/src/cats.mp4", "overlay": "ig_reel", "film": True},
   {"t0": 10.1, "t1": 12.5, "seq": [[10.1, "picker0"], [10.65, "picker1"], [11.2, "picker2"], [11.75, "picker3"]]},
   {"t0": 12.5, "t1": 12.88, "ui": "home_after"},
   {"t0": 12.88, "t1": 13.75, "video": S + "/src/cats.mp4", "overlay": "ig_reel", "dt": 1.0},
   {"t0": 13.75, "t1": 14.15, "ui": "home_after"},
   {"t0": 14.15, "t1": 14.95, "video": S + "/src/dance.mp4", "overlay": "tt_video", "dt": 2.0},
   {"t0": 14.95, "t1": 15.82, "ui": "home_after"},
   {"t0": 15.82, "t1": D + 1, "seq": [[15.82, "store_empty"], [16.3, "store_typing"], [16.75, "store_typed"], [17.35, "store_result"]]}],
 "bright": [[0, 1], [3.15, 1], [4.25, 0.3], [6.25, 0.3], [6.9, 1], [7.45, 1], [12.88, 1], [12.92, DIM], [13.73, DIM], [13.77, 1],
            [14.15, 1], [14.19, DIM], [14.93, DIM], [14.97, 1], [D + 1, 1]],
 "captions": {"hook": "caps/hook.png", "subs": [dict(t0=s["t0"], t1=s["t1"], png=f"caps/sub_{i:02d}.png") for i, s in enumerate(caps["subs"])]},
 "hook_cy": 175, "sub_cy": 400,
}
json.dump(plan, open('plan.json', 'w'), indent=1)
print('ok')
