'use strict';
const $=id=>document.getElementById(id);
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const A='assets/';
const img=(name,cls='',alt='')=>'<img class="'+esc(cls)+'" src="'+esc(/^data:image\/(jpeg|png);base64,[A-Za-z0-9+/=]+$/.test(name)?name:A+name)+'" alt="'+esc(alt)+'">';
const btn=(label,go,cls='secondary',ex='')=>'<button class="'+cls+'" '+(go?'data-go="'+go+'" ':'')+ex+'>'+esc(label)+'</button>';
const act=(label,key,cls='secondary',ex='')=>'<button class="'+cls+'" data-act="'+key+'" '+ex+'>'+esc(label)+'</button>';
const ico=name=>img('icons/'+name+'.png');
const card=content=>'<div class="card">'+content+'</div>';
const hint=text=>'<p class="hint">'+esc(text)+'</p>';
const field=(label,html)=>'<div class="field"><label>'+esc(label)+'</label>'+html+'</div>';
const input=(id,value='',placeholder='',type='text',ex='')=>'<input aria-label="'+esc(placeholder||id)+'" id="'+id+'" value="'+esc(value)+'" placeholder="'+esc(placeholder)+'" type="'+type+'" '+ex+'>';
const textarea=(id,value='',ph='')=>'<textarea id="'+id+'" aria-label="'+esc(ph||id)+'" placeholder="'+esc(ph)+'">'+esc(value)+'</textarea>';
const select=(id,options,value)=>'<select id="'+id+'" aria-label="'+esc(id)+'">'+options.map(x=>'<option '+(x===value?'selected':'')+'>'+esc(x)+'</option>').join('')+'</select>';
const avatar=(size='',idx=0)=>'<span role="img" aria-label="星璃" class="avatar '+size+'" style="background-position:'+((idx%3)*50)+'% '+(Math.floor(idx/3)*100)+'%"></span>';
const bar=(n)=>'<div class="progress"><span style="width:'+Math.max(0,Math.min(100,n))+'%"></span></div>';
const tag=s=>'<span class="tag">'+esc(s)+'</span>';
const row=(label,sub,go,icon='')=>'<button class="feature-row" data-go="'+go+'">'+(icon?ico(icon):'')+'<span class="grow"><b>'+esc(label)+'</b>'+(sub?'<small>'+esc(sub)+'</small>':'')+'</span><span class="chevron">›</span></button>';
const title=(s)=>'<h2>'+esc(s)+'</h2>';
const primary=(s,go)=>btn(s,go,'primary wide');
const native=window.ArchiveNative||null;
const day=(d=new Date())=>d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0');
const addDays=(n,d=new Date())=>{const x=new Date(d);x.setDate(x.getDate()+n);return day(x)};
const timeNow=()=>{const d=new Date();return String(d.getHours()).padStart(2,'0')+':'+String(d.getMinutes()).padStart(2,'0')};
const actualPeriod=()=>{const h=new Date().getHours();return h>=5&&h<10?'morning':h>=10&&h<16?'noon':h>=16&&h<19?'dusk':'night'};
const newId=()=>Date.now()*1000+Math.floor(Math.random()*1000);
const seed=()=>({schema:1,name:'',keeper:'星璃',period:actualPeriod(),periodOverride:false,season:'无',outfit:0,sessionPokes:0,pokeTotal:0,showPoke:false,xp:0,taskEdit:-1,taskDay:day(),taskXp:0,dayEntered:'',tasks:[],records:[],createdCount:0,badgesEarned:[],selected:0,draft:null,month:day().slice(0,7),filter:'',filterDate:'',filterMood:'全部',photo:0,badge:0,font:'16 字',paper:'原色',letters:[],memories:[],memoryEdit:-1,backup:false,trash:[],timer:1500,running:false,endAt:0,focusTaskId:0,bond:0,chat:[]});
let fatalError='',s=seed(),ai={enabled:false,endpoint:'',model:''},pendingAi=null,aiLetterReply='',photoToken='',editBuffer=null,receiptXp=20;
function loadState(){
 try{
  let raw='';
  if(native){const r=JSON.parse(native.loadState());if(!r.ok){fatalError=r.error;return;}raw=r.value}
  else raw=localStorage.getItem('todayarchive.android.test.v1')||'';
  if(raw){const value=JSON.parse(raw);if(value.schema!==1||!Array.isArray(value.records)||!Array.isArray(value.tasks)||!Array.isArray(value.chat))throw Error('档案格式无效');s={...seed(),...value};}
  s.sessionPokes=0;s.showPoke=false;s.period=s.periodOverride?s.period:actualPeriod();
 }catch(e){fatalError='档案无法读取，已停止写入以保护原有数据。';}
}
loadState();
let page=s.name?'home':'cover',history=[],timerId=null,toastID=null;
function persist(){
 if(fatalError)return false;
 const json=JSON.stringify(s);
 try{
  if(native){const r=JSON.parse(native.saveState(json));if(!r.ok){toast(r.error||'保存失败');return false}}
  else localStorage.setItem('todayarchive.android.test.v1',json);
  return true;
 }catch(e){toast('本机保存失败，请检查可用空间');return false}
}
function change(mutator){const old=JSON.stringify(s);try{mutator();updateBadges();if(persist())return true;s=JSON.parse(old)}catch(e){s=JSON.parse(old);toast('操作失败，请重试')}return false;}
function rollDay(){
 const now=day();let changed=false;
 if(s.taskDay!==now){s.tasks=s.tasks.filter(t=>t.repeat);s.tasks.forEach(t=>t.done=false);s.taskDay=now;s.taskXp=0;changed=true;}
 if(s.name&&s.dayEntered!==now){s.dayEntered=now;s.xp+=5;changed=true;}
 if(!s.periodOverride){let p=actualPeriod();if(p!==s.period){s.period=p;changed=true}}
 if(s.trash.some(x=>x.deletedAt&&Date.now()-x.deletedAt>=30*86400000)){s.trash=s.trash.filter(x=>!x.deletedAt||Date.now()-x.deletedAt<30*86400000);changed=true}
 return changed;
}
function uniqueDays(){return [...new Set(s.records.map(r=>r.date))].sort()}
function streak(){const ds=new Set(uniqueDays());let n=0,base=new Date();if(!ds.has(day(base)))base.setDate(base.getDate()-1);while(ds.has(day(base))){n++;base.setDate(base.getDate()-1)}return n}
function level(){return Math.floor(s.xp/100)+1}
function updateBadges(){if(!Array.isArray(s.badgesEarned))s.badgesEarned=[];const vals=badgeProgress();badges.forEach((b,i)=>{if(vals[i]>=b[4]&&!s.badgesEarned.includes(i)){s.badgesEarned.push(i);s.xp+=b[5]}})}
function getAiConfig(){if(!native)return;try{const r=JSON.parse(native.aiConfig());if(r.ok)ai=JSON.parse(r.value);else toast(r.error)}catch(e){toast('AI 配置不可用')}}
const pages={
 cover:['启动','第一次打开像翻开一本手账，直接使用旧项目插画，不再只放大 App 图标。','开启'],
 intro:['第一次见面','保留原来的星璃初见插画，让欢迎语和下一步清楚。','开启'],
 name:['写在扉页','只保留必要的昵称和管理员名。','开启'],
 home:['小屋','保留原标题、XP、原插画与今日任务；直接显示 AI 入口，上下留白更紧凑。','小屋'],
 dialogue:['聊几句','离线选项仍可用，AI 自由聊天独立主按钮。','小屋'],
 tasks:['每日任务','完成状态、推荐与新增入口分组；编辑/删除不再挤在主任务操作旁。','小屋'],
 taskEdit:['新建 / 编辑任务','保留 36 字限制、重复开关、明确的保存按钮。','小屋'],
 draft:['新建档案','正文优先，模板和附加信息有层次，底部“保存”固定显示。','档案'],
 edit:['编辑档案','与新建一致；原始日期、标签、图片和加锁选项保留。','档案'],
 records:['时光手账','整个档案卡可点击；日期分组；收藏图标和照片预览有清晰层级。','档案'],
 calendar:['存档日历','数字日期不截断，使用心情色点和图例；点击日期查看当天的公开记录。','档案'],
 detail:['档案详情','标题、日期和正文成为阅读主线；编辑、收藏、加锁和回信清晰分层。','档案'],
 search:['搜索与筛选','关键词、日期、心情合并到一个筛选区；结果使用统一档案卡。','档案'],
 favorites:['重要回忆','只显示已收藏的公开记忆；空态说明下一步。','档案'],
 unlock:['私密存档','明确本机 PIN 验证与加密边界；预览不校验真实 PIN。','档案'],
 receipt:['存档回执','保存成功和所得经验一眼可见，返回档案或小屋。','档案'],
 album:['多图详情','保留图片翻页、放大交互；不压缩图像比例。','档案'],
 collection:['成就收藏册','不同勋章采用不同现有美术图标，状态文字与进度区分已获得和未解锁。','成就'],
 badge:['成就详情','展示条件、获得状态、进度及奖励，不做空白详情。','成就'],
 profile:['我的档案','成长、星璃生活与隐私/应用设置分区，而不是一排相似按钮。','我的'],
 profileEdit:['编辑资料','保留本地昵称与管理员名，固定保存。','我的'],
 settings:['应用设置','常规偏好、AI、隐私和整理分区；注明 AI 默认关闭。','我的'],
 stats:['心情统计','保留公开记录统计；情绪分布配数值和文字。','我的'],
 privacy:['隐私设置','锁状态显眼、变更 PIN 单独入口；危险操作有说明。','我的'],
 companion:['档案馆小屋','保留星璃好感、书签、互动和换装，入口不混在一起。','陪伴工具'],
 wardrobe:['星璃衣橱 / 时节','实际原工程六套头像；选中状态明确，可查看四时段与节日。','陪伴工具'],
 mailbox:['时光信箱','写信、选择开启日期、寄存与到期状态分开。','陪伴工具'],
 letter:['拆信','展示到期信件示例，保留开启限制。','陪伴工具'],
 focus:['专注时钟','计时数字为主，开始与休息按钮明确，保留关联任务。','陪伴工具'],
 weekly:['生活周报','关键数据和一周心情并列，下面展示往日回忆。','陪伴工具'],
 organize:['档案整理','草稿箱、回收站、本机备份分组；恢复和删除有不同强调。','陪伴工具'],
 prefs:['手账偏好','字号、纸色、提醒分别配置，选中状态与预览说明直观。','陪伴工具'],
 card:['桌面服务卡片','只展示 App 自有卡片预览，不复刻系统桌面和系统选择器。','陪伴工具'],
 chat:['星璃 · 自由聊天','沿用已确认 B 版；克制的消息气泡和按情境出现的表情包。','星璃 AI'],
 memory:['星璃的记忆簿','用户主动确认的记忆，增改删与容量提示。','星璃 AI'],
 aiSettings:['陪伴设置','API 配置和数据管理分区；不调用真实接口。','星璃 AI'],
 aiLetter:['日记回信','发送前预览公开日记，不自动读取私人内容；示例回信仅本次显示。','星璃 AI']
};
const groups=[...new Set(Object.values(pages).map(x=>x[2]))];

