import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {signup,authenticateSession} from "../../dist/server/auth.js";
import {train} from "../../dist/server/training.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {changeHousing} from "../../dist/server/housing.js";
import {homeVisit,visitDirectory} from "../../dist/server/home-visits.js";
import {ensureLayout} from "../../dist/server/layout-service.js";

// A real purchase and two authenticated characters. No persistent writes.
export function parlorFixture() {
  const reg=loadContent(),db=createDatabase(":memory:",reg),regionId="us-mid-atlantic";
  function create(name){
    const {account:{characterId:id},sessionToken}=signup(db,reg,{username:name,password:"TestingGames123",email:name+"@test.invalid",displayName:name});
    train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
    buyStartingCar(db,reg,id,{bike:true});
    db.prepare("UPDATE characters SET home_region_id=?,cash_cents=2500000 WHERE id=?").run(regionId,id);
    return {id,sessionToken,sessionId:authenticateSession(db,sessionToken).sessionId};
  }
  const host=create("Morgan"),guest=create("Cameron");
  const lease=changeHousing(db,host.id,{action:"rent",listingId:"townhouse",regionId,version:0});
  lease.home.layout.objects.push(...["pool-table","dart-board","pinball"].map((definitionId,i)=>
    ({id:"new-game-"+i,definitionId,x:[0,5,7][i],y:0,rotation:0})));
  const saved=changeHousing(db,host.id,{action:"save",layout:lease.home.layout,regionId,version:lease.version});
  const visit=(who,action,params={},now)=>homeVisit(db,who.id,who.sessionId,{action,ownerId:host.id,...params},now);
  function grant(who){
    visit(host,"grant",{code:visitDirectory(db,who.id).code,access:"key"});
    return who;
  }
  grant(guest);
  return {db,reg,host,guest,saved,visit,addGuest:name=>grant(create(name))};
}

// Add a cabinet to a real NPC layout. Complete the greet only. The diner is
// still seated and must request permission to stand through guest.seat.
export function restaurantGame({db,reg,guest},live){
  const account=authenticateSession(db,guest.sessionToken).account;
  const region="us-mid-atlantic",venue=live.listRestaurants(region).find(r=>r.isNpc);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES('games-job',?,?,?,?,?)")
    .run(guest.id,venue.id,region,"server",Date.now());
  ensureLayout(db,reg,venue.id);
  db.prepare("INSERT INTO object_instances(id,restaurant_id,definition_id,grid_x,grid_y,placed_at,updated_at) VALUES('game-dart',?,'dart-board',10,0,0,0)")
    .run(venue.id);
  const shiftId=live.visitNpc(venue.id,account).id;
  const {partyId}=live.join(account,shiftId,{kind:"guest",partySize:1});
  const task=db.prepare("SELECT * FROM service_tasks WHERE party_id=? ORDER BY rowid LIMIT 1").get(partyId);
  db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),task.id);
  live.finishTask(task,reg.activityById.get(task.activity_id),null,92);
  const presence=()=>db.prepare("SELECT away_from_table AS away FROM shift_presences WHERE character_id=? AND service_shift_id=?").get(guest.id,shiftId);
  const position=()=>db.prepare("UPDATE shift_presences SET position_x=11,position_y=3.5 WHERE character_id=? AND service_shift_id=?").run(guest.id,shiftId);
  return {shiftId,account,partyId,presence,position};
}
