// Optional offline smoke test with a browser-supplied synthetic microphone only.
// Set NODE_PATH to an installation of playwright. Pass RRO_BROWSER for a custom binary.
const { chromium }=require('playwright');
const assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const path=require('node:path');
const fs=require('node:fs');
(async()=>{
 const out=path.resolve('run/voice/studio-check');
 fs.mkdirSync(out,{recursive:true});
 const browser=await chromium.launch({executablePath:process.env.RRO_BROWSER||undefined,headless:true,args:['--use-fake-ui-for-media-stream','--use-fake-device-for-media-stream']});
 try{
  const page=await browser.newPage({viewport:{width:1280,height:800},acceptDownloads:true});
  page.setDefaultTimeout(7500);
  const errors=[];
  page.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
  page.on('pageerror',e=>errors.push(e.message));
  const text=id=>page.locator('#'+id).textContent();
  const click=id=>page.locator('#'+id).click();
  const shot=name=>page.screenshot({path:path.join(out,name+'.png'),fullPage:true});
  await page.goto(pathToFileURL(path.resolve('docs/voice/RRO-Voice-Studio.html')).href);
  await page.waitForSelector('#record:enabled');
  await shot('studio');
  await click('session');
  await page.fill('#actor','Studio QA');
  await page.click('#settings button.solid');
  const record=async()=>{
   await click('record');
   await page.waitForSelector('#record:enabled');
   assert.equal(await text('state'),'Recording',[await text('status'),...errors].join(' / '));
   await page.waitForTimeout(1280);
   await page.keyboard.press('Space');
   assert.equal(await text('state'),'Recorded',await text('status'));
  };
  await record();
  await shot('take');
  await page.keyboard.press('p');
  await page.waitForSelector('#state:text("Playing")');
  await page.keyboard.press('p');
  await record();
  await click('undo');
  assert.equal(await text('state'),'Recorded');
  await page.keyboard.press('ArrowRight');
  assert.equal(await text('read'),'Just');
  assert.equal(await text('after'),'the burger, please.');
  await shot('just');
  await record();
  await page.selectOption('#cleanup','off');
  await page.selectOption('#cleanup','light');
  await click('off');
  assert.equal(await text('progress'),'2 / 450');
  assert.equal(await page.inputValue('#cleanup'),'light');
  const download=page.waitForEvent('download');
  await click('export');
  const zip=path.join(out,'example.zip');
  await (await download).saveAs(zip);
  await page.reload();
  await page.waitForSelector('#record:enabled');
  assert.equal(await text('name'),'Studio QA');
  assert.equal(await text('progress'),'2 / 450');
  await click('session');await click('new');await page.click('#settings button.solid');
  assert.equal(await text('progress'),'0 / 450');
  await page.setInputFiles('#upload',zip);
  await page.waitForSelector('#status:text("Backup opened")');
  assert.equal(await text('progress'),'2 / 450');
  for(const j of [1,2]){
    await click('testOrder');await page.locator('#orderLines button').nth(j).click();await record();
  }
  await click('testOrder');await click('listen');
  assert.equal(await text('listen'),'Stop');
  await page.waitForSelector('#listen:text("Play order")',{timeout:9000});
  await page.click('#audition [data-close]');
  await page.fill('#filter','Um…');
  await page.locator('#list .lineRow').nth(1).click();
  assert.equal(await text('role'),'Guest · Version 2 of 3');
  await page.setViewportSize({width:390,height:844});
  await shot('phone');
  assert(await page.evaluate(()=>document.documentElement.scrollWidth===390));
  assert.deepEqual(errors,[]);
  console.log('Offline file opened, fake mic captured WAV, retake/undo, play, ZIP, persistence, session restore and variants passed.');
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
