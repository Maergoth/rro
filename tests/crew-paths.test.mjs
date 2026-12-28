import assert from "node:assert/strict";
import test from "node:test";
import {CrewPaths} from "../dist/server/crew-paths.js";
import {walk} from "../dist/server/movement.js";

const makeSlot=(id="s")=>({id,roleId:"server",staffing:"npc",slotIndex:0,npc:{name:"Rae"}});
const shift="lunch";
const site=(x,y)=>[x-.2,y-.2,x+1.2,y+1.2];
function house(){
  const width=9,height=6;
  const cells=Array(width*height).fill(0);
  // North and south parts of this wall are stored on different faces.
  for(const row of [0,1,2,3,5])cells[row*width+(row%2?4:3)]=row%2?8:2;
  cells[2*width+2]=16;
  return {entrance:{x:.5,y:5.5},collision:{cells,width,height,speed:2,boxes:[site(0,0),site(7,0),site(1,2)]},
    objects:[{id:"bar",definitionId:"service-station",x:0,y:0},{id:"meal",definitionId:"table-two",x:7,y:0}]};
}
test("resizing a room preserves both aisle positions and the exterior service pad",()=>{
  const paths=new CrewPaths(),crew=[makeSlot("wipe"),makeSlot("trash")];
  crew[0].npc={stop:"wipe",workSpot:{x:6.5,y:3.5,reach:.1}};
  crew[1].npc={returnTo:"trash-exit"};
  const layout=width=>({entrance:{x:.5,y:.5},collision:{width,height:6,cells:Array(width*6).fill(0),speed:2,boxes:[]},
    dumpster:{door:{x:.5,y:2.5},target:{dx:-1,dy:0}}});
  const initial=paths.update(shift,layout(9),crew,[],20);
  assert.equal(initial[0].y,3.5);
  assert.ok(initial[1].x<0);
  for(const width of [15,8,9])assert.deepEqual(paths.update(shift,layout(width),crew,[],20),initial);
});

test("new staff can reach centres on fractional edges, occupied alternatives and the outside service pad",()=>{
  const layout={entrance:{x:.5,y:.5},collision:{width:9,height:5,speed:2,cells:Array(45).fill(0),
    boxes:[[1.5,1.5,4.5,3.5],[-1,-1,.5,5.5],[7.4,2.5,12,4.5]]}};
  for(const [x,y,ok] of [[1.5,2.5,true],[4.5,2.5,true],[2.5,1.5,true],[2.5,3.5,true],
    [2.5,2.5,false],[7.5,3.5,false],[8.5,4.5,true],[.5,4.5,true]]){
    const slot=makeSlot(),paths=new CrewPaths();
    slot.npc={stop:"wipe",workSpot:{x,y,reach:.1}};
    paths.update(shift,layout,[slot],[],1);
    assert.equal(paths.at(shift,slot.id,"wipe"),ok,x+","+y);
  }
  const crew=[makeSlot("a"),makeSlot("b")],paths=new CrewPaths();
  for(const slot of crew)slot.npc={stop:"wipe",workSpot:{x:5.5,y:2.5,reach:1.5}};
  const placed=paths.update(shift,layout,crew,[{x:5.5,y:2.5}],10);
  assert.deepEqual(placed.map(p=>[p.x,p.y]),[[4.5,1.5],[6.5,1.5]]);
  const runner=makeSlot("runner");
  runner.npc={returnTo:"trash-exit"};
  layout.dumpster={door:{x:.5,y:2.5},target:{dx:-1,dy:0}};
  const [p]=paths.update(shift,layout,[runner],[],20);
  assert.deepEqual([p.x,p.y],[-1.5,2.5]);
  assert.ok(paths.at(shift,runner.id,"trash-exit"));
});

