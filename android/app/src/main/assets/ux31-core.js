/* UX 3.1: local, deterministic archive helpers. Never call a model or persist by themselves. */
(function(root){
'use strict';
const LIMIT=Object.freeze({title:48,body:20000,tags:200,task:36,chat:2000,memory:120,letter:20000,name:18,mood:10,endpoint:2048,model:150,key:1024,password:128});
const validId=v=>typeof v==='string'&&/^[a-zA-Z0-9_-]{1,60}$/.test(v);
function normalize(s){
 const used=new Set();
 for(let i=0;i<s.chat.length;i++){
  const m=s.chat[i];if(!m||typeof m!=='object')continue;
  if(!validId(m.id)||used.has(m.id)){let id='ux31-'+i;while(used.has(id)||s.chat.some(x=>x?.id===id))id+='x';m.id=id;}used.add(m.id);
 }
 s.archivedChatIds=Array.isArray(s.archivedChatIds)?[...new Set(s.archivedChatIds.filter(validId))].filter(id=>used.has(id)).slice(-600):[];
 if(s.chatDraft&&(!Array.isArray(s.chatDraft.sourceIds)||typeof s.chatDraft.body!=='string'))s.chatDraft=null;
 return s;
}
function titleFor(body){const first=String(body||'').trim().split(/[\r\n。！？!?]/)[0].trim();return first.slice(0,LIMIT.title)||'今日一句话'}
function excluded(m,s,digest){
 if(!m||m.role!=='user'||!validId(m.id)||typeof m.text!=='string'||s.archivedChatIds.includes(m.id))return true;
 if(m.kind==='shared_diary'||m.kind==='diary_share'||m.kind==='letter'||m.sharedDiary===true||m.sourceType==='diary'||m.recordId!=null)return true;
 if(s.xingli?.hiddenSources?.includes(m.id)||digest&&s.xingli?.hidden?.includes(digest(m.text)))return true;
 const text=m.text.trim();
 return !text||/^(你好|哈喽|嗨|在吗|hello|hi|嗯|好|行|行吧|谢谢)[！。!？? ]*$/i.test(text)||/^(给你看这一篇|我分享了这篇日记)[：:]/.test(text)||/不要记录|别记录|不想记录|只想聊|只想吐槽|不想活|自杀|伤害自己/.test(text);
}
function proposal(s,digest,limit=LIMIT.body){
 normalize(s);
 // Treat a user's explicit no-archive request as a boundary. Later explicit
 // draft actions do not quietly resurrect earlier messages.
 const boundary=s.chat.findLastIndex?s.chat.findLastIndex(m=>m?.role==='user'&&/不要记录|别记录|不想记录|只想聊|只想吐槽/.test(m.text)):s.chat.reduce((last,m,i)=>m?.role==='user'&&/不要记录|别记录|不想记录|只想聊|只想吐槽/.test(m.text)?i:last,-1);
 const candidates=s.chat.slice(boundary+1).filter(m=>!excluded(m,s,digest)).slice(-6);
 const picked=[];let size=0;
 for(const m of candidates.slice().reverse()){const text=m.text.trim();let next=size+(picked.length?1:0)+text.length;if(next>limit)break;picked.unshift(m);size=next;}
 if(!picked.length)return null;
 const body=picked.map(m=>m.text.trim()).join('\n');return {title:titleFor(body),body,sourceIds:picked.map(m=>m.id),partial:picked.length<candidates.length};
}
function markArchived(s,sourceIds){normalize(s);const current=new Set(s.chat.map(m=>m.id));s.archivedChatIds=[...new Set([...s.archivedChatIds,...(sourceIds||[]).filter(id=>validId(id)&&current.has(id))])].slice(-600)}
function canOffer(s,digest){const last=s.chat.slice().reverse().find(m=>m.role==='user');return !!last&&last.text.trim().length>=10&&!excluded(last,s,digest)}
const api={LIMIT,normalize,titleFor,proposal,markArchived,canOffer};if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.UX31=Object.freeze(api)
})(typeof globalThis!=='undefined'?globalThis:this);
