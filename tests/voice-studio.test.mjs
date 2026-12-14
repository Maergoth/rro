import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const read=file=>readFileSync(file,'utf8');
const script=read('docs/voice/RRO-Voice-Studio.html');
const rows=JSON.parse(script.match(/const rows=(\[.*\]);/)[1]);
const {wave,lightCleanup,sessionZip,restoreZip,scriptCsv}=Function(
  read('tools/audio/studio/archive.js')+'\n'+read('tools/audio/studio/cleanup.js')+
  '\nreturn {wave,lightCleanup,sessionZip,restoreZip,scriptCsv}')();

test('The recording sheet covers every game fragment and supplies two silent cues per read',()=>{
  const {fragments}=JSON.parse(read('packages/game-data/menu/speech.json'));
  assert.deepEqual(rows.filter(x=>x.take===1).map(x=>x.id).sort(),fragments.map(x=>x.id).sort());
  assert.equal(new Set(rows.map(x=>x.path)).size,rows.length);
  for(const r of rows){
    assert.equal(r.role,'Guest');
    assert(!r.id.startsWith('tone.'));
    assert.equal(r.text,fragments.find(x=>x.id===r.id).text);
    assert(r.before.trim() && r.after.trim());
    assert.equal(r.path,'audio/'+r.id+'.0'+r.take+'.wav');
    assert.equal(rows.filter(x=>x.id===r.id).length,r.count);
  }
  assert.equal(rows.filter(x=>x.id==='bridge.uh').length,3);
  assert.equal(new Set(rows.filter(x=>x.id==='bridge.um').map(x=>x.after)).size,3);
  assert.equal(rows.find(x=>x.id==='lead.just').after,'the burger, please.');
  const the=rows.find(r=>r.id==='bridge.the');
  assert.deepEqual([the.before,the.text,the.after],['Just','The','cola, please.']);
  const samples=Function(read('tools/audio/studio/audition.js').split('let orderAudio')[0]+';return auditions')();
  for(const [, ...ids] of samples)for(const id of ids)assert(rows.some(row=>row.id===id && row.take===1),id);
  assert(samples.some(([, ...ids])=>ids.join('/')==='lead.just/bridge.the/item.cola/close.thanks'));
  assert.equal(read('docs/voice/RRO-Voice-Script.csv').replaceAll('\r',''),scriptCsv(rows).replaceAll('\r',''));
  assert(!/src=["']https?:|<link|fetch\(/.test(script));
});

test('Light cleanup reduces steady room noise without changing the sample count or losing the foreground',()=>{
  const rate=48000;
  let s=143;
  const signal=Float32Array.from({length:rate*2},(_,i)=>{
    const t=i/rate*2*Math.PI;
    const hiss=((s=Math.imul(s,1664525)+1013904223>>>0)/4294967296-.5)*.031;
    const voice=i>rate*.45 && i<rate*1.55?.22*Math.sin(230*t)+.12*Math.sin(460*t):0;
    return voice+.022*Math.sin(60*t)+hiss;
  });
  const original=wave(signal,rate), copy=original.slice(),clean=lightCleanup(original);
  assert.deepEqual(original,copy);
  assert.equal(clean.length,original.length);
  const power=(wav,t)=>{
    const pcm=new Int16Array(wav.buffer,44);
    let sum=0;
    for(let i=t*rate;i<(t+.2)*rate;i++)sum+=pcm[i]**2;
    return sum;
  };
  const change=t=>10*Math.log10(power(clean,t)/power(original,t));
  console.log('Noise change',change(.1).toFixed(2),'dB, foreground change',change(.7).toFixed(2),'dB');
  assert(change(.1)<-3);
  assert(Math.abs(change(.7))<1);
  assert.deepEqual(lightCleanup(wave(new Float32Array(rate),rate)),wave(new Float32Array(rate),rate));
});

test('ZIP resume recovers the untouched mic signal, with or without cleanup, and catches corruption',async()=>{
  const raw=wave(Float32Array.from({length:9600},(_,i)=>Math.sin(i*.015)*.27),48000);
  const clips=new Map([[rows[0].path,{bytes:raw,ms:200}]]);
  for(const enabled of [true,false]){
    const zip=sessionZip(rows,'Renée',clips,enabled?new Map([[rows[0].path,lightCleanup(raw)]]):null);
    const buffer=await zip.arrayBuffer(),back=restoreZip(rows,buffer);
    assert.equal(back.cleanup,enabled);
    assert.equal(back.actor,'Renée');
    assert.deepEqual(back.clips,clips);
    new Uint8Array(buffer)[321]^=255;
    assert.throws(()=>restoreZip(rows,buffer));
  }
});
