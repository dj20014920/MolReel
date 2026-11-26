"""Build render.js for aside repl: renders phone.html states at 780x1688 and prints base64 PNGs + tap centers.
usage: build_render.py [state,state,...] [cfg-json]"""
import base64, json, sys, os
HERE = os.path.dirname(os.path.abspath(__file__)); IMG = HERE + '/../img/'
html = open(HERE + '/phone.html').read()
def uri(f):
    ext = 'png' if f.endswith('png') else 'jpeg'
    return f'data:image/{ext};base64,' + base64.b64encode(open(IMG + f, 'rb').read()).decode()
imgs = dict(molreel=uri('icon.png'), shot1=uri('shot1.jpg'), shot2=uri('shot2.jpg'), shot3=uri('shot3.jpg'),
            picker=uri('picker.jpg'), cats=uri('cats_thumb.jpg'), dance=uri('cats_thumb.jpg'))
html = html.replace('window.__IMG || {}', json.dumps(imgs))
cfg = sys.argv[2] if len(sys.argv) > 2 else '{"gridTop":58,"wTop":58}'
html = html.replace('window.__CFG || {gridTop:58, wTop:58}', cfg)
html = html.replace('html,body{width:390px;height:844px;', 'html,body{width:780px;height:1688px;').replace('#scr{position:relative;', '#scr{zoom:2;position:relative;')
states = sys.argv[1].split(',') if len(sys.argv) > 1 and sys.argv[1] else None
js = f"""
const H1 = {json.dumps(html)};
const pg1 = await openTab('about:blank');
await pg1.setViewportSize({{width:780,height:1688}});
await pg1.evaluate((h)=>{{ document.open(); document.write(h); document.close(); }}, H1); await sleep(900);
const names1 = {json.dumps(states)} || await pg1.evaluate(()=>window.STATE_NAMES);
const TR1 = ['ig_reel','tt_video'];
for (const n of names1) {{
  await pg1.evaluate((n)=>{{ render(n); document.body.style.background='transparent'; }}, n); await sleep(200);
  console.log('@@C ' + n + ' ' + JSON.stringify(await pg1.evaluate(()=>window.centers())));
  if (TR1.includes(n)) {{
    for (const bg of ['#000','#fff']) {{ await pg1.evaluate((bg)=>document.body.style.background=bg, bg); await sleep(60);
      const b1 = await pg1.screenshot(); console.log('@@IMG ' + n + (bg=='#000'?'_k':'_w') + ' ' + Buffer.from(b1).toString('base64')); }}
  }} else {{ const b2 = await pg1.screenshot(); console.log('@@IMG ' + n + ' ' + Buffer.from(b2).toString('base64')); }}
}}
await closeTab(pg1);
console.log('DONE', names1.length);
"""
open(HERE + '/render.js', 'w').write(js)
print('render.js', len(js))
