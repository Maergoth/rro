import assert from "node:assert/strict";
import test from "node:test";
import {recording,replay} from "../tools/playtest/shift-replay.mjs";

test("recorded chef shift survives retries, errors and fresh identities",()=>{
  const trace=recording();
  const {frames}=replay(trace);
  assert.deepEqual(frames[0].status,[200,200,200,200]);
  assert.equal(frames[1].hash,frames[0].hash);
  assert.deepEqual(frames[2].status,[404,200]);
  assert.notEqual(frames[2].hash,frames[1].hash);
  assert.deepEqual(replay(trace),trace);
});
test("replay stops on the first input or state divergence and restores the clock and random source",()=>{
  const clock=Date.now,random=Math.random;
  const trace=recording();
  trace.frames[2].commands[1].payload.runs=[[0,1,1]];
  assert.throws(()=>replay(trace),/State diverged at frame 2/);
  const missing=recording();
  missing.frames[0].commands[0].payload.taskId="missing";
  assert.throws(()=>replay(missing),/Unexpected command status at frame 0/);
  assert.equal(Date.now,clock);
  assert.equal(Math.random,random);
});
