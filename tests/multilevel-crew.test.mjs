import {test} from "node:test";
import assert from "node:assert/strict";
import {loadContent} from "../dist/server/content.js";
import {CrewPaths} from "../dist/server/crew-paths.js";
import {collisionMap} from "../dist/server/movement.js";
import {floorAccess} from "../dist/server/floor-visits.js";
import {near,workStop} from "../dist/server/floor-work.js";

const content=loadContent();
function plan(){
  const width=26,height=18;
  const layer=()=>({walls:[],objects:[],cells:Array.from({length:width*height},(_,n)=>({
    x:n%width,y:Math.floor(n/width),walkable:1,roomTag:"dining"
  }))});
  const layout={...layer(),width,height,walkToWork:true,entrance:{x:1.5,y:17.5,edge:"south"},
    site:{upper:[layer(),layer(),layer()],bays:[],stairs:[0,1,2].map(level=>({level,x:3+level*5,y:3}))}};
  for(const level of [0,1,2,3]){
    for(const [definitionId,y] of [["table-two",12],["range",3]]){
      const {width,height}=content.furnitureById.get(definitionId);
      layout.objects.push({id:definitionId+level,x:19,y,width,height,level,definitionId,rotation:0,state:"operational",wear:0});
    }
  }
  layout.interactionPoints=floorAccess(layout,content.furnitureById).interactionPoints;
  layout.collision=collisionMap(layout,content);
  return layout;
}

test("workers use the entire flight to serve vertically stacked tables and appliances",()=>{
  const layout=plan();
  for(const roleId of ["server","cook"]){
    const paths=new CrewPaths();
    const worker={id:"crew",staffing:"npc",roleId,slotIndex:0};
    let time=0,prior;
    for(const level of [0,3,0]){
      const table=roleId==="server";
      const id=(table?"table-two":"range")+level;
      worker.npc=table?{tableObjectId:id}:{applianceId:id};
      let inclined=0;
      for(let i=0;i<150;i++){
        const [p]=paths.update("dinner",layout,[worker],[],time+=334);
        const h=p.elevation??0;
        if(h%3 && prior?.elevation!==h)inclined++;
        if(prior){
          assert.ok(Math.abs((prior.elevation??0)-h)<=.501);
          assert.ok(Math.hypot(prior.x-p.x,prior.y-p.y)<=1.01);
        }
        prior=p;
        if(paths.at("dinner",worker.id,id))break;
      }
      assert.ok(paths.at("dinner",worker.id,id),id);
      assert.equal(prior.elevation??0,level*3);
      assert.equal(inclined,time===334?0:18);
      const stop=workStop(layout,content,table?"":"sear",table?{}:{burnerObjectId:id},0,table?id:undefined);
      const at=layout.interactionPoints[id][0];
      assert.ok(at);
      const pose={position_x:at.x,position_y:at.y,elevation:level*3};
      assert.equal(near(pose,stop,layout),true);
      assert.equal(near({...pose,elevation:level?0:3},stop,layout),false);
    }
  }
});

test("interrupted routes keep the intervening steps and a removed flight prevents further service",()=>{
  const layout=plan(),paths=new CrewPaths();
  const access=floorAccess(layout,content.furnitureById);
  const high=layout.interactionPoints["table-two3"][0];
  const route=access.route(layout.entrance,high);
  const pivot=route.find(p=>p.elevation===4.25);
  assert.ok(pivot);
  for(const goal of [high,layout.entrance]){
    const points=access.route(pivot,goal);
    let from=pivot;
    for(const point of points){
      assert.ok(Math.abs((point.elevation??0)-(from.elevation??0))<=.501);
      assert.ok(Math.hypot(point.x-from.x,point.y-from.y)<=1.01);
      from=point;
    }
  }
  const crew=[{id:"server",roleId:"server",slotIndex:0,staffing:"npc",npc:{tableObjectId:"table-two3"}}];
  paths.update("lunch",layout,crew,[],1);
  assert.ok(paths.at("lunch","server","table-two3"));
  layout.site={...layout.site,stairs:layout.site.stairs.slice(0,2)};
  layout.collision=collisionMap(layout,content);
  for(let n=1;n<25;n++)paths.update("lunch",layout,crew,[],n*400);
  assert.equal(paths.at("lunch","server","table-two3"),false);
  assert.equal(floorAccess(layout,content.furnitureById).route(layout.entrance,high),null);
});
