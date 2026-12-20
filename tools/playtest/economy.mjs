// Refresh the self-contained planning page from the built game. No account or save.
import {readFileSync,writeFileSync} from "node:fs";
import {strict as assert} from "node:assert";
import {runInNewContext} from "node:vm";
import {loadContent} from "../../dist/server/content.js";
import {previewNewCars,CHARACTER_CREATION_CENTS} from "../../dist/server/starting-car.js";
import {styleCatalog} from "../../dist/server/style-shop.js";
import {ROLE_SLOT_COUNTS} from "../../dist/server/crew.js";
import {checkPremium} from "../../dist/server/regional-time.js";
import {gratuity} from "../../dist/server/server-tips.js";
import {DEFAULT_RATES,MIN_RATE_CENTS,MAX_RATE_CENTS,hourlyPay} from "../../dist/server/payroll.js";
import {operatingResult,ingredientCost,STAFF_SHARE,STAFF_HOUR_CENTS,LIVE_HOUR_CENTS,STAFF_QUALITY} from "../../dist/server/settlement.js";

const registry=loadContent();
const {startingCashCents}=registry;
// Keep a stable six-offer lot, including models a smaller wallet cannot afford.
const cars=previewNewCars(registry,startingCashCents,"economy");
const gear=styleCatalog.filter(i=>i.id==="top-2"||i.id==="legs-1"||i.id==="shoes-1");
const defs={STAFF_QUALITY,STAFF_SHARE,STAFF_HOUR_CENTS,LIVE_HOUR_CENTS,
  DEFAULT_RATES,ROLE_SLOT_COUNTS,MIN_RATE_CENTS,MAX_RATE_CENTS,CHARACTER_CREATION_CENTS,startingCashCents,cars,gear};
const code="const "+Object.entries(defs).map(([k,v])=>k+"="+JSON.stringify(v)).join(",\n")+";\n"+
  [hourlyPay,ingredientCost,operatingResult,checkPremium,gratuity].map(f=>f.toString().replaceAll("\r\n","\n")).join("\n");
const path="docs/economy.html";
const source=readFileSync(path,"utf8").replaceAll("\r\n","\n");
const output=source.replace(/<script id="rules">[^]*?<\/script>/,()=>'<script id="rules">\n'+code+'\n</script>');
assert.ok(output.includes(code));
if(process.argv.includes("--check"))assert.equal(output===source,true,"Rebuild the server then run node tools/playtest/economy.mjs");
else writeFileSync(path,output);
const script=output.split('<script id="forecast">')[1].split("</script>")[0];
const {calc,plans}=runInNewContext(code+"\n"+script+"\n({calc:forecast,plans})");
const group={...plans["Five friends"],minutes:60,monthly:500,visits:12,rating:4,car:0,loan:0,
  cash:startingCashCents,role:"server",kit:false,additional:false};
const capacity=Object.entries(ROLE_SLOT_COUNTS).reduce((sum,[role,n])=>sum+DEFAULT_RATES[role]*n,0);
let cases=0;
for(const players of [{server:1},...Object.values(plans).map(p=>p.players),ROLE_SLOT_COUNTS])
  for(const minutes of [15,45,60,90])for(const covers of [0,15,24,32,48])for(const relief of [false,true]){
    const plan=calc({...group,players,minutes,covers,relief});
    const rates=Object.entries(players).reduce((sum,[role,n])=>sum+DEFAULT_RATES[role]*n,0);
    assert.equal(plan.npc,relief?hourlyPay(capacity-rates,minutes*60000):0);
    assert.equal(plan.profit,plan.sales-plan.wages-plan.npc-plan.other);
    assert.equal(plan.wages,hourlyPay(rates,minutes*60000));
    assert.equal(plan.personal,12*(hourlyPay(DEFAULT_RATES.server,minutes*60000)+plan.tips)-plan.upkeep);
    assert.equal(plan.house,plan.profit*12-50000);
    if(!covers)assert.equal(plan.tips,0);
    cases++;
  }
const lead=calc(group),support=calc({...group,role:"dishwasher"});
assert.equal(cars.length,6);
assert.equal(gear.length,3);
for(const additional of [false,true])for(const kit of [false,true])for(let car=0;car<=cars.length;car++){
  const fee=additional?CHARACTER_CREATION_CENTS:0;
  const cost=fee+(cars[car]?.priceCents??0)+(kit?gear.reduce((sum,item)=>sum+item.priceCents,0):0);
  const upkeep=(cars[car]?.monthlyCents??0)+(kit?gear.reduce((sum,item)=>sum+item.monthlyCents,0):0);
  const sample={...group,additional,kit,car};
  const budget=calc(sample);
  assert.equal(budget.start,startingCashCents-cost);
  assert.equal(budget.upkeep,upkeep);
  assert.equal(calc({...sample,cash:cost}).start,0);
  if(cost>0)assert.equal(calc({...sample,cash:cost-1}).start,-1);
}
assert.equal(support.tips,0);
assert.ok(lead.tips>0);
assert.ok(lead.worker<support.worker);
assert.equal(calc({...group,rush:true,quality:40}).worker,lead.worker);
const training=calc({...group,minutes:45,training:true});
assert.equal(training.wages,lead.wages);
assert.equal(training.npc+training.tips+training.sales,0);
assert.equal(training.personal,training.worker-training.upkeep);
const raised=calc({...group,rates:{...DEFAULT_RATES,cook:DEFAULT_RATES.cook+125}});
assert.equal(raised.npc,lead.npc+125);
assert.equal(raised.wages,lead.wages+125);
assert.equal(raised.profit,lead.profit-250);
const half=calc({...group,minutes:30,rates:{...DEFAULT_RATES,server:1701}});
assert.equal(half.worker,851);
assert.equal(half.wages,(lead.wages-2*DEFAULT_RATES.server)/2+1702);
for(const pool of [20,50,100]){
  const a=calc({...group,pool}),b=calc({...group,role:"dishwasher",pool});
  assert.equal(a.house,lead.house);
  assert.equal(b.house,a.house);
  assert.ok(b.personal>support.personal && a.personal<lead.personal);
  // Two equal sections, three untipped workers. Rounding can move a few cents.
  assert.ok(Math.abs(2*a.tips+3*b.tips-2*lead.tips)<=3);
  if(pool===100)assert.equal(a.tips,b.tips);
}
assert.equal(calc({...group,players:{server:1},pool:100}).tips,lead.tips);
assert.equal(calc({...group,loan:4000}).house,lead.house-12*25000);
assert.equal(calc({...group,minutes:30,loan:4000}).bills,group.monthly*100+12*12500);
console.log("Five friends in cents",lead);
console.log(cases+" staffing, time and volume cases reconciled. Rates, checkout, training, debt and tip-sharing checks passed.");
