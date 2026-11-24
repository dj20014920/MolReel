import numpy as np, glob, os
from PIL import Image
os.makedirs('ui2', exist_ok=True)
for p in glob.glob('out/*.png'):
    n=os.path.basename(p)[:-4]
    if n.endswith('_w'): continue
    if n.endswith('_k'):
        k=np.asarray(Image.open(p).convert('RGB')).astype(np.float32); w=np.asarray(Image.open(p[:-6]+'_w.png').convert('RGB')).astype(np.float32)
        a=np.clip(1-(w-k).mean(2)/255,0,1); c=np.where(a[...,None]>0.01,k/np.maximum(a[...,None],1e-3),0)
        im=Image.fromarray(np.dstack([np.clip(c,0,255),a*255]).astype(np.uint8),'RGBA'); n=n[:-2]
    else: im=Image.open(p).convert('RGBA')
    im.resize((780,1688),Image.LANCZOS).save(f'ui2/{n}.png')
print(sorted(os.listdir('ui2')))
