import json, subprocess, wave, numpy as np
SR = 48000
V = '/Users/dj/Desktop/몰릴/promo/v11'
plan = json.load(open(V + '/comp/plan.json')); D = plan['duration']; N = int(D * SR)
AUD = {"C": (V + '/src/C_shoulder_surf.mp4', 0), "D": (V + '/src/D_tap_standing.mp4', 0), "H": (V + '/src/H_home.mp4', 1.5), "S": (V + '/src/S_swipe.mp4', 0)}
CAT = V + '/src/cat_tiktok.mp4'
def load(f, ss=0, dur=None):
    cmd = ['ffmpeg', '-v', 'error', '-ss', str(max(0, ss)), '-i', f] + (['-t', str(dur)] if dur else []) + ['-ac', '1', '-ar', str(SR), '-f', 'f32le', '-']
    return np.frombuffer(subprocess.run(cmd, capture_output=True).stdout, np.float32).copy()
def db(x): return 10 ** (x / 20)
def put(buf, x, t, g=1.0):
    i = int(t * SR); j = min(len(buf), i + len(x))
    if j > i: buf[i:j] += x[:j - i] * g
def fade(x, a=0.02):
    f = min(len(x) // 2, int(a * SR)); x[:f] *= np.linspace(0, 1, f); x[-f:] *= np.linspace(1, 0, f); return x
rng = np.random.default_rng(7)
def env(n, a=0.003, r=0.05):
    t = np.arange(n) / SR; return np.minimum(1, t / a) * np.exp(-t / r)
def click(): n = int(0.05 * SR); return (rng.normal(0, 1, n) * env(n, 0.0005, 0.006) + np.sin(2*np.pi*2400*np.arange(n)/SR) * env(n, 0.0005, 0.01) * 0.5) * 0.5
def key(): n = int(0.04 * SR); return rng.normal(0, 1, n) * env(n, 0.0004, 0.005) * 0.35
def whoosh(d=0.32):
    n = int(d * SR); x = rng.normal(0, 1, n); t = np.arange(n) / n
    lo = np.convolve(x, np.ones(48) / 48, 'same') * 5.0; hi = x - np.convolve(x, np.ones(6) / 6, 'same')
    mixw = lo * (1 - t) + hi * 0.25 * t
    return mixw * np.sin(np.pi * t) ** 2 * 0.45
def thud(): n = int(0.32 * SR); t = np.arange(n) / SR; return np.sin(2*np.pi*(110 - 60*t/0.32)*t) * env(n, 0.002, 0.09) * 1.0
def ding(f=1320): n = int(0.6 * SR); t = np.arange(n) / SR; return (np.sin(2*np.pi*f*t) + 0.5*np.sin(2*np.pi*f*1.5*t)) * env(n, 0.002, 0.18) * 0.3
def rise(): n = int(0.4 * SR); t = np.arange(n) / SR; return np.sin(2*np.pi*(400 + 1100*t/0.4)*t) * np.sin(np.pi*t/0.4) * 0.2
def toggle(): n = int(0.08 * SR); t = np.arange(n) / SR; return (np.sin(2*np.pi*1800*t) * env(n, 0.0005, 0.012) + np.sin(2*np.pi*900*t) * env(n, 0.0005, 0.02)) * 0.35

amb = np.zeros(N, np.float32)
for s in plan['shots']:
    t0, t1 = s['t0'], min(D, s['t1'])
    src, st = (s['bg_src'], s['bg_st']) if 'insert' in s else (s['src'], s['st0'])
    f, off = AUD[src]
    x = fade(load(f, st + off, t1 - t0 + 0.05)[:int((t1 - t0) * SR)])
    put(amb, x * (0.5 if 'insert' in s else 1), t0)
fx = np.zeros(N, np.float32)
for t in plan['flash']: put(fx, whoosh(0.34), t - 0.17)
for t in (4.10, 4.53, 4.96): put(fx, click(), t); put(fx, ding(1760), t + 0.02, 0.25)
put(fx, click(), 6.24); put(fx, thud(), 6.26, 0.9)
for t in (8.45, 8.92, 9.44): put(fx, whoosh(0.22), t - 0.11, 0.8)
for i in range(8): put(fx, key(), 0.2 + i * 0.075, 0.55)   # quick brightness slider ticks as the first shot drops dark
put(fx, whoosh(0.4), 11.40); put(fx, rise(), 11.55)
put(fx, click(), 14.60); put(fx, toggle(), 14.62)
put(fx, whoosh(0.3), 15.25)
for t in (17.45, 17.6, 17.95, 18.15): put(fx, key(), t)
put(fx, click(), 19.16); put(fx, ding(), 19.24)
for t in (20.05, 20.15, 20.22, 20.3): put(fx, key(), t)
put(fx, click(), 20.62); put(fx, ding(1480), 20.70)
content = np.zeros(N, np.float32)
for t0, t1, ss, g in [(0.0, 3.70, 0.0, -24), (6.26, 8.50, 2.0, -30), (9.44, 11.70, 4.0, -30), (15.40, 16.45, 5.0, -24)]:
    x = fade(load(CAT, ss, t1 - t0)[:int((t1 - t0) * SR)])
    x = x - np.convolve(x, np.ones(30) / 30, 'same')   # phone-speaker thinness
    put(content, x, t0, db(g) * 4)
vo = np.zeros(N, np.float32); put(vo, load('vo.wav'), 0.0)
def rms_db(x): return 20 * np.log10(np.sqrt(np.mean(x[np.abs(x) > 1e-5] ** 2)) + 1e-9)
amb *= db(-33 - rms_db(amb)); vo *= db(-17 - rms_db(vo))
mix = vo + amb + fx * db(-9) + content
mix[-int(0.5 * SR):] *= np.linspace(1, 0, int(0.5 * SR))
with wave.open('mix_raw.wav', 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(mix, -1, 1) * 32767).astype(np.int16).tobytes())
print('ok')
