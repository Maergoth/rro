import assert from "node:assert/strict";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {ensureLayout,foundRestaurant} from "../dist/server/layout-service.js";
import {setMenu} from "../dist/server/menu.js";
import {generatePlots,landValueCents} from "../dist/server/plots.js";
import {supplier} from "../dist/server/supplier.js";
import {competitionBand,estimatedBuyoutCents,reputationGrade} from "../dist/server/market-card.js";
import {LiveService} from "../dist/server/live-service.js";
import {regionalMarket} from "../dist/server/market.js";
import {distanceSquared,localDraw,pressure,weeklyListings} from "../dist/server/market-sites.js";
import {expandDistrict,freeAddress,opposition} from "../dist/server/opponents.js";

const reg=loadContent(),regionId="us-mid-atlantic";
function city(t){
  t.mock.timers.enable({apis:["Date"],now:Date.parse("2027-03-12T17:00:00Z")});
  const db=createDatabase(":memory:",reg),live=new LiveService(db,reg,10,5);
  t.after(()=>{live.stop();db.close();});
  const owner=signup(db,reg,{username:"Lola",email:"lola@example.invalid",password:"Kitchen2027!",displayName:"Lola"}).account;
  const read=()=>live.listWorld().countries.flatMap(c=>c.regions).find(r=>r.id===regionId);
  return {db,live,owner,read};
}

test("vacant streets quote existing parcels and keep a stable score through listing changes",t=>{
  const {db,read,owner}=city(t);
  const {cells,refreshAt}=read().market,plots=generatePlots(owner.characterId);
  const listed=cells.filter(c=>c.forSale);
  assert.ok(new Set(listed.map(c=>c.lotScore)).size>1);
  assert.ok(new Set(listed.map(c=>c.featuredPlot)).size>1);
  for(const point of listed){
    assert.ok(point.lotScore>0&&point.lotScore<=100);
    assert.ok(plots[point.featuredPlot]?.priceCents>0);
    for(const key of ["reputationGrade","priceCents","propertyValue","propertyValueCents","competitionBand"])assert.ok(!(key in point));
  }
  t.mock.timers.setTime(refreshAt);
  const next=read().market.cells;
  for(const point of listed){
    assert.equal(next[point.cell].lotScore,point.lotScore);
    assert.equal(next[point.cell].featuredPlot,point.featuredPlot);
  }
  const point=next.find(p=>p.forSale),plot=plots[point.featuredPlot];
  const receipt=foundRestaurant(db,reg,owner,{name:"Arcade",regionId,site:point.cell,plotId:plot.id,ownerOptIn:true,finance:true});
  assert.equal(receipt.foundingCostCents+receipt.debtCents,plot.priceCents);
  assert.equal(read().market.cells[point.cell].lotScore,point.lotScore);
});