function validMove(map,a,b){
  const dx=b.x-a.x,dy=b.y-a.y;
  assert.ok(Math.abs(dx)+Math.abs(dy)<=1);
  const end=walk(map,a.x,a.y,dx,dy,30);
  assert.ok(Math.hypot(end.x-b.x,end.y-b.y)<.0001);
}
test("a runner walks around furniture, through the door and back without accelerating on spectator polling",()=>{
  const paths=new CrewPaths(),layout=house(),slot=makeSlot();
  const tick=ms=>paths.update(shift,layout,[slot],[],ms)[0];
  let prior=tick(0);
  assert.ok(prior.x<3);
  slot.npc.activityId="server-delivery-seat-match";
  slot.npc.tableObjectId="meal";
  let crossed=0;
  for(let i=1;i<=36;i++){
    if(i===19)slot.npc.activityId="server-beverage-discovery";
    const point=tick(500*i);
    validMove(layout.collision,prior,point);
    if((prior.x<4)!==(point.x<4)){
      assert.equal(point.y,4.5);
      crossed++;
    }
    for(const ms of [0,1,120,399,499])assert.deepEqual(tick(500*i+ms),point);
    if(i===18)assert.ok(point.x>=6 && point.y<2);
    prior=point;
  }
  assert.equal(crossed,2);
  assert.ok(prior.x<2 && prior.y<2);
});
test("a bartender can leave their well to greet a waiting counter guest, then return to mix",()=>{
  const paths=new CrewPaths(),slot={...makeSlot("bar"),roleId:"bartender"},layout=house();
  layout.objects[0].definitionId="bar-well";
  layout.objects[1].definitionId="bar-pair";
  layout.interactionPoints={bar:[{x:1.5,y:.5}],meal:[{x:6.5,y:.5}]};
  const step=ms=>paths.update(shift,layout,[slot],[],ms);
  step(0);
  assert.ok(paths.at(shift,slot.id,"bar"));
  slot.npc.tableObjectId="meal";
  slot.npc.visitApproach=layout.interactionPoints.meal[0];
  for(let i=1;i<=20;i++)step(i*500);
  assert.ok(paths.at(shift,slot.id,"meal"));
  delete slot.npc.tableObjectId;
  delete slot.npc.visitApproach;
  for(let i=21;i<=40;i++)step(i*500);
  assert.ok(paths.at(shift,slot.id,"bar"));
});
test("bartenders face the well and runners collect from the opposite rail only",()=>{
  const paths=new CrewPaths(),bartender={...makeSlot("bar"),roleId:"bartender"},runner=makeSlot("runner");
  const layout={entrance:{x:.5,y:.5},collision:{width:7,height:7,cells:Array(49).fill(0),speed:2,boxes:[site(3,3)]},
    objects:[{id:"well",definitionId:"bar-well",x:3,y:3,rotation:0}],
    interactionPoints:{well:[{x:3.5,y:2.5}],"well:pickup":[{x:3.5,y:4.5}]}};
  const step=ms=>paths.update(shift,layout,[bartender,runner],[],ms);
  runner.npc.returnTo="well:pickup";
  assert.deepEqual(step(0),[{id:"bar",x:3.5,y:2.5},{id:"runner",x:3.5,y:4.5}]);
  assert.ok(paths.at(shift,"bar","well") && paths.at(shift,"runner","well:pickup"));
  assert.ok(!paths.at(shift,"runner","well"));
  delete runner.npc.returnTo;
  runner.npc.pickup="well:pickup";
  bartender.npc.stop="well";
  step(500);
  assert.ok(paths.at(shift,"bar","well") && paths.at(shift,"runner","well:pickup"));
  layout.interactionPoints["well:pickup"]=[];
  step(1000);
  assert.ok(!paths.at(shift,"runner","well:pickup"));
});
test("the active duty slots have distinct positions, yield to an approaching player, and hand off immediately",()=>{
  const paths=new CrewPaths(),layout=house(),slots=[makeSlot(),makeSlot("s2")];
  const current=paths.update(shift,layout,slots,[],0);
  assert.equal(current.length,2);
  assert.notDeepEqual([current[0].x,current[0].y],[current[1].x,current[1].y]);
  const player={x:current[0].x,y:current[0].y};
  const newer=paths.update(shift,layout,slots,[player],500);
  assert.ok(newer.every(p=>Math.hypot(p.x-player.x,p.y-player.y)>=1));
  for(const [i,p] of newer.entries())validMove(layout.collision,current[i],p);
  assert.deepEqual(paths.get(shift),newer);
  slots[0].staffing="player";
  assert.deepEqual(paths.update(shift,layout,slots,[player],500),[newer[1]]);
  paths.clear(shift);
  assert.deepEqual(paths.get(shift),[]);
});
test("a fresh replacement avoids the player and can never materialize behind a sealed wall",()=>{
  const paths=new CrewPaths(),layout=house(),slot=makeSlot();
  slot.npc.tableObjectId="meal";
  layout.collision.cells[4*9+4]=8;
  const [p]=paths.update(shift,layout,[slot],[{position_x:3.5,position_y:.5}],0);
  assert.ok(p.x<4 && Math.hypot(p.x-3.5,p.y-.5)>=1);
  layout.collision.cells.fill(16);
  assert.deepEqual(paths.update(shift,layout,[slot],[],500),[]);
  assert.deepEqual(paths.update(shift,{},[slot],[],1000),[]);
});

