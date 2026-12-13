import type { Database } from "./types.js";
import { courseDish, drinks } from "./menu.js";

// One row per active course. A partial double may show a waiting plate but
// never exposes an actionable plating ticket before both pans have finished.
export function servicePass(db:Database,shiftId:string){
  const rows=db.prepare(`SELECT t.id,t.party_id,p.table_label,t.activity_id,t.state,t.completed_at,t.claimed_by_character_id,
    t.context_json FROM service_tasks t JOIN parties p ON p.id=t.party_id
    WHERE t.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
      AND t.activity_id IN ('cook-heat-control','chef-plate-inspection','server-delivery-seat-match')
      AND t.state IN ('open','claimed','completed') ORDER BY t.created_at,t.rowid`).all(shiftId);
  type Row={
    taskId:string,partyId:string,table:string,course:number,courses:number,quantity:number,
    menuId:string,name:string,cut:string,side:string,drink:string|null,
    stage:"waiting"|"plating"|"ready",claimedByCharacterId:string|null,
    plates:{number:number;ready:boolean;readyAt:number|null}[]
  };
  const pending=new Map<string,Row>();
  for(const row of rows){
    const ctx=JSON.parse(String(row.context_json));
    if(ctx.guestChallenge)continue;
    const course=Number(ctx.course??1),partyId=String(row.party_id);
    const key=[partyId,ctx.calledAt??"main",course].join("/");
    const plating=row.activity_id==="chef-plate-inspection";
    const delivery=row.activity_id==="server-delivery-seat-match";
    if(delivery && row.state==="completed"){ pending.delete(key);continue; }
    const meal=courseDish(ctx.menuId,course);
    if(!meal)continue;
    const quantity=ctx.quantity===2?2:1;
    const order:Row=pending.get(key)??{
      taskId:"",partyId,table:String(row.table_label),course,courses:Number(ctx.courses??1),quantity,
      menuId:meal.id,name:meal.label,cut:meal.cut,side:meal.side,
      drink:ctx.includeDrink?drinks.find(d=>d.id===ctx.drinkId)?.label??null:null,
      stage:"waiting",claimedByCharacterId:null,
      plates:Array.from({length:quantity},(_,i)=>({number:i+1,ready:false,readyAt:null})),
    };
    pending.set(key,order);
    if(plating || delivery){
      if(row.state==="completed")continue;
      order.stage=plating?"plating":"ready";
      order.taskId=String(row.id);
      order.claimedByCharacterId=row.claimed_by_character_id?String(row.claimed_by_character_id):null;
    }else if(row.state==="completed"){
      const plate=order.plates[Number(ctx.plate??1)-1];
      if(plate){plate.ready=true;plate.readyAt=Number(row.completed_at);}
    }
  }
  return [...pending.values()].filter(order=>order.taskId || order.plates.some(p=>p.ready));
}
