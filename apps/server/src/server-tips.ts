import {transaction} from "./database.js";
import type {Database,Snapshot} from "./types.js";

// Use the completed visit's step history. The final claimant can be a
// different worker, and the original server may have clocked out or swapped
// roles before the guests leave. Legacy steps lack an explicit duty.
type Lead={workerId:string;name:string};
function leadServers(db:Database,ids:string[]) {
  const results=new Map<string,Lead>();
  if(!ids.length)return results;
  // The same ranking drives the live handoff and the single final payout.
  // Limit the query to the supplied visits, even late in a multi-hour shift.
  const rows=db.prepare(`
    SELECT t.party_id AS party,worker.id AS workerId,worker.name
    FROM service_tasks t
      JOIN parties p ON p.id=t.party_id AND p.service_shift_id=t.service_shift_id
      JOIN json_each(t.history_json) step
      JOIN characters worker ON worker.id=json_extract(step.value,'$.characterId')
      LEFT JOIN characters guest ON guest.id=p.guest_character_id
    WHERE t.party_id IN (SELECT value FROM json_each(?)) AND t.state='completed' AND t.owner_role_id='server'
      AND worker.account_id IS NOT guest.account_id
      AND NOT COALESCE(json_extract(step.value,'$.npc'),0)
      AND (json_extract(step.value,'$.dutyRoleId')='server'
        OR (json_extract(step.value,'$.dutyRoleId') IS NULL AND NOT COALESCE(json_extract(step.value,'$.offRole'),0)))
    GROUP BY t.party_id,worker.id
    ORDER BY t.party_id,COUNT(*) DESC, SUM(json_extract(step.value,'$.score')) DESC,
      MIN(COALESCE(json_extract(step.value,'$.at'),t.completed_at,t.created_at)),worker.id
    `).all(JSON.stringify(ids));
  for(const row of rows){
    const party=String(row.party);
    if(!results.has(party))results.set(party,{workerId:String(row.workerId),name:String(row.name)});
  }
  return results;
}

// Each shift frame may be distributed to several workers. Cache the names
// per snapshot only. Never annotate the shared frame or restore hidden calls.
const byFrame=new WeakMap<Snapshot,Map<string,Lead>>();
export function labelServerTickets(db:Database,frame:Snapshot,view:Snapshot) {
  const tickets=view.tasks.filter(t=>t.ownerRoleId==="server" && t.partyId);
  if(!tickets.length)return;
  let leads=byFrame.get(frame);
  if(!leads){
    leads=leadServers(db,frame.parties.map(p=>String(p.id)));
    byFrame.set(frame,leads);
  }
  for(const task of tickets){
    const lead=leads.get(String(task.partyId));
    task.context={...task.context as object,assignedServerId:lead?.workerId??null,serverName:lead?.name??null};
  }
  // A Host recommendation is distinct from tip credit. Only suggest open
  // greetings, and use visible work so no unsensed call changes the hint.
  const arrivals=tickets.filter(t=>t.activityId==="server-contextual-greeting" && t.state==="open"
    && !t.claimedByCharacterId && !leads.has(String(t.partyId)) && !(t.context as any).guestChallenge);
  if(!arrivals.length)return;
  const servers=view.presences.filter(p=>p.kind==="employee" && p.roleId==="server"
    && !view.trainingTables.some(t=>t.characterId===p.characterId));
  if(servers.length<2)return;
  const available=servers.filter(p=>!view.tasks.some(t=>t.claimedByCharacterId===p.characterId))
    .map(p=>({id:String(p.characterId),name:String(p.name),
      tables:[...leads.values()].filter(l=>l.workerId===p.characterId).length}))
    .sort((a,b)=>a.tables-b.tables || a.id.localeCompare(b.id));
  for(const task of arrivals){
    if(!available.length)break;
    const tied=available.filter(p=>p.tables===available[0]!.tables).length;
    // Alternate ties by arrival time. A later frame alone never changes it.
    const index=Math.floor(Number(task.createdAt)/1000)%tied;
    const pick=available.splice(index,1)[0]!;
    task.context={...task.context as object,suggestedServerId:pick.id,suggestedName:pick.name};
  }
}