test("an approaching person gets room before contact unless a wall already separates the two",()=>{
  const paths=new CrewPaths(),layout=house(),slot=makeSlot();
  layout.objects[0].x=2;
  layout.objects[0].rotation=90;
  layout.collision.boxes[0]=site(2,0);
  const [initial]=paths.update(shift,layout,[slot],[],0);
  assert.deepEqual([initial.x,initial.y],[1.5,.5]);
  layout.collision.cells[0]=2;
  const person={x:.5,y:.5};
  assert.deepEqual(paths.update(shift,layout,[slot],[person],500),[initial]);
  assert.deepEqual(paths.update(shift,layout,[slot],[person],1000),[initial]);
  layout.collision.cells[0]=0;
  paths.update(shift,layout,[slot],[person],1500);
  const [after]=paths.update(shift,layout,[slot],[person],2000);
  validMove(layout.collision,initial,after);
  assert.ok(Math.hypot(after.x-person.x,after.y-person.y)>1);
});

test("the host stands behind the desk sign in all rotations while greeting arrivals",()=>{
  for(const [rotation,dx,dy] of [[0,0,1],[90,-1,0],[180,0,-1],[270,1,0]]){
    const paths=new CrewPaths(),w=dy?2:1,h=dx?2:1;
    const stand={id:"desk",definitionId:"host-stand",x:3,y:3,rotation};
    const layout={objects:[stand],collision:{width:9,height:9,cells:Array(81).fill(0),speed:2,
      boxes:[[2.8,2.8,3+w+.2,3+h+.2]]}};
    const host={...makeSlot(),roleId:"host-busser"};
    const [idle]=paths.update(shift,layout,[host],[],0);
    const side=p=>(p.x-3-w/2)*dx+(p.y-3-h/2)*dy;
    assert.equal(side(idle),1);
    host.npc.activityId="host-busser-arrival-dialogue";
    const [working]=paths.update(shift,layout,[host],[idle],1000);
    assert.equal(side(working),1);
    assert.notDeepEqual(idle,working);
    assert.ok(paths.at(shift,host.id,"host-stand"));
  }
});

test("a server approaches the centre of a long booth despite extra rail clearance",()=>{
  for(const rotation of [0,90,180,270]){
    const paths=new CrewPaths(),slot=makeSlot();
    slot.npc.tableObjectId="bench";
    const box=rotation%180?[2.54,2.8,5.46,8.2,.2]:[2.8,2.54,8.2,5.46,.2];
    const layout={objects:[{id:"bench",definitionId:"banquette",x:3,y:3,rotation}],
      collision:{width:11,height:11,speed:2,cells:Array(121).fill(0),boxes:[box]}};
    const [point]=paths.update(shift,layout,[slot],[],0);
    assert.equal(rotation%180?point.y:point.x,5.5);
    assert.ok(paths.at(shift,slot.id,"bench"));
  }
});

test("the host moves to the inside of a recessed stand and leaves the aisle position open",()=>{
  const paths=new CrewPaths();
  const layout={objects:[{id:"desk",definitionId:"host-stand",x:0,y:2,rotation:0}],
    entrance:{x:2.5,y:.5},collision:{width:8,height:8,speed:2,cells:Array(64).fill(0),
      boxes:[[-.2,1.8,2.2,3.2],[-.2,3.8,2.2,5.2]]}};
  const host={...makeSlot(),roleId:"host-busser"};
  const [outer]=paths.update(shift,layout,[host],[{x:.5,y:3.5}],0);
  assert.deepEqual([outer.x,outer.y],[2.5,3.5]);
  const [door]=paths.update(shift,layout,[host],[],500);
  assert.deepEqual([door.x,door.y],[1.5,3.5]);
  const [inside]=paths.update(shift,layout,[host],[],1000);
  assert.deepEqual([inside.x,inside.y],[.5,3.5]);
});

