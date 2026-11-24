// 한 줄 생성: CFG = {text, voice, cat, speed, pitch, out}
const CFG = __CFG__;
const lt = await listBrowserTabs(); const p = await attachBrowserTab(lt.find(t=>/magic-tools\/text-to-speech/.test(t.url)).targetId);
const box = p.locator('[role=tabpanel] [contenteditable=true]').first();
await box.click(); await p.keyboard.press('Meta+ArrowDown'); await p.keyboard.press('End');
const cur=(await p.evaluate(()=>document.querySelector('[role=tabpanel] [contenteditable=true]').innerText)).length;
for(let i=0;i<cur+10;i++) await p.keyboard.press('Backspace');
await p.keyboard.insertText(CFG.text); await sleep(600);
console.log('TEXT', JSON.stringify(await p.evaluate(()=>document.querySelector('[role=tabpanel] [contenteditable=true]').innerText)));
await p.getByText(CFG.cat,{exact:true}).last().click(); await sleep(1800);
for (let i=0;i<40;i++){ const ok = await p.evaluate((v)=>{const e=[...document.querySelectorAll('[role=grid] *')].find(x=>x.children.length===0 && x.textContent.trim()===v); if(e){e.scrollIntoView({block:'center'}); return true;} const g=document.querySelector('[role=grid]'); let sc=g; while(sc && sc.scrollHeight<=sc.clientHeight+2) sc=sc.parentElement; if(sc) sc.scrollTop+=400; return false;}, CFG.voice); if(ok) break; await sleep(300); }
await sleep(700);
await p.getByText(CFG.voice,{exact:true}).first().click(); await sleep(1000);
const card = await p.evaluate(()=>{ const btns=[...document.querySelectorAll('[role=grid] button, [role=grid] [class*=setting], [role=grid] svg')]; return null; });
const rc = await p.evaluate((v)=>{ let e=[...document.querySelectorAll('[role=grid] *')].find(x=>x.children.length===0 && (x.textContent.trim()===v || v.startsWith(x.textContent.trim().replace('…',''))) && x.getBoundingClientRect().width>0);
  if(!e){ e=[...document.querySelectorAll('[role=grid] *')].find(x=>x.children.length===0 && x.textContent.trim().length>1 && v.startsWith(x.textContent.trim().slice(0,2))); }
  let c=e; while(c && c.getBoundingClientRect().width<180) c=c.parentElement; const b=c.getBoundingClientRect(); return {r:b.right,t:b.top,h:b.height,l:b.left}; }, CFG.voice);
if (CFG.speed) {
  await p.mouse.click(rc.r-31, rc.t+rc.h/2); await sleep(1000);
  let inputs = await p.evaluate(()=>[...document.querySelectorAll('input')].filter(i=>i.offsetParent).map(i=>{const b=i.getBoundingClientRect(); return {v:i.value,x:b.left+b.width/2,y:b.top+b.height/2};}));
  if (inputs.length < 2) console.log('NOSETTINGS', JSON.stringify(rc));
  else { for (const [k,val] of [[0,CFG.speed],[1,CFG.pitch]]) { await p.mouse.click(inputs[k].x, inputs[k].y, {clickCount:3}); await p.keyboard.press('Meta+A'); await p.keyboard.type(val); await p.keyboard.press('Enter'); await sleep(500); }
    console.log('SET', JSON.stringify(await p.evaluate(()=>[...document.querySelectorAll('input')].filter(i=>i.offsetParent).map(i=>i.value)))); }
  await p.keyboard.press('Escape'); await sleep(300);
}
const credit = await p.evaluate(()=>document.body.innerText.match(/필요한 크레딧[^\n]*\n?[^\n]*/)?.[0]||'');
console.log('CREDITINFO', JSON.stringify(credit));
await p.getByRole('button',{name:/생성/}).last().click(); await sleep(2500);
const dlg = await p.evaluate(()=>[...document.querySelectorAll('[role=dialog]')].some(d=>d.offsetParent && /크레딧이 사용됩니다/.test(d.innerText)));
if (dlg) { console.log('CREDIT_DIALOG'); await p.getByText('취소',{exact:true}).last().click().catch(()=>{}); }
else {
  await sleep(12000);
  const top = await p.evaluate(()=>document.body.innerText.match(/결과[\s\S]{0,120}/)?.[0].replace(/\s+/g,' '));
  console.log('TOP', top);
  if (/생성할 수 없음/.test(top.split('다운로드')[0])) console.log('FAILED');
  else { await p.getByText('다운로드',{exact:true}).first().click(); await sleep(1200); await p.getByRole('menuitem',{name:'오디오만'}).first().click(); await sleep(5000); console.log('DL'); }
}
