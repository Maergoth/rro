// Build the server and stage Godot first. No live account or server needed.
import {spawnSync} from "node:child_process";
import {existsSync,mkdirSync,writeFileSync} from "node:fs";
import {resolve,join} from "node:path";
import {mock} from "node:test";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {LiveService} from "../../dist/server/live-service.js";

const label=process.argv[2]??"sample";
if(!/^[a-z0-9_-]+$/i.test(label))throw new Error("Use a short alphanumeric run name.");
const root=resolve("run/models/profile-lamps"),folder=join(root,label),file=join(root,"scene.json");
mkdirSync(folder,{recursive:true});
if(!existsSync(file)){
  mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const reg=loadContent(),db=createDatabase(":memory:",reg),live=new LiveService(db,reg,1,1,false,true,true);
  const data=live.snapshot(live.openShift("rr-bellwether",null).id);
  for(const [x,y] of [[4,1],[9,5],[1,9],[9,9]])data.layout.objects.push({id:"lamp-"+x+"-"+y,definitionId:"pendant-light",x,y,rotation:0});
  writeFileSync(file,JSON.stringify(data));
  live.stop();db.close();
  mock.timers.reset();
}
const cache=join(root,"sandbox");
mkdirSync(cache,{recursive:true});
const game=spawnSync(process.env.GODOT||"godot",["--resolution","1600x900","--position","5000,5000","--disable-vsync",
  "--path","apps/client-godot","--log-file",join(folder,"report.log"),"--audio-driver","Dummy",
  "--script","../../tools/three/profile-lamps.gd","--",file,folder],{windowsHide:true,timeout:60000,stdio:"inherit",
  env:{...process.env,APPDATA:cache,LOCALAPPDATA:cache,HOME:cache,XDG_DATA_HOME:cache,XDG_CACHE_HOME:cache,XDG_CONFIG_HOME:cache}});
if(game.error)throw game.error;
process.exitCode=game.status??1;
