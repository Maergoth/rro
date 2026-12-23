// Real Godot client and server, one restaurant, one isolated profile. Use --render for screenshots.
// No flag covers supplies. Use --owner-duty or --employee for clock-in and Service Standards.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {foundRestaurant} from "../../dist/server/layout-service.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {TABLET_SKU,TABLET_PRICE} from "../../dist/server/pos.js";

const employee=process.argv.includes("--employee");
const duty=employee||process.argv.includes("--owner-duty");
if(duty){
  // Two New York periods. Keep time advancing for the real socket handshake.
  const actual=Date.now.bind(Date),offset=Date.UTC(2027,1,18,employee?17:12,30)-actual();
  Date.now=()=>actual()+offset;
}
const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,10,5,false,true);
const http=createHttpServer(db,reg,live),ws=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-office-"));
const render=process.argv.includes("--render");
try{
  const {account,sessionToken}=signup(db,reg,{username:"office_qa",displayName:"Sam",email:"office@example.invalid",password:randomUUID()+"Z9!"});
  const id=account.characterId,regionId="us-mid-atlantic";
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,1,'{}')").run(id);
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(id,"solo");
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(regionId,id);
  const house=employee?db.prepare("SELECT id FROM restaurants WHERE region_id=? AND is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get(regionId).id
    :foundRestaurant(db,reg,account,{name:"Juniper Diner",regionId,finance:true}).id;
  if(employee)db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),id,house,regionId,"server",Date.now());
  const personal=()=>db.prepare("SELECT cash_cents FROM characters WHERE id=?").get(id).cash_cents;
  const treasury=()=>db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(house).treasury_cents;
  const initial=personal(),funds=treasury();
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts WHERE restaurant_id=?").get(house).n,0);
  live.start(false);
  if(employee)live.openShift(house,null);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT||"godot",[
    ...(render?["--resolution","1600x900","--position","5000,5000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"office.log"),"--script","../../tools/three/check-office.gd"
  ],{windowsHide:true,timeout:43000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,RRO_CAREER_TOKEN:sessionToken,
    RRO_CLOCK_JOB:duty?(employee?"server":"cook"):"",RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/ERROR(?!: Failed to read the root certificate store\.)|WARNING/);
  // Closing the client clocks the worker out. A few seconds in the guide
  // can earn a cent or two, even though this test completes no tickets.
  const pay=db.prepare(`SELECT w.worked_ms,w.wage_cents,d.hourly_cents
    FROM shift_presences p JOIN shift_work w ON w.shift_id=p.service_shift_id AND w.character_id=p.character_id
    JOIN duty_slots d ON d.id=p.duty_slot_id
    WHERE p.character_id=? AND p.left_at IS NOT NULL`).get(id);
  assert.ok(pay,"worker clocked out");
  if(duty && !employee)assert.equal(pay.hourly_cents,3725);
  assert.equal(pay.wage_cents,Math.round(pay.worked_ms*pay.hourly_cents/3600000));
  assert.equal(personal(),initial+pay.wage_cents);
  if(duty){
    assert.match(output,/Duty forecast, standards and in-shift settings verified/);
  }else{
    assert.match(output,/Office ordering verified/);
    const cost=sku=>reg.supplies.flatMap(row=>row.variants).find(v=>v.key===sku).priceCents;
    assert.equal(treasury(),funds-cost("open-sign-00")-cost("open-sign-10")-TABLET_PRICE);
    assert.deepEqual(db.prepare("SELECT sku,bay FROM restaurant_supplies WHERE restaurant_id=? ORDER BY sku").all(house).map(x=>[x.sku,x.bay]),
      [["open-sign-00","sign"],["open-sign-10",null],[TABLET_SKU,null]]);
    const deliveries=db.prepare("SELECT sku,arrives_at FROM supply_shipments WHERE restaurant_id=?").all(house);
    assert.equal(deliveries.length,1);
    assert.equal(deliveries[0].sku,"open-sign-10");
    assert.ok(deliveries[0].arrives_at>Date.now()+3500000);
  }
}finally{
  live.stop();
  ws.close();
  http.close();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
