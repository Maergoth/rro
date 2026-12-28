import test from "node:test";
import assert from "node:assert/strict";
import {loadContent} from "../dist/server/content.js";
import {checkSpots,diningTables,floorAccess} from "../dist/server/floor-visits.js";
import {tableGroups} from "../dist/server/host-service.js";
import {visitServer} from "../dist/server/dining-visit.js";

import {canPositions} from "../dist/server/trash-cans.js";
const content=loadContent();
const furniture=content.furnitureById;
const width=22,height=16;
function room(){
  const layer=()=>({walls:[],objects:[],cells:Array.from({length:width*height},(_,n)=>({
    x:n%width,y:Math.floor(n/width),walkable:1,roomTag:"dining"
  }))});
  return {...layer(),width,height,walkToWork:true,entrance:{x:1.5,y:15.5,edge:"south"},
    site:{upper:[layer(),layer()],stairs:[{level:0,x:3,y:2},{level:1,x:8,y:2}]}};
}
function fixture(layout,id,x,y,level,definitionId="table-two"){
  const {width,height}=furniture.get(definitionId);
  layout.objects.push({id,x,y,level,definitionId,width,height,rotation:0});
}

test("bins and tied bags stay on the workstation floor, clear of the stair landings",()=>{
  const layout=room();
  fixture(layout,"prep",14,6,2,"prep");
  fixture(layout,"pass",14,6,1,"pass");
  const bins=canPositions(layout,content);
  assert.deepEqual(bins.map(b=>[b.id,b.elevation??0]),[["sink",0],["prep",6],["pass",3]]);
  const access=floorAccess(layout,furniture);
  for(const bin of bins){
    for(const [x,y] of [[bin.x,bin.y],[bin.bagX,bin.bagY]]){
      const n=access.index(Math.floor(x),Math.floor(y),(bin.elevation??0)/3);
      assert.equal(access.reached[n],1);
      assert.ok(!layout.site.stairs.some(s=>x>=s.x && x<s.x+3 && y>=s.y && y<s.y+8));
    }
  }
});

test("A visit and its staff check stay at the chosen table even when all floors share an address",()=>{
  const layout=room();
  for(let i=0;i<3;i++)fixture(layout,"t"+i,14,6,i);
  fixture(layout,"upstairs-range",14,1,1,"range");
  const tables=diningTables(layout,furniture);
  assert.equal(tables.length,3);
  const parties=tables.map(t=>({id:t.tableObjectId,tableObjectId:t.tableObjectId,tableLabel:t.label,size:2}));
  const spots=checkSpots({layout,parties},furniture);
  const checks=spots.filter(s=>s.kind==="table");
  assert.equal(spots.find(s=>s.kind==="kitchen").elevation,3);
  assert.equal(checks.length,3);
  const access=floorAccess(layout,furniture);
  layout.interactionPoints=access.interactionPoints;
  for(const point of checks){
    const level=Number(point.id[1]);
    assert.equal(point.elevation??0,level*3);
    assert.ok(point.x<width && point.y<height);
    const route=access.route(layout.entrance,point);
    assert.ok(route && route.length);
    assert.equal(route.filter(p=>(p.elevation??0)%3!==0).length,level*6);
    const serve=elevation=>visitServer({layout,dutySlots:[],presences:[
      {kind:"employee",roleId:"server",x:point.x,y:point.y,elevation,characterId:"worker"}
    ]},point.id,()=>false);
    assert.equal(serve(level*3).serverPresent,true);
    assert.equal(serve((level+1)%3*3).serverPresent,false);
  }
  const remaining=checkSpots({layout,parties:parties.filter(p=>p.id==="t2")},furniture,spots);
  assert.deepEqual(remaining.find(s=>s.id==="t2"),checks.find(s=>s.id==="t2"));
  layout.site.stairs.pop();
  assert.equal(checkSpots({layout,parties},furniture,spots).some(s=>s.id==="t2"),false);
});

test("Hosts never combine across decks, over stair landings or through upstairs walls",()=>{
  const layout=room();
  fixture(layout,"a",12,6,0);
  fixture(layout,"b",17,6,1);
  const groups=()=>tableGroups(layout,furniture,diningTables(layout,furniture),4).map(g=>g.map(t=>t.tableObjectId).sort().join("+"));
  assert.deepEqual(groups(),[]);
  fixture(layout,"c",12,6,1);
  fixture(layout,"below",16,6,0,"plants");
  assert.deepEqual(groups(),["b+c"]);
  layout.site.upper[0].walls.push({x:15,y:6,edge:"east",openingType:"solid"});
  assert.deepEqual(groups(),[]);
  layout.site.upper[0].walls.length=0;
  layout.site.stairs[0]={x:14,y:6,level:0};
  layout.objects.find(o=>o.id==="c").x=11;
  assert.deepEqual(groups(),[]);
});
