// node tools/three/profile-soak.mjs [seconds] [one way latency in ms]
// Generates its own world and loopback traffic. The client process never
// accepts a server URL, save path, session token or destination from the CLI.
import assert from "node:assert/strict";
import {fork} from "node:child_process";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,appendFileSync,readdirSync,statSync,rmSync} from "node:fs";
import {join} from "node:path";
import {fileURLToPath} from "node:url";
import {setTimeout as sleep} from "node:timers/promises";
import {gunzipSync} from "node:zlib";
import WebSocket from "ws";

const round=n=>Math.round(100*n)/100;
function describe(a){
  a.sort((a,b)=>a-b);
  const get=p=>round(a[Math.ceil(p*a.length)-1]??0);
  return {n:a.length,p50:get(.5),p95:get(.95),p99:get(.99),max:get(1)};
}

async function exercise({port,workers,visitors,homes,cars,regionId,seconds,delay}){
  const base="127.0.0.1:"+port;
  const measurements={},pending=new Map(),sockets=new Set(),failures=[];
  const measure=(key,value)=>(measurements[key]??=[]).push(value);
  let requestNo=0,started=false,closing=false,pairs=0,paid=0,bytes=0,slowFrames=0;
  function track(error){if(failures.length<8)failures.push(String(error));}
  async function post(c,path,body){
    const start=performance.now();
    await sleep(delay);
    const reply=await fetch("http://"+base+"/v1/"+path,{method:"POST",
      headers:{"content-type":"application/json",authorization:"Bearer "+c.sessionToken},
      body:JSON.stringify(body),signal:AbortSignal.timeout(6000)});
    const data=await reply.json();
    if(!reply.ok)throw Error(path+" HTTP "+reply.status+" "+data.message);
    await sleep(delay);
    measure("httpMs",performance.now()-start);
    return data;
  }
  function send(ws,message){
    if(ws.readyState===WebSocket.OPEN)ws.send(JSON.stringify(message));
  }
  function connect(c){
    const ws=new WebSocket("ws://"+base+"/v1/realtime");
    const {shiftId}=c;
    sockets.add(ws);
    let ready=false,common=false;
    return new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>reject(Error("subscription timeout")),8000);
      ws.on("close",()=>{sockets.delete(ws);if(!closing && !ws.intentional)track("unexpected close");});
      ws.on("error",err=>{if(!closing)track(err.message);});
      ws.on("open",()=>send(ws,{type:"auth",token:c.sessionToken,clocked:true,quickActions:true,look:true,lookBatch:true,clientSentMs:Date.now()}));
      ws.on("message",(buffer,binary)=>{
        if(ws.discard)return;
        if(started)bytes+=buffer.length;
        const packet=JSON.parse(binary?gunzipSync(buffer):buffer);
        if(common && packet.type!=="diner")track("interleaved private frame");
        if(packet.type==="ready"){
          assert.equal(packet.account.characterId,c.id);
          send(ws,{type:"subscribe",shiftId,compact:true,liveLayout:true,gzip:true,roster:true,poseKeys:true,dining:true,diningRows:true,visitMenu:true});
        }else if(packet.type==="dining"){
          if(packet.data.social || packet.data.visit)track("private view in public frame");
          common=packet.data.serverTime;
        }else if(packet.type==="diner" || packet.type==="snapshot"){
          if(packet.type==="diner"){
            if(common!==packet.serverTime || packet.shiftId!==shiftId)track("unpaired update");
            common=false;
            if(started)pairs++;
          }
          const visit=packet.data.visit;
          if(visit && visit.partyId!==c.party)track("misdelivered visit");
          if(visit?.menu)c.menu=visit.menu;
          if(visit?.takingOrder && visit.stage==="drink" && !c.choice){
            const item=c.menu?.find(item=>item.course==="drink" && item.priceCents>0);
            if(item)c.choice={payload:{course:"drink",partyId:c.party,revision:visit.revision,id:item.id},cost:item.priceCents};
          }
          if(ready && started){
            if(c.slow)slowFrames++;
            measure(c.slow?"slowReaderAgeMs":"snapshotAgeMs",Date.now()-(packet.serverTime??packet.data.serverTime)+delay);
          }
          if(!ready){
            c.seq=packet.data.presences?.find(p=>p.characterId===c.id)?.moveSeq??0;
            clearTimeout(timer);ready=true;resolve(ws);
          }
        }else if(packet.type==="commands.ack"){
          for(const {commandId,error,result} of packet.replies){
            const record=pending.get(commandId);
            if(!record || error){track(error?.message??"unexpected receipt");continue;}
            if(record.type==="guest.course"){
              if(result.costCents!==c.choice.cost)track("wrong charge");
              paid++;
            }
            if(record.type==="lighting.set" && result.lightLevel!==record.payload.level)track("switch mismatch");
            if(record.type==="move" && result.moveSeq!==record.payload.seq)track("movement mismatch");
            const family=record.type==="move"?"movement":"click";
            measure(family+"Ms",performance.now()-record.start+delay);
            // The normal action windows deliberately hold inputs. Distinguish
            // server arrival-to-receipt time from work beyond that deadline.
            if(Number.isFinite(packet.serverMs))measure(family+"HostMs",packet.serverMs);
            if(Number.isFinite(packet.overrunMs))measure(family+"OverrunMs",packet.overrunMs);
            pending.delete(commandId);
          }
        }else if(packet.type==="error")track(packet.error?.message);
      });
    });
  }
  const all=[...workers,...visitors];
  const payer=visitors[0],slow=visitors.at(-1);
  for(let i=0;i<all.length;i+=5)await Promise.all(all.slice(i,i+5).map(async c=>{c.ws=await connect(c);}));
  const replacement=await connect(payer);
  function action(c,type,payload,id=String(++requestNo)){
    const now=Date.now(),ws=c.ws;
    pending.set(id,{start:performance.now(),type,payload});
    setTimeout(()=>send(ws,{type:"commands",shiftId:c.shiftId,sentAt:now,
      commands:[{id,type,issuedAt:now,shiftId:c.shiftId,payload}]}),delay);
  }
  process.send("ready");
  await once(process,"message");
  started=true;
  const start=performance.now();
  const tasks=new Set();
  function run(job){
    const work=job.catch(track).finally(()=>tasks.delete(work));
    tasks.add(work);
  }
  async function reconnect(c){
    const then=performance.now();
    c.away=true;
    const ws=c.ws;
    ws.intentional=true;
    const done=once(ws,"close");
    ws.close();
    await done;
    await post(c,"shifts/"+c.shiftId+"/join",{kind:"employee",roleId:c.roleId});
    c.ws=await connect(c);
    c.away=false;
    measure("reconnectMs",performance.now()-then);
  }
  async function pay(){
    const limit=performance.now()+6000;
    while(!payer.choice && performance.now()<limit)await sleep(50);
    assert.ok(payer.choice,"waiter never took the order");
    // Simulate losing the original connection before its purchase receipt
    // reaches the player. The replacement must see the very same receipt.
    const original=payer.ws;
    original.discard=true;
    original.pause();
    action(payer,"guest.course",payer.choice.payload,"drink");
    await sleep(700+delay);
    original.intentional=true;
    original.terminate();
    payer.ws=replacement;
    action(payer,"guest.course",payer.choice.payload,"drink");
  }
  run(pay());
  let step=0;
  while(performance.now()-start<seconds*1000 && !failures.length){
    const tick=step++;
    if(tick%100===5){
      slow.ws.pause();
      run(sleep(5000).then(()=>slow.ws.resume()));
    }
    if(tick%75===30 && performance.now()-start<seconds*1000-2000){
      // Re-admit staff from multiple restaurants while the others move.
      for(let i=1;i<=4;i++)run(reconnect(workers[i*6+3]));
    }
    for(const [index,c] of workers.entries()){
      if(c.away)continue;
      send(c.ws,{type:"look",shiftId:c.shiftId,yaw:Math.sin((tick+index)*.1),pitch:0});
      // A real, acknowledged click with proximity checks and a database
      // mutation. Keep it separate from the dropped charge and movement.
      if(c.switch && tick%50===index/6*5 && tick<seconds*10-5)action(c,"lighting.set",{level:Math.floor(tick/50)%3});
      if(c.waiter || tick%10!==index%10 || tick>=seconds*10-15)continue;
      if(index%6===3 && index<30 && tick%75>=16 && tick%75<31)continue;
      const sign=(index+Math.floor(tick/10))%2?1:-1;
      c.seq+=60;
      action(c,"move",{seq:c.seq,runs:c.switch?[[0,0,60]]:[[sign,0,6],[-sign,0,6],[0,0,48]]});
    }
    for(const [index,c] of homes.entries())if(index%2===tick%2 && !c.pending){
      c.body.yaw+=.03;c.pending=true;
      run(post(c,"housing/visits",c.body).finally(()=>{c.pending=false;}));
    }
    if(tick%5===0)for(const c of cars.slice(tick/5%10*2,tick/5%10*2+2)){
      run(post(c,"commute",{action:"chunks",regionId,x:100+(tick/5%4)*160,z:100+(tick/5%3)*160}));
    }
    await sleep(Math.max(1,start+step*100-performance.now()));
  }
  await Promise.all(tasks);
  await sleep(450+delay);
  const report={failed:failures,pending:pending.size,pairs,slowFrames,paid,cost:payer.choice?.cost,bytes,
    ...Object.fromEntries(Object.entries(measurements).map(([name,values])=>[name,describe(values)]))};
  closing=true;
  process.send(report);
  await once(process,"message");
  for(const ws of sockets)ws.terminate();
}

