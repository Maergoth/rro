import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {floorFinishes,wallFinishes,homeSurfaces,homeWallStyles} from "../dist/server/finishes.js";
import {homePlan,prepareHome} from "../dist/server/home-layout.js";
import {foundRestaurant,getLayout,paintFloor,upsertWall} from "../dist/server/layout-service.js";
import {building} from "../tools/art/building.mjs";

const reg=loadContent();
test("window bays carry adjoining base mouldings and lower panels through to the sill",()=>{
  function boxes(wall,kind){
    const pieces=[];
    building({wall,kind,box:(...dimensions)=>pieces.push(dimensions),rod:()=>{}});
    return pieces;
  }
  for(const {id} of JSON.parse(readFileSync("packages/game-data/core/construction.json","utf8")).wallStyles){
    const solid=boxes(id,"solid"),bay=boxes(id,"window");
    // Include both faces, the recessed fields and the trim above the skirting.
    const height=["painted-plaster","oak-panel"].includes(id)?1.43:.18;
    const bands=solid.filter(([,,z,,,h])=>z+h/2<=height);
    assert.ok(bands.length>=2,id);
    for(const band of bands)assert.ok(bay.some(b=>b.every((v,i)=>v===band[i])),id+" missing "+band);
  }
});

test("every generated wall and floor swatch matches the server catalog and its space type",()=>{
  const gd=readFileSync("apps/client-godot/scripts/finish_catalog.gd","utf8");
  function dictionary(name){
    const text=gd.split("const "+name+":={")[1].split("}")[0].trim().replace(/,$/,"");
    return JSON.parse("{"+text+"}");
  }
  const styles=dictionary("STYLES"),floors=dictionary("FLOORS"),walls=dictionary("WALLS");
  assert.deepEqual(new Set(Object.keys(floors)),homeSurfaces);
  assert.deepEqual(new Set(Object.keys(walls)),homeWallStyles);
  assert.deepEqual(new Set(Object.keys(styles)),new Set([...floorFinishes,...wallFinishes].map(f=>f.id)));
  assert.deepEqual(new Set(floorFinishes.map(f=>f.spaceType)),new Set(["dining","bar","kitchen","bathroom","outdoor"]));
  const build=reg.content.construction;
  for(const f of [...floorFinishes,...wallFinishes]){
    assert.deepEqual(styles[f.id],[f.base,f.pattern,...f.colors.split(" ")]);
    const matching=(f.spaceType?build.surfaces:build.wallStyles).filter(s=>s.id===f.id);
    assert.equal(matching.length,1);
    assert.equal(matching[0].costCents,f.costCents);
    assert.equal(matching[0].spaceType,f.spaceType);
    if(f.spaceType){
      assert.ok(matching[0].ratings);
      assert.equal(floors[f.id],f.spaceType==="outdoor"?undefined:f.label);
    }else assert.deepEqual(walls[f.id],[f.label,f.colors.split(" ")[0]]);
  }
});

test("home plans allow the whole interior palette, reject patio and forged finishes and keep leases fixed",()=>{
  const spec={id:"studio",width:16,height:16,objectLimit:20,bonusSlots:1};
  const prior=homePlan(spec),draft=structuredClone(prior);
  [...homeSurfaces].forEach((id,i)=>{draft.cells[i].surfaceId=id});
  [...homeWallStyles].forEach((id,i)=>{draft.walls[i].wallStyleId=id});
  const saved=prepareHome(spec,prior,[],false,draft);
  assert.deepEqual(saved.layout,draft);
  assert.throws(()=>prepareHome(spec,prior,[],true,draft),/Rental walls/);
  draft.walls[0].wallStyleId="unknown-wall";
  assert.throws(()=>prepareHome(spec,prior,[],false,draft),/Unknown wall/);
  draft.walls=prior.walls;
  assert.throws(()=>prepareHome(spec,prior,[],true,draft),/Rental floors/);
  draft.cells[0].surfaceId="sandstone-paver";
  assert.throws(()=>prepareHome(spec,prior,[],false,draft),/floor tile/);
});

test("restaurant pays for new finishes once and preserves wall openings and kitchen tags",t=>{
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"StudioTest",password:"Testing2026!",email:"finish@example.test",displayName:"Maria"});
  db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(4000000,account.characterId);
  const {id}=foundRestaurant(db,reg,account,{name:"Studio",regionId:"us-mid-atlantic",finance:true});
  const before=getLayout(db,reg,id);
  const tile={surfaceId:"ivory-grid",area:{x:0,y:0,width:3,height:1}};
  const edge={x:0,y:0,edge:"north",length:2,openingType:"window",wallStyleId:"lagoon-zellige",rotation:0};
  const floor=paintFloor(db,reg,account,id,tile);
  const wall=upsertWall(db,reg,account,id,edge);
  assert.equal(floor.costCents,3*2300);
  assert.equal(wall.costCents,2*6800);
  assert.throws(()=>paintFloor(db,reg,account,id,tile),/already/);
  assert.throws(()=>upsertWall(db,reg,account,id,edge),/already/);
  assert.throws(()=>paintFloor(db,reg,account,id,{...tile,surfaceId:edge.wallStyleId}),/Unknown floor/);
  assert.throws(()=>upsertWall(db,reg,account,id,{...edge,wallStyleId:tile.surfaceId}),/Unknown wall/);
  const after=getLayout(db,reg,id);
  assert.equal(after.treasuryCents,before.treasuryCents-floor.costCents-wall.costCents);
  assert.equal(after.walls.filter(w=>w.openingType==="window"&&w.wallStyleId===edge.wallStyleId).length,2);
  assert.equal(after.cells.filter(c=>c.surfaceId===tile.surfaceId&&c.roomTag==="kitchen").length,3);
  assert.equal(after.floorTypes[tile.surfaceId],"kitchen");
});
