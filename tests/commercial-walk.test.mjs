import assert from "node:assert/strict";
import test from "node:test";
import {CrewPaths} from "../dist/server/crew-paths.js";
import {collisionMap,walk} from "../dist/server/movement.js";
import {avoidGroundFixtures} from "../dist/server/commercial-walk.js";

const width=28,height=22;
const content={walkCellsPerSecond:6,furnitureById:new Map()};
const flight={x:4,y:3,level:0};
const bay={x:11,y:2,rotation:0,space:"standard"};
const upper={cells:[],walls:[],objects:[]};
for(let y=1;y<=10;y++)for(let x=1;x<=10;x++)upper.cells.push({x,y,walkable:1});
const site=Object.freeze({stairs:[flight],upper:[upper],bays:[bay]});
const plan={width,height,site,cells:[],walls:[],objects:[],parking:site.bays};
const close=(a,b)=>assert.ok(Math.abs(a-b)<1e-6,a+" vs "+b);

test("commercial stairs connect both landings, block side entry and keep vertically separated bodies apart",()=>{
  const map=collisionMap(plan,content);
  const up=walk(map,5.5,10.5,0,-1,70);
  close(up.y,3.5);
  close(up.elevation,3);
  close(walk(map,3.5,6.5,1,0,24).x,4);
  map.elevation=up.elevation;
  map.people=[{id:"below",x:7.5,y:3.5}];
  close(walk(map,up.x,up.y,1,0,20).x,7.5);
  map.people[0].elevation=3;
  assert.ok(walk(map,up.x,up.y,1,0,20).x<6.8);
  map.people=[];
  assert.ok(walk(map,9.5,3.5,1,0,30).x<11);
  const down=walk(map,up.x,up.y,0,1,70);
  close(down.y,10.5);
  close(down.elevation,0);
});

test("only unchanged immutable commercial storeys are shared between ground floor revisions",()=>{
  const one=collisionMap(plan,content);
  const two=collisionMap(plan,content,[{x:20,y:12}]);
  assert.equal(one.upper,two.upper);
  assert.notEqual(one.boxes,two.boxes);
  assert.equal(one.boxes.length,0);
  const changed=collisionMap({...plan,site:{...site,upper:[{...upper,cells:[]}]}},content);
  assert.notEqual(one.upper,changed.upper);
  assert.ok(changed.upper[0].cells[3*width+7]&16);
});

test("floor visits and crew agree on bare ground, stairs, parking and moving the spaces",()=>{
  const layout={entrance:{x:1.5,y:1.5},collision:collisionMap(plan,content)};
  const free=new Uint8Array(width*height).fill(1);
  avoidGroundFixtures(free,width,plan);
  const crew=new CrewPaths();
  function assigned(x,y){
    const npc={stop:"clean",workSpot:{x:x+.5,y:y+.5,reach:.1}};
    const slot={id:"staff-"+x+"-"+y,roleId:"server",staffing:"npc",slotIndex:0,npc};
    crew.update("lunch",layout,[slot],[],1);
    return crew.at("lunch",slot.id,"clean");
  }
  for(const [x,y,expected] of [[5,7,false],[15,8,false],[23,8,true]]){
    assert.equal(Boolean(free[y*width+x]),expected);
    assert.equal(assigned(x,y),expected);
  }
  layout.collision=collisionMap({...plan,site:{...site,bays:[]}},content);
  assert.equal(assigned(15,8),true);
});


test("service masks survive fixture changes and invalidate on a new wall or open lot",()=>{
  const cells=Object.freeze([Object.freeze({x:0,y:0,walkable:1})]);
  const walls=Object.freeze([]);
  const input={width,height,cells,walls,objects:[]};
  const first=collisionMap(input,content);
  assert.ok(Object.isFrozen(first.cells));
  assert.equal(first.cells,collisionMap(input,content,[{x:0,y:0}]).cells);
  const enclosed=collisionMap({...input,walls:Object.freeze([Object.freeze({x:0,y:0,edge:"east"})])},content);
  assert.equal(enclosed.cells[0],2);
  assert.equal(first.cells[0],0);
  assert.equal(first.cells[1],16);
  const open=collisionMap({...input,site},content);
  assert.equal(open.cells[1],0);
  const draft={...input,cells:[{x:0,y:0,walkable:1}]};
  const before=collisionMap(draft,content);
  draft.cells[0].walkable=0;
  assert.equal(before.cells[0],0);
  assert.equal(collisionMap(draft,content).cells[0],16);
});
