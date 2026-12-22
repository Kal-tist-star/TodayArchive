const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const base=path.join(__dirname,'../app/src/main/assets');
const UX=require(path.join(base,'ux31-core.js'));
const Xingli=require(path.join(base,'companion-core.js'));
const S={chat:[
 {role:'user',kind:'shared_diary',text:'原日记正文'},
 {role:'assistant',text:'星璃回信不应整理'},
 {role:'user',text:'kskbl'},
 {role:'user',text:'今天有点累'},
 {role:'assistant',text:'我在听'}
]};
UX.normalize(S);
const P=UX.proposal(S,Xingli.digest);
assert.equal(P.body,'kskbl\n今天有点累');
assert.equal(P.sourceIds.length,2);
assert.equal(new Set(S.chat.map(m=>m.id)).size,S.chat.length);
UX.markArchived(S,P.sourceIds);
assert.equal(UX.proposal(S),null);
S.chat.push({role:'user',text:'这是后面发生的新事情',id:'new'});
assert.equal(UX.proposal(S).body,'这是后面发生的新事情');
S.chat.push({role:'user',text:'别记录了',id:'norec'});
assert.equal(UX.proposal(S),null);
S.chat.push({role:'user',text:'这是之后明确新说的事',id:'after'});
assert.equal(UX.proposal(S).body,'这是之后明确新说的事');
S.xingli={hiddenSources:['after']};
assert.equal(UX.proposal(S,Xingli.digest),null);
assert.equal(UX.canOffer(S,Xingli.digest),false);
assert.equal(UX.titleFor('  先写一句。再写一句'),'先写一句');
assert.equal(UX.LIMIT.body,20000);assert.equal(UX.LIMIT.chat,2000);
const many={chat:[{role:'user',text:'甲'.repeat(22),id:'a'},{role:'user',text:'乙'.repeat(10),id:'b'}]};
const bounded=UX.proposal(many,null,30);assert.equal(bounded.body,'乙'.repeat(10));assert.equal(bounded.partial,true);
// Exercise the real app state functions with lightweight DOM stubs. No browser/native/crypto claims.
const elems={};class Elem{
 constructor(id){this.id=id;this.value='';this.innerHTML='';this.textContent='';this.scrollTop=0;this.scrollHeight=100;this.style={setProperty(){}};this.classList={add(){},remove(){},toggle(){}};this.dataset={};this.open=false;}
 addEventListener(){} showModal(){this.open=true} close(){this.open=false} focus(){} querySelector(){return null}
}
const doc={getElementById:id=>elems[id]||(elems[id]=new Elem(id)),addEventListener(){},querySelectorAll(){return []}};
const map=new Map();
const box={console,document:doc,localStorage:{getItem:k=>map.get(k),setItem:(k,v)=>map.set(k,v)},setTimeout:()=>0,clearTimeout(){},setInterval:()=>0,clearInterval(){},addEventListener(){},Date,Math,Intl};
box.window=box;vm.createContext(box);
for(const f of ['companion-core.js','continuity.js','ux31-core.js','app.js'])vm.runInContext(fs.readFileSync(path.join(base,f),'utf8'),box,{filename:f});
const run=code=>vm.runInContext(code,box);
run("s.name='测试';go('home')");
assert.match(elems.view.innerHTML,/id="quickText"/);
assert.doesNotMatch(elems.view.innerHTML,/星璃的今日便签|今天想存下什么/);
assert.match(elems.nav.innerHTML,/小屋.*档案.*星璃.*我的/);
assert.doesNotMatch(elems.nav.innerHTML,/成就/);
elems.quickText=new Elem('quickText');elems.quickText.value='独立速记';
run("s.draft={title:'旧草稿',body:'要保留的文字',mood:'平静',weather:'晴天',tags:'',date:day(),time:timeNow(),photos:[],favorite:false};quickSave()");
assert.equal(run('s.records.length'),1);assert.equal(run('s.draft.body'),'要保留的文字');
run("s.chat=[{id:'shared',role:'user',kind:'shared_diary',text:'旧日记'},{id:'usr1',role:'user',text:'kskbl'},{id:'usr2',role:'user',text:'今天有点累'},{id:'assistant',role:'assistant',text:'助手回复'}];go('chat');startChatDraft()");
assert.equal(run('page'),'chatDraft');assert.equal(run('s.chatDraft.body'),'kskbl\n今天有点累');assert.equal(run('s.records.length'),1);
assert.match(elems.fixed.innerHTML,/保存档案/);
for(const [id,value] of Object.entries({diaryTitle:'草稿标题',diaryBody:'修订过的用户正文',mood:'平静',weather:'晴天',tags:'',date:run('day()'),time:run('timeNow()')})){elems[id]=new Elem(id);elems[id].value=value}
run("saveEditor(false)");assert.equal(run('s.chatDraft.body'),'修订过的用户正文');assert.equal(run('s.draft.body'),'要保留的文字');assert.equal(run('s.records.length'),1);
run("handle('saveRec',{dataset:{}})");assert.equal(run('s.records.length'),2);assert.equal(run('s.chatDraft'),null);assert.equal(run('s.draft.body'),'要保留的文字');
assert.equal(run('s.archivedChatIds.includes("usr1")&&s.archivedChatIds.includes("usr2")'),true);
run("go('chat');startChatDraft()");assert.equal(run('page'),'chat');assert.equal(run('s.records.length'),2);
console.log('PASS UX31 pure + DOM-state: source exclusion, no-record boundary, hidden sources, bounded proposal, independent quick/draft and explicit final save, deduplication, four tabs');
