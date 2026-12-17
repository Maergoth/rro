import {recipeItem,servingTemps,topping,type Board} from "./menu-board.js";
import {mealTargetMs} from "./plate-timing.js";
import {trayContents} from "./service-pass.js";
import {tipRecipients} from "./server-tips.js";
import type {SeatPlan} from "./seat-service.js";
import {applyPreferences,newPreferences,type ServingRequest} from "./table-conversation.js";
import type {Database,Snapshot} from "./types.js";

type Stage="prep"|"heat"|"held"|"plate"|"pass";
type Item={
  taskId:string;seat:number;name:string;modifiers:string[];temperature:string;recook?:true;
  side:string;sideModifiers:string[];started:boolean;ready:boolean;stage:Stage;
};
type Ticket={
  id:string;partyId:string;server:string;table:string;course:"Appetizer"|"Entree"|"Dessert";
  orderedAt:number;dueAt:number;started:boolean;ready:boolean;items:Item[];recook?:true;
};
const byFrame=new WeakMap<Snapshot,Ticket[]>();
const labels=(ids:string[])=>ids.map(id=>topping(id)?.label??id);

// Project the delivery plan before a tray exists. Use the same seat mapping as
// delivery, including paired trays, individual remakes and legacy solo orders.
// No diner preferences, conversation prompts or unrelated future courses leave here.
export function deliverySeating(c:Record<string,unknown>,voice:unknown,party:string,size:number){
  if(c.seatPlan)return c.seatPlan as SeatPlan;
  const order={...c};
  delete order.plate;
  applyPreferences(order,"server-delivery-seat-match",voice,party);
  if(order.seatPlan)return order.seatPlan as SeatPlan;
  const {positions, diners}=newPreferences(party,"",["fries"],false,size);
  return {seats:diners!,targets:[positions!.main+1,positions!.second+1],sides:[]};
}

export function kitchenTickets(db:Database,frame:Snapshot,stand?:Snapshot["hostStand"]){
  const cached=byFrame.get(frame);
  if(cached)return cached;
  const tickets=new Map<string,Ticket>();
  const rows=db.prepare(`SELECT t.id,t.party_id,t.activity_id,t.state,t.phase_index,t.created_at,t.context_json,
    p.size,p.table_label,o.guest_voice
    FROM service_tasks t JOIN parties p ON p.id=t.party_id
    LEFT JOIN party_orders o ON o.party_id=t.party_id
    WHERE t.service_shift_id=? AND p.departed_at IS NULL AND p.state NOT IN ('walked-out','departed')
      AND t.activity_id IN ('cook-knife-prep','cook-heat-control','chef-plate-inspection','server-delivery-seat-match')
      AND (t.activity_id<>'server-delivery-seat-match' OR t.phase_index=0)
      AND (t.state IN ('open','claimed') OR (t.state='completed' AND (
        (t.activity_id='cook-heat-control' AND json_extract(t.context_json,'$.restingPan') IS NOT NULL)
        OR json_extract(t.context_json,'$.waitingForPair')=1)))
    ORDER BY t.created_at,t.rowid`).all(String(frame.shift.id));
  const active=rows.map(row=>{
    const c=JSON.parse(String(row.context_json)) as Record<string,unknown>;
    const party=String(row.party_id);
    const batch=[party,c.dinnerTray??0,c.calledAt??0,c.course??1,!!c.recook].join("/");
    const stage:Stage=row.state==="completed"?"held":row.activity_id==="cook-knife-prep"?"prep":
      row.activity_id==="cook-heat-control"?"heat":row.activity_id==="chef-plate-inspection"?"plate":"pass";
    return {row,c,party,batch,stage};
  }).filter(({c})=>!c.practice && !c.guestChallenge && !c.drinkOnly);
  // A completed pan stays in the kitchen until plating. As soon as the pass
  // ticket exists it represents both pans, so do not print those plates twice.
  const plating=new Set(active.filter(t=>t.stage==="plate" || t.stage==="pass").map(t=>t.batch));
  for(const {row,c,party,batch,stage} of active){
    if(stage==="held" && plating.has(batch))continue;
    const plan=deliverySeating(c,row.guest_voice,party,Number(row.size));
    const {meals}=trayContents({...c,seatPlan:plan});
    const board=c.board as Board|undefined;
    const request=c.servingRequest as ServingRequest|undefined;
    const orderedAt=Number(c.orderedAt??row.created_at);
    const dueAt=orderedAt+(c.targetSeconds?Number(c.targetSeconds)*1000:mealTargetMs(c.menuId,c.course,c.tomato));
    const ready=stage==="pass";
    const started=ready || stage==="held" || stage==="plate" && !c.extra ||
      !!c.withEntree && !!frame.kitchen.sidePans?.some(p=>p.sideId===meals[0]?.id) ||
      row.state==="claimed" || Number(row.phase_index)>0 || c.panAt!=null;
    for(const [i,meal] of meals.entries()){
      if((stage==="held" || stage==="heat") && c.plate && Number(c.plate)!==i+1)continue;
      const course=meal.course==="dessert"?"Dessert":meal.course==="starter" && !c.withEntree?"Appetizer":"Entree";
      const id=party+"/"+course;
      const ticket:Ticket=tickets.get(id)??{id,partyId:party,course,table:String(c.ticketLabel??row.table_label??""),
        server:tipRecipients(db,frame).get(party)?.name??stand?.tables.find(t=>t.partyId===party)?.serverName??"",
        orderedAt,dueAt,started:false,ready:true,items:[]};
      const dish=recipeItem(meal.id);
      // The base request belongs to the first diner. A companion or a
      // replacement of plate two must never inherit their custom order.
      const custom=((c.replacing as number[]|undefined)?.[i]??i+1)===1;
      const tempId=custom || !request?meal.temperature:dish?.defaultTemperatureId;
      const temperature=servingTemps(meal.slot,board).find(t=>t.id===tempId)?.label;
      ticket.orderedAt=Math.min(ticket.orderedAt,orderedAt);
      if(c.recook){
        const priorityAt=Number(c.recookAt??row.created_at);
        ticket.dueAt=ticket.recook?Math.min(priorityAt,ticket.dueAt):priorityAt;
        ticket.recook=true;
      }else if(!ticket.recook)ticket.dueAt=Math.min(ticket.dueAt,dueAt);
      ticket.started||=started;
      ticket.ready&&=ready;
      ticket.items.push({
        taskId:String(row.id),stage,started,ready,seat:Number(c.requestSeat??(c.returnSeats as number[]|undefined)?.[i]??plan.targets[i]??i+1),
        ...(c.recook?{recook:true as const}:{}),
        name:meal.id==="tasting" && c.part==="main"?"Onion steak":dish?.label??String(c.mealLabel??meal.slot),
        temperature:(custom && request?.temperature) || (meal.course==="main" && temperature) || "",
        modifiers:custom?request?.modifiers??labels(meal.modifiers):[],
        side:recipeItem(meal.side)?.label??"",
        sideModifiers:custom && meal.sideModifiers.length?request?.sideModifiers??labels(meal.sideModifiers):[],
      });
      tickets.set(id,ticket);
    }
  }
  const result=[...tickets.values()].sort((a,b)=>Number(!!b.recook)-Number(!!a.recook) ||
    a.dueAt-b.dueAt || a.orderedAt-b.orderedAt);
  for(const t of result)t.items.sort((a,b)=>a.seat-b.seat);
  byFrame.set(frame,result);
  return result;
}
