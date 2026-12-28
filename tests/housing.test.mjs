import assert from "node:assert/strict";
import {once} from "node:events";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import test from "node:test";
import {addCharacter,authenticateSession,signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {train,training} from "../dist/server/training.js";
import {buyStartingCar} from "../dist/server/starting-car.js";
import {changeHousing,housing,housingParcels,housingSummary,settleHousing} from "../dist/server/housing.js";
import {buildingAt,businessLots,dealerLots,listedToday,location,parcelLots,streetAddress} from "../dist/server/district-lots.js";
import {homeVisit} from "../dist/server/home-visits.js";
import {atSign} from "./property-walk.mjs";
import {household} from "../dist/server/household.js";
import {commute} from "../dist/server/commute.js";
import {exterior} from "../dist/server/exterior.js";
import {prepareHome,readHomePlan,storageLimit} from "../dist/server/home-layout.js";
import {paymentDate} from "../dist/server/home-loan.js";
import {attributeBonus,characterAttributes,roleFit} from "../dist/server/attributes.js";
import {midnight,worldDate} from "../dist/server/calendar.js";
import {careerStatus,startOver} from "../dist/server/career.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {editLot,foundRestaurant,getLayout,placeObject} from "../dist/server/layout-service.js";
import {wallet} from "../dist/server/wallet.js";

const reg=loadContent(),regionId="us-mid-atlantic";
function prepare(db,id){
  train(db,reg,id,{starter:true,points:1,strengths:["dexterity","dexterity","luck","stamina","intellect"],skills:["cook-fundamental-1"]});
  buyStartingCar(db,reg,id,{bike:true});
}
function fixture(t,file=":memory:"){
  const db=createDatabase(file,reg);
  t.after(()=>{if(db.isOpen)db.close()});
  const {account,sessionToken}=signup(db,reg,{username:"home_tester",password:"OnlyInTests123!",email:"house@example.invalid",displayName:"Piper"});
  const id=account.characterId;
  prepare(db,id);
  const funds=cents=>db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(cents,id);
  const act=(action,extra={},at=Date.now())=>changeHousing(db,id,{action,regionId,version:housing(db,id).version,...extra},at);
  return {db,id,account,sessionToken,funds,act};
}
const piece=(definitionId,x,y,rotation=0)=>({id:"new-"+x+"-"+y,definitionId,x,y,rotation});
const stat=(db,id,key)=>characterAttributes(db,id).find(a=>a.attributeId===key);

test("each neighbourhood offers addressable lots of every size, with area and acreage pricing",t=>{
  const {db,id}=fixture(t);
  const {parcelSizes}=housing(db,id);
  assert.deepEqual(parcelSizes.map(p=>p.shape),["single","wide","deep","corner","block"]);
  const capacity=db.prepare("SELECT capacity FROM regions WHERE id=?").get(regionId).capacity;
  const blocked=new Set([...businessLots(regionId,capacity),...dealerLots(db,regionId,capacity)]);
  const rates=[];
  for(const area of ["country","suburb","city"]){
    const prices=[];
    for(const size of parcelSizes){
      const page=housingParcels(db,regionId,area,size.shape);
      assert.ok(page.vacant.length,regionId+" "+area+" "+size.shape);
      assert.ok(page.listings.every(home=>home.objectLimit===1000));
      const {widthM,depthM,acres,squares}=page.size;
      assert.equal(acres,Math.round((widthM*depthM-(size.shape==="corner"?56*56:0))*100/4046.8564224)/100);
      for(const lot of page.vacant){
        const cells=parcelLots(lot,size.shape);
        const pos=location(lot);
        assert.equal(cells.length,squares);
        if(size.shape==="corner")assert.deepEqual(cells,parcelLots(lot,"block").slice(0,3));
        for(const cell of cells){
          assert.ok(!blocked.has(cell));
          const next=location(cell);
          assert.equal(Math.floor(next.x/40),Math.floor(pos.x/40));
          assert.equal(Math.floor(next.z/40),Math.floor(pos.z/40));
        }
      }
      const plot=page.listings.find(p=>p.id==="plot");
      const rural=area==="country";
      assert.equal(plot.width,rural?(size.across===2?56:36):size.across*22);
      assert.equal(plot.height,rural?(size.back===2?44:28):(size.back===2?34:18));
      if(area==="city")for(const [name,feet] of [["studio",258],["loft",339]]){
        const apartment=page.listings.find(x=>x.id===name);
        assert.ok(apartment.rentCents>0);
        assert.equal(Math.round(apartment.width*apartment.height*.25/.09290304),feet);
        assert.match(apartment.description,new RegExp(feet+" sq ft"));
      }
      prices.push([plot.priceCents,page.listings[0].rentCents]);
    }
    for(const i of [0,1]){
      assert.ok(prices[0][i]<Math.min(prices[1][i],prices[2][i]));
      assert.ok(Math.max(prices[1][i],prices[2][i])<prices[3][i]&&prices[3][i]<prices[4][i]);
    }
    assert.equal(prices[1][1],prices[2][1]);
    rates.push(prices[4][0]);
  }
  assert.ok(rates[0]<rates[1]&&rates[1]<rates[2]);
  assert.throws(()=>housingParcels(db,regionId,"city","bogus"),{status:400});
});

test("each fresh city has purchasable whole blocks on all four listing days",t=>{
  const {db}=fixture(t);
  const day=86400000, start=Date.UTC(2026,11,26,12);
  t.mock.timers.enable({apis:["Date"],now:start});
  const regions=db.prepare("SELECT id FROM regions ORDER BY id").all();
  for(let phase=0;phase<4;phase++){
    const now=start+phase*day;
    t.mock.timers.setTime(now);
    for(const {id} of regions){
      const {vacant}=housingParcels(db,id,"city","block");
      assert.ok(vacant.length,id+" city block on day "+phase);
      const corners=new Set(vacant);
      for(const lot of vacant){
        for(const cell of parcelLots(lot,"block"))assert.ok(corners.has(cell),"All four corners must be available");
        if(buildingAt(id,lot))assert.ok(listedToday(id,lot,now),"Street and parcel picker must agree");
      }
    }
  }
});

test("first move reserves all four corners, rejects stale offers and keeps the large plan after reopening",t=>{
  const folder=mkdtempSync(join(tmpdir(),"rro-land-")),file=join(folder,"homes.sqlite");
  const {db,id,funds,sessionToken}=fixture(t,file);
  let reopened;
  t.after(()=>{if(reopened?.isOpen)reopened.close();rmSync(folder,{recursive:true,force:true});});
  const other=signup(db,reg,{username:"other_home",password:"OnlyInTests123!",email:"other@example.invalid",displayName:"Morgan"}).account.characterId;
  prepare(db,other);
  funds(50000000);
  const area="suburb",page=housingParcels(db,regionId,area,"block");
  const lot=page.vacant.find(l=>l%2&&Math.floor(l/page.cols)%2),parcel={lot,shape:"block"};
  const plot=page.listings.find(m=>m.id==="plot");
  const purchase={action:"buy",version:0,regionId,area,parcel,listingId:"plot",expectedCents:-plot.priceCents};
  assert.throws(()=>changeHousing(db,id,{...purchase,expectedCents:1}),{status:409});
  for(const bad of [null,-1,1.5,page.cols*page.rows,String(lot)])
    assert.throws(()=>changeHousing(db,id,{...purchase,parcel:{...parcel,lot:bad}}),{status:400});
  assert.equal(housing(db,id).home,null);
  changeHousing(db,id,purchase);
  const state=housing(db,id);
  assert.equal(state.home.address,streetAddress(lot,regionId));
  assert.equal(state.home.parcel.acres,3.1);
  assert.equal(state.cashCents,50000000-plot.priceCents);
  const cells=parcelLots(lot,"block");
  const singles=housingParcels(db,regionId,area,"single");
  const prior=housing(db,other).cashCents;
  for(const cell of cells){
    assert.equal(singles.vacant.includes(cell),false);
    assert.throws(()=>changeHousing(db,other,{action:"rent",listingId:"studio",version:0,regionId,area,
      parcel:{shape:"single",lot:cell},expectedCents:-singles.listings[0].rentCents}),{status:409});
  }
  assert.equal(housing(db,other).cashCents,prior);
  const route=commute(db,id,{action:"start",regionId,originId:state.home.siteId});
  assert.equal(route.origin.parcelShape,"block");
  for(const view of [route,commute(db,id,{action:"chunks",regionId,...location(lot)})]){
    assert.ok(view.chunks.flatMap(c=>c.buildings).every(b=>!cells.some(cell=>b.id==="lot-"+cell)));
  }
  const {sessionId}=authenticateSession(db,sessionToken);
  const room=homeVisit(db,id,sessionId,{action:"enter",ownerId:id});
  assert.equal(room.data.home.width,44);
  const layout=room.data.home.layout;
  assert.equal(layout.upperFloors,undefined);
  assert.equal(layout.stairs,undefined);
  assert.deepEqual(layout.walls,[]);
  assert.equal(layout.cells.length,44*34);
  layout.upperFloors=[structuredClone(layout)];
  layout.stairs={x:10,y:9,width:2,height:3};
  const last=layout.upperFloors[0].cells.at(-1);
  last.surfaceId="oak-plank";
  delete last.unfinished;
  const saved=homeVisit(db,id,sessionId,{action:"save",ownerId:id,visitId:room.visitId,version:room.version,layout});
  assert.equal(saved.data.home.layout.upperFloors[0].cells.at(-1).surfaceId,"oak-plank");
  const outside=exterior(db,id,"home",state.home.siteId);
  assert.throws(()=>exterior(db,id,"home",state.home.siteId,{version:0,exterior:{...outside.exterior,grounds:"invalid"}}),{status:400});
  exterior(db,id,"home",state.home.siteId,{version:0,exterior:{...outside.exterior,grounds:"terrace"}});
  db.close();
  reopened=createDatabase(file,reg);
  const priorHome=housing(reopened,id);
  assert.deepEqual(priorHome.home.parcel,state.home.parcel);
  assert.equal(priorHome.home.layout.width,44);
  assert.equal(exterior(reopened,id,"home",state.home.siteId).exterior.grounds,"terrace");
  changeHousing(reopened,id,{action:"sell",regionId,version:priorHome.version});
  assert.equal(reopened.prepare("SELECT count(*) n FROM residential_parcels").get().n,0);
  assert.ok(housingParcels(reopened,regionId,area,"block").vacant.includes(lot));
});

test("moving the same model to another address reprices the lease and preserves it when buying",t=>{
  const {db,id,act,funds}=fixture(t);
  funds(50000000);
  const area="country",listingId="ranch";
  const first=act("rent",{listingId,area});
  const page=housingParcels(db,regionId,area,"deep");
  const offer=page.listings.find(m=>m.id===listingId);
  const parcel={shape:"deep",lot:page.vacant[10]};
  const move={listingId,area,parcel,move:true,expectedCents:-offer.rentCents};
  assert.throws(()=>act("rent",{...move,expectedCents:-first.home.rentCents}),{status:409});
  assert.deepEqual(housingSummary(db,id).parcel,first.home.parcel);
  const next=act("rent",move);
  assert.notEqual(first.home.siteId,next.home.siteId);
  assert.equal(next.home.address,streetAddress(parcel.lot,regionId));
  assert.equal(next.home.rentCents,offer.rentCents);
  assert.throws(()=>act("buy",{listingId,area,parcel:{...parcel,shape:"single"},expectedCents:-first.home.priceCents}),{status:409});
  const own=act("buy",{listingId,area,parcel,payment:"loan",expectedCents:-offer.terms.downCents,loanTotalCents:offer.terms.totalCents});
  assert.equal(own.home.siteId,next.home.siteId);
  assert.equal(own.home.loan.balanceCents,offer.terms.totalCents-offer.terms.downCents);
});

test("every enlarged interior is walkable, saveable and retains its dimensions and stairs",t=>{
  const {db,id}=fixture(t);
  for(const model of ["ranch","gallery","manor","plot"])for(const shape of ["single","wide","deep","block"]){
    const {home}=housing(db,id,regionId,model,"country",shape);
    const result=prepareHome(home,home.layout,[],model!=="plot",home.layout);
    assert.equal(result.cost,0);
    assert.equal(result.layout.cells.length,home.width*home.height);
    assert.equal(!!result.layout.stairs,model!=="ranch"&&model!=="plot");
  }
});

test("prebuilt upper floors survive an extension without charging for the old flight or shell",t=>{
  const {db,id}=fixture(t);
  for(const model of ["townhouse","gallery","estate","manor"]){
    const {home,construction}=housing(db,id,regionId,model);
    const prior=home.layout;
    const extension={...prior,upperFloors:[{},{}]};
    const {layout,cost}=prepareHome(home,prior,[],false,extension);
    assert.equal(cost,construction.stairsCents);
    assert.deepEqual(layout.stairs,prior.stairs);
    assert.deepEqual(layout.upperFloors[0],prior.upperFloors[0]);
    assert.ok(layout.upperFloors[1].cells.every(tile=>tile.unfinished));
    assert.deepEqual(layout.upperFloors[1].walls,[]);
    assert.throws(()=>prepareHome(home,prior,[],true,extension),{status:403});
  }
});

test("the home catalog covers every category, eight complete sets and four tiered fixture groups",t=>{
  const {db,id}=fixture(t);
  const {furniture}=housing(db,id);
  assert.equal(furniture.length,233);
  for(const key of ["id","name"])assert.equal(new Set(furniture.map(f=>f[key])).size,furniture.length);
  const categories=Object.groupBy(furniture,f=>f.category);
  assert.equal(Object.keys(categories).length,29);
  for(const [name,items] of Object.entries(categories))assert.ok(items.length>=5,name);
  for(const name of ["range","toilet","shower","bath"]){
    const counts=Object.groupBy(categories[name].filter(f=>!f.compact),f=>f.rarity);
    assert.deepEqual(Object.fromEntries(Object.entries(counts).map(([k,v])=>[k,v.length])),
      {green:5,blue:5,purple:3,orange:1},name);
  }
  const sets={harbor:"green",orchard:"green",metro:"blue",foundry:"blue",sakura:"blue",
    royale:"purple",glacier:"purple",solstice:"purple"};
  const pieces=furniture.filter(f=>f.collection);
  assert.equal(pieces.length,80);
  for(const [slug,rarity] of Object.entries(sets)){
    const group=pieces.filter(f=>f.collection===slug);
    assert.equal(group.length,10,slug);
    assert.equal(new Set(group.map(f=>f.category)).size,10,slug);
    assert.ok(group.every(f=>f.rarity===rarity),slug);
  }
  const activities={carpet:"rug",counter:"coffee-table","counter-sink":"sink",island:"table-two",vanity:"sink"};
  for(const f of furniture){
    assert.match(f.id,/^[a-z0-9]+(?:-[a-z0-9]+)*$/);
    assert.ok(f.name&&f.department&&f.priceCents>0&&f.priceCents%100===0,f.id);
    assert.equal(f.auctionOnly,f.rarity==="purple",f.id);
    assert.equal(f.rewardOnly,f.rarity==="orange",f.id);
    assert.equal(f.carpet,f.category==="carpet",f.id);
    if(f.family)assert.equal(f.action,activities[f.category]??f.category,f.id);
  }
});

test("mini appliances retain their actions, give exactly half the stat bonus and share the standard cap",t=>{
  const {db,id,act,funds,sessionToken}=fixture(t);
  funds(4_000_000);
  const base=characterAttributes(db,id);
  const studio=act("rent",{listingId:"studio"});
  const small=studio.furniture.filter(v=>v.compact);
  assert.deepEqual(small.map(v=>v.category).sort(),["fridge","range","sink","washer"]);
  const layout=studio.home.layout;
  layout.objects=small.map((v,i)=>{
    const full=studio.furniture.find(f=>f.id===v.category);
    assert.equal(v.width*v.height,1);
    assert.equal(v.stat,full.stat);
    assert.equal(v.bonus,full.bonus/2);
    assert.equal(v.action,full.id);
    assert.ok(v.priceCents<full.priceCents);
    return {...piece(v.id,i,0,i*90),bonus:999,category:"free",priceCents:0};
  });
  layout.objects.push(piece("table-two",4,0));
  const home=act("save",{layout});
  assert.equal(home.cashCents,studio.cashCents-71000);
  assert.deepEqual(home.bonuses,{stamina:.15,dexterity:.45,charisma:.2});
  const role={attributeWeights:{dexterity:1}};
  assert.equal(roleFit(role,characterAttributes(db,id)),roleFit(role,base)+.45);
  assert.equal(stat(db,id,"stamina").value,base.find(a=>a.attributeId==="stamina").value+.15);
  const {sessionId}=authenticateSession(db,sessionToken);
  const {visitId}=homeVisit(db,id,sessionId,{ownerId:id,action:"enter"});
  const use=(action,options={})=>household(db,reg,id,sessionId,{action,visitId,...options});
  const key=name=>home.home.layout.objects.find(o=>o.definitionId===name).id;
  const revision=use("view").revision;
  assert.throws(()=>use("cook",{recipe:"omelet",fixture:key("mini-washer"),revision}),{status:409});
  const cooked=use("cook",{recipe:"omelet",fixture:key("mini-range"),revision});
  assert.equal(use("eat",{fixture:key("table-two"),revision:cooked.revision}).earned,50);
  const extra={...home.home.layout,objects:[...home.home.layout.objects,piece("washer",0,2),piece("mini-washer",2,2)]};
  assert.deepEqual(prepareHome(home.home,home.home.layout,[],true,extra).bonuses,home.bonuses);
});

test("all home designs enforce acquisition, rotate from storage, grant their own bonus and pack for free",t=>{
  const {act}=fixture(t);
  const {home,furniture}=act("rent",{listingId:"loft"});
  const plan=home.layout;
  for(const f of furniture){
    const buy=()=>prepareHome(home,plan,[],true,{...plan,objects:[{...piece(f.id,0,0),
      priceCents:0,bonus:999,auctionOnly:false,rewardOnly:false}]});
    if(f.auctionOnly||f.rewardOnly){
      assert.throws(buy,f.auctionOnly?/world auction/:/after a shift/,f.id);
    }else{
      const purchase=buy();
      assert.equal(purchase.cost,f.priceCents,f.id);
      assert.deepEqual(purchase.bonuses,{[f.stat]:f.bonus},f.id);
      assert.ok(!purchase.layout.objects[0].id.startsWith("new-"),f.id);
    }
    const owned={id:"stored-"+f.id,definitionId:f.id};
    let prior=plan,inventory=[owned];
    for(const rotation of [0,90,180,270]){
      const item={...owned,x:.5,y:.5,rotation};
      const placed=prepareHome(home,prior,inventory,true,{...plan,objects:[item]});
      assert.deepEqual(placed.layout.objects,[item],f.id);
      assert.deepEqual(placed.storage,[],f.id);
      assert.deepEqual(placed.bonuses,{[f.stat]:f.bonus},f.id);
      assert.equal(placed.cost,0,f.id);
      prior=placed.layout;
      inventory=placed.storage;
    }
    const stored=prepareHome(home,prior,[],true,plan);
    assert.deepEqual(stored.storage,[owned],f.id);
    assert.deepEqual(stored.bonuses,{},f.id);
    assert.equal(stored.cost,0,f.id);
    const pastEdge={...owned,x:home.width-f.height+.5,y:0,rotation:90};
    assert.throws(()=>prepareHome(home,plan,stored.storage,true,{...plan,objects:[pastEdge]}),/whole piece/,f.id);
  }
});

test("different designs share the same category cap, and carpets still layer beneath furniture",t=>{
  const {act}=fixture(t);
  const {home,furniture}=act("rent",{listingId:"loft"});
  assert.equal(home.bonusSlots,1);
  const plan=home.layout;
  const place=(...items)=>{
    const objects=items.map(([f,x])=>({id:"serial-"+f.id,definitionId:f.id,x,y:0,rotation:0}));
    return prepareHome(home,plan,objects,true,{...plan,objects});
  };
  const groups=Object.groupBy(furniture,f=>f.category);
  for(const [category,items] of Object.entries(groups)){
    const a=items[0],b=items.at(-1);
    assert.deepEqual(place([a,0],[b,5]).bonuses,{[a.stat]:a.bonus},category);
    assert.deepEqual(place([b,5],[a,0]).bonuses,{[b.stat]:b.bonus},category);
  }
  const lamp=groups["floor-lamp"].at(-1);
  for(const rug of groups.carpet){
    assert.equal(place([rug,0],[lamp,0]).layout.objects.length,2);
    const other=groups.carpet.find(f=>f.id!==rug.id);
    assert.throws(()=>place([rug,0],[other,0]),/overlap/);
  }
});

test("larger grids preserve the cost of building a comparable two-storey home on each survey",t=>{
  const {db,id}=fixture(t);
  const {construction:rates,parcelSizes}=housing(db,id);
  assert.equal(rates.framingCents,0);
  assert.deepEqual([...new Set(Object.values(rates.floors))].sort(),[100,200,300,400,500]);
  const areaOf=spec=>spec.width*spec.height*spec.floorCount;
  for(const area of ["city","suburb","country"])for(const {shape,across,back} of parcelSizes){
    const {listings}=housingParcels(db,regionId,area,shape);
    const plot=listings.find(x=>x.id==="plot");
    const built=listings.find(x=>x.id===(shape==="single"?"townhouse":shape==="block"?"manor":"gallery"));
    // Price the same build as before the lot expansion. Unfinished cells
    // beyond its footprint are optional and must not inflate the quote.
    const width=across===2?36:22,height=back===2?28:18;
    assert.ok(plot.width>=width&&plot.height>=height);
    const footprint=width*height*plot.floorCount;
    const partitions=2*(width+height)*rates.walls["painted-plaster"]+6*rates.openings.door;
    const finished=plot.priceCents+footprint*rates.floors["oak-plank"]+partitions+rates.stairsCents;
    const relative=(finished/footprint)/(built.priceCents/areaOf(built));
    assert.ok(relative>.8&&relative<1.2,area+" "+shape+" price ratio "+relative);
    assert.equal(plot.terms.downCents+plot.terms.principalCents,plot.priceCents);
  }
});

test("lot finishes, walls and openings are charged from final changes across levels",t=>{
  const {db,id,act,funds}=fixture(t);
  funds(9000000);
  const {listings,construction:rates}=housing(db,id);
  const plot=listings.find(x=>x.id==="plot");
  const start=act("buy",{listingId:"plot"});
  assert.equal(start.cashCents,9000000-plot.priceCents);
  const baseline=start.home.layout;
  assert.ok(baseline.cells.every(c=>c.unfinished));
  assert.throws(()=>act("save",{layout:{...baseline,objects:[piece("chair",1,1)]}}),/Finish the floor/);
  const layout=structuredClone(baseline);
  assert.equal(layout.buildSite,true);
  assert.equal(layout.upperFloors,undefined);
  assert.equal(layout.stairs,undefined);
  assert.deepEqual(layout.walls,[]);
  assert.deepEqual(layout.switches,[]);
  assert.deepEqual(layout.objects,[]);
  assert.throws(()=>act("save",{layout:{...layout,upperFloors:[baseline]}}),/floors/);
  assert.throws(()=>act("save",{layout:{...layout,walls:[{x:11,y:17,edge:"south",wallStyleId:"oak-panel",openingType:"solid"}]}}),/front door/);
  layout.upperFloors=[structuredClone(layout)];
  layout.stairs={x:12,y:13,width:2,height:3};
  const top=layout.upperFloors[0];
  const door={x:6,y:2,edge:"east",openingType:"door",wallStyleId:"oak-panel"};
  layout.walls.push(door);
  for(const floor of [layout,top]){
    const tile=floor.cells[0];
    delete tile.unfinished;
    tile.surfaceId="white-hex";
  }
  const quote=rates.stairsCents+rates.walls["oak-panel"]+rates.openings.door+2*100;
  assert.throws(()=>act("save",{layout,expectedCents:0}),/price changed/);
  assert.deepEqual(housing(db,id),start);
  const paid=act("save",{layout,expectedCents:-quote});
  assert.equal(paid.cashCents,start.cashCents-quote);
  assert.equal(paid.history[0].amountCents,-quote);
  assert.equal(act("save",{layout,expectedCents:0}).cashCents,paid.cashCents);
  const forged=structuredClone(layout);
  forged.cells[0].unfinished=true;
  assert.throws(()=>act("save",{layout:forged}),/Invalid unfinished/);
  top.cells[0].surfaceId="ash-plank";
  layout.walls.pop();
  const repaint=act("save",{layout,expectedCents:-rates.floors["ash-plank"]});
  assert.equal(repaint.cashCents,paid.cashCents-rates.floors["ash-plank"]);
});

test("home loans are fixed, follow month ends and settle only once even after a calendar catch-up",t=>{
  const {db,id,act,funds}=fixture(t);
  const listingId="studio",anchor=worldDate(Date.parse("2027-01-31T20:00Z")).ordinal;
  const offer=housing(db,id).listings.find(x=>x.id===listingId);
  const {terms}=offer;
  const buy={listingId,payment:"loan",expectedCents:-terms.downCents,loanTotalCents:terms.totalCents};
  assert.equal(terms.downCents+terms.principalCents,offer.priceCents);
  assert.equal(terms.feeCents,Math.round(terms.principalCents*.08));
  assert.equal(terms.downCents+23*terms.paymentCents+terms.finalCents,terms.totalCents);
  funds(terms.totalCents+391);
  const initial=housing(db,id);
  for(const patch of [{expectedCents:-1},{loanTotalCents:1},{payment:"cash"},{payment:"invalid"},{expectedCents:undefined}])
    assert.throws(()=>act("buy",{...buy,...patch}));
  assert.throws(()=>act("rent",buy));
  assert.deepEqual(housing(db,id),initial);
  const financed=act("buy",buy,midnight(anchor));
  assert.equal(financed.cashCents,initial.cashCents-terms.downCents);
  assert.equal(financed.home.loan.nextAt,Date.parse("2027-02-28T05:00:00Z"));
  assert.ok(financed.home.address);
  assert.throws(()=>act("buy",{...buy,version:initial.version}),{status:409});
  settleHousing(db,financed.home.loan.nextAt);
  settleHousing(db,financed.home.loan.nextAt);
  const next=housing(db,id);
  assert.equal(next.cashCents,financed.cashCents-terms.paymentCents);
  assert.equal(next.home.loan.nextAt,Date.parse("2027-03-31T04:00:00Z"));
  assert.equal(next.home.loan.monthsLeft,23);
  settleHousing(db,midnight(paymentDate(anchor,24))-1);
  const last=housing(db,id);
  assert.equal(last.home.loan.balanceCents,terms.finalCents);
  settleHousing(db,last.home.loan.nextAt);
  settleHousing(db,midnight(paymentDate(anchor,36)));
  const done=housing(db,id);
  assert.equal(done.home.loan,null);
  assert.equal(done.cashCents,391);
  assert.equal(done.version,financed.version+24);
});

test("rolling a loan into a move never mints money or duplicates packed furniture on conflicting requests",t=>{
  const {db,id,act,funds}=fixture(t);
  funds(12000000);
  const {terms}=housing(db,id).listings.find(x=>x.id==="estate");
  const home=act("buy",{listingId:"estate",payment:"loan",expectedCents:-terms.downCents,loanTotalCents:terms.totalCents});
  const layout=home.home.layout;
  layout.objects=[piece("counter-sink",.5,.5,90),piece("chair",20,8),piece("rug",0,0)];
  layout.upperFloors[0].objects=[piece("vanity",4,3)];
  const before=act("save",{layout});
  const quote=before.listings.find(x=>x.id==="studio").rentCents;
  const key={move:true,version:before.version,listingId:"studio",expectedCents:before.home.saleCents-quote};
  assert.equal(before.home.saleCents,Math.floor(home.home.priceCents*.9)-before.home.loan.balanceCents);
  assert.throws(()=>act("rent",{...key,expectedCents:key.expectedCents+1}),{status:409});
  assert.deepEqual(housing(db,id),before);
  const after=act("rent",key);
  assert.equal(after.cashCents,before.cashCents+key.expectedCents);
  assert.equal(after.home.loan,null);
  assert.equal(after.home.layout.objects.length,2);
  assert.equal(after.home.layout.objects[0].rotation,90);
  assert.equal(after.home.layout.objects[0].x,.5);
  assert.equal(after.inventory.length,2);
  const owned=[...before.home.layout.objects,...before.home.layout.upperFloors[0].objects].map(item=>item.id).sort();
  assert.deepEqual([...after.home.layout.objects,...after.inventory].map(item=>item.id).sort(),owned);
  assert.throws(()=>act("rent",key),{status:409});
  assert.throws(()=>act("sell-item",{itemId:after.home.layout.objects[0].id}));
  assert.throws(()=>act("save",{layout:{...after.home.layout,objects:[...after.home.layout.objects,piece("chair",1,1.5)]}}),/overlap/);
  assert.deepEqual(housing(db,id),after);
});

test("foreclosure and early payoff clear the debt once while retaining owned items",t=>{
  const {db,id,act,funds}=fixture(t);
  const {terms}=housing(db,id).listings.find(x=>x.id==="studio");
  const buy={listingId:"studio",payment:"loan",expectedCents:-terms.downCents,loanTotalCents:terms.totalCents};
  funds(terms.totalCents);
  const start=act("buy",buy);
  const saved=act("save",{layout:{...start.home.layout,objects:[piece("chair",.5,.5)]}});
  funds(1);
  assert.throws(()=>act("pay-off",{expectedCents:-start.home.loan.balanceCents}),{status:409});
  settleHousing(db,start.home.loan.nextAt);
  const sold=housing(db,id);
  assert.equal(sold.home,null);
  assert.equal(sold.cashCents,1+start.home.saleCents);
  assert.equal(sold.inventory[0].id,saved.home.layout.objects[0].id);
  settleHousing(db,start.home.loan.nextAt+400*86400000);
  assert.deepEqual(housing(db,id),sold);
  funds(terms.totalCents+10);
  const bought=act("buy",buy);
  const payment={expectedCents:-bought.home.loan.balanceCents};
  const paid=act("pay-off",payment);
  assert.equal(paid.home.loan,null);
  assert.equal(paid.cashCents,10);
  assert.throws(()=>act("pay-off",payment),{status:409});
  assert.deepEqual(housing(db,id),paid);
});

test("city rentals use compact footprints and older apartments keep their saved bounds",t=>{
  const {db,id,act,sessionToken}=fixture(t);
  const {sessionId}=authenticateSession(db,sessionToken);
  const rented=act("rent",{listingId:"studio",area:"city"});
  assert.deepEqual([rented.home.width,rented.home.height],[12,8]);
  const old=housing(db,id,regionId,"studio","suburb").home.layout;
  db.prepare("UPDATE player_housing SET layout_json=? WHERE character_id=?").run(JSON.stringify(old),id);
  const reloaded=housing(db,id).home;
  assert.deepEqual([reloaded.width,reloaded.height],[10,8]);
  const enter=homeVisit(db,id,sessionId,{ownerId:id,action:"enter"});
  const sync=x=>homeVisit(db,id,sessionId,{ownerId:id,action:"sync",visitId:enter.visitId,x,y:7.5,yaw:0});
  sync(9.5);
  assert.throws(()=>sync(10.5),{status:400});
  const saved=homeVisit(db,id,sessionId,{ownerId:id,action:"save",visitId:enter.visitId,version:enter.version,layout:old});
  assert.equal(saved.data.home.layout.cells.length,80);
});

test("a rural build saves 1,000 pieces across 20 floors, rejects the next piece and reloads over HTTP",async t=>{
  const {db,id,sessionToken,funds,act}=fixture(t);
  funds(50000000);
  const page=housingParcels(db,regionId,"country","block");
  const quote=page.listings.find(p=>p.id==="plot");
  changeHousing(db,id,{action:"buy",version:0,regionId,area:"country",parcel:{shape:"block",lot:page.vacant[0]},
    listingId:"plot",expectedCents:-quote.priceCents});
  const live=new LiveService(db,reg,10,5),server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop()});
  const url="http://127.0.0.1:"+server.address().port+"/v1/housing";
  const headers={authorization:"Bearer "+sessionToken,"content-type":"application/json"};
  const compact={...headers,"X-RRO-Home-Format":"finish-runs"};
  const call=(body,options=headers)=>fetch(url+"/visits",{method:"POST",
    headers:options,body:JSON.stringify({ownerId:id,...body})});
  const {visitId,version,data}=await (await call({action:"enter"})).json();
  const {layout}=data.home;
  assert.deepEqual([layout.width,layout.height],[56,44]);
  layout.upperFloors=[structuredClone(layout)];
  layout.stairs={x:12,y:12,width:2,height:3};
  const corner=layout.upperFloors[0].cells.at(-1);
  corner.surfaceId="oak-plank";
  delete corner.unfinished;
  const save=await call({action:"save",visitId,version,layout});
  assert.equal(save.status,200);
  const result=await save.json();
  assert.equal(result.data.home.layout.upperFloors[0].cells.at(-1).surfaceId,"oak-plank");
  const sync=x=>call({action:"sync",visitId,version:result.version,floor:1,x,y:43.5,yaw:0});
  assert.equal((await sync(55.5)).status,200);
  assert.equal((await sync(56)).status,400);
  const tower=result.data.home.layout;
  for(let i=2;i<20;i++)tower.upperFloors.push(structuredClone(tower.upperFloors[0]));
  // Keep one valid tile free on every level so geometry cannot hide a cap failure.
  for(const [floor,level] of [tower,...tower.upperFloors].entries()){
    for(const tile of level.cells.slice(0,51)){
      tile.surfaceId="oak-plank";
      delete tile.unfinished;
    }
    level.objects=Array.from({length:50},(_,x)=>({...piece("floor-lamp",x,0),id:`new-${floor}-${x}`}));
  }
  const bytes=Buffer.byteLength(JSON.stringify(tower));
  assert.ok(bytes>2*1024*1024);
  // The 18 new levels also copy the finished far corner of floor two.
  const cost=1000*7500+18*data.construction.stairsCents+(20*51+18)*data.construction.floors["oak-plank"];
  const expanded=await call({action:"save",visitId,version:result.version,layout:tower,expectedCents:-cost});
  if(!expanded.ok)assert.fail(await expanded.text());
  const updated=await expanded.json();
  assert.equal(updated.data.home.floorCount,20);
  assert.equal(updated.data.storageLimit,1000);
  assert.equal(updated.data.home.objectLimit,1000);
  assert.equal(updated.data.cashCents,result.data.cashCents-cost);
  assert.deepEqual(updated.data.bonuses,{dexterity:.4});
  const saved=updated.data.home.layout;
  const ids=[saved,...saved.upperFloors].flatMap(level=>level.objects.map(obj=>obj.id));
  assert.equal(ids.length,1000);
  assert.equal(new Set(ids).size,1000);
  const overflow={...saved,upperFloors:saved.upperFloors.map(()=>({}))};
  overflow.upperFloors[18]={objects:[...saved.upperFloors[18].objects,piece("floor-lamp",50,0)]};
  const denied=await call({action:"save",visitId,version:updated.version,layout:overflow});
  assert.equal(denied.status,400);
  assert.match(await denied.text(),/1000 pieces/);
  assert.equal(updated.data.home.layout.upperFloors[18].cells.at(-1).surfaceId,"oak-plank");
  const row=db.prepare("SELECT length(layout_json) AS size FROM player_housing WHERE character_id=?").get(id);
  assert.ok(row.size<bytes/20,"repeated finishes should stay compact in storage");
  const pose=floor=>call({action:"sync",visitId,version:updated.version,floor,x:55.5,y:43.5,yaw:0});
  assert.equal((await pose(19)).status,200);
  assert.equal((await pose(20)).status,400);
  const packed=await (await fetch(url,{headers:compact})).json();
  assert.equal(packed.version,updated.version);
  assert.equal(packed.cashCents,updated.data.cashCents);
  const plan=packed.home.layout;
  assert.equal(plan.cells,undefined);
  assert.deepEqual(plan.finishRuns,[[51,"oak-plank"],[2413,"pattern-cement",1]]);
  assert.deepEqual(plan.upperFloors[18].finishRuns,[[51,"oak-plank"],[2412,"pattern-cement",1],[1,"oak-plank"]]);
  assert.deepEqual(readHomePlan(JSON.stringify(plan),"own"),updated.data.home.layout);
  const warm=await (await call({action:"enter",siteId:packed.home.siteId,stagedVersion:updated.version},compact)).json();
  assert.equal(warm.reuseGround,true);
  assert.deepEqual(warm.data.home.layout,{upperFloors:plan.upperFloors});
  const latest=await (await call({action:"sync",visitId:warm.visitId,version:result.version},compact)).json();
  assert.deepEqual(latest.data.home.layout,plan);
  const poseOnly=await (await call({action:"sync",visitId:warm.visitId,version:updated.version},compact)).json();
  assert.equal(poseOnly.data,undefined);
  await call({action:"leave",visitId:warm.visitId});
  assert.equal(act("sell").inventory.length,1000);
  const small=act("rent",{listingId:"studio"});
  const placed=small.home.layout.objects;
  assert.ok(placed.length>0&&small.inventory.length>0);
  assert.deepEqual(new Set([...placed,...small.inventory].map(o=>o.id)),new Set(ids));
  const extra=piece("floor-lamp",1,2);
  assert.throws(()=>act("save",{layout:{...small.home.layout,objects:[...placed,extra]}}),/Sell a stored piece/);
  const replaced=act("save",{layout:{...small.home.layout,objects:[...placed,extra]},saleIds:[small.inventory[0].id],
    expectedSaleCents:3750,expectedCents:-3750});
  assert.equal(replaced.inventory.length+replaced.home.layout.objects.length,1000);
});

