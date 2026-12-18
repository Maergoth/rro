import assert from "node:assert/strict";
import test from "node:test";
import {mkdtemp,readFile,readdir,rm,stat,writeFile} from "node:fs/promises";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {ServerTiming} from "../dist/server/server-timing.js";

test("a slow tick logs exclusive stage times and counts without players, orders or packet contents",async t=>{
  const dir=await mkdtemp(join(tmpdir(),"rro-timing-"));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const logger=new ServerTiming(),path=join(dir,"hitches.jsonl");
  logger.enable(path);
  let now=100;
  t.mock.method(performance,"now",()=>now);
  const secret="private guest order";
  const tick=()=>{
    now+=3;
    logger.measure("npc",()=>{now+=26});
    logger.stage("broadcast");
    now+=2;
    logger.measure("snapshot",()=>{
      now+=8;
      logger.snapshot({parties:[{size:2,name:secret},{size:4}],presences:[{kind:"employee"},{kind:"guest"}],
        dutySlots:[{staffing:"npc"},{staffing:"human"}],tasks:[{description:secret}]});
    });
    return logger.encode({secret});
  };
  logger.measure("tick",()=>{now+=2});
  assert.deepEqual(await readdir(dir),[]);
  assert.equal(logger.measure("tick",tick),JSON.stringify({secret}));
  for(let n=0;n<3;n++)logger.measure("tick",tick);
  await logger.drain();
  now+=5000;
  logger.measure("tick",()=>{now++},120);
  await logger.drain();
  const text=await readFile(path,"utf8");
  assert.ok(!text.includes(secret));
  const entries=text.trim().split("\n").map(line=>JSON.parse(line));
  assert.equal(entries.length,2);
  const [first,late]=entries;
  assert.equal(Date.parse(first.at),first.startMs);
  assert.equal(first.durationMs,39);
  assert.deepEqual(first.ms,{tick:3,npc:26,broadcast:2,snapshot:8,packetJson:0});
  assert.deepEqual([first.snapshots,first.maxGuests,first.maxWorkers,first.maxTasks,first.maxPacketChars],
    [1,6,2,1,JSON.stringify({secret}).length]);
  assert.equal(late.lateMs,120);
  assert.equal(late.suppressed,3);
});

test("input timings group commands without exposing their names and restore the stage on errors",async t=>{
  const logger=new ServerTiming();
  const dir=await mkdtemp(join(tmpdir(),"rro-input-timing-"));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const path=join(dir,"hitches.jsonl");
  logger.enable(path);
  let now=100;
  t.mock.method(performance,"now",()=>now);
  const secret="untrusted command";
  logger.measure("tick",()=>{
    logger.stage("inputs");
    now+=2;
    assert.equal(logger.input("move",()=>{now+=3;return 7}),7);
    logger.input("task.action",()=>{
      now+=40;
      logger.measure("send",()=>{now+=4});
    });
    logger.input("guest.course",()=>{now+=7;});
    assert.throws(()=>logger.input(secret,()=>{now+=5;throw Error(secret)}));
    now+=2;
  });
  await logger.drain();
  const text=await readFile(path,"utf8");
  assert.ok(!text.includes(secret));
  const row=JSON.parse(text);
  assert.equal(row.durationMs,63);
  assert.deepEqual(row.ms,{tick:0,inputs:4,inputMove:3,inputTask:40,send:4,inputDining:7,inputOther:5});
  assert.equal(row.inputCount,4);
  assert.equal(row.maxInputMs,44);
});

test("hitch logs rotate once and disk failures leave the original operation intact",async t=>{
  const dir=await mkdtemp(join(tmpdir(),"rro-timing-"));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const path=join(dir,"hitches.jsonl");
  await writeFile(path,Buffer.alloc(1024*1024));
  await writeFile(path+".1","older");
  const logger=new ServerTiming();
  logger.enable(path);
  logger.measure("tick",()=>true,88);
  await logger.drain();
  assert.equal((await stat(path+".1")).size,1024*1024);
  assert.equal((await readdir(dir)).length,2);
  const blocked=new ServerTiming(),error=new Error("not for diagnostics");
  blocked.enable(dir);
  assert.throws(()=>blocked.measure("tick",()=>{throw error},88),e=>e===error);
  await blocked.drain();
});
