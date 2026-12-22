"""3.1 synthetic mobile browser/bridge regression, not native or live API verification."""
import os, json
from pathlib import Path
from playwright.sync_api import sync_playwright
url=(Path(os.environ["TODAYARCHIVE_WEB_HOST"])/"index.html").resolve().as_uri()
bridge=r"""
window.calls=[];
const ok=(value='')=>JSON.stringify({ok:true,value});
window.ArchiveNative={
 loadState:()=>ok(localStorage.getItem('ux31mock')||''),
 saveState:v=>{localStorage.setItem('ux31mock',v);return ok()},
 aiConfig:()=>ok(JSON.stringify({enabled:true,model:'mock',endpoint:'https://example.invalid/chat/completions'})),
 requestAi:(id,kind,msg)=>calls.push({id,kind,messages:JSON.parse(msg)}),
 exportPortableBackup:p=>calls.push({kind:'export',valid:p.length>=8}),
};
"""
def click(p,sel):p.locator(sel).first.click()
def nav(p,route):click(p,f'#nav [data-go="{route}"]')
def fill(p,id,t):p.locator('#'+id).fill(t)
def state(p):return p.evaluate("()=>JSON.parse(localStorage.getItem('ux31mock'))")
def counter(p,id,n,maxn):
    assert p.locator('#'+id+'Count').inner_text()==f'{n} / {maxn}'
    assert p.locator('#'+id).get_attribute('maxlength')==str(maxn)
