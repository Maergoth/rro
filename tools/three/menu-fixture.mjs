// Build the server, stage the Godot project, then run with GODOT set.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {createServer} from "node:http";
import {randomUUID} from "node:crypto";
import {mkdirSync,mkdtempSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {signup} from "../../dist/server/auth.js";
import {createDatabase} from "../../dist/server/database.js";
import {loadContent} from "../../dist/server/content.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {near,workStop} from "../../dist/server/floor-work.js";
import {freeTables} from "../../dist/server/floor-visits.js";
import {LiveService} from "../../dist/server/live-service.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {restaurantMenu} from "../../dist/server/menu.js";
import {grantShiftLoot} from "../../dist/server/inventory-service.js";
import {auctionWindow} from "../../dist/server/calendar.js";
import {settleAuctions} from "../../dist/server/world-shop.js";
const reg=loadContent();
const db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,10,5,false,true,true);
const http=createHttpServer(db,reg,live);
const ws=attachRealtime(http,db,live);
// The in-memory fixture can advance just one practice pan. Use real
// pointer input, normal grade handling and the last two seconds of heat.
const clock=createServer((req,res)=>{
  const example=req.url.slice(1);
  const pan=db.prepare(`SELECT d.sample_json FROM practice_drills d JOIN practice_pans p USING(example)
    WHERE example=? AND d.result_json IS NULL AND p.started_at IS NOT NULL`).get(example);
  if(req.method!=="POST" || !pan){res.writeHead(404).end();return}
  const sample=JSON.parse(pan.sample_json);
  const ms=Math.round(sample.challenge.target*sample.panScale)-2000;
  db.prepare("UPDATE practice_pans SET started_at=? WHERE example=?").run(Date.now()-ms,example);
  res.end(String(ms));
});
const scratch=mkdtempSync(join(tmpdir(),"rro-menu-"));
try {
  const {account,sessionToken}=signup(db,reg,{
    username:"fixture_menu",displayName:"Reese",email:"reese@example.invalid",password:randomUUID()+"Z9!"});
  const id=account.characterId;
  db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,1,?)").run(id,JSON.stringify({lots:[]}));
  train(db,reg,id,{starter:true,points:1,strengths:["intellect","intellect","luck","intellect","intellect"],
    skills:["chef-expo-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE restaurants SET owner_character_id=?,is_npc=0 WHERE id=?").run(id,house.id);
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house.id,house.region_id,"server",Date.now());
  const balance=()=>db.prepare("SELECT xp,cash_cents FROM characters WHERE id=?").get(id);
  const gear=process.argv.includes("--gear");
  if(gear)db.prepare("INSERT INTO action_progress(character_id,node,xp) VALUES(?,'server/fundamentals',100)").run(id);
  if(gear)for(let i=0;i<2;i++)grantShiftLoot(db,reg,account,"server-orbit-tray","server",4900);
  const initial=balance();
  live.start(false);
  const shift=live.openShift(house.id,null).id;
  // Start this isolated employee beside a real chair. The client must
  // finish walking, take the seat and stand up through normal requests.
  live.on("snapshot",function byTable(room,state){
    if(room!==shift || !state.presences.some(p=>p.characterId===id))return;
    const {layout}=state;
    for(const table of freeTables(db,shift,layout,reg.furnitureById)){
      const stop=workStop(layout,reg,"order",{},0,table.tableObjectId);
      const point=stop && layout.interactionPoints[stop.objectId]?.find(p=>
        near({position_x:p.x,position_y:p.y},stop,layout));
      if(!point)continue;
      db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE service_shift_id=? AND character_id=?")
        .run(point.x,point.y,shift,id);
      live.off("snapshot",byTable);
      return;
    }
    throw new Error("Menu training needs a reachable chair");
  });
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  clock.listen(0,"127.0.0.1");
  await once(clock,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless","--audio-driver","Dummy"]),
    "--path","apps/client-godot","--log-file",join(scratch,"menu.log"),"--script","../../tools/three/check-menu.gd"
  ],{windowsHide:true,timeout:85000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_TEST_CLOCK:"http://127.0.0.1:"+clock.address().port,
    RRO_TEST_SHIFT:shift,RRO_CHECK_GEAR:gear?"1":"0",RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/ERROR(?!: Failed to read the root certificate store\.)|WARNING/);
  assert.match(output,/Six stations verified/);
  // The fixture clocks out of a paid training shift. Account for only its
  // earned wage, leaving any practice rewards or charges visible to the test.
  const paid=db.prepare("SELECT wage_cents FROM shift_work WHERE shift_id=? AND character_id=?").get(shift,id);
  initial.cash_cents+=paid?.wage_cents??0;
  if(gear){
    assert.match(output,/Off-clock shop verified/);
    assert.match(output,/World auction bid verified/);
    const bid=db.prepare("SELECT * FROM world_bids WHERE character_id=?").get(id);
    assert.equal(bid.result,"pending");
    initial.cash_cents-=reg.roleEquipmentById.get("server-click-pen").priceCents;
    assert.deepEqual(balance(),initial);
    assert.equal(db.prepare("SELECT COUNT(*) n FROM world_shop_purchases").get().n,0);
    settleAuctions(db,reg,auctionWindow(bid.placed_at).endsAt);
    const receipts=db.prepare("SELECT * FROM character_inventory_events WHERE character_id=? AND json_extract(metadata_json,'$.source')='world'").all(id);
    assert.equal(receipts.length,1);
    assert.equal(receipts[0].quantity_delta,1);
    const auctionItem=reg.roleEquipmentById.get(receipts[0].item_id);
    assert.equal(auctionItem.rarity,"purple");
    assert.equal(bid.bid,auctionItem.priceCents*10);
    assert.equal(receipts[0].cash_delta_cents,-bid.bid);
    initial.cash_cents+=receipts[0].cash_delta_cents;
    const worn=db.prepare("SELECT item_id FROM character_role_loadouts WHERE character_id=? ORDER BY item_id").all(id);
    assert.deepEqual(worn.map(i=>i.item_id),["server-click-pen","server-orbit-tray"]);
  }
  assert.deepEqual(balance(),initial);
  assert.deepEqual(restaurantMenu(db,house.id).drinks,["berry"]);
  assert.deepEqual(restaurantMenu(db,house.id).sides,["salad"]);
  assert.deepEqual(restaurantMenu(db,house.id).mains,["special"]);
  assert.equal(restaurantMenu(db,house.id).pricing,"premium");
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM ledger_entries WHERE category='training'").get().n,0);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM training_months WHERE restaurant_id=?").get(house.id).n,1);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM parties WHERE service_shift_id=?").get(shift).n,0);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM training_tables").get().n,0);
  assert.equal(db.prepare("SELECT remaining FROM rested_xp WHERE character_id=?").get(id).remaining,1000);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM training_rewards WHERE character_id=?").get(id).n,1);
  console.log("Training used and released one table. One rested refill, no immediate XP or training charges.");
} finally {
  live.stop();
  clock.close();
  ws.close();
  http.close();
  db.close();
}
