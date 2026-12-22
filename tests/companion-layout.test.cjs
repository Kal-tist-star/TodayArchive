// These are host-side checks, not an ArkUI renderer or device test.
const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const { stripTypeScriptTypes } = require('node:module')
const page = fs.readFileSync(path.join(__dirname,'../entry/src/main/ets/pages/Companion.ets'),'utf8')
const index = fs.readFileSync(path.join(__dirname,'../entry/src/main/ets/pages/Index.ets'),'utf8')
const method = page.match(/  private async writeMemory\([\s\S]*?\r?\n  }\r?\n/)[0].replace('private async','async')
const Harness = new Function(stripTypeScriptTypes(`
class Harness {
  memory = ''; editing = -1; adding = true; notice = '';
  chat = {memories:[],turns:[{role:'user',content:'unchanged'}]};
  copyChat(){return JSON.parse(JSON.stringify(this.chat))}
  async persist(next){if(this.fail)return false;this.chat=next;return true}
  ${method}
}
`, {mode:'strip'})+'\nreturn Harness;')()
test('添加与修改记忆继续需要确认保存；关闭编辑器',async()=>{
 const h=new Harness(); h.memory='  喜欢雨天  '; await h.writeMemory()
 assert.deepEqual(h.chat.memories,['喜欢雨天'])
 assert.equal(h.adding,false); assert.equal(h.editing,-1); assert.equal(h.memory,'')
 h.adding=true; h.editing=0; h.memory='喜欢晴天'; await h.writeMemory()
 assert.deepEqual(h.chat.memories,['喜欢晴天'])
 assert.equal(h.adding,false)
})
test('删除记忆仍不删除聊天',async()=>{
 const h=new Harness(); h.chat.memories=['保留','删除']; await h.writeMemory(1)
 assert.deepEqual(h.chat.memories,['保留']); assert.equal(h.chat.turns[0].content,'unchanged')
})
test('失败时保留编辑中的记忆与输入，不宣称成功',async()=>{
 const h=new Harness(); h.fail=true; h.memory='尚未保存'; await h.writeMemory()
 assert.deepEqual(h.chat.memories,[]); assert.equal(h.memory,'尚未保存'); assert.equal(h.adding,true)
})
test('拒绝空记忆与第21条；原有条目仍可编辑',async()=>{
 const h=new Harness(); h.memory=' '; await h.writeMemory(); assert.equal(h.chat.memories.length,0)
 h.chat.memories=Array.from({length:20},(_,i)=>String(i));h.memory='第21条'; await h.writeMemory()
 assert.equal(h.chat.memories.length,20);assert.equal(h.adding,true)
 h.editing=0;await h.writeMemory();assert.equal(h.chat.memories[0],'第21条');assert.equal(h.chat.memories.length,20)
})
test('页面入口仍调用原有行为，非示例回复',()=>{
 assert.match(page,/this\.send\('chat'\)/); assert.match(page,/this\.send\('test'\)/)
 assert.match(page,/this\.send\('diary'\)/); assert.match(page,/if \(this\.answer\)/)
 assert.match(page,/this\.configure\('on'\)/);assert.match(page,/this\.configure\('off'\)/)
 assert.match(page,/this\.configure\('clear'\)/); assert.match(page,/this\.confirm==='clear'/)
 assert.match(page,/bindContextMenu\(this\.RememberMenu/)
 assert.match(page,/this\.adding=true\s+this\.changePage\(2\)\s+this\.toMemoryEditor\(\)/)
 assert.match(page,/if \(turn\.tea\)/);assert.match(page,/xingli-tea\.png/)
 assert.match(index,/record\.title \+ '\\n' \+ record\.body/)
 assert.match(index,/this\.view === 18[\s\S]*?Companion\(/)
})

// Existing sticker decision is deliberately rate-limited and non-decorative.
test('捧茶表情只在合适语境出现，八条消息内不重复',()=>{
 const src=fs.readFileSync(path.join(__dirname,'../entry/src/main/ets/model/Companion.ets'),'utf8')
 const js=stripTypeScriptTypes(src.replace(/export /g,''),{mode:'strip'})
 const tea=new Function(js+'\nreturn offerTea;')()
 assert.equal(tea([],'今天很累'),true)
 assert.equal(tea([],'我在写代码'),false)
 assert.equal(tea([{role:'assistant',content:'茶',tea:true}],'好累'),false)
 assert.equal(tea([],'我不想活，真的很累'),false)
})
