import json
S = '/private/tmp/claude-501/-Users-dj-Desktop---/dccd5c3a-3343-4366-bfd3-0811c66d1c32/scratchpad'
D = 21.2; DIM = 0.22
caps = {"hook": {"lines": [[["사생활 보호 필름", "w"]], [["사지 마세요", "tag"]]]},
 "subs": [
  {"t0": 0.15, "t1": 2.05, "runs": [["옆 사람 ", "w"], ["다 보고 있음", "y"]]},
  {"t0": 2.1, "t1": 4.0, "runs": [["필름 붙이면 ", "w"], ["내 화면도 칙칙", "y"]]},
  {"t0": 4.0, "t1": 5.85, "runs": [["집에서도 ", "y"], ["계속 그대로", "w"]]},
  {"t0": 5.9, "t1": 7.2, "runs": [["밖에서 앱 켤 때마다", "w"]]},
  {"t0": 7.2, "t1": 8.05, "runs": [["밝기 ", "w"], ["↓↓↓", "y"]]},
  {"t0": 8.05, "t1": 9.55, "runs": [["나오면 또 ", "w"], ["↑↑↑", "y"], [" 귀찮…", "w"]]},
  {"t0": 9.6, "t1": 11.75, "runs": [["어둡게 볼 ", "w"], ["앱만 고르면 끝", "y"]]},
  {"t0": 11.8, "t1": 14.0, "runs": [["고른 앱만 ", "w"], ["열면 바로 어둡게", "y"]]},
  {"t0": 14.0, "t1": 15.2, "runs": [["나오면 ", "w"], ["원래 밝기", "y"]]},
  {"t0": 15.25, "t1": 16.75, "runs": [["옆에서는 ", "w"], ["보기 힘들게", "y"]]},
  {"t0": 16.8, "t1": 18.8, "runs": [["아이폰 · 갤럭시 ", "w"], ["둘 다 OK", "y"]]},
  {"t0": 18.8, "t1": D, "runs": [["스토어에서 ", "w"], ["'MolReel'", "y"], [" 검색", "w"]]}]}
json.dump(caps, open('captions2.json', 'w'), ensure_ascii=False, indent=1)
cc_down = [[6.6 + i * 0.1, f'cc_{l}'] for i, l in enumerate([100, 90, 80, 70, 60, 50, 40, 30, 20, 12])]
cc_up = [[8.0 + i * 0.06, f'cc_{l}'] for i, l in enumerate([12, 20, 30, 40, 50, 60, 70, 80, 90, 100])]
plan = {
 "fps": 24, "duration": D, "ui_dir": S + "/ui/ui2", "expand": 1.015,
 "sources": {
   "A": {"video": S + "/src/A.mp4", "track": "track_A.json", "crop": [72, 183, 1075]},
   "B": {"video": S + "/src/B.mp4", "track": "track_B.json", "crop": [56, 95, 1185]},
   "C": {"video": S + "/src/C.mp4", "track": "track_C.json", "crop": [100, 211, 985]}},
 "shots": [
   {"t0": 0.0, "t1": 2.05, "src": "C", "st0": 1.9},
   {"t0": 2.05, "t1": 5.85, "src": "B", "st0": 3.9},
   {"t0": 5.85, "t1": 9.55, "src": "B", "st0": 1.55},
   {"t0": 9.55, "t1": 11.75, "insert": True, "bg_src": "B", "bg_st": 5.3},
   {"t0": 11.75, "t1": 12.95, "src": "A", "st0": 0.6},
   {"t0": 12.95, "t1": 15.2, "src": "A", "st0": 3.2},
   {"t0": 15.2, "t1": 16.75, "src": "C", "st0": 5.4},
   {"t0": 16.75, "t1": D + 1, "src": "B", "st0": 3.5}],
 "screen": [
   {"t0": 0, "t1": 2.05, "ui": "x_feed"},
   {"t0": 2.05, "t1": 5.85, "video": S + "/src/cats.mp4", "overlay": "ig_reel", "split": True, "t_split": 2.35},
   {"t0": 5.85, "t1": 6.25, "ui": "home_before"},
   {"t0": 6.25, "t1": 6.6, "slide": "cc_100", "base": "home_before", "dur": 0.3},
   {"t0": 6.6, "t1": 8.0, "seq": cc_down},
   {"t0": 8.0, "t1": 8.6, "seq": cc_up},
   {"t0": 8.6, "t1": 9.55, "ui": "home_before"},
   {"t0": 9.55, "t1": 11.75, "seq": [[9.55, "picker0"], [10.08, "picker1"], [10.63, "picker2"], [11.18, "picker3"]]},
   {"t0": 11.75, "t1": 12.15, "ui": "home_after"},
   {"t0": 12.15, "t1": 12.95, "video": S + "/src/cats.mp4", "overlay": "ig_reel", "dt": 1.0},
   {"t0": 12.95, "t1": 13.5, "ui": "home_after"},
   {"t0": 13.5, "t1": 14.0, "video": S + "/src/cat2.mp4", "overlay": "tt_video", "dt": 2.8},
   {"t0": 14.0, "t1": 15.2, "ui": "home_after"},
   {"t0": 15.2, "t1": 16.75, "video": S + "/src/cats.mp4", "overlay": "ig_reel", "dt": 2.0},
   {"t0": 16.75, "t1": D + 1, "seq": [[16.75, "store_empty"], [17.3, "store_typing"], [17.8, "store_typed"], [18.35, "store_result"]]}],
 "taps": [{"t": 10.05, "x": 195, "y": 256}, {"t": 10.6, "x": 195, "y": 399}, {"t": 11.15, "x": 195, "y": 470},
          {"t": 12.08, "x": 151, "y": 208}, {"t": 13.43, "x": 239, "y": 208}, {"t": 18.28, "x": 345, "y": 752}],
 "bright": [[0, 1], [6.6, 1], [7.6, 0.3], [8.0, 0.3], [8.55, 1], [12.13, 1], [12.17, DIM], [12.93, DIM], [12.97, 1],
            [13.48, 1], [13.52, DIM], [13.98, DIM], [14.02, 1], [15.18, 1], [15.22, DIM], [16.73, DIM], [16.77, 1], [D + 1, 1]],
 "captions": {"hook": "caps2/hook.png", "subs": [dict(t0=s["t0"], t1=s["t1"], png=f"caps2/sub_{i:02d}.png") for i, s in enumerate(caps["subs"])]},
 "hook_cy": 180, "sub_cy": 410, "hook_scale": 1.12, "sub_scale": 1.1,
}
json.dump(plan, open('plan2.json', 'w'), indent=1)
print('ok')
