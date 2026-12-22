// Use --preview for level 1 and the additional character checkout, --render for screenshots.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../../dist/server/auth.js";
import {auctionWindow} from "../../dist/server/calendar.js";
import {settleAuctions} from "../../dist/server/world-shop.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {equipInventoryItem,grantShiftLoot} from "../../dist/server/inventory-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {gradeChances} from "../../dist/server/shift-loot.js";
import {train} from "../../dist/server/training.js";
import {specialize} from "../../dist/server/mastery.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live),ws=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-editions-"));
const render=process.argv.includes("--render");
const preview=process.argv.includes("--preview");
try{
  const {account,sessionToken}=signup(db,reg,{
    username:"fixture_Kai",displayName:"Kai",email:"kai@example.invalid",password:randomUUID()+"Z9!"});
  const id=account.characterId;
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
    skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house.id,house.region_id,"cook",Date.now());
  const shift=live.openShift(house.id,null);
  const items=reg.content.roleEquipment.items.filter(x=>x.edition?.roleId==="cook");
  const legendary=items.find(x=>x.rarity==="orange");
  const set=items.filter(x=>x.rarity==="purple" && !x.restaurantOnly);
  const second=set.find(x=>x.edition.slotLabel===legendary.edition.slotLabel);
  const [first,...extra]=set.filter(x=>x!==second);
  // Two copies of one piece must not turn on the set until a different one is worn.
  for(const item of [first,first,...extra])grantShiftLoot(db,reg,account,item.id,"cook",0);
  // The orange is a past shift reward. Only the purple can be auctioned.
  grantShiftLoot(db,reg,account,legendary.id,"cook",0);
  equipInventoryItem(db,reg,account,{itemId:first.id,roleId:"cook",slotId:first.equipSlots[0]});
  const details=JSON.stringify({hours:1,quality:99,tables:0,tipCents:0,basis:"quality",...gradeChances(99)});
  db.prepare("INSERT INTO shift_loot(shift_id,character_id,hour,role_id,offer_id,item_id,price_cents,discount_percent,details_json,state) VALUES(?,?,1,'cook',?,?,?,0,?,'open')")
    .run(shift.id,id,randomUUID(),second.id,second.priceCents,details);
  db.prepare("INSERT INTO action_progress(character_id,node,xp) VALUES(?,'cook/fundamentals',?)").run(id,preview?99:100);
  if(!preview)specialize(db,reg,id,{node:"cook/fundamentals",perk:"cook-fundamental-1~2",level:0});
  const {round,endsAt}=auctionWindow();
  db.prepare("INSERT INTO world_shop_days(day,item_id,price_cents,stock_limit) VALUES(?,?,?,2)")
    .run(round,first.id,first.priceCents*10);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  if(render)mkdirSync(process.env.RRO_TEST_CAPTURES||"run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"editions.log"),"--script","../../tools/three/check-editions.gd"
  ],{windowsHide:true,timeout:36000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,RRO_TEST_FIRST:first.id,RRO_TEST_PREVIEW:preview?"1":"0",
    RRO_TEST_EXTRA:extra.map(item=>item.id).join(","),RRO_TEST_LEGENDARY:legendary.id,RRO_CAREER_TOKEN:sessionToken,
    RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/ERROR|WARNING/);
  if(preview){
    assert.match(output,/Level one preview and creator stats and skills verified/);
    assert.equal(db.prepare("SELECT count(*) n FROM world_bids").get().n,0);
    assert.equal(db.prepare("SELECT count(*) n FROM characters WHERE account_id=?").get(account.id).n,2);
    assert.equal(db.prepare("SELECT count(*) n FROM pending_character_fees WHERE character_id<>?").get(id).n,0);
    assert.equal(db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?").get(account.id).cash_cents,reg.startingCashCents-100_000);
  }else{
    assert.match(output,/Gear editions verified/);
    const rows=db.prepare("SELECT role_id,item_id FROM character_role_loadouts WHERE character_id=?").all(id);
    assert.deepEqual(rows.filter(x=>x.role_id==="cook").map(x=>x.item_id).sort(),[first.id,legendary.id].sort());
    assert.deepEqual(rows.filter(x=>x.role_id!=="cook").map(x=>x.item_id).sort(),[first.id,second.id].sort());
    const bid=db.prepare("SELECT bid,result FROM world_bids WHERE day=? AND character_id=?").get(round,id);
    assert.equal(bid.result,"pending");
    assert.equal(bid.bid,first.priceCents*10+200);
    const chair=db.prepare(`SELECT b.bid,b.result,l.item_id FROM furniture_bids b JOIN furniture_lots l USING(round,collection)
      WHERE b.round=? AND b.character_id=? AND b.collection='royale'`).get(round,id);
    assert.equal(chair.result,"pending");
    const read=()=>db.prepare("SELECT i.quantity,c.cash_cents cash FROM character_inventory i JOIN characters c ON i.character_id=c.id WHERE c.id=? AND i.item_id=?").get(id,first.id);
    const before=read();
    assert.equal(before.quantity,2);
    assert.equal(before.cash,reg.startingCashCents-second.priceCents);
    settleAuctions(db,reg,endsAt);
    settleAuctions(db,reg,endsAt+1);
    assert.deepEqual({...read()},{quantity:3,cash:before.cash-bid.bid-chair.bid});
    const storage=JSON.parse(db.prepare("SELECT storage_json FROM player_housing WHERE character_id=?").get(id).storage_json);
    assert.equal(storage.filter(item=>item.definitionId===chair.item_id).length,1);
    assert.equal(db.prepare("SELECT result FROM world_bids WHERE day=? AND character_id=?").get(round,id).result,"won");
    console.log("Godot gear and furniture bids stayed pending until close. Each lot paid and delivered once after settlement replay.");
  }
}finally{
  live.stop();
  ws.close();
  http.close();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
