import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const read=name=>readFileSync('tools/audio/studio/'+name+'.js','utf8');
const {encodeFlac,decodeFlac,wave}=Function(
  read('archive')+'\n'+read('flac')+'\nreturn {encodeFlac,decodeFlac,wave};')();

function roundTrip(length,rate,sample){
  const raw=wave(Float32Array.from({length},(_,i)=>sample(i)),rate);
  const original=raw.slice();
  const flac=encodeFlac(raw);
  assert.equal(new TextDecoder().decode(flac.subarray(0,4)),'fLaC');
  assert.deepEqual(raw,original);
  // Simulate the unaligned subarray the ZIP reader supplies.
  const zip=new Uint8Array(flac.length+5);
  zip.set(flac,3);
  assert.deepEqual(decodeFlac(zip.subarray(3,-2)),original);
  return flac;
}

test('FLAC preserves PCM16 exactly for constant, verbatim and fixed predictors 0 through 4',()=>{
  const cases=[
    [0,()=>-1], [2,i=>i%2?1:-1],
    [16,i=>i%2*.01], [18,i=>i<256?-.5:.5], [20,i=>(i-200)/1024],
    [22,i=>Math.sin(i/128)*.9], [24,i=>Math.sin(i/12)*.7]
  ];
  for(const [type,sample] of cases){
    const flac=roundTrip(1024,48000,sample);
    assert.equal(flac[50],type);
  }
});

test('FLAC handles short tails, frame numbers beyond 127, and the entire studio recording range',()=>{
  let seed=5;
  const noise=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/2**31)-1;
  for(const length of [1,4,8,9,15,16,1023,1024,1025,2052,131073,13*96000]){
    roundTrip(length,96000,noise);
  }
  for(const rate of [8000,22050,44100,48000,96000]){
    const seconds=3;
    const flac=roundTrip(rate*seconds,rate,i=>{
      const t=i*2*Math.PI/rate;
      return Math.sin(170*t)*.2+Math.sin(340*t)*.08+noise()*.002;
    });
    assert(flac.length<rate*seconds*2*.75);
  }
});

test('FLAC rejects corrupt frames, unsupported streams and oversized takes',()=>{
  for(const [length,rate] of [[0,48000],[1,7999],[1,96001],[13*8000+1,8000]]){
    assert.throws(()=>encodeFlac(wave(new Float32Array(length),rate)));
  }
  const raw=wave(new Float32Array(20),8000);
  raw[22]=2;
  assert.throws(()=>encodeFlac(raw));
  const flac=roundTrip(2049,48000,i=>.75*Math.sin(i/4));
  for(const pos of [0,4,10,16,21,22,26,42,49,50,58,100,flac.length-1]){
    const changed=flac.slice();
    changed[pos]^=255;
    assert.throws(()=>decodeFlac(changed));
  }
  for(const end of [0,42,55,flac.length-1])assert.throws(()=>decodeFlac(flac.subarray(0,end)));
  const extra=new Uint8Array(flac.length+1);
  extra.set(flac);
  assert.throws(()=>decodeFlac(extra));
});
