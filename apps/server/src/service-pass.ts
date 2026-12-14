import type { Database } from "./types.js";
import type {ServingDetails} from "./table-conversation.js";
import { courseDish, drinks } from "./menu.js";
import {recipeItem} from "./menu-board.js";
import {courseItem} from "./meal-sequence.js";
import { lampCurve, recipeTime } from "./plate-timing.js";

// One row per active course. A partial double may show a waiting plate but
// never exposes an actionable plating ticket before both pans have finished.
export function servicePass(db:Database,shiftId:string){
  const rows=db.prepare(`SELECT t.id,t.party_id,p.table_label,t.activity_id,t.state,t.completed_at,t.claimed_by_character_id,
    t.context_json FROM service_tasks t JOIN parties p ON p.id=t.party_id
    WHERE t.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
      AND t.activity_id IN ('cook-heat-control','chef-plate-inspection','server-delivery-seat-match')
      AND (t.state IN ('open','claimed','completed') OR
        (t.state='expired' AND json_extract(t.context_json,'$.spilled')=1))
      ORDER BY t.created_at,t.rowid`).all(shiftId);
  type Row={
    taskId:string,partyId:string,table:string,course:number,courses:number,quantity:number,recook:boolean,
    menuId:string,tomato:boolean,omitTomato?:true,servingDetails?:ServingDetails,extra?:string,name:string,cut:string,side:string,drink:string|null,
    stage:"waiting"|"plating"|"ready",claimedByCharacterId:string|null,
    plates:{number:number;ready:boolean;readyAt:number|null;cookMs?:number}[]
  };
  const pending=new Map<string,Row>();
  for(const row of rows){
    const ctx=JSON.parse(String(row.context_json));
    if(ctx.guestChallenge || ctx.drinkOnly)continue;
    const course=Number(ctx.course??1),partyId=String(row.party_id);
    // A partial return is a new, often smaller batch. Never mix plates
    // from the first delivery into the remake or clear both at pickup.
    const recook=ctx.recook===true;
    const key=[partyId,ctx.calledAt??"main",course,recook,ctx.dinnerTray??0].join("/");
    const plating=row.activity_id==="chef-plate-inspection";
    const delivery=row.activity_id==="server-delivery-seat-match";
    if(delivery && (row.state==="completed" || ctx.sentBack || ctx.spilled)){ pending.delete(key);continue; }
    const meal=courseDish(ctx.menuId,course,ctx.tomato);
    if(!meal)continue;
    const extra=courseItem(ctx.extra);
    const selected=recipeItem(extra?.id??(!meal.protein?"tomato":meal.id),ctx.board);
    const item=selected?.original?undefined:selected;
    const quantity=ctx.quantity===2?2:1;
    const order:Row=pending.get(key)??{
      taskId:"",partyId,table:String(row.table_label)+(ctx.dinnerTray?" · "+ctx.dinnerTray+"/"+ctx.dinnerTrays:""),course,courses:Number(ctx.courses??1),quantity,recook,
      menuId:meal.id,tomato:!meal.protein,...(extra?{extra:extra.id}:{}),
      ...(ctx.omitTomato?{omitTomato:true}:{}),...(ctx.servingDetails?{servingDetails:ctx.servingDetails}:{}),
      name:item?.label??extra?.label??(meal.id==="tasting" && ctx.part==="main"?"Onion steak":meal.label),
      cut:item?.label??extra?.label??meal.cut,side:extra || !meal.protein?"":ctx.orderSide??meal.side,
      drink:ctx.includeDrink?recipeItem(ctx.drinkId,ctx.board)?.label??null:null,
      stage:"waiting",claimedByCharacterId:null,
      plates:Array.from({length:quantity},(_,i)=>({number:i+1,ready:false,readyAt:null})),
    };
    pending.set(key,order);
    if(extra && delivery)order.plates[0]!.ready=true;
    if(plating || delivery){
      if(row.state==="completed")continue;
      order.stage=plating?"plating":"ready";
      order.taskId=String(row.id);
      order.claimedByCharacterId=row.claimed_by_character_id?String(row.claimed_by_character_id):null;
    }else{
      const plate=order.plates[Number(ctx.plate??1)-1];
      if(plate){
        plate.ready=row.state==="completed";
        plate.readyAt=plate.ready && row.completed_at!==null?Number(row.completed_at):null;
        if(plate.ready && Number(ctx.originalCookMs)>0)plate.cookMs=Number(ctx.originalCookMs);
        else delete plate.cookMs;
      }
    }
  }
  return [...pending.values()].filter(order=>order.taskId || order.plates.some(p=>p.ready)).map(order=>{
    // A new plating or pickup ticket must never reset a waiting plate's age.
    // Send stable timestamps, not a live timer that invalidates every floor prop.
    const missing=order.plates.filter(p=>!p.ready).map(p=>p.number);
    const times=order.plates.flatMap(p=>p.readyAt===null?[]:[p.readyAt]);
    const plates=order.plates.map(({cookMs,...plate})=>plate.ready
      ? {...plate,lamp:lampCurve(cookMs??recipeTime(order.menuId,order.course,order.tomato).cookMs)}
      : plate);
    return {...order,plates,readyCount:order.quantity-missing.length,missing,oldestReadyAt:times.length?Math.min(...times):null};
  });
}
