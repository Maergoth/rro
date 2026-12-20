// Run after building the server and staging the client. Set GODOT to its executable.
// node tools/three/order-fixture.mjs [--render] [--network]
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import { mkdirSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { signup } from "../../dist/server/auth.js";
import { loadContent } from "../../dist/server/content.js";
import { createDatabase } from "../../dist/server/database.js";
import { createHttpServer } from "../../dist/server/http-server.js";
import { LiveService } from "../../dist/server/live-service.js";
import { attachRealtime } from "../../dist/server/realtime.js";
import { train } from "../../dist/server/training.js";
import { buyStartingCar } from "../../dist/server/starting-car.js";
import { orderTotals } from "../../dist/server/guest-experience.js";

const registry=loadContent(), db=createDatabase(":memory:",registry);
const live=new LiveService(db,registry,10,5,false,true);
const http=createHttpServer(db,registry,live), realtime=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-order-"));
let pulse;
try {
  const create=name=>signup(db,registry,{
    username:"fixture_"+name,displayName:name,email:name+"@example.invalid",password:randomUUID()+"Z9!"
  });
  const {account:chef,sessionToken}=create("Reese");
  const {account:guest}=create("Avery");
  const worker=chef.characterId;
  train(db,registry,worker,{starter:true,points:1,strengths:["intellect","intellect","luck","intellect","intellect"],
    skills:["chef-expo-1"]});
  buyStartingCar(db,registry,worker,{bike:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(worker);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(worker,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  const rival=db.prepare("SELECT id FROM restaurants WHERE region_id=? AND id<>? AND is_npc=1 ORDER BY id LIMIT 1")
    .get(house.region_id,house.id);
  for(const [person,address,role] of [[worker,house.id,"chef"],[guest.characterId,rival.id,"server"]]){
    db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,person);
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(randomUUID(),person,address,house.region_id,role,Date.now());
  }
  const shift=live.openShift(house.id,null);
  // Hold unrelated arrivals until this visit finishes. That keeps order sales
  // attributable to the one human party even when NPCs roll premium dishes.
  db.prepare("UPDATE service_tasks SET created_at=? WHERE service_shift_id=? AND party_id IS NOT NULL")
    .run(Date.now()+90000,shift.id);
  const {partyId}=live.join(guest,shift.id,{kind:"guest",partySize:2});
  const network=process.argv.includes("--network");
  const batches=[];
  if(network) {
    // Use an isolated test room with a guaranteed entry and a solid east edge.
    // Keep table assignments valid. Deleting the table cascades to party_tables
    // and turns a seated party's ticket into one with no table label.
    db.prepare(`DELETE FROM object_instances WHERE restaurant_id=? AND definition_id<>'range'
      AND id NOT IN (SELECT object_id FROM party_tables)`).run(house.id);
    db.prepare("UPDATE object_instances SET grid_x=8,grid_y=4 WHERE restaurant_id=? AND definition_id='range'").run(house.id);
    db.prepare("UPDATE object_instances SET grid_x=5,grid_y=8 WHERE id=(SELECT object_id FROM party_tables WHERE party_id=?)").run(partyId);
    db.prepare("DELETE FROM wall_edges WHERE restaurant_id=?").run(house.id);
    db.prepare("UPDATE floor_cells SET walkable=1 WHERE restaurant_id=?").run(house.id);
    db.prepare("UPDATE shift_presences SET position_x=5.5,position_y=5.5 WHERE character_id=?").run(guest.characterId);
    for(const [edge,opening] of [["north","door"],["east","solid"]])
      db.prepare("INSERT INTO wall_edges(id,restaurant_id,grid_x,grid_y,edge,wall_style_id,opening_type,updated_at) VALUES(?,?,2,2,?,'plain',?,?)")
        .run(randomUUID(),house.id,edge,opening,Date.now());
    const handle=live.resolveFrame.bind(live);
    const delayed=new WeakSet();
    live.resolveFrame=(id,packets,publish)=>{
      for(const {socket,commands} of packets) {
        batches.push(commands);
        // Hold the claim reply into the next input interval. A
        // snapshot may already have arrived but inputs must stay playable.
        if(socket && !delayed.has(socket)) {
          delayed.add(socket);
          const send=socket.send.bind(socket);
          socket.send=(text,...rest)=>{
            if(typeof text!=="string")return send(text,...rest); // Compressed snapshots.
            const packet=JSON.parse(text);
            if(packet.type==="commands.ack" && packet.replies.some(r=>r.result && r.commandId.startsWith("task.claim-")))
              setTimeout(()=>send(text,...rest),550);
            else send(text,...rest);
          };
        }
      }
      return handle(id,packets,publish);
    };
  } else {
    // As on a 1 Hz host, send acknowledgments before the next snapshot.
    const resolve=live.resolveFrame.bind(live);
    live.resolveFrame=(id,packets)=>resolve(id,packets,false);
  }
  db.prepare("UPDATE parties SET table_label='T4' WHERE id=?").run(partyId);
  const party=()=>db.prepare("SELECT * FROM parties WHERE id=?").get(partyId);
  const review=()=>db.prepare("SELECT COUNT(*) n FROM review_evidence WHERE party_id=?").get(partyId).n;
  const wallet=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(guest.characterId).cash_cents;
  const before=wallet(), satisfaction=party().satisfaction;
  const command={id:randomUUID(),type:"guest.challenge",shiftId:shift.id,
    payload:{challenge:"tasting-menu",intensity:"expert",dimension:"precision"}};
  const request=live.handleCommand(guest,command);
  assert.equal(request.costCents,6000);
  assert.equal(live.handleCommand(guest,command).taskId,request.taskId);
  assert.equal(wallet(),before-6000);
  assert.equal(review(),0);
  assert.equal(party().satisfaction,satisfaction);
  assert.deepEqual(orderTotals(db,shift.id),{sales:0,supplies:0});
  // Publish the live timer on the normal snapshot channel. NPC handoff begins
  // after the Godot worker has defended the ticket, regardless of load time.
  pulse=setInterval(()=>live.emitSnapshot(shift.id),1000);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT || "godot",[
    ...(process.argv.includes("--verbose")?["--verbose"]:[]),
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"order.log"),
    "--script","../../tools/three/check-order.gd","--",shift.id,request.taskId,...(network?["--network"]:[])
  ],{windowsHide:true,timeout:40000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,
    HOME:scratch,XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk);});
  const [status,signal]=await once(game,"close");
  clearInterval(pulse);
  assert.equal(status,0,"Godot tasting fixture failed "+(signal??""));
  assert.doesNotMatch(output,/SCRIPT ERROR/);
  assert.match(output,/Verified timed tasting/);
  if(network) {
    assert.match(output,/Verified predicted movement/);
    assert.match(output,/Verified delayed claim/);
    assert.ok(batches.some(b=>b.filter(c=>c.type==="task.action").length===3));
    assert.ok(batches.some(b=>b.some(c=>c.type==="move" && c.payload.runs.length>=2)));
    assert.match(output,/Verified in-shift recovery/);
    const [boundary,turn,refused,resumed]=batches.slice(-4);
    assert.deepEqual(boundary.map(c=>c.type),["task.claim","task.action","move"]);
    for(const batch of [turn,refused,resumed])assert.deepEqual(batch.map(c=>c.type),["move"]);
    assert.equal(boundary.at(-1).payload.seq+1,turn[0].payload.seq);
    assert.equal(refused[0].payload.seq,turn[0].payload.seq+2);
    assert.equal(resumed[0].payload.seq,turn[0].payload.seq+1);
    assert.ok(batches.flat().every(c=>Number.isSafeInteger(c.issuedAt)));
    const [claim,...steps]=batches.flat().filter(c=>c.payload.taskId===request.taskId);
    assert.equal(claim.type,"task.claim");
    assert.ok(steps[0].issuedAt-claim.issuedAt>=440 && steps[0].issuedAt-claim.issuedAt<900);
    assert.ok(steps[2].issuedAt-steps[0].issuedAt<125);
    console.log("Verified compact movement and three ordered actions in one WebSocket packet.");
  }
  const task=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(request.taskId);
  const context=JSON.parse(task.context_json), history=JSON.parse(task.history_json);
  assert.equal(task.state,"completed");
  assert.equal(context.orderCents,2500);
  assert.equal(context.servedOrder,1);
  assert.equal(context.rivalry.status,"overcome");
  assert.equal(history.length,3);
  assert.ok(history.every(step=>step.characterId===worker && step.controlled && step.visual.success));
  assert.equal(review(),1);
  assert.ok(party().satisfaction>=satisfaction);
  assert.deepEqual(orderTotals(db,shift.id),{sales:0,supplies:2000},"Wait for checkout before counting the sale");
  if(db.prepare("SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL").get(worker))live.leave(chef,shift.id);
  // Fast-forward just the guest's eating pauses as tick() would, retaining
  // the full service window and leaving payment and reset to the crew.
  const finishPause=db.prepare(`UPDATE service_tasks SET state='open',due_at=?+(due_at-created_at),
    created_at=?,updated_at=? WHERE party_id=? AND state='dining'`);
  for(let i=0;i<32 && !party().departed_at;i++){
    const now=Date.now();
    finishPause.run(now,now,now,partyId);
    live.simulateNpc(shift.id);
  }
  assert.ok(party().departed_at,"The full visit must reach payment and reset");
  // Regular drinks and mains now have their own charges. Preview the same
  // visit without the tasting surcharge, preserving every other sale and cost.
  const closedAt=Date.now();
  db.exec("SAVEPOINT regular_visit");
  db.prepare(`UPDATE service_tasks SET context_json=json_remove(context_json,'$.orderCents','$.menuSupplyCents')
    WHERE id=?`).run(request.taskId);
  const regular=orderTotals(db,shift.id);
  const base=live.settlementPreview(shift.id,closedAt);
  db.exec("ROLLBACK TO regular_visit; RELEASE regular_visit");
  assert.deepEqual(orderTotals(db,shift.id),{sales:regular.sales+2500,supplies:regular.supplies+2000});
  live.closeShift(shift.id,closedAt);
  const amount=category=>db.prepare("SELECT SUM(amount_cents) n FROM ledger_entries WHERE category=? AND reference_id=?")
    .get(category,shift.id).n;
  assert.equal(amount("shift-revenue"),base.revenue+2500);
  assert.equal(amount("order-supplies"),-base.orders.supplies-2000);
  console.log("Verified $60 guest spend, $25 served order, $20 supplies and $5 additional house margin.");
} finally {
  clearInterval(pulse);
  await realtime.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
