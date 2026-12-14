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
  // Exercise the file an actor receives, without the CSV, sources or network.
  const standalone=path.join(out,'standalone','RRO-Voice-Studio.html');
  fs.mkdirSync(path.dirname(standalone),{recursive:true});
  fs.copyFileSync('docs/voice/RRO-Voice-Studio.html',standalone);
  await page.context().setOffline(true);
  await page.goto(pathToFileURL(standalone).href);
  await page.waitForSelector('#record:enabled');
  const count=Number(await page.locator('#bar').getAttribute('max'));
  assert(count>446);
  await shot('studio');
  await click('session');
  assert.equal(await page.inputValue('#format'),'compact');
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
  assert.equal(await text('progress'),'2 / '+count);
  assert.equal(await page.inputValue('#cleanup'),'light');
  const exportFile=async format=>{
    const download=page.waitForEvent('download');
    await click('export');
    const file=await download;
    const dest=path.join(out,'example-'+format+'.zip');
    assert(file.suggestedFilename().endsWith('-'+format+'.zip'));
    await file.saveAs(dest);
    assert.match(await text('status'),/ZIP · [\d.]+ (MB|KB)/);
    return dest;
  };
  const zip=await exportFile('compact');
  const readHashes=()=>page.evaluate(()=>[...clips()].map(([path,c])=>[path,crc32(c.bytes)]).sort());
  const before=await readHashes();
  await click('session');
  await page.selectOption('#format','wav');
  await page.click('#settings button.solid');
  const old=await exportFile('wav');
  assert(fs.statSync(zip).size<fs.statSync(old).size);
  // Plant a retired read in this isolated browser's database. Reopening the
  // script should keep the bytes but leave that read out of the guest count.
  await page.evaluate(async()=>{
    const source=await loadFrom('takes','get',[current.uid,'audio/lead.just.01.wav']);
    const tx=db.transaction('takes','readwrite');
    tx.objectStore('takes').put({...source,text:'What can I get you?'},[current.uid,'audio/tone.direct.01.wav']);
    await new Promise((resolve,reject)=>{tx.oncomplete=resolve;tx.onabort=reject});
  });
  await page.reload();
  await page.waitForSelector('#record:enabled');
  assert.equal(await text('name'),'Studio QA');
  assert.equal(await page.inputValue('#format'),'wav');
  assert.equal(await text('progress'),'2 / '+count);
  assert(await page.evaluate(async()=>(await loadFrom('takes','get',[current.uid,'audio/tone.direct.01.wav'])).bytes.length>44));
  await click('gapsOnly');
  assert.equal(await text('gapCount'),String(count-2));
  assert.equal(await page.locator('#list .lineRow.done').count(),0);
  assert(await page.locator('#prev').isDisabled());
  await click('allReads');
  assert.equal(await page.locator('#list .lineRow.done').count(),2);
  await click('session');await click('new');await page.click('#settings button.solid');
  assert.equal(await text('progress'),'0 / '+count);
  for(const file of [old,zip]){
    await page.setInputFiles('#upload',file);
    await page.waitForSelector('#status:text("Backup opened")');
    assert.equal(await text('progress'),'2 / '+count);
    assert.equal(await page.inputValue('#cleanup'),'light');
    assert.equal(await page.inputValue('#format'),'compact');
    assert.deepEqual(await readHashes(),before);
  }
  await click('testOrder');
  const missing=page.locator('#orderLines button:not(.has)');
  const reads=await missing.count();
  for(let j=0;j<reads;j++){
    await missing.first().click();await record();await click('testOrder');
  }
  await click('listen');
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
  console.log('Offline studio, fake mic, retake/undo, play, compact + WAV ZIP, legacy database, unrecorded filter, session restore and variants passed.');
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
