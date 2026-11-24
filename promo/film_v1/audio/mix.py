import json, subprocess, wave, numpy as np
SR = 48000; D = 20.0; N = int(D * SR)
S = '/private/tmp/claude-501/-Users-dj-Desktop---/dccd5c3a-3343-4366-bfd3-0811c66d1c32/scratchpad'
plan = json.load(open(S + '/comp/plan.json'))
def load(f, ss=0, dur=None):
    cmd = ['ffmpeg', '-v', 'error', '-ss', str(ss), '-i', f] + (['-t', str(dur)] if dur else []) + ['-ac', '1', '-ar', str(SR), '-f', 'f32le', '-']
    return np.frombuffer(subprocess.run(cmd, capture_output=True).stdout, np.float32).copy()
def db(x): return 10 ** (x / 20)
def put(buf, x, t, g=1.0):
    i = int(t * SR); j = min(len(buf), i + len(x))
    if j > i: buf[i:j] += x[:j - i] * g
rng = np.random.default_rng(7)
def env(n, a=0.003, r=0.05):
    t = np.arange(n) / SR; return np.minimum(1, t / a) * np.exp(-t / r)
def click(): n = int(0.05 * SR); return (rng.normal(0, 1, n) * env(n, 0.0005, 0.006) + np.sin(2*np.pi*2400*np.arange(n)/SR) * env(n, 0.0005, 0.01) * 0.5) * 0.5
def tick(): n = int(0.03 * SR); return np.sin(2*np.pi*3200*np.arange(n)/SR) * env(n, 0.0003, 0.004) * 0.25
def whoosh(d=0.35, up=True):
    n = int(d * SR); x = rng.normal(0, 1, n); t = np.arange(n) / n
    from numpy.fft import rfft, irfft
    # moving band-pass via cumulative smoothing
    k = np.cumsum(x); w = 40 if up else 120
    y = x - (np.convolve(x, np.ones(w) / w, 'same'))
    e = np.sin(np.pi * t) ** 2
    return y * e * 0.35
def thud(): n = int(0.25 * SR); t = np.arange(n) / SR; return np.sin(2*np.pi*(90 - 40*t/0.25)*t) * env(n, 0.002, 0.07) * 0.9
def ding(f=1320): n = int(0.6 * SR); t = np.arange(n) / SR; return (np.sin(2*np.pi*f*t) + 0.5*np.sin(2*np.pi*f*1.5*t)) * env(n, 0.002, 0.18) * 0.3
def rise(): n = int(0.35 * SR); t = np.arange(n) / SR; return np.sin(2*np.pi*(500 + 900*t/0.35)*t) * np.sin(np.pi*t/0.35) * 0.18

amb = np.zeros(N, np.float32)
for s in plan['shots']:
    t0, t1 = s['t0'], min(D, s['t1'])
    if 'insert' in s: src, st = s['bg_src'], s['bg_st']
    else: src, st = s['src'], s['st0']
    x = load(plan['sources'][src]['video'], st, (t1 - t0) * s.get('rate', 1) + 0.1)
    if s.get('rate', 1) != 1:
        idx = np.clip((np.arange(int((t1 - t0) * SR)) * s['rate']).astype(int), 0, len(x) - 1); x = x[idx]
    x = x[:int((t1 - t0) * SR)]
    f = int(0.02 * SR); x[:f] *= np.linspace(0, 1, f); x[-f:] *= np.linspace(1, 0, f)
    if 'insert' in s: x = x * 0.5
    put(amb, x, t0)
fx = np.zeros(N, np.float32)
put(fx, whoosh(0.3), 2.78); [put(fx, tick(), 3.15 + i * 0.11) for i in range(10)]
put(fx, click(), 4.88); put(fx, whoosh(0.25, False), 5.88); [put(fx, tick(), 6.2 + i * 0.08) for i in range(9)]
put(fx, whoosh(0.4), 7.35); put(fx, whoosh(0.35), 10.0)
for t in (10.65, 11.2, 11.75): put(fx, click(), t); put(fx, ding(1760), t + 0.02, 0.35)
put(fx, whoosh(0.35, False), 12.42); put(fx, click(), 12.88); put(fx, thud(), 12.9, 0.8)
put(fx, whoosh(0.25, False), 13.72); put(fx, click(), 14.15); put(fx, thud(), 14.17, 0.8)
put(fx, whoosh(0.25, False), 14.93); put(fx, rise(), 14.97)
put(fx, whoosh(0.4), 15.72); [put(fx, click(), t, 0.6) for t in (16.3, 16.5, 16.75)]; put(fx, ding(), 17.36)
content = np.zeros(N, np.float32)
for f, t0, t1, ss, g in [(S + '/src/cats.mp4', 7.45, 10.1, 0.0, -24), (S + '/src/cats.mp4', 12.88, 13.75, 1.0, -22), (S + '/src/dance.mp4', 14.15, 14.95, 2.0, -20)]:
    x = load(f, ss, t1 - t0)[:int((t1 - t0) * SR)]; ff = int(0.02 * SR); x[:ff] *= np.linspace(0, 1, ff); x[-ff:] *= np.linspace(1, 0, ff)
    x = x - np.convolve(x, np.ones(30) / 30, 'same')  # thin phone-speaker sound
    put(content, x, t0, db(g) * 4)
vo = np.zeros(N, np.float32)
for l in json.load(open('vo.json')):
    put(vo, load(l['file']), l['t0'])
def rms_db(x): return 20 * np.log10(np.sqrt(np.mean(x[np.abs(x) > 1e-5] ** 2)) + 1e-9)
amb *= db(-34 - rms_db(amb)); vo_g = db(-18 - rms_db(vo))
mix = vo * vo_g + amb + fx * db(-8) + content
mix[-int(0.4 * SR):] *= np.linspace(1, 0, int(0.4 * SR))
with wave.open('mix_raw.wav', 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(mix, -1, 1) * 32767).astype(np.int16).tobytes())
print('ok')
