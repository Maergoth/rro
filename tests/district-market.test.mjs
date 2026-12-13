import assert from "node:assert/strict";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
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
