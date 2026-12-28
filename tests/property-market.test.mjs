import {test} from "node:test";
import {atSign,visitListing} from "./property-walk.mjs";
import assert from "node:assert/strict";
import {once} from "node:events";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {loadContent} from "../dist/server/content.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {generatePlots,property,impact,debt,buildRate} from "../dist/server/plots.js";
import {regionalMarket,WAVE_MS} from "../dist/server/market.js";
import {editLot,expandRestaurant,foundRestaurant,getLayout} from "../dist/server/layout-service.js";

const reg=loadContent(), regionId="us-mid-atlantic";
function fixture(t){
  const db=createDatabase(":memory:",reg);
  const live=new ServiceAfterPrep(db,reg,10,5);
  t.after(()=>{live.stop();db.close();});
  const member=username=>signup(db,reg,{username,displayName:username,email:username+"@example.invalid",password:"abc123456!"});
  const wallet=a=>db.prepare("SELECT cash_cents AS cash FROM characters WHERE id=?").get(a.characterId).cash;
  return {db,live,member,wallet};
}

test("plot offers are stable per character with measurable district and clearing tradeoffs",()=>{
  assert.notDeepEqual(generatePlots("a"),generatePlots("b"));
  const kinds=new Set();
  for(let n=0;n<60;n++){
    const plots=generatePlots("owner"+n);
    assert.deepEqual(plots,generatePlots("owner"+n));
    assert.equal(new Set(plots.map(p=>p.id)).size,9);
    for(const area of ["City","Suburbs","Rural"])
      assert.deepEqual(plots.filter(p=>p.area===area).map(p=>p.structure),["Vacant","Empty shell","Furnished"]);
    const inn=plots.find(p=>p.area==="Rural"&&p.structure==="Furnished");
    assert(Math.ceil(inn.priceCents/5)<=319400);
    assert(plots[0].width<plots[6].width && plots[0].form>plots[6].form && plots[0].upkeepCents>plots[6].upkeepCents);
    assert(impact(plots[0]).arrivalRate>impact(plots[6]).arrivalRate);
    assert(impact(plots[3]).wear<impact(plots[6]).wear);
    for(const p of plots){
      assert(p.obstacles.length>0 && p.priceCents>0);
      for(const [i,o] of p.obstacles.entries()){
        kinds.add(o.kind);
        const r=o.span/2;
        assert(o.costCents>0 && o.x>=r && o.z>=r && o.x+r<=p.width/2 && o.z+r<=p.height/2);
        assert(o.x-r>=p.marked*4 || o.z+r<=p.height/2-8.6);
        assert(o.x-r>=p.building[0]/2+.4 || o.z-r>=p.building[1]/2+.95);
        assert(p.obstacles.slice(0,i).every(q=>Math.max(Math.abs(o.x-q.x),Math.abs(o.z-q.z))>=r+q.span/2));
      }
    }
  }
  assert.deepEqual(kinds,new Set(["Tree","Rock","Debris"]));
});

test("a $3,500 post-shopping balance covers the furnished rural deposit and retains a reserve",t=>{
  const {db,member,wallet}=fixture(t);
  const owner=member("newowner").account;
  const site=generatePlots(owner.characterId).find(p=>p.area==="Rural"&&p.structure==="Furnished");
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(350000,owner.characterId);
  const {id}=foundRestaurant(db,reg,owner,{name:"New Leaf",regionId,plotId:site.id,ownerOptIn:true,finance:true});
  const deposit=Math.ceil(site.priceCents/5);
  assert.equal(wallet(owner),350000-deposit);
  assert(wallet(owner)>=30000);
  assert.equal(debt(db,id),site.priceCents-deposit);
  assert(getLayout(db,reg,id).objects.length>0);
});

