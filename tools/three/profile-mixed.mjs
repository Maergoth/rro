// Run after compiling the server. Uses disposable accounts and a private database.
// Advance game time manually. Measures work per simulated second, not WAN latency.
import {prepareMixed} from "./mixed-fixture.mjs";
import {authenticateSession} from "../../dist/server/auth.js";
import {mock} from "node:test";
import {strict as assert} from "node:assert";
import {mkdirSync} from "node:fs";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";
import {snapshotPacket,snapshotBytes} from "../../dist/server/realtime.js";
import {capacity} from "../../dist/server/capacity.js";
import {serverTiming} from "../../dist/server/server-timing.js";
import {homeVisit} from "../../dist/server/home-visits.js";
import {commute} from "../../dist/server/commute.js";

const ticks=Number(process.argv[2]??30);
assert.ok(Number.isSafeInteger(ticks)&&ticks>0&&ticks<=1800);
mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
const stats={};
function add(key,value){
  (stats[key]??=[]).push(value);
}
function summarize(a){
  a.sort((x,y)=>x-y);
  const at=p=>+a[Math.ceil(a.length*p)-1].toFixed(2);
  return {avg:+(a.reduce((s,v)=>s+v,0)/a.length).toFixed(2),median:at(.5),p95:at(.95),max:at(1)};
}
try{
  const {regionId,rooms,homes,cars,heartbeat}=prepareMixed(db,reg,live,ms=>mock.timers.tick(ms));
  let raw,packed,cost,deliveries;
  live.on("error",err=>{throw err;});
  live.on("snapshot",(shift,snapshot)=>{
    const floors=new Map();
    const room=rooms.get(shift);
    room.traffic.refresh(snapshot);
    for(const socket of room.viewers){
      const state=room.traffic.project(socket,live.view(snapshot,socket.account.characterId),true);
      const bytes=serverTiming.encode(snapshotPacket(socket,state,floors));
      const start=performance.now();
      const compressed=snapshotBytes(bytes);
      cost+=performance.now()-start;
      raw+=Buffer.byteLength(bytes);
      packed+=Buffer.byteLength(compressed);
      deliveries++;
    }
  });
  mkdirSync("run/diagnostics",{recursive:true});
  serverTiming.enable("run/diagnostics/mixed-hitches.jsonl");
  for(let i=-1;i<ticks;i++){
    mock.timers.tick(1000);
    if(i%30===0)heartbeat();
    raw=packed=cost=deliveries=0;
    const start=performance.now();
    live.tick();
    const tick=performance.now()-start;
    assert.equal(deliveries,60);
    let http=0;
    for(const {id,sessionId,sessionToken,body} of homes){
      for(let j=0;j<5;j++){
        authenticateSession(db,sessionToken);
        body.yaw+=.03;
        http+=Buffer.byteLength(JSON.stringify(homeVisit(db,id,sessionId,body)));
      }
    }
    // Four drivers cross a 160 m streaming boundary each second at ~72 mph.
    for(let j=0;j<4;j++){
      const {id,sessionToken}=cars[(i+1)%5*4+j];
      authenticateSession(db,sessionToken);
      http+=Buffer.byteLength(JSON.stringify(commute(db,id,{action:"chunks",regionId,x:100+(i+1)%4*160,z:100+160*j})));
    }
    if(i<0){capacity.sample(db,1);continue;}
    add("tickBeforeCompressionMs",tick-cost);
    add("gzipMs",cost);
    add("tickWithGzipMs",tick);
    add("httpMs",performance.now()-start-tick);
    add("rawBytesPerSecond",raw);
    add("compressedBytesPerSecond",packed);
    add("httpBytesPerSecond",http);
    add("residentMiB",process.memoryUsage().rss/1048576);
  }
  console.log(JSON.stringify(Object.fromEntries(Object.entries(stats).map(([k,a])=>[k,summarize(a)])),null,2));
  console.log(JSON.stringify(capacity.sample(db,1).tick));
} finally {live.stop();db.close();mock.timers.reset();}