test("world map listings, private tours, authenticated purchases and conflicting requests",async t=>{
  const {db,account,id,sessionToken,funds}=fixture(t);
  funds(2000000);
  const live=new LiveService(db,reg,10,5);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  t.after(()=>{server.close();live.stop()});
  const url="http://127.0.0.1:"+server.address().port;
  const call=async(path,body)=>fetch(url+"/v1/"+path,{headers:{authorization:"Bearer "+sessionToken,"content-type":"application/json"},
    ...(body?{method:"POST",body:JSON.stringify(body)}:{})});
  assert.equal((await fetch(url+"/v1/housing")).status,401);
  assert.equal((await call("housing?regionId=bogus")).status,404);
  const market=await (await call("housing?regionId="+regionId)).json();
  assert.deepEqual(market.listings.map(m=>m.id),["studio","loft","cottage","townhouse","estate","ranch","gallery","manor","plot"]);
  const region=db.prepare("SELECT id FROM regions WHERE id<>? LIMIT 1").get(regionId).id;
  assert.equal(housing(db,id,region).listings[0].regionId,region);
  for(const listing of market.listings){
    const tour=await (await call("housing?preview="+listing.id)).json();
    assert.ok(tour.preview);
    assert.equal(tour.home.layout.cells.length,listing.width*listing.height);
    assert.ok(prepareHome(tour.home,tour.home.layout,[],false,tour.home.layout));
  }
  assert.equal(housingSummary(db,id),null);
  assert.equal(db.prepare("SELECT count(*) n FROM player_housing").get().n,0);
  const other=addCharacter(db,reg,account,"Juniper").characterId;
  const order={action:"buy",version:0,regionId,listingId:"studio",characterId:other,priceCents:0};
  assert.equal((await call("housing",order)).status,409);
  const page=housingParcels(db,regionId,market.area,"single");
  const lot=page.vacant[0];
  Object.assign(order,{parcel:{lot,shape:"single"},expectedCents:-market.listings[0].priceCents});
  assert.equal((await call("housing",order)).status,409);
  const sign=atSign(regionId,lot);
  for(const away of [{...sign,x:sign.x+20},{...sign,mode:"bike"},{...sign,regionId:region}]){
    assert.equal((await call("commute",away)).status,200);
    assert.equal((await call("housing",order)).status,409);
    assert.equal(housingSummary(db,id),null);
  }
  assert.equal((await call("commute",sign)).status,200);
  const results=await Promise.all([call("housing",order),call("housing",order)]);
  assert.deepEqual(results.map(r=>r.status).sort(),[200,409]);
  assert.equal(housing(db,id).cashCents,market.cashCents-market.listings[0].priceCents);
  assert.equal(housingSummary(db,other),null);
  assert.equal(wallet(db,other).cashCents,wallet(db,id).cashCents);
  const bootstrap=await (await call("bootstrap")).json();
  assert.equal(bootstrap.housing.name,market.listings[0].name);
  assert.equal(bootstrap.housing.layout,undefined);
  assert.equal(db.prepare("SELECT count(*) n FROM service_shifts").get().n,0);
  const before=housing(db,id);
  const preview=await (await call("housing?preview=plot")).json();
  assert.equal(preview.home.listingId,"plot");
  assert.deepEqual(housing(db,id),before);
});

