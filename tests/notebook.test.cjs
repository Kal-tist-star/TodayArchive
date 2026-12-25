const test = require('node:test')
const a = require('node:assert/strict')
const fs = require('node:fs')
const os = require('node:os')
const path = require('node:path')
const t = fs.mkdtempSync(path.join(os.tmpdir(), 'today-model-'))
fs.copyFileSync(path.join(__dirname, '../entry/src/main/ets/model/Notebook.ets'), path.join(t, 'Notebook.ts'))
const n = require(path.join(t, 'Notebook.ts'))
test.after(() => fs.rmSync(t, { recursive: true, force: true }))
const clock = new Date(2026, 11, 18, 9, 42)
const day = '2026-12-18'
const draft = () => ({ ...n.newDraft(clock), title: '虚构的周五', body: '今天读书', tags: '学习,游戏' })
test('四个时段逐边界切换', () => {
  a.deepEqual([0,5,6,11,12,17,18,21,22,23].map(h=>n.period(new Date(2026,11,18,h))), [3,3,0,0,1,1,2,2,3,3])
})
test('空白、无效日期和无效时间被拦截', () => {
  a.match(n.validate(n.newDraft(clock)), /空白/)
  a.match(n.validate({ ...draft(), date: '2026-02-30' }), /日期/)
  a.match(n.validate({ ...draft(), time: '24:00' }), /时间/)
  a.equal(n.validate(draft()), '')
})
test('新增、编辑、收藏、重载、搜索与删除', () => {
  const before = n.emptyNotebook()
  const added = n.applyDraft(before, '', 'a', draft())
  a.equal(before.diaries.length, 0)
  a.equal(added.created, 1)
  a.equal(added.diaries[0].id, 'a')
  const edited = n.applyDraft(added, 'a', '', { ...draft(), title: '已修改', favorite: true })
  a.equal(edited.created, 1)
  a.equal(edited.diaries[0].title, '已修改')
  const restarted = n.decodeBook(JSON.stringify(edited))
  a.equal(n.visibleEntries(restarted, '游戏', true).length, 1)
  a.equal(n.visibleEntries(restarted, '不匹配', false).length, 0)
  a.equal(n.removeEntry(restarted, 'a').diaries.length, 0)
  a.equal(n.removeEntry(restarted, 'a').created, 1)
})
test('私密记录作为不透明密文储存，不参与公开搜索', () => {
  const privateBook = n.putPrivate(n.emptyNotebook(), 'p1', '<test-ciphertext>', false)
  a.deepEqual(n.decodeBook(JSON.stringify(privateBook)).privateEntries, [{ id: 'p1', sealed: '<test-ciphertext>' }])
  a.equal(n.visibleEntries(privateBook, '', false).length, 0)
  a.equal(n.putPrivate(privateBook, 'p1', 'replacement', true).created, 1)
  a.equal(n.removePrivate(privateBook, 'p1').privateEntries.length, 0)
  a.throws(() => n.putPrivate(privateBook, 'p1', 'duplicate', false))
})
test('损坏存储、重复编号、错误私密编号被拒绝', () => {
  a.throws(() => n.decodeBook('{'))
  a.throws(() => n.decodeBook('{"schema":99}'))
  const b = n.applyDraft(n.emptyNotebook(), '', 'a', draft())
  a.throws(() => n.decodeBook(JSON.stringify({ ...b, created: 2, diaries: [b.diaries[0], b.diaries[0]] })))
  a.throws(() => n.decodePrivate(JSON.stringify(b.diaries[0]), 'other'))
  a.equal(n.decodePrivate(JSON.stringify(b.diaries[0]), 'a').id, 'a')
})
test('每日任务奖励不重复，重复任务在次日重算', () => {
  const b = n.saveTask(n.emptyNotebook(), '', 't1', '读书', true, day)
  const withTask = n.saveTask(b, '', 't2', '只在今天', false, day)
  const first = n.toggleTask(withTask, 't1', day)
  a.equal(first.taskXp, 10)
  a.equal(n.toggleTask(n.toggleTask(first, 't1', day), 't1', day).taskXp, 10)
  const all = n.toggleTask(first, 't2', day)
  a.equal(all.taskXp, 35)
  const d = '2026-12-19'
  a.equal(n.tasksForDay(all, d).length, 1)
  a.equal(n.toggleTask(all, 't1', d).taskXp, 60)
  a.throws(() => n.toggleTask(all, 't2', d))
})
test('累计封顶和命名校验', () => {
  let b = n.emptyNotebook()
  for(let i=0;i<10;i++) b=n.saveTask(b,'','t'+i,'任务'+i,true,day)
  for(let i=0;i<10;i++) b=n.toggleTask(b,'t'+i,day)
  a.equal(b.taskXp, 80)
  a.throws(() => n.saveProfile(b,'','星璃'))
  a.equal(n.saveProfile(b,'用户','小星').keeper,'小星')
})

