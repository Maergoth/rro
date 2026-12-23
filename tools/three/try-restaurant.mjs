// Disposable playroom. The Godot window owns the lifetime of the loopback server.
import {spawn} from "node:child_process";
import {once} from "node:events";
import {randomUUID} from "node:crypto";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {signup} from "../../dist/server/auth.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {attachRealtime} from "../../dist/server/realtime.js";
import {garage,supplier} from "../../dist/server/supplier.js";
import {editParking,foundRestaurant} from "../../dist/server/layout-service.js";

const reg=loadContent(),db=createDatabase(":memory:",reg);
const live=new LiveService(db,reg,10,5);
const server=createHttpServer(db,reg,live),socket=attachRealtime(server,db,live);
const test=process.argv.includes("--test"),market=process.argv.includes("--market"),headless=test&&!process.argv.includes("--render");
try{
  const {account,sessionToken}=signup(db,reg,{username:"studio_driver",displayName:"River",email:"river@example.invalid",password:randomUUID()});
  db.prepare("INSERT INTO households(character_id,phone,provisions) VALUES(?,1,'{}')").run(account.characterId);
  if(market){
    db.prepare("UPDATE characters SET home_region_id='us-mid-atlantic' WHERE id=?").run(account.characterId);
  }else{
    const r=foundRestaurant(db,reg,account,{name:"Olive & Oak",regionId:"us-mid-atlantic"});
    db.prepare("UPDATE characters SET home_region_id=?, cash_cents=15000000 WHERE id=?").run(r.regionId,account.characterId);
    db.prepare("UPDATE restaurants SET treasury_cents=8000000 WHERE id=?").run(r.id);
    const sku="vesper-wedge-supercar-10";
    garage(db,reg,account,{action:"buy",sku});
    for(const item of ["catering-van-10","open-sign-10"])supplier(db,reg,account,{action:"buy",sku:item,restaurantId:r.id});
    editParking(db,reg,account,r.id,{bay:1,slot:"front",sku:"wheel-stop-10"});
  }
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  live.start(market);
  const game=spawn(process.env.GODOT||"godot",["--path","apps/client-godot",...(headless?["--headless"]:["--resolution","1440x900",...(test?["--position","5000,5000"]:[])]),
    "--script","../../tools/three/try-restaurant.gd","--","http://127.0.0.1:"+server.address().port,...process.argv.slice(2)],
    {windowsHide:test,stdio:"inherit",env:{...process.env,RRO_DEMO_TOKEN:sessionToken},...(test?{timeout:42000}:{})});
  const [status]=await once(game,"exit");
  process.exitCode=status??1;
}finally{
  live.stop();await socket.close();server.close();db.close();
}
