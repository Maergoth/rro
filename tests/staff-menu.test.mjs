import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {houseBarWells} from "../dist/server/bar-access.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {restaurantMenu} from "../dist/server/menu.js";
import {visitMenu} from "../dist/server/visit-menu.js";

test("only servers on this shift can pick up a fresh, read-only guest menu",async t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,21)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop();db.close()});
  const {account,sessionToken}=signup(db,reg,{username:"Stand",displayName:"Stand",email:"stand@test.invalid",password:randomUUID()});
  const region="us-mid-atlantic";
  const [home,other]=live.listRestaurants(region).filter(r=>r.isNpc);
  const request=async (status=200,id=home.id,token=sessionToken)=>{
    const result=await fetch("http://127.0.0.1:"+server.address().port+"/v1/restaurants/"+id+"/menu/guest",
      {headers:{authorization:"Bearer "+token}});
    const copy=await result.json();
    assert.equal(result.status,status,JSON.stringify(copy).slice(0,200));
    return copy;
  };
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,home.id,region,"server",Date.now());
  const shiftId=live.openShift(home.id,account).id;
  await request(401,home.id,"invalid");
  await request(403);
  live.join(account,shiftId,{kind:"employee",roleId:"server"});
  await request(403,other.id);
  const board=restaurantMenu(db,home.id,houseBarWells(db,reg,home.id).length>0);
  const guest=visitMenu(db,home.id,reg,board);
  const changes=()=>db.prepare("SELECT total_changes() n").get().n;
  const before=changes();
  const copy=await request();
  assert.deepEqual(Object.keys(copy).sort(),["menu","shiftId","soldOut"]);
  assert.equal(copy.shiftId,shiftId);
  assert.deepEqual(copy.menu,guest);
  assert.ok(copy.menu.some(item=>item.course==="side"));
  assert.equal(changes(),before,"reading must not write, reserve or place an order");
  db.prepare("DELETE FROM protein_lots WHERE restaurant_id=?").run(home.id);
  const empty=await request();
  assert.deepEqual(empty.soldOut,guest.filter(item=>item.course==="main").map(item=>item.id));
  const role=db.prepare("UPDATE shift_presences SET role_id=? WHERE character_id=?");
  role.run("cook",account.characterId);
  await request(403);
  role.run("server",account.characterId);
  live.leave(account,shiftId);
  await request(403);
});
