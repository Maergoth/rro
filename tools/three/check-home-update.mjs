// Run the pre-update API and client, stop both, then reopen their SQLite
// world, profiles and installed project using the development code.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {cpSync,mkdirSync,mkdtempSync,readFileSync,readdirSync,writeFileSync} from "node:fs";
import {rm} from "node:fs/promises";
import {resolve} from "node:path";
import {pathToFileURL} from "node:url";
import {copyCityProject} from "./city-test-package.mjs";

const [client,baseline]=process.argv.slice(2);
assert(client&&baseline,"Provide an extracted client and matching built server checkout.");
const release=JSON.parse(readFileSync(resolve(client,"rro-release.json"),"utf8"));
const root=resolve("run/world-pass");
mkdirSync(root,{recursive:true});
const work=mkdtempSync(resolve(root,"address-upgrade-"));
console.log(work,release.version);
const {exe,project}=copyCityProject(client,work,"game");
const cases=[
  {region:"us-gulf-coast",address:"151 Danneel Street"},
  {region:"jp-kanto",address:"17 Shiro Way"}
];

async function launch(world,region,stage,who){
  const key=region.region+"-"+stage;
  const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>!k.startsWith("RRO_")));
  const profile=resolve(work,who.id);
  mkdirSync(profile,{recursive:true});
  for(const k of ["APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CACHE_HOME","HOME","USERPROFILE","TEMP","TMP"])env[k]=profile;
  Object.assign(env,{HOME_STAGE:stage,HOME_ADDRESS:region.address,HOME_LOT:region.lot,HOME_SITE:region.site??"",
    RRO_TEST_URL:world.url,RRO_TEST_TOKEN:who.sessionToken});
  const child=spawn(exe,["--headless","--audio-driver","Dummy","--max-fps","60","--path",project,
    "--script",resolve("tools/three/check-home-update.gd")],{cwd:work,windowsHide:true,timeout:85000,env});
  let log="";
  for(const pipe of [child.stdout,child.stderr])pipe.on("data",chunk=>{
    log+=chunk;
    process.stdout.write(chunk);
    if(/SCRIPT ERROR:/.test(log))child.kill();
  });
  const [code]=await once(child,"close");
  writeFileSync(resolve(work,key+".log"),log);
  assert.equal(code,0);
  assert(log.includes("Home update passed "+stage+" "+region.address));
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
  world.leaveCity(world.db,who.id);
}

async function open(path){
  const api={};
  for(const mod of ["auth","content","database","http-server","live-service","realtime","training","starting-car",
    "personal-devices","city-world","city-presence","city-presence-store","city-home-frame","housing","home-visits"]){
    Object.assign(api,await import(pathToFileURL(resolve(path,"dist/server",mod+".js"))));
  }
  const reg=api.loadContent(resolve(path,"packages/game-data"));
  const db=api.createDatabase(resolve(work,"world.sqlite"),reg);
  api.ensureCityPresence(db);
  const live=api.LiveService.career(db,reg);
  const server=api.createHttpServer(db,reg,live);
  const channel=api.attachRealtime(server,db,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  return {...api,db,reg,url:"http://127.0.0.1:"+server.address().port,async close(){
    await channel.close();
    server.close();
    live.stop();
    db.close();
  }};
}

function player(w,region,username){
  const {account,sessionToken}=w.signup(w.db,w.reg,{username,password:"HouseTesting123!",email:username+"@test.invalid",displayName:username});
  const id=account.characterId,{sessionId}=w.authenticateSession(w.db,sessionToken);
  w.train(w.db,w.reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  w.buyStartingCar(w.db,w.reg,id,{bike:true});
  w.startingDevice(w.db,id);
  w.db.prepare("INSERT INTO career_paths VALUES(?,'solo')").run(id);
  w.db.prepare("UPDATE characters SET home_region_id=?,cash_cents=200000000 WHERE id=?").run(region,id);
  w.db.prepare("INSERT INTO personal_vehicles (character_id,sku,selected) VALUES(?, 'boardwalk-surf-wagon-00',1)").run(id);
  return {id,sessionId,sessionToken};
}

function position(w,city,who,p){
  w.saveReturn(w.db).run(who.id,city.region,city.revision,p.x,p.y,p.z,p.yaw);
  w.resumeCity(w.db).run(who.id,city.region);
}

function access(w,r,access){
  w.homeVisit(w.db,r.owner.id,r.owner.sessionId,{action:"grant",code:w.visitDirectory(w.db,r.visitor.id).code,access});
}

async function populate(w){
  for(const [i,r] of cases.entries()){
    const city=w.getCity(r.region);
    const lot=city.ordinary.find(x=>x.address===r.address);
    assert(lot&&lot.facing===1&&!lot.lateral);
    r.lot=lot.id;
    r.owner=player(w,r.region,"AlexHouse"+i);
    r.visitor=player(w,r.region,"CaseyKey"+i);
    position(w,city,r.owner,w.doorstep(lot));
    await launch(w,r,"buy",r.owner);
    const {home}=w.housing(w.db,r.owner.id);
    assert.equal(home.address,r.address);
    r.site=home.siteId;
    r.plan=home.layout;
    access(w,r,"key");
    const plan=home.layout;
    const porch=w.cityWakePoint(lot,{x:plan.width*.5+.5,y:plan.height+1.4,yaw:0,floor:0},lot.tower?1:0,
      JSON.stringify([plan.width,plan.height,!!plan.buildSite,plan.upperFloors?.length??0]),"{}");
    for(const who of [r.owner,r.visitor])position(w,city,who,porch);
  }
}

async function verify(w){
  for(const r of cases){
    const {home}=w.housing(w.db,r.owner.id);
    assert.equal(home.siteId,r.site);
    assert.equal(home.address,r.address);
    assert.equal(home.parcel.id,r.lot);
    if(r.region==="jp-kanto"){
      const count=plan=>plan.objects.filter(x=>x.definitionId==="counter").length;
      assert.equal(count(home.layout),count(r.plan)+1);
    }else assert.deepEqual(home.layout,r.plan);
    await launch(w,r,"owner",r.owner);
    await launch(w,r,"visitor",r.visitor);
    access(w,r,"none");
    await launch(w,r,"locked",r.visitor);
  }
}

try{
  const before=await open(baseline);
  try{await populate(before);}finally{await before.close();}
  const development=resolve("apps/client-godot");
  for(const dir of ["runtime3d","scripts"])cpSync(resolve(development,dir),resolve(project,dir),{recursive:true});
  for(const dir of ["assets/objects",".godot/imported"])for(const file of readdirSync(resolve(development,dir))){
    if(file.startsWith("tokyo-"))cpSync(resolve(development,dir,file),resolve(project,dir,file));
  }
  const after=await open(".");
  try{await verify(after);}finally{await after.close();}
  console.log("Address upgrade passed",release.version);
}finally{
  assert.equal(project,resolve(work,"game"));
  await rm(project,{recursive:true,force:true,maxRetries:10,retryDelay:500});
}