with sync_playwright() as pw:
    opts={'headless':True,'args':['--no-sandbox']}
    if os.environ.get('CHROMIUM_PATH'):opts['executable_path']=os.environ['CHROMIUM_PATH']
    b=pw.chromium.launch(**opts);ctx=b.new_context(viewport={'width':390,'height':844},is_mobile=True,has_touch=True);ctx.add_init_script(bridge)
    p=ctx.new_page();p.set_default_timeout(8500);errors=[];p.on('pageerror',lambda e:errors.append(str(e)))
    p.goto(url);click(p,'[data-go=intro]');click(p,'[data-go=name]')
    fill(p,'nameInput','测试主人');counter(p,'nameInput',4,18);click(p,'[data-act=saveName]')
    assert p.locator('#nav .nav-btn').all_inner_texts()==['小屋','档案','星璃','我的']
    assert '星璃的今日便签' not in p.locator('#view').inner_text()
    assert p.locator('.bubble-entry').count()==0
    counter(p,'quickText',0,20000);fill(p,'quickText','快速记录测试');counter(p,'quickText',6,20000)
    click(p,'[data-go=draft]');fill(p,'diaryBody','未完成的普通草稿');counter(p,'diaryBody',8,20000)
    assert not p.locator('#draftDetails').evaluate('(el)=>el.open')
    nav(p,'home');assert state(p)['draft']['body']=='未完成的普通草稿'
    assert p.locator('#quickText').input_value()=='快速记录测试'
    click(p,'#quickForm button[type=submit]');assert len(state(p)['records'])==1
    assert state(p)['draft']['body']=='未完成的普通草稿'
    assert '快速记录测试' in state(p)['records'][0]['body']
    click(p,'[data-act=poke]');assert '傲娇' in p.locator('#pokeFace').inner_text()
    for i in range(4):click(p,'[data-act=poke]')
    assert '鼓脸' in p.locator('#pokeFace').inner_text()
    for i in range(5):click(p,'[data-act=poke]')
    assert '阿巴阿巴' in p.locator('#pokeFace').inner_text()
    # Explicit diary sharing is a single separate letter request (not normal chat).
    nav(p,'records');click(p,'[data-act=openRec]');click(p,'[data-go=aiLetter]')
    assert p.evaluate('calls.length')==0
    click(p,'[data-act=reply]');click(p,'[data-act=approveConsent]')
    req=p.evaluate('calls.at(-1)');assert req['kind']=='letter'
    assert '快速记录测试' in req['messages'][1]['content']
    p.evaluate("(id)=>receiveNativeAi(id,'模拟日记回信','')",req['id'])
    nav(p,'chat');p.evaluate("""()=>{s.chat=[{id:'shared',kind:'shared_diary',role:'user',text:'已分享旧日记'},{id:'shared-reply',role:'assistant',text:'旧日记回信'},{id:'a',role:'user',text:'kskbl'},{id:'b',role:'user',text:'今天有点累'},{id:'c',role:'assistant',text:'我在听'}];persist();render()}""")
    n=p.evaluate('calls.length')
    counter(p,'chatInput',0,2000);fill(p,'chatInput','你好');counter(p,'chatInput',2,2000);fill(p,'chatInput','')
    click(p,'[data-act=draftFromChat]')
    assert p.locator('#diaryBody').input_value()=='kskbl\n今天有点累'
    assert p.evaluate('calls.length')==n and len(state(p)['records'])==1
    fill(p,'diaryTitle','聊天整理');counter(p,'diaryTitle',4,48)
    fill(p,'diaryBody','用户确认后的正文');counter(p,'diaryBody',8,20000)
    click(p,'#draftDetails summary');fill(p,'tags','生活');counter(p,'tags',2,200)
    nav(p,'home');assert state(p)['chatDraft']['body']=='用户确认后的正文' and len(state(p)['records'])==1
    p.reload();nav(p,'chat');click(p,'[data-act=draftFromChat]')
    assert p.locator('#diaryBody').input_value()=='用户确认后的正文'
    click(p,'[data-act=saveRec]');assert state(p)['chatDraft'] is None and len(state(p)['records'])==2
    assert state(p)['draft']['body']=='未完成的普通草稿'
    assert set(state(p)['archivedChatIds'])=={'a','b'}
    nav(p,'chat');click(p,'[data-act=draftFromChat]')
    assert p.evaluate('page')=='chat' and len(state(p)['records'])==2
    p.evaluate("""()=>{s.chat.push({id:'d',role:'user',text:'今天发生了一件新事'});persist();render()}""")
    click(p,'[data-act=draftFromChat]');assert p.locator('#diaryBody').input_value()=='今天发生了一件新事'
    nav(p,'profile');assert '成就收藏' in p.locator('#view').inner_text()
    click(p,'[data-go=organize]');assert '聊天整理草稿' in p.locator('#view').inner_text()
    click(p,'[data-act=portableExportAsk]')
    fill(p,'backupPassword','only-test-password');counter(p,'backupPassword',18,128)
    fill(p,'backupPassword2','only-test-password');click(p,'[data-act=portableExport]')
    assert p.evaluate('calls.at(-1).kind')=='export' and 'only-test-password' not in json.dumps(state(p))
    p.evaluate("()=>receiveNativeBackup('export',true,'')")
    nav(p,'profile');click(p,'[data-go=mailbox]');fill(p,'letterText','未来的信');counter(p,'letterText',4,20000)
    nav(p,'home');click(p,'[data-act=newTask]');fill(p,'taskName','每日一件事');counter(p,'taskName',5,36)
    nav(p,'chat');click(p,'[data-go=memory]');click(p,'[data-act=newMemory]');fill(p,'memoryText','喜欢手账');counter(p,'memoryText',4,120)
    p.locator('#modal form button').click();nav(p,'chat');click(p,'[data-go=aiSettings]')
    fill(p,'endpoint','https://example.invalid/chat/completions');counter(p,'endpoint',40,2048)
    fill(p,'model','mock');counter(p,'model',4,150)
    fill(p,'apiKey','dummy');counter(p,'apiKey',5,1024)
    assert p.evaluate('()=>document.documentElement.scrollWidth<=innerWidth')
    assert not errors,errors;b.close()
    print('PASS UX31 mobile browser: four tabs, quick note, poke sequence, moved achievements, counters, explicit diary/share exclusion, separate drafts, save/reload/dedup, backup handoff')