test("placing, moving and packing affect only the resident and never inflate the base stat",t=>{
  const {db,id,act,account,funds}=fixture(t);
  const other=addCharacter(db,reg,account,"Wren").characterId;
  prepare(db,other);
  funds(4000000);
  const prior=characterAttributes(db,id),base=stat(db,id,"stamina").value;
  const trained=training(db,reg,id);
  const studio=act("rent",{listingId:"studio"});
  const layout=studio.home.layout;
  layout.objects=[piece("bed",0,0),piece("bed",3,0),piece("chair",6,0)];
  const first=act("save",{layout,bonuses:{stamina:100000}});
  assert.deepEqual(first.bonuses,{stamina:.5});
  assert.equal(first.cashCents,studio.cashCents-61000);
  assert.equal(stat(db,id,"stamina").value,base+.5);
  assert.deepEqual(training(db,reg,id),trained);
  assert.ok(reg.content.roles.some(role=>attributeBonus(role,characterAttributes(db,id),{})>attributeBonus(role,prior,{})));
  assert.deepEqual(characterAttributes(db,other),prior);
  const owned=act("buy",{listingId:"studio"});
  assert.equal(owned.home.nextRentAt,null);
  assert.deepEqual(owned.home.layout,first.home.layout);
  const moved=structuredClone(owned.home.layout);
  moved.objects[0].y=1;
  assert.equal(act("save",{layout:moved}).cashCents,owned.cashCents);
  const sold=act("sell");
  assert.equal(sold.cashCents,owned.cashCents+owned.home.saleCents);
  assert.equal(sold.inventory.length,3);
  assert.deepEqual(characterAttributes(db,id),prior);
  assert.throws(()=>act("sell"),{status:409});
  const bigger=act("buy",{listingId:"cottage"});
  assert.deepEqual(bigger.home.layout.objects,moved.objects);
  assert.deepEqual(bigger.inventory,[]);
  const restored=act("save",{layout:{...bigger.home.layout,objects:moved.objects}});
  assert.equal(restored.cashCents,bigger.cashCents);
  assert.deepEqual(restored.bonuses,{stamina:.9});
  const packed=act("save",{layout:{...bigger.home.layout,objects:[]}});
  assert.deepEqual(packed.bonuses,{});
  const itemId=packed.inventory.find(o=>o.definitionId==="chair").id;
  const sale=act("sell-item",{itemId});
  assert.equal(sale.cashCents,packed.cashCents+2500);
  assert.throws(()=>act("sell-item",{itemId}),{status:409});
  assert.equal(housing(db,other).inventory.length,0);
});

