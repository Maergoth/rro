// Local orders, both courses and a remake. Godot never opens a connection.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {restaurantMenu} from "../../dist/server/menu.js";
import {forecast} from "../../dist/server/menu-demand.js";
import {visualChallenge,judgeStep} from "../../dist/server/visual-tasks.js";
import {tableParty} from "../../dist/server/seat-service.js";

const dir=resolve("run/playtest/recipe-targets"),input=resolve(dir,"sample.json");
mkdirSync(dir,{recursive:true});
const db=createDatabase(":memory:",loadContent());
const menu=restaurantMenu(db,db.prepare("SELECT id FROM restaurants LIMIT 1").get().id);
db.close();
const preview=forecast(menu,{base:2500,cost:1200,localDemand:70,rating:3.8});
const task={id:"deliver",partyId:"party",ownerRoleId:"server",activityId:"server-delivery-seat-match",
  claimedByCharacterId:"me",state:"claimed",phaseCount:1,phaseIndex:0,phase:{actions:["deliver","rush"]},
  priority:50,label:"Deliver the order",challengeKind:"tray",rivalry:null,dueAt:118000,
  context:{menuId:"special",course:1,includeDrink:false,quantity:1,recook:true,orderedAt:30000,
    targetSeconds:menu.choices.find(d=>d.id==="special").targetSeconds}};
const challenge=visualChallenge({id:task.id,phase_index:0,owner_role_id:"server",activity_id:task.activityId},task.context);
function meal(owner,activity,course,tomato,phase=0) {
  return visualChallenge({id:activity,phase_index:phase,owner_role_id:owner,activity_id:activity},
    {menuId:"tasting",quantity:1,courses:2,course,tomato,includeDrink:false});
}
const starter=meal("cook","cook-heat-control",1,true),steak=meal("cook","cook-heat-control",2,false);
const plates=[meal("server",task.activityId,1,true),meal("server",task.activityId,2,false)];
const order=meal("server","server-seat-order",1,false);
assert.equal(starter.recipe.cut,"Grilled tomato");
assert.equal(starter.recipe.portion,undefined);
assert.ok(steak.recipe.portion);
assert.equal(steak.recipe.cut,"Steak");
assert.equal(order.recipe.options[order.target],"Onion steak duo");
assert.equal(order.recipe.side,"Seasonal vegetables");
const pairings=menu.sideChoices.map((side,i)=>visualChallenge(
  {id:"paired-"+i,phase_index:0,owner_role_id:"server",activity_id:task.activityId},
  {menuId:["house","house","special","tasting"][i],quantity:1,courses:1,course:1,tomato:false,
    includeDrink:false,orderSide:side.label}));
function chef(context,phase_index=0) {
  return visualChallenge({id:"plate",phase_index,owner_role_id:"chef",activity_id:"chef-plate-inspection"},
    {menuId:"tasting",quantity:1,course:1,tomato:false,includeDrink:false,...context});
}
const courses=[chef({tomato:true}),...["garden","cake","sundae"].map(extra=>chef({extra}))];
for(const dish of courses){
  assert.equal(dish.recipe.layout.finish,"");
  assert.equal(dish.recipe.side,"");
  assert.equal(dish.sequence[0],220*1024+650);
}
const plating=[chef({menuId:"special"},0),chef({menuId:"special"},1),
  chef({menuId:"special"},2),chef({menuId:"tasting",quantity:2},2)];
assert.equal(plating[2].parts[0].label,"Herb butter");
assert.equal(plating[3].parts[0].label,"Caramelized onion");
const loads=[{menuId:"special"},{menuId:"house",includeDrink:true,drinkId:"orange"},
  {menuId:"tasting",quantity:2,includeDrink:true,drinkId:"sunset",trayDirt:55},
  {menuId:"house",extra:"sundae",quantity:1,trayDirt:80}].map((data,i)=>
  visualChallenge({id:"tray-"+i,phase_index:0,owner_role_id:"server",activity_id:task.activityId},
    {quantity:1,course:1,tomato:false,includeDrink:false,...data}));
assert.deepEqual(loads[2].balance.weights,[5,4,1]);
const seats=tableParty(new Uint8Array(16),6,["fries","potatoes"],"fries").diners;
const serve=(glass=false)=>visualChallenge({id:"seats",phase_index:glass?0:1,owner_role_id:"server",activity_id:task.activityId},
  {menuId:"special",course:1,quantity:glass?1:2,includeDrink:!glass,drinkId:"lime",drinkOnly:glass,
    seatPlan:{seats:glass?seats.slice(0,2):seats,targets:glass?[2]:[2,4,4],sides:glass?[]:["Fries","Roasted potatoes"]}});
const dining=serve(),glass=serve(true);
assert.deepEqual(dining.parts.map(p=>p.side),["Fries","Roasted potatoes",undefined]);
const wrong=judgeStep(dining,[1,4,4],2400,0);
assert.deepEqual(wrong.servingCorrection,{seats:[2,4,4],seconds:3,loss:2});
assert.equal(judgeStep(glass,[2],1800,0).success,true);
writeFileSync(input,JSON.stringify({menu,preview,task:{...task,challenge},starter,steak,plates,order,pairings,courses,plating,loads,dining,glass,wrong}));
const game=spawnSync(process.env.GODOT||"godot",["--resolution","1600x900","--position","5000,5000","--disable-vsync",
  "--path","apps/client-godot","--log-file",resolve(dir,"godot.log"),"--script","../../tools/playtest/recipe-targets.gd",
  "--",input,dir],{windowsHide:true,timeout:25000,encoding:"utf8",
  env:{...process.env,APPDATA:dir,LOCALAPPDATA:dir,HOME:dir,XDG_DATA_HOME:dir,XDG_CACHE_HOME:dir,XDG_CONFIG_HOME:dir}});
const log=game.stdout+game.stderr;
console.log(log);
assert.equal(game.status,0,game.error?.message);
assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:/);
assert.match(log,/Verified meal targets/);
