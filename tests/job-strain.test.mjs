import test from "node:test";
import assert from "node:assert/strict";
import {toll,fatiguePenalty} from "../dist/server/vitals.js";

const stats=(values)=>Object.entries(values).map(([attributeId,value])=>({attributeId,value}));
const job=(kind,values={},gear={},surface)=>toll(kind,false,false,stats(values),gear,{surface});

test("coverage spends the same resources regardless of badge, with real tradeoffs for the next table",()=>{
  const bathroom=job("maintenance",{},{},"restroom");
  const trained=job("maintenance",{dexterity:7,stamina:8},{},"restroom");
  const apron=job("maintenance",{dexterity:7,stamina:8},{stamina:12,dexterity:12},"restroom");
  const host=job("seat"), runner=job("tray"), greeting=job("order");
  for (const key of ["physical","mental"]){
    assert.ok(bathroom[key]>trained[key] && trained[key]>apron[key]);
    assert.ok(bathroom[key]>job("maintenance",{},{},"restroom-supplies")[key]);
    assert.ok(host[key]<runner[key] && host[key]<greeting[key]);
  }
  assert.ok(job("order",{charisma:8}).mental<greeting.mental);
  assert.ok(job("sear",{intellect:8}).mental<job("sear").mental);
  assert.ok(job("prep",{dexterity:9}).physical<job("prep").physical);
  assert.ok(job("scrub",{stamina:9}).physical<job("scrub").physical);
  assert.ok(fatiguePenalty({physical:100,mental:0},greeting)>fatiguePenalty({physical:100,mental:0},runner));
  assert.ok(fatiguePenalty({physical:0,mental:100},runner)>fatiguePenalty({physical:0,mental:100},greeting));
  assert.equal(fatiguePenalty({physical:100,mental:100},bathroom),0);
});

test("a spill costs both resources and luck cushions the shock of a failed action",()=>{
  const normal=job("tray");
  const mishap=toll("tray",true,true,[],{},{});
  const lucky=toll("tray",true,true,stats({luck:10}),{},{});
  assert.ok(mishap.physical>normal.physical && mishap.mental>normal.mental);
  assert.ok(lucky.mental<mishap.mental && lucky.physical===mishap.physical);
});