test("rent renews once per week over DST and while offline, a shortfall preserves every piece",t=>{
  const {db,act,id,funds}=fixture(t);
  const day=worldDate(Date.parse("2027-03-12T20:00:00Z")).ordinal;
  const start=midnight(day)+1;
  const home=act("rent",{listingId:"studio"},start).home;
  assert.equal(home.nextRentAt,midnight(day+7));
  assert.equal(home.nextRentAt-midnight(day),167*3600000);
  home.layout.objects=[piece("chair",0,0)];
  const placed=act("save",{layout:home.layout},start);
  funds(2*home.rentCents+45);
  settleHousing(db,home.nextRentAt-1);
  assert.equal(housing(db,id).version,placed.version);
  settleHousing(db,midnight(day+14));
  settleHousing(db,midnight(day+14));
  const renewed=housing(db,id);
  assert.equal(renewed.cashCents,45);
  assert.equal(renewed.version,placed.version+2);
  assert.equal(renewed.home.nextRentAt,midnight(day+21));
  settleHousing(db,midnight(day+30));
  const ended=housing(db,id);
  assert.equal(ended.home,null);
  assert.equal(ended.inventory[0].id,placed.home.layout.objects[0].id);
  assert.equal(ended.cashCents,45);
  assert.deepEqual(ended.bonuses,{});
  assert.match(ended.notice,/lease ended/);
});

