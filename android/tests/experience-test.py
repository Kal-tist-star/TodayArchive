"""Synthetic host regression (not device / provider / cryptographic verification).
Usage: prepare a directory containing app.js/style.css/index.html and assets/
then set TODAYARCHIVE_WEB_HOST to that directory. pip install playwright; set
CHROMIUM_PATH for local Chromium or install chromium using playwright.
"""
from pathlib import Path
import os,re
from playwright.sync_api import sync_playwright

HOST=Path(os.environ["TODAYARCHIVE_WEB_HOST"]).resolve()
URL=(HOST/"index.html").as_uri()
CHROME=os.environ.get("CHROMIUM_PATH")
BRIDGE=r"""
window.bridgeCalls=[];
const envelope=(value='')=>JSON.stringify({ok:true,value});
const read=(key,def='')=>localStorage.getItem(key)||def;
window.ArchiveNative={
 loadState:()=>envelope(read('mockstate')),
 saveState:json=>{localStorage.setItem('mockstate',json);return envelope()},
 aiConfig:()=>envelope(read('mockconfig',JSON.stringify({enabled:false,endpoint:'',model:''}))),
 configureAi:(endpoint,model,key)=>{bridgeCalls.push({method:'configureAi',endpoint,model});localStorage.setItem('mockconfig',JSON.stringify({enabled:true,endpoint,model}));return envelope()},
 disableAi:()=>{localStorage.removeItem('mockconfig');return envelope()},
 requestAi:(id,kind,messages)=>{bridgeCalls.push({method:'requestAi',id,kind,messages:JSON.parse(messages)})},
 requestAiNonStreaming:(id,kind,messages)=>{bridgeCalls.push({method:'plainAi',id,kind,messages:JSON.parse(messages)})},
 cancelAi:id=>bridgeCalls.push({method:'cancelAi',id}),
 scheduleFocusNotification:end=>bridgeCalls.push({method:'focus',end}),
 cancelFocusNotification:()=>bridgeCalls.push({method:'focusCancel'}),
 exportPortableBackup:password=>bridgeCalls.push({method:'backupExport',valid:password.length>=8}),
 importPortableBackup:password=>bridgeCalls.push({method:'backupImport',valid:password.length>=8}),
};
"""
def click(pg,q):pg.locator(q).first.click()
def fill(pg,q,v):pg.locator(q).fill(v)
def text(pg,q):return pg.locator(q).inner_text()
def onboard(pg):
 pg.goto(URL)
 click(pg,'[data-go=intro]');click(pg,'[data-go=name]')
 fill(pg,'#nameInput','模拟访客');fill(pg,'#keeper','星璃')
 click(pg,'[data-act=saveName]')
def chat(pg,value):
 fill(pg,'#chatInput',value);click(pg,'#chatForm button')
def nav(pg,route):click(pg,'nav [data-go='+route+']')
def calls(pg,method):return pg.evaluate("(name)=>bridgeCalls.filter(c=>c.method===name)",method)
def shot(pg,name):
 out=os.environ.get("TODAYARCHIVE_TEST_SHOTS")
 if out:Path(out).mkdir(parents=True,exist_ok=True);pg.screenshot(path=str(Path(out)/name))
