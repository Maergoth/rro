import {midnight,worldDate} from "./calendar.js";
import {courseDish,ingredients,isTomato,type restaurantMenu} from "./menu.js";
import {recipeProtein} from "./protein-cuts.js";
import type {Database} from "./types.js";

type Target={target:number,sold:number,remaining:number,ready:number,inbound:number,needed:number};
type Targets=Record<string,Target>;

// Compare today's plan with the kitchen's actual inventory. A shipped
// whole package still needs prep, so only ready portions offset the goal.
export function prepTargets(db:Database,house:string,menu:ReturnType<typeof restaurantMenu>,
  drawer:{protein:string,portions:number}[],pantry:{ingredient:string,portions:number}[],now=Date.now()){
  const day=worldDate(now).ordinal;
  const start=midnight(day),end=midnight(day+1);
  const proteins:Targets={},garnishes:Targets={};
  const row=(list:Targets,id:string)=>list[id]??={target:0,sold:0,remaining:0,ready:0,inbound:0,needed:0};
  for(const item of drawer)row(proteins,item.protein).ready+=item.portions;
  for(const item of pantry)row(garnishes,item.ingredient).ready+=item.portions;
  const dish=(slot:string,starter:boolean,cut:string|null,field:"target"|"sold",count:number)=>{
    if(cut)row(proteins,cut)[field]+=count;
    for(const index of courseDish(slot,1,starter)?.garnish??[])
      row(garnishes,ingredients[index]!.toLowerCase())[field]+=count;
  };
  // The hot appetizer has its own standalone orders. Each set meal also
  // includes one, so its count is separate from the appetizer field.
  const hotStarter=menu.starters.includes("tomato");
  if(hotStarter)dish("tasting",true,null,"target",menu.dailySales.tomato??0);
  for(const slot of menu.mains){
    const count=menu.dailySales[slot]??0;
    dish(slot,false,recipeProtein(slot,menu),"target",count);
    if(slot==="tasting" && hotStarter)dish(slot,true,null,"target",count);
  }
  // One grill ticket per plate, including doubles and repeat orders. Count
  // a portion when it leaves the drawer, without counting refires as sales.
  for(const sale of db.prepare(`SELECT json_extract(t.context_json,'$.menuId') slot,
    json_extract(t.context_json,'$.proteinUsed') cut,json_extract(t.context_json,'$.tomato') starter,
    json_extract(t.context_json,'$.course') course, COUNT(*) servings
    FROM service_shifts s JOIN service_tasks t ON t.service_shift_id=s.id
    WHERE s.restaurant_id=? AND s.closes_at>=? AND t.activity_id='cook-heat-control' AND t.party_id IS NOT NULL
      AND t.created_at>=? AND t.created_at<? AND (t.state='completed' OR cut IS NOT NULL)
      AND NOT COALESCE(json_extract(t.context_json,'$.recook'),0)
      AND NOT COALESCE(json_extract(t.context_json,'$.practice'),0)
      AND json_extract(t.context_json,'$.guestChallenge') IS NULL
    GROUP BY slot,cut,starter,course`).all(house,start,start,end)){
    const starter=isTomato(sale.slot,sale.course,sale.starter==null?undefined:!!sale.starter);
    const slot=String(sale.slot);
    dish(slot,starter,starter?null:sale.cut?String(sale.cut):recipeProtein(slot,menu),"sold",Number(sale.servings));
  }
  for(const order of db.prepare(`SELECT items_json FROM protein_orders
    WHERE restaurant_id=? AND delivered_at IS NULL AND due_at<?`).all(house,end)){
    for(const item of JSON.parse(String(order.items_json)))if(item.portions)
      row(item.protein?proteins:garnishes,item.protein??item.ingredient).inbound+=item.portions;
  }
  for(const r of [...Object.values(proteins),...Object.values(garnishes)]){
    r.remaining=Math.max(0,r.target-r.sold);
    r.needed=Math.max(0,r.remaining-r.ready-r.inbound);
  }
  return {proteins,ingredients:garnishes};
}