test("district summaries reflect the active menu, guest reviews and real contents without materializing idle rivals",t=>{
  const {db,read,owner,live}=city(t);
  assert.deepEqual([0,19.9,20,37.9,38,100].map(competitionBand),["Low","Low","Medium","Medium","High","High"]);
  assert.deepEqual([1.9,2,3,4,4.5,5].map(reputationGrade),["F","D","C","B","A","A"]);
  const first=read(),npc=first.sites[0];
  assert.equal(db.prepare("SELECT 1 FROM floor_cells WHERE restaurant_id=?").get(npc.id),undefined);
  ensureLayout(db,reg,npc.id);
  assert.ok(npc.location.propertyValueCents>1000000);
  assert.equal(read().market.cells[npc.cell].propertyValueCents,npc.location.propertyValueCents);
  const site=first.market.cells.find(p=>p.forSale).cell;
  const {id}=foundRestaurant(db,reg,owner,{name:"Trial",regionId,site,finance:true});
  const current=()=>read().market.cells[site];
  const before=current();
  assert.ok(before.propertyValueCents>1000000);
  assert.equal(before.propertyValueCents%100,0);
  for(const key of ["propertyValue","sales","contents","building","plot"])assert.ok(!(key in before));
  assert.equal(before.reputationGrade,"C");
  assert.ok(!("featuredPlot" in before));
  db.prepare("UPDATE restaurants SET rating=4.8 WHERE id=?").run(id);
  const menu={mains:["house"],drinks:["soda"],pricing:"standard",bulk:false};
  setMenu(db,id,owner.characterId,menu);
  const regular=current();
  assert.equal(regular.priceCents,1700+11*first.demand);
  assert.equal(regular.reputationGrade,"A");
  assert.ok(regular.propertyValueCents>before.propertyValueCents);
  setMenu(db,id,owner.characterId,{...menu,mains:["house","special"],drinks:["soda","sunset"],pricing:"premium"});
  assert.equal(current().priceCents,regular.priceCents+400+600+300);
  assert.equal(current().propertyValueCents,regular.propertyValueCents,"raising menu prices alone adds no value");
  supplier(db,reg,owner,{action:"buy",restaurantId:id,sku:"cargo-bicycle-00"});
  const purchased=current();
  assert.ok(purchased.propertyValueCents>regular.propertyValueCents);
  supplier(db,reg,owner,{action:"store",restaurantId:id,sku:"cargo-bicycle-00"});
  assert.equal(current().propertyValueCents,purchased.propertyValueCents);
  db.prepare("INSERT INTO ingredient_lots(restaurant_id,ingredient,quantity,expires_at,unit_cents) VALUES(?,?,?,?,?)")
    .run(id,"tomato",100,Date.now()+60000,100);
  assert.equal(current().propertyValueCents,purchased.propertyValueCents+10000);
  t.mock.timers.tick(60000);
  assert.equal(current().propertyValueCents,purchased.propertyValueCents);
  assert.deepEqual(live.listRestaurants(regionId).find(v=>v.id===id).location,current());
});

test("a buyout estimate rewards a better site, improvements and a trading history without counting a shell twice",()=>{
  const lot={featuredPlot:2,lotScore:50},plot=generatePlots("appraisal")[2];
  const vacant={...plot,building:[0,0],structure:"Vacant",priceCents:plot.priceCents-780000};
  assert.equal(landValueCents(plot,2,50),landValueCents(vacant,2,50));
  assert.equal(landValueCents(plot,2,50),vacant.priceCents);
  assert.ok(landValueCents(plot,2,70)>landValueCents(plot,2,50));
  assert.ok(landValueCents({...plot,obstacles:[]},2,50)>landValueCents(plot,2,50));
  const value={plot,building:700000,contents:340000,sales:0};
  const estimate=extra=>estimatedBuyoutCents({...value,...extra},lot,5);
  assert.ok(estimate({building:0})<estimate({}));
  assert.equal(estimate({sales:100000})-estimate({}),10000);
  assert.equal(estimate({sales:1e9}),estimate({sales:2e9}),"goodwill is bounded");
  assert.equal(estimate({building:0,sales:100000}),estimate({building:0}),"land alone has no trading premium");
});

