// Keep both the original pan command and --shared on the physical range.
import assert from "node:assert/strict";
import {runStove} from "./stove-fixture.mjs";

runStove(({command,partner,order,view,data})=>{
  assert.equal(data.away.kitchen.capacity,6);
  // Two pans are already hot. Two cooks alternate between the remaining
  // positions, using different portions of the two cuts in the drawer.
  for(const [position,send,menu,thicknessPct] of [
    [2,partner,"house",-6],[4,command,"special",6],
    [5,partner,"house",6],[6,partner,"special",-6],
  ]){
    const taskId=order(menu);
    const step={taskId,phase:0};
    send("task.claim",{taskId,visual:true});
    send("kitchen.start",{...step,applianceId:data.applianceId,position,thicknessPct,handCut:false});
    send("kitchen.leave",{...step,rotation:0});
  }
  data.waiting=order("special");
  assert.throws(()=>command("task.claim",{taskId:data.waiting,visual:true}),/burners/i);
  const {kitchen}=view();
  assert.equal(kitchen.available,0);
  assert.equal(new Set(kitchen.burners.map(b=>b.position)).size,6);
  assert.equal(new Set(kitchen.burners.map(b=>b.workerId)).size,2);
});
