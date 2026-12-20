// Build first, then node tools/three/profile-crowded.mjs [seconds, 4..20] [--legacy] [--service] [--disk].
// --disk uses a fresh file-backed database with the normal journal settings.
// --whole-packets retains independent whole-frame gzip for comparison.
// --rejoin disconnects ten workers after the measured run. Restore their
// positions on the roster through normal join, sign-in and subscription.
// --visits seeds private visits beyond the admission cap. With --service
// reserve twelve NPC tables for the simultaneous greeting contest.
// Without --service, position each server by a diner who orders and retries.
// --legacy keeps gzip and roster deltas, disabling only the dining split.
// --service stages the servers at nine occupied tables. Two race for the
// first table. Winners greet, then retry the same greeting to test dedup.
// All employees still send a movement batch every second and turn to look.
// No external host, save path or tokens accepted. Clients in separate processes
// keep gzip/JSON decoding and WebSocket dispatch out of the measured server.
import assert from "node:assert/strict";
import {fork} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {join} from "node:path";
import {fileURLToPath} from "node:url";
import {gzipSync,gunzipSync} from "node:zlib";
import WebSocket from "ws";
import {greetingPicks} from "../../tests/visual-inputs.mjs";

const population=300, workers=4, house="rr-harbor-light";
const round=n=>+n.toFixed(2);
function stats(values){
  values.sort((a,b)=>a-b);
  const at=p=>values.length?round(values[Math.ceil(p*values.length)-1]):null;
  return {samples:values.length,min:values.length?round(values[0]):null,median:at(.5),p95:at(.95),p99:at(.99),max:at(1)};
}

