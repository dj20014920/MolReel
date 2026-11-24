import subprocess, json
SEG = [[(0.20,1.52),(1.75,2.65)],[(3.17,6.97)],[(7.56,11.88)],[(12.42,14.47),(14.66,15.52)],[(15.84,16.62),(16.70,18.72),(18.97,20.27)],[(20.85,21.72),(21.86,23.17)],[(23.67,27.800159)]]
T, GAP, LEAD = 1.15, 0.12, 0.05
pos = []; t = LEAD; parts = []
for i, s in enumerate(SEG):
    pieces = s if isinstance(s, list) else [s]
    fn = f'l{i+1}.wav'
    flt = ''.join(f'[0]atrim={a}:{b},asetpts=N/SR/TB,afade=t=in:d=0.01,afade=t=out:st={b-a-0.012}:d=0.012[p{k}];' for k,(a,b) in enumerate(pieces))
    flt += ''.join(f'[p{k}]' for k in range(len(pieces))) + f'concat=n={len(pieces)}:v=0:a=1,atempo={T}[o]'
    subprocess.run(['ffmpeg','-v','error','-y','-i','raw.wav','-filter_complex',flt,'-map','[o]',fn],check=True)
    d = float(subprocess.run(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',fn],capture_output=True,text=True).stdout)
    pos.append({'line':i+1,'t0':round(t,3),'t1':round(t+d,3),'file':fn}); t += d + GAP
json.dump(pos, open('vo.json','w'), indent=1); print(json.dumps(pos)); print('end', round(t,2))
