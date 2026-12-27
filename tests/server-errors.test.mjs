import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {on,once} from "node:events";
import WebSocket from "ws";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {attachRealtime} from "../dist/server/realtime.js";
import {ApiError} from "../dist/server/types.js";

const content=loadContent();
const hint="Walk to the table first.";
const privateText="private-message-with-a-token";

async function start(t){
  const db=createDatabase(":memory:",content);
  const live=new LiveService(db,content,1,1);
  const username="TestWorker",email="cook@example.invalid";
  const {account,sessionToken}=signup(db,content,{username,displayName:username,email,password:randomUUID()});
  const house=db.prepare("SELECT id,region_id FROM restaurants WHERE is_npc=1 AND build_width>0 ORDER BY id LIMIT 1").get();
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)")
    .run(randomUUID(),account.characterId,house.id,house.region_id,"server",Date.now());
  const shiftId=live.openShift(house.id,null).id;
  live.join(account,shiftId,{kind:"employee",roleId:"server"});
  const details=[privateText,sessionToken,username,email,account.characterId,shiftId].join(" ");
  const fault=()=>Object.assign(new Error("SQL failed "+details),{code:"ERR_SQLITE_ERROR",errcode:19,cause:{details}});
  const logs=[];
  t.mock.method(console,"error",(...args)=>logs.push(args.join(" ")));
  const server=createHttpServer(db,content,live,undefined,(_account,body)=>{
    if(body.kind==="validation")throw new ApiError(409,hint);
    if(body.kind==="unavailable")throw new ApiError(500,details);
    throw fault();
  });
  const realtime=attachRealtime(server,db,live);
  const sockets=[];
  t.after(async()=>{
    for(const socket of sockets)socket.close();
    await realtime.close();
    await new Promise(done=>server.close(done));
    live.stop();
    db.close();
  });
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  const host="127.0.0.1:"+server.address().port;
  const logsFor=operation=>{
    for(const line of logs){
      for(const secret of details.split(" "))assert.ok(!line.includes(secret),"private field in server diagnostics");
      assert.doesNotMatch(line,/SQL failed|Bearer|[\\/]Users[\\/]|file:\/\/|node_modules/);
    }
    return logs.map(line=>JSON.parse(line)).filter(row=>row.operation===operation);
  };
  const check=(error,operation)=>{
    assert.deepEqual(error,{status:500,message:"Something went wrong. Please try again.",requestId:error.requestId});
    assert.match(error.requestId,/^[a-f0-9-]{36}$/);
    const entry=logsFor(operation).find(log=>log.requestId===error.requestId);
    assert.ok(entry && entry.kind && entry.at,"client reference should match a diagnostic");
    return entry;
  };
  async function connect(){
    const ws=new WebSocket("ws://"+host+"/v1/realtime");
    sockets.push(ws);
    await once(ws,"open");
    const inbox=on(ws,"message",{signal:AbortSignal.timeout(6000)});
    const read=async expected=>{
      for(;;){
        const {value}=await inbox.next();
        const message=JSON.parse(value[0]);
        if(message.type==="snapshot" && expected!=="snapshot")continue;
        assert.equal(message.type,expected);
        return message;
      }
    };
    const send=(data,expected)=>{
      ws.send(typeof data==="string"?data:JSON.stringify(data));
      return read(expected);
    };
    await send({type:"auth",token:sessionToken},"ready");
    return {send,read,subscribe:(expected="snapshot")=>send({type:"subscribe",shiftId},expected)};
  }
  return {live,host,sessionToken,shiftId,connect,fault,logs,logsFor,check};
}

test("HTTP protects request data, preserves validation and links unexpected errors to stderr",async t=>{
  const {host,sessionToken,logs,check}=await start(t);
  async function post(kind){
    const response=await fetch("http://"+host+"/v1/rehearsal?token="+sessionToken,{
      method:"POST",headers:{authorization:"Bearer "+sessionToken},
      body:JSON.stringify({kind,password:privateText})
    });
    const {error}=await response.json();
    assert.equal(error.status,response.status);
    assert.equal(error.requestId,response.headers.get("x-rro-request-id"));
    return error;
  }
  const rule=await post("validation");
  assert.equal(rule.status,409);
  assert.equal(rule.message,hint);
  assert.equal(logs.length,0);
  const entry=check(await post("sql"),"http POST v1/rehearsal");
  assert.equal(entry.code,"SQLITE_19");
  assert.ok(entry.frames.some(frame=>/^http-server\.[jt]s:\d+:\d+$/.test(frame)));
  assert.equal(check(await post("unavailable"),"http POST v1/rehearsal").kind,"ApiError");
  assert.equal(logs.length,2);
});

