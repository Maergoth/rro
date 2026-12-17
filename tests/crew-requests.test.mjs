import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {LiveService} from "../dist/server/live-service.js";
import {crewCues,CrewRequests} from "../dist/server/crew-requests.js";

const names={server:"Kat",manager:"Ron",chef:"Maya","host-busser":"Kim",cook:"Leo",bartender:"Chi",dishwasher:"Al"};
function scene(){
  return {
    serverTime:120000,shift:{id:"lunch",state:"open",serviceMode:"open"},
    dutySlots:Object.entries(names).map(([id,name])=>({id,staffing:"npc",npc:{name,roleId:id}})),
    presences:["me","other"].map(characterId=>({characterId,kind:"employee",x:1,y:2})),
    layout:{crewPositions:Object.keys(names).map(id=>({id,x:3,y:2}))},
    trainingTables:[],tasks:[],parties:[],cleanup:{},kitchen:{},pass:[],
    hostStand:{tables:[{partyId:"party",tableLabel:"T8",serverId:"me"}]},
  };
}
const late={id:"ticket",table:"T8",dueAt:105000,server:"Kat",ready:false,course:"Entree",items:[{stage:"heat"}]};

test("A coworker must reach the intended player, speaks once and yields to work",()=>{
  const r=new CrewRequests(),s=scene();
  s.kitchen.tickets=[late];
  const view=(player="me")=>r.view(s,player,"cook");
  const route=()=>r.routes("lunch",s.presences.map(p=>({id:p.characterId})),s.serverTime);
  assert.equal(view(),undefined);
  view("other");
  s.serverTime+=3000;
  assert.equal(view(),undefined);
  assert.equal(view("other"),undefined);
  assert.deepEqual(route(),[{slotId:"server",playerId:"me"}]);
  const server=s.layout.crewPositions[0];
  server.round={intent:"coach",partnerId:"other"};
  assert.equal(view(),undefined);
  server.round.partnerId="me";
  const msg=view();
  assert.equal(msg.speaker,"Kat");
  assert.match(msg.text,/Table 8/);
  assert.equal(msg.until,s.serverTime+7000);
  assert.equal(view(),msg);
  assert.equal(view("other"),undefined);
  s.dutySlots[0].npc.activityId="server-delivery-seat-match";
  assert.equal(view(),undefined);
  assert.deepEqual(route(),[]);
  s.serverTime+=51000;
  view();
  assert.deepEqual(route(),[],"same overdue ticket does not repeat immediately");
  s.kitchen.tickets=[{...late,id:"new",recook:true}];
  s.serverTime+=3000;
  view();
  assert.equal(route().length,1);
  assert.notEqual(route()[0].slotId,"server","another worker can ask while Kat is carrying something");
  s.kitchen.tickets[0].ready=true;
  assert.equal(view(),undefined);
  assert.deepEqual(route(),[],"work was done en route");
});

test("Role calls follow real prep, dish, dining, bar and equipment state",()=>{
  const s=scene();
  const cues=(role,id="me")=>crewCues(s,role,id).map(c=>c.text).join("\n");
  for(const role of Object.keys(names))assert.equal(cues(role),"");
  s.shift.serviceMode="prep";
  s.pantry=[{ingredient:"tomato",label:"Tomato",whole:1}];
  s.wholeStock=[{protein:"steak",units:1}];
  s.proteinCatalog=[{protein:"steak",label:"Steak"}];
  s.prepTargets={proteins:{steak:{needed:2}},ingredients:{tomato:{needed:1}}};
  assert.match(cues("cook"),/steak/);
  assert.match(cues("chef"),/tomato/);
  s.pantry[0].whole=0;
  s.prepTargets.proteins.steak.needed=0;
  assert.equal(cues("cook"),"");
  const salad={sideId:"caesar-side",label:"Side Caesar",hot:false,needed:0,ready:0,cooking:0};
  s.kitchen.sideOrders=[salad];
  assert.match(cues("cook"),/batch of Side Caesar/);
  salad.cooking=2;
  assert.equal(cues("cook"),"");
  s.shift.serviceMode="open";
  salad.needed=3;
  assert.match(cues("chef"),/1 more portion of Side Caesar/);
  salad.ready=1;
  assert.equal(cues("chef"),"");
  s.tasks=[{id:"t",state:"open",createdAt:1000,activityId:"server-contextual-greeting",partyId:"party"}];
  assert.match(cues("server"),/Table 8/);
  assert.equal(cues("server","other"),"");
  s.hostStand.tables[0].greeterId="someone";
  assert.equal(cues("server"),"");
  s.bar={tickets:[{id:"order",tableLabel:"T8",label:"Frozen lime",dueAt:10000}],ready:[],inventory:[]};
  assert.match(cues("bartender"),/Frozen lime/);
  s.bar.tickets[0].claimedByCharacterId="other";
  assert.equal(cues("bartender"),"");
  s.bar.ready.push({id:"glass",label:"Frozen lime",tableLabel:"T8"});
  assert.equal(cues("server"),"","the planned server gets no calls for another greeter");
  assert.match(cues("server","someone"),/ready at the bar/);
  s.cleanup={maintenance:1,pit:{dirty:9,dirtyCapacity:10,clean:0,cleanCapacity:10}};
  assert.match(cues("dishwasher"),/dish pit/);
  assert.match(cues("manager"),/repair/);
  s.tasks=[{id:"arrival",state:"open",createdAt:1000,activityId:"host-busser-arrival-dialogue"}];
  assert.match(cues("host-busser"),/stand/);
});

test("An opening crew member walks over and speaks on a real career floor",t=>{
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"CrewCall",displayName:"Ash",email:"crew@test.invalid",password:randomUUID()});
  const house="rr-bellwether";
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'dishwasher',? FROM restaurants WHERE id=?`).run(randomUUID(),account.characterId,Date.now(),house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:"dishwasher"});
  const lines=new Set();
  for(let i=0;i<45;i++){
    t.mock.timers.tick(1000);
    live.heartbeat(account,shift);
    const frame=live.snapshot(shift);
    const view=live.view(frame,account.characterId);
    assert.equal(frame.crewRequest,undefined);
    if(!view.crewRequest)continue;
    const msg=view.crewRequest;
    const npc=view.layout.crewPositions.find(p=>p.id===msg.slotId);
    const worker=view.presences.find(p=>p.characterId===account.characterId);
    assert.equal(npc.round.intent,"coach");
    assert.equal(npc.round.partnerId,account.characterId);
    assert.ok(Math.hypot(npc.x-worker.x,npc.y-worker.y)<=3.5);
    lines.add(msg.id);
  }
  assert.equal(lines.size,1);
});
