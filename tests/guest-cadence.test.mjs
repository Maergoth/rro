import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {runInNewContext} from "node:vm";
import {guestCadence} from "../dist/server/guest-cadence.js";
import {newPreferences,speechDuration,talk,judgeConversation} from "../dist/server/table-conversation.js";
import {compose,selection} from "../tools/menu/order.mjs";

const speech=JSON.parse(readFileSync("packages/game-data/menu/speech.json"));
const catalog=JSON.parse(readFileSync("packages/game-data/menu/catalog.json"));
const fragments=Object.fromEntries(speech.fragments.map(f=>[f.id,f]));
const choose=id=>selection(catalog.items.find(i=>i.id===id));

test("Menu Book preview samples use real guest phrases with the server's word joins and punchline timing",()=>{
  const js=readFileSync("tools/menu/directory.js","utf8");
  const preview=js.slice(js.indexOf("const samples="),js.indexOf("const narrow="));
  const groups=runInNewContext(preview+";Object.keys(samples).map(name=>[name,samplePhrases(name)])",{fragments});
  assert.equal(groups.length,4);
  for(const [name,segments] of groups){
    const line=segments.map(p=>p.prefix+p.word).join("");
    const timeline=guestCadence(line,"m1","restaurant",1);
    assert.equal(timeline.phraseGaps.length,segments.length,line);
    assert.equal(timeline.punchlineEndMs>0,name==="joke");
    if(name==="drink"){
      assert.equal(line,"Just the cola, thanks.");
      assert.deepEqual(timeline.phraseGaps,[60,60,timeline.pauseMs,0]);
    }
  }
});

test("Short links attach to their nouns across the studio, menu and live timing",()=>{
  const demo=compose(catalog,speech,{drink:choose("cola")},"m2");
  assert.equal(demo.text,"Just the cola, thanks.");
  assert.deepEqual(demo.phrases.map(p=>p.id),["lead.just","bridge.the","item.cola","close.thanks"]);
  for(const {id} of speech.voices){
    const line=guestCadence(demo.text,id,"a",1);
    assert.deepEqual(line.phraseGaps,[60,60,line.pauseMs,0]);
    for(const words of ["The cola","A cola","An espresso","Some fries"]){
      assert.deepEqual(guestCadence(words,id,"a",1).phraseGaps,[60,0]);
    }
  }
});

test("A punchline can trigger Laugh before the sign-off. Hesitation and ordinary asides cannot",()=>{
  const guestVoice=newPreferences("party","T3",["fries"],false,2);
  guestVoice.board={variations:{soda:"cola"},prices:{}};
  const context={guestVoice,drinkId:"soda",offeredDrinks:["soda"]};
  const task={activity_id:"server-contextual-greeting",phase_index:1,party_id:"party",id:""};
  const greeting=talk({...task,phase_index:0},context).conversation;
  assert.equal(speechDuration({...task,phase_index:0},context),greeting.readMs);
  assert.equal(greeting.line,"");
  assert.equal(greeting.laughAtMs,0);
  let jokes=0,asides=0,after=0,articles=0;
  const chatter=speech.fragments.filter(f=>f.kind==="aside");
  for(let i=0;i<600;i++){
    task.id="request-"+i;
    const {conversation:c,answer,modifier}=talk(task,context);
    assert.equal(speechDuration(task,context),c.readMs);
    assert.equal(c.choices[answer],"Cola");
    assert.match(c.line,/\bcola\b/i);
    assert(c.phraseGaps.length>0,c.line);
    if(/\bthe cola\b/i.test(c.line))articles++;
    const aside=chatter.find(f=>c.line.startsWith(f.text));
    if(aside){
      asides++;
      assert.equal(c.laughAtMs,0);
      assert(c.readMs>aside.lengthMs[c.voice]+fragments["item.cola"].lengthMs[c.voice]);
    }
    const joke=speech.fragments.find(f=>f.kind==="joke" && c.line.includes(f.text));
    if(!joke){assert.equal(c.laughAtMs,0);continue}
    jokes++;
    const end=c.line.indexOf(joke.text)+joke.text.length;
    const throughJoke=guestCadence(c.line.slice(0,end),c.voice,"party",c.speaker.seat-1);
    assert.equal(c.laughAtMs,throughJoke.readMs-370+100);
    if(end<c.line.length){after++;assert(c.laughAtMs<c.readMs-370)}
    const grade=ms=>judgeConversation(c,answer,modifier,[answer,modifier,ms],c.readMs+2000,0).modifier;
    assert.equal(grade(c.laughAtMs),grade(-1)+5);
    assert.equal(grade(c.laughAtMs-1),grade(-1));
    assert.equal(grade(c.laughAtMs+c.laughWindowMs),grade(-1));
    const retry=talk(task,{...context,voiceReplay:true}).conversation;
    assert.equal(retry.line,"");
    assert.equal(retry.laughAtMs,0);
    assert.deepEqual(retry.phraseGaps,[]);
  }
  assert(jokes && after && asides && articles);
});