test('跨天关闭每日重复后仅编辑当天可见，保留完成和领奖状态', () => {
  const today = '2026-12-19'
  const next = '2026-12-20'
  const daily = n.saveTask(n.emptyNotebook(), '', 't1', '读书', true, day)
  for (const completed of [false, true]) {
    const before = completed ? n.toggleTask(daily, 't1', today) : daily
    const edited = n.saveTask(before, 't1', '', '读书', false, today)
    const saved = n.decodeBook(JSON.stringify(edited))
    a.deepEqual(n.tasksForDay(saved, today), [
      { ...before.tasks[0], repeat: false, addedOn: today }
    ])
    a.equal(n.tasksForDay(saved, next).length, 0)
    a.equal(saved.taskXp, before.taskXp)
    const done = completed ? saved : n.toggleTask(saved, 't1', today)
    a.equal(done.taskXp, 25)
    a.equal(n.toggleTask(n.toggleTask(done, 't1', today), 't1', today).taskXp, 25)
  }
})

test('新建和编辑任务接受 36 字，拒绝 37 字、48 字和纯空格', () => {
  const label = '读'.repeat(36)
  const created = n.saveTask(n.emptyNotebook(), '', 't', label, true, day)
  a.equal(created.tasks[0].label, label)
  const edited = n.saveTask(created, 't', '', '写'.repeat(36), true, day)
  a.equal(edited.tasks[0].label, '写'.repeat(36))
  for (const invalid of ['读'.repeat(37), '读'.repeat(48), '   ']) {
    a.throws(() => n.saveTask(n.emptyNotebook(), '', 't', invalid, true, day), /不能为空，最多 36 字/)
    a.throws(() => n.saveTask(created, 't', '', invalid, true, day), /不能为空，最多 36 字/)
  }
})

test('同日同名删建十次仅首次领奖，重载后仍防重，次日重置', () => {
  let b = n.emptyNotebook()
  for (let i=0; i<10; i++) {
    const id = 'r'+i
    b = n.saveTask(b, '', id, ' 读书 ', true, day)
    b = n.toggleTask(b, id, day)
    b = n.decodeBook(JSON.stringify(n.deleteTask(b, id)))
  }
  a.equal(b.taskXp, 25)
  const next = '2026-12-19'
  b = n.saveTask(b, '', 'again', '读书', true, next)
  a.equal(n.toggleTask(b, 'again', next).taskXp, 50)
})
test('旧档保留当日领奖记录，删除重建不影响不同名任务', () => {
  let b = n.toggleTask(n.saveTask(n.emptyNotebook(), '', 'a', '读书', true, day), 'a', day)
  delete b.rewardedLabels
  b = n.deleteTask(n.decodeBook(JSON.stringify(b)), 'a')
  b = n.toggleTask(n.saveTask(b, '', 'b', '读书', true, day), 'b', day)
  a.equal(b.taskXp, 25)
  b = n.toggleTask(n.saveTask(b, '', 'c', '运动', true, day), 'c', day)
  a.equal(b.taskXp, 35)
})

test('单篇双向转换不改变经验，公开列表、收藏、日历和统计不含加锁档案', () => {
  const b = n.applyDraft(n.emptyNotebook(), '', 'one', { ...draft(), favorite:true, photoId:'old' })
  const moved = { ...b.diaries[0], photoId:'new' }
  const locked = n.decodeBook(JSON.stringify(n.movePrivacy(b, moved, 'sealed')))
  a.equal(locked.created, 1)
  a.equal(b.privateEntries.length, 0)
  a.equal(b.diaries.length, 1)
  a.deepEqual(n.visibleEntries(locked, '', false), [])
  a.deepEqual(n.visibleEntries(locked, moved.title, true), [])
  a.equal(n.publicDays(locked), 0)
  a.ok(!JSON.stringify(locked).includes(moved.body))
  const restored = n.movePrivacy(locked, moved, '')
  a.equal(restored.created, 1)
  a.deepEqual(restored.diaries, [moved])
  a.equal(restored.privateEntries.length, 0)
  a.equal(locked.diaries.length, 0)
})

