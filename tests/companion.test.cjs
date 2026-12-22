const test = require('node:test')
const a = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const dir = fs.mkdtempSync(path.join(os.tmpdir(),'xingli-'))
fs.copyFileSync(path.join(__dirname,'../entry/src/main/ets/model/Companion.ets'),path.join(dir,'Companion.ts'))
const c = require(path.join(dir,'Companion.ts'))
test.after(()=>fs.rmSync(dir,{recursive:true,force:true}))
const chat = c.initialChat()
chat.key = 'never-include-secret'
chat.memories = ['favorite-color']
chat.turns = Array.from({length:20},(_,i)=>({role:i%2?'assistant':'user',content:'turn-'+i}))
test('默认关闭，仅允许完整 HTTPS 地址',()=>{
  a.equal(chat.enabled,false)
  a.equal(c.validEndpoint(chat.endpoint),true)
  a.equal(c.validEndpoint('https://example.org:8443/v1/chat/completions'),true)
  for(const url of ['http://example.org/chat/completions','https://example.org/','https://example.org@evil.org/chat/completions']) a.equal(c.validEndpoint(url),false)
})
test('自由聊天仅使用六轮上下文及主动记忆',()=>{
  const raw=c.requestBody(chat,'chat','hello')
  a.ok(!raw.includes(chat.key))
  const m=JSON.parse(raw).messages
  a.ok(m[1].content.includes('favorite-color'))
  a.deepEqual(m.slice(2,-1),chat.turns.slice(-12))
  a.equal(m.at(-1).content,'hello')
})
test('回信与测试均排除历史、记忆和密钥',()=>{
  for(const mode of ['diary','test']){
    const raw=c.requestBody(chat,mode,'journal-body')
    for(const value of [chat.key,'favorite-color','turn-']) a.ok(!raw.includes(value))
    a.equal(raw.includes('journal-body'),mode==='diary')
  }
  a.throws(()=>c.requestBody(chat,'unknown',''))
})
test('空回复、损坏响应拒绝，正常回复可读',()=>{
  for(const raw of ['{}','invalid','{"choices":[{"message":{"content":" "}}]}']) a.throws(()=>c.readReply(raw))
  a.equal(c.readReply('{"choices":[{"message":{"content":" 好呀 "}}]}'),'好呀')
})
test('本机关心根据疲惫、难过与夜间调整',()=>{
  a.match(c.greetingFor('好累',9),/歇/)
  a.match(c.greetingFor('我很伤心',13),/不好受/)
  a.match(c.greetingFor('',23),/夜深/)
})

test('3.0 权限清单仅限代理提醒与网络',()=>{
  const main=path.join(__dirname,'../entry/src/main')
  const manifest=JSON.parse(fs.readFileSync(path.join(main,'module.json5'),'utf8'))
  a.deepEqual(manifest.module.requestPermissions.map(p=>p.name).sort(),['ohos.permission.INTERNET','ohos.permission.PUBLISH_AGENT_REMINDER'])
})