test("calendar catches missed renewals after reopening, manual move out and career reset cancel billing",t=>{
  const dir=mkdtempSync(join(tmpdir(),"rro-housing-"));
  const path=join(dir,"world.sqlite");
  const {db,id,act}=fixture(t,path);
  let reopened;
  t.after(()=>{
    if(reopened?.isOpen)reopened.close();
    rmSync(dir,{force:true,recursive:true});
  });
  const home=act("rent",{listingId:"studio"}).home;
  home.layout.objects=[piece("desk",0,0)];
  const saved=act("save",{layout:home.layout});
  db.close();
  reopened=createDatabase(path,reg);
  assert.deepEqual(housing(reopened,id),saved);
  assert.equal(stat(reopened,id,"intellect").homeBonus,.3);
  const live=new LiveService(reopened,reg,10,5);
  live.updateCalendar(home.nextRentAt);
  const renewal=housing(reopened,id);
  assert.equal(renewal.history.filter(r=>r.description.includes("weekly rent")).length,1);
  const moved=changeHousing(reopened,id,{regionId,action:"move-out",version:renewal.version});
  settleHousing(reopened,home.nextRentAt+20*86400000);
  assert.deepEqual(housing(reopened,id),moved);
  assert.equal(moved.inventory.length,1);
  startOver(reopened,reg,id,{generation:careerStatus(reopened,id).generation,confirm:"START OVER"});
  assert.equal(housing(reopened,id).inventory.length,0);
  assert.deepEqual(housing(reopened,id).history,[]);
});

