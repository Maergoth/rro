import test from "node:test";
import assert from "node:assert/strict";
import {mkdtempSync,writeFileSync,rmSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {report} from "../tools/three/hitch-report.mjs";

function tempLogs(t){
  const dir=mkdtempSync(join(tmpdir(),"rro-hitches-"));
  t.after(()=>rmSync(dir,{recursive:true,force:true}));
  return {client:join(dir,"client.jsonl"),server:join(dir,"server.jsonl")};
}
const rows=(...events)=>events.map(r=>JSON.stringify(r)+"\n").join("");

test("loop peaks use the window end, show nearby work and tolerate pre-instrumentation hosts",t=>{
  const paths=tempLogs(t);
  paths.capacity=paths.server+".capacity";
  const window=(at,loopMaxMs)=>({event:"server.capacity",at:new Date(at).toISOString(),loopMaxMs});
  writeFileSync(paths.capacity+".1",rows(window(900,700),window(1100,39.99),window(1200,40)));
  writeFileSync(paths.capacity,rows({...window(1300,49.23),loopP99Ms:18.3,tick:{maxMs:19},
    http:{samples:4,families:{"v1/world":{samples:4,maxMs:14}}},
    beforeLoopPeak:[{job:"capture",durationMs:12,endedBeforeObservationMs:3}]
  },window(1500,600))+"{");
  const text=report({...paths,since:1000,until:1300});
  assert.match(text,/2 of 3 windows reached 40 ms · 1 unreadable/);
  assert.match(text,/peak 49.23 · p99 18.3 · tick 19.0/);
  assert.match(text,/v1\/world × 4 \(max 14.0\)/);
  assert.match(text,/capture 12.0 \(3.0 ms before\)/);
  assert.doesNotMatch(text,/peak (600|700)/);
});

test("frame timings preserve neighboring samples and omit unrelated data",t=>{
  const paths=tempLogs(t);
  const frame={utc_ms:4200,frame:91,frame_ms:75,build:"38.1",previous_ms:[12,14],next_ms:[11,10],
    scene:{snapshot_sequence:13,before_draw_ms:9,draw_span_ms:50,after_draw_ms:16,pipeline_compilations:4,private:"secret"}};
  writeFileSync(paths.client,rows(frame,{...frame,focused:false},{utc_ms:4300,frame_ms:44}));
  const text=report(paths);
  assert.match(text,/before draw 0 · draw 1 · after draw 0 · frames with compilation 1/);
  assert.match(text,/Build 38.1 · frame 91 · before\/draw\/after 9.0\/50.0\/16.0 · compiled 4/);
  assert.match(text,/neighbors \[12.0, 14.0\] \[11.0, 10.0\] · snapshot 13/);
  assert.doesNotMatch(text,/secret/);
});

test("click times retain the actual worst breakdown across rotations and old hosts",t=>{
  const paths=tempLogs(t);
  const base={utc_ms:4200,total_ms:600,queue_ms:415,reply_ms:185,rejected:true,private:"do not print"};
  paths.actions=paths.client+".actions";
  writeFileSync(paths.actions+".1",rows(base,{...base,utc_ms:4100,total_ms:4000}));
  writeFileSync(paths.actions,rows({...base,rejected:false,utc_ms:4800,total_ms:1270,reply_ms:855,
    server_ms:155,transit_and_poll_ms:700,additional_replies:2}));
  const text=report({...paths,since:4200});
  assert.match(text,/2 recorded · 1 rejected · 1 above 1150 ms · 2 suppressed/);
  assert.match(text,/median 600.0 · p95 1270.0 · server timing on 1 replies/);
  assert.match(text,/total 1270.0 · client queue 415.0 · server 155.0 · transport and polling 700.0/);
  assert.doesNotMatch(text,/do not print/);
  assert.match(report({...paths,since:4200,until:4200}),/server — · transport and polling —/);
});

test("Street frames show streaming and traffic separately from the last chunk round trip",t=>{
  const paths=tempLogs(t);
  writeFileSync(paths.client,rows({utc_ms:9700,frame_ms:48,stages_ms:{walker_load:37,block_build:4},
    scene:{zone:"street",blocks:42,pending_blocks:3,cars:10,pedestrians:12,last_chunk_roundtrip_ms:61}}));
  const text=report(paths);
  assert.match(text,/street · 42 blocks \(3 pending\), 10 cars, 12 pedestrians/);
  assert.match(text,/walker_load 37\.0, block_build 4\.0 · last chunk round trip 61\.0/);
  assert.doesNotMatch(text,/guests|no update applied/);
});

test("Pair server snapshot time separately from concurrent work, including rotated files",t=>{
  const paths=tempLogs(t),old={startMs:1000,durationMs:40,lateMs:0,ms:{movement:30}};
  const frame={utc_ms:6200,frame_ms:100,focused:true,scene:{server_ms:1030},stages_ms:{snapshot_total:22}};
  writeFileSync(paths.server+".1",rows(old));
  writeFileSync(paths.server,rows({startMs:6080,durationMs:70,lateMs:180,ms:{npc:59},suppressed:2}));
  writeFileSync(paths.client+".1",rows({...frame,utc_ms:850,frame_ms:30},{...frame,calls:{snapshot_total:1}}));
  writeFileSync(paths.client,rows({...frame,utc_ms:8000,additional_frames:7},{...frame,focused:false})+'{"partial":');
  const text=report({...paths,since:950});
  assert.match(text,/2 focused frames, 1 unfocused, 2 server events/);
  assert.match(text,/overlapping recorded server work · 1/);
  assert.match(text,/source event .*01\.000Z .*concurrent server .*06\.080Z/);
  assert.match(text,/no update applied · concurrent server —/);
  assert.match(text,/frames 7 · server 2 · unreadable rows 1/);
  assert.match(text,/work 70\.0 · late 180\.0/);
});

test("Late scheduling alone is separate from concurrent server CPU work",t=>{
  const paths=tempLogs(t);
  writeFileSync(paths.client,rows({utc_ms:1000,frame_ms:90}));
  assert.match(report(paths),/No matching server samples/);
  writeFileSync(paths.server,rows({startMs:1001,durationMs:1,lateMs:150}));
  assert.match(report(paths),/overlapping recorded server work · 0/);
  assert.match(report({...paths,since:1200}),/No matching client samples/);
});

test("A bounded shift report includes nested client stages and command timing",t=>{
  const paths=tempLogs(t);
  writeFileSync(paths.client,rows({utc_ms:1250,frame_ms:254,
    stages_ms:{snapshot_total:249,floor_snapshot:247,sync_guests:245,spawn_guest:244,guest_dress:230}},
    {utc_ms:1251,frame_ms:500}));
  writeFileSync(paths.server,rows({startMs:980,durationMs:100,inputCount:3,maxInputMs:80,ms:{inputTask:70}},
    {startMs:1251,durationMs:500}));
  const text=report({...paths,since:1000,until:1250});
  assert.match(text,/1 focused frames, 0 unfocused, 1 server events/);
  assert.match(text,/spawn_guest 244\.0, guest_dress 230\.0/);
  assert.match(text,/inputTask 70\.0 · inputs 3 · longest 80\.0/);
});
