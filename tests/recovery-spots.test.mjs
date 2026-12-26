import test from "node:test";
import assert from "node:assert/strict";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {getLayout} from "../dist/server/layout-service.js";
import {floorAccess} from "../dist/server/floor-visits.js";
import {collisionMap,walk} from "../dist/server/movement.js";
import {recoverySpot,recoveryLayout} from "../dist/server/recovery-spots.js";
import {markWorkPoints,near,workStop} from "../dist/server/floor-work.js";
import {canPositions} from "../dist/server/trash-cans.js";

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
    const ice=layout.iceMachine;
    assert.equal(ice?.width*ice?.height,2,id);
    for(const f of access.fixtures)if(f.def.id==="three-comp-sink" || f.def.id.startsWith("dish-machine")){
      const gapX=Math.max(f.x-ice.x-ice.width,ice.x-f.x-f.w);
      const gapY=Math.max(f.y-ice.y-ice.height,ice.y-f.y-f.h);
      assert.ok(Math.max(gapX,gapY)>=1,id+" needs space between the ice machine and dishwashing");
    }
    markWorkPoints(layout,registry);
    const before=floorAccess({...layout,iceMachine:null},registry.furnitureById);
    assert.equal(before.reachable.length,access.reachable.length+2,id);
    const points=layout.interactionPoints[ice.id];
    assert.equal(points.length,2,id);
    assert.equal(layout.objects.some(o=>o.id===ice.id),false);
    const bins=canPositions(layout,registry);
    const stop=workStop(layout,registry,"",{},0,ice.id);
    for(let dx=0;dx<ice.width;dx++)for(let dy=0;dy<ice.height;dy++){
      const n=access.index(ice.x+dx,ice.y+dy);
      assert.ok(before.reached[n] && !access.reached[n],id);
      assert.equal(recoverySpot(layout,ice.x+dx,ice.y+dy),null);
    }
    for(const p of points){
      assert.ok(near({position_x:p.x,position_y:p.y},stop,layout),id);
      assert.ok(bins.every(bin=>Math.hypot(p.x-bin.x,p.y-bin.y)>.64));
      const [dx,dy]=[[0,1],[-1,0],[0,-1],[1,0]][ice.rotation/90];
      const blocked=move(map,p.x,p.y,-dx,-dy);
      assert.ok(Math.hypot(blocked.x-p.x,blocked.y-p.y)<.5,id);
    }
    for(const [station,places] of Object.entries(before.interactionPoints)){
      assert.deepEqual(layout.interactionPoints[station],places,id+" preserves "+station);
    }
    const {x,y,edge}=cold.door,[dx,dy]=direction[edge];
    if(layout.width>24){
      const [w,h]=({40:[6,6],52:[9,7],68:[12,9]})[layout.width];
      assert.deepEqual([cold.x,cold.y,cold.width,cold.height],[layout.width-w,3,w,h],id);
      assert.deepEqual([edge,x,y],["north",cold.x+Math.floor(w/2)+.5,3.5]);
      for(let j=0;j<h;j++)for(let i=0;i<w;i++){
        const cell=access.index(cold.x+i,cold.y+j);
        const shelf=i===0 || i===w-1 || j===h-1;
        assert.equal(!!access.reached[cell],!shelf,id);
        assert.equal(!!(map.cells[cell]&16),shelf,id);
      }
      const center=move(map,x,y,0,1,Math.floor(h/2));
      assert.ok(center.y>cold.y+h/2-.6);
      assert.ok(move(map,center.x,center.y,1,0,w).x<=cold.x+w-1);
      assert.ok(move(map,center.x,center.y,0,1,h).y<=cold.y+h-1);
    }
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
