// Run after npm run build:server. Uses an isolated economy and real listing quotes.
import {signup} from "../../dist/server/auth.js";
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {DEFAULT_RATES,hourlyPay} from "../../dist/server/payroll.js";
import {housing} from "../../dist/server/housing.js";
import {dailyShares} from "../../dist/server/service-bonus.js";

const content=loadContent(),db=createDatabase(":memory:",content);
const {account:{characterId:id}}=signup(db,content,{username:"model",email:"model@example.invalid",password:"sample-only"});
const shifts=20,hour=3600000;
function bonus(slots,npcStaff=true,hours=1){
  const open={shift:"open",from:0,to:hours*hour};
  return dailyShares([{...open,slots,npcStaff}],[{...open,worker:id}],1,1).shares[0].cents;
}
const months=(price,net,already=0)=>net>0?Math.ceil(Math.max(0,price-already)*shifts/net):"deficit";
const usd=cents=>"$"+(cents/100).toFixed(2);
const cars=content.supplies.filter(item=>item.bay==="personal");
const model=name=>cars.find(item=>item.name.endsWith(" - "+name)).variants[0];
const pip=model("Pip"),meridian=model("Meridian"),vesper=model("Vesper"),zenith=model("Zenith");
const fmt=row=>console.log("| "+row.join(" | ")+" |");
const table=(columns,rows)=>{
  fmt(columns);
  fmt(columns.map(()=>":---"));
  rows.forEach(fmt);
  console.log();
};
const roles=Object.entries(DEFAULT_RATES);
console.log("### One employee working six full hours\n");
table(["Positions","Relief off","Relief on"],[1,10,20].map(slots=>
  [slots,usd(bonus(slots,false,6)),usd(bonus(slots,true,6))]));
console.log("### Living with family and riding a bike\n");
table(["Duty","Wage","Take-home / shift","Meridian","Vesper","Zenith","Vesper with starting cash"],roles.map(([role,rate])=>{
  const wage=hourlyPay(rate,hour),net=(wage-Math.round(.02*wage))*shifts;
  return [role,usd(wage),usd(net/shifts),...[meridian,vesper,zenith].map(car=>months(car.priceCents,net)),months(vesper.priceCents,net,content.startingCashCents)];
}));
console.log("### Renting a studio and driving a Pip\n");
for(const [region,area] of [["mx-central","country"],["us-mid-atlantic","suburb"],["gb-london","city"]]){
  const {listings}=housing(db,id,region,undefined,area);
  const home=type=>listings.find(row=>row.id===type);
  const studio=home("studio"),cottage=home("cottage"),estate=home("estate");
  const bills=studio.monthlyCents+pip.stats.monthlyCents;
  console.log("**"+studio.regionName+" · "+area+"**  \nStudio "+usd(studio.priceCents)+", cottage "+usd(cottage.priceCents)+", estate "+usd(estate.priceCents)+". Rent "+usd(studio.monthlyCents)+" per month plus "+usd(pip.stats.monthlyCents)+" upkeep. Studio loan "+usd(studio.terms.downCents)+" down, then "+usd(studio.terms.paymentCents)+" a month.\n");
  table(["Duty","Saved / month","Studio","Deposit","Cottage","Estate","Vesper","Studio, 20 staff","Studio, 10 staff"],roles.map(([role,rate])=>{
    const net=shifts*hourlyPay(rate,hour)-bills;
    return [role,usd(net),...[studio.priceCents,studio.terms.downCents,cottage.priceCents,estate.priceCents,vesper.priceCents].map(price=>months(price,net)),
      ...[20,10].map(slots=>months(studio.priceCents,net+shifts*bonus(slots)))];
  }));
}
db.close();
