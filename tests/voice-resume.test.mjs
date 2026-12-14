import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const read=file=>readFileSync(file,'utf8');
const {sessionZip,restoreZip,wave}=Function(read('tools/audio/studio/archive.js')+
  '\nreturn {sessionZip,restoreZip,wave}')();
const prompts=JSON.parse(read('docs/voice/RRO-Voice-Studio.html').match(/const rows=(\[.*\]);/)[1]);
function oldLine(id,text,take=1){
  return {id,text,take,path:'audio/'+id+'.0'+take+'.wav'};
}
// A v1 session. The hesitation reads have identical text but different takes.
const oldRows=[
  oldLine('lead.just','Just'),oldLine('bridge.um','Um…'),oldLine('bridge.um','Um…',2),
  oldLine('bridge.um','Um…',3),oldLine('item.cola','Cola'),oldLine('tone.warm','Welcome in! How’s your day?'),
  oldLine('tone.playful','Hungry enough to take on our chef?'),oldLine('tone.direct','What can I get you?'),
  oldLine('tone.formal','Welcome. May I offer you a drink?')
];
const signal=level=>wave(Float32Array.from({length:9600},(_,i)=>Math.sin(i*.012)*level),48000);

test('Older full and partial sessions resume by clip and take, preserving original guest audio through another export',async()=>{
  const rows=prompts.filter(r=>!r.id.startsWith('tone.')).reverse();
  for(const recorded of [oldRows,[oldRows[2],oldRows[4],oldRows[7]]]){
    const original=new Map(recorded.map(({path},i)=>[path,{ms:200,bytes:signal((i+1)/10)}]));
    const expected=new Map([...original].filter(([path])=>!path.startsWith('audio/tone.')));
    for(const cleaned of [null,new Map(recorded.map(({path})=>[path,signal(.04)]))]){
      const backup=await sessionZip(oldRows,'Sam',original,cleaned).arrayBuffer();
      const restored=restoreZip(rows,backup);
      assert.equal(restored.skipped,original.size-expected.size);
      assert.deepEqual(restored.clips,expected);
      assert.equal(restored.cleanup,!!cleaned);
      assert.equal(restored.actor,'Sam');
      const next=rows.find(r=>!oldRows.some(old=>old.path===r.path));
      restored.clips.set(next.path,{ms:200,bytes:signal(.22)});
      const resumed=await sessionZip(rows,restored.actor,restored.clips).arrayBuffer();
      assert.deepEqual(restoreZip(rows,resumed).clips,restored.clips);
      assert.deepEqual(restoreZip(rows,backup).clips,expected);
    }
  }
});

test('Resume refuses to attach a changed phrase, duplicate read or mismatched path',async()=>{
  const cola=oldRows[4];
  for(const invalid of [[{...cola,text:'Hot chocolate'}],[cola,cola],[{...cola,path:'audio/lead.just.01.wav'}],
    [oldLine('item.unknown','Cola')]]){
    const takes=new Map([[invalid[0].path,{ms:200,bytes:signal(.25)}]]);
    const backup=await sessionZip(invalid,'Sam',takes).arrayBuffer();
    assert.throws(()=>restoreZip(prompts,backup),/intact Voice Studio ZIP/);
  }
});
