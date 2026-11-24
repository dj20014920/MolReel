"""CapCut 웹 TTS 한 줄 생성 → ~/Downloads 의 새 파일을 out 으로 이동. 사용: python3 -I run_gen.py '{"text":..,"voice":"애덤","cat":"모두","speed":"1.2","pitch":"0","out":"x.aac"}'"""
import json, subprocess, sys, time, glob, os, shutil
here = os.path.dirname(os.path.abspath(__file__))
cfg = json.loads(sys.argv[1]); src = open(here + '/gen2.js').read().replace('__CFG__', json.dumps(cfg, ensure_ascii=False))
pat = os.path.expanduser('~/Downloads/CapCut_TTS_*')
before = set(glob.glob(pat))
o = subprocess.run(['aside', 'repl', src], capture_output=True, text=True).stdout
print('\n'.join(l for l in o.splitlines() if l.startswith(('TEXT','SET','NOSET','CREDIT','TOP','FAILED','DL'))) or o[-1500:])
time.sleep(3)
new = sorted(set(glob.glob(pat)) - before, key=os.path.getmtime)
if new: shutil.move(new[-1], cfg['out']); print('SAVED', cfg['out'])
else: print('NO NEW FILE')