test("WebSocket parsing, subscription, single commands and batches keep technical details private",async t=>{
  const {live,shiftId,connect,fault,logs,check}=await start(t);
  const socket=await connect();
  for(const raw of ['{"token":"'+privateText,'"'+privateText+'"',"null"])
    assert.deepEqual((await socket.send(raw,"error")).error,{status:400,message:"Invalid realtime message."});
  assert.equal(logs.length,0);
  t.mock.method(live,"snapshot").mock.mockImplementationOnce(()=>{throw fault()});
  check((await socket.subscribe("error")).error,"ws.subscribe");
  await socket.subscribe();
  const command=type=>({id:randomUUID(),shiftId,type,payload:{text:privateText}});
  t.mock.method(live,"handleCommand",(_account,input)=>{
    if(input.type==="task.release")throw new ApiError(409,hint);
    if(input.type==="task.claim")return {ok:true};
    throw fault();
  });
  check((await socket.send({type:"command",command:command("social.dm")},"error")).error,"live.command");
  const commands=[command(privateText),command("task.release"),command("task.claim")];
  const packet={type:"commands",commands,shiftId};
  const {replies}=await socket.send(packet,"commands.ack");
  assert.deepEqual(replies.map(r=>r.commandId),commands.map(c=>c.id));
  assert.equal(check(replies[0].error,"live.command").code,"SQLITE_19");
  assert.deepEqual(replies[1].error,{status:409,message:hint});
  assert.deepEqual(replies[2].result,{ok:true});
  t.mock.method(live,"resolveFrame",()=>{throw privateText});
  const failed=await socket.send(packet,"commands.ack");
  assert.deepEqual(failed.replies.map(r=>r.commandId),commands.map(c=>c.id));
  for(const reply of failed.replies)assert.equal(check(reply.error,"ws.frame").kind,"Unknown");
  assert.equal(logs.length,4);
});

test("one failed private snapshot does not interrupt another subscriber or display errors",async t=>{
  const {live,connect,shiftId,fault,logsFor}=await start(t);
  const first=await connect(),second=await connect();
  await first.subscribe();
  await second.subscribe();
  t.mock.method(live,"view").mock.mockImplementationOnce(()=>{throw fault()});
  live.emitSnapshot(shiftId);
  await second.read("snapshot");
  assert.equal(logsFor("ws.snapshot").length,1);
  t.mock.method(live,"snapshot").mock.mockImplementationOnce(()=>{throw fault()});
  live.emitSnapshot(shiftId);
  assert.equal(logsFor("live.snapshot").length,1);
  live.emitSnapshot(shiftId);
  await first.read("snapshot");
});

test("stalled sign-in records the specific timeout and permits a fresh socket",async t=>{
  const {host,connect,logsFor}=await start(t);
  const stalled=new WebSocket("ws://"+host+"/v1/realtime");
  const [code,reason]=await once(stalled,"close",{signal:AbortSignal.timeout(10000)});
  assert.equal(code,4401);
  assert.equal(reason.toString(),"Authentication timeout");
  const [timeout]=logsFor("ws.auth");
  assert.equal(timeout.event,"server.connection");
  assert.equal(timeout.kind,"auth_timeout");
  assert.equal(timeout.code,4401);
  assert.ok(timeout.elapsedMs>=4900);
  const retry=await connect();
  await retry.subscribe();
});

test("failed joins, subscriptions and clock-out log safe, bounded diagnostics",async t=>{
  const {host,connect,sessionToken,logsFor}=await start(t);
  const socket=await connect();
  for(let i=0;i<4;i++){
    const response=await socket.send({type:"subscribe",shiftId:privateText},"error");
    assert.equal(response.error.status,403);
  }
  assert.deepEqual(logsFor("ws.subscribe").map(row=>row.code),[403]);
  for(const action of ["join","leave"]){
    const res=await fetch("http://"+host+"/v1/shifts/"+privateText+"/"+action+"?token="+sessionToken,{
      method:"POST",headers:{authorization:"Bearer "+sessionToken},body:JSON.stringify({kind:"employee",roleId:"server"})
    });
    assert.ok(res.status>=400 && res.status<500);
    const [entry]=logsFor("http."+action);
    assert.equal(entry.code,res.status);
    assert.equal(entry.requestId,(await res.json()).error.requestId);
  }
  await socket.subscribe();
});
