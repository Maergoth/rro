// After building the server and staging the art, point GODOT to the console
// executable and run node tools/three/social-fixture.mjs --render.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {closet} from "../../dist/server/closet.js";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {equipInventoryItem,grantShiftLoot} from "../../dist/server/inventory-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
// Hold NPC simulation still. Live WebSocket inputs still settle on the usual 1 Hz clock.
const live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live),ws=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-social-"));
const render=process.argv.includes("--render");
const house=db.prepare("SELECT id,region_id FROM restaurants WHERE id='rr-bellwether' AND is_npc=1").get();
function hire(name,items,appearance){
  const profile=signup(db,reg,{username:"fixture_"+name,displayName:name,
    email:name+"@example.invalid",password:randomUUID()+"Z9!"});
  const id=profile.account.characterId;
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],
    skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{walk:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
  const look={head:0,hair:0,tone:5,hair_primary:"221f25",hair_secondary:"5c473b",broad:false,beard:0,
    primary:"315746",secondary:"f4e7d6",top:0,apron:2,legs:0,shoes:0,earrings:false,towel:false,tray:false,...appearance};
  db.prepare("UPDATE characters SET home_region_id=?,creator_json=? WHERE id=?").run(house.region_id,JSON.stringify(look),id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,'cook',?)")
    .run(randomUUID(),id,house.id,house.region_id,Date.now());
  for(const item of items){
    grantShiftLoot(db,reg,profile.account,item.id,"cook",0);
    equipInventoryItem(db,reg,profile.account,{itemId:item.id,roleId:"cook",slotId:item.equipSlots.find(s=>s.startsWith("cook-"))});
  }
  return profile;
}

try{
  const set=reg.content.roleEquipment.items.filter(item=>item.edition?.setId==="on-the-line");
  assert.equal(set.length,4);
  const peer=hire("Mika",set.filter(i=>!i.restaurantOnly),{head:4,hair:4,tone:4,top:1,primary:"303746",secondary:"f6d99c",hair_secondary:"974933"}).account;
  const {account,sessionToken}=hire("Dev",[reg.roleEquipmentById.get("cook-pulse-timer"),reg.roleEquipmentById.get("high-tide-shirt")],
    {head:11,hair:14,tone:8,broad:true,top:0,primary:"266567",secondary:"d0f3e9"});
  const {id:shiftId}=live.openShift(house.id,null);
  live.join(peer,shiftId,{kind:"employee",roleId:"cook"});
  db.prepare("UPDATE restaurants SET owner_character_id=?,treasury_cents=100000 WHERE id=?").run(account.characterId,house.id);
  // Mika borrows a turner stocked earlier. The local owner will buy a different tool in the UI.
  db.prepare("INSERT INTO house_stock(id,restaurant_id,item_id,acquired_at) VALUES(?,?,?,?)").run(randomUUID(),house.id,"on-the-line-tool",Date.now());
  closet(db,reg,peer.characterId,{shiftId,action:"borrow",itemId:"on-the-line-tool"});
  // The local player joins through the actual game client. Place both
  // players in the same open aisle before the initial join response.
  let seeded=false;
  live.on("snapshot",(id,state)=>{
    if(seeded || id!==shiftId || !state.presences.some(p=>p.characterId===account.characterId))return;
    seeded=true;
    const place=db.prepare("UPDATE shift_presences SET position_x=?,position_y=?,direction_x=?,direction_y=? WHERE service_shift_id=? AND character_id=?");
    place.run(7.5,5.5,.27,.96,id,peer.characterId);
    place.run(5.6,8.2,.98,.20,id,account.characterId);
    live.handleCommand(peer,{id:randomUUID(),type:"social.dm",shiftId,
      payload:{targetId:account.characterId,text:"I’ll take the grill. Can you cover prep?"}});
  });
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"social.log"),
    "--script","../../tools/three/check-social.gd","--",shiftId,peer.characterId
  ],{windowsHide:true,timeout:48000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/SCRIPT ERROR|WARNING|ERROR:/);
  assert.match(output,/Verified player interaction/);
  assert.ok(seeded);
  const loan=db.prepare("SELECT borrower FROM house_stock WHERE restaurant_id=? AND item_id='high-tide-tool'").all(house.id);
  assert.equal(loan.length,1);
  assert.equal(loan[0].borrower,null);
  assert.equal(db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house.id).treasury_cents,87400);
  const seen=live.view(live.snapshot(shiftId),peer.characterId).social;
  assert.deepEqual(seen.messages.map(row=>row.fromId),[peer.characterId,account.characterId]);
  const log=db.prepare("SELECT result_json FROM command_log WHERE character_id=? AND command_type='social.mute' ORDER BY id")
    .all(account.characterId);
  assert.deepEqual(log.map(row=>JSON.parse(row.result_json).muted),[true,false]);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM character_mutes").get().n,0);
}finally{
  await ws.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
