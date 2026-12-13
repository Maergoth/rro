// Temporary, loopback-only world for one crew. No career saves or personal tokens.
import {spawn} from "node:child_process";
import {randomUUID} from "node:crypto";
import {once} from "node:events";
import {mkdirSync,writeFileSync,readFileSync} from "node:fs";
import {createDatabase} from "../../dist/server/database.js";
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createHttpServer} from "../../dist/server/http-server.js";
import {LiveService} from "../../dist/server/live-service.js";
import {Rehearsal} from "../../dist/server/rehearsal.js";
import {attachRealtime} from "../../dist/server/realtime.js";

const flags=process.argv.slice(2),test=flags.includes("--test"),join=flags.includes("--join"),render=flags.includes("--render");
const locator="run/alpha-port.txt";
mkdirSync("run/models",{recursive:true});
let db,live,server,ws,port,sessionToken;
let peerToken;
const id=randomUUID().slice(0,6);
const profile={username:"crew_"+id,email:id+"@example.invalid",displayName:join?"Guest "+id.slice(0,3):"River",password:randomUUID()};
if(join){
  port=Number(readFileSync(locator,"utf8"));
  if(!Number.isInteger(port)||port<1024||port>65535)throw Error("Start Play alpha first.");
  const post=async(path,body)=>{
    const r=await fetch("http://127.0.0.1:"+port+"/v1/"+path,{method:"POST",redirect:"error",
      headers:{"content-type":"application/json",...(sessionToken?{authorization:"Bearer "+sessionToken}:{})},body:JSON.stringify(body)});
    if(!r.ok)throw Error("Open Play alpha and wait for the crew lobby.");
    return r.json();
  };
  sessionToken=(await post("auth/signup",profile)).sessionToken;
  await post("rehearsal",{action:"state"});
}else{
  const reg=loadContent();
  db=createDatabase(":memory:",reg);
  const captain=signup(db,reg,profile);
  sessionToken=captain.sessionToken;
  live=new LiveService(db,reg,10,5,true);
  const session=new Rehearsal(db,reg,live,captain.account.characterId);
  session.command(captain.account,{});
  if(test&&flags.includes("--full")){
    const peer=signup(db,reg,{username:"visiting",displayName:"June",password:randomUUID(),email:"june@example.invalid"});
    peerToken=peer.sessionToken;
    session.command(peer.account,{action:"role",role:"guest"});
  }
  server=createHttpServer(db,reg,live,undefined,(a,b)=>session.command(a,b));
  ws=attachRealtime(server,db,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  port=server.address().port;
  if(!test)writeFileSync(locator,String(port));
  live.start(false);
}
try{
  const run=(token,peer=false)=>spawn(process.env.GODOT||"godot",["--path","apps/client-godot",
    ...(test&&!render?["--headless"]:["--resolution",render?"1600x900":"1440x810"]),"--script","../../tools/three/alpha.gd",
    "--","http://127.0.0.1:"+port,...flags,...(peer?["--peer"]:[])],{windowsHide:test,stdio:"inherit",
    env:{...process.env,RRO_DEMO_TOKEN:token},...(test?{timeout:peerToken?235000:85000}:{})});
  const children=[run(sessionToken)];
  if(peerToken)children.push(run(peerToken,true));
  const results=await Promise.all(children.map(p=>once(p,"exit")));
  process.exitCode=results.every(([code])=>code===0)?0:1;
} finally {
  if(server){
    live.stop();await ws.close();server.close();db.close();
    if(!test&&Number(readFileSync(locator,"utf8"))===port)writeFileSync(locator,"");
  }
}
