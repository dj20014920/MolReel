import json
V = '/Users/dj/Desktop/몰릴/promo/v11'
D = 22.6
CAT = V + '/src/cat_tiktok.mp4'
caps = {
 "hook": ["밖에서 어플 들어갈 때", "밝기 낮추고 눈치보던", "사람들을 위한 앱!!"], "hook_size": 86, "sub_size": 78,
 "subs": [
  {"t0": 3.74, "t1": 5.45, "text": "어둡게 볼 앱만 골라두면"},
  {"t0": 5.50, "t1": 6.62, "text": "앱 들어가는 순간"},
  {"t0": 6.66, "t1": 7.78, "text": "알아서 어두워짐"},
  {"t0": 7.80, "t1": 8.45, "text": "인스타"},
  {"t0": 8.45, "t1": 8.92, "text": "카톡"},
  {"t0": 8.92, "t1": 9.44, "text": "X"},
  {"t0": 9.44, "t1": 10.75, "text": "무슨 앱이든 다 됨"},
  {"t0": 10.80, "t1": 11.72, "text": "앱 나가면"},
  {"t0": 11.74, "t1": 13.30, "text": "원래 밝기로 복귀"},
  {"t0": 13.35, "t1": 14.45, "text": "집에서는"},
  {"t0": 14.45, "t1": 15.40, "text": "위젯 한 번 톡"},
  {"t0": 15.40, "t1": 16.45, "text": "안 어두워짐"},
  {"t0": 16.48, "t1": 18.66, "text": "아이폰 · 갤럭시 둘 다 OK"},
  {"t0": 18.68, "t1": 20.00, "text": "스토어에 '몰릴' 검색"},
  {"t0": 20.00, "t1": D, "text": "'몰릴' or 'MolReel' 다 됨"}],
 "extra": {"note_widget": {"text": "* 위젯은 아이폰", "size": 36}}}
json.dump(caps, open('captions.json', 'w'), ensure_ascii=False, indent=1)
TAP_IG = 6.26          # D tap (174,431)pt  <- "순간"
TAP_ALL = 14.62        # H2 tap  <- "위젯"
EXIT = 11.52           # S thumb arc ends  <- "나가면"
plan = {
 "fps": 24, "duration": D, "ui_dir": V + "/ui/ui2", "expand": 1.015,
 "sources": {
   "C": {"video": V + "/src/C_shoulder_surf.mp4", "track": "track_C.json", "crop": [100, 211, 985]},
   "D": {"video": V + "/src/D_tap_standing.mp4", "track": "track_D.json", "crop": [114, 89, 1000]},
   "H": {"video": V + "/src/H2.mp4", "track": "track_H2.json", "crop": [77, 138, 1000]},
   "S": {"video": V + "/src/S_swipe.mp4", "track": "track_S.json", "crop": [100, 188, 1000]}},
 "shots": [
   {"t0": 0.0, "t1": 3.70, "src": "C", "st0": 1.2},
   {"t0": 3.70, "t1": 5.45, "insert": True, "bg_src": "D", "bg_st": 0.0},
   {"t0": 5.45, "t1": 10.75, "src": "D", "st0": 0.88 - (TAP_IG - 5.45)},
   {"t0": 10.75, "t1": 13.30, "src": "S", "st0": 1.62 - (EXIT - 10.75)},
   {"t0": 13.30, "t1": 16.45, "src": "H", "st0": 1.5 - (TAP_ALL - 13.30)},
   {"t0": 16.45, "t1": 18.30, "src": "D", "st0": 4.55},
   {"t0": 18.30, "t1": 20.00, "src": "C", "st0": 5.15},
   {"t0": 20.00, "t1": D + 1, "src": "S", "st0": 4.2}],
 "screen": [
   {"t0": 0, "t1": 3.70, "video": CAT, "overlay": "ig_reel", "dt": 0.0},
   {"t0": 3.70, "t1": 5.45, "seq": [[3.70, "picker0"], [4.12, "picker1"], [4.55, "picker2"], [4.98, "picker3"]]},
   {"t0": 5.45, "t1": TAP_IG, "ui": "home_moon"},
   {"t0": TAP_IG, "t1": 8.45, "video": CAT, "overlay": "ig_reel", "dt": 2.0},
   {"t0": 8.45, "t1": 8.92, "ui": "ka_chat"},
   {"t0": 8.92, "t1": 9.44, "ui": "x_feed"},
   {"t0": 9.44, "t1": EXIT, "video": CAT, "overlay": "tt_video", "dt": 4.0},
   {"t0": EXIT, "t1": 13.30, "exit": {"video": CAT, "overlay": "tt_video", "dt": 4.0 + EXIT - 9.44}, "home": "home_moon", "icon": [151, 543], "ts": EXIT, "dur": 0.38, "b0": 0.3},
   {"t0": 13.30, "t1": TAP_ALL, "ui": "home_w_on"},
   {"t0": TAP_ALL, "t1": 15.40, "ui": "home_w_off"},
   {"t0": 15.40, "t1": 16.45, "video": CAT, "overlay": "ig_reel", "dt": 5.0},
   {"t0": 16.45, "t1": 20.00, "seq": [[16.45, "store_empty_ko"], [17.60, "store_ko1"], [18.15, "store_ko2"], [19.22, "store_res_ko"]]},
   {"t0": 20.00, "t1": D + 1, "seq": [[20.00, "store_en1"], [20.30, "store_en2"], [20.68, "store_res_en"]]}],
 "taps": [{"t": 4.10, "x": 195, "y": 254}, {"t": 4.53, "x": 195, "y": 399}, {"t": 4.96, "x": 195, "y": 615},
          {"t": TAP_IG - 0.02, "x": 174, "y": 431}, {"t": TAP_ALL - 0.02, "x": 170, "y": 360}, {"t": 18.13, "x": 190, "y": 589}, {"t": 19.18, "x": 340, "y": 800}, {"t": 20.28, "x": 248, "y": 609}, {"t": 20.64, "x": 340, "y": 800}],
 "bright": [[0, 1], [0.2, 1], [0.45, 0.5], [0.75, 0.13], [3.69, 0.13], [3.70, 1], [TAP_IG - 0.01, 1], [TAP_IG + 0.01, 0.24], [8.91, 0.24],
            [8.93, 0.45], [9.43, 0.45], [9.45, 0.32], [EXIT - 0.01, 0.32], [EXIT + 0.01, 1], [D + 1, 1]],
 "punch": [[TAP_IG, 0.06, 0.45], [8.45, 0.04, 0.3], [8.92, 0.04, 0.3], [9.44, 0.04, 0.3], [TAP_ALL, 0.05, 0.4], [15.40, 0.04, 0.35], [19.22, 0.04, 0.4], [20.68, 0.04, 0.4]],
 "flash": [3.70, 10.75, 13.30, 16.45, 20.00],
 "captions": {"hook": V + "/caps/v11/hook.png",
              "subs": [dict(t0=s["t0"], t1=s["t1"], png=V + f"/caps/v11/sub_{i:02d}.png") for i, s in enumerate(caps["subs"])],
              "notes": [{"t0": 13.35, "t1": 16.45, "png": V + "/caps/v11/note_widget.png", "cy": 1590}]},
 "hook_cy": 255, "sub_cy": 1470,
}
json.dump(plan, open('plan.json', 'w'), indent=1)
print('ok', plan["shots"][2]["st0"], plan["shots"][3]["st0"], plan["shots"][4]["st0"])