// These fixtures exist only in this process's isolated database.
// The normal WS auth, session validation, observer filtering and tick stay on.
async function fill(db,reg,live,visits,service){
  const {beginVisit}=await import("../../dist/server/dining-visit.js");
  const {signup}=await import("../../dist/server/auth.js");
  const {diningTables}=await import("../../dist/server/floor-visits.js");
  const {counterId}=await import("../../dist/server/dining-tables.js");
  const {getFurnitureEffects}=await import("../../dist/server/layout-service.js");
  const {PREP_MS}=await import("../../dist/server/shift-prep.js");
  const {socialCommand}=await import("../../dist/server/social.js");
  const accounts=Array.from({length:population},(_,index)=>{
    const username="LoadTest"+index;
    return signup(db,reg,{username,displayName:username,email:username+"@example.invalid",password:randomUUID()});
  });
  live.start(false); // No background rival establishments in this test.
  const hire=db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,?,? FROM restaurants WHERE id=?`);
  const vacancy=db.prepare("SELECT role_id FROM duty_slots WHERE service_shift_id=? AND staffing='npc' ORDER BY role_id,slot_index LIMIT 1");
  let shiftId,staff=0,role="manager";
  const roles={};
  while(role){
    const {account}=accounts[staff++];
    hire.run(randomUUID(),account.characterId,role,Date.now(),house);
    shiftId??=live.openShift(house,account).id;
    live.join(account,shiftId,{kind:"employee",roleId:role});
    roles[role]=(roles[role]??0)+1;
    role=vacancy.get(shiftId)?.role_id;
  }
  assert.equal(staff,db.prepare("SELECT COUNT(*) n FROM duty_slots WHERE service_shift_id=?").get(shiftId).n);
  db.prepare("UPDATE service_shifts SET opened_at=opened_at-?,seating_limit=0 WHERE id=?").run(PREP_MS,shiftId);
  live.advancePrep(Date.now());
  db.prepare("UPDATE service_shifts SET seating_limit=8 WHERE id=?").run(shiftId);
  const {layout}=live.snapshot(shiftId);
  const tables=diningTables(layout,reg.furnitureById).sort((a,b)=>b.seats-a.seats);
  const effects=getFurnitureEffects(db,reg,house);
  const hosts=db.prepare("SELECT * FROM service_tasks WHERE party_id=? AND activity_id='host-busser-arrival-dialogue'");
  const leaders=new Map();
  for(const table of tables){
    const leader=visits && leaders.size<tables.length-(service?12:0)?accounts[staff+leaders.size].account.characterId:null;
    const party=live.createParty(shiftId,leader?"player":"npc",leader,table.seats,.1);
    assert.ok(party,"Admission failed for "+table.label);
    if(leader){
      leaders.set(leader,party);
      beginVisit(db,reg,house,party);
    }
    live.finishNpcWork(hosts.get(party),house,effects,5);
  }
  const {parties}=live.snapshot(shiftId);
  assert.equal(new Set(parties.map(p=>p.tableObjectId)).size,tables.length);
  assert.ok(parties.every(p=>p.state!=="waiting"));
  // Only this fixture seeds more than two visits. A large party still has
  // one human, with all remaining positions modeled by observers.
  const positions=parties.flatMap(p=>{
    const table=layout.objects.find(o=>o.id===counterId(p.tableObjectId));
    return Array(p.size-(p.guestCharacterId?1:0)).fill([table.x+(table.width??1)/2,table.y+(table.height??1)/2]);
  });
  assert.equal(positions.length+leaders.size,tables.reduce((sum,t)=>sum+t.seats,0));
  const presence=db.prepare(`INSERT INTO shift_presences(service_shift_id,character_id,kind,position_x,position_y,joined_at,last_seen_at)
    VALUES(?,?,'guest',?,?,?,?)`);
  accounts.slice(staff).forEach(({account},i)=>{
    const point=leaders.has(account.characterId)?[0,0]:positions[(i-leaders.size)%positions.length];
    presence.run(shiftId,account.characterId,...point,Date.now(),Date.now());
  });
  const projected=accounts.length-staff;
  const fixture={house,roles,staff,projected,tables:tables.length,npcGuests:positions.length,leaders:leaders.size,
    overflow:Math.max(0,projected-leaders.size-positions.length),
    mode:visits?"Private party leaders plus observers":"NPC parties with projected guest viewers at table centers"};
  const clients=accounts.map(({account,sessionToken},i)=>({i,employee:i<staff,id:account.characterId,token:sessionToken,visit:leaders.get(account.characterId)}));
  // An independent per-viewer mute lets us detect accidentally sharing a
  // private inbox without sending any messages or writing an actual save.
  for(const c of clients.slice(staff)){
    c.mute=clients[(c.i+1)%population].id;
    socialCommand(db,shiftId,c.id,randomUUID(),"social.mute",{targetId:c.mute,muted:true});
  }
  return {fixture,shiftId,clients,accounts};
}

function mergeDiner(frame,patch){
  const data={...frame,...patch};
  for(const key of ["parties","tasks"]){
    const rows=new Map(frame[key].map(row=>[row.id,row]));
    for(const row of patch[key]??[])rows.set(row.id,row);
    data[key]=[...rows.values()];
  }
  return data;
}

function stageOrders(db,live,shiftId,clients){
  const frame=live.snapshot(shiftId);
  const servers=frame.presences.filter(p=>p.roleId==="server");
  const used=frame.presences.filter(p=>p.kind==="employee" && p.roleId!=="server");
  const place=db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?");
  for(const party of frame.parties){
    const point=frame.layout.interactionPoints[party.tableObjectId]?.find(p=>used.every(q=>Math.hypot(q.x-p.x,q.y-p.y)>1));
    if(!point)continue;
    const worker=servers.shift();
    used.push(point);
    place.run(point.x,point.y,shiftId,worker.characterId);
    clients.find(c=>c.id===worker.characterId).waiting=true;
    clients.find(c=>c.visit===party.id).ordering=true;
    if(!servers.length)return;
  }
  assert.fail("Missing order positions");
}

// Only seed initial locations. Every claim, conflict, greeting, and retry
// must pass ordinary time, position, ownership and idempotency checks.
async function planService(db,live,reg,shiftId,clients){
  const {markWorkPoints}=await import("../../dist/server/floor-work.js");
  const {layout,tasks,parties,presences}=live.snapshot(shiftId);
  markWorkPoints(layout,reg);
  const servers=presences.filter(p=>p.roleId==="server");
  const goals=[],used=presences.filter(p=>p.kind==="employee"&&p.roleId!=="server");
  const place=db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?");
  for(const task of tasks){
    if(task.activityId!=="server-contextual-greeting"||task.state!=="open")continue;
    const table=parties.find(p=>p.id===task.partyId).tableObjectId;
    const points=layout.interactionPoints[table]?.filter(p=>used.every(q=>Math.hypot(q.x-p.x,q.y-p.y)>.9))??[];
    const count=goals.length?1:2;
    if(points.length<count)continue;
    const goal={taskId:task.id,partyId:task.partyId,owner:servers[0].characterId};
    goals.push(goal);
    for(const {x,y} of points.slice(0,count)){
      const {characterId}=servers.shift();
      used.push({x,y});
      place.run(x,y,shiftId,characterId);
      clients.find(c=>c.id===characterId).goal=goal;
    }
    if(!servers.length)break;
  }
  assert.equal(servers.length,0,"Each server needs an accessible greeting spot");
  return goals;
}

function serviceReceipt(c,record,result,error,report,fail){
  const {goal,id}=c.player;
  report.serviceAckMs.push(performance.now()-record.at);
  if(record.stage==="claim"&&goal.owner!==id){
    if(error?.status!==409||result)return fail("expected one conflicting claim");
    report.conflicts++;
    return;
  }
  if(error||result?.taskId!==goal.taskId)return fail(error?.message??"mismatched task");
  if(record.stage==="claim"){
    const greeting=result.challenge?.conversation?.greeting;
    if(!result.claimed||!greeting)return fail("expected a greeting challenge");
    c.answer={taskId:goal.taskId,phase:result.phaseIndex,inputs:greetingPicks(greeting)};
    report.claims++;
  }else if(record.stage==="greet"){
    if(!result.success||result.rapport!==74)return fail("failed two-choice greeting");
    c.receipt=JSON.stringify(result);
    report.greetings++;
  }else{
    if(JSON.stringify(result)!==c.receipt)return fail("retry changed receipt");
    report.retries++;
  }
}

// Each socket verifies every delivered roster, not just a sampled client.
async function clients({port,shiftId,group,dining,tables,goals,quickActions}){
  assert.ok(Number.isInteger(port)&&port>0&&port<65536);
  const report={sent:0,lookSent:0,batches:0,gzip:0,snapshots:0,deltas:0,upserts:0,compressed:0,raw:0,
    paired:0,privateBytes:0,privateGzip:0,orderMs:[],confirmed:0,
    claims:0,conflicts:0,greetings:0,retries:0,claimWitnesses:0,greetWitnesses:0,serviceAckMs:[],
    failures:0,pending:0,ackMs:[],poseMs:[],frameMs:[],staffAge:[],guestAge:[],frames:[],poses:[],joinMs:[],socketMax:0};
  const errors=new Set(),sockets=[],pending=new Map();
  let start=0,baseline=0,stop=false;
  function fail(reason){report.failures++;errors.add(String(reason).slice(0,120));}
  async function connect(player){
    const joined=performance.now(),roster=new Map(),poses=new Map();
    const ws=new WebSocket("ws://127.0.0.1:"+port+"/v1/realtime");
    const send=data=>ws.send(JSON.stringify(data));
    const client={ws,player,send,frames:0,poses:0};
    sockets.push(client);
    ws.on("error",error=>fail(error.message));
    ws.on("close",code=>{if(!stop)fail("unexpected closure "+code);});
    ws.on("open",()=>send({type:"auth",token:player.token,clocked:true,quickActions,look:true,lookBatch:true,clientSentMs:Date.now()}));
    let shared,publicRows,menu;
    await new Promise((resolve,reject)=>{
      ws.once("close",()=>reject(new Error("Socket closed during subscription")));
      ws.on("message",(buffer,binary)=>{
        const bytes=binary?gunzipSync(buffer):buffer;
        const msg=JSON.parse(bytes);
        if(shared && msg.type!=="diner")fail("interleaved public and private snapshot");
        const now=Date.now();
        if(msg.type==="ready"){
          assert.ok(msg.look && msg.account.characterId===player.id);
          assert.equal(msg.actionMs,quickActions?50:undefined);
          send({type:"subscribe",shiftId,compact:true,liveLayout:true,gzip:true,roster:true,poseKeys:true,dining,diningRows:dining,visitMenu:dining});
        }else if(msg.type==="dining"){
          if(!dining||!client.ready||player.employee||msg.data.social||msg.data.visit)
            fail("invalid public dining frame");
          if(!report.publicSections && start && !player.employee && client.frames===5){
            report.publicSections=Object.fromEntries(Object.entries(msg.data).map(([k,v])=>{
              const json=JSON.stringify(v);
              return [k,[Buffer.byteLength(json),gzipSync(json,{level:1}).length]];
            }));
          }
          if(msg.data.base!=null){
            if(publicRows?.generation!==msg.data.base)return fail("missing public baseline");
            for(const key of ["parties","dutySlots"]){
              msg.data[key]=msg.data[key].map((row,i)=>row??publicRows[key][i]);
              if(msg.data[key].some(row=>!row?.id))return fail("missing public row");
            }
          }
          publicRows=msg.data;
          shared={data:msg.data,wire:buffer.length,raw:bytes.length};
        }else if(msg.type==="snapshot"||msg.type==="diner"){
          const pair=msg.type==="diner";
          if(pair&&(!shared||msg.shiftId!==shiftId||msg.serverTime!==shared.data.serverTime))
            return fail("unmatched private frame");
          const data=pair?mergeDiner(shared.data,msg.data):msg.data;
          const {serverTime,presences,rosterRemoved}=data;
          const muted=data.social?.mutedIds;
          if(data.visit?.partyId!==player.visit)fail("private visit missing or leaked");
          if(data.visit?.reuseMenu){
            if(!pair||!menu||data.visit.menu) return fail("menu without a matching private baseline");
            data.visit.menu=menu;
          }else menu=data.visit?.menu;
          if(data.visit&&!menu?.length)return fail("missing visit menu");
          if(player.ordering){
            const v=data.visit;
            if(v.takingOrder && v.stage==="drink" && !client.drink){
              const choice=v.menu.find(m=>m.course==="drink" && m.priceCents>0);
              client.before=v.balance;
              client.cost=choice.priceCents;
              client.drink={partyId:v.partyId,revision:v.revision,course:"drink",id:choice.id};
            }
            if(client.repeated && !client.confirmed && v.lines.length){
              if(v.lines.length!==1 || v.balance!==client.before-client.cost || v.lines[0].id!==client.drink.id)
                fail("order posted twice or to the wrong account");
              client.confirmed=true;
              report.confirmed++;
            }
          }
          if(!muted||muted.length!==(player.mute?1:0)||muted[0]!==player.mute)fail("private mute mismatch");
          if(data.parties.length!==tables)fail("missing party");
          if(Array.isArray(rosterRemoved)){
            for(const id of rosterRemoved){
              poses.delete(roster.get(id)?.poseKey);
              roster.delete(id);
            }
          }else {roster.clear();poses.clear();}
          for(const row of presences){
            if(!row.characterId){
              const id=poses.get(row.poseKey);
              if(!roster.has(id))return fail("missing motion baseline");
              roster.set(id,{...roster.get(id),...row,movePath:row.movePath});
              continue;
            }
            if(row.poseKey)poses.set(row.poseKey,row.characterId);
            roster.set(row.characterId,row);
          }
          if(((!stop||!client.ready)&&roster.size!==population) || roster.get(player.id)?.kind!==(player.employee?"employee":"guest"))
            fail("roster mismatch");
          if(!client.ready){
            report.joinMs.push(performance.now()-joined);
            client.ready=true;
            resolve();
          }
          if(start && serverTime>baseline){
            report.snapshots++;
            client.frames++;
            if(goals.length&&player.employee){
              if(client.frames===1&&goals.every(g=>data.tasks.some(t=>t.id===g.taskId&&t.claimedByCharacterId===g.owner)))
                report.claimWitnesses++;
              if(client.frames===3&&goals.every(g=>data.hostStand?.tables.some(t=>t.partyId===g.partyId&&t.greeterId===g.owner)))
                report.greetWitnesses++;
            }
            if(binary||pair)report.gzip++;
            if(pair){
              report.paired++;
              report.privateBytes+=buffer.length;
              if(binary)report.privateGzip++;
            }
            if(Array.isArray(rosterRemoved))report.deltas++;
            report.upserts+=presences.length;
            report.frameMs.push(now-serverTime);
            (player.employee?report.staffAge:report.guestAge).push(now-serverTime);
            report.compressed+=buffer.length+(shared?.wire??0);
            report.raw+=bytes.length+(shared?.raw??0);
          }
          shared=undefined;
        }else if(msg.type==="looks"||msg.type==="poses"){
          if(!start)return;
          if(msg.type==="poses"){
            if(msg.poses.length%3)return fail("incomplete pose");
            msg.angles=[];
            for(let i=0;i<msg.poses.length;i+=3)
              msg.angles.push([poses.get(msg.poses[i]),msg.poses[i+1]/10000,msg.poses[i+2]/10000]);
          }
          report.batches++;
          if(msg.shiftId!==shiftId || msg.angles.length>16)fail("invalid pose batch");
          for(const [id,yaw,pitch] of msg.angles){
            if(!roster.has(id)||id===player.id||Math.abs(pitch)>1.571||Math.abs(yaw)>3.142)fail("invalid pose");
            // Yaw sweeps at one radian per second with millisecond precision.
            report.poseMs.push((now-start-Math.round(yaw*1000)+3000)%6000);
            client.poses++;
          }
        }else if(msg.type==="commands.ack"){
          for(const {commandId,error,result} of msg.replies){
            const record=pending.get(commandId);
            if(!record||record.owner!==player.i)fail("unexpected receipt");
            else if(record.order){
              if(error || result.costCents!==client.cost || !result.taskId || (client.ticket && client.ticket!==result.taskId))
                fail(error?.message??"guest course receipt mismatch");
              else client.ticket=result.taskId;
              report.orderMs.push(performance.now()-record.at);
            }
            else if(record.stage)serviceReceipt(client,record,result,error,report,fail);
            else if(error||result?.moveSeq!==record.seq||
              !Number.isFinite(result.x)||!Number.isFinite(result.y))fail(error?.message??"movement receipt mismatch");
            else report.ackMs.push(performance.now()-record.at);
            pending.delete(commandId);
          }
        }else if(!client.ready)reject(new Error(msg.error?.message??msg.type));
        else fail(msg.error?.message??msg.type);
      });
    });
  }
  // Keep authentication bursts bounded while the existing clients remain live.
  for(let i=0;i<group.length;i+=4)await Promise.all(group.slice(i,i+4).map(connect));
  process.send("ready");
  const [run]=await once(process,"message");
  start=run.start;
  baseline=run.baseline;
  const timer=setInterval(()=>{
    const now=Date.now(),elapsed=now-start;
    for(const c of sockets){
      const {ws,player:{i,employee},send}=c;
      if(ws.readyState!==WebSocket.OPEN)continue;
      const interval=employee?100:500;
      c.nextLook??=i*73%interval;
      if(elapsed>=c.nextLook){
        send({type:"look",shiftId,yaw:(elapsed%6000-3000)/1000,pitch:Math.round(Math.sin(elapsed/500+i)*600)/1000});
        c.nextLook+=interval;
        report.lookSent++;
      }
      // The later click for the contested table is deliberately transmitted
      // first. The ordinary input clock should still award the earlier click.
      const goal=c.player.goal;
      if(c.drink && ((!c.ordered && elapsed>=170) || (c.ticket && !c.repeated && elapsed>=1400))){
        const id="order-"+i;
        c.repeated=!!c.ordered;
        c.ordered=true;
        pending.set(id,{owner:i,order:true,at:performance.now()});
        send({type:"commands",shiftId,sentAt:now,commands:[{type:"guest.course",shiftId,id,issuedAt:now,payload:c.drink}]});
      }
      if(goal){
        const loser=goal.owner!==c.player.id;
        const claim=!c.requested&&elapsed>=(loser?160:220);
        const greet=c.answer&&!c.answered&&elapsed>=2200;
        const retry=c.receipt&&!c.retried&&elapsed>=3200;
        if(claim||greet||retry){
          const stage=claim?"claim":greet?"greet":"retry";
          c.requested=true;
          if(greet)c.answered=true;
          if(retry)c.retried=true;
          const id=(claim?"claim-":"greet-")+i;
          const issuedAt=claim?start+(loser?140:90):now;
          const type=claim?"task.claim":"task.action";
          const payload=claim?{taskId:goal.taskId,visual:true}:c.answer;
          pending.set(id,{owner:i,stage,at:performance.now()});
          send({type:"commands",shiftId,sentAt:now,commands:[{type,shiftId,id,issuedAt,payload}]});
        }
      }
      c.move??=0;
      if(employee && c.move<run.seconds && elapsed>=1000*c.move+(goal?400+i*7:i*71%950)){
        const seq=60*++c.move,id=i+"-"+seq;
        pending.set(id,{owner:i,seq,at:performance.now()});
        const x=(i+c.move)%2?1:-1;
        const runs=goal || c.player.waiting?[[x,0,3],[-x,0,3],[0,0,54]]:[[x,0,60]];
        send({type:"commands",shiftId,sentAt:now,commands:[{type:"move",shiftId,id,issuedAt:now,payload:{seq,runs}}]});
        report.sent++;
      }
      report.socketMax=Math.max(report.socketMax,ws.bufferedAmount);
    }
  },10);
  const [finish]=await once(process,"message");
  clearInterval(timer);
  // A pipe message can beat the last local TCP frames to this process.
  const limit=performance.now()+750;
  while(sockets.some(c=>c.frames<finish.frames)&&performance.now()<limit)
    await new Promise(resolve=>setTimeout(resolve,10));
  stop=true;
  report.pending=pending.size;
  report.errors=[...errors];
  report.frames=sockets.map(c=>c.frames);
  report.poses=sockets.map(c=>c.poses);
  report.noPose=sockets.filter(c=>!c.poses).map(c=>c.player.i);
  process.send(report);
  if(finish.rejoin){
    await once(process,"message");
    const leaving=sockets.filter(c=>finish.rejoin.includes(c.player.i));
    const before=report.failures;
    await Promise.all(leaving.map(({ws})=>{
      const closed=once(ws,"close");
      ws.close(1000);
      return closed;
    }));
    process.send("left");
    const [roles]=await once(process,"message");
    await Promise.all(leaving.map(async({player})=>{
      const response=await fetch(`http://127.0.0.1:${port}/v1/shifts/${shiftId}/join`,{
        method:"POST",headers:{"content-type":"application/json",authorization:"Bearer "+player.token},
        body:JSON.stringify({kind:"employee",roleId:roles[player.i]})
      });
      assert.equal(response.status,200);
      const joined=await response.json();
      assert.equal(joined.roleId,roles[player.i]);
      assert.ok(joined.snapshot.presences.some(p=>p.characterId===player.id && p.roleId===joined.roleId));
    }));
    process.send("joined");
    await once(process,"message");
    await Promise.all(leaving.map(({player})=>connect(player)));
    process.send({restored:leaving.length,failures:report.failures-before});
  }
}

