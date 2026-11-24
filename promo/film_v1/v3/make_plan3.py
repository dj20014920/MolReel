import json
S = '/private/tmp/claude-501/-Users-dj-Desktop---/dccd5c3a-3343-4366-bfd3-0811c66d1c32/scratchpad'
D = 22.4; DIM = 0.22
caps = {"hook": {"lines": [[["사생활 보호 필름", "w"]], [["사지 마세요", "tag"]]]},
 "subs": [
  {"t0": 0.15, "t1": 2.05, "runs": [["옆 사람 ", "w"], ["다 보고 있음", "y"]]},
  {"t0": 2.1, "t1": 3.8, "runs": [["필름 붙이면 ", "w"], ["내 화면도 칙칙", "y"]]},
  {"t0": 3.8, "t1": 5.48, "runs": [["집에서도 ", "y"], ["계속 그대로", "w"]]},
  {"t0": 5.55, "t1": 7.15, "runs": [["밖에서 앱 켤 때마다", "w"]]},
  {"t0": 7.15, "t1": 7.85, "runs": [["밝기 ", "w"], ["↓↓↓", "y"]]},
  {"t0": 7.85, "t1": 9.38, "runs": [["나오면 또 ", "w"], ["↑↑↑", "y"], [" 귀찮…", "w"]]},
  {"t0": 9.45, "t1": 12.0, "runs": [["어둡게 볼 ", "w"], ["앱만 고르면 끝", "y"]]},
  {"t0": 12.05, "t1": 14.5, "runs": [["고른 앱만 ", "w"], ["열면 바로 어둡게", "y"]]},
  {"t0": 14.5, "t1": 15.7, "runs": [["나오면 ", "w"], ["원래 밝기", "y"]]},
  {"t0": 15.75, "t1": 17.75, "runs": [["옆에서는 ", "w"], ["보기 힘들게", "y"]]},
  {"t0": 17.8, "t1": 19.7, "runs": [["아이폰 · 갤럭시 ", "w"], ["둘 다 OK", "y"]]},
  {"t0": 19.7, "t1": D, "runs": [["스토어에서 ", "w"], ["'MolReel'", "y"], [" 검색", "w"]]}]}
json.dump(caps, open('captions3.json', 'w'), ensure_ascii=False, indent=1)
cc_down = [[6.9 + i * 0.08, f'cc_{l}'] for i, l in enumerate([100, 90, 80, 70, 60, 50, 40, 30, 20, 12])]
cc_up = [[7.85 + i * 0.05, f'cc_{l}'] for i, l in enumerate([12, 20, 30, 40, 50, 60, 70, 80, 90, 100])]
plan = {
 "fps": 24, "duration": D, "ui_dir": S + "/ui/ui2", "expand": 1.015, "lab_dir": "caps3",
 "sources": {
   "B": {"video": S + "/src/B.mp4", "track": "track_B.json", "crop": [56, 95, 1185]},
   "C": {"video": S + "/src/C.mp4", "track": "track_C.json", "crop": [100, 211, 985]},
   "D": {"video": S + "/src/D.mp4", "track": "track_D.json", "crop": [83, 67, 1110]}},
 "shots": [
   {"t0": 0.0, "t1": 2.05, "src": "C", "st0": 1.9},
   {"t0": 2.05, "t1": 5.48, "src": "B", "st0": 3.9},
   {"t0": 5.48, "t1": 9.38, "src": "B", "st0": 1.43},
   {"t0": 9.38, "t1": 12.0, "insert": True, "bg_src": "D", "bg_st": 1.3},
   {"t0": 12.0, "t1": 13.05, "src": "D", "st0": 0.35},
   {"t0": 13.05, "t1": 15.7, "src": "D", "st0": 3.25},
   {"t0": 15.7, "t1": 17.75, "src": "C", "st0": 5.4},
   {"t0": 17.75, "t1": D + 1, "src": "B", "st0": 3.5, "rate": 0.94}],
 "screen": [
   {"t0": 0, "t1": 2.05, "ui": "x_feed"},
   {"t0": 2.05, "t1": 5.48, "video": S + "/src/cats.mp4", "overlay": "ig_reel", "split": True, "t_split": 2.35},
   {"t0": 5.48, "t1": 5.95, "ui": "home_before"},
   {"t0": 5.95, "t1": 6.9, "slide": "cc_100", "base": "home_before", "dur": 0.3},
   {"t0": 6.9, "t1": 7.85, "seq": cc_down},
   {"t0": 7.85, "t1": 8.35, "seq": cc_up},
   {"t0": 8.35, "t1": 9.38, "ui": "home_before"},
   {"t0": 9.38, "t1": 12.0, "seq": [[9.38, "picker0"], [9.95, "picker1"], [10.55, "picker2"], [11.15, "picker3"]]},
   {"t0": 12.0, "t1": 12.5, "ui": "home_after"},
   {"t0": 12.5, "t1": 13.05, "video": S + "/src/cats.mp4", "overlay": "ig_reel", "dt": 1.0},
   {"t0": 13.05, "t1": 13.55, "ui": "home_after"},
   {"t0": 13.55, "t1": 14.5, "video": S + "/src/cat2.mp4", "overlay": "tt_video", "dt": 2.6},
   {"t0": 14.5, "t1": 15.7, "ui": "home_after"},
   {"t0": 15.7, "t1": 17.75, "video": S + "/src/cats.mp4", "overlay": "ig_reel", "dt": 2.0},
   {"t0": 17.75, "t1": D + 1, "seq": [[17.75, "store_empty"], [18.3, "store_typing"], [18.8, "store_typed"], [19.35, "store_result"]]}],
 "taps": [{"t": 9.9, "x": 195, "y": 256}, {"t": 10.5, "x": 195, "y": 399}, {"t": 11.1, "x": 195, "y": 470},
          {"t": 12.46, "x": 160, "y": 432}, {"t": 13.52, "x": 172, "y": 560}, {"t": 19.28, "x": 345, "y": 752}],
 "bright": [[0, 1], [6.9, 1], [7.65, 0.3], [7.85, 0.3], [8.35, 1], [12.48, 1], [12.52, DIM], [13.03, DIM], [13.07, 1],
            [13.53, 1], [13.57, DIM], [14.48, DIM], [14.52, 1], [15.68, 1], [15.72, DIM], [17.73, DIM], [17.77, 1], [D + 1, 1]],
 "captions": {"hook": "caps3/hook.png", "subs": [dict(t0=s["t0"], t1=s["t1"], png=f"caps3/sub_{i:02d}.png") for i, s in enumerate(caps["subs"])]},
 "hook_cy": 180, "sub_cy": 410, "hook_scale": 1.12, "sub_scale": 1.1,
}
json.dump(plan, open('plan3.json', 'w'), indent=1)
print('ok')
