import type {Database} from "./types.js";
import type {Challenge} from "./visual-tasks.js";
import {orderUnitCents} from "./table-conversation.js";

type OrderLine={label:string,quantity:number,modifier?:string,seat?:number};
type Receipt=OrderLine & {tableObjectId:string,orderedAt:number};

// Save just the item confirmed on this step. The same ticket can contain
// later courses, a correction by the guest or a handoff to another server.
export function orderLine(challenge:Challenge|null,context:Record<string,unknown>,destination?:string,posEntry=false,
    entry?:{by:string,at:number,inputs?:unknown}){
  const line=challenge?.conversation;
  if(!line || !challenge || line.part==="tone" || context.practice)return;
  const label=line.choices[challenge.target];
  if(!label)return;
  const side=line.withSide?line.menu.filter(row=>row.category==="sides")[challenge.sequence[3]!]:undefined;
  const dressing=side?.modifiers[challenge.sequence[4]!];
  const modifier=[line.modifiers[challenge.sequence[1]!],side?.label,dressing==="As served"?"":dressing].filter(Boolean).join(" · ");
  const quantity=line.part==="drink" && !context.drinkLines?(line.diners?.length??1):line.part==="main" && !(line.withSide && context.pairedSides)?Number(context.quantity??1):1;
  const slot=line.ids[challenge.target]!;
  const unitCents=orderUnitCents(context,line.part,slot,line.speaker?.seat);
  // A wrong selection is corrected by the guest. Keep the original
  // keystroke with the private history, never as a second sale.
  const typed=Array.isArray(entry?.inputs)?entry.inputs:undefined;
  const selected=typeof typed?.[0]==="string"?typed[0]:line.ids[typed?.[0]]??slot;
  const detail=line.menu.find(row=>row.id===selected)?.modifiers[typed?.[1]];
  const opening=line.part==="drink" && (context.guestVoice as {plan?:{opening?:string[]}})?.plan?.opening;
  const receipt=opening && entry?{openingDrink:true,enteredSlot:selected,enteredModifier:detail,
    takenBy:context.noteTaker??entry.by,enteredBy:entry.by,orderedAt:context.orderedAt??entry.at}:{};
  return {label,quantity,slot,unitCents,totalCents:unitCents*quantity,...(posEntry?{posEntry:true}:{}),
    ...(line.courseSeats && line.speaker?{seat:line.speaker.seat}:{}),
    ...(context.noteTaker?{takenBy:context.noteTaker}:{}),...receipt,
    ...(modifier?{modifier}:{}),...(destination?{destination}:{}),tableNumber:context.tableNumber};
}

export function posHistory(db:Database,shiftId:string):Receipt[]{
  const rows=db.prepare(`SELECT pt.object_id AS original,p.table_label AS tables,
      json_extract(h.value,'$.at') AS orderedAt,json_extract(h.value,'$.order') AS entry
    FROM service_tasks t JOIN parties p ON p.id=t.party_id JOIN party_tables pt ON pt.party_id=p.id
    JOIN json_each(t.history_json) h
    WHERE t.service_shift_id=? AND p.departed_at IS NULL
      AND t.activity_id IN ('server-contextual-greeting','server-seat-order')
      AND json_type(h.value,'$.order')='object'
    ORDER BY orderedAt,t.rowid,h.key`).all(shiftId);
  const history=rows.map(row=>{
    const {destination,tableNumber,label,quantity,modifier,seat}=JSON.parse(String(row.entry)) as OrderLine & {destination?:string,tableNumber?:number};
    const writtenElsewhere=destination && !String(row.tables).split("+").includes("T"+tableNumber);
    return {label,quantity,...(seat?{seat}:{}),...(modifier?{modifier}:{}),tableObjectId:writtenElsewhere?destination:String(row.original),orderedAt:Number(row.orderedAt)};
  });
  // The primary drink already belongs to the confirmed conversation.
  // Extras use the order time of the original glass, including remakes.
  const rounds=db.prepare(`SELECT b.ordered_at,pt.object_id,b.seat,json_extract(b.recipe,'$.label') AS label
    FROM bar_glasses b JOIN parties p ON p.id=b.party_id JOIN party_tables pt ON pt.party_id=p.id
    LEFT JOIN service_tasks src ON src.id=b.source
    WHERE b.shift_id=? AND b.status<>'void' AND p.departed_at IS NULL AND p.state<>'walked-out'
      AND (b.source IS NULL OR json_extract(src.context_json,'$.barExtra')=1)
    ORDER BY b.ordered_at,b.rowid`).all(shiftId);
  for(const glass of rounds)history.push({label:String(glass.label),quantity:1,modifier:"Seat "+glass.seat,
    tableObjectId:String(glass.object_id),orderedAt:Number(glass.ordered_at)});
  return rounds.length?history.sort((a,b)=>a.orderedAt-b.orderedAt):history;
}