test("only settled restaurant and background sales within the last thirty days increase the estimate",t=>{
  const {db,read,owner}=city(t);
  const site=read().market.cells.find(p=>p.forSale).cell;
  const {id}=foundRestaurant(db,reg,owner,{name:"Harbor Row",regionId,site,finance:true});
  const value=()=>read().market.cells[site].propertyValueCents;
  const initial=value();
  db.prepare("UPDATE restaurants SET treasury_cents=1 WHERE id=?").run(id);
  db.prepare("UPDATE restaurant_plots SET debt_cents=0 WHERE restaurant_id=?").run(id);
  const post=db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
    VALUES (?,?,?,160000,'shift','demo',?)`);
  post.run("other",id,"loan-payment",Date.now());
  assert.equal(value(),initial);
  post.run("staffed",id,"shift-revenue",Date.now());
  assert.equal(value(),initial+10000);
  post.run("offline",id,"npc-sales",Date.now());
  assert.equal(value(),initial+20000);
  t.mock.timers.tick(30*86400000);
  assert.equal(value(),initial);
});

test("only weekly listings may be previewed or bought, and switching weeks and adding addresses preserve every title",t=>{
  const {db,read,owner,live}=city(t);
  const current=read(),week=current.market;
  assert.equal(week.refreshAt,Date.parse("2027-03-15T04:00:00Z"));
  const offers=week.cells.filter(c=>c.forSale);
  assert.equal(offers.length,14);
  assert.equal(freeAddress(db,regionId),offers[0].cell);
  const hidden=week.cells.find(c=>!c.forSale&&!current.sites.some(s=>s.cell===c.cell));
  const buy=site=>foundRestaurant(db,reg,owner,{name:"Towpath",regionId,site,finance:true});
  assert.throws(()=>opposition(db,regionId,"",hidden.cell),/unavailable/);
  assert.throws(()=>buy(hidden.cell),/unavailable/);
  assert.deepEqual(week,read().market);
  t.mock.timers.setTime(week.refreshAt);
  const next=read().market;
  const stale=offers.find(c=>!next.cells[c.cell].forSale);
  assert.ok(stale);
  assert.throws(()=>buy(stale.cell),/unavailable/);
  const fresh=next.cells.find(c=>c.forSale);
  const {id}=buy(fresh.cell);
  assert.equal(read().market.cells[fresh.cell].forSale,false);
  expandDistrict(db,regionId,70,1);
  t.mock.timers.setTime(next.refreshAt);
  const after=read();
  assert.equal(after.market.cells.length,80);
  assert.equal(after.sites.find(s=>s.id===id).cell,fresh.cell);
  assert.equal(after.market.cells[fresh.cell].forSale,false);
  for(const {cell,x,y,lon,lat} of week.cells)
    assert.deepEqual([after.market.cells[cell].x,after.market.cells[cell].y,after.market.cells[cell].lon,after.market.cells[cell].lat],[x,y,lon,lat]);
  const lookup=live.listRestaurants(regionId).find(r=>r.id===id);
  assert.deepEqual(lookup.location,after.market.cells[fresh.cell]);
  assert.equal(weeklyListings("x",3,new Set([0,2])).listed.has(1),true);
});

test("gradients vary across a district and local overlap reduces draw smoothly without penalizing the restaurant itself",t=>{
  const {live}=city(t);
  const point={x:.1,y:.5,cell:0};
  const venue=(km,cell=1,rating=4)=>({...point,x:point.x+km/12,rating,cell});
  assert.equal(pressure(point,[venue(0,0)]),0);
  assert.ok(pressure(point,[venue(.5)])>pressure(point,[venue(1.5)]));
  assert.ok(pressure(point,[venue(1.5)])>pressure(point,[venue(3)]));
  assert.ok(pressure(point,[venue(1.5),venue(2,2)])>pressure(point,[venue(1.5)]));
  assert.ok(pressure(point,[venue(1,1,5)])>pressure(point,[venue(1,1,2)]));
  for(const city of live.listWorld().countries.flatMap(c=>c.regions)){
    const {cells}=city.market;
    assert.equal(cells.length,city.capacity);
    for(const metric of ["costIndex","demand","competition"]){
      assert.ok(cells.every(c=>c[metric]>=0&&c[metric]<=100));
      assert.ok(new Set(cells.map(c=>c[metric])).size>1);
    }
    assert.ok(cells.every(c=>c.x>0&&c.x<1&&c.y>0&&c.y<1));
    for(const key of Object.keys(city.resources))
      assert.ok(new Set(cells.map(c=>c.resources[key])).size>1);
    for(const site of city.sites)assert.equal(site.location.forSale,false);
  }
});

test("the same budget is shared by local draw, and a rival competes more strongly near its own site",t=>{
  const {db,live,read}=city(t);
  const sites=read().sites;
  const first=sites[0];
  const byDistance=sites.slice(1).sort((a,b)=>distanceSquared(a.location,first.location)-distanceSquared(b.location,first.location));
  const near=byDistance[0],far=byDistance.at(-1);
  const market=()=>regionalMarket(db,reg,regionId);
  const budget=market().budget;
  const place=id=>market().places.find(p=>p.id===id);
  live.openShift(first.id,null);
  assert.equal(place(first.id).location.competition,0);
  live.openShift(far.id,null);
  const before=place(first.id);
  const distant=place(far.id);
  live.openShift(near.id,null);
  const after=place(first.id);
  assert.ok(after.location.competition>before.location.competition);
  assert.ok(after.weight<before.weight);
  assert.ok(after.share<before.share);
  assert.ok(localDraw(after.location)<localDraw(before.location));
  assert.ok(after.weight/before.weight<place(far.id).weight/distant.weight);
  assert.equal(market().budget,budget);
  assert.equal(market().used+market().remaining,budget);
});
