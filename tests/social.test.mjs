import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import test from "node:test";
import WebSocket from "ws";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {attachRealtime} from "../dist/server/realtime.js";

const reg=loadContent();
function setup(t,owned=false){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
  const tokens=new Map();
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  function hire(username,role="server"){
    const {account,sessionToken}=signup(db,reg,{username,email:username+"@example.invalid",displayName:username,password:randomUUID()});
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),account.characterId,house.id,house.region_id,role,Date.now());
    tokens.set(account,sessionToken);
    return account;
  }
  const cook=hire("AlexCook","cook"),host=hire("RobinHost","host-busser");
  if(owned)db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0 WHERE id=?").run(cook.characterId,house.id);
  const open=()=>live.openShift(house.id,owned?cook:null).id;
  const shift=open();
  const join=(who,role,id=shift)=>live.join(who,id,role?{kind:"employee",roleId:role}:{kind:"guest",partySize:1}).snapshot.social;
  join(cook,"cook");
  join(host,"host-busser");
  const inbox=(who,id=shift)=>live.view(live.snapshot(id),who.characterId).social;
  const command=(type,target,text,id=shift)=>({id:randomUUID(),type,shiftId:id,
    payload:{targetId:target.characterId,...(type==="social.dm"?{text}:{muted:text})}});
  const dm=(...args)=>command("social.dm",...args);
  const mute=(...args)=>command("social.mute",...args);
  const send=(who,cmd)=>live.handleCommand(who,cmd);
  const stop=()=>{live.stop();db.close();};
  return {db,live,open,shift,cook,host,hire,tokens,join,inbox,dm,mute,send,stop};
}

test("only the pair sees a DM, including guest players, with no leaked payload or duplicate on retry",async t=>{
  const {db,live,shift,cook,host,hire,tokens,join,dm,inbox,stop}=setup(t);
  const guest=hire("VisitingSue");
  join(guest);
  const server=createHttpServer(db,reg,live),realtime=attachRealtime(server,db,live);
  const sockets=[];
  t.after(async()=>{
    for(const s of sockets)s.close();
    await realtime.close();
    await new Promise(done=>server.close(done));
    stop();
  });
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  function read(s,expected){
    return new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>reject(Error("Missing "+expected)),4000);
      function received(bytes){
        const item=JSON.parse(bytes);
        if(item.type!==expected && item.type!=="error")return;
        clearTimeout(timer);
        s.off("message",received);
        if(item.error)reject(Error(item.error.message));
        else resolve(item);
      }
      s.on("message",received);
    });
  }
  for(const player of [cook,host,guest]){
    const s=new WebSocket("ws://127.0.0.1:"+server.address().port+"/v1/realtime");
    sockets.push(s);
    await once(s,"open");
    s.send(JSON.stringify({type:"auth",token:tokens.get(player)}));
    await read(s,"ready");
    s.send(JSON.stringify({type:"subscribe",shiftId:shift,compact:true}));
    assert.deepEqual((await read(s,"snapshot")).data.social,{messages:[],mutedIds:[]});
  }
  const text="Butter steak, no onion please!",cmd=dm(cook,"  "+text+"  ");
  cmd.payload.fromId=host.characterId;
  const reads=sockets.map(s=>read(s,"snapshot"));
  const receipt=read(sockets[2],"commands.ack");
  sockets[2].send(JSON.stringify({type:"commands",shiftId:shift,commands:[cmd,cmd]}));
  const {replies}=await receipt;
  assert.deepEqual(replies[0].result,{targetId:cook.characterId,sent:true});
  assert.deepEqual(replies[0],replies[1]);
  const [a,b,c]=await Promise.all(reads);
  assert.deepEqual(a.data.social,c.data.social);
  const [message]=c.data.social.messages;
  assert.deepEqual(c.data.social.messages,[{id:message.id,fromId:guest.characterId,fromName:guest.displayName,
    toId:cook.characterId,toName:cook.displayName,text,sentAt:Date.now()}]);
  assert.equal(JSON.stringify(b).includes(text),false);
  assert.deepEqual(b.data.social.messages,[]);
  assert.equal(JSON.stringify(live.snapshot(shift)).includes(text),false);
  assert.equal(JSON.stringify(db.prepare("SELECT * FROM command_log").all()).includes(text),false);
  live.leave(cook,shift);
  assert.equal(inbox(cook),undefined);
  assert.equal(inbox(guest).messages[0].toName,cook.displayName);
  assert.equal(join(cook,"cook").messages[0].id,message.id);
});