test("All six cast members use measured audio lengths, including the longest matching clips",()=>{
  for(const {id} of speech.voices){
    const bytes=readFileSync("apps/client-godot/assets/sound/guests/"+id+".bank");
    const entries=JSON.parse(bytes.subarray(4,4+bytes.readUInt32LE()));
    for(const line of speech.fragments){
      const [text,,,duration]=entries[line.id];
      assert.equal(text,line.text);
      assert.equal(duration,line.lengthMs[id]);
      const result=guestCadence(text,id,"table",1);
      assert.deepEqual(result.phraseGaps,[0],line.id);
      assert.equal(result.readMs,duration+370,line.id);
    }
  }
});

test("A guest keeps their pauses on later courses and reconnect, with room for individual variation",()=>{
  const values=new Set();
  const first=compose(catalog,speech,{drink:choose("black-tea")},"f1");
  const next=compose(catalog,speech,{main:choose("house"),side:choose("fries")},"f1");
  for(let seat=1;seat<=16;seat++){
    const c=guestCadence(first.text,"f1","a",seat);
    assert.deepEqual(guestCadence(first.text,"f1","a",seat),c);
    assert.equal(guestCadence(next.text,"f1","a",seat).pauseMs,c.pauseMs);
    assert.ok(c.pauseMs>=500 && c.pauseMs<=2000);
    values.add(c.pauseMs);
    assert.equal(c.phraseGaps.length,first.phrases.length);
    assert.equal(c.phraseGaps.at(-1),0);
    assert.ok(c.phraseGaps.slice(0,-1).every(p=>p===c.pauseMs));
    assert.equal(c.readMs,first.phrases.reduce((ms,p,i)=>ms+fragments[p.id].lengthMs.f1+c.phraseGaps[i],370));
  }
  assert.ok(values.size>8);
  const fallback=guestCadence("A retired daily special","f1","a",1);
  assert.ok(fallback.readMs>0);
  assert.deepEqual(fallback.phraseGaps,[]);
  assert.equal(guestCadence("","f1","a",1).readMs,0);
});

test("The menu and server share a 1 second peak and no piled-up outliers",()=>{
  const {min,max,step,cdf,center}=speech.cadence;
  assert.deepEqual([min,max,step,center],[500,2000,10,1000]);
  const weights=cdf.map((p,i)=>p-(cdf[i-1]??0));
  assert.equal(weights.length,151);
  assert.equal(cdf.at(-1),1);
  assert.equal(weights.indexOf(Math.max(...weights))*step+min,center);
  assert.ok(weights.every((w,i)=>w>0 && (!i || (min+i*step<=center?w>weights[i-1]:w<weights[i-1]))));
  const html=readFileSync("tools/menu/directory.html","utf8");
  assert.ok(html.includes('id="pause" min="'+min+'" max="'+max+'" step="'+step+'" value="'+center+'"'));
});

