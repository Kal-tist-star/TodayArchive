const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const fsp = require('node:fs/promises')
const os = require('node:os')
const path = require('node:path')
const { stripTypeScriptTypes } = require('node:module')
const src = fs.readFileSync(path.join(__dirname, '../entry/src/main/ets/model/FilePayloadStore.ets'), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '')
const Notebook = new Function(stripTypeScriptTypes(fs.readFileSync(path.join(__dirname,
  '../entry/src/main/ets/model/Notebook.ets'), 'utf8').replace(/^export /gm,''),{mode:'strip'}) +
  '\nreturn {emptyNotebook,decodeBook,applyDraft,newDraft}')()

async function fixture(t, legacy = '') {
  const root = await fsp.mkdtemp(path.join(os.tmpdir(), 'today-payload-'))
  t.after(() => fsp.rm(root,{recursive:true,force:true}))
  const flags = {READ_ONLY:fs.constants.O_RDONLY, WRITE_ONLY:fs.constants.O_WRONLY, CREATE:fs.constants.O_CREAT, TRUNC:fs.constants.O_TRUNC}
  let failure = ''
  let afterSync = null
  const fileIo = {
    OpenMode:flags,
    access:async f=>fs.existsSync(f),
    open:async (f,m)=>({fd:fs.openSync(f,m)}),
    stat:async fd=>fs.fstatSync(fd),
    read:async (fd,buf)=>fs.readSync(fd,new Uint8Array(buf),0,buf.byteLength,null),
    write:async (fd,buf)=> {
      if(failure==='short') return fs.writeSync(fd,new Uint8Array(buf),0,buf.byteLength-1)
      if(failure==='disk') throw new Error('disk full')
      return fs.writeSync(fd,new Uint8Array(buf))
    },
    fsync:async fd=>{if(failure==='fsync')throw new Error('sync failed');fs.fsyncSync(fd);afterSync?.()},
    close:async file=>fs.closeSync(file.fd),
    renameSync:(a,b)=>{if(failure==='rename')throw new Error('rename failed');fs.renameSync(a,b)},
    unlink:async f=>fsp.unlink(f),
  }
  const util = {
    TextEncoder:{create:()=>({encodeInto:s=>new TextEncoder().encode(s)})},
    TextDecoder:{create:()=>({decodeWithStream:v=>new TextDecoder('utf-8',{fatal:true}).decode(v)})}
  }
  const values=new Map(legacy ? [['notebook.v1',legacy]] : [])
  let flushFail=false
  const db={
    getSync:(k,v)=>values.has(k)?values.get(k):v,
    putSync:(k,v)=>values.set(k,v),
    hasSync:k=>values.has(k),
    deleteSync:k=>values.delete(k),
    flush:async()=>{if(flushFail) throw new Error('preferences flush failed')}
  }
  const Store=new Function('fileIo','util',stripTypeScriptTypes(src,{mode:'strip'})+'\nreturn FilePayloadStore')(fileIo,util)
  return {root,db,values,fileIo,Store,fail:v=>failure=v,afterSync:fn=>afterSync=fn,flushFail:v=>flushFail=v,
    open:(validator=()=>{})=>Store.open({filesDir:root},db,'notebook.v1','notebook',validator),
    file:path.join(root,'todayarchive_payload_notebook.dat')}
}

test('真实宿主文件：迁移旧日记，内容一致后清除旧值；重启读取新文件',async t=>{
  const old=JSON.stringify(Notebook.emptyNotebook())
  const f=await fixture(t,old)
  const store=await f.open(raw=>Notebook.decodeBook(raw))
  assert.equal(await store.read(),old)
  assert.equal(f.values.has('notebook.v1'),false)
  assert.equal(f.values.get('file_payload_v1_notebook'),true)
  assert.equal(await (await f.open(raw=>Notebook.decodeBook(raw))).read(),old)
})

