import assert from "node:assert/strict";
import test from "node:test";
import {authenticateSession,signup} from "../dist/server/auth.js";
import {cityPresence} from "../dist/server/city-presence.js";
import {cityRoomPoint,cityWakePoint} from "../dist/server/city-home-frame.js";
import {cityHouses,getCity} from "../dist/server/city-world.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {cityResidences,housing,housingCheckout} from "../dist/server/housing.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {train} from "../dist/server/training.js";
import {address,expanded,locations} from "../tools/three/city-lateral-fixture.mjs";

const near=(a,b)=>assert.ok(Math.abs(a-b)<1e-6,`${a} differs from ${b}`);
for(const facing of [-1,1])test(`lateral ${facing} wakes and checks furniture on both floors before and after building`,()=>{
  for(const setback of [2.5,4.5,7]){
    const site=address(true,facing,setback);
    const opened=expanded(site);
    for(const unit of [cityHouses.terrace,opened]){
      for(const {bed,pose,plan} of locations(site,unit)){
        const p=cityRoomPoint(site,pose,0,plan,"{}");
        near(p.x,bed.x);
        near(p.y,bed.y);
        near(Math.cos(p.yaw),Math.cos(bed.yaw));
        near(Math.sin(p.yaw),Math.sin(bed.yaw));
        near(p.floor,bed.floor);
        assert.equal(cityRoomPoint(site,{...pose,y:pose.y+6},0,plan,"{}"),undefined);
        assert.equal(cityRoomPoint(site,{...pose,x:site.x-1},0,plan,"{}"),undefined);
      }
    }
    const {layout}=opened;
    const plan=JSON.stringify([layout.width,layout.height,true,1]);
    for(const x of [.5,layout.width-.5])for(const y of [.5,layout.height-.5]){
      const corner=cityWakePoint(site,{x,y,floor:0,yaw:0},0,plan,"{}");
      near(corner.x,site.x+site.width/2+facing*(y-layout.height/2)/2);
      near(corner.z,site.z+site.depth/2-facing*(x-layout.width/2)/2);
    }
  }
});

test("buying and expanding a side-street terrace keeps both floors inside the physical deed",t=>{
  const regionId="us-gulf-coast",city=getCity(regionId);
  const lot=city.ordinary.find(s=>s.lateral&&s.homePlan==="terrace"&&s.depth!==s.width&&s.setback<=3);
  assert.ok(lot,"Missing a short-setback lateral terrace in the Gulf Coast survey");
  const reg=loadContent(),db=createDatabase(":memory:",reg),now=Date.now();
  t.after(()=>db.close());
  const {account,sessionToken}=signup(db,reg,{username:"SideStreet",displayName:"SideStreet",
    email:"side@test.invalid",password:"LocalTesting123!"});
  const id=account.characterId,{sessionId}=authenticateSession(db,sessionToken);
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
  db.prepare("UPDATE characters SET cash_cents=200000000 WHERE id=?").run(id);
  const report=(data,at)=>cityPresence(db,id,sessionId,{regionId,revision:lot.revision,...data},at);
  report({action:"start"},now-1700000);
  report({action:"presence",mode:"foot",x:lot.sign[0],z:lot.sign[1],y:lot.padCm*.01,yaw:0},now);
  const quote=housing(db,id,regionId,undefined,undefined,lot.shape,lot.lot);
  const buy=housingCheckout(db,id,sessionId,{action:"buy",parcel:quote.streetParcel,version:quote.version,
    regionId,area:lot.area,move:true,listingId:lot.model,expectedCents:-quote.listings[0].priceCents},now);
  const saved=housingCheckout(db,id,sessionId,{action:"save",expandLot:true,regionId,version:buy.version},now);
  const home=cityResidences(db,regionId,id,now).find(h=>h.lot===lot.lot);
  const {layout}=saved.home;
  assert.equal(layout.width,Math.floor(lot.depth*2));
  assert.equal(layout.height,Math.floor(lot.width*2));
  assert.deepEqual(home.foundation,{x:lot.x+lot.width/2,z:lot.z+lot.depth/2});
  assert.equal(home.snapshot.levels.length,2);
  const expected=expanded(lot);
  assert.deepEqual(layout.stairs,expected.layout.stairs);
  for(const [i,floor] of [layout,...layout.upperFloors].entries()){
    const old=i?buy.home.layout.upperFloors[i-1]:buy.home.layout;
    assert.deepEqual(floor.objects.map(item=>item.id),old.objects.map(item=>item.id));
    for(const item of floor.objects)assert.ok(item.x>=0&&item.y>=0&&item.x<layout.width&&item.y<layout.height);
  }
  const save=edits=>{
    const cells=[...layout.cells];
    for(const c of edits)cells[c.y*layout.width+c.x]=c;
    return housingCheckout(db,id,sessionId,{action:"save",version:saved.version,regionId,layout:{...layout,cells}},now);
  };
  const corners=[];
  for(const x of [0,layout.width-1])for(const y of [0,layout.height-1]){
    corners.push({x,y,surfaceId:"pattern-cement"});
  }
  assert.throws(()=>save([{x:layout.width,y:0,surfaceId:"pattern-cement"}]),{status:400});
  const edited=save(corners).home.layout;
  for(const corner of corners){
    assert.ok(edited.cells.some(c=>c.x===corner.x&&c.y===corner.y&&c.surfaceId===corner.surfaceId));
  }
  assert.deepEqual(cityResidences(db,regionId,id,now)[0].foundation,home.foundation);
});
