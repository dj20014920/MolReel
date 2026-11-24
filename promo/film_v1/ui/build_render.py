import base64, json, sys
html = open('phone.html').read()
imgs = {k: 'data:image/jpeg;base64,' + base64.b64encode(open(f'img/{f}', 'rb').read()).decode()
        for k, f in dict(molreel='molreel.jpg', shot1='shot1.jpg', shot2='shot2.jpg', shot3='shot3.jpg',
                         picker='picker.jpg', cats='cats_thumb.jpg', dance='dance_thumb.jpg').items()}
html = html.replace('window.__IMG || {}', json.dumps(imgs))
html = html.replace('html,body{width:390px;height:844px;', 'html,body{width:780px;height:1688px;').replace('#scr{position:relative;', '#scr{zoom:2;position:relative;')
states = sys.argv[1].split(',') if len(sys.argv) > 1 else None
js = f"""
const H = {json.dumps(html)};
const pg = await openTab('about:blank');
await pg.setViewportSize({{width:780,height:1688}});
await pg.evaluate((h)=>{{ document.open(); document.write(h); document.close(); }}, H); await sleep(800);
const names = {json.dumps(states)} || await pg.evaluate(()=>window.STATE_NAMES);
const TR = ['ig_reel','tt_video'];
for (const n of names) {{
  await pg.evaluate((n)=>{{ render(n); document.body.style.background='transparent'; }}, n); await sleep(150);
  if (TR.includes(n)) {{
    for (const bg of ['#000','#fff']) {{ await pg.evaluate((bg)=>document.body.style.background=bg, bg); await sleep(60);
      const b1 = await pg.screenshot(); console.log('@@IMG ' + n + (bg=='#000'?'_k':'_w') + ' ' + Buffer.from(b1).toString('base64')); }}
  }} else {{ const b2 = await pg.screenshot(); console.log('@@IMG ' + n + ' ' + Buffer.from(b2).toString('base64')); }}
}}
console.log('OUT', pwd, names.length);
"""
open('render.js', 'w').write(js)
