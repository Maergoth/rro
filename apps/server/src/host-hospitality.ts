import {randomInt} from "node:crypto";
import type {ContentRegistry} from "./content.js";
import {counterId} from "./dining-tables.js";
import {joinRows,refreshTables,seatParty,type Seating} from "./host-service.js";
import {getLayout} from "./layout-service.js";
import {blockedTables} from "./table-blocks.js";
import {ApiError,type Database} from "./types.js";

// Only the shuffled responses travel with the seating challenge. Keep the
// key here, outside the public context and the shared shift snapshot.
const questions=[
  ["We’ve never been here. Who takes our order?",
    "Your server will meet you at the table.","Order at the host stand.","Take your menus up to the pass."],
  ["We’d like a table that’s still being wiped. Can we sit there now?",
    "Let me find a clean table for you.","Sit while the host finishes wiping.","I’ll have you wipe the table yourselves."],
  ["I’ve got a food allergy. Can you promise this dish is safe?",
    "Let’s check with the kitchen before you order.","Every dish is safe for everyone.","Picking the garnish off should be enough."],
  ["What if I need another drink during dinner?",
    "Ask your server when they check on you.","Help yourself at the drinks station.","Bring your glass to the kitchen."],
  ["Do we share a menu?",
    "Everyone gets a menu when we sit down.","Only the first guest gets a menu.","You’ll find one in the kitchen."],
  ["Can we use a table with a blocked sign?",
    "I’ll check which tables are open for you.","Move the sign to any other table.","Go ahead and push two tables together."],
  ["Do we pick our own table?",
    "I’ll lead you to an available table.","Sit anywhere, even if it’s reserved.","Wait for the cook to seat you."],
] as const;
export type HostQuestion={prompt:string;answers:string[];until:number};
export type MoveOffer={table:string;code:number;reason:string};
type Context=Record<string,unknown>;

// Draw once on the first claim. Reopening the ticket keeps both the
// original choices and the server deadline, including after a disconnect.
export function guestQuestion(context:Context,plan:Seating,now:number,draw?:number){
  const previous=(context.seating as Seating).question;
  if(context.askedGuest){
    if(previous && previous.until>now)plan.question=previous;
    return;
  }
  context.askedGuest=true;
  const entry=questions[draw??randomInt(questions.length+2)];
  if(!entry)return;
  const [prompt,...answers]=entry;
  for(let i=answers.length-1;i>0;i--){
    const other=randomInt(i+1);
    [answers[i],answers[other]]=[answers[other]!,answers[i]!];
  }
  plan.question={prompt,answers,until:now+12_000};
}

export function answerGuest(context:Context,plan:Seating,choice:unknown,now:number){
  const q=plan.question;
  const answer=q && questions.find(row=>row[0]===q.prompt)?.[1];
  if(!q || !answer)throw new ApiError(409,"This party has no unanswered question.");
  if(typeof choice!=="number" || !Number.isSafeInteger(choice) || choice< -1 || choice>=q.answers.length)
    throw new ApiError(400,"Choose one of the replies.");
  const late=now>=q.until || choice===-1;
  const correct=!late && q.answers[choice]===answer;
  delete plan.question;
  context.hospitality=correct?4:late?0:-3;
  return {answered:true,correct,late,answer};
}

// A party notices conditions before anyone sits down. A particularly
// discerning guest can also ask for a quieter spot away from the door.
// A complaint is only useful if there is a genuinely better free table.
export function moveOffer(db:Database,reg:ContentRegistry,shift:string,house:string,party:string,plan:Seating,requested?:number){
  const guest=db.prepare(`SELECT g.standards,g.attention_roll FROM guest_standards g
    JOIN parties p ON p.id=g.party_id WHERE p.id=? AND p.service_shift_id=? AND p.state='waiting'
      AND p.departed_at IS NULL AND p.party_kind='npc' AND p.special_guest<>'friend'
      AND g.standards>=62 AND g.attention_roll<g.standards
    ORDER BY g.standards DESC LIMIT 1`).get(party,shift);
  if(!guest)return;
  // The host may have changed the provisional booking while at the stand.
  // refreshTables always expects its first option to be the reservation.
  const booked=plan.choices?.find(c=>c.table===plan.table);
  if(!booked)return;
  const fresh=refreshTables(db,reg,shift,house,{...plan,choices:[booked]});
  const current=fresh.choices![0]!;
  if(!current.dirty && Number(guest.standards)<78)return;
  const occupied=new Set(current.members?.map(m=>counterId(m.tableObjectId))??[counterId(current.object)]);
  const blocked=blockedTables(db,shift);
  const tables=fresh.choices!.slice(1).filter(c=>!c.dirty && c.code!==undefined && (requested===undefined || c.code===requested) &&
    c.members?.every(m=>!blocked.has(m.tableObjectId) && !occupied.has(counterId(m.tableObjectId))));
  if(!tables.length)return;
  let reason="Could we move to a clean table? There are crumbs on these seats.";
  if(current.dirtyTable)reason="There’s still food on this table. Could we sit somewhere clean?";
  if(!current.dirty){
    const layout=getLayout(db,reg,house,false);
    const door=layout.entrance as {x:number;y:number}|undefined;
    if(!door)return;
    const points=new Map((layout.objects as {id:string;x:number;y:number;level?:number}[]).map(o=>[o.id,o]));
    function distance(table:typeof current){
      return Math.min(...(table.members??[]).map(m=>{
        const at=points.get(counterId(m.tableObjectId));
        return at?Math.hypot(at.x-door!.x,at.y-door!.y,(at.level??0)*6):0;
      }));
    }
    tables.sort((a,b)=>distance(b)-distance(a));
    if(distance(tables[0]!)<distance(current)+3)return;
    reason="It’s a bit busy by the door. Could we sit farther from the entrance?";
  }
  const pick=tables[0]!;
  const offer:MoveOffer={table:pick.table,code:pick.code!,reason};
  return {offer,fresh};
}

// Run inside the action transaction. The normal reservation path checks
// size, accessibility, training seats, other parties and active wipe jobs.
export function moveGuests(db:Database,reg:ContentRegistry,shift:string,house:string,party:string,
  context:Context,plan:Seating,code:unknown,now:number){
  const request=plan.move;
  if(!request || code!==request.code || context.moved)throw new ApiError(409,"Choose the table the guests requested.");
  const updated=moveOffer(db,reg,shift,house,party,plan,request.code);
  delete plan.move;
  if(!updated || updated.offer.code!==code || updated.offer.table!==request.table)return false;
  const {fresh}=updated;
  seatParty(db,reg,shift,house,party,fresh,[code,...Array.from({length:plan.guests},(_,i)=>i)]);
  db.prepare("DELETE FROM party_table_slides WHERE party_id=?").run(party);
  if(fresh.table.includes("+"))joinRows(db,reg,party,shift);
  context.seating=fresh;
  context.moved=true;
  context.hospitality=Number(context.hospitality??0)+5;
  context.escort={ledAt:now,table:fresh.table,menus:[]};
  return true;
}

export function hostWipe(role:string,context:Context){
  return role==="host-busser" && /^(chairs|table):/.test(String(context.surface??""));
}
