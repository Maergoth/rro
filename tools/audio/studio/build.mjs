import fs from 'node:fs';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
import {context} from './context.mjs';

const here = new URL('./',import.meta.url);
const read = path => fs.readFileSync(new URL(path,here),'utf8');
const {fragments} = JSON.parse(read('../../../packages/game-data/menu/speech.json'));
const {items,dressings} = JSON.parse(read('../../../packages/game-data/menu/catalog.json'));
const sections = {
  lead:['Openers','You have the menu in front of you. Start an order and leave your voice open for the dish.'],
  link:['Joining words','Keep this short and unstressed. Imagine saying the word that follows in the same breath.'],
  bridge:['Pauses & transitions','Find the next item on the menu as you speak. Leave a little lift for what follows.'],
  filler:['Thinking aloud','You’re scanning the menu. Let the sound fill a small pause, then move on.'],
  drink:['Drinks','Order one drink in your usual voice. Keep it easy and matter of fact.'],
  starter:['Starters','Picture ordering something to share before the main course.'],
  main:['Main courses','Name the dish clearly, as if you might add a side or change a topping.'],
  side:['Sides','You’re adding this to a main course. Keep the pace of the same order.'],
  temperature:['Temperatures','Answer a quick follow-up question about how you’d like it served.'],
  topping:['Toppings','Add a topping or make a change. Keep the emphasis light.'],
  dressing:['Dressings','You’ve picked a salad. Tell the server which dressing you’d like.'],
  extra:['Extra portions','Ask for a little more of this ingredient. Give “extra” a light stress.'],
  separate:['Served separately','Ask for this ingredient separately. Let “on the side” flow naturally.'],
  dessert:['Desserts','You’ve saved room for dessert. Sound pleased with your choice.'],
  close:['Sign-offs','Finish your order with a small, natural drop in pitch.'],
  aside:['Asides','You’re chatting with the person taking your order while you decide.'],
  joke:['Jokes','You’re joking with your server. Let the punchline land without forcing a laugh.'],
  request:['Table requests','You’re a guest speaking to a member of staff. Keep it casual and direct.'],
  seat:['Splitting the check','Speak one seat number as part of a group, without a long pause.'],
  reserve:['Reserve lines','These are backup reads for the game. Answer a serving preference in the same voice.']
};
const variants = new Set(['bridge.um','bridge.uh','bridge.um-and','bridge.uh-and','bridge.and','bridge.let-me-see','bridge.thought']);
const cues = {
  'bridge.no-extras':'Decline politely. This ends your thought.',
  'bridge.correction':'Catch yourself, then change your order without sounding flustered.',
  'bridge.for-me':'You’re taking your turn at a table of friends.',
  'lead.another':'Ask for a refill, with the drink name coming next.'
};
const kinds = new Map(items.map(i=>[i.fragmentId,i.kind]));
const temps = new Set(items.flatMap(i=>i.temperatureIds));
function section({id,kind}){
  const key = id.split('.')[1];
  if(kind==='bridge' && ['the','a','an','some'].includes(key))return 'link';
  if(kind==='item') return kinds.get(id) ?? 'main';
  if(kind==='temperature' && !temps.has(key)) return 'reserve';
  if(kind==='topping'){
    if(key.startsWith('extra-'))return 'extra';
    if(key.startsWith('side-'))return 'separate';
    if(dressings.includes(key))return 'dressing';
  }
  return kind;
}
const rows=[];
for(const [key,[group,guide]] of Object.entries(sections)){
  for(const row of fragments.filter(r=>section(r)===key)){
    const {id,text} = row;
    const count = variants.has(id)?3:1;
    for(let take=1;take<=count;take++){
      const note = count===1 ? (cues[id]||guide) : [
        'A short, natural hesitation. Keep it connected to the next phrase.',
        'Take a little longer, as if you’re still deciding.',
        'You just spotted your choice. Give it a brighter, quicker read.'
      ][take-1];
      const path='audio/'+id+'.'+String(take).padStart(2,'0')+'.wav';
      const [before,after]=context(row,take,items);
      assert(before && after && !/undefined/.test(before+after),id);
      rows.push({id,text,group,before,after,note,take,count,path,role:'Guest',joinMs:row.joinMs});
    }
  }
}
assert.equal(new Set(rows.map(r=>r.id)).size,fragments.length);
assert.equal(new Set(rows.map(r=>r.path)).size,rows.length);
const program=['archive.js','flac.js','cleanup.js','recorder.js','audition.js'].map(read).join('\n');
const html=read('studio.html').replace('/*LINE_DATA*/',()=>JSON.stringify(rows).replaceAll('<','\\u003c'))
  .replace('/*PROGRAM*/',()=>program);
const csv = Function(read('archive.js')+'\nreturn scriptCsv;')()(rows);
const out = new URL('../../../docs/voice/',here);
fs.mkdirSync(out,{recursive:true});
for(const [name,data] of [['RRO-Voice-Studio.html',html],['RRO-Voice-Script.csv',csv]]){
  const file = new URL(name,out);
  if(process.argv.includes('--check')) assert.equal(fs.readFileSync(file,'utf8').replaceAll('\r\n','\n'),data.replaceAll('\r\n','\n'),name+' is stale');
  else fs.writeFileSync(file,data);
  console.log(fileURLToPath(file));
}
console.log(fragments.length,'lines,',rows.length,'reads,',rows.reduce((n,r)=>n+r.text.split(/\s+/).length,0),'words');
