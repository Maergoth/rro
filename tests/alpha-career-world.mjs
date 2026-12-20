import assert from "node:assert/strict";
import {once} from "node:events";
import {spawn} from "node:child_process";
import {mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";

export async function world(t,reg,path=":memory:"){
  const db=createDatabase(path,reg),live=LiveService.career(db,reg);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  let token="",closed=false;
  async function close(){
    if(closed)return;
    closed=true;
    await new Promise(resolve=>server.close(resolve));
    live.stop();
    db.close();
  }
  t.after(close);
  async function api(route,body,status=200,session=token){
    const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/"+route,{
      method:body?"POST":"GET",headers:{Authorization:"Bearer "+session,"content-type":"application/json",connection:"close"},
      body:JSON.stringify(body),signal:AbortSignal.timeout(15000)
    });
    const response=await res.json();
    assert.equal(res.status,status,route+" "+JSON.stringify(response.error));
    if(response.sessionToken)token=response.sessionToken;
    return response;
  }
  return {api,close,db,live};
}

export async function headless(t,label,readings,marker){
  if(!process.env.RRO_CAREER_GODOT)return;
  await t.test(label,async sub=>{
    const folder=mkdtempSync(join(tmpdir(),"rro-career-client-"));
    sub.after(()=>rmSync(folder,{recursive:true,force:true,maxRetries:5}));
    const input=join(folder,"snapshots.json");
    writeFileSync(input,JSON.stringify(readings));
    const client=spawn(process.env.RRO_CAREER_GODOT,["--headless","--path","apps/client-godot",
      "--log-file",join(folder,"client.log"),"--script","../../tools/three/check-alpha-career.gd"],{
      windowsHide:true,timeout:40000,env:{...process.env,APPDATA:folder,LOCALAPPDATA:folder,HOME:folder,
        XDG_DATA_HOME:folder,XDG_CACHE_HOME:folder,XDG_CONFIG_HOME:folder,RRO_CAREER_CAPTURE:input,
        RRO_CAREER_URL:"http://127.0.0.1:1",RRO_CAREER_TOKEN:""}
    });
    let output="";
    for(const stream of [client.stdout,client.stderr])stream.on("data",chunk=>{output+=chunk;});
    const [code]=await once(client,"close");
    assert.equal(code,0,output);
    const diagnostics=output.split(/\r?\n/).filter(line=>/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)|Leaked instance|Resource still in use/.test(line));
    assert.deepEqual(diagnostics,[]);
    assert.ok(output.includes(marker),output);
  });
}
