import subprocess, json
SEG = [(0.0,2.78),[(3.19,4.95),(5.15,6.65)],[(7.25,8.37),(8.62,9.62)],(10.05,12.95),(13.70,16.32),(17.05,20.64),(21.10,24.45)]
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