async function profile(){
  const args=process.argv.slice(2),dining=!args.includes("--legacy"),service=args.includes("--service");
  const disk=args.includes("--disk");
  const rejoin=args.includes("--rejoin");
  const quickActions=!args.includes("--slow-inputs");
  const wholePackets=args.includes("--whole-packets");
  const values=args.filter(arg=>!["--legacy","--service","--disk","--visits","--rejoin","--slow-inputs","--whole-packets"].includes(arg));
  const seconds=Number(values[0]??12);
  assert.ok(Number.isInteger(seconds)&&seconds>=4&&seconds<=20&&values.length<=1,"Pass 4–20 seconds with optional --legacy, --service, --disk, --visits, --rejoin, --slow-inputs or --whole-packets.");
  const {capacity}=await import("../../dist/server/capacity.js");
  const {serverTiming}=await import("../../dist/server/server-timing.js");
  const {loadContent}=await import("../../dist/server/content.js");
  const {createDatabase}=await import("../../dist/server/database.js");
  const {LiveService}=await import("../../dist/server/live-service.js");
  const {attachRealtime}=await import("../../dist/server/realtime.js");
  const {createHttpServer}=await import("../../dist/server/http-server.js");
  const {occupants,sightLines}=await import("../../dist/server/room-traffic.js");
  const dir=join("run","diagnostics","dec17");
  mkdirSync(dir,{recursive:true});
  const prefix=join(dir,"crowded-"+Date.now());
  const scratch=disk?mkdtempSync(join(dir,"sandbox-")):undefined;
  const reg=loadContent(),db=createDatabase(scratch?join(scratch,"profile.db"):":memory:",reg),live=LiveService.career(db,reg);
  const server=createHttpServer(db,reg,live),channel=attachRealtime(server,db,live,!wholePackets),pool=[];
  const bail=new AbortController();
  const signal=AbortSignal.any([AbortSignal.timeout(90000),bail.signal]);
  const next=source=>once(source,"message",{signal}).then(([data])=>data);
  try{
    const {fixture,clients,shiftId,accounts}=await fill(db,reg,live,args.includes("--visits"),service);
    const goals=service?await planService(db,live,reg,shiftId,clients):[];
    const orders=!service && fixture.leaders>0;
    if(orders)stageOrders(db,live,shiftId,clients);
    console.log(fixture);
    server.listen(0,"127.0.0.1");
    await once(server,"listening");
    const port=server.address().port;
    const started=performance.now();
    await Promise.all(Array.from({length:workers},async(_,w)=>{
      const child=fork(fileURLToPath(import.meta.url),["--clients"],{windowsHide:true});
      child.on("exit",code=>bail.abort(new Error("Client process exited early "+code)));
      pool.push(child);
      child.send({port,shiftId,group:clients.filter(c=>c.i%workers===w),dining,tables:fixture.tables,goals,quickActions});
      assert.equal(await next(child),"ready");
    }));
    const rampSeconds=round((performance.now()-started)/1000);
    console.log(population+" session subscriptions ready in "+rampSeconds+" s");
    const locations=[];
    const tick=async()=>{
      const [id,frame]=await once(live,"snapshot",{signal});
      assert.equal(id,shiftId);
      locations.push(occupants(frame));
      return frame.serverTime;
    };
    serverTiming.enable(prefix+"-hitches.jsonl");
    capacity.start(db,1,prefix+"-capacity.jsonl");
    const baseline=await tick();
    await channel.drained();
    capacity.sample(db,1);
    const start=Date.now();
    for(const child of pool)child.send({start,baseline,seconds});
    // One additional live tick lets the last staggered movement batch settle.
    for(let i=0;i<=seconds;i++)await tick();
    await channel.drained();
    const window=capacity.sample(db,1);
    const returning=rejoin?clients.filter(c=>c.employee).slice(-10).map(c=>c.i):undefined;
    const reports=await Promise.all(pool.map(child=>{child.send({frames:window.tick.samples,rejoin:returning});return next(child);}));
    const noPose=reports.flatMap(r=>r.noPose);
    const lines=noPose.length?locations.slice(0,-1).map(sightLines):[];
    const missed=noPose.filter(i=>lines.some(map=>map.get(clients[i].id)?.length));
    const sum=k=>reports.reduce((n,x)=>n+x[k],0);
    const sample=k=>stats(reports.flatMap(r=>r[k]));
    const result={fixture,clients:population,dining,disk,quickActions,wholePackets,rampSeconds,joinMs:sample("joinMs"),capacity:window,
      publicSections:reports.find(r=>r.publicSections)?.publicSections,
      movement:{seconds,sent:sum("sent"),pending:sum("pending"),ackMs:sample("ackMs")},
      look:{sent:sum("lookSent"),batches:sum("batches"),posesPerSocket:sample("poses"),ageMs:sample("poseMs"),
        isolated:noPose.length-missed.length,missed:missed.length},
      snapshots:{framesPerSocket:sample("frames"),ageMs:sample("frameMs"),staffAgeMs:sample("staffAge"),guestAgeMs:sample("guestAge"),
        gzip:sum("gzip"),deltas:sum("deltas"),
        paired:sum("paired"),privateGzip:sum("privateGzip"),privateBytes:sum("privateBytes"),
        upsertsPerFrame:round(sum("upserts")/sum("snapshots")),wireBytes:sum("compressed"),decodedBytes:sum("raw")},
      maxClientBufferedBytes:Math.max(...reports.map(r=>r.socketMax)),failures:sum("failures"),
      errors:[...new Set(reports.flatMap(r=>r.errors))]};
    if(service){
      const committed=db.prepare(`SELECT 1 FROM service_tasks t JOIN host_rotation h ON h.party_id=t.party_id
        WHERE t.id=? AND h.greeter_id=? AND t.action_count=1 AND json_array_length(t.history_json)=1`);
      const ledger=db.prepare(`SELECT COUNT(*) n FROM command_log WHERE service_shift_id=? AND command_type='task.action'`);
      result.service={claims:sum("claims"),conflicts:sum("conflicts"),greetings:sum("greetings"),retries:sum("retries"),
        claimWitnesses:sum("claimWitnesses"),greetWitnesses:sum("greetWitnesses"),ackMs:sample("serviceAckMs"),
        actionLogEntries:ledger.get(shiftId).n,uniqueGreetings:goals.filter(g=>committed.get(g.taskId,g.owner)).length};
    }
    if(orders){
      const entries=db.prepare("SELECT count(*) AS n FROM command_log WHERE service_shift_id=? AND command_type='guest.course'").get(shiftId);
      result.orders={ackMs:sample("orderMs"),entries:entries.n,confirmed:sum("confirmed")};
    }
    if(returning){
      capacity.sample(db,1);
      let broadcasts=0;
      const count=id=>{if(id===shiftId)broadcasts++};
      live.on("snapshot",count);
      const began=performance.now();
      const staffCount=db.prepare("SELECT COUNT(*) AS n FROM shift_presences WHERE service_shift_id=? AND kind='employee' AND left_at IS NULL");
      for(const status of await Promise.all(pool.map(child=>{child.send("leave");return next(child); })))assert.equal(status,"left");
      while(staffCount.get(shiftId).n>fixture.staff-returning.length){
        signal.throwIfAborted();
        await new Promise(resolve=>setTimeout(resolve,5));
      }
      const departed=performance.now();
      const job=db.prepare("SELECT role_id FROM employments WHERE character_id=? AND restaurant_id=?");
      const roles=Object.fromEntries(returning.map(i=>[i,job.get(accounts[i].account.characterId,house).role_id]));
      for(const status of await Promise.all(pool.map(child=>{child.send(roles);return next(child);})))assert.equal(status,"joined");
      const joined=performance.now();
      const resumed=await Promise.all(pool.map(child=>{child.send("resume");return next(child);}));
      live.off("snapshot",count);
      const burst=capacity.sample(db,1);
      result.rejoin={workers:resumed.reduce((n,r)=>n+r.restored,0),broadcasts,
        loopMaxMs:burst.loopMaxMs,loopP99Ms:burst.loopP99Ms,beforeLoopPeak:burst.beforeLoopPeak,admission:burst.publication.admission,
        worstAdmissionStagesMs:burst.publication.worstAdmissionStagesMs,http:burst.http,
        departMs:round(departed-began),joinMs:round(joined-departed),subscribeMs:round(performance.now()-joined)};
      assert.equal(result.rejoin.workers,returning.length);
      assert.equal(burst.publication.admission.samples,returning.length*2);
      assert.equal(burst.bytes.failedRequests,0);
      assert.equal(staffCount.get(shiftId).n,fixture.staff);
      assert.ok(resumed.every(r=>!r.failures));
    }
    const json=JSON.stringify(result,null,2);
    writeFileSync(prefix+".json",json+"\n");
    console.log(prefix+".json\n"+json);
    assert.equal(window.restaurantPlayers,population);
    if(orders){
      assert.equal(result.orders.ackMs.samples,fixture.roles.server*2);
      assert.equal(result.orders.entries,fixture.roles.server);
      assert.equal(result.orders.confirmed,fixture.roles.server);
    }
    assert.equal(window.tick.samples,seconds+1);
    assert.equal(window.publication.superseded,0);
    assert.equal(result.failures,0);
    assert.equal(result.movement.sent,seconds*fixture.staff);
    assert.equal(result.movement.ackMs.samples,result.movement.sent);
    assert.equal(result.movement.pending,0);
    assert.ok(result.look.batches>0 && result.look.ageMs.samples>0);
    assert.equal(result.look.missed,0);
    assert.equal(result.snapshots.framesPerSocket.min,window.tick.samples);
    assert.equal(result.snapshots.framesPerSocket.max,window.tick.samples);
    assert.equal(sum("gzip"),sum("snapshots"));
    assert.equal(sum("deltas"),sum("snapshots"));
    assert.equal(sum("paired"),dining?window.tick.samples*fixture.projected:0);
    if(service){
      const s=result.service;
      assert.equal(goals.length,fixture.roles.server-1);
      assert.equal(s.conflicts,1);
      for(const key of ["claims","greetings","retries","uniqueGreetings","actionLogEntries"])
        assert.equal(s[key],goals.length,key);
      assert.equal(s.ackMs.samples,3*goals.length+1);
      assert.equal(s.claimWitnesses,fixture.staff);
      assert.equal(s.greetWitnesses,fixture.staff);
    }
  }finally{
    await capacity.stop();
    live.stop();
    await channel.close();
    for(const child of pool)child.kill();
    server.close();
    await serverTiming.drain();
    db.close();
    if(scratch)rmSync(scratch,{recursive:true,force:true});
  }
}

if(process.argv[2]==="--clients"&&process.send){
  process.on("disconnect",()=>process.exit());
  const [message]=await once(process,"message");
  await clients(message);
}else await profile();