with sync_playwright() as p:
 options={"headless":True,"args":["--no-sandbox"]}
 if CHROME:options["executable_path"]=CHROME
 b=p.chromium.launch(**options)
 try:
  ctx=b.new_context(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True,has_touch=True)
  pg=ctx.new_page();pg.set_default_timeout(8500)
  errors=[];pg.on('pageerror',lambda e:errors.append(str(e)))
  onboard(pg)
  assert '今天还没有任务' in text(pg,'#view')
  click(pg,'[data-act=recommend]');assert '读十分钟书' in text(pg,'#view')
  click(pg,'[data-act=quickDraft]');assert not pg.locator('#draftDetails').evaluate('(el)=>el.open')
  fill(pg,'#diaryBody','仅供测试的一句话。')
  pg.reload()
  click(pg,'[data-go=draft]')
  assert pg.locator('#diaryBody').input_value()=='仅供测试的一句话。','quick draft lost on reload'
  click(pg,'[data-act=saveRec]');assert '已被保存' in text(pg,'#view')
  click(pg,'[data-go=records]');click(pg,'[data-act=openRec]')
  assert '仅供测试的一句话' in text(pg,'#view')
  click(pg,'[data-go=edit]');fill(pg,'#diaryBody','未提交的编辑内容')
  pg.reload()
  click(pg,'[data-act=resumeEdit]')
  assert pg.locator('#diaryBody').input_value()=='未提交的编辑内容','editing draft lost'
  click(pg,'[data-act=saveRec]')
  assert '未提交的编辑内容' in text(pg,'#view')
  nav(pg,'profile');click(pg,'[data-go=weekly]')
  assert '这一周的小事' in text(pg,'#view')
  nav(pg,'home');click(pg,'[data-go=chat]')
  chat(pg,'我今天不开心')
  answer=pg.locator('.msg').last.inner_text()
  assert '真好呀' not in answer and '辛苦' in answer,answer
  chat(pg,'我没有不开心')
  assert '真好呀' not in pg.locator('.msg').last.inner_text()
  chat(pg,'现在几点了')
  assert re.search(r'\d\d:\d\d',pg.locator('.msg').last.inner_text())
  assert not errors,errors
  print('PASS offline mood/clock, home starter, quick note, automatic draft recovery, edit recovery, weekly card')
  ctx.close()

  ctx=b.new_context(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True,has_touch=True)
  ctx.add_init_script(BRIDGE)
  pg=ctx.new_page();pg.set_default_timeout(8500)
  errors=[];dialogs=[]
  pg.on('pageerror',lambda e:errors.append(str(e)))
  pg.on('dialog',lambda d:(dialogs.append(d.message),d.dismiss()))
  onboard(pg)
  click(pg,'[data-go=chat]');click(pg,'[data-go=aiSettings]')
  fill(pg,'#endpoint','https://example.invalid/chat/completions')
  fill(pg,'#model','mock-model');fill(pg,'#apiKey','mock-not-real')
  click(pg,'[data-act=apiEnable]')
  assert pg.locator('#modal').evaluate('(el)=>el.open')
  assert not calls(pg,'configureAi'),'configuration occurred before consent'
  shot(pg,'api-consent.png')
  click(pg,'[data-act=approveConsent]')
  assert len(calls(pg,'configureAi'))==1
  click(pg,'[data-go=chat]')
  chat(pg,'现在几点')
  assert not pg.locator('#modal').evaluate('(el)=>el.open')
  req=calls(pg,'requestAi')[-1]
  assert '本地时区 UTC' in req['messages'][0]['content']
  assert '长期' not in dialogs
  pg.evaluate("(id)=>window.receiveNativeAiDelta(id,'现在是 ')",req['id'])
  assert '现在是' in text(pg,'#streamText')
  click(pg,'[data-act=stopAi]');assert len(calls(pg,'cancelAi'))==1
  assert pg.locator('[data-act=chatRetry]').count()==1
  click(pg,'[data-act=chatRetryPlain]')
  req=calls(pg,'plainAi')[-1]
  assert sum(m['role']=='user' and m['content']=='现在几点' for m in req['messages'])==1
  pg.evaluate("(id)=>window.receiveNativeAi(id,'测试回信','')",req['id'])
  assert '测试回信' in text(pg,'#view')
  # Confirmed memory and long context use the same code as the bridge.
  pg.evaluate("""()=>{s.memories=Array.from({length:80},(_,i)=>('已确认记忆'+i+'甲'.repeat(110)));s.chat=Array.from({length:18},(_,i)=>({role:i%2?'assistant':'user',text:'x'.repeat(8000)}));persist();render()}""")
  chat(pg,'请保留这条最新消息')
  req=calls(pg,'requestAi')[-1]
  assert req['messages'][-1]['content']=='请保留这条最新消息'
  assert pg.evaluate('()=>JSON.stringify(chatContext()).length')<=40000
  assert '已确认记忆79' not in req['messages'][0]['content'] # unrelated memories must not leak into context
  pg.evaluate("(id)=>window.receiveNativeAi(id,'已收到','')",req['id'])
  # Explicit diary preview and separate payload.
  nav(pg,'home');click(pg,'[data-go=draft]');fill(pg,'#diaryBody','模拟日记只为验收')
  click(pg,'[data-act=saveRec]');click(pg,'[data-go=records]');click(pg,'[data-act=openRec]')
  count=len(calls(pg,'requestAi'));click(pg,'[data-go=aiLetter]')
  assert len(calls(pg,'requestAi'))==count
  click(pg,'[data-act=reply]');req=calls(pg,'requestAi')[-1]
  assert req['kind']=='letter' and len(req['messages'])==2 and '模拟日记只为验收' in req['messages'][1]['content']
  assert '已确认记忆79' not in req['messages'][0]['content']
  pg.evaluate("(id)=>window.receiveNativeAi(id,'日记回信','')",req['id'])
  nav(pg,'home');click(pg,'[data-go=focus]');click(pg,'[data-act=focusNotice]');click(pg,'[data-act=timerToggle]')
  assert calls(pg,'focus') and calls(pg,'focus')[-1]['end']>0
  click(pg,'[data-act=timerToggle]');assert calls(pg,'focusCancel')
  nav(pg,'profile');click(pg,'[data-go=organize]')
  click(pg,'[data-act=portableExportAsk]')
  fill(pg,'#backupPassword','dummy-passphrase');fill(pg,'#backupPassword2','dummy-passphrase')
  click(pg,'[data-act=portableExport]')
  assert calls(pg,'backupExport')[-1]['valid']
  pg.evaluate("()=>window.receiveNativeBackup('export',true,'')")
  assert 'dummy-passphrase' not in pg.evaluate("()=>localStorage.getItem('mockstate')")
  # Legacy configuration must explicitly reacquire one-time approval.
  pg.evaluate("()=>{s.aiConsent='';persist()}")
  nav(pg,'home');click(pg,'[data-go=chat]')
  count=len(calls(pg,'requestAi'));chat(pg,'旧版配置验证')
  assert pg.locator('#modal').evaluate('(el)=>el.open') and len(calls(pg,'requestAi'))==count
  click(pg,'[data-act=approveConsent]')
  req=calls(pg,'requestAi')[-1];assert req['messages'][-1]['content']=='旧版配置验证'
  pg.evaluate("(id)=>window.receiveNativeAi(id,'通过','')",req['id'])
  assert not dialogs,dialogs
  assert not errors,errors
  print('PASS mock-bridge consent/migration, streaming-stop-retry, bounded context, explicit diary payload, notification opt-in, portable backup handoff')
 finally:b.close()
