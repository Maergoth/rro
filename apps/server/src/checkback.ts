import type {Database} from "./types.js";
import {barRecipe} from "./bar-stock.js";
import {restroomTrips} from "./guest-restroom.js";
import {recipeItem} from "./menu-board.js";
import {servedDrinks,servedMeals} from "./service-pass.js";

const handheld=new Set(["Burger","Sandwich","Skewer","Wrap","Tacos","Folded tortilla"]);
type Need={seat:number,item:0|1|2};

// Capture what the server saw on arrival. Keep it with the claimed step
// so the spoken request and its answer survive ticks and reconnection.
export function checkbackNeeds(db:Database,shift:string,party:string,count:number,now:number){
  const away=new Set(restroomTrips(db,shift,now).filter(t=>t.partyId===party).map(t=>t.seat));
  const drinks=servedDrinks(db,shift,party).get(party);
  const plates=servedMeals(db,shift,party).get(party);
  const pending=new Set(db.prepare(`SELECT seat FROM bar_glasses
      WHERE party_id=? AND status NOT IN ('served','void')
    UNION SELECT json_extract(context_json,'$.refillSeat')+1 FROM service_tasks
      WHERE party_id=? AND state IN ('open','claimed','dining')
        AND json_extract(context_json,'$.refillSeat') IS NOT NULL`).all(party,party).map(r=>Number(r.seat)));
  const water:{seat:number,level:number}[]=[];
  const utensils:Need[]=[];
  for(let i=0;i<count;i++){
    if(away.has(i))continue;
    const seat=i+1;
    const glass=drinks?.[i];
    // A glass of water on the side is separate from a paid refill.
    if(glass && !pending.has(seat) && !barRecipe(glass.id)?.alcoholic){
      const level=(glass.emptyAt-now)/(glass.emptyAt-glass.servedAt);
      if(level<=.5)water.push({seat,level});
    }
    const plate=plates?.[i];
    if(!plate)continue;
    const main=recipeItem("id" in plate?plate.id:plate.menuId);
    const side=recipeItem(plate.side);
    if(main && handheld.has(main.family) || side?.family==="Crispy")utensils.push({seat,item:1});
    else if(main?.family==="Greens" || side?.family==="Greens" || plate.side==="Side salad")
      utensils.push({seat,item:2});
  }
  const requests:Need[]=water.sort((a,b)=>a.level-b.level).slice(0,2).map(({seat})=>({seat,item:0}));
  for(const need of utensils){
    if(requests.length>=2)break;
    if(!requests.some(r=>r.seat===need.seat || r.item===need.item))requests.push(need);
  }
  return {requests,allAway:away.size===count};
}