function toast(text){$('toast').textContent=text;$('toast').classList.add('show');clearTimeout(toastID);toastID=setTimeout(()=>$('toast').classList.remove('show'),2200)}
function modal(content){$('modalContent').innerHTML=content;$('modal').showModal()}
function confirmAct(label,text,key){modal('<h2>'+esc(label)+'</h2>'+hint(text)+act('确认',key,'primary wide'))}
function go(key,remember=true){
 if(fatalError||!pages[key])return;
 if((page==='draft'||page==='edit')&&key!==page&&$('diaryBody')){if(page==='draft'){const d=readDraft();if(d.title||d.body||d.photos.length){if(!change(()=>{s.draft=d}))return;}}else if(editBuffer&&JSON.stringify(readDraft())!==JSON.stringify((({title,body,mood,weather,tags,date,time,photos,favorite})=>({title,body,mood,weather,tags,date,time,photos,favorite:!!favorite}))(rec()))){if(!window.confirm('离开将放弃本次未保存修改，继续吗？'))return;}}
 if(key==='edit'&&page!=='edit')editBuffer=JSON.parse(JSON.stringify(rec()));
 if(remember&&key!==page)history.push(page);if(page==='home'&&key!=='home')s.showPoke=false;
 if(key==='aiLetter')aiLetterReply='';
 page=key;render(false);
}
function back(){go(history.pop()|| (s.name?'home':'cover'),false)}
function activeTab(){if(['draft','edit','receipt','calendar','detail','search','favorites','unlock','album','aiLetter'].includes(page)||page==='records')return 'records';if(['collection','badge'].includes(page))return 'collection';if(['profile','profileEdit','settings','stats','privacy','companion','wardrobe','mailbox','letter','focus','weekly','organize','prefs','card'].includes(page))return 'profile';return 'home'}
function header(){
 const hidden=['cover','intro','name'].includes(page);$('head').classList.toggle('hidden',hidden);
 if(hidden){$('head').innerHTML='';return}
 if(page==='home'){$('head').innerHTML='<img class="home-title" src="assets/replica/title-ink.png" alt="今日已存档"><div class="grow"></div><button class="icon-btn" data-go="settings" aria-label="设置">'+ico('gear')+'</button>';return}
 if(page==='chat'){$('head').innerHTML='<button class="icon-btn back" data-act="back" aria-label="返回">‹</button>'+avatar('',s.outfit)+'<div class="head-chat"><h1>'+esc(s.keeper)+'</h1><small class="head-sub">档案馆 · 陪你聊一会儿</small></div><button class="icon-btn" data-go="memory" aria-label="星璃的记忆簿">'+ico('books')+'</button><button class="icon-btn" data-go="aiSettings" aria-label="陪伴设置">'+ico('gear')+'</button>';return}
 const main=['records','collection','profile'].includes(page);
 $('head').innerHTML=(main?'':'<button class="icon-btn back" data-act="back" aria-label="返回">‹</button>')+'<h1>'+esc(pages[page][0])+'</h1>'+(['memory','aiSettings','aiLetter'].includes(page)?btn('聊天','chat','text-btn'):'');
}
function nav(){if(['cover','intro','name'].includes(page)){$('nav').innerHTML='';return}$('nav').innerHTML=[['小屋','home','home'],['档案','records','records'],['成就','collection','badges'],['我的','profile','me']].map(([label,route,icon])=>'<button class="nav-btn '+(activeTab()===route?'active':'')+'" data-go="'+route+'">'+ico(icon)+esc(label)+'</button>').join('')}
function rec(){return s.records.find(x=>x.id===s.selected)||s.records[0]||{title:'暂无档案',body:'',date:'',mood:'平静',weather:'晴天',tags:'',photos:[]}}
function recCard(r){return '<button class="record" data-act="openRec" data-id="'+r.id+'"><div class="row between"><span class="title">'+esc(r.title)+'</span>'+(r.favorite?tag('已收藏'):'')+'</div><small class="muted">'+esc(r.mood)+' · '+esc(r.weather)+(r.tags?' · '+esc(r.tags):'')+'</small><div class="row"><p class="grow">'+esc(r.body)+'</p>'+(r.photos.length?img(r.photos[0],'rec-photo','日记图片'):'')+'</div></button>'}
function recList(arr){return arr.length?arr.map((r,i)=>(i===0||arr[i-1].date!==r.date?'<div class="section-label">'+esc(r.date)+'</div>':'')+recCard(r)).join(''):card('<h3>暂无匹配的公开档案</h3>'+hint('可以调整筛选条件，或新建一篇档案。')+btn('新建档案','draft','primary wide'))}
function chips(options,current,action){return '<div class="row wrap">'+options.map(x=>act(x,action,'chip '+(x===current?'on':''),'data-val="'+esc(x)+'"')).join('')+'</div>'}
function shelfNav(){return '<div class="shelf-nav">'+[['陪伴','companion'],['信箱','mailbox'],['专注','focus'],['回顾','weekly'],['整理','organize'],['偏好','prefs']].map(([l,p])=>btn(l,p,'chip '+(page===p||(page==='wardrobe'&&p==='companion')?'on':''))).join('')+'</div>'}
const seasonMeta={
 '无':['none','原始小屋'], '樱花':['spring','春日 · 樱花落在窗前'],
 '流萤':['summer','夏夜 · 流萤微光'], '枫叶':['autumn','秋日 · 枫叶来信'],
 '初雪':['winter','冬日 · 窗前落雪'], '中秋':['moon','中秋 · 月满小屋'],
 '圣诞':['christmas','圣诞 · 松枝彩灯'], '新春':['newyear','新春 · 红灯笼']
};
function seasonalLayers(){
 if(s.season==='无')return '';
 const asset='seasons/'+s.season+'.svg',key=seasonMeta[s.season][0];
 let result='<span class="season-wash" aria-hidden="true"></span>'+img(asset,'season-overlay season-one','');
 if(['spring','summer','autumn','winter','newyear'].includes(key))result+=img(asset,'season-overlay season-two','');
 if(key==='winter')result+=img(asset,'season-overlay season-three','');
 return result+'<span class="season-scene-label">'+esc(s.season)+'</span>';
}
function sceneArt(){
 return img('archives-'+s.period+'.webp','scene-base','时光档案馆小屋插画')+seasonalLayers();
}
function homeFace(){
 if(s.showPoke){return s.sessionPokes%10===0?['阿巴阿巴',9]:s.sessionPokes%5===0?['鼓脸',3]:['傲娇',2]}
 return s.period==='night'?['困倦',5]:null;
}
function pokeFace(){const f=homeFace();if(!f)return '';
 return '<div class="poke-bubble" role="status" aria-label="星璃 · '+f[0]+'"><div class="poke-sprite" aria-hidden="true" style="background-position:'+(f[1]%4*100/3)+'% '+(Math.floor(f[1]/4)*50)+'%"></div><span>星璃 · '+f[0]+'</span></div>';
}
function scene(){return '<div class="hero season-stage season-'+seasonMeta[s.season][0]+'">'+sceneArt()+'<span class="period-label">'+({morning:'清晨',noon:'午后',dusk:'黄昏',night:'夜晚'}[s.period])+'档案馆</span><button class="bubble-entry" data-go="dialogue">今天想存下什么？</button>'+btn('与星璃聊天','chat','chip hero-chat')+act('戳一戳','poke','chip poke')+'<div id="pokeFace" class="poke-anchor">'+pokeFace()+'</div></div>'}
function wardrobeScene(){return '<div id="wardrobeScene" class="wardrobe-scene season-stage season-'+seasonMeta[s.season][0]+'">'+sceneArt()+'</div>'}
function updateWardrobeScene(){
 const stage=$('wardrobeScene');if(!stage){render();return}
 // Update the illustration and selection in place, without tearing down the page.
 const top=$('view').scrollTop;
 stage.className='wardrobe-scene season-stage season-'+seasonMeta[s.season][0];
 stage.innerHTML=sceneArt();
 const desc=$('seasonDesc');if(desc)desc.textContent=seasonMeta[s.season][1]+' · '+({morning:'清晨',noon:'午后',dusk:'黄昏',night:'夜晚'}[s.period])+'档案馆';
 for(const el of document.querySelectorAll('#view [data-act="season"],#view [data-act="period"]')){
   const selected=el.dataset.act==='season'?el.dataset.val===s.season:(el.dataset.val==='auto'?!s.periodOverride:s.periodOverride&&el.dataset.val===s.period);
   el.classList.toggle('on',selected);el.setAttribute('aria-pressed',String(selected));
 }
 $('view').scrollTop=top;
}
function taskRow(t,i){return '<div class="taskrow">'+ico(t.icon||'books')+'<span class="grow"><b>'+esc(t.name)+'</b>'+(page==='tasks'?'<small class="muted" style="display:block">'+(t.repeat?'每日重复':'仅今天')+'</small>':'')+'</span><button class="check '+(t.done?'done':'')+'" data-act="taskToggle" data-id="'+i+'" aria-label="'+(t.done?'撤销完成':'完成任务')+'">'+(t.done?'✓':'')+'</button>'+(page==='tasks'?act('编辑','taskEdit','quiet small','data-id="'+i+'"'):'')+'</div>'}
function viewCover(){return '<section class="cover"><span class="eyebrow">✦ 时光档案馆</span><h1>今日已存档</h1>'+img('archives-noon.webp','hero-cover','星璃的小屋')+'<p>每个普通的今天，都值得被保存。<br>本地手账 · 只属于你</p>'+primary('翻开档案簿','intro')+'</section>'}
function viewIntro(){return '<section class="cover"><span class="eyebrow">第一次见面</span><h1>欢迎来到小屋</h1>'+img('archives-morning.webp','hero-cover','星璃的小屋')+'<p>「初次见面。我是星璃，<br>这里会替你收藏生活里的小事。」</p>'+primary('认识管理员','name')+'</section>'}
function viewName(){return '<section class="cover"><h1>写在扉页</h1><div class="wide">'+field('你的昵称',input('nameInput',s.name,'输入昵称','text','maxlength="18"'))+field('档案管理员',input('keeper',s.keeper,'管理员名称','text','maxlength="18"'))+act('保存并继续','saveName','primary wide')+'</div></section>'}
function viewHome(){let done=s.tasks.filter(t=>t.done).length;return '<div class="home-xp row"><span class="pill">Lv.'+level()+'</span><div class="grow">'+bar(s.xp%100)+'</div><span class="muted">'+(s.xp%100)+' / 100 XP</span></div>'+scene()+'<div class="home-content"><section class="tasks-block"><div class="row between">'+img('replica/tasks-ink.png','','今日任务')+'<button class="text-btn" data-go="tasks">'+done+'/'+s.tasks.length+' · 管理</button></div>'+s.tasks.map(taskRow).join('')+(!s.tasks.length?hint('今天还没有任务，点击管理添加第一项。'):'')+'<button class="primary wide" data-go="draft" aria-label="记录此刻">'+img('replica/save-ink.png','save-art','记录此刻')+'</button>'+'</section><div class="row between"><button class="quiet small" data-go="mailbox">时光信箱</button><button class="quiet small" data-go="focus">开始专注</button></div></div>'}
function viewDialogue(){return '<div class="stack">'+card(img('archives-'+s.period+'.webp','','星璃小屋').replace('<img','<img style="width:100%;border-radius:9px"')+'<div class="row" style="margin-top:10px">'+avatar('',s.outfit)+'<div><b>星璃</b><p style="margin:0">「来找我啦？我可没有一直等你。」</p></div></div>')+primary('与星璃自由聊天 · AI','chat')+title('离线聊几句')+'<div class="row wrap">'+['今天很开心','今天有点累','摸摸头','讲个故事','道个晚安'].map(x=>act(x,'offline','chip','data-val="'+x+'"')).join('')+'</div>'+hint('不启用 AI 时，这些互动也可以使用。')+'</div>'}
function viewTasks(){return '<div class="stack">'+card('<div class="row between"><h3>今天的任务</h3>'+tag(s.tasks.filter(t=>t.done).length+'/'+s.tasks.length+' 已完成')+'</div>'+bar(s.tasks.length?s.tasks.filter(t=>t.done).length/s.tasks.length*100:0)+s.tasks.map(taskRow).join('')+act('＋ 添加任务','newTask','primary wide'))+card(title('试试推荐任务')+'<div class="row wrap">'+['读十分钟书','散步五分钟'].map(x=>act(x,'recommend','chip','data-val="'+x+'"')).join('')+'</div>')+btn('开始专注','focus','secondary wide')+hint('未完成不会扣经验，重复完成不会重复奖励。')+'</div>'}
function viewTaskEdit(){let t=s.tasks[s.taskEdit]||{name:'',repeat:false};return field('任务名称（最多 36 字）',input('taskName',t.name,'例如：读十分钟书','text','maxlength="36"'))+card('<label class="row"><input id="repeat" type="checkbox" style="width:20px;min-height:22px" '+(t.repeat?'checked':'')+'> 每日重复</label>')+(s.taskEdit>=0?act('删除这项任务','deleteTaskAsk','quiet danger wide'):'')+hint('关闭每日重复时，当天任务仍会保留。')}
function currentDraft(){if(page==='edit')return editBuffer||rec();return s.draft||{title:'',body:'',date:day(),time:timeNow(),mood:'平静',weather:'晴天',tags:'',photos:[],favorite:false}}
function viewDraft(){const d=currentDraft();const moods=[...new Set(['平静','开心','激动','难过','生气','疲惫','焦虑','无语',d.mood])];return '<div class="row wrap" style="margin-bottom:14px">'+['学习','复盘','感恩','灵感'].map(x=>act(x,'template','chip','data-val="'+x+'"')).join('')+'</div>'+field('标题',input('diaryTitle',d.title,'给这一天留个名字','text','maxlength="48"'))+field('今天发生了什么？',textarea('diaryBody',d.body,'写下想留住的片段'))+'<div class="row between"><small class="muted">日记正文</small>'+(page==='draft'?act('暂存草稿','saveDraft','quiet small'):'')+'</div>'+card('<h3>心情与附加信息</h3><div class="spacer"></div><div class="field inline">'+field('心情',select('mood',moods,d.mood))+field('天气',select('weather',['晴天','多云','小雨','下雪'],d.weather))+'</div>'+field('自定义心情（最多 10 字）','<div class="row">'+input('customMood','','输入自定义心情','text','maxlength="10"')+act('设为心情','customMood','secondary small')+'</div>')+field('标签',input('tags',d.tags,'学习，生活（逗号分隔）'))+'<div class="field inline">'+field('日期',input('date',d.date,'选择日期','date'))+field('时间',input('time',d.time,'选择时间','time'))+'</div>')+'<div class="spacer"></div>'+card('<div class="row between"><h3>图片</h3>'+tag(d.photos.length+'/4')+'</div><div class="row wrap">'+d.photos.map((p,i)=>'<span class="photo-slot">'+img(p,'rec-photo','日记图片')+act('×','removePhoto','quiet','data-id="'+i+'" aria-label="移除图片"')+'</span>').join('')+act('＋ 添加图片','addPhoto','secondary small',d.photos.length>=4?'disabled':'')+'</div>'+hint('通过系统图片选择器导入，照片压缩后仅保存在本机。'))+'<div class="spacer"></div>'+hint('安卓版档案保存在本机加密存储，独立 PIN 私密锁尚未提供。') }
function viewRecords(){return '<div class="row between"><h2 style="margin:0">我的回忆</h2>'+primary('＋ 新建','draft').replace('primary wide','primary')+'</div><div class="row wrap" style="margin-top:12px">'+btn('月历','calendar','chip')+btn('搜索与筛选','search','chip')+btn('重要回忆','favorites','chip')+'</div>'+ (s.draft?'<div class="spacer"></div>'+btn('继续未完成草稿','draft','secondary wide'):'')+recList(s.records)}
function viewCalendar(){let [y,m]=s.month.split('-').map(Number);let offset=new Date(y,m-1,1).getDay(),last=new Date(y,m,0).getDate();let html='<div class="row between">'+act('‹','prevMonth','secondary small')+'<b>'+y+' 年 '+m+' 月</b>'+act('›','nextMonth','secondary small')+'</div><div class="spacer"></div><div class="cal-grid">';html+=['日','一','二','三','四','五','六'].map(x=>'<div class="dow">'+x+'</div>').join('');for(let i=0;i<offset;i++)html+='<span></span>';for(let n=1;n<=last;n++){let date=s.month+'-'+String(n).padStart(2,'0'),r=s.records.find(x=>x.date===date);html+='<button class="day '+(date===day()?'today':'')+'" data-act="calendarDate" data-val="'+date+'" aria-label="'+date+(r?' '+r.mood+' 有公开记录':' 无公开记录')+'">'+n+(r?'<span class="dot '+({开心:'gold',疲惫:'blue',难过:'pink'}[r.mood]||'')+'"></span>':'')+'</button>'}return card(html+'</div><div class="legend"><span><i class="dot"></i> 平静</span><span><i class="dot gold"></i> 开心</span><span><i class="dot blue"></i> 疲惫</span><span><i class="dot pink"></i> 难过</span></div>')+'<div class="spacer"></div>'+hint('点击日期查看公开档案。')+title('本月存档')+recList(s.records.filter(r=>r.date.startsWith(s.month)))}
function viewDetail(){const r=rec();return '<div class="record-detail"><span class="eyebrow">时光手账 · '+esc(r.date)+'</span><h2 style="font-size:28px;margin-top:4px">'+esc(r.title)+'</h2><div class="row wrap">'+tag(r.mood)+tag(r.weather)+tag(r.tags)+'</div><div class="line"></div><p style="font-size:16px;line-height:1.85;white-space:pre-wrap">'+esc(r.body)+'</p>'+(r.photos.length?'<button class="zoom" data-go="album">'+img(r.photos[0],'','日记图片')+'</button><div class="hint">查看 '+r.photos.length+' 张图片 ›</div>':'')+'<div class="line"></div><div class="two">'+btn('编辑档案','edit')+act(r.favorite?'取消收藏':'收藏','favorite')+act('导出 Markdown','exportText')+'</div><div class="spacer"></div>'+primary('写给星璃看 · AI','aiLetter')+act('移入回收站','deleteRecAsk','quiet danger wide')+'</div>'}
function viewSearch(){const arr=s.records.filter(r=>(!s.filter||[r.title,r.body,r.tags].some(x=>x.includes(s.filter)))&&(!s.filterDate||r.date===s.filterDate)&&(s.filterMood==='全部'||r.mood===s.filterMood));return card(field('关键词',input('searchText',s.filter,'标题、正文、标签'))+'<div class="field inline">'+field('心情',select('filterMood',[...new Set(['全部','平静','开心','激动','难过','疲惫',...s.records.map(r=>r.mood)])],s.filterMood))+field('日期',input('filterDate',s.filterDate,'选择日期','date'))+'</div><div class="row">'+act('应用筛选','applySearch','primary grow')+act('清空','resetSearch','secondary')+'</div>')+'<div class="section-label">找到 '+arr.length+' 篇公开档案</div>'+recList(arr)}
function viewFavorites(){return hint('把重要的回忆夹一枚书签。')+recList(s.records.filter(r=>r.favorite))}
function viewUnlock(){return viewPrivacy()}
function viewReceipt(){return '<div class="cover" style="min-height:0;padding-top:40px">'+ico('save')+'<h1 style="font-size:30px">今天，已被保存。</h1><p>「又帮你收藏了一份珍贵的回忆。」</p>'+tag('新增档案 +'+receiptXp+' XP')+primary('查看档案','records')+btn('回到小屋','home','secondary wide')+'</div>'}
function viewAlbum(){const r=rec();return r.photos.length?'<div class="stack"><button class="zoom" style="background:var(--white);border:1px solid var(--line);padding:6px" data-act="zoom">'+img(r.photos[s.photo%r.photos.length],'','日记图片').replace('<img','<img style="width:100%;border-radius:8px"')+'</button><div class="row between">'+act('‹ 上一张','photoPrev','secondary small')+tag((s.photo%r.photos.length+1)+' / '+r.photos.length)+act('下一张 ›','photoNext','secondary small')+'</div>'+btn('返回档案详情','detail','secondary wide')+hint('点击图片放大。')+'</div>':hint('本篇没有图片。')}
const badges=[['初次存档','save','保存第1篇日记',1,1,30],['三日不鸽','records','连续记录3天',3,3,30],['生活观察家','books','累计记录10篇',3,10,30],['快乐收藏家','leaf','收藏5篇回忆',1,5,30],['时间收藏家','badges','累计30篇记录',3,30,30],['夜猫子','me','夜间存档',0,1,30],['不许再戳了','home','累计互动50次',12,50,50],['平凡的奇迹','walk','连续记录7天',3,7,50]];
function badgeProgress(){return [s.createdCount,streak(),s.createdCount,s.records.filter(r=>r.favorite).length,s.createdCount,s.records.filter(r=>r.time&&(r.time<'05:00'||r.time>='23:00')).length,s.pokeTotal,streak()]}
function currentBadges(){const p=badgeProgress();return badges.map((b,i)=>[b[0],b[1],b[2],s.badgesEarned.includes(i)?Math.max(b[4],p[i]):Math.min(p[i],b[4]),b[4],b[5]])}
function viewCollection(){const list=currentBadges(),earned=list.filter(b=>b[3]>=b[4]).length;return card('<div class="row between"><h3>留给自己的小勋章</h3>'+tag(earned+' / 8')+'</div>'+bar(earned/8*100))+ '<div class="spacer"></div><div class="two">'+list.map((b,i)=>'<button class="badge-card '+(b[3]>=b[4]?'':'locked')+'" data-act="badge" data-id="'+i+'">'+ico(b[1])+'<b>'+b[0]+'</b><small>'+ (b[3]>=b[4]?'已获得':b[3]+'/'+b[4]+' · 未解锁')+'</small></button>').join('')+'</div>'}
function viewBadge(){const b=currentBadges()[s.badge];return '<div class="cover" style="min-height:0;padding:25px 8px">'+ico(b[1])+'<h2 style="font-size:27px">'+b[0]+'</h2>'+tag(b[3]>=b[4]?'已获得':'尚未解锁')+'</div>'+card(title('获得条件')+'<p>'+b[2]+'</p>'+bar(b[3]/b[4]*100)+'<p class="muted">'+b[3]+' / '+b[4]+'</p>'+tag('经验奖励 +'+b[5]))}
function viewProfile(){return '<div class="stack">'+card('<div class="row">'+avatar('large',s.outfit)+'<div class="grow"><h2>'+esc(s.name)+'</h2>'+tag('Lv.'+level()+' · 档案馆')+'</div></div><p class="muted">下一等级 '+(s.xp%100)+' / 100 XP</p>'+bar(s.xp%100))+'<div class="two"><div class="stat"><b>'+s.records.length+'</b>公开档案</div><div class="stat"><b>'+s.records.filter(r=>r.favorite).length+'</b>重要回忆</div></div>'+card(title('星璃与生活')+row('星璃衣橱','互动、换装和时节','wardrobe','me')+row('生活周报','心情与回忆','weekly','books')+row('时光信箱','给未来的自己','mailbox','records')+row('专注时钟','陪你学一会儿','focus','walk'))+card(title('我的资料与设置')+row('编辑资料','昵称与管理员','profileEdit','me')+row('手账偏好','字号、纸色、提醒','prefs','gear')+row('档案整理','草稿、回收站、备份','organize','records')+row('隐私设置','本机加密','privacy','gear')+row('应用设置','AI、关于应用','settings','gear'))+'</div>'}
function viewProfileEdit(){return '<div class="row" style="margin-bottom:16px">'+avatar('large',s.outfit)+'<h2>我的资料</h2></div>'+field('访客昵称',input('nameInput',s.name,'输入昵称','text','maxlength="18"'))+field('管理员名称',input('keeper',s.keeper,'管理员名称','text','maxlength="18"'))+hint('仅在本机使用，不需要账号。')}
function viewSettings(){return '<div class="stack">'+card(title('日常设置')+row('字号、纸色','','prefs','gear')+row('星璃 AI · 接口与记忆','','aiSettings','books')+row('隐私与本机数据','','privacy','gear')+row('档案整理与备份','','organize','records'))+card(title('关于应用')+hint('今日已存档 Android 1.0.0-alpha。AI 默认关闭；仅在主动发送或测试时联网。')+hint('Android 7.0 及以上（API 24），建议更新系统 WebView。'))+'</div>'}
function viewStats(){const moods=[...new Set(['开心','平静','激动','难过','生气','疲惫','焦虑','无语',...s.records.map(r=>r.mood)])];const sorted=moods.slice().sort((a,b)=>s.records.filter(r=>r.mood===b).length-s.records.filter(r=>r.mood===a).length);return '<div class="two"><div class="stat"><b>'+s.records.length+'</b>公开记录</div><div class="stat"><b>'+esc(s.records.length?sorted[0]:'暂无')+'</b>常见心情</div></div><div class="spacer"></div>'+card(title('心情分布')+moods.map(m=>{let n=s.records.filter(r=>r.mood===m).length;return '<div class="mood-row"><span>'+esc(m)+'</span>'+bar(s.records.length?n/s.records.length*100:0)+'<strong>'+n+'</strong></div>'}).join(''))}
function viewPrivacy(){return card(title('本机数据保护')+hint(native?'档案、图片、记忆与聊天保存在 Android 应用私有目录，使用设备 Android Keystore 的 AES-GCM 密钥加密。':'浏览器仅用于开发测试，不是安卓加密环境。')+hint('安卓初版暂未实现独立 PIN 私密锁或退出应用后的自动锁；请妥善保护设备解锁密码。卸载应用会删除本机档案。'))+'<div class="spacer"></div>'+card(title('数据与 AI')+hint('AI 默认关闭，仅主动发送聊天或确认日记回信时联网；密钥加密独立存储。')+btn('AI 接口设置','aiSettings','secondary wide'))}
function viewCompanion(){return shelfNav()+card('<div class="row">'+avatar('large',s.outfit)+'<div class="grow"><h2>星璃 · 档案馆伙伴</h2><p class="muted">好感 '+s.bond+' / 600</p>'+bar(s.bond/6)+'</div></div>')+'<div class="spacer"></div>'+card(title('星璃的便签')+'<p>「今天的任务记得慢慢来，我在这儿。」</p><div class="row wrap">'+['拍拍肩','摸摸头','送朵花'].map(x=>act(x,'offline','chip','data-val="'+x+'"')).join('')+'</div>')+'<div class="spacer"></div>'+primary('与星璃自由聊天','chat')+'<div class="spacer"></div>'+btn('打开星璃衣橱','wardrobe','secondary wide')}
const outfits=['星夜斗篷','月牙睡衣','学院制服','冬日围巾','夏日便服','节日华服'];
function viewWardrobe(){return shelfNav()+title('星璃的衣橱')+'<div class="three">'+outfits.map((n,i)=>'<button class="choice-card '+(s.outfit===i?'selected':'')+'" data-act="outfit" data-id="'+i+'"><div class="avatar large" style="margin:auto;background-position:'+i%3*50+'% '+Math.floor(i/3)*100+'%"></div><b style="font-size:12px">'+n+'</b><small class="muted" style="display:block">'+(s.outfit===i?'穿戴中':'换装')+'</small></button>').join('')+'</div><div class="spacer"></div>'+title('档案馆时节')+chips(['无','樱花','流萤','枫叶','初雪','中秋','圣诞','新春'],s.season,'season')+'<p class="hint season-description" id="seasonDesc" aria-live="polite">'+esc(seasonMeta[s.season][1])+' · '+({morning:'清晨',noon:'午后',dusk:'黄昏',night:'夜晚'}[s.period])+'档案馆</p>'+wardrobeScene()+'<div class="row wrap" style="margin-top:10px">'+[['清晨','morning'],['午后','noon'],['黄昏','dusk'],['夜晚','night'],['随时间','auto']].map(([n,v])=>act(n,'period','chip '+((v==='auto'?!s.periodOverride:s.periodOverride&&s.period===v)?'on':''),'data-val="'+v+'"')).join('')+'</div>'}
function viewMailbox(){return shelfNav()+card(title('写给未来的自己')+field('信纸',textarea('letterText','','等你读到这里的时候……'))+field('开启日期',input('letterDate',addDays(1),'开启日期','date'))+'<div class="row wrap">'+act('明天','letterTomorrow','chip')+act('30 天后','letterMonth','chip')+'</div><div class="spacer"></div>'+act('盖上火漆 · 封存','sealLetter','primary wide'))+'<div class="spacer"></div>'+title('寄存的信 · '+s.letters.length)+s.letters.map((l,i)=>card('<div class="row between"><span><b>'+esc(l.date)+'</b><small class="muted" style="display:block">'+(l.date<=day()?'已到开启时间':'尚未到期')+'</small></span>'+act('拆信','openLetter','secondary small','data-id="'+i+'" '+(l.date>day()?'disabled':''))+'</div>')).join('')}
function viewLetter(){const l=s.letters[s.letterIndex||0];return l?card(title('一封来自过去的信')+hint('约定开启日期 · '+l.date)+'<p style="font-size:16px;line-height:1.8">'+esc(l.text)+'</p>'+btn('返回信箱','mailbox','secondary wide')):hint('还没有寄存的信。')}
function viewFocus(){const mins=Math.floor(s.timer/60),seconds=s.timer%60;return shelfNav()+card('<div style="text-align:center">'+avatar('large',s.outfit)+'<h2>陪你读一会儿</h2><p class="muted">专注时间</p><div class="countdown" id="clock">'+String(mins).padStart(2,'0')+':'+String(seconds).padStart(2,'0')+'</div></div><div class="two">'+act(s.running?'暂停专注':'开始专注','timerToggle','primary')+act('休息 5 分钟','break','secondary')+'</div><div class="spacer"></div>'+field('自定义分钟数',input('customMinutes','25','分钟','number','min="1" max="120"'))+act('设置时长','applyTimer','secondary wide'))+'<div class="spacer"></div>'+card(title('关联任务')+s.tasks.map((t,i)=>'<label class="feature-row"><input type="radio" name="focusTask" value="'+t.id+'" '+(s.focusTaskId===t.id?'checked':'')+' style="width:18px;min-height:18px"> '+esc(t.name)+'</label>').join('')+hint('计时依据实际结束时间，回到应用可继续显示；安卓初版暂不发送后台系统通知。'))}
function viewWeekly(){const dates=Array.from({length:7},(_,i)=>addDays(i-6)),rs=s.records.filter(r=>dates.includes(r.date));return shelfNav()+'<div class="two"><div class="stat"><b>'+rs.length+'</b>最近 7 天记下的回忆</div><div class="stat"><b>'+s.tasks.filter(x=>x.done).length+'/'+s.tasks.length+'</b>今日任务</div><div class="stat"><b>'+rs.reduce((a,r)=>a+r.body.length,0)+'</b>本周记录字数</div><div class="stat"><b>'+streak()+'</b>连续记录天数</div></div><div class="spacer"></div>'+card(title('这一周的心情')+'<div class="cal-grid">'+dates.map(d=>{const r=rs.find(r=>r.date===d);return '<div class="day">'+Number(d.slice(-2))+(r?'<span class="dot '+({开心:'gold',疲惫:'blue',难过:'pink'}[r.mood]||'')+'"></span>':'')+'</div>'}).join('')+'</div><div class="row wrap" style="margin-top:12px">'+btn('心情月历','calendar','chip')+btn('心情统计','stats','chip')+'</div>')+'<div class="spacer"></div>'+title('往日回忆')+recList(rs.slice(0,3))}
function viewOrganize(){return shelfNav()+'<div class="stack">'+card(title('草稿箱')+hint(s.draft?'有一篇未完成的草稿。':'暂无草稿。')+btn('接着写','draft','secondary wide')+act('丢弃草稿','discardDraftAsk','quiet danger wide',s.draft?'':'disabled'))+card(title('回收站 · '+s.trash.length)+hint('保留 30 天，永久删除前须确认。')+s.trash.map((r,i)=>'<div class="row between"><span class="grow">'+esc(r.title)+'</span>'+act('恢复','restore','secondary small','data-id="'+i+'"')+act('永久删除','purgeAsk','quiet danger small','data-id="'+i+'"')+'</div>').join(''))+card(title('本机备份')+hint(s.backup?'加密快照已创建。':'尚未创建备份。备份保存在当前设备，并非云备份；卸载应用会删除。')+act('更新备份','backup','secondary wide')+act('恢复备份','restoreBackupAsk','quiet danger wide',s.backup?'':'disabled'))+'</div>'}
function viewPrefs(){return shelfNav()+card(title('阅读字号')+chips(['14 字','16 字','18 字','21 字'],s.font,'font')+'<p style="font-size:'+parseInt(s.font)+'px;line-height:1.8;margin-top:15px">每个普通的今天，都值得被保存。</p>'+title('手账纸色')+chips(['原色','青瓷','桃粉'],s.paper,'paper'))+'<div class="spacer"></div>'+hint('安卓初版暂不支持系统定时提醒和桌面小组件。')}
function viewCard(){return hint('安卓初版暂未支持桌面小组件。')}
function viewChat(){return '<div class="chat-time">'+(ai.enabled?'星璃 · AI 聊天':'星璃 · 离线陪伴')+'</div>'+(!s.chat.length?card('<div class="row">'+avatar('large',s.outfit)+'<div><b>今天过得怎么样？</b><p class="muted">可以先说几句话。</p></div></div>'):'')+s.chat.map((m,i)=>'<div class="msg '+(m.role==='user'?'user':'')+'">'+(m.role==='assistant'?avatar('tiny',s.outfit):'')+'<div class="msg-text" '+(m.role==='user'?'data-act="rememberChat" data-id="'+i+'" title="点击可加入记忆" tabindex="0" role="button"':'')+'>'+esc(m.text)+'</div></div>'+(m.tea?img('xingli-tea.png','tea','星璃捧茶表情包'):'')).join('')+(pendingAi?hint('等一等，星璃正在回复……'):'')+hint(ai.enabled?'发送时将使用最近 6 轮对话及你确认过的记忆，不自动发送日记。':'未启用 AI：回复来自本机预设的情境对白，不是生成式模型。')+btn('记忆与 AI 设置','aiSettings','quiet wide')}

