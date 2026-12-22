"""Synthetic Android WebView frontend test. No provider requests or real user data."""
from pathlib import Path
import os,json
from playwright.sync_api import sync_playwright
HOST=Path(os.environ["TODAYARCHIVE_WEB_HOST"]).resolve()
URL=(HOST/"index.html").as_uri()
BRIDGE=r"""
window.bridgeCalls=[];
const envelope=(value='')=>JSON.stringify({ok:true,value});
window.ArchiveNative={
 loadState:()=>envelope(localStorage.getItem('mockstate')||''),
 saveState:json=>{localStorage.setItem('mockstate',json);return envelope()},
 aiConfig:()=>envelope(localStorage.getItem('mockconfig')||JSON.stringify({enabled:false,endpoint:'',model:''})),
 configureAi:(endpoint,model,key)=>{bridgeCalls.push({method:'configureAi'});localStorage.setItem('mockconfig',JSON.stringify({enabled:true,endpoint,model}));return envelope()},
 requestAi:(id,kind,messages)=>bridgeCalls.push({method:'ai',id,kind,messages:JSON.parse(messages)}),
 enableXingliNotifications:()=>bridgeCalls.push({method:'enable'}),
 scheduleXingliReminder:at=>bridgeCalls.push({method:'reminder',at}),
 cancelXingliReminder:()=>bridgeCalls.push({method:'cancel'})
};
"""
def click(pg,sel):pg.locator(sel).first.click()
def chat(pg,txt):pg.locator('#chatInput').fill(txt);click(pg,'#chatForm button')
def go(pg,route):pg.evaluate('(r)=>go(r)',route)
def state(pg):return pg.evaluate('()=>JSON.parse(localStorage.getItem("mockstate"))')
def shot(pg,name):
 out=os.environ.get("TODAYARCHIVE_TEST_SHOTS")
 if out:Path(out).mkdir(parents=True,exist_ok=True);pg.screenshot(path=str(Path(out)/name))
with sync_playwright() as p:
 opts={'headless':True,'args':['--no-sandbox']}
 if os.environ.get('CHROMIUM_PATH'):opts['executable_path']=os.environ['CHROMIUM_PATH']
 b=p.chromium.launch(**opts)
 ctx=b.new_context(viewport={'width':390,'height':844},device_scale_factor=1,is_mobile=True,has_touch=True)
 ctx.add_init_script(BRIDGE)
 pg=ctx.new_page();pg.set_default_timeout(8500)
 errors=[];pg.on('pageerror',lambda e:errors.append(str(e)))
 pg.goto(URL);click(pg,'[data-go=intro]');click(pg,'[data-go=name]');pg.locator('#nameInput').fill('迁移测试');click(pg,'[data-act=saveName]')
 # Older beta's schema remains exactly readable; seed a synthetic archive plus two old memory strings.
 pg.evaluate("""()=>{s.memories=['我喜欢看神秘复苏','我习惯用深色主题'];s.chat=[{role:'user',text:'旧聊天'},{role:'assistant',text:'旧回复'}];delete s.xingli;persist()}""")
 pg.reload();assert state(pg)['name']=='迁移测试'
 click(pg,'[data-go=chat]');assert pg.locator('#view .hero').count()==0;shot(pg,'chat-base.png')
 chat(pg,'星璃，你好可爱');assert pg.locator('.xingli-sticker').count()>=1;shot(pg,'chat-expression.png')
 chat(pg,'还记得我喜欢什么吗');assert '神秘复苏' in pg.locator('.msg').last.inner_text()
 go(pg,'memory');assert '深色主题' in pg.locator('#view').inner_text()
 click(pg,'[data-act=xingliAuto]');go(pg,'chat');chat(pg,'我喜欢喝茶')
 go(pg,'memory');assert '我喜欢喝茶' in pg.locator('#view').inner_text()
 click(pg,'[data-act=xingliApprove]');assert '我喜欢喝茶' in state(pg)['memories']
 click(pg,'[data-act=xingliSource]');assert '我喜欢喝茶' in pg.locator('#modal').inner_text();pg.locator('#modal form button').click()
 go(pg,'chat');chat(pg,'我不再喜欢看神秘复苏');go(pg,'memory');assert '确认后将替换' in pg.locator('#view').inner_text();click(pg,'[data-act=xingliApprove]')
 assert '我不再喜欢看神秘复苏' in state(pg)['memories'] and '我喜欢看神秘复苏' not in state(pg)['memories']
 shot(pg,'memory.png')
 go(pg,'xingliRel');assert not state(pg)['xingli']['notify'];click(pg,'[data-act=xingliNotify]')
 assert pg.evaluate("()=>bridgeCalls.some(x=>x.method==='enable')")
 go(pg,'chat');chat(pg,'下次继续聊小说');go(pg,'memory');click(pg,'[data-act=xingliApprove]')
 assert pg.evaluate("()=>bridgeCalls.some(x=>x.method==='reminder'&&x.at>Date.now())")
 go(pg,'xingliLife');shot(pg,'life.png');go(pg,'xingliRel');shot(pg,'relationship.png')
 go(pg,'aiSettings');pg.locator('#endpoint').fill('https://example.invalid/chat/completions');pg.locator('#model').fill('mock');pg.locator('#apiKey').fill('fake')
 click(pg,'[data-act=apiEnable]');click(pg,'[data-act=approveConsent]');go(pg,'chat');chat(pg,'我喜欢什么书')
 req=pg.evaluate("()=>bridgeCalls.filter(x=>x.method==='ai').at(-1)")
 assert '神秘复苏' in req['messages'][0]['content'] and '深色主题' not in req['messages'][0]['content']
 pg.evaluate("(id)=>window.receiveNativeAi(id,'收到','')",req['id'])
 go(pg,'memory');click(pg,'[data-act=removeMemory][data-id="1"]');click(pg,'[data-act=removeMemoryConfirm]')
 pg.reload();go(pg,'memory');assert '深色主题' not in pg.locator('#view').inner_text()
 assert not errors,errors
 assert pg.evaluate('()=>document.documentElement.scrollWidth<=innerWidth')
 b.close()
 print('PASS old-beta migration, standalone chat, sticker, memory recall, local candidate and source, correction, opt-in reminder, context relevance, deleted memory restart')