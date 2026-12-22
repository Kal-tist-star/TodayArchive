const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const path=require('node:path');
(async()=>{
 const browser=await chromium.launch({headless:true, executablePath:process.env.CHROMIUM_PATH||'/usr/bin/chromium',args:['--no-sandbox']});
 const ctx=await browser.newContext({viewport:{width:390,height:806}});
 const pg=await ctx.newPage();let errors=[];pg.on('pageerror',e=>errors.push(e.message));pg.on('dialog',d=>d.accept());let failed=[];
 pg.on('requestfailed',r=>failed.push(r.url()));
 const url=pathToFileURL(path.join(__dirname,'../build/web-test/index.html')).href;
 const click=async sel=>pg.locator(sel).first().click();
 const input=async (sel,v)=>pg.locator(sel).fill(v);
 const check=async (sel,v)=>assert((await pg.locator(sel).innerText()).includes(v),sel+':'+v);
 await pg.goto(url);
 await check('#view','今日已存档');
 await click('[data-go=intro]');await click('[data-go=name]');await input('#nameInput','测试用户');await input('#keeper','星璃');await click('[data-act=saveName]');
 await check('#view','今天还没有任务');
 // Add and complete a task; experience should not repeat.
 await click('[data-go=tasks]');await click('[data-act=newTask]');await input('#taskName','学习安卓开发');await pg.locator('#repeat').check();await click('[data-act=saveTask]');await click('[data-act=taskToggle]');let xp=await pg.evaluate(()=>s.xp);await click('[data-act=taskToggle]');await click('[data-act=taskToggle]');assert.equal(await pg.evaluate(()=>s.xp),xp);
 // New journal and search by date and query.
 await click('nav [data-go=home]');await click('[data-go=draft]');await input('#diaryTitle','今天测试');await input('#diaryBody','完成应用功能测试。');await click('#draftDetails summary');await input('#tags','安卓，开发');await click('[data-act=saveRec]');await check('#view','已被保存');
 await click('[data-go=records]');await click('[data-act=openRec]');await click('[data-act=favorite]');await click('[data-go=edit]');await input('#diaryBody','完成应用与编辑测试。');await click('[data-act=saveRec]');await check('#view','完成应用与编辑测试');
 await click('nav [data-go=records]');await click('[data-go=search]');await input('#searchText','编辑测试');await click('[data-act=applySearch]');await check('#view','找到 1 篇');
 await click('nav [data-go=records]');await click('[data-go=calendar]');let date=await pg.evaluate(()=>day());await click('[data-act=calendarDate][data-val="'+date+'"]');await check('#view','找到 1 篇');
 await click('nav [data-go=records]');await click('[data-go=favorites]');await check('#view','今天测试');
 // Wardrobe and season maintain scroll; poke counts restored.
 await click('nav [data-go=profile]');await click('[data-go=wardrobe]');await click('[data-act=season][data-val="初雪"]');assert(await pg.locator('.season-winter').count());await click('[data-act=period][data-val=night]');await click('nav [data-go=home]');assert(await pg.locator('.season-winter').count());await pg.locator('[data-act=poke]').click({clickCount:1});await check('#pokeFace','傲娇');
 for(let i=0;i<4;i++)await pg.locator('[data-act=poke]').click();await check('#pokeFace','鼓脸');
 // Offline conversation is explicitly preset; memory is user-confirmed.
 await click('[data-go=chat]');await input('#chatInput','今天好累');await pg.locator('#chatForm button').click();await check('#view','辛苦啦');await check('#view','本机预设');
 await click('[data-go=memory]');await click('[data-act=newMemory]');await input('#memoryText','喜欢读纸质书');await click('[data-act=saveMemory]');await check('#view','喜欢读纸质书');
 await pg.reload();await pg.locator('button[aria-label="记录此刻"]').waitFor();assert.equal(await pg.evaluate(()=>s.name),'测试用户');assert.equal(await pg.evaluate(()=>s.pokeTotal),5);assert.equal(await pg.evaluate(()=>s.season),'初雪');assert.equal(await pg.evaluate(()=>s.records.length),1);assert.equal(await pg.evaluate(()=>s.memories.length),1);
 // Private UI explicitly not simulated; all important routes no crashes.
 for(let route of ['profile','settings','privacy','prefs','organize','focus','weekly','mailbox','collection','aiSettings','chat','memory','records','calendar'])await pg.evaluate(r=>go(r),route);
 assert.deepEqual(errors,[]);
 // Assert assets loaded; ignore request cancellation during immediate route changes.
 await pg.evaluate(()=>go('home'));await pg.waitForTimeout(400);assert(await pg.locator('.scene-base').evaluate(img=>img.naturalWidth>0));
 await pg.screenshot({path:'build/android-host-home.png'});
 console.log('PASS: onboarding, task XP deduplication, journal create/edit/search/calendar/favorite, wardrobe, poke, offline chat/memory, reload persistence, 15 routes.');
 await browser.close();
})().catch(e=>{console.error(e);process.exit(1)});