function viewMemory(){return '<div class="row between"><h2 style="margin:0">记住的事</h2>'+tag(s.memories.length+' / 20')+'</div>'+hint('由你确认、修改或忘记。启用 AI 后，每次主动发送聊天会使用这些记忆。')+'<div class="line"></div>'+s.memories.map((m,i)=>'<div class="memory-row"><span class="num">'+String(i+1).padStart(2,'0')+'</span><div class="grow"><p style="font-size:16px;margin:0">'+esc(m)+'</p><small class="muted">已确认保存</small><div class="actions">'+act('修改','editMemory','quiet','data-id="'+i+'"')+act('忘记','removeMemory','quiet danger','data-id="'+i+'"')+'</div></div></div>').join('')+'<div class="spacer"></div>'+act('＋ 添加一条记忆','newMemory','secondary wide')+hint('忘记后，原聊天仍会保留。')}
function viewAiSettings(){return '<div class="row between"><h2 style="margin:0">AI 连接</h2>'+tag(ai.enabled?'已启用':'未启用')+'</div><div class="spacer"></div>'+field('服务地址 · OpenAI 兼容',input('endpoint',ai.endpoint||'https://api.deepseek.com/chat/completions','完整 HTTPS 服务地址'))+field('模型名称',input('model',ai.model||'deepseek-chat','模型名称'))+field('API Key',input('apiKey','','填写 API Key','password','autocomplete="off"'))+act('保存并启用','apiEnable','primary wide',native?'':'disabled')+'<div class="spacer"></div>'+act('测试连接','apiTest','secondary wide',ai.enabled&&!pendingAi?'':'disabled')+hint('密钥由 Android Keystore 加密存储；不会显示或打包进 GitHub。调用服务可能产生费用。仅主动启用、发送或测试时才向指定 HTTPS 服务发送文字。')+'<div class="line"></div>'+title('数据管理')+btn('管理确认记忆','memory','secondary wide')+act('清空本机聊天','clearChatAsk','quiet danger wide')+act('关闭 AI 并移除密钥','apiOff','quiet danger wide',ai.enabled?'':'disabled') }
function viewAiLetter(){const r=rec();return title('发送前预览')+hint('确认后只发送这篇公开日记的标题、正文与角色指令，不发送照片、聊天历史或记忆。服务商可能保存请求并收费。')+card('<h2 style="font-size:23px">'+esc(r.title)+'</h2>'+hint(r.date+' · 本次选中的日记')+'<div class="line"></div><p style="font-size:16px;line-height:1.8;white-space:pre-wrap">'+esc(r.body)+'</p>')+'<div class="spacer"></div>'+(ai.enabled?act(pendingAi?'正在发送…':'确认发送给星璃','reply','primary wide',pendingAi?'disabled':''):btn('先启用 AI','aiSettings','primary wide'))+hint('回信只显示在本次页面，不写入聊天记录或记忆。')+(aiLetterReply?'<div class="line"></div><div class="row">'+avatar('',s.outfit)+title('星璃的回信')+'</div>'+card('<p style="white-space:pre-wrap">'+esc(aiLetterReply)+'</p>'):'')}
const renderers={cover:viewCover,intro:viewIntro,name:viewName,home:viewHome,dialogue:viewDialogue,tasks:viewTasks,taskEdit:viewTaskEdit,draft:viewDraft,edit:viewDraft,records:viewRecords,calendar:viewCalendar,detail:viewDetail,search:viewSearch,favorites:viewFavorites,unlock:viewUnlock,receipt:viewReceipt,album:viewAlbum,collection:viewCollection,badge:viewBadge,profile:viewProfile,profileEdit:viewProfileEdit,settings:viewSettings,stats:viewStats,privacy:viewPrivacy,companion:viewCompanion,wardrobe:viewWardrobe,mailbox:viewMailbox,letter:viewLetter,focus:viewFocus,weekly:viewWeekly,organize:viewOrganize,prefs:viewPrefs,card:viewCard,chat:viewChat,memory:viewMemory,aiSettings:viewAiSettings,aiLetter:viewAiLetter};
function render(preserveScroll=true){
 const v=$('view'),oldTop=v.scrollTop;
 if(fatalError){$('head').innerHTML='';$('nav').innerHTML='';$('fixed').innerHTML='';v.innerHTML=card(title('无法打开档案')+hint(fatalError));return}
 header();nav();v.classList.toggle('edge',['home','cover','intro','name'].includes(page));v.innerHTML=renderers[page]();
 $('fixed').innerHTML=page==='draft'||page==='edit'?act('保存档案','saveRec','primary wide'):page==='taskEdit'?act('保存任务','saveTask','primary wide'):page==='profileEdit'?act('保存资料','saveProfile','primary wide'):page==='chat'?'<form class="composer" id="chatForm">'+input('chatInput','','和星璃说说话…','text','maxlength="2000" '+(pendingAi?'disabled':''))+'<button aria-label="发送" type="submit" '+(pendingAi?'disabled':'')+'>↑</button></form>':'';
 $('phone').style.setProperty('--bg',s.paper==='青瓷'?'#eaf0dc':s.paper==='桃粉'?'#f8e3de':'#faf0dd');
 if(page==='detail'){let el=v.querySelector('.record-detail>p');if(el)el.style.fontSize=parseInt(s.font)+'px';}
 if(page==='chat')v.scrollTop=v.scrollHeight;else v.scrollTop=preserveScroll?oldTop:0;
}
function readDraft(){const d=currentDraft();return {title:$('diaryTitle')?.value||'',body:$('diaryBody')?.value||'',mood:$('mood')?.value||'平静',weather:$('weather')?.value||'晴天',tags:$('tags')?.value||'',date:$('date')?.value||day(),time:$('time')?.value||timeNow(),photos:(d.photos||[]).slice(),favorite:!!d.favorite}}
function finishGo(key){if(page!==key)history.push(page);page=key;editBuffer=null;render(false)}
function changeMonth(delta){let d=new Date(s.month+'-01T12:00:00');d.setMonth(d.getMonth()+delta);s.month=day(d).slice(0,7);render()}
function memoryEditor(i,initial=''){s.memoryEdit=i;modal('<h2>'+(i>=0?'修改记忆':'添加记忆')+'</h2>'+field('记忆内容',input('memoryText',i>=0?s.memories[i]:initial,'最多 120 字','text','maxlength="120"'))+act('确认保存','saveMemory','primary wide'))}
function closeModal(){if($('modal').open)$('modal').close()}
function offlineReply(v){
 if(/开心|高兴|快乐|成功|顺利/.test(v))return '真好呀！这种小小的开心，也值得夹进档案簿。';
 if(/累|难过|不开心|压力|烦|焦虑/.test(v))return '辛苦啦。不必马上解决所有事情，先喝口水、歇一会儿吧。';
 if(/晚安|睡/.test(v))return '晚安。今天的你已经足够努力了，明天见。';
 if(/故事/.test(v))return '猫咪把窗边的阳光收成了一封信，约好等到明年春天再拆开。';
 if(/摸|拍|花/.test(v))return '唔……谢谢你。我也会把这份心意收好。';
 return '嗯，我在。愿意的话，把今天的一件小事记下来吧。';
}
function trimChat(){if(s.chat.length>100)s.chat=s.chat.slice(-100)}
function aiStart(kind,messages){
 if(!native||!ai.enabled){toast('请先启用真实 AI 服务');return}
 if(pendingAi){toast('请等待上一条回复');return}
 const id=String(newId());pendingAi={id,kind,recordId:s.selected};render();
 native.requestAi(id,kind,JSON.stringify(messages));
}
function submitChat(){
 const v=$('chatInput')?.value.trim();if(!v||pendingAi)return;
 if(v.length>2000){toast('消息最多 2000 字');return}
 if(ai.enabled){
  if(!window.confirm('确认把本条消息、最近 6 轮对话和你确认过的记忆发送给已配置的 AI 服务？可能产生费用。'))return;
  if(!change(()=>{s.chat.push({role:'user',text:v});trimChat();}))return;
  const memory=s.memories.map(x=>'• '+x).join('\n');
  const messages=[{role:'system',content:'你是时光档案馆的星璃，温柔、尊重用户，不声称能查看未提供的数据。以下仅是用户确认的记忆：\n'+memory},...s.chat.slice(-12).map(m=>({role:m.role,content:m.text}))];
  aiStart('chat',messages);
 }else{change(()=>{s.chat.push({role:'user',text:v},{role:'assistant',text:offlineReply(v),tea:/累|难过/.test(v)});s.bond=Math.min(600,s.bond+1);trimChat()});render()}
}
window.receiveNativeAi=(id,reply,error)=>{
 if(!pendingAi||pendingAi.id!==id)return;const req=pendingAi;pendingAi=null;
 if(error){toast(error);render();return}
 if(req.kind==='chat'){if(change(()=>{s.chat.push({role:'assistant',text:reply});s.bond=Math.min(600,s.bond+1);trimChat()}))toast('星璃回信了')}
 else if(req.kind==='letter'){if(page==='aiLetter'&&s.selected===req.recordId)aiLetterReply=reply;}
 else toast('连接成功，AI 已返回回复');
 render();
};
window.receiveNativePhoto=(token,photo,error)=>{
 if(token!==photoToken){return}photoToken='';
 if(error){toast(error);return}if(!photo||!['draft','edit'].includes(page))return;
 if(!/^data:image\/jpeg;base64,[A-Za-z0-9+/=]+$/.test(photo)){toast('图片格式无效');return}
 const d=readDraft();if(d.photos.length>=4){toast('最多四张图片');return}d.photos.push(photo);
 if(page==='edit')editBuffer=d;else if(!change(()=>{s.draft=d}))return;
 render();
};
window.receiveExportResult=msg=>toast(msg);
function refreshTimer(){
 if(s.running){let remaining=Math.max(0,Math.ceil((s.endAt-Date.now())/1000));s.timer=remaining;
 if(remaining===0){change(()=>{s.running=false;s.endAt=0;if(s.focusTaskId){const i=s.tasks.findIndex(t=>t.id===s.focusTaskId);if(i>=0&&!s.tasks[i].done)completeTask(i,true)}s.focusTaskId=0});if(page==='focus')render();toast('专注时间结束')}
 const c=$('clock');if(c)c.textContent=String(Math.floor(s.timer/60)).padStart(2,'0')+':'+String(s.timer%60).padStart(2,'0');}
}
function startTimer(){if(timerId)clearInterval(timerId);timerId=setInterval(refreshTimer,1000)}
function completeTask(i,done){const t=s.tasks[i];if(!t)return;t.done=done;if(t.done&&t.awardedOn!==day()){t.awardedOn=day();const n=Math.min(10,65-s.taskXp);s.taskXp+=Math.max(0,n);s.xp+=Math.max(0,n);s.bond=Math.min(600,s.bond+2);if(s.tasks.length&&s.tasks.every(t=>t.done)&&s.allDoneOn!==day()){s.xp+=15;s.allDoneOn=day()}}}
function validName(v){return v.trim().slice(0,18)}
function sortedRecords(){s.records.sort((a,b)=>b.date.localeCompare(a.date)||(b.time||'').localeCompare(a.time||'')||b.id-a.id)}
let purgeIndex=-1;
function handle(key,el){if(fatalError)return;const i=Number(el.dataset.id),v=el.dataset.val;
 if(rollDay())persist();
 switch(key){
 case 'back':back();break;
 case 'saveName':case 'saveProfile':{
  const name=validName($('nameInput').value),keeper=validName($('keeper').value)||'星璃';
  if(!name){toast('先为自己起一个昵称');break}
  if(change(()=>{s.name=name;s.keeper=keeper;rollDay()})){if(key==='saveName'){history=[];page='home';render(false)}else{finishGo('profile');toast('资料已保存')}}break
 }
 case 'poke':if(change(()=>{s.sessionPokes++;s.pokeTotal++;s.showPoke=true;s.bond=Math.min(600,s.bond+1)})){
   const spot=$('pokeFace');if(spot)spot.innerHTML=pokeFace();toast(s.pokeTotal===50?'成就解锁 · 不许再戳了':s.sessionPokes%5===0?'「再戳就要收手续费了！」':'「找我干嘛？」');}break;
 case 'offline':if(change(()=>{s.bond=Math.min(600,s.bond+1)})){toast(offlineReply(v||'嗯'));if(page==='companion')render()}break;
 case 'taskToggle':if(s.tasks[i]&&change(()=>completeTask(i,!s.tasks[i].done)))render();break;
 case 'taskEdit':if(s.tasks[i]){s.taskEdit=i;go('taskEdit')}break;
 case 'newTask':s.taskEdit=-1;go('taskEdit');break;
 case 'recommend':if(s.tasks.length>=100){toast('最多 100 个任务');break}if(change(()=>s.tasks.push({id:newId(),name:v,done:false,repeat:false,icon:'books'})))render();break;
 case 'saveTask':{const n=$('taskName').value.trim().slice(0,36);if(!n){toast('先写任务名称');break}if(s.taskEdit<0&&s.tasks.length>=100){toast('最多 100 个任务');break}
  if(change(()=>{const old=s.tasks[s.taskEdit]||{};const t={...old,id:old.id||newId(),name:n,repeat:$('repeat').checked,done:!!old.done,icon:old.icon||'books'};if(s.taskEdit<0)s.tasks.push(t);else s.tasks[s.taskEdit]=t;}))finishGo('tasks');break}
 case 'deleteTaskAsk':confirmAct('删除任务？','删除这项任务，不撤销已经获得的经验。','deleteTask');break;
 case 'deleteTask':if(change(()=>s.tasks.splice(s.taskEdit,1))){closeModal();finishGo('tasks')}break;
 case 'template':if($('diaryBody').value&&!window.confirm('替换当前正文为模板？'))break;$('diaryBody').value=({学习:'今天学到：\n\n遇到的问题：\n\n下一步：',复盘:'今天完成了什么：\n\n下次可以改进：',感恩:'今天想感谢：\n',灵感:'灵感从这里开始：\n'}[v]);toast('已填入模板');break;
 case 'customMood':{const m=$('customMood').value.trim().slice(0,10);if(m){const sel=$('mood');sel.add(new Option(m,m));sel.value=m}break}
 case 'saveDraft':if(change(()=>s.draft=readDraft()))toast('草稿已加密暂存');break;
 case 'addPhoto':if(currentDraft().photos.length>=4){toast('最多四张图片');break}
  if(!native){toast('需要在 Android 应用中使用系统相册');break}
  if(!photoToken){photoToken=String(newId());native.choosePhoto(photoToken)}break;
 case 'removePhoto':{const d=readDraft();d.photos.splice(i,1);if(page==='edit')editBuffer=d;else if(!change(()=>s.draft=d))break;render();break}
 case 'saveRec':{
  const d=readDraft();
  if(!d.title.trim()||!d.body.trim()){toast('请填写标题和正文');break}
  if(d.title.length>48||d.body.length>20000||d.tags.length>200||!/^\d{4}-\d\d-\d\d$/.test(d.date)){toast('标题最多 48 字、正文最多 20000 字、标签最多 200 字');break}
  if(page!=='edit'&&s.records.length>=500){toast('最多 500 篇档案');break}
  let edit=page==='edit';
  if(change(()=>{if(edit){const r=rec();Object.assign(r,d)}else{const id=newId();s.records.unshift({...d,id});s.selected=id;s.draft=null;s.createdCount++;s.xp+=20;s.bond=Math.min(600,s.bond+5);receiptXp=20;}sortedRecords()})){
   finishGo(edit?'detail':'receipt');toast('档案已保存');
  }break
 }
 case 'openRec':if(s.records.some(r=>r.id===i)){s.selected=i;s.photo=0;go('detail')}break;
 case 'favorite':if(change(()=>rec().favorite=!rec().favorite))render();break;
 case 'exportText':{if(!native){toast('需要 Android 系统文件选择器');break}const r=rec();native.exportMarkdown(r.title,'# '+r.title+'\n\n'+r.date+' '+(r.time||'')+' · '+r.mood+' · '+r.weather+'\n\n'+r.body+'\n');break}
 case 'deleteRecAsk':confirmAct('移入回收站？','档案在回收站保留 30 天，可恢复。','deleteRec');break;
 case 'deleteRec':if(change(()=>{s.trash.push({...rec(),deletedAt:Date.now()});s.records=s.records.filter(r=>r.id!==s.selected)})){closeModal();finishGo('records')}break;
 case 'prevMonth':changeMonth(-1);break;case 'nextMonth':changeMonth(1);break;
 case 'calendarDate':s.filterDate=v;s.filter='';s.filterMood='全部';go('search');break;
 case 'applySearch':s.filter=$('searchText').value;s.filterDate=$('filterDate').value;s.filterMood=$('filterMood').value;render();break;
 case 'resetSearch':s.filter='';s.filterDate='';s.filterMood='全部';render();break;
 case 'photoPrev':if(rec().photos.length){s.photo=(s.photo+rec().photos.length-1)%rec().photos.length;render()}break;
 case 'photoNext':if(rec().photos.length){s.photo=(s.photo+1)%rec().photos.length;render()}break;
 case 'zoom':if(rec().photos.length)modal(img(rec().photos[s.photo%rec().photos.length],'','放大图片'));break;
 case 'badge':s.badge=i;go('badge');break;
 case 'outfit':if(i>=0&&i<outfits.length&&change(()=>s.outfit=i))render();break;
 case 'season':if(seasonMeta[v]&&change(()=>s.season=v))updateWardrobeScene();break;
 case 'period':if(v==='auto'||['morning','noon','dusk','night'].includes(v)){if(change(()=>{s.periodOverride=v!=='auto';s.period=s.periodOverride?v:actualPeriod()}))updateWardrobeScene()}break;
 case 'letterTomorrow':$('letterDate').value=addDays(1);break;
 case 'letterMonth':$('letterDate').value=addDays(30);break;
 case 'sealLetter':{const l=$('letterText').value.trim(),d=$('letterDate').value;if(!l||l.length>20000||!d||d<day()){toast('请填写信件和有效日期');break}if(change(()=>s.letters.push({date:d,text:l,opened:false}))){render();toast('信件已寄存')}break}
 case 'openLetter':if(s.letters[i]&&s.letters[i].date<=day()&&change(()=>{s.letterIndex=i;s.letters[i].opened=true}))go('letter');break;
 case 'timerToggle':if(change(()=>{s.running=!s.running;if(s.running){if(!s.timer)s.timer=1500;s.endAt=Date.now()+s.timer*1000}else s.endAt=0})){if(s.running)startTimer();render()}break;
 case 'break':if(change(()=>{s.timer=300;s.running=false;s.endAt=0;s.focusTaskId=0}))render();break;
 case 'applyTimer':if(change(()=>{s.timer=Math.round(Math.min(120,Math.max(1,Number($('customMinutes').value)||25))*60);s.running=false;s.endAt=0}))render();break;
 case 'discardDraftAsk':confirmAct('丢弃草稿？','未保存草稿无法恢复。','discardDraft');break;
 case 'discardDraft':if(change(()=>s.draft=null)){closeModal();render()}break;
 case 'restore':if(s.trash[i]&&s.records.length<500&&change(()=>{let r=s.trash.splice(i,1)[0];delete r.deletedAt;s.records.unshift(r);sortedRecords()})){render();toast('档案已恢复')}break;
 case 'purgeAsk':purgeIndex=i;confirmAct('永久删除档案？','删除后无法恢复（已有备份中仍可能保留）。','purge');break;
 case 'purge':if(purgeIndex>=0&&change(()=>s.trash.splice(purgeIndex,1))){purgeIndex=-1;closeModal();render()}break;
 case 'backup':{
  if(!native){toast('需要 Android 加密存储');break}
  if(change(()=>s.backup=true)){const r=JSON.parse(native.createBackup());if(!r.ok){change(()=>s.backup=false);toast(r.error)}else toast('本机加密备份已创建');render()}break
 }
 case 'restoreBackupAsk':confirmAct('恢复备份？','当前档案、任务、聊天与记忆将由本机快照覆盖；AI 接口密钥不受影响。','restoreBackup');break;
 case 'restoreBackup':if(native){const r=JSON.parse(native.restoreBackup());if(r.ok){s={...seed(),...JSON.parse(r.value)};closeModal();render();toast('已恢复本机备份')}else toast(r.error)}break;
 case 'font':if(change(()=>s.font=v))render();break;
 case 'paper':if(change(()=>s.paper=v))render();break;
 case 'rememberChat':if(s.chat[i])memoryEditor(-1,s.chat[i].text.slice(0,120));break;
 case 'editMemory':if(s.memories[i]!==undefined)memoryEditor(i);break;
 case 'newMemory':memoryEditor(-1);break;
 case 'saveMemory':{let m=$('memoryText').value.trim().slice(0,120);if(!m){toast('先写一条记忆');break}if(s.memoryEdit<0&&s.memories.length>=20){toast('最多 20 条');break}if(change(()=>{if(s.memoryEdit>=0)s.memories[s.memoryEdit]=m;else s.memories.push(m)})){closeModal();go('memory')}break}
 case 'removeMemory':if(window.confirm('忘记这条记忆？不会删除旧聊天。')&&change(()=>s.memories.splice(i,1)))render();break;
 case 'apiEnable':{
  if(!native){toast('安卓原生服务才可启用');break}
  const endpoint=$('endpoint').value.trim(),model=$('model').value.trim(),secret=$('apiKey').value;
  if(!endpoint.startsWith('https://')||!model||!secret){toast('请填写完整 HTTPS 地址、模型和密钥');break}
  if(!window.confirm('启用 AI 后，只有主动发送或测试才连接你设置的接口；使用服务可能产生费用，服务商可能保存文字。是否启用？'))break;
  const r=JSON.parse(native.configureAi(endpoint,model,secret));if(!r.ok){toast(r.error);break}getAiConfig();render();toast('AI 已启用，密钥保存在本机');break
 }
 case 'apiTest':if(ai.enabled&&window.confirm('确认发送测试文字到当前 AI 服务？可能产生费用。'))aiStart('test',[{role:'user',content:'只回复 OK。'}]);break;
 case 'apiOff':if(native&&window.confirm('关闭 AI 并删除已保存密钥？本机聊天与记忆会保留。')){const r=JSON.parse(native.disableAi());if(r.ok){pendingAi=null;getAiConfig();render();toast('密钥已移除')}else toast(r.error)}break;
 case 'clearChatAsk':confirmAct('清空聊天？','清空本机聊天记录。已发送给服务商的数据无法撤回；确认记忆仍会保留。','clearChat');break;
 case 'clearChat':if(!pendingAi&&change(()=>s.chat=[])){closeModal();render()}else toast('请先等待当前回复');break;
 case 'reply':{if(!ai.enabled||pendingAi)break;const r=rec();if(!r.body){toast('请选择一篇日记');break}aiStart('letter',[{role:'system',content:'你是温柔的档案管理员星璃。仅根据本篇日记的实际文字写一段回应，不假设知道未提供的信息。'},{role:'user',content:r.title+'\n\n'+r.body}]);break}
 }}
document.addEventListener('click',e=>{const el=e.target.closest('button,[data-act]');if(!el||el.disabled)return;if(el.dataset.go){e.preventDefault();go(el.dataset.go)}else if(el.dataset.act){e.preventDefault();handle(el.dataset.act,el)}});
document.addEventListener('submit',e=>{if(e.target.id==='chatForm'){e.preventDefault();submitChat()}});
document.addEventListener('change',e=>{if(e.target.name==='focusTask')change(()=>s.focusTaskId=Number(e.target.value))});
window.nativeBack=()=>{if($('modal').open){closeModal();return true}if(page==='home'||page==='cover'||fatalError)return false;back();return true};
window.onNativeResume=()=>{if(fatalError)return;const changed=rollDay();if(changed)persist();refreshTimer();if(changed&&['home','tasks','collection','profile','wardrobe'].includes(page))render()};
if(!fatalError){getAiConfig();if(rollDay())persist();if(s.running){refreshTimer();startTimer()}}
render();