test("server rejects invalid geometry, object cap bypass, fabricated ownership and excess spending atomically",t=>{
  const {db,id,act,funds}=fixture(t);
  assert.throws(()=>act("buy",{listingId:"studio",expectedCents:-1}),/price changed/);
  assert.throws(()=>act("rent",{listingId:"plot"}),{status:400});
  assert.throws(()=>act("buy",{listingId:"estate"}),{status:409});
  const rental=act("rent",{listingId:"studio"});
  const plan=rental.home.layout;
  assert.throws(()=>act("buy",{listingId:"cottage"}),{status:409});
  assert.throws(()=>act("save",{layout:{...plan,walls:[...plan.walls,{x:1,y:1,edge:"south",openingType:"solid",wallStyleId:"oak-panel"}]}}),/Rental/);
  act("move-out");
  funds(2000000);
  const owner=act("buy",{listingId:"studio"});
  const bad=patch=>assert.throws(()=>act("save",{layout:{...plan,...patch}}),{status:400});
  for(const objects of [
    [piece("chair",5,7)], [piece("sofa",9,0,90)], [piece("bed",0,0),piece("chair",2,1)],
    [piece("chair",1.25,2)], [piece("chair",1,1,45)], [piece("made-up",1,1)],
    [{...piece("chair",0,0),id:"stolen"}], [piece("chair",0,0),{...piece("chair",0,0),x:1}],
    Array.from({length:owner.home.objectLimit+1},(_,i)=>piece("chair",i%10,Math.floor(i/10)))
  ])bad({objects});
  bad({cells:plan.cells.slice(1)});
  bad({walls:plan.walls.slice(1)});
  bad({walls:[...plan.walls,plan.walls[0]]});
  const divider=Array.from({length:8},(_,y)=>({x:2,y,edge:"east",openingType:"solid",wallStyleId:"oak-panel"}));
  bad({walls:plan.walls.concat(divider)});
  divider[3].openingType="door";
  bad({walls:plan.walls.concat(divider),objects:[piece("sofa",0,0)]});
  bad({walls:plan.walls.concat(divider),objects:[piece("chair",3,3)]});
  assert.deepEqual(housing(db,id),owner);
  const fake=Array.from({length:storageLimit},(_,i)=>({id:"stored"+i,definitionId:"desk"}));
  assert.throws(()=>prepareHome(owner.home,plan,fake,false,{...plan,objects:[piece("desk",0,0)]}),/Sell/);
  funds(1);
  assert.throws(()=>act("save",{layout:{...plan,objects:[piece("tv",0,0)]}}),{status:409});
  assert.deepEqual(housing(db,id),{...owner,cashCents:1});
  assert.throws(()=>act("save",{layout:{...plan,walls:plan.walls.concat(divider)}}),{status:409});
  funds(100000);
  const ok=act("save",{layout:{...plan,walls:plan.walls.concat(divider)}});
  assert.equal(ok.home.layout.walls.length,plan.walls.length+8);
  assert.equal(ok.cashCents,100000-8*owner.construction.walls["oak-panel"]-owner.construction.openings.door);
});

