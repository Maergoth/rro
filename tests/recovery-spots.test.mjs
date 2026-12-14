import test from "node:test";
import assert from "node:assert/strict";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getLayout} from "../dist/server/layout-service.js";
import {floorAccess} from "../dist/server/floor-visits.js";
import {collisionMap,walk} from "../dist/server/movement.js";
import {recoverySpot,recoveryLayout} from "../dist/server/recovery-spots.js";

const registry=loadContent();
const direction={north:[0,-1],east:[1,0],south:[0,1],west:[-1,0]};
const move=(map,x,y,dx,dy,tiles=1)=>walk({...map,speed:2},x,y,dx,dy,30*tiles);

test("every generated floor retains its reachable aisles and both physical recovery spaces",t=>{
  const db=createDatabase(":memory:",registry);
  t.after(()=>db.close());
  const plans=new Set();
  for(const {id} of db.prepare("SELECT id FROM restaurants WHERE is_npc=1 AND build_width>0").all()){
    const layout=getLayout(db,registry,id,false);
    const {walkIn:cold,dumpster:pad}=layout;
    assert.ok(cold && pad,id);
    plans.add(JSON.stringify(layout.objects.map(o=>[o.definitionId,o.x,o.y,o.rotation])));
    const access=floorAccess(layout,registry.furnitureById);
    const prior=floorAccess({...layout,walls:layout.walls.filter(w=>!w.walkIn)},registry.furnitureById);
    assert.equal(prior.reachable.length,access.reachable.length,id);
    for(const room of [cold,pad]){
      const {x,y}=room.door;
      assert.ok(access.reached[access.index(Math.floor(x),Math.floor(y))],id);
    }
    const map=collisionMap(layout,registry);
    const {x,y,edge}=cold.door,[dx,dy]=direction[edge];
    assert.equal(recoverySpot(layout,x+dx,y+dy),null);
    const inside=move(map,x+dx,y+dy,-dx,-dy,2);
    assert.equal(recoverySpot(layout,inside.x,inside.y),"walkIn");
    const atWall=move(map,x+dx+dy,y+dy+dx,-dx,-dy);
    assert.equal(recoverySpot(layout,atWall.x,atWall.y),null);
    const exit=pad.door,normal=direction[exit.edge];
    const outside=move(map,exit.x,exit.y,...normal,2);
    assert.equal(recoverySpot(layout,outside.x,outside.y),"dumpster");
    const back=move(map,outside.x,outside.y,-normal[0],-normal[1],2);
    assert.equal(recoverySpot(layout,back.x,back.y),null);
  }
  assert.ok(plans.size>=6);
});

test("only the exit reaches the exterior pad, with no clipping through adjacent walls or the dumpster",()=>{
  for(const [edge,[dx,dy]] of Object.entries(direction)){
    const cells=Array.from({length:100},(_,i)=>({x:i%10,y:Math.floor(i/10),roomTag:"dining",walkable:1}));
    const wall={x:dx===1?9:dx===-1?0:4,y:dy===1?9:dy===-1?0:4,edge,openingType:"service-door"};
    const layout={width:10,height:10,cells,walls:[wall],objects:[]};
    Object.assign(layout,recoveryLayout(layout,registry));
    const {x,y}=layout.dumpster.door;
    const map=collisionMap(layout,registry);
    const wallStop=move(map,x+dy,y+dx,dx,dy,4);
    assert.equal(recoverySpot(layout,wallStop.x,wallStop.y),null);
    const end=move(map,x,y,dx,dy,9);
    assert.equal(recoverySpot(layout,end.x,end.y),"dumpster");
    assert.ok(Math.hypot(end.x-x,end.y-y)>2.5 && Math.hypot(end.x-x,end.y-y)<3);
    const side=move(map,end.x,end.y,dy,dx);
    const blocked=move(map,side.x,side.y,-dx,-dy,4);
    assert.equal(recoverySpot(layout,blocked.x,blocked.y),"dumpster");
  }
});