test('真实宿主文件：500篇中文日记远超传统轻量存储限制仍能往返',async t=>{
  const f=await fixture(t);const s=await f.open(raw=>Notebook.decodeBook(raw))
  let book=Notebook.emptyNotebook()
  for(let i=0;i<500;i++) book=Notebook.applyDraft(book,'','id'+i,
    {...Notebook.newDraft(new Date(2026,11,25,12,0)),title:'合成测试'+i,body:'今天记录的内容。'.repeat(100)})
  const raw=JSON.stringify(book)
  assert.ok(Buffer.byteLength(raw)>1024*1024)
  await s.write(raw)
  const loaded=Notebook.decodeBook(await (await f.open(raw=>Notebook.decodeBook(raw))).read())
  assert.equal(loaded.diaries.length,500)
  assert.equal(loaded.diaries[499].body,book.diaries[499].body)
  assert.equal(f.values.has('notebook.v1'),false)
})

test('大体积加密聊天和快照载荷完整往返，不写入Preferences',async t=>{
  for(const slot of ['companion','backup']){
    const f=await fixture(t)
    const s=await f.Store.open({filesDir:f.root},f.db,'sealed',slot,()=>{})
    const packet='YWJj'.repeat(750000)
    await s.write(packet)
    assert.equal(await s.read(),packet)
    assert.equal(f.values.has('sealed'),false)
  }
})

test('短写、磁盘满、同步失败、重命名失败均保留上一版并清理临时文件',async t=>{
  const f=await fixture(t,'old');const s=await f.open()
  for(const error of ['short','disk','fsync','rename']){
    f.fail(error);await assert.rejects(s.write('new'))
    assert.equal(await s.read(),'old')
    assert.equal(fs.existsSync(f.file+'.tmp'),false)
  }
  f.fail('');await s.write('new');assert.equal(await s.read(),'new')
})

test('加锁/离开取消提交发生在fsync后，旧数据未被覆盖',async t=>{
  const f=await fixture(t,'old');const s=await f.open()
  let allowed=true;f.afterSync(()=>allowed=false)
  await assert.rejects(s.write('new',()=>allowed),/取消/)
  assert.equal(await s.read(),'old');assert.equal(fs.existsSync(f.file+'.tmp'),false)
})

test('迁移中写入失败时绝不删除旧Preferences值',async t=>{
  const f=await fixture(t,'old');f.fail('rename')
  await assert.rejects(f.open())
  assert.equal(f.values.get('notebook.v1'),'old')
  assert.equal(f.values.has('file_payload_v1_notebook'),false)
  f.fail('');assert.equal(await (await f.open()).read(),'old')
})

test('旧格式无效时不迁移，不创建新文件，不删除旧记录',async t=>{
  const f=await fixture(t,'{bad')
  await assert.rejects(f.open(raw=>Notebook.decodeBook(raw)))
  assert.equal(fs.existsSync(f.file),false)
  assert.equal(f.values.get('notebook.v1'),'{bad')
})

test('损坏或丢失已迁移文件不回退旧数据、不静默建立空档',async t=>{
  const f=await fixture(t,'old')
  await f.open()
  f.values.set('notebook.v1','stale')
  fs.writeFileSync(f.file,'corrupt')
  await assert.rejects(f.open(),/长度异常|格式异常/)
  assert.equal(f.values.get('notebook.v1'),'stale')
  fs.unlinkSync(f.file)
  await assert.rejects(f.open(),/缺失/)
  assert.equal(fs.existsSync(f.file),false)
})

test('文件已提交但旧值清理中断时，重启使用正确新文件并重试清理',async t=>{
  const f=await fixture(t,'old')
  f.flushFail(true);await assert.rejects(f.open())
  assert.equal(fs.existsSync(f.file),true)
  f.values.set('notebook.v1','old') // simulate persisted preferences before failed flush
  f.flushFail(false);const s=await f.open()
  assert.equal(await s.read(),'old')
  assert.equal(f.values.has('notebook.v1'),false)
})

test('存储上限超出时旧版不变',async t=>{
 const f=await fixture(t,'old');const s=await f.open()
 await assert.rejects(s.write('x'.repeat(16*1024*1024)),/容量上限/)
 assert.equal(await s.read(),'old')
})
