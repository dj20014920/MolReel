"""Cut Typecast raw.wav into phrases, tighten pauses, speed 1.15x -> vo.wav + vo.json (phrase timings)."""
import subprocess, json, wave, numpy as np
SR = 48000; T = 1.15; LEAD = 0.06
# (start, end, text, gap_after)
P = [(0.20, 1.62, "밖에서 어플 들어갈 때,", 0.08), (2.05, 4.56, "밝기 낮추고 눈치 보던 사람들을 위한 앱!", 0.20),
     (5.02, 6.85, "어둡게 볼 앱만 골라 두면,", 0.16),
     (7.25, 8.50, "앱에 들어가는 순간,", 0.08), (8.78, 9.86, "알아서 어두워져요.", 0.18),
     (0.15, 1.95, "인스타, 카톡, 엑스,", 0.08, "raw_b.wav"), (2.12, 3.42, "무슨 앱이든 다 됨!", 0.18, "raw_b.wav"),
     (14.26, 15.24, "앱을 나가면,", 0.08), (15.68, 17.31, "다시 원래 밝기로 돌아오고요.", 0.18),
     (17.72, 18.83, "집에 와서는,", 0.06), (19.01, 21.15, "위젯 한 번이면 어두워지지 않아요.", 0.20),
     (0.22, 2.66, "아이폰, 갤럭시 둘 다 있어요.", 0.14, "raw_c.wav"), (3.17, 4.56, "스토어에 몰릴 검색!", 0.12, "raw_c.wav"), (4.86, 6.56, "한글, 영어 다 돼요.", 0.0, "raw_c.wav")]
def load(a, b, f='raw.wav'):
    cmd = ['ffmpeg', '-v', 'error', '-ss', str(a), '-t', str(b - a), '-i', f, '-af', f'atempo={T}', '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-']
    x = np.frombuffer(subprocess.run(cmd, capture_output=True).stdout, np.float32).copy()
    f = int(0.012 * SR); x[:f] *= np.linspace(0, 1, f); x[-f:] *= np.linspace(1, 0, f); return x
out = []; t = LEAD; buf = [np.zeros(int(LEAD * SR), np.float32)]
for a, b, txt, g, *f in P:
    x = load(a, b, *f); d = len(x) / SR
    out.append({"t0": round(t, 3), "t1": round(t + d, 3), "text": txt}); buf += [x, np.zeros(int(g * SR), np.float32)]; t += d + g
y = np.concatenate(buf)
with wave.open('vo.wav', 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(y, -1, 1) * 32767).astype(np.int16).tobytes())
json.dump(out, open('vo.json', 'w'), ensure_ascii=False, indent=1)
for o in out: print(o)
print('end', round(t, 2))