test("an escort can only arrive at its reserved table, even if the table disappears or the aisle closes",()=>{
  const paths=new CrewPaths(),layout=house(),host={...makeSlot(),roleId:"host-busser"};
  layout.objects[0].definitionId="host-stand";
  const [desk,table]=layout.objects;
  host.npc={activityId:"host-busser-arrival-dialogue",tableObjectId:table.id};
  const step=t=>paths.update(shift,layout,[host],[],t*500)[0];
  step(0);
  assert.ok(paths.at(shift,host.id,"host-stand"));
  host.npc.leadingPartyId="guests";
  layout.objects=[desk];
  for(let i=1;i<=10;i++){
    step(i);
    assert.equal(paths.at(shift,host.id,table.id),false);
  }
  layout.objects.push(table);
  layout.collision.cells[4*9+4]=8;
  for(let i=11;i<=20;i++){
    assert.ok(step(i).x<4);
    assert.equal(paths.at(shift,host.id,table.id),false);
  }
  layout.collision.cells[4*9+4]=0;
  for(let i=21;i<=36;i++)step(i);
  assert.ok(paths.at(shift,host.id,table.id));
});

test("the chef and runner work opposite sides of the pass, even when the chef is cleaning",()=>{
  const layout={objects:[{id:"rail",definitionId:"pass",x:2,y:2,rotation:0}],
    collision:{width:7,height:6,cells:Array(42).fill(0),speed:2,boxes:[[1.8,1.8,5.2,3.2]]}};
  const paths=new CrewPaths(),chef={...makeSlot("chef"),roleId:"chef"},runner=makeSlot("runner");
  runner.npc.pickup="pass";
  const [cook,server]=paths.update(shift,layout,[runner,chef],[],0).reverse();
  assert.equal(cook.y,3.5);
  assert.equal(server.y,1.5);
  chef.npc={stop:"wipe",workSpot:{x:3.5,y:2.5,reach:2}};
  assert.deepEqual(paths.update(shift,layout,[chef],[],500),[cook]);
  assert.ok(paths.at(shift,chef.id,"wipe"));
});

test("a cached station approach stops working through a partition and returns with the opening",()=>{
  const paths=new CrewPaths(),slot=makeSlot(),cells=Array(25).fill(16);
  cells[6]=cells[11]=cells[16]=0;
  const edge={x:1,y:2,edge:"east",openingType:"arch"};
  const layout={walls:[edge],entrance:{x:1.5,y:1.5},collision:{width:5,height:5,cells,speed:2,boxes:[]}};
  slot.npc={stop:"wipe",workSpot:{x:2.5,y:2.5,reach:1.1}};
  const step=now=>paths.update(shift,layout,[slot],[],now);
  step(0);
  assert.ok(paths.at(shift,slot.id,"wipe"));
  edge.openingType="solid";
  step(500);
  step(1000);
  assert.ok(!paths.at(shift,slot.id,"wipe"));
  edge.openingType="arch";
  step(1500);
  step(2000);
  assert.ok(paths.at(shift,slot.id,"wipe"));
});

test("an idle cook yields a single-file aisle to a working chef without walking through anyone",()=>{
  const paths=new CrewPaths(),cells=Array(21).fill(16);
  cells.fill(0,7,14);
  cells[3]=0; // A single step aside beside the range.
  const layout={entrance:{x:.5,y:1.5},collision:{width:7,height:3,cells,speed:2,boxes:[site(3,2)]},
    objects:[{id:"stove",definitionId:"range",x:3,y:2,rotation:180}]};
  const cook={...makeSlot("cook"),roleId:"cook"},chef={...makeSlot("chef"),roleId:"chef"};
  const work=x=>({stop:"plate",workSpot:{x,y:1.5,reach:.5}});
  cook.npc={activityId:"kitchen.side-heat",applianceId:"stove"};
  chef.npc=work(.5);
  const step=t=>paths.update(shift,layout,[cook,chef],[],t*500,{mode:"open"});
  let prior=step(0);
  assert.equal(prior[0].x,3.5);
  chef.npc=work(6.5);
  let yielded=false;
  for(let t=1;t<=15;t++){
    if(t===5) cook.npc={};
    const next=step(t);
    for(let i=0;i<2;i++)validMove(layout.collision,prior[i],next[i]);
    assert.notDeepEqual([next[0].x,next[0].y],[next[1].x,next[1].y]);
    if(t<5){
      assert.equal(next[0].y,1.5);
      assert.ok(next[1].x<3.5 && !paths.at(shift,"chef","plate"));
    }
    if(next[0].y===.5)yielded=true;
    prior=next;
  }
  assert.ok(yielded && paths.at(shift,"chef","plate"));
  assert.ok(paths.at(shift,"cook","range"));
});
