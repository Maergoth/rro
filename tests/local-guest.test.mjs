import test from "node:test";
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdtempSync,readFileSync,rmdirSync,unlinkSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join,resolve} from "node:path";
import {guestCadence,registerLocalGuest} from "../dist/server/guest-cadence.js";
import {newPreferences,talk} from "../dist/server/table-conversation.js";

// The bundled bank uses the same format. CI never needs an actor's files.
const bank="apps/client-godot/assets/sound/guests/m1.bank";
const request={activity_id:"server-contextual-greeting",phase_index:1,party_id:"local-example",id:"voice-drink"};
function table(count){
  const guestVoice=newPreferences(request.party_id,"T2",["fries"],false,count);
  return {guestVoice,drinkId:"soda",offeredDrinks:["soda"],menuId:"house",offeredMains:["house"]};
}

test("One local drinks guest per party keeps their voice through the meal without changing saved preferences",()=>{
  const ordinary=table(4);
  const {conversation:before}=talk(request,ordinary);
  assert.notEqual(before.voice,"local");
  assert.equal(registerLocalGuest(bank),true);
  for(const count of [1,2,4,8,16]){
    const context=table(count);
    const person=context.guestVoice,stored=JSON.stringify(context);
    const {conversation:first}=talk(request,context);
    assert.equal(first.voice,"local");
    assert.equal(first.stockVoice,person.speakers[person.positions.drink]);
    assert.equal(first.speaker.seat,person.positions.drink+1);
    assert.deepEqual(talk(request,JSON.parse(stored)).conversation,first);
    assert.equal(JSON.stringify(context),stored);
    assert.equal(talk(request,{...context,voiceReplay:true}).conversation.line,"");
    for(let i=0;i<count;i++){
      person.positions.main=i;
      const {conversation:next}=talk({...request,activity_id:"server-seat-order",phase_index:0},context);
      assert.equal(next.voice,i===person.positions.drink?"local":person.speakers[i]);
      assert.equal(next.speaker.seat,i+1);
    }
  }
  const speech=JSON.parse(readFileSync("packages/game-data/menu/speech.json"));
  for(const phrase of speech.fragments){
    assert.deepEqual(guestCadence(phrase.text,"local","table",0),guestCadence(phrase.text,"m1","table",0));
  }
  const line="Just the cola, thanks.";
  const timing=guestCadence(line,"local","table",0);
  assert.deepEqual(timing.phraseGaps,[60,60,timing.pauseMs,0]);
  assert.deepEqual(timing,guestCadence(line,"m1","table",0));
  assert.equal(registerLocalGuest(""),false);
  assert.deepEqual(talk(request,ordinary).conversation,before);
});

test("Missing, truncated, stale or mistimed banks revert the whole cast to stock",t=>{
  const folder=mkdtempSync(join(tmpdir(),"rro-voice-"));
  const file=join(folder,"temporary.bank");
  t.after(()=>{unlinkSync(file);rmdirSync(folder);});
  const data=readFileSync(bank),start=4+data.readUInt32LE();
  const reject=bytes=>{
    writeFileSync(file,bytes);
    assert.equal(registerLocalGuest(file),false);
    assert.notEqual(talk(request,table(2)).conversation.voice,"local");
  };
  reject(Buffer.from([1,2,3,4]));
  reject(data.subarray(0,data.length-1));
  for(const change of [
    rows=>delete rows["bridge.the"],
    rows=>rows["bridge.the"][0]="something else",
    rows=>rows["bridge.the"][3]+=125,
    rows=>rows["bridge.the"].push([[0,10000]])
  ]){
    const rows=JSON.parse(data.subarray(4,start));
    change(rows);
    const header=Buffer.from(JSON.stringify(rows));
    const size=Buffer.alloc(4);
    size.writeUInt32LE(header.length);
    reject(Buffer.concat([size,header,data.subarray(start)]));
  }
});

const {GODOT,RRO_LOCAL_GUEST_BANK}=process.env;
test("Private bank decodes in Godot and matches the actual order timer and tablemates",
  {skip:!GODOT || !RRO_LOCAL_GUEST_BANK},()=>{
    const path=resolve(RRO_LOCAL_GUEST_BANK);
    assert.ok(registerLocalGuest(path));
    const context=table(4);
    const {conversation}=talk(request,context);
    assert.equal(conversation.voice,"local");
    const payload={party:request.party_id,conversation};
    const game=spawnSync(GODOT,["--headless","--audio-driver","Dummy","--path","apps/client-godot",
      "--script","../../tools/three/check-local-guest.gd"],{encoding:"utf8",windowsHide:true,timeout:30000,
      env:{...process.env,RRO_LOCAL_GUEST_BANK:path,RRO_CHECK_LOCAL_ORDER:JSON.stringify(payload)}});
    assert.ifError(game.error);
    assert.equal(game.status,0,game.stdout+game.stderr);
    assert.doesNotMatch(game.stderr,/SCRIPT ERROR/);
    assert.match(game.stdout,/Local guest verified/);
    console.log(game.stdout.trim().split("\n").at(-1));
  });