test("HTTP ownership needs a visit, explicit decision, authentic quote, cash and an available license",async t=>{
  const {db,live,member,wallet}=fixture(t);
  const {account,sessionToken}=member("landlord");
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  try{
    const headers={authorization:"Bearer "+sessionToken,"content-type":"application/json"};
    const url="http://127.0.0.1:"+server.address().port+"/v1/";
    const initial=await(await fetch(url+"bootstrap",{headers})).json();
    assert.deepEqual(initial.plots,generatePlots(account.characterId));
    const p=initial.plots[1];
    const buy=body=>fetch(url+"restaurants",{headers,method:"POST",body:JSON.stringify({name:"Big Table",regionId,...body})});
    assert.equal((await buy({plotId:p.id})).status,400);
    assert.equal((await buy({ownerOptIn:true})).status,400);
    assert.equal((await buy({ownerOptIn:true,plotId:generatePlots("other")[0].id})).status,400);
    assert.equal(wallet(account),reg.startingCashCents);
    const opts={plotId:p.id,ownerOptIn:true,priceCents:1,debtCents:0};
    const get=async(path,body)=>{
      const response=await fetch(url+path,{headers,method:body?"POST":"GET",body:JSON.stringify(body)});
      assert.equal(response.status,200);
      return response.json();
    };
    assert.equal((await buy({...opts,finance:true})).status,400);
    opts.site=await visitListing(db,regionId,get);
    await get("commute",{action:"presence",leave:true});
    assert.equal((await buy({...opts,finance:true})).status,409);
    await visitListing(db,regionId,get);
    db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(p.priceCents-1,account.characterId);
    assert.equal((await buy(opts)).status,409);
    const response=await buy({...opts,finance:true});
    assert.equal(response.status,201);
    const r=await response.json();
    assert.deepEqual(property(db,r.id),p);
    assert.equal(r.debtCents,p.priceCents-Math.ceil(p.priceCents/5));
    assert.equal(wallet(account),r.debtCents-1);
    assert.equal((await buy(opts)).status,409);
    const layout=getLayout(db,reg,r.id);
    assert.equal(layout.width,p.building[0]);
    assert.equal(layout.objects.length,0);
    assert.equal(layout.treasuryCents,800000);
    assert.equal((await fetch(url+"restaurants/"+r.id+"/crew",{headers})).status,200);
  } finally {server.close();}
});

test("owner alone funds clearing and construction, with transactional rollbacks and per-shift principal",t=>{
  const {db,live,member,wallet}=fixture(t);
  const owner=member("builder").account,staff=member("porter").account;
  const p=generatePlots(owner.characterId)[6];
  const {id}=foundRestaurant(db,reg,owner,{regionId,name:"Little Oak",plotId:p.id,ownerOptIn:true,finance:true});
  const layout=()=>getLayout(db,reg,id), treasury=()=>layout().treasuryCents;
  const act=body=>editLot(db,reg,owner,id,body);
  const room=(width,height)=>expandRestaurant(db,reg,owner,id,{width,height});
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run("bk",staff.characterId,id,regionId,"cook",Date.now());
  assert.throws(()=>live.openShift(id,staff),/first room/);
  const bill=debt(db,id),cash=wallet(owner);
  const clear={action:"clear",id:p.obstacles[0].id,costCents:1};
  for(const body of [clear,{action:"borrow"},{action:"repay"}])assert.throws(()=>editLot(db,reg,staff,id,body));
  db.prepare("UPDATE restaurants SET treasury_cents=0 WHERE id=?").run(id);
  for(const body of [clear,{action:"repay"}])assert.throws(()=>act(body),/funds/);
  assert.equal(debt(db,id),bill);
  assert.equal(layout().lot.obstacles.length,p.obstacles.length);
  assert.equal(act({action:"borrow"}).layout.treasuryCents,100000);
  assert.equal(debt(db,id),bill+100000);
  assert.equal(act(clear).costCents,p.obstacles[0].costCents);
  assert.throws(()=>act(clear),/already cleared/);
  assert.throws(()=>room(p.width+1,12),/property line/);
  assert.throws(()=>room(p.width,p.height-2),/obstacles/);
  assert.equal(treasury(),100000-p.obstacles[0].costCents);
  db.prepare("UPDATE restaurants SET treasury_cents=800000 WHERE id=?").run(id);
  act({action:"repay"});
  assert.equal(debt(db,id),bill);
  const item={action:"place",sku:"waiting-bench-00",x:3,z:3,rotation:0};
  const bench=act(item).layout.outside[0];
  assert.throws(()=>act(item),/overlaps/);
  assert.throws(()=>room(8,8),/outdoor/);
  assert.throws(()=>act({action:"swap",id:bench.id,sku:"waiting-bench-01",replaceSku:"stale"}),/changed/);
  assert.throws(()=>act({action:"move",id:bench.id,x:2.1,z:4,rotation:30}),/quarter/);
  assert.equal(act({action:"move",id:bench.id,x:5.25,z:3,rotation:90}).costCents,0);
  assert.equal(room(8,8).costCents,64*buildRate);
  assert.throws(()=>act(item),/building/);
  assert.equal(act({action:"remove",id:bench.id}).layout.outside.length,0);
  const shift=live.openShift(id,owner);
  assert.throws(()=>live.join(staff,shift.id,{kind:"employee",roleId:"owner"}),/valid role/);
  live.closeShift(shift.id);
  assert.equal(debt(db,id),Math.max(0,bill-25000));
  assert.equal(wallet(owner),cash);
  assert.equal(wallet(staff),reg.startingCashCents);
});