test('每日首访与成就仅发一次，跨天、条件回退、重载均不重复', () => {
  const blank = { visits: [], badges: [] }
  const first = n.grantRewards(blank, day, [true])
  a.equal(n.rewardXp(first), 35)
  const saved = JSON.parse(JSON.stringify(first))
  const lost = n.grantRewards(saved, day, [false])
  a.equal(n.rewardXp(n.grantRewards(lost, day, [true])), 35)
  const next = n.grantRewards(lost, '2026-12-19', Array(8).fill(true))
  a.equal(n.rewardXp(next), 290)
  a.equal(n.rewardXp(n.grantRewards(next, day, Array(8).fill(true))), 290)
  a.equal(n.rewardXp(blank), 0)
})

test('旧档补齐新集合，信箱往返并拒绝非法日期',()=>{
  const b=n.emptyNotebook()
  for(const k of ['bin','letters','history']) delete b[k]
  const c=n.decodeBook(JSON.stringify(b))
  for(const k of ['bin','letters','history']) a.deepEqual(c[k],[])
  c.letters.push({id:'mail',due:'2028-02-29',text:'未来'})
  a.deepEqual(n.decodeBook(JSON.stringify(c)).letters,c.letters)
  c.letters[0].due='2027-02-29'
  a.throws(()=>n.decodeBook(JSON.stringify(c)))
})
test('私密回收只留密文，30天边界与恢复不重复计数',()=>{
  const b=n.recycle(n.putPrivate(n.emptyNotebook(),'p','sealed',false),'p',0)
  a.equal(b.bin[0].data,'sealed')
  const expiry=30*86400000
  const restored=n.restoreRecord(b,'p',expiry-1)
  a.equal(restored.created,1)
  a.equal(restored.privateEntries[0].sealed,'sealed')
  a.equal(restored.bin.length,0)
  a.throws(()=>n.restoreRecord(b,'p',expiry))
})
test('四图和自定义心情回收恢复，500篇满额仍可编辑',()=>{
  let b=n.applyDraft(n.emptyNotebook(),'','a',{...draft(),mood:'想去旅行',photoId:'a,b,c,d'})
  b=n.restoreRecord(n.recycle(b,'a',0),'a',1)
  a.deepEqual(n.photos(b.diaries[0].photoId),['a','b','c','d'])
  a.equal(b.diaries[0].mood,'想去旅行')
  for(let j=1;j<500;j++) b=n.applyDraft(b,'','n'+j,draft())
  a.equal(n.decodeBook(JSON.stringify(b)).diaries.length,500)
  a.throws(()=>n.applyDraft(b,'','overflow',draft()))
  a.throws(()=>n.putPrivate(b,'p','sealed',false))
  a.equal(n.applyDraft(b,'a','',draft()).created,500)
})
test('闰日、连续疲惫、生日优先与近七日边界',()=>{
  a.equal(n.shiftDay('2028-03-01',-1),'2028-02-29')
  let b=n.emptyNotebook()
  for(let j=-1;j<=7;j++) b=n.applyDraft(b,'','d'+j,{...draft(),date:n.shiftDay(day,-j),mood:'疲惫'})
  a.equal(n.weekly(b,day).length,7)
  a.match(n.care(b,day,10,'',''),/辛苦/)
  a.match(n.care(b,day,10,'','12-18'),/生日/)
})
test('周报同日覆盖并排除七天前的任务',()=>{
  let b=n.saveTask(n.emptyNotebook(),'','t','散步',true,day)
  b=n.recordProgress(b,day)
  b=n.recordProgress(n.toggleTask(b,'t',day),day)
  a.equal(b.history.length,1)
  b.history.push({day:n.shiftDay(day,-7),done:0,total:2})
  a.match(n.taskReport(n.decodeBook(JSON.stringify(b)),day),/1 天 · 完成 1\/1（100%）/)
})

test('聊天转草稿的相同正文提醒只检查公开档案，不读密文、不阻止用户手动保存', () => {
  const b = n.applyDraft(n.emptyNotebook(), '', 'one', draft())
  a.equal(n.hasMatchingPublicBody(b,' 今天读书 '),true)
  a.equal(n.hasMatchingPublicBody(b,'不同的内容'),false)
  a.equal(n.hasMatchingPublicBody(n.putPrivate(n.emptyNotebook(),'p','今天读书',false),'今天读书'),false)
  a.equal(n.applyDraft(b,'','two',draft()).diaries.length,2)
})
