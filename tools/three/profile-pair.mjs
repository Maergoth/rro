// Only used with the in-memory account from profile-flagship.mjs.
import {createServer} from "node:http";
import {once} from "node:events";
import {spawn} from "node:child_process";
import {copyFileSync,mkdirSync,mkdtempSync} from "node:fs";
import {resolve,join} from "node:path";
import {attachRealtime} from "../../dist/server/realtime.js";
import {serverTiming} from "../../dist/server/server-timing.js";

export async function profilePair(live,db,shift,token,clock,stats){
  const loading=process.argv.includes("--check-loading");
  if(loading && (!process.argv[3] || process.argv[3].startsWith("--")))throw Error("Provide an output snapshot for the loading check");
  const base=resolve("run/diagnostics");
  mkdirSync(base,{recursive:true});
  const folder=mkdtempSync(join(base,"paired-"));
  // Reuse only the disposable profile across warm runs. Keep per-run
  // logs distinct and never point the test at a player's user directory.
  const profile=process.argv.includes("--warm-cache")?join(base,"paired-render-cache"):folder;
  mkdirSync(profile,{recursive:true});
  const preferences=process.env.RRO_PROFILE_DISPLAY;
  if(preferences){
    const userDir=join(profile,"Godot","app_userdata","Rush & Revenue Online");
    mkdirSync(userDir,{recursive:true});
    copyFileSync(preferences,join(userDir,"display.cfg"));
  }
  const server=createServer();
  const channel=attachRealtime(server,db,live);
  const measures=[];
  console.log("Paired logs",folder);
  serverTiming.enable(join(folder,"server-hitches.jsonl"));
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const renderer=process.argv.includes("--gl")?["--rendering-method","gl_compatibility","--rendering-driver","opengl3"]:
    ["--rendering-method","forward_plus","--rendering-driver","vulkan"];
  const client=spawn(process.env.GODOT||"godot",["--path",process.env.RRO_PROFILE_PROJECT||"apps/client-godot","--resolution","1280x720",
    ...(process.argv.includes("--verbose")?["--verbose"]:[]),
    "--position","20000,20000",...renderer,...(preferences?[]:["--disable-vsync"]),
    "--audio-driver","Dummy","--log-file",join(folder,"client.log"),"--script",resolve(loading?"tools/three/check-room-loading.gd":"tools/three/profile-pair.gd"),
    ...(loading?["--",resolve(process.argv[3]),folder]:[])],
    {windowsHide:true,stdio:["ignore","inherit","inherit"],timeout:60000,env:{...process.env,APPDATA:profile,LOCALAPPDATA:profile,
      HOME:profile,XDG_DATA_HOME:profile,XDG_CONFIG_HOME:profile,XDG_CACHE_HOME:profile,
      RRO_PROFILE_URL:"http://127.0.0.1:"+server.address().port,RRO_PROFILE_SHIFT:shift,RRO_PROFILE_TOKEN:token}});
  let last=performance.now();
  const timer=setInterval(()=>{
    const start=performance.now(),delta=Math.round(start-last);
    last+=delta;
    clock.tick(delta);
    live.tick(Math.max(0,delta-1000));
    measures.push(performance.now()-start);
  },1000);
  try{
    const [code]=await once(client,"exit");
    if(code!==0)throw Error("Render probe failed, see "+folder);
    console.log("Paired tick including socket (ms)",stats(measures));
  }finally{
    clearInterval(timer);
    await channel.close();
    server.close();
    await serverTiming.drain();
  }
}
