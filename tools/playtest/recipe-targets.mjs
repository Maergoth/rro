// Local orders, both courses and a remake. Godot never opens a connection.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {mkdirSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {restaurantMenu} from "../../dist/server/menu.js";
import {forecast} from "../../dist/server/menu-demand.js";
import {visualChallenge} from "../../dist/server/visual-tasks.js";

const dir=resolve("run/playtest/recipe-targets"),input=resolve(dir,"sample.json");
mkdirSync(dir,{recursive:true});
const db=createDatabase(":memory:",loadContent());
const menu=restaurantMenu(db,db.prepare("SELECT id FROM restaurants LIMIT 1").get().id);
db.close();
const preview=forecast(menu,{base:2500,cost:1200,localDemand:70,rating:3.8});
const task={id:"deliver",partyId:"party",ownerRoleId:"server",activityId:"server-delivery-seat-match",
  claimedByCharacterId:"me",state:"claimed",phaseCount:3,phaseIndex:2,phase:{actions:["deliver","rush"]},
  priority:50,label:"Deliver the order",challengeKind:"tray",rivalry:null,dueAt:118000,
  context:{menuId:"special",course:1,includeDrink:false,quantity:1,recook:true,orderedAt:30000,
    targetSeconds:menu.choices.find(d=>d.id==="special").targetSeconds}};
const challenge=visualChallenge({id:task.id,phase_index:2,owner_role_id:"server",activity_id:task.activityId},task.context);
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
assert.equal(order.recipe.side,"Caramelized onion");
writeFileSync(input,JSON.stringify({menu,preview,task:{...task,challenge},starter,steak,plates,order}));
const game=spawnSync(process.env.GODOT||"godot",["--resolution","1600x900","--position","5000,5000","--disable-vsync",
  "--path","apps/client-godot","--log-file",resolve(dir,"godot.log"),"--script","../../tools/playtest/recipe-targets.gd",
  "--",input,dir],{windowsHide:true,timeout:25000,encoding:"utf8",
  env:{...process.env,APPDATA:dir,LOCALAPPDATA:dir,HOME:dir,XDG_DATA_HOME:dir,XDG_CACHE_HOME:dir,XDG_CONFIG_HOME:dir}});
const log=game.stdout+game.stderr;
console.log(log);
assert.equal(game.status,0,game.error?.message);
assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:/);
assert.match(log,/Verified meal targets/);