test("A side needs no reminder, but a dressing can be served separately",()=>{
  for(const {id} of speech.voices){
    const main=choose("house");
    for(const {id:side} of catalog.items.filter(i=>i.kind==="side")){
      const order=compose(catalog,speech,{main,side:choose(side)},id);
      assert.doesNotMatch(order.text,/on the side/i);
    }
    const salad={...choose("salad"),toppings:["side-ranch"]};
    const request=compose(catalog,speech,{main,side:salad},id);
    assert.match(request.text,/ranch on the side/i);
    assert.equal(request.text.match(/on the side/ig).length,1);
  }
});

test("Actor banks vary repeated fillers, cache each take and fall back to the main reading",async()=>{
  const js=readFileSync("tools/menu/directory.js","utf8");
  const player=js.slice(js.indexOf("const banks=new Map()"),js.lastIndexOf("drawCatalog();"));
  const phrase=fragments["bridge.um"];
  const state={el:()=>({}),speech:{fragments:[phrase]},TextDecoder,decoded:0,packed:null};
  runInNewContext(player+`
    ctx={decodeAudioData(bytes){
      decoded++;
      const pitch=new Uint8Array(bytes)[0];
      if(!pitch)throw Error('Bad take');
      return pitch;
    }};
  `,state);
  function bank(alternate){
    const row=[phrase.text,0,4,400,1000];
    if(alternate!=null)row.push([[4,4]]);
    const header=Buffer.from(JSON.stringify({[phrase.id]:row}));
    const bytes=new Uint8Array(4+header.length+8);
    new DataView(bytes.buffer).setUint32(0,header.length,true);
    bytes.set(header,4);
    bytes.set([1,0,0,0,alternate||0,0,0,0],4+header.length);
    return state.parseBank(bytes.buffer);
  }
  const actor=bank(2);
  const first=await state.clip(actor,phrase);
  assert.equal(await state.clip(actor,phrase),3-first);
  assert.equal(await state.clip(actor,phrase),first);
  assert.equal(state.decoded,2);
  assert.equal(await state.clip(bank(),phrase),1);
  const damaged=bank(0);
  damaged.previous.set(phrase.id,0);
  assert.equal(await state.clip(damaged,phrase),1);
});

test("The live menu slider reschedules future words and leaves the speaking clip alone",async()=>{
  // Run the actual scheduler with a fake audio clock, without depending on
  // speakers, network requests or real delays in the test runner.
  const js=readFileSync("tools/menu/directory.js","utf8");
  const player=js.slice(js.indexOf("const banks=new Map()"),js.lastIndexOf("drawCatalog();"));
  const elements={pause:{value:1000},quote:{children:[],querySelector:()=>null}};
  const el=id=>elements[id]??={};
  const audio={currentTime:0,resume:async()=>{},createBufferSource:()=>({
    connect(){},start(t){this.startAt=t},stop(){this.stopped=true}
  })};
  const order=compose(catalog,speech,{drink:choose("soda")},"m1");
  const state={el,order,fragments,speech,requestAnimationFrame:()=>{},audio,packed:null,sample:"order"};
  runInNewContext(player+';ctx=audio; bankFor=async()=>({});clip=async()=>({duration:1});globalThis.pending=()=>sources.slice();',
    Object.assign(state,{voice:"m1"}));
  await el("play").onclick();
  const starts=state.pending();
  assert.equal(starts.length,3);
  audio.currentTime=.5;
  el("pause").value=2000;
  el("pause").oninput();
  const slow=state.pending();
  assert.equal(slow[0],starts[0]);
  assert.equal(starts[0].stopped,undefined);
  assert.ok(starts[1].stopped && slow[1].startAt>starts[1].startAt);
  assert.equal(el("pauseValue").value,"2000 ms");
  el("pause").value=500;
  el("pause").oninput();
  assert.equal(state.pending()[1].startAt,starts[0].startAt+1.5);
  await el("play").onclick();
  assert.equal(state.pending().length,0);
});
