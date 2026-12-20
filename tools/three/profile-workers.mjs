// Offline comparison. Never bind a socket or let a worker write to SQLite.
// The parent provides exactly one authorized generation at a time. A room
// worker owns the immutable sight-line and filtered packet work for its rooms.
import assert from "node:assert/strict";
import {once} from "node:events";
import {mkdirSync,writeFileSync} from "node:fs";
import {promisify} from "node:util";
import {gzip,gunzipSync} from "node:zlib";
import {Worker,parentPort} from "node:worker_threads";
import {setImmediate as yieldIO} from "node:timers/promises";
import {StaffPackets} from "../../dist/server/staff-packets.js";
import {occupants,sightLines} from "../../dist/server/room-traffic.js";

const compress=promisify(gzip);
const round=n=>Math.round(n*100)/100;
const ms=()=>performance.now();
function samples(values){
  const stat=p=>round(values[Math.ceil(p*values.length)-1]);
  values.sort((a,b)=>a-b);
  return {median:stat(.5),p95:stat(.95),max:stat(1)};
}
function encode(views){
  const staff=new StaffPackets();
  return views.map(view=>staff.encode(view,2*1024*1024));
}
function visibility(people){
  return Array.from(sightLines(people),([key,ids])=>[key,ids]);
}
if(parentPort){
  parentPort.on("message",({generation,index,views,people})=>{
    const began=ms(),lines=people?visibility(people):null;
    const packets=encode(views).map(packet=>{
      // Transfer an owned allocation. Node Buffer pools may contain other
      // recipients and must not be sent as an entire shared backing buffer.
      const bytes=typeof packet==="string"?Buffer.from(packet):packet;
      return new Uint8Array(bytes);
    });
    parentPort.postMessage({generation,index,began,done:ms(),packets,lines},packets.map(p=>p.buffer));
  });
  parentPort.postMessage("ready");
}else await profile();

async function trial(jobs,iterations,workers,rooms=false){
  const mode=workers===0?"inline":workers===-1?"async gzip":rooms?"room":"encode";
  const clients=Array.from({length:Math.max(0,workers)},()=>new Worker(new URL(import.meta.url)));
  const measure={batchMs:[],gatewayMs:[],dispatchMs:[],queueMs:[],workMs:[],returnMs:[],bytes:[]};
  let generation=-1;
  const sample=(key,n)=>{if(generation>=0)measure[key].push(n);};
  const before=process.memoryUsage().rss;
  try{
    await Promise.all(clients.map(worker=>once(worker,"message",{signal:AbortSignal.timeout(10000)})));
    const readyRSS=process.memoryUsage().rss;
    const expected=jobs.map(({views,people})=>({lines:visibility(people),views:JSON.parse(JSON.stringify(views))}));
    let cpu;
    for(generation=-2;generation<iterations;generation++){
      if(!generation)cpu=process.cpuUsage();
      await yieldIO();
      const begin=ms(),results=[];
      let gateway=0;
      async function run(index,worker){
        const {views,people}=jobs[index],start=ms();
        const lines=rooms?null:visibility(people);
        if(worker){
          const reply=once(worker,"message",{signal:AbortSignal.timeout(5000)});
          const dispatch=ms();
          worker.postMessage({generation,index,views,people:rooms?people:null});
          const sent=ms();
          gateway+=sent-start;
          sample("dispatchMs",sent-dispatch);
          const [answer]=await reply;
          assert.equal(answer.generation,generation);
          assert.equal(answer.index,index);
          sample("queueMs",answer.began-sent);
          sample("workMs",answer.done-answer.began);
          sample("returnMs",ms()-answer.done);
          results[index]={packets:answer.packets,lines:answer.lines??lines};
        }else if(workers===-1){
          const pending=views.map(data=>compress(JSON.stringify({type:"snapshot",data}),{level:1}));
          gateway+=ms()-start;
          results[index]={packets:await Promise.all(pending),lines};
        }else{
          results[index]={packets:encode(views),lines};
          gateway+=ms()-start;
        }
      }
      if(clients.length){
        // One outstanding job per worker. Room ownership is stable across
        // generations, while the encoder takes the next available job.
        let next=0;
        await Promise.all(clients.map(async(worker,w)=>{
          for(let i=rooms?w:next++;i<jobs.length;i=rooms?i+workers:next++)await run(i,worker);
        }));
      }else if(!workers){
        for(let i=0;i<jobs.length;i++)await run(i);
      }else await Promise.all(jobs.map((_,i)=>run(i)));
      sample("gatewayMs",gateway);
      sample("batchMs",ms()-begin);
      sample("bytes",results.reduce((n,r)=>n+r.packets.reduce((k,p)=>k+p.length,0),0));
      if(generation===-2){
        for(const [i,{packets,lines}] of results.entries()){
          assert.deepEqual(lines,expected[i].lines);
          assert.equal(packets.length,expected[i].views.length);
          for(const [k,packet] of packets.entries()){
            const data=packet[0]===31?gunzipSync(packet):Buffer.from(packet);
            assert.deepEqual(JSON.parse(data),{type:"snapshot",data:expected[i].views[k]});
          }
        }
      }
    }
    const used=process.cpuUsage(cpu);
    return {mode,workers:clients.length,cpuMsPerBatch:round((used.system+used.user)/1000/iterations),
      rssDeltaMiB:round((readyRSS-before)/1048576),
      ...Object.fromEntries(Object.entries(measure).filter(([,list])=>list.length).map(([k,list])=>[k,samples(list)]))};
  }finally{
    await Promise.all(clients.map(worker=>worker.terminate()));
  }
}

async function profile(){
  const iterations=Number(process.argv[2]??25);
  assert.ok(Number.isInteger(iterations) && iterations>0 && iterations<=500);
  const {prepareMixed}=await import("./mixed-fixture.mjs");
  const {loadContent}=await import("../../dist/server/content.js");
  const {createDatabase,transaction}=await import("../../dist/server/database.js");
  const {LiveService}=await import("../../dist/server/live-service.js");
  const {snapshotPacket}=await import("../../dist/server/realtime.js");
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  try{
    const {rooms}=prepareMixed(db,reg,live);
    const captures=[],jobs=[];
    live.on("error",error=>{throw error;});
    live.on("snapshot",(id,frame)=>{
      const room=rooms.get(id),floors=new Map();
      room.traffic.refresh(frame);
      const views=room.viewers.map(socket=>{
        const view=room.traffic.project(socket,live.view(frame,socket.account.characterId),true);
        return snapshotPacket(socket,view,floors).data;
      });
      jobs.push({views,people:occupants(frame)});
    });
    for(let i=0;i<4;i++){
      jobs.length=0;
      const start=ms();
      for(const id of rooms.keys())transaction(db,()=>live.emitSnapshot(id));
      if(i)captures.push(ms()-start);
    }
    assert.equal(jobs.length,rooms.size);
    const report={iterations,rooms:jobs.length,employees:jobs.reduce((n,r)=>n+r.views.length,0),
      captureAndProjectionMs:samples(captures),trials:[]};
    for(const [workers,owned] of [[0],[-1],[1],[2],[4],[8],[1,true],[2,true],[4,true]]){
      const result=await trial(jobs,iterations,workers,owned);
      report.trials.push(result);
      console.log(JSON.stringify(result));
    }
    mkdirSync("run/diagnostics",{recursive:true});
    const path="run/diagnostics/worker-trials-"+Date.now()+".json";
    writeFileSync(path,JSON.stringify(report,null,2)+"\n");
    console.log(path);
  }finally{live.stop();db.close();}
}