test("crew, visiting players and two restaurants compete for finite regional arrivals across shifts",t=>{
  t.mock.timers.enable({apis:["Date"],now:Math.floor(Date.now()/WAVE_MS)*WAVE_MS+5000});
  const {db,live,member,wallet}=fixture(t);
  const a=member("oakowner").account,b=member("pineowner").account;
  const first=foundRestaurant(db,reg,a,{name:"Oak",regionId,finance:true}),second=foundRestaurant(db,reg,b,{name:"Pine",regionId,finance:true});
  const openingDebt=debt(db,first.id);
  const server=member("waiter").account,cook=member("linecook").account;
  for(const [acct,role] of [[server,"server"],[cook,"cook"]])
    db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
      .run(role,acct.characterId,first.id,regionId,role,Date.now());
  const x=live.openShift(first.id,a),y=live.openShift(second.id,b);
  const market=()=>regionalMarket(db,reg,regionId);
  const draw=id=>market().places.find(p=>p.id===id).share;
  assert.equal(market().used,10);
  assert.equal(draw(first.id)+draw(second.id),100);
  assert.ok(draw(first.id)>0&&draw(second.id)>0);
  assert.throws(()=>live.crewBoard(b,first.id),/team/);
  live.join(server,x.id,{kind:"employee",roleId:"server"});
  live.join(cook,x.id,{kind:"employee",roleId:"cook"});
  const team=live.crewBoard(server,first.id);
  assert.equal(team.roles.length,6);
  assert.equal(team.roles.reduce((n,r)=>n+r.capacity,0),9);
  assert.deepEqual(team.roles.flatMap(r=>r.working).sort(),["linecook","waiter"]);
  const faces=team.roles.flatMap(r=>r.faces);
  const floor=live.snapshot(x.id);
  const names=slots=>slots.filter(s=>s.staffing==="npc").map(s=>s.npc.name).sort();
  assert.deepEqual(faces.filter(p=>p.npc).map(p=>p.name).sort(),names(floor.dutySlots));
  assert.equal(faces.length,9);
  for(const p of floor.presences){
    const face=faces.find(f=>f.name===p.name);
    assert(!face.npc);
    for(const field of ["creator","accessories","equippedItemIds","hairStyle","hairColor","primaryColor","secondaryColor","skinTone"])
      assert.deepEqual(face[field],p[field]);
    assert(!("id" in face));
  }
  const cover=floor.dutySlots.find(s=>s.roleId==="server" && s.staffing==="npc");
  db.prepare("UPDATE duty_slots SET cover_role='cook' WHERE id=?").run(cover.id);
  const moved=live.crewBoard(a,first.id).roles.flatMap(r=>r.faces).find(p=>p.name===cover.npc.name);
  assert.equal(moved.homeRoleId,"server");
  assert.equal(moved.roleId,"cook");
  db.prepare("UPDATE duty_slots SET cover_role=NULL WHERE id=?").run(cover.id);
  db.prepare("UPDATE restaurants SET npc_staff=0 WHERE id=?").run(first.id);
  const short=live.crewBoard(a,first.id);
  assert.equal(short.roles.flatMap(r=>r.faces).length,2);
  assert.equal(short.roles.reduce((n,r)=>n+r.vacancies,0),7);
  db.prepare("UPDATE restaurants SET npc_staff=1 WHERE id=?").run(first.id);
  assert.equal(team.rivals.length,2);
  live.leave(server,x.id);
  assert(live.crewBoard(a,first.id).roles.some(r=>r.team.includes("waiter") && !r.working.length));
  live.join(server,y.id,{kind:"guest",partySize:2});
  const before=wallet(server);
  const challenge=()=>live.handleCommand(server,{id:"restricted",type:"guest.challenge",shiftId:y.id,payload:{challenge:"allergy-declaration"}});
  for(const house of [first,second]){
    assert.throws(challenge,/three local NPC/);
    assert.equal(wallet(server),before);
    // Seed three prior clears without using up this wave's regional demand.
    for(const {id} of db.prepare("SELECT id FROM restaurants WHERE region_id=? AND is_npc=1 ORDER BY id LIMIT 3").all(regionId)){
      const shift=house.id+id;
      db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at,closed_at) VALUES(?,?,'closed',1,2,2)").run(shift,house.id);
      db.prepare("INSERT INTO rival_attempts VALUES(?,?,?,70,3,1)").run(shift,house.id,id);
    }
  }
  live.handleCommand(server,{id:"guest-order",type:"guest.challenge",shiftId:y.id,payload:{challenge:"allergy-declaration"}});
  assert(wallet(server)<before);
  assert.equal(debt(db,first.id),openingDebt);
  assert.equal(market().used,10);
  const update=db.prepare("UPDATE restaurants SET rating=?,sanitation=? WHERE id=?");
  update.run(4.9,100,first.id);
  update.run(2.1,65,second.id);
  const high=draw(first.id);
  assert(high>60 && draw(second.id)<40);
  const spec=property(db,second.id);
  db.prepare("UPDATE restaurant_plots SET site_json=? WHERE restaurant_id=?").run(JSON.stringify({...spec,form:10,function:10}),second.id);
  assert(draw(first.id)<high);
  const budget=market().budget;
  let total=market().used;
  while(total<budget){
    db.prepare("UPDATE parties SET departed_at=? WHERE departed_at IS NULL AND party_kind='npc'").run(Date.now());
    const arrival=live.allocateCustomers(regionId,5);
    assert(arrival && arrival.size>0 && arrival.size<=5);
    total+=arrival.size;
    assert(total<=budget);
  }
  assert.equal(market().remaining,0);
  assert.equal(market().used,budget);
  assert(market().served.get(first.id)>market().served.get(second.id));
  assert.equal(live.allocateCustomers(regionId,3),null);
  live.closeShift(x.id);
  live.openShift(first.id,a);
  assert.equal(new ServiceAfterPrep(db,reg,10,5).allocateCustomers(regionId,2),null);
  const upcoming=regionalMarket(db,reg,regionId,market().resetsAt);
  assert.equal(upcoming.remaining,upcoming.budget);
  assert.equal(live.listRestaurants(regionId).find(r=>r.id===first.id).market.remaining,0);
});

