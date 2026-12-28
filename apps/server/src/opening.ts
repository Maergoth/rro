import {canHeat} from "./burners.js";
import {STOREY} from "./commercial-walk.js";
import {barSections} from "./dining-tables.js";
import type {ContentRegistry} from "./content.js";
import {dishPitModel} from "./dish-machine.js";
import {prepCounters} from "./equipment-ranks.js";
import {floorAccess} from "./floor-visits.js";
import type {Database} from "./types.js";

export const cleaningTools={"mop-bucket":"mop",broom:"broom",vacuum:"vacuum"} as const;
type Fixture={id:string,definitionId:string,x:number,y:number,level?:number,rotation:number,width?:number,height?:number,rank?:number,state:string,wear:number};
type Plan={objects:Fixture[],width:number,height:number,entrance:{x?:number},pos:{tablets:boolean,terminalIds:string[]}};
type Item={id:string,label:string,level:"required"|"recommended"|"optional",have:number,need:number,
  detail:string,definitionIds:string[],action?:"floor"|"door"|"supplies",fix?:{id:string,issue:"access"|"repair"}};

// Furnished properties include the three tools in the original janitor bay.
// A purchased unit of the same kind replaces the included one at its own bay.
export function cleaningBays(plan:Pick<Plan,"objects">,included:boolean,dock:{x:number,y:number}|null){
  const bays:Record<string,{x:number,y:number,elevation?:number,rank:number,objectId?:string}>={};
  for(const [sku,tool] of Object.entries(cleaningTools)){
    const unit=plan.objects.filter(o=>o.definitionId===sku && canHeat(o.state,o.wear))
      .sort((a,b)=>(b.rank??1)-(a.rank??1))[0];
    if(unit){
      const w=unit.width??1,h=unit.height??1;
      bays[tool]={x:unit.x+(unit.rotation%180?h:w)/2,y:unit.y+(unit.rotation%180?w:h)/2,rank:unit.rank??1,objectId:unit.id,
        ...(unit.level?{elevation:unit.level*STOREY}:{})};
    }else if(included && dock)bays[tool]={...dock,rank:1};
  }
  return bays;
}

// Keep the purchase list and the actual service gate on the same snapshot.
export function openingChecklist(db:Database,reg:ContentRegistry,house:string,plan:Plan,bays:ReturnType<typeof cleaningBays>){
  const items:Item[]=[];
  const access=floorAccess({...plan,walkToWork:true},reg.furnitureById);
  const usable=plan.objects.filter(o=>canHeat(o.state,o.wear));
  const add=(id:string,label:string,detail:string,definitionIds:string[],level:Item["level"]="required",
    have=usable.filter(o=>definitionIds.includes(o.definitionId) && (level!=="required" || access?.interactionPoints[o.id]?.length)).length,
    action?:Item["action"])=>{
    const row:Item={id,label,level,have,need:1,detail,definitionIds,...(action?{action}:{})};
    if(!have && definitionIds.length){
      const matching=(o:Fixture)=>definitionIds.includes(o.definitionId);
      const blocked=usable.find(matching);
      const installed=blocked??plan.objects.find(matching);
      if(installed){
        row.fix={id:installed.id,issue:blocked?"access":"repair"};
        row.detail=!blocked?"Repair the installed unit.":id==="bar"?
          "Clear both the bottle side and the pickup rail.":"Clear a path to the working side.";
      }
    }
    items.push(row);
  };
  const all=reg.content.furniture;
  add("building","Dining room","Build your first room.",[],"required",Number(plan.width>0 && plan.height>0),"floor");
  add("door","Entrance","Leave a clear doorway on an outside wall.",[],"required",
    Number(plan.entrance.x!=null && !!access?.reachable.length),"door");
  add("seating","Guest table","Leave the service side clear for staff.",all.filter(i=>i.category==="Dining" && !i.id.includes("chair") && i.stats.seats).map(i=>i.id),"required",access?.tables.length??0);
  add("host","Host stand","Greet arrivals and assign tables.",["host-stand"]);
  add("drinks","Drink station","Pour drinks and collect refills.",["service-station"]);
  add("prep","Prep counter","Prepare ingredients for the line.",prepCounters);
  add("range","Range or griddle","Cook hot orders.",all.filter(i=>i.burners).map(i=>i.id));
  add("pass","Kitchen pass","Pick up food and return clean plates.",["pass"]);
  add("dish","Dish machine","Wash pans and returned plates.",all.filter(i=>dishPitModel(i.id)).map(i=>i.id));
  add("pos","Point of sale","Included when space allows. Keep the front accessible.",["pos-terminal"],"required",
    plan.pos.tablets?1:plan.pos.terminalIds.filter(id=>access?.interactionPoints[id]?.length).length);
  for(const [sku,tool] of Object.entries(cleaningTools)){
    const bay=bays[tool];
    const label={mop:"Mop & bucket",broom:"Broom",vacuum:"Vacuum"}[tool];
    const detail={mop:"Remove spills before someone slips.",broom:"Sweep tracked dirt faster.",vacuum:"Clean a wider strip of floor."}[tool];
    add(tool,label,bay && !bay.objectId?"Included with this furnished property.":detail,[sku],
      tool==="mop"?"required":tool==="broom"?"recommended":"optional",Number(!!bay && (!bay.objectId || !!access?.interactionPoints[bay.objectId]?.length)));
  }
  const stock=db.prepare(`SELECT 1 FROM protein_lots WHERE restaurant_id=? AND portions>0 AND expires_at>?
    UNION ALL SELECT 1 FROM protein_whole_lots WHERE restaurant_id=? AND units>0 AND expires_at>? LIMIT 1`).get(house,Date.now(),house,Date.now());
  add("stock","Opening food order","Stock the walk-in before the first rush.",[],"recommended",Number(!!stock),"supplies");
  add("sink","Utility sink","Improve sanitation around the cleaning area.",["mop-sink"],"recommended");
  add("bain-marie","Hot & cold bain-marie","Hold sides hot or cold. Watch for browning as they sit.",["bain-marie"],"recommended");
  add("storage","Storage racks","Keep more ingredients on hand.",["dry-storage-rack","walkin-rack"],"recommended");
  add("coffee","Espresso machine","Add a coffee service upgrade.",["espresso"],"optional");
  const bars=usable.filter(o=>o.definitionId==="bar-well" && access?.interactionPoints[o.id]?.length &&
    access.interactionPoints[o.id+":pickup"]?.length);
  add("bar","Cocktail bar & blender","Mix drinks at the bottles. Leave the opposite side clear for pickup.",
    ["bar-well"],"optional",bars.length);
  const sections=plan.objects.filter(o=>barSections.has(o.definitionId));
  if(sections.length){
    const missing=sections.find(o=>!access?.interactionPoints[o.id]?.length);
    items.push({id:"bar-seating",label:"Bar seating",level:"optional",definitionIds:[...barSections],
      have:sections.filter(o=>access?.interactionPoints[o.id]?.length).length,need:sections.length,
      detail:"Match the well’s direction, connect the ends and leave both aisles clear.",
      ...(missing?{fix:{id:missing.id,issue:"access" as const}}:{})});
  }
  add("oven","Convection oven","Bake sides on separate racks to free up the grill.",["convection-oven"],"optional");
  add("decor","Decor","Plants, prints and lighting improve the room.",all.filter(i=>i.category==="Decor").map(i=>i.id),"optional");
  return {ready:items.every(i=>i.level!=="required" || i.have>=i.need),items};
}