test("an estate exceeds its former 80 pieces, pays only five matching bonuses and caps activity history",t=>{
  const {db,id,act,funds}=fixture(t);
  funds(9000000);
  const dexterity=()=>stat(db,id,"dexterity").value;
  const base=dexterity();
  const state=act("buy",{listingId:"estate"});
  const layout=state.home.layout;
  for(let y=0;y<8;y++)for(let x=0;x<10;x++)layout.objects.push(piece("floor-lamp",x,y));
  layout.objects.push(piece("floor-lamp",10,0));
  const full=act("save",{layout,expectedCents:-81*7500});
  assert.equal(full.home.layout.objects.length,81);
  assert.equal(full.home.objectLimit,1000);
  assert.deepEqual(full.bonuses,{dexterity:.5});
  assert.equal(dexterity(),base+.5);
  const move=structuredClone(full.home.layout);
  const [lamp,...rest]=move.objects;
  Object.assign(lamp,{x:11,y:0,rotation:90});
  const save=objects=>act("save",{layout:{...move,objects},expectedCents:0});
  assert.equal(save(move.objects).cashCents,full.cashCents);
  assert.equal(dexterity(),base+.5);
  const four=rest.slice(0,4);
  const stored=save(four);
  assert.equal(stored.inventory.length,77);
  assert.equal(dexterity(),base+.4);
  assert.ok(stored.inventory.some(item=>item.id===lamp.id));
  assert.equal(save([lamp,...four]).inventory.length,76);
  assert.equal(dexterity(),base+.5);
  assert.equal(save(move.objects).inventory.length,0);
  assert.equal(dexterity(),base+.5);
  const packed=act("sell");
  assert.equal(dexterity(),base);
  for(const o of packed.inventory.slice(0,13))act("sell-item",{itemId:o.id});
  assert.equal(housing(db,id).history.length,12);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM housing_receipts").get().n,12);
});

