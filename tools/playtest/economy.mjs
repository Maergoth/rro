// Refresh the self-contained planning page from the built game. No account or save.
import {readFileSync,writeFileSync} from "node:fs";
import {strict as assert} from "node:assert";
import {runInNewContext} from "node:vm";
import {loadContent} from "../../dist/server/content.js";
import {previewNewCars} from "../../dist/server/starting-car.js";
import {styleCatalog} from "../../dist/server/style-shop.js";
import {ROLE_SLOT_COUNTS} from "../../dist/server/crew.js";
import {checkPremium} from "../../dist/server/regional-time.js";
import {gratuity} from "../../dist/server/server-tips.js";
import {operatingResult,workPay,reliefPay,ingredientCost,STAFF_SHARE,STAFF_HOUR_CENTS,LIVE_HOUR_CENTS,STAFF_QUALITY} from "../../dist/server/settlement.js";

const registry=loadContent();
const {startingCashCents}=registry;
const cars=previewNewCars(registry,startingCashCents,"economy").filter(c=>c.priceCents<=startingCashCents);
const gear=styleCatalog.filter(i=>i.id==="top-2"||i.id==="legs-1"||i.id==="shoes-1");
const defs={STAFF_QUALITY,STAFF_SHARE,STAFF_HOUR_CENTS,LIVE_HOUR_CENTS,
  slots:Object.values(ROLE_SLOT_COUNTS).reduce((sum,v)=>sum+v,0),startingCashCents,cars,gear};
const code="const "+Object.entries(defs).map(([k,v])=>k+"="+JSON.stringify(v)).join(",\n")+";\n"+
  [reliefPay,workPay,ingredientCost,operatingResult,checkPremium,gratuity].map(f=>f.toString()).join("\n");
const path="docs/economy.html";
const source=readFileSync(path,"utf8").replaceAll("\r\n","\n");
const output=source.replace(/<script id="rules">[^]*?<\/script>/,()=>'<script id="rules">\n'+code+'\n</script>');
assert.ok(output.includes(code));
if(process.argv.includes("--check"))assert.equal(output===source,true,"Rebuild the server then run node tools/playtest/economy.mjs");
else writeFileSync(path,output);
const script=output.split('<script id="forecast">')[1].split("</script>")[0];
const calc=runInNewContext(code+"\n"+script+"\nforecast");
for(const staff of [1,5,9])for(const covers of [0,15,24,32,48])for(const relief of [false,true]){
  const plan=calc({staff,covers,relief,quality:80,rush:false,work:6,check:0,monthly:500,clean:34,
    visits:12,rating:4,car:0,loan:0,server:true,kit:true,share:50});
  assert.equal(plan.npc,reliefPay(1,defs.slots,staff*3600000,relief));
  assert.equal(plan.profit,plan.sales-plan.wages-plan.npc-plan.other);
  assert.equal(plan.wages,staff*6*workPay(80,false));
  assert.equal(plan.personal,12*(6*workPay(80,false)+plan.tips)-plan.upkeep);
  assert.equal(plan.house,plan.profit*12-50000);
  if(!covers)assert.equal(plan.tips,0);
  if(staff===5 && relief)console.log(covers+" covers",plan.profit/100,plan.house/100,plan.tips/100);
}
const group={staff:5,covers:24,relief:true,quality:80,rush:false,work:6,check:0,monthly:500,clean:34,
  visits:12,rating:4,car:0,loan:0,kit:true,share:50};
const lead=calc({...group,server:true}),support=calc({...group,server:false});
assert.equal(support.tips,0);
assert.ok(lead.tips>0);
for(const pool of [20,50,100]){
  const a=calc({...group,server:true,pool}),b=calc({...group,server:false,pool});
  assert.equal(a.house,lead.house);
  assert.equal(b.house,a.house);
  assert.ok(b.personal>support.personal && a.personal<lead.personal);
  // Two equal sections, three untipped workers. Rounding can move a few cents.
  assert.ok(Math.abs(2*a.tips+3*b.tips-2*lead.tips)<=3);
  if(pool===100)assert.equal(a.tips,b.tips);
}
assert.equal(calc({...group,staff:1,server:true,pool:100}).tips,lead.tips);
assert.equal(calc({...group,loan:4000}).house,lead.house-12*25000);
console.log("30 staffing and volume cases reconciled. Debt and tip-sharing checks passed.");
