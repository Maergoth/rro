import {once} from "node:events";
import {randomUUID} from "node:crypto";
import {setTimeout as delay} from "node:timers/promises";
import assert from "node:assert/strict";
import WebSocket from "ws";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {attachRealtime} from "../dist/server/realtime.js";
import {signup} from "../dist/server/auth.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {ServiceAfterPrep} from "./serving.mjs";

const reg=loadContent(),region="us-mid-atlantic";

function receive(socket,expected){
  return new Promise((resolve,reject)=>{
    function done(err,data){
      clearTimeout(timer);
      socket.off("message",read);
      socket.off("close",closed);
      if(err)reject(err);else resolve(data);
    }
    const timer=setTimeout(()=>done(Error("No "+expected+" from the test world")),10000);
    function closed(code){done(Error("Socket closed before "+expected+" ("+code+")"));}
    function read(bytes){
      const result=JSON.parse(bytes);
      if(result.type==="error")return done(Error(result.error.message));
      if(result.type===expected)done(null,result);
    }
    socket.on("message",read);
    socket.on("close",closed);
  });
}

// Keep the world clock deterministic, but send actual packets over loopback.
// The world is deliberately not ticking in the background. Each test drives
// its own NPC work, deadlines, positions and rare service incidents.
export async function rush(t,{npc=false}={}){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,23)});
  const tick=ms=>t.mock.timers.tick(ms);
  const db=createDatabase(":memory:",reg);
  const live=new ServiceAfterPrep(db,reg,10,5,false,true,true);
  const control={token:randomUUID(),shutdown:()=>assert.fail("Unexpected shutdown")};
  const host=createHttpServer(db,reg,live,control);
  const realtime=attachRealtime(host,db,live),sockets=new Set();
  t.after(async()=>{
    for(const socket of sockets)socket.terminate();
    await realtime.close();
    await new Promise(resolve=>host.close(resolve));
    live.stop();db.close();
  });
  host.listen(0,"127.0.0.1");
  await once(host,"listening");
  const addr="127.0.0.1:"+host.address().port;
  async function request(path,body,headers={},status=200){
    const response=await fetch("http://"+addr+"/v1/"+path,{method:body?"POST":"GET",
      body:JSON.stringify(body),headers:{"content-type":"application/json",...headers},signal:AbortSignal.timeout(10000)});
    const result=await response.json();
    assert.equal(response.status,status,path+" "+(result.error?.message??""));
    return result;
  }
  const panel=(path,body)=>request("local-admin/"+path,body,{"x-rro-control-token":control.token});
  let house,shiftId;
  function player(name,role="server"){
    const password=randomUUID()+"2A";
    const {account,sessionToken}=signup(db,reg,{username:name,email:name+"@example.invalid",displayName:name,password});
    const {characterId:id}=account;
    if(!house && npc)house=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 AND region_id=? ORDER BY id LIMIT 1")
      .get(region).id;
    if(house){
      const workplace=role?house:live.listRestaurants(region).find(r=>r.isNpc).id;
      db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
        .run(randomUUID(),id,workplace,region,role??"server",Date.now());
    }else{
      house=foundRestaurant(db,reg,account,{name:"Market Kitchen",regionId:region,finance:true}).id;
      db.prepare("INSERT OR REPLACE INTO restaurant_menus(restaurant_id,mains_json) VALUES(?,?)")
        .run(house,'["house","special","tasting"]');
    }
    if(!shiftId)shiftId=live.openShift(house,account).id;
    let socket,token=sessionToken;
    const http=(suffix,body,status)=>request("shifts/"+shiftId+"/"+suffix,body,{authorization:"Bearer "+token},status);
    async function login(status=200){
      const data=await request("auth/login",{login:name,password},{},status);
      if(status===200)token=data.sessionToken;
      return data;
    }
    async function join(partySize=1){
      const entry=await http("join",role?{kind:"employee",roleId:role}:{kind:"guest",partySize});
      socket=new WebSocket("ws://"+addr+"/v1/realtime");
      sockets.add(socket);
      await once(socket,"open");
      const post=async(message,expected)=>{
        const receipt=receive(socket,expected);
        socket.send(JSON.stringify(message));
        return receipt;
      };
      const ready=await post({type:"auth",token,clocked:true,quickActions:true},"ready");
      assert.equal(ready.account.characterId,id);
      const baseline=await post({type:"subscribe",shiftId},"snapshot");
      assert.equal(baseline.data.shift.id,shiftId);
      return entry;
    }
    async function disconnect(abrupt=false){
      const done=once(socket,"close");
      if(abrupt)socket.terminate();else socket.close();
      await done;
      const active=()=>db.prepare("SELECT 1 FROM shift_presences WHERE service_shift_id=? AND character_id=? AND left_at IS NULL").get(shiftId,id);
      for(let n=0;n<200&&active();n++)await delay(10);
      assert.ok(!active(),"Station released after disconnect");
    }
    function place(objectId){
      const point=live.snapshot(shiftId).layout.interactionPoints[objectId]?.[0];
      assert.ok(point,"Missing work point "+objectId);
      db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
        .run(point.x,point.y,shiftId,id);
    }
    async function input(type,payload,key=randomUUID()){
      const sentAt=Date.now();
      const receipt=receive(socket,"commands.ack");
      socket.send(JSON.stringify({type:"commands",shiftId,sentAt,
        commands:[{id:key,shiftId,type,payload,issuedAt:sentAt}]}));
      const {replies:[response]}=await receipt;
      assert.equal(response.commandId,key);
      return response;
    }
    async function act(type,payload,key){
      const result=await input(type,payload,key);
      assert.ok(!result.error,type+": "+result.error?.message);
      return result.result;
    }
    // Drop the client after the command commits, before its ack is delivered.
    async function loseAck(type,payload,key,committed){
      let dropped;
      const cut=()=>{
        if(!dropped && committed())dropped=disconnect(true);
      };
      live.on("snapshot",cut);
      try{
        await assert.rejects(input(type,payload,key),/Socket closed before commands.ack/);
        assert.ok(dropped);
        await dropped;
      }finally{live.off("snapshot",cut);}
    }
    return {id,account,join,disconnect,http,login,input,act,place,loseAck,frame:()=>http("snapshot"),
      bootstrap:()=>request("bootstrap",undefined,{authorization:"Bearer "+token}),
      next:()=>receive(socket,"snapshot"),kicked:()=>once(socket,"close",{signal:AbortSignal.timeout(10000)})};
  }
  const lead=player("RiverServer");
  function reopen(){
    live.closeShift(shiftId);
    shiftId=live.openShift(house,lead.account).id;
  }
  const task=id=>db.prepare("SELECT * FROM service_tasks WHERE id=?").get(id);
  // Finish supporting stations only. The work under test always goes
  // through the ordinary input queue and authenticated client views.
  function coworker(party,expected){
    const job=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND state='open' AND activity_id=? ORDER BY rowid LIMIT 1")
      .get(party,expected);
    assert.ok(job,"No open "+expected);
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),job.id);
    live.finishTask(job,reg.activityById.get(job.activity_id),null,93);
  }
  return {db,live,lead,house,reg,tick,player,panel,reopen,task,coworker,get shift(){return shiftId;}};
}
