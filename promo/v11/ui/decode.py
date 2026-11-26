"""decode.py log -> out/*.png (+ alpha matte for overlay states) -> ui2/*.png, centers.json"""
import sys, base64, os, json, glob
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); os.makedirs(HERE + '/out', exist_ok=True); os.makedirs(HERE + '/ui2', exist_ok=True)
cen = json.load(open(HERE + '/centers.json')) if os.path.exists(HERE + '/centers.json') else {}
for line in open(sys.argv[1]):
    if line.startswith('@@IMG '):
        _, name, b = line.strip().split(' ', 2); open(f'{HERE}/out/{name}.png', 'wb').write(base64.b64decode(b))
    elif line.startswith('@@C '):
        _, name, c = line.strip().split(' ', 2); cen[name] = json.loads(c)
json.dump(cen, open(HERE + '/centers.json', 'w'), indent=1)
for p in glob.glob(HERE + '/out/*.png'):
    n = os.path.basename(p)[:-4]
    if n.endswith('_w'): continue
    if n.endswith('_k'):
        k = np.asarray(Image.open(p).convert('RGB')).astype(np.float32); w = np.asarray(Image.open(p[:-6] + '_w.png').convert('RGB')).astype(np.float32)
        a = np.clip(1 - (w - k).mean(2) / 255, 0, 1); c = np.where(a[..., None] > 0.01, k / np.maximum(a[..., None], 1e-3), 0)
        im = Image.fromarray(np.dstack([np.clip(c, 0, 255), a * 255]).astype(np.uint8), 'RGBA'); n = n[:-2]
    else: im = Image.open(p).convert('RGBA')
    im.resize((780, 1688), Image.LANCZOS).save(f'{HERE}/ui2/{n}.png')
print(sorted(os.listdir(HERE + '/ui2'))); print(json.dumps({k: v for k, v in cen.items() if v}))
