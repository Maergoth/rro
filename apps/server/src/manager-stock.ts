import {barOffice} from "./bar-service.js";
import {buyBarStock} from "./bar-stock.js";
import {newId,transaction} from "./database.js";
import {orderProteins,proteinStock} from "./protein-stock.js";
import {ApiError,type Database} from "./types.js";

// Only the manager decides what to buy. Check the whole house, including
// unopened packs, the walk-in and outstanding orders, in one transaction.
export function checkNpcStock(db:Database,house:string,shift:string,worker:string,manager:string){
  return transaction(db,()=>{
    const venue=db.prepare(`SELECT treasury_cents FROM restaurants WHERE id=? AND is_npc=1
      AND owner_character_id IS NULL AND status='active'`).get(house);
    if(!venue)throw new ApiError(403,"Ask the owner or purchasing team to order supplies here.");
    let budget=Number(venue.treasury_cents);
    const now=Date.now(),bar=barOffice(db,house,shift);
    const ordered:string[]=[],waiting:string[]=[],rack:string[]=[],short:string[]=[];
    // Serve outstanding tickets first. Replenish the reserve before a
    // bottle runs dry even when every bartender slot is player staffed.
    const orders=(bar?.stock??[]).map(p=>{
      const need="demand" in p?p.demand.units:0;
      const room=12-Math.ceil(p.reserve/p.unitMl);
      const units=(need || p.available+p.reserve<p.unitMl)?Math.min(room,Math.max(3,need)):0;
      return {p,need,units};
    }).sort((a,b)=>b.need-a.need || a.p.available-b.p.available);
    for(const {p,units} of orders){
      if((!p.available||"demand" in p) && p.reserve>=p.unitMl)rack.push(p.label);
      if(p.incoming){waiting.push(p.label);continue}
      if(!units)continue;
      const count=Math.min(units,Math.floor((budget+(p.creditCents??0))/p.cents));
      if(count<1){short.push(p.label);continue}
      buyBarStock(db,house,p.id,count,now);
      budget-=count*p.cents-(p.creditCents??0);
      ordered.push(p.label);
    }
    const kitchen=proteinStock(db,house,worker,true);
    const inbound=new Set(kitchen.pending.flatMap(o=>o.items.map(i=>i.protein??i.ingredient)));
    const items:({protein:string,portions:number}|{ingredient:string,portions:number})[]=[];
    let fee=kitchen.firstOrder?0:kitchen.shipping.find(s=>s.id==="rush")!.feeCents;
    // Small emergency lots cover a shortfall without replacing the daily
    // delivery or buying a full day's supply of perishable ingredients.
    function restock(id:string,whole:number,cents:number,cut:boolean){
      const stock=(cut?kitchen.prepTargets.proteins:kitchen.prepTargets.ingredients)[id];
      if(!stock || (!cut && !stock.target) || whole || stock.ready>=3 || inbound.has(id))return;
      const portions=Math.min(20,Math.max(5,stock.needed),Math.floor((budget-fee)/cents));
      if(portions<1){short.push(id);return}
      budget-=portions*cents+fee;
      fee=0;
      items.push(cut?{protein:id,portions}:{ingredient:id,portions});
    }
    for(const p of kitchen.catalog)if(p.menuId)
      restock(p.protein,kitchen.wholeStock.find(w=>w.protein===p.protein)?.units??0,p.unitCents,true);
    for(const p of kitchen.pantry)restock(p.ingredient,p.whole,p.unitCents,false);
    const receipt=items.length?orderProteins(db,house,worker,{
      requestId:newId("stock"),shipping:"rush",items
    },true).receipt:null;
    const labels=(list:string[])=>list.length<=2?list.join(" and "):list[0]+" + "+(list.length-1)+" more";
    const lines=[];
    if(ordered.length)lines.push(`Ordered ${labels(ordered)}. Check the bar rack in a minute.`);
    else if(waiting.length)lines.push(`${labels(waiting)} on the way.`);
    else if(rack.length)lines.push(`Load ${labels(rack)} from the rack.`);
    if(receipt)lines.push(receipt.instant?"Kitchen supplies delivered.":"Kitchen rush order due in an hour.");
    else if(kitchen.pending.length)lines.push("Kitchen delivery pending.");
    if(short.length)lines.push(`Short on funds for ${labels(short)}.`);
    return {ordered,waiting,kitchenOrder:receipt?.id??null,short,
      message:manager+"   ·   "+(lines.join(" ")||"I checked the shelves. We have enough in stock.")};
  });
}
