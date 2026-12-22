const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const {stripTypeScriptTypes}=require('node:module');
const i=fs.readFileSync('entry/src/main/ets/pages/Index.ets','utf8');
const c=fs.readFileSync('entry/src/main/ets/pages/Companion.ets','utf8');
const model=fs.readFileSync('entry/src/main/ets/model/Companion.ets','utf8');
const draft=new Function(stripTypeScriptTypes(model.replace(/export /g,''),{mode:'strip'})+'\nreturn chatDraft')();
test('聊天草稿只选用户原话，过滤短问候，不触发模型',()=>{
  assert.equal(draft([{role:'user',content:'你好'},{role:'assistant',content:'早'},{role:'user',content:'今天有点累'}]),'今天有点累');
  assert.equal(draft([{role:'user',content:'甲'.repeat(800)},{role:'user',content:'乙'.repeat(800)}]),'乙'.repeat(800));
  assert.equal(draft([{role:'assistant',content:'虚构回信'}]),'');
});
test('聊天草稿经显式入口，旧草稿先处理且不直接存档',()=>{
  assert.match(c,/Button\('整理这段话'\)[\s\S]*?this\.prepareDraft\(\)/);
  const method=i.slice(i.indexOf('private openChatDraft'),i.indexOf('private async quickSave'));
  assert.match(method,/if \(this\.hasDraft\)/);
  assert.match(method,/this\.edit\(\)[\s\S]*this\.bodyText = body[\s\S]*this\.changed\(\)/);
  assert.doesNotMatch(method,/saveDraft\(/);
});
test('快速记录走原存储路径，不覆盖旧草稿；成就迁入我的',()=>{
  assert.match(i,/private async quickSave[\s\S]*?if \(this\.hasDraft\)[\s\S]*?await this\.saveDraft\(\)/);
  assert.match(i,/this\.NavItem\(this\.book\.keeper, 'books', 4\)/);
  assert.match(i,/FeatureRow\('成就收藏'[\s\S]*?this\.changeTab\(2\)/);
  assert.doesNotMatch(i,/Button\(\) \{\s*Text\(this\.visiblePhase\(\) === 3 \? '这么晚了/);
  assert.match(i,/Button\('戳一戳'\)/);
});
test('限长文本输入、折叠编辑信息及聊天计数采用一致上限',()=>{
  for(const [name,max] of [['bodyText',1200],['titleText',48],['tagText',80],['quickText',1200],['note',1200],['nicknameText',18],['keeperText',18]])assert.match(i,new RegExp('this\\.CharCount\\(this\\.'+name+', '+max+'\\)'));
  assert.match(i,/if \(this\.editorMore\)/);assert.match(c,/this\.Count\(this\.input,1200\)/);assert.match(c,/this\.Count\(this\.memory,120\)/);
});
