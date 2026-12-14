// An isolated kitchen with one partial double, one plate to finish and one pickup.
// Set GODOT to an executable and run after building the server. Add --render for PNGs.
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
import {LiveService} from "../../dist/server/live-service.js";
import {startMeal} from "../../dist/server/meal-delivery.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";

const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true);
const http=createHttpServer(db,reg,live),realtime=attachRealtime(http,db,live);
const scratch=mkdtempSync(join(tmpdir(),"rro-pass-"));
try{
  const {account,sessionToken}=signup(db,reg,{username:"pass_test",displayName:"Rory",email:"pass@test.invalid",password:randomUUID()});
  const me=account.characterId;
  train(db,reg,me,{starter:true,points:1,strengths:["intellect","charisma","dexterity","luck","stamina"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,me,{bike:true});
  db.prepare("UPDATE style_profiles SET pending=0 WHERE character_id=?").run(me);
  db.prepare("INSERT INTO career_paths VALUES(?,?)").run(me,"solo");
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE id='rr-bellwether'").get();
  db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(house.region_id,me);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),me,house.id,house.region_id,"chef",Date.now());
  const shift=live.openShift(house.id,null).id;
  const parties=db.prepare("SELECT id FROM parties WHERE service_shift_id=?").all(shift).map(p=>p.id);
  while(parties.length<3){
    const id=live.createParty(shift,"npc",null,1);
    assert.ok(id);
    parties.push(id);
  }
  const setStage=(party,menuId,quantity,ages,next,recook=false)=>{
    const ctx={menuId,quantity,course:1,recook,...startMeal(menuId,1,Date.now()-Math.max(...ages)-21000)};
    db.prepare("UPDATE party_orders SET menu_id=?,quantity=? WHERE party_id=?").run(menuId,quantity,party);
    db.prepare("UPDATE service_tasks SET state='expired' WHERE party_id=?").run(party);
    for(let plate=1;plate<=quantity;plate++){
      const heat=live.createTask(shift,"cook-heat-control",party,null,{...ctx,plate});
      if(ages[plate-1])db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?")
        .run(Date.now()-ages[plate-1],heat);
    }
    return next?live.createTask(shift,next,party,null,ctx):null;
  };
  // The real-time grill can hold heat for as long as 150s plus a 12s grace.
  setStage(parties[0],"house",2,[170000]);
  const plate=setStage(parties[1],"tasting",2,[17000,9000],"chef-plate-inspection");
  setStage(parties[2],"special",1,[7800],"server-delivery-seat-match",true);
  db.prepare("UPDATE shift_cleanup SET dishes=4,trash=6 WHERE shift_id=?").run(shift);
  live.refillCleanup(shift);
  live.simulateNpc=()=>{};
  live.allocateCustomers=()=>null;
  live.start(false);
  http.listen(0,"127.0.0.1");
  await once(http,"listening");
  const render=process.argv.includes("--render");
  if(render)mkdirSync("run/models",{recursive:true});
  const game=spawn(process.env.GODOT || "godot",[
    ...(render?["--resolution","1600x900","--position","4000,4000","--disable-vsync"]:["--headless"]),
    "--path","apps/client-godot","--log-file",join(scratch,"pass.log"),
    "--script","../../tools/three/check-pass.gd","--",shift,plate,
  ],{windowsHide:true,timeout:35000,env:{...process.env,APPDATA:scratch,LOCALAPPDATA:scratch,HOME:scratch,
    XDG_DATA_HOME:scratch,XDG_CACHE_HOME:scratch,XDG_CONFIG_HOME:scratch,
    RRO_CAREER_TOKEN:sessionToken,RRO_CAREER_URL:"http://127.0.0.1:"+http.address().port}});
  let log="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{if(log.length<4096)log+=chunk});
  const [status]=await once(game,"close");
  assert.equal(status,0,log);
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)/);
  assert.match(log,/Verified pass/);
  console.log(log);
} finally {
  await realtime.close();
  http.close();
  live.stop();
  db.close();
  rmSync(scratch,{recursive:true,force:true});
}