test("restaurant indoor and patio limits apply at purchase, before charging or reserving stock",t=>{
  const {db,account,funds}=fixture(t);
  funds(2000000);
  const {id}=foundRestaurant(db,reg,account,{name:"Willow Lane",regionId,finance:true});
  const plan=getLayout(db,reg,id);
  assert.equal(plan.objectLimit,64);
  assert.equal(plan.outdoorLimit,40);
  const insert=db.prepare("INSERT INTO object_instances(id,restaurant_id,definition_id,grid_x,grid_y,placed_at,updated_at) VALUES(?,?,'chair',0,0,0,0)");
  for(let i=plan.objects.length;i<plan.objectLimit;i++)insert.run("filler_"+i,id);
  const outside=db.prepare("INSERT INTO lot_props VALUES(?,?,'prop',0,0,0)");
  for(let i=0;i<plan.outdoorLimit;i++)outside.run("garden_"+i,id);
  assert.throws(()=>placeObject(db,reg,account,id,{definitionId:"table-two",x:0,y:0}),/indoor pieces/);
  assert.throws(()=>editLot(db,reg,account,id,{action:"place",sku:"thing",x:0,z:0}),/outdoor pieces/);
  assert.equal(db.prepare("SELECT treasury_cents AS n FROM restaurants WHERE id=?").get(id).n,plan.treasuryCents);
});