test("mute follows the character across shifts, remains private and can be changed after departure",t=>{
  const {db,live,shift,cook,host,open,join,dm,mute,inbox,send,stop}=setup(t,true);
  t.after(stop);
  assert.equal(live.snapshot(shift).shift.serviceMode,"prep");
  send(cook,dm(host,"Prep onions"));
  live.declareTraining(cook,{shiftId:shift});
  send(host,dm(cook,"Ready for training"));
  assert.equal(inbox(cook).messages.length,2);
  send(cook,mute(host,true));
  assert.deepEqual(inbox(cook).mutedIds,[host.characterId]);
  assert.deepEqual(inbox(host).mutedIds,[]);
  assert.throws(()=>send(cook,dm(host,"blocked")),{status:409});
  assert.throws(()=>send(host,dm(cook,"blocked")),{status:409});
  assert.equal(inbox(cook).messages.length,2);
  live.closeShift(shift);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM shift_inbox").get().n,0);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM command_log WHERE command_type LIKE 'social.%'").get().n,0);
  const next=open();
  join(host,"cook",next);
  assert.deepEqual(join(cook,"server",next),{mutedIds:[host.characterId],messages:[]});
  assert.throws(()=>send(host,dm(cook,"blocked",next)),{status:409});
  live.leave(host,next);
  assert.deepEqual(send(cook,mute(host,false,next)),{targetId:host.characterId,muted:false});
  assert.deepEqual(inbox(cook,next).mutedIds,[]);
  assert.throws(()=>send(cook,dm(host,"absent",next)),{status:409});
  join(host,"cook",next);
  send(host,dm(cook,"Hello again",next));
  assert.equal(inbox(cook,next).messages[0].text,"Hello again");
});

test("validate active participants, text, recipient scope and burst rate. Trim each inbox independently",t=>{
  const {live,shift,cook,host,hire,join,dm,mute,inbox,send,stop}=setup(t);
  t.after(stop);
  const guest=hire("PatVisitor");
  assert.equal(inbox(guest),undefined);
  assert.throws(()=>send(cook,dm(guest,"wrong shift")),{status:409});
  assert.throws(()=>send(guest,dm(cook,"not here")),{status:403});
  assert.throws(()=>send(cook,mute(guest,true)),{status:409});
  assert.throws(()=>send(cook,mute(host,"false")),{status:400});
  assert.throws(()=>send(cook,dm(cook,"hello")),{status:400});
  for(const bad of [null,[],{},42,"","  ","\u200B","a\nline","a\u0000b","a\u202Eb","X".repeat(241)])
    assert.throws(()=>send(cook,dm(host,bad)),{status:400});
  join(guest);
  const text="🍴".repeat(240);
  send(cook,dm(guest,text));
  for(let i=1;i<=30;i++){
    if(i%5===0){
      assert.throws(()=>send(cook,dm(guest,"too fast")),{status:429});
      t.mock.timers.tick(5000);
    }
    send(cook,dm(host,"Plate "+i));
  }
  assert.deepEqual(inbox(cook).messages.map(m=>m.text),Array.from({length:30},(_,i)=>"Plate "+(i+1)));
  assert.deepEqual(inbox(guest).messages.map(m=>m.text),[text]);
  assert.equal(inbox(host).messages.length,30);
  const packet=(account,cmd,ago)=>({account,commands:[{...cmd,issuedAt:Date.now()-ago,ageMs:ago}]});
  const [[blocked],[silenced]]=live.resolveFrame(shift,[packet(cook,dm(host,"late"),10),packet(host,mute(cook,true),100)]);
  assert.equal(blocked.error.status,409);
  assert.equal(silenced.result.muted,true);
});
