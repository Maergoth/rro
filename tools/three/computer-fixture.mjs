// Run with GODOT set to a Godot 4.4 console binary. Only a temporary profile
// and a memory database are used. The test does not need a running game.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {join} from "node:path";
import {mkdtempSync} from "node:fs";
import {tmpdir} from "node:os";

const directory=process.env.RRO_FIXTURE_DIST || "dist";
const load=file=>import("../../"+directory+"/server/"+file+".js");
const {signup}=await load("auth"),{createDatabase}=await load("database");
const {loadContent}=await load("content"),{LiveService}=await load("live-service");
const {getLayout}=await load("layout-service"),{markWorkPoints}=await load("floor-work");
const {createHttpServer}=await load("http-server"),{supplier}=await load("supplier");
const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1);
const server=createHttpServer(db,reg,live);
const tmp=mkdtempSync(join(tmpdir(),"rro-office-"));
const {id,region_id}=db.prepare("SELECT id,region_id FROM restaurants WHERE id='rr-harbor-light'").get();
const [owner,worker]=["owner","employee"].map(name=>signup(db,reg,{
  username:name,displayName:name,email:name+"@example.invalid",password:"Supply!1234"}));

async function run(user,role){
  const mode=process.argv.includes("--render")?["--resolution","1600x900","--position","5000,5000"]:["--headless"];
  const game=spawn(process.env.GODOT||"godot",[...mode,"--audio-driver","Dummy",
    "--path","apps/client-godot","--log-file",join(tmp,role+".log"),"--script","../../tools/three/check-computer.gd"],
    {windowsHide:true,timeout:30000,env:{...process.env,APPDATA:tmp,LOCALAPPDATA:tmp,HOME:tmp,
      XDG_DATA_HOME:tmp,XDG_CACHE_HOME:tmp,XDG_CONFIG_HOME:tmp,RRO_OFFICE_TEST:role,
      RRO_FOOD_REGION:region_id,RRO_FOOD_CHARACTER:user.account.characterId,
      RRO_OFFICE_HOUSE:id,RRO_CAREER_TOKEN:user.sessionToken,
      RRO_CAREER_URL:"http://127.0.0.1:"+server.address().port}});
  let output="";
  for(const stream of [game.stdout,game.stderr])stream.on("data",chunk=>{output+=chunk;process.stdout.write(chunk)});
  const [code]=await once(game,"close");
  assert.equal(code,0);
  assert.doesNotMatch(output,/ERROR(?!: Failed to read the root certificate store\.)|WARNING/);
  assert.match(output,/Office verified/);
}

try{
  const plan=getLayout(db,reg,id,false);
  db.prepare("UPDATE restaurants SET is_npc=0,owner_character_id=?,treasury_cents=5000000 WHERE id=?").run(owner.account.characterId,id);
  db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,3,'{}')").run(owner.account.characterId);
  db.prepare("INSERT INTO employments (id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES ('hire',?,?,?,'server',?)")
    .run(worker.account.characterId,id,region_id,Date.now());
  supplier(db,reg,owner.account,{restaurantId:id,action:"buy",sku:"cargo-bicycle-00",initialSetup:true});
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  await run(owner,"owner");
  assert.equal(db.prepare("SELECT route FROM restaurant_dispatch WHERE restaurant_id=?").get(id).route,"lunch");
  const hires=db.prepare("SELECT * FROM restaurant_employees WHERE restaurant_id=? AND profile IS NOT NULL").all(id);
  assert.equal(hires.length,1);
  assert.equal(hires[0].role_id,"cook");
  assert.equal(hires[0].slot_index,1);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM ledger_entries WHERE restaurant_id=? AND category='npc-hiring'").get(id).n,3);
  assert.equal(db.prepare("SELECT cents FROM restaurant_wages WHERE restaurant_id=? AND role_id='server'").get(id).cents,1850);
  assert.deepEqual(JSON.parse(db.prepare("SELECT grants FROM company_access WHERE restaurant_id=?").get(id).grants),["deliveries"]);
  const shift=live.openShift(id,owner.account,2,2);
  const {Coworkers}=await load("coworkers");
  const cook=new Coworkers(db).floor(shift.id,id).find(p=>p.name===JSON.parse(hires[0].profile).name);
  assert.ok(cook && cook.homeRoleId==="cook" && cook.rarity==="epic" && !cook.bonusActive);
  live.join(worker.account,shift.id,{kind:"employee",roleId:"server"});
  markWorkPoints(plan,reg);
  const target=plan.objects.filter(o=>["office-desk","manager-console"].includes(o.definitionId)).flatMap(o=>plan.interactionPoints[o.id]??[])[0];
  db.prepare("UPDATE shift_presences SET position_x=?,position_y=? WHERE character_id=?").run(target.x,target.y,worker.account.characterId);
  await run(owner,"sections");
  await run(worker,"staff");
  assert.equal(db.prepare("SELECT COUNT(*) n FROM company_logins").get().n,0);
}finally{
  server.close();
  live.stop();
  db.close();
}
