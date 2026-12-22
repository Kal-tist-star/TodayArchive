from pathlib import Path
import os, json
from playwright.sync_api import sync_playwright
W=Path(os.environ['TODAYARCHIVE_WEB_HOST'])
URL=(W/'index.html').resolve().as_uri()
BRIDGE=r"""
window.calls=[];
const ok=(value='')=>JSON.stringify({ok:true,value});
window.ArchiveNative={loadState:()=>ok(localStorage.getItem('simstate')||''),saveState:v=>{localStorage.setItem('simstate',v);return ok()},aiConfig:()=>ok(JSON.stringify({enabled:true,endpoint:'https://example.invalid/chat/completions',model:'mock'})),requestAi:(id,kind,msg)=>calls.push({id,kind,msg:JSON.parse(msg)})};
"""
def click(pg,sel):pg.locator(sel).first.click()
def send(pg,t):pg.locator('#chatInput').fill(t);click(pg,'#chatForm button')
def go(pg,route):pg.evaluate('(r)=>go(r)',route)
with sync_playwright() as p:
 opts={'headless':True,'args':['--no-sandbox']}
 if os.environ.get('CHROMIUM_PATH'):opts['executable_path']=os.environ['CHROMIUM_PATH']
 browser=p.chromium.launch(**opts);context=browser.new_context(viewport={'width':390,'height':844},is_mobile=True,has_touch=True);context.add_init_script(BRIDGE)
 pg=context.new_page();pg.set_default_timeout(8500);errors=[];pg.on('pageerror',lambda e:errors.append(str(e)));pg.goto(URL)
 click(pg,'[data-go=intro]');click(pg,'[data-go=name]');pg.locator('#nameInput').fill('连续性测试');click(pg,'[data-act=saveName]')
 pg.evaluate("""()=>{s.aiConsent=JSON.stringify(['https://example.invalid/chat/completions','mock','v2-local-time-confirmed-memory']);s.chat=[{role:'user',text:'我计划周末做红烧肉配凉拌黄瓜'},{role:'assistant',text:'已经记下搭配'}];for(let i=0;i<29;i++){s.chat.push({role:'user',text:'今天整理资料第'+i+'项'},{role:'assistant',text:'继续整理'})}persist();go('chat')}""")
 assert pg.locator('#view').get_by_text('记忆与 AI 设置',exact=True).count()==0
 assert '不自动发送日记' not in pg.locator('#view').inner_text()
 send(pg,'还记得红烧肉搭配吗')
 assert pg.locator('#modal').evaluate('(e)=>e.open')
 assert '24 轮' in pg.locator('#modal').inner_text()
 assert pg.evaluate('calls.length')==0
 click(pg,'[data-act=approveConsent]')
 req=pg.evaluate('calls.at(-1)')
 assert len(req['msg'])>13 and len(req['msg'])<=49
 assert '凉拌黄瓜' in req['msg'][0]['content']
 pg.evaluate("(id)=>receiveNativeAi(id,'记得，配凉拌黄瓜。','')",req['id'])
 send(pg,'我明天继续整理这一章')
 assert not pg.locator('#modal').evaluate('(e)=>e.open')
 req=pg.evaluate('calls.at(-1)')
 pg.evaluate("(id)=>receiveNativeAi(id,'好呀，明天再聊。','')",req['id'])
 assert pg.evaluate("()=>s.continuity.episodes.length")>=2
 go(pg,'memory');assert '对话连续性' in pg.locator('#view').inner_text();click(pg,'[data-act=contextMode][data-val=compact]');go(pg,'chat');send(pg,'现在聊聊其他事情')
 # A separate consent signature means the narrower mode is confirmed once if existing signature changed.
 if pg.locator('#modal').evaluate('(e)=>e.open'):click(pg,'[data-act=approveConsent]')
 req=pg.evaluate('calls.at(-1)');assert len(req['msg'])<=13 and '凉拌黄瓜' not in req['msg'][0]['content']
 pg.evaluate("(id)=>receiveNativeAi(id,'收到','')",req['id'])
 go(pg,'aiSettings');click(pg,'[data-act=clearChatAsk]');click(pg,'[data-act=clearChat]')
 assert pg.evaluate('()=>s.chat.length===0&&s.continuity.episodes.length===0')
 assert not errors,errors
 browser.close()
 print('PASS one-time expanded-context consent, >6-turn adaptive chat, older relevant recall, no second charge, compact mode, clear chat + excerpts')