async function session(seconds,delay,prefix){
  const {createDatabase}=await import("../../dist/server/database.js");
  const {loadContent}=await import("../../dist/server/content.js");
  const {LiveService}=await import("../../dist/server/live-service.js");
  const {beginVisit}=await import("../../dist/server/dining-visit.js");
  const {getFurnitureEffects}=await import("../../dist/server/layout-service.js");
  const {createHttpServer}=await import("../../dist/server/http-server.js");
  const {attachRealtime}=await import("../../dist/server/realtime.js");
  const {capacity}=await import("../../dist/server/capacity.js");
  const {serverTiming}=await import("../../dist/server/server-timing.js");
  const {prepareMixed}=await import("./mixed-fixture.mjs");
  const dir=mkdtempSync(prefix+"-world-");
  const disk=()=>readdirSync(dir).reduce((n,f)=>n+statSync(join(dir,f)).size,0);
  const reg=loadContent(),db=createDatabase(join(dir,"profile.db"),reg),live=LiveService.career(db,reg);
  const server=createHttpServer(db,reg,live),channel=attachRealtime(server,db,live);
  let child;
  try{
    live.start(false);
    const {rooms,user,homes,cars,regionId}=prepareMixed(db,reg,live,undefined,true);
    const bySize=[...rooms.values()].sort((a,b)=>b.seats-a.seats);
    const workers=bySize.flatMap(r=>r.viewers.map(v=>({id:v.account.characterId,sessionToken:v.sessionToken,shiftId:r.shift,roleId:v.roleId})));
    const large=bySize[0],shift=large.shift,visitors=[];
    for(const worker of workers.filter(w=>w.roleId==="manager")){
      const p=live.snapshot(worker.shiftId).layout.lightSwitch;
      worker.switch=true;
      db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?")
        .run(p.x+p.dx*.65,p.y+p.dy*.65,worker.id);
    }
    const waiter=workers.find(w=>w.roleId==="server" && w.shiftId===shift);
    waiter.waiter=true;
    // Same extended observer fixture as profile-crowded. Extra viewers let
    // one room exercise split reads in the presence of cross-room writes.
    const insert=db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,position_x,position_y,joined_at,last_seen_at)
      VALUES(?,?,'guest',?,?,?,?)`);
    for(let i=0;i<58;i++){
      const {account,sessionToken}=user(i+100),id=account.characterId;
      insert.run(shift,id,2.5+i%8,3.5+Math.floor(i/8),Date.now(),Date.now());
      visitors.push({id,sessionToken,shiftId:shift,slow:i===57});
    }
    const payer=visitors[0],balance=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(payer.id).cash_cents;
    payer.party=live.createParty(shift,"player",payer.id,1,.1);
    beginVisit(db,reg,large.id,payer.party);
    const task=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'").get(payer.party);
    live.finishNpcWork(task,large.id,getFurnitureEffects(db,reg,large.id),5);
    const frame=live.snapshot(shift),party=frame.parties.find(p=>p.id===payer.party);
    const spot=frame.layout.interactionPoints[party.tableObjectId][0];
    db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(spot.x,spot.y,waiter.id);
    const before=balance();
    server.listen(0,"127.0.0.1");
    await once(server,"listening");
    child=fork(fileURLToPath(import.meta.url),["--clients"],{windowsHide:true});
    const stop=new AbortController();
    child.on("exit",code=>stop.abort(Error("Test clients stopped early "+code)));
    const signal=AbortSignal.any([stop.signal,AbortSignal.timeout((seconds+55)*1000)]);
    child.send({port:server.address().port,workers,visitors,homes,cars,regionId,seconds,delay});
    const [ready]=await once(child,"message",{signal});
    assert.equal(ready,"ready");
    serverTiming.enable(prefix+"-hitches.jsonl");
    capacity.start(db,1);
    await sleep(500);
    const sample=()=>capacity.sample(db,1);
    sample();
    const startBytes=disk(),windows=[];
    const record=()=>{
      const window=sample();
      windows.push(window);
      appendFileSync(prefix+"-windows.jsonl",JSON.stringify({...window,storageBytes:disk()})+"\n");
    };
    // Take explicit samples more often than normal log rotation.
    const interval=setInterval(record,10000);
    child.send("start");
    let report;
    try{[report]=await once(child,"message",{signal});}finally{clearInterval(interval);}
    record();
    const entries=db.prepare("SELECT COUNT(*) n FROM command_log WHERE service_shift_id=? AND command_type='guest.course'").get(shift).n;
    const max=f=>Math.max(...windows.map(f)),sum=f=>windows.reduce((n,w)=>n+f(w),0);
    // Publication spans are recorded separately from the simulation tick.
    // Include shared and personal payloads, avoiding nested stage totals.
    const tickCount=sum(w=>w.tick.samples);
    const perTick=(...keys)=>tickCount?round(sum(w=>keys.reduce((total,key)=>
      total+(w.publication.stageTotalsMs[key]??0),0))/tickCount):null;
    const result={seconds,oneWayMs:delay,workers:workers.length,visitors:visitors.length,homes:homes.length,drivers:cars.length,
      storageBytes:disk(),growth:disk()-startBytes,rssMiB:max(w=>w.rssMiB),cpuCorePct:max(w=>w.cpuCorePct),
      loopP99MaxMs:max(w=>w.loopP99Ms),loopMaxMs:max(w=>w.loopMaxMs),stalledWindows:windows.filter(w=>w.loopMaxMs>=40).length,
      tickMaxMs:max(w=>w.tick.maxMs),roomSliceMaxMs:max(w=>w.rooms.slice.maxMs),roomCycleMaxMs:max(w=>w.rooms.cycle.maxMs),
      tickCount,tickLateMaxMs:max(w=>w.tick.maxLateMs),
      publicationPerTickMs:{layout:perTick("layout"),snapshot:perTick("snapshot"),view:perTick("view","dinerView"),
        json:perTick("layoutJson","packetJson","staffJson"),gzip:perTick("compress","staffGzip")},
      inputMaxMs:max(w=>w.inputBatchMs.maxMs),captureMaxMs:max(w=>w.publication.capture.maxMs),
      deliveryMaxMs:max(w=>w.publication.slice.maxMs),fanoutMaxMs:max(w=>w.publication.toLastSend.maxMs),
      admissionMaxMs:max(w=>w.publication.admission.maxMs),resumed:sum(w=>w.publication.resumed),rebuilt:sum(w=>w.publication.rebuilt),
      maxBufferedBytes:max(w=>w.maxBufferedBeforeSnapshot),skipped:sum(w=>w.bytes.backlogSkips),superseded:sum(w=>w.publication.superseded),
      outbound:sum(w=>w.bytes.httpOut+w.bytes.wsOut),inbound:sum(w=>w.bytes.httpIn+w.bytes.wsIn),entries,charge:before-balance(),client:report};
    appendFileSync(prefix+".jsonl",JSON.stringify(result)+"\n");
    console.log(JSON.stringify(result));
    assert.deepEqual(report.failed,[]);
    assert.equal(report.pending,0);
    assert.ok(report.pairs>0 && report.slowFrames>0 && report.reconnectMs.n>0);
    assert.equal(entries,1);
    assert.equal(report.paid,1);
    assert.equal(result.charge,report.cost);
    child.send("stop");
  }finally{
    await capacity.stop();
    child?.kill();
    live.stop();
    await channel.close();
    server.close();
    await serverTiming.drain();
    db.close();
    rmSync(dir,{recursive:true,force:true,maxRetries:3});
  }
}
if(process.argv[2]==="--clients" && process.send){
  process.on("disconnect",()=>process.exit());
  const [config]=await once(process,"message");
  await exercise(config);
  process.exit();
}else{
  let seconds=Number(process.argv[2]??60);
  const delay=Number(process.argv[3]??45);
  assert.ok(Number.isSafeInteger(seconds) && seconds>=12 && seconds<=86400);
  assert.ok(Number.isSafeInteger(delay) && delay>=0 && delay<=120);
  mkdirSync("run/diagnostics",{recursive:true});
  const prefix="run/diagnostics/soak-"+Date.now();
  console.log(prefix+".jsonl");
  while(seconds){
    const duration=seconds<=311?seconds:300;
    await session(duration,delay,prefix);
    seconds-=duration;
  }
}