test("simultaneous HTTP purchases publish one site to both clients without exposing either wallet",async t=>{
  const {db,live,member,wallet}=fixture(t);
  const accounts=[member("north"),member("south")];
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  try{
    const url="http://127.0.0.1:"+server.address().port+"/v1/";
    const headers=p=>({authorization:"Bearer "+p.sessionToken,"content-type":"application/json"});
    const read=async p=>{
      const response=await fetch(url+"world",{headers:headers(p)});
      assert.equal(response.status,200);
      const world=await response.json();
      return world.countries.flatMap(c=>c.regions).find(r=>r.id===regionId);
    };
    const snapshots=await Promise.all(accounts.map(read));
    const site=snapshots[0].market.cells.find(c=>c.forSale).cell;
    const {lot}=await (await fetch(url+"commute/parcel?regionId="+regionId+"&cell="+site,{headers:headers(accounts[0])})).json();
    for(const p of accounts){
      const visit=await fetch(url+"commute",{method:"POST",headers:headers(p),body:JSON.stringify(atSign(regionId,lot))});
      assert.equal(visit.status,200);
    }
    assert.deepEqual(snapshots[0].sites,snapshots[1].sites);
    assert(!snapshots[0].sites.some(h=>h.cell===site));
    const offers=accounts.map(p=>generatePlots(p.account.characterId).find(plot=>plot.area==="Rural" && plot.structure==="Furnished"));
    const requests=await Promise.all(accounts.map((p,i)=>fetch(url+"restaurants",{
      method:"POST",headers:headers(p),body:JSON.stringify({
        regionId,site,name:i?"South House":"North House",plotId:offers[i].id,finance:true,ownerOptIn:true
      })
    })));
    assert.deepEqual(requests.map(r=>r.status).sort(),[201,409]);
    const winner=requests.findIndex(r=>r.status===201),loser=1-winner;
    const receipt=await requests[winner].json();
    assert.equal(wallet(accounts[loser].account),reg.startingCashCents);
    assert.equal(wallet(accounts[winner].account),reg.startingCashCents-Math.ceil(offers[winner].priceCents/5));
    assert.equal(debt(db,receipt.id),offers[winner].priceCents-Math.ceil(offers[winner].priceCents/5));
    for(const client of accounts){
      const region=await read(client);
      assert.equal(region.restaurantCount,snapshots[0].restaurantCount+1);
      const entries=region.sites.filter(h=>h.cell===site);
      assert.equal(entries.length,1);
      assert.equal(entries[0].id,receipt.id);
      assert.deepEqual(Object.keys(entries[0]).sort(),["address","cell","concept","id","location","name","npc","rating","serving"]);
      assert.match(entries[0].address,/^[1-9]\d* \S.+$/u);
      assert.equal(entries[0].address,snapshots[0].market.cells[site].address);
      assert.deepEqual(entries[0].location,region.market.cells[site]);
      assert.equal(entries[0].location.forSale,false);
    }
    const denied=await fetch(url+"restaurants/"+receipt.id+"/crew",{headers:headers(accounts[loser])});
    assert.equal(denied.status,403);
  } finally {server.close();}
});
