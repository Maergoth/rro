// Run after building the server and staging the client. Set GODOT to its executable.
// node tools/three/order-fixture.mjs [--render]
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
import { getFurnitureEffects } from "../../dist/server/layout-service.js";
import { operatingResult,supplyPressureFor } from "../../dist/server/settlement.js";
import { activeEvents,adjustedDemand } from "../../dist/server/calendar.js";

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
  train(db,registry,worker,{starter:true,points:5,strengths:["palate","composure"],
    skills:["chef-fundamental-1","chef-fundamental-2","chef-cuisine-1","chef-cuisine-2","chef-expo-1"]});
  buyStartingCar(db,registry,worker,{sku:"switchback-rally-hatch-00"});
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
  pulse=setInterval(()=>live.emitSnapshot(shift.id),200);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT || "godot",[
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"order.log"),
    "--script","../../tools/three/check-order.gd","--",shift.id,request.taskId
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
  for(let i=0;i<32 && !party().departed_at;i++)live.simulateNpc(shift.id);
  assert.ok(party().departed_at,"The full visit must reach payment and reset");
  assert.deepEqual(orderTotals(db,shift.id),{sales:2500,supplies:2000});
  const fx=getFurnitureEffects(db,registry,house.id);
  const region=db.prepare("SELECT * FROM regions WHERE id=?").get(house.region_id);
  const quality=db.prepare(`SELECT AVG(score_total*1.0/action_count) score FROM service_tasks
    WHERE service_shift_id=? AND state='completed'`).get(shift.id).score;
  const base=operatingResult({covers:2,hours:1,quality,revenueBonus:fx.serviceModifiers.revenue,
    demand:adjustedDemand(region.demand,activeEvents(registry,shift.openedAt)),costIndex:region.cost_index,
    supplyPressure:supplyPressureFor(JSON.parse(region.resources_json))});
  live.closeShift(shift.id);
  const amount=category=>db.prepare("SELECT SUM(amount_cents) n FROM ledger_entries WHERE category=? AND reference_id=?")
    .get(category,shift.id).n;
  assert.equal(amount("shift-revenue"),base.revenue+2500);
  assert.equal(amount("order-supplies"),-2000);
  console.log("Verified $60 guest spend, $25 served order, $20 supplies and $5 additional house margin.");
} finally {
  clearInterval(pulse);
  await realtime.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
