/* 星璃 1.1: local companion state, pure helpers, no network calls. */
(function(root){
'use strict';
const TYPES=['偏好','经历','约定','相处方式','事实'];
const MOODS=['平静','开心','害羞','傲娇','担心','困倦'];
const clean=(v,n=120)=>typeof v==='string'?v.replace(/[\u0000-\u001f\u007f]/g,' ').trim().slice(0,n):'';
const norm=v=>clean(v,2000).toLowerCase().replace(/[\s，,。.!！?？、；;：:「」『』]/g,'');
function digest(v){let h=2166136261;for(const ch of norm(v)){h^=ch.codePointAt(0);h=Math.imul(h,16777619)}return (h>>>0).toString(16).padStart(8,'0')}
const validId=v=>typeof v==='string'&&/^[a-zA-Z0-9_-]{1,50}$/.test(v);
const id=()=>Date.now().toString(36)+'-'+Math.random().toString(36).slice(2,12);
const time=v=>Number.isFinite(v)&&v>=0&&v<=Date.now()+86400000?v:0;
function dateKey(t=Date.now()){const d=new Date(t);return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0')}
function blank(){return {version:1,auto:false,greet:true,meta:[],candidates:[],blocked:[],blockedSources:[],hidden:[],hiddenSources:[],days:[],turns:0,mood:'平静',moodAt:0,lastVisit:'',lastTopic:'',lastTopicAt:0,notify:false,reminderAt:0,reminderId:''}}
function validMeta(m,text){return {id:validId(m?.id)?m.id:id(),text,kind:TYPES.includes(m?.kind)?m.kind:(candidateFrom(text)?.kind||(/^(?:我)?(?:喜欢|爱看|爱读|爱听|不喜欢)/.test(text)?'偏好':'事实')),source:clean(m?.source,60)||'已有确认记忆',sourceId:validId(m?.sourceId)?m.sourceId:'',created:time(m?.created),updated:time(m?.updated),confidence:m?.confidence===1?1:0.9}}
function ensure(s){const old=s.xingli&&typeof s.xingli==='object'&&!Array.isArray(s.xingli)?s.xingli:{};
  const c={...blank(),...old};
  c.auto=c.auto===true;c.greet=c.greet!==false;c.notify=c.notify===true;c.reminderAt=Number.isFinite(c.reminderAt)&&c.reminderAt>=0&&c.reminderAt<=Date.now()+48*3600000?c.reminderAt:0;c.reminderId=validId(c.reminderId)?c.reminderId:'';
  c.blocked=Array.isArray(c.blocked)?[...new Set(c.blocked.filter(x=>typeof x==='string'&&/^[a-f0-9]{8}$/.test(x)))].slice(-1000):[];
  c.blockedSources=Array.isArray(c.blockedSources)?[...new Set(c.blockedSources.filter(validId))].slice(-1000):[];c.hidden=Array.isArray(c.hidden)?[...new Set(c.hidden.filter(x=>typeof x==="string"&&/^[a-f0-9]{8}$/.test(x)))].slice(-1000):[];c.hiddenSources=Array.isArray(c.hiddenSources)?[...new Set(c.hiddenSources.filter(validId))].slice(-1000):[];
  if(!Array.isArray(s.memories))s.memories=[];
  // Preserve old values and matching provenance; never remap by array index alone.
  const metas=Array.isArray(c.meta)?c.meta:[];const taken=new Set();
  c.meta=s.memories.map(text=>{let m=metas.find(x=>x&&x.text===text&&!taken.has(x.id));if(m)taken.add(m.id);return validMeta(m,text)});
  c.candidates=Array.isArray(c.candidates)?c.candidates.filter(x=>x&&validId(x.id)&&typeof x.text==='string'&&clean(x.text)&&!c.blocked.includes(digest(x.text))).slice(-60).map(x=>({...validMeta(x,clean(x.text)),replaceId:validId(x.replaceId)?x.replaceId:''})):[];
  c.days=Array.isArray(c.days)?[...new Set(c.days.filter(x=>typeof x==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(x)))].slice(-60):[];
  if(!old.version)c.turns=Array.isArray(s.chat)?s.chat.filter(x=>x.role==="assistant").length:0;
  c.turns=Math.max(0,Math.min(100000,Number.isFinite(c.turns)?Math.floor(c.turns):0));
  c.mood=MOODS.includes(c.mood)?c.mood:'平静';c.moodAt=time(c.moodAt);c.lastTopicAt=time(c.lastTopicAt);
  c.lastTopic=clean(c.lastTopic);c.lastVisit=clean(c.lastVisit,10);
  s.xingli=c;return c
}
function currentMood(s,t=Date.now()){const c=ensure(s);if(c.mood!=='平静'&&t-c.moodAt<30*60000)return c.mood;const hour=new Date(t).getHours();return hour>=23||hour<5?'困倦':'平静'}
function stage(s){const c=ensure(s);return c.days.length>=2&&c.turns>=8?'熟悉':c.turns>=4?'渐渐熟悉':'初识'}
function emotion(v,negative=false){const t=clean(v,2000);if(/(?:不是|没有|并非|并不是|也不是)不(?:开心|高兴|快乐|顺利)/.test(t))return '平静';if(negative)return '担心';if(/(可爱|漂亮|喜欢你|好萌|夸夸|摸摸头|送朵花|贴贴)/.test(t)&&!/(不可爱|不喜欢|不漂亮|别|讨厌)/.test(t))return '害羞';if(/(戳戳|戳你|再戳)/.test(t))return '傲娇';if(/(开心|高兴|成功|太棒|好耶|真不错)/.test(t)&&!/(不|没|不是).{0,5}(开心|高兴|成功)/.test(t))return '开心';if(/晚安|睡觉|睡了/.test(t))return '困倦';return '平静'}
function candidateFrom(v){const t=clean(v,2000);if(t.length>120||t.length<5||/[?？]/.test(t)||/密码|密钥|身份证|银行卡|手机号|住址|病历|诊断|账户|token|api.key|隐私|私密|性行为|政治|宗教|收入|工资|\d{7,}/i.test(t))return null;
  let kind='';if(/^我(?:很|最|一直|比较|现在更|现在|以前)?(?:喜欢|爱看|爱听|爱玩|讨厌|不喜欢|不再喜欢)/.test(t))kind='偏好';
  else if(/^我(?:习惯|希望你|更希望你)|^以后(?:请|别|不要|叫我)/.test(t))kind='相处方式';
  else if(/^下次(?:我们|一起|继续|再)|^我们(?:约好|说好了)/.test(t))kind='约定';
  else if(/^今天(?:完成了|看完了|通过了|第一次)/.test(t))kind='经历';
  else return null;
  if(/只是开玩笑|比如|假如|如果|举个例子|测试一下|不是真的|别记|不要记/.test(t))return null;
  return {kind,text:t}
}
function addCandidate(s,msg){const c=ensure(s);if(!c.auto||!msg||msg.role!=='user')return null;const x=candidateFrom(msg.text);if(!x||c.blocked.includes(digest(x.text))||c.blockedSources.includes(msg.id)||s.memories.some(v=>norm(v)===norm(x.text))||c.candidates.some(v=>norm(v.text)===norm(x.text)))return null;
  if(c.candidates.length>=60)return null;
  // Explicit correction only when the changed statement contains the old exact subject.
  let replaceId='';const subject=x.text.match(/^我(?:现在|以前)?(?:不再喜欢|不喜欢|讨厌)(.+?)[。！!]*$/)?.[1];if(subject){const matches=c.meta.filter(m=>m.kind==='偏好'&&norm(m.text).match(/^我(?:很|最|一直|比较|现在)?(?:喜欢|爱看|爱听|爱玩)/)&&norm(m.text).endsWith(norm(subject)));if(matches.length===1)replaceId=matches[0].id}
  const meta=validMeta({kind:x.kind,source:'星璃聊天 · '+dateKey(),sourceId:msg.id,created:Date.now()},x.text);
  const candidate={...meta,replaceId};c.candidates.push(candidate);return candidate
}
function block(c,text,sourceId,forget=true){const hash=digest(text);if(!c.blocked.includes(hash))c.blocked.push(hash);if(validId(sourceId)&&!c.blockedSources.includes(sourceId))c.blockedSources.push(sourceId);c.blocked=c.blocked.slice(-1000);c.blockedSources=c.blockedSources.slice(-1000);if(forget){if(!c.hidden.includes(hash))c.hidden.push(hash);if(validId(sourceId)&&!c.hiddenSources.includes(sourceId))c.hiddenSources.push(sourceId);c.hidden=c.hidden.slice(-1000);c.hiddenSources=c.hiddenSources.slice(-1000)}if(norm(c.lastTopic)===norm(text)){c.lastTopic='';c.lastTopicAt=0}}
function setMemory(s,index,text,info={}){const c=ensure(s);text=clean(text);if(!text)return false;if(index>=s.memories.length||index<-1)return false;
  if(index<0&&s.memories.length>=80)return false;
  if(s.memories.some((m,i)=>i!==index&&norm(m)===norm(text)))return false;
  if(index>=0){const m=c.meta[index];if(norm(m.text)!==norm(text))block(c,m.text,m.sourceId);s.memories[index]=text;c.meta[index]=validMeta({...m,...info,updated:Date.now()},text)}else{s.memories.push(text);c.meta.push(validMeta({kind:info.kind||'事实',source:info.source||'手动确认',sourceId:info.sourceId||'',created:Date.now(),...info},text))}
  // User explicitly restores this memory: only clear the matching value's tombstone.
  c.blocked=c.blocked.filter(x=>x!==digest(text));c.candidates=c.candidates.filter(x=>norm(x.text)!==norm(text));return true
}
function planReminder(s,m){const c=ensure(s);if(!c.notify||!m||m.kind!=='约定')return false;const d=new Date();d.setDate(d.getDate()+1);d.setHours(10,0,0,0);c.reminderAt=d.getTime();c.reminderId=m.id;return true}
function removeMemory(s,i){const c=ensure(s);if(i<0||i>=s.memories.length)return false;const m=c.meta[i];block(c,m.text,m.sourceId);if(c.reminderId===m.id){c.reminderAt=0;c.reminderId=''}c.candidates=c.candidates.filter(x=>norm(x.text)!==norm(m.text));s.memories.splice(i,1);c.meta.splice(i,1);return true}
function approve(s,i){const c=ensure(s),x=c.candidates[i];if(!x)return false;const at=x.replaceId?c.meta.findIndex(m=>m.id===x.replaceId):-1;const ok=setMemory(s,at,x.text,x);if(ok&&x.kind==='约定')planReminder(s,ensure(s).meta.find(m=>norm(m.text)===norm(x.text)));return ok}
function dismiss(s,i){const c=ensure(s),x=c.candidates[i];if(!x)return false;block(c,x.text,x.sourceId,false);c.candidates.splice(i,1);return true}
function tokens(v){const t=norm(v).replace(/^(还记得|你记得|记不记得|记得|我之前说过|你知道|我的)/,'');const set=new Set(t.match(/[a-z0-9]{2,}/g)||[]);for(let i=0;i<t.length-1;i++){const g=t.slice(i,i+2);if(/[\u3400-\u9fff]{2}/.test(g)&&!['我的','什么','记得','喜欢','之前','上次','你还','还记','的是','知道'].includes(g))set.add(g)}return set}
function recall(s,query,limit=5){const c=ensure(s),q=tokens(query),explicit=/还记得|记不记得|你记得|我以前|我之前|上次|以前聊|记忆|我的偏好|喜欢什么/.test(query);
  const items=c.meta.map((m,i)=>{const ts=tokens(m.text),overlap=[...q].filter(k=>ts.has(k)).length;let score=overlap; if(norm(query).includes(norm(m.text))&&norm(m.text).length>=5)score+=10;if(/喜欢什么|偏好/.test(query)&&m.kind==='偏好')score+=5;if(/约定|下次/.test(query)&&m.kind==='约定')score+=5;if(explicit&&m.kind==='经历')score+=0.5;return {m,i,score}}).filter(x=>x.score>=1);
  items.sort((a,b)=>b.score-a.score||b.m.updated-a.m.updated||b.m.created-a.m.created||b.i-a.i);return items.slice(0,limit).map(x=>({text:clean(x.m.text),kind:x.m.kind,source:x.m.source}))
}
function recordUser(s,text,negative=false){const c=ensure(s),msg={id:id(),role:'user',text,at:Date.now()};s.chat.push(msg);addCandidate(s,msg);return msg}
function complete(s,msg,text,negative=false){const c=ensure(s),m=emotion(msg?.text||'',negative);const now=Date.now();c.turns++;const date=dateKey(now);if(!c.days.includes(date))c.days=[...c.days,date].slice(-60);if(m!=='平静'){c.mood=m;c.moodAt=now}
  const chosen=candidateFrom(msg?.text||'');if(c.greet&&chosen&&chosen.kind==='约定'&&!c.blocked.includes(digest(chosen.text))){c.lastTopic=chosen.text;c.lastTopicAt=now}
  return {id:id(),role:'assistant',text:String(text||'').slice(0,16000),at:now,emotion:m,tea:negative}
}
function eligibleRecent(s){const c=ensure(s);const newest=s.chat.length-1;const hidden=m=>c.hiddenSources.includes(m?.id)||c.hidden.includes(digest(m?.text));return s.chat.filter((m,i)=>i===newest||(!hidden(m)&&!(m.role==='assistant'&&s.chat[i-1]?.role==='user'&&hidden(s.chat[i-1])))).slice(-12)}
function greeting(s,now=Date.now()){const c=ensure(s);if(!c.greet)return '';const t=dateKey(now);if(c.lastTopic&&c.lastTopicAt&&now-c.lastTopicAt<7*86400000&&dateKey(c.lastTopicAt)!==t)return '上次那件约好的事，还想接着聊吗？';return ''}
const api={ensure,blank,clean,norm,digest,dateKey,currentMood,stage,emotion,candidateFrom,addCandidate,setMemory,removeMemory,approve,dismiss,recall,recordUser,complete,eligibleRecent,greeting,planReminder,MOODS,TYPES};if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.Xingli=Object.freeze(api)
})(typeof globalThis!=='undefined'?globalThis:this);
