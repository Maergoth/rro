import assert from "node:assert/strict";
import test from "node:test";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getLayout} from "../dist/server/layout-service.js";
import {collisionMap,walk} from "../dist/server/movement.js";
import {addWaste,emptyCan,trashCans,trashCounts} from "../dist/server/trash-cans.js";

const registry=loadContent();
function setup(t){
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const houses=db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 18").all();
  for(const {id} of houses)db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES(?,?,'open',0,3600000)").run(id,id);
  return {db,houses,shift:houses[0].id};
}

test("waste is distributed once, can overflow, and emptying one station cannot clear any other",t=>{
  const {db,houses,shift}=setup(t);
  const other=houses[1].id;
  const layout=getLayout(db,registry,shift,false);
  const rolls=[.1,.5,.9,.45];
  t.mock.method(Math,"random",()=>rolls.shift()??.4);
  addWaste(db,shift,4);
  assert.deepEqual(trashCounts(db,shift),{sink:1,prep:2,pass:1});
  const first=trashCans(db,shift,layout,registry);
  addWaste(db,shift,15);
  addWaste(db,other,3);
  const next=trashCans(db,shift,{...layout,crewPositions:[{x:1,y:3}]},registry);
  assert.deepEqual(next,first.map(can=>can.id==="prep"?{...can,count:17}:can));
  assert.ok(next[1].count>next[1].capacity);
  assert.equal(emptyCan(db,shift,"prep"),17);
  assert.equal(emptyCan(db,shift,"prep"),0);
  assert.equal(emptyCan(db,shift,"bogus"),0);
  assert.deepEqual(trashCounts(db,shift),{sink:1,prep:0,pass:1});
  assert.deepEqual(trashCounts(db,other),{sink:0,prep:3,pass:0});
  assert.deepEqual(trashCans(db,other,layout,registry).map(c=>c.count),[0,3,0]);
});

test("starter kitchen bins and tied bags have different open floor cells beyond furniture and doorways",t=>{
  const {db,houses}=setup(t);
  for(const {id} of houses){
    const layout=getLayout(db,registry,id,false);
    const bins=trashCans(db,id,layout,registry);
    const map=collisionMap(layout,registry);
    const live=collisionMap(layout,registry,bins);
    assert.equal(live.boxes.length,map.boxes.length+3);
    assert.deepEqual(bins.map(b=>b.id),["sink","prep","pass"]);
    const occupied=new Set();
    for(const b of bins){
      for(const [dx,dy] of [[0,1],[0,-1],[1,0],[-1,0]]){
        const p=walk(live,b.x-dx,b.y-dy,dx,dy,40);
        assert.ok(Math.hypot(p.x-b.x,p.y-b.y)>=.63);
      }
      for(const [x,y] of [[b.x,b.y],[b.bagX,b.bagY]]){
        if(x===undefined)continue;
        assert.ok(!occupied.has(x+"/"+y));
        occupied.add(x+"/"+y);
        const cell=layout.cells.find(c=>c.x+.5===x && c.y+.5===y);
        assert.ok(cell.walkable && ["kitchen","storage"].includes(cell.roomTag));
        assert.ok(!map.boxes.some(([a,c,d,e])=>a<x && x<d && c<y && y<e));
        assert.ok(!layout.walls.some(w=>w.x===cell.x && w.y===cell.y && ["door","arch","service-door"].includes(w.openingType)));
      }
    }
  }
});

test("only connected aisles qualify, even after a rotated machine moves and the wall gains a door",t=>{
  const {db,shift}=setup(t);
  const width=18,height=10;
  const cells=Array.from({length:width*height},(_,i)=>({x:i%width,y:Math.floor(i/width),roomTag:"kitchen",walkable:1}));
  const walls=Array.from({length:height},(_,y)=>({x:8,y,edge:"east",openingType:"solid"}));
  const sink={id:"washer",definitionId:"precision-dish-machine",x:13,y:3,rotation:90};
  const layout={width,height,cells,walls,objects:[sink],entrance:{x:.5,y:.5}};
  const bins=()=>trashCans(db,shift,layout,registry);
  assert.ok(bins().every(b=>b.x<9));
  walls[4].openingType="door";
  const open=bins()[0];
  assert.ok(open.x>9 && (open.y<3 || open.y>7));
  sink.x=2;
  sink.rotation=0;
  const moved=bins()[0];
  assert.ok(moved.x<9 && (moved.x<2 || moved.x>6));
  moved.x=999;
  assert.ok(bins()[0].x<9);
  for(const cell of cells)cell.walkable=Number(cell.y===0 && cell.x<2);
  assert.deepEqual(bins(),[],"a tiny shell must fall back to a generic job instead of stranding waste");
});