// A helper can see who earned credit. Only the recipient sees the bill
// and gratuity. Key by visit, since another party may now occupy the table.
export function tipReceipts(db:Database,shift:string,worker:string,ids:string[]) {
  type Receipt={name:string}|{checkCents:number;percent:number;tipCents:number};
  const receipts=new Map<string,Receipt>();
  if(!ids.length)return receipts;
  const rows=db.prepare(`SELECT t.party_id,t.character_id,t.check_cents,t.percent,t.tip_cents,c.name
    FROM server_tips t JOIN characters c ON c.id=t.character_id
    WHERE t.shift_id=? AND t.party_id IN (SELECT value FROM json_each(?))`).all(shift,JSON.stringify(ids));
  for(const r of rows)receipts.set("server/"+r.party_id,r.character_id===worker
    ? {checkCents:Number(r.check_cents),percent:Number(r.percent),tipCents:Number(r.tip_cents)}
    : {name:String(r.name)});
  return receipts;
}

// The check uses the same regional base price per diner as settlement.
// A paid plate or extra course contributes once, only when actually sold.
// Difficulty fees never count. Use the same total on the check presenter
// and at departure, after outstanding extra courses have been resolved.
export function checkCents(db:Database,partyId:string) {
  // Guests who stop after a starter owe no automatic dinner cover.
  const v=db.prepare(`SELECT p.size,o.quantity,v.lines_json FROM dining_visits v JOIN parties p ON p.id=v.party_id
    JOIN party_orders o ON o.party_id=p.id WHERE v.party_id=?`).get(partyId);
  if(v && (v.size===1 || v.quantity===0)){
    const lines=JSON.parse(String(v.lines_json)) as {priceCents:number,delivered:boolean}[];
    return lines.reduce((n,line)=>n+(line.delivered?line.priceCents:0),0);
  }
  const party=db.prepare(`
    SELECT p.size,r.demand,
      COALESCE((SELECT price_delta FROM party_orders WHERE party_id=p.id),0) AS priceChange,
      COALESCE((SELECT SUM(json_extract(t.context_json,'$.orderCents'))
        FROM service_tasks t WHERE t.party_id=p.id AND t.state='completed'
        AND json_extract(t.context_json,'$.servedOrder')=1),0) AS extras
    FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN restaurants h ON h.id=s.restaurant_id JOIN regions r ON r.id=h.region_id
    WHERE p.id=?`).get(partyId)!;
  return Math.round(Number(party.size)*(1700+11*Number(party.demand)+Number(party.priceChange))+Number(party.extras));
}

export function payServerTip(db:Database,partyId:string) {
  const worker=leadServers(db,[partyId]).get(partyId)?.workerId;
  if(!worker)return;
  const party=db.prepare(`
    SELECT p.service_shift_id AS shiftId,(p.party_kind='npc' AND p.special_guest='friend') AS friendly,
      COALESCE(json_extract(v.dimensions_json,'$.service'),v.rating) AS service,
      json_extract(v.dimensions_json,'$.food') AS food
    FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN restaurant_reviews v ON v.party_id=p.id AND v.restaurant_id=s.restaurant_id
    WHERE p.id=? AND p.state='departed' AND p.departed_at IS NOT NULL`).get(partyId);
  if(!party)return;
  const check=checkCents(db,partyId);
  const experience=.75*Number(party.service)+.25*Number(party.food??party.service);
  const percent=party.friendly?30:Math.max(0,Math.min(20,Math.round((experience-1)*5)));
  const amount=Math.round(check*percent/100);
  // The party is the idempotency key. Guest tips are separate from house
  // sales and from any amount the guest spent to increase the difficulty.
  transaction(db,()=>{
    const credit=db.prepare(`INSERT INTO server_tips
      (party_id,shift_id,character_id,check_cents,percent,tip_cents,created_at)
      VALUES (?,?,?,?,?,?,?) ON CONFLICT(party_id) DO NOTHING`)
      .run(partyId,party.shiftId!,worker,check,percent,amount,Date.now());
    if(credit.changes && amount)db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(amount,worker);
  });
}

export function serverTips(db:Database,shiftId:string,characterId:string) {
  const totals=db.prepare(`SELECT COUNT(*) AS tables,COALESCE(SUM(tip_cents),0) AS tipCents
    FROM server_tips WHERE shift_id=? AND character_id=?`).get(shiftId,characterId)!;
  return {tables:Number(totals.tables),tipCents:Number(totals.tipCents)};
}
