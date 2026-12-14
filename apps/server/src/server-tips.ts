import {transaction} from "./database.js";
import type {Database,Snapshot} from "./types.js";

// The last step on the opening conversation is the drink order. Its
// accepted author owns the check, even across handoffs and duty changes.
type Lead={workerId:string;name:string};
export function tipRecipient(db:Database,party:string){
  return leadServers(db,[party]).get(party);
}

function leadServers(db:Database,ids:string[]) {
  const results=new Map<string,Lead>();
  if(!ids.length)return results;
  // Older visits without an opening drink ticket start with a seat order.
  // Pick the order before checking the author. An NPC or a diner's own
  // account cannot pass the gratuity on to a worker who came along later.
  const rows=db.prepare(`
    WITH orders AS (
      SELECT party_id, json_extract(history_json,'$[#-1]') step,
        ROW_NUMBER() OVER (PARTITION BY party_id ORDER BY activity_id='server-contextual-greeting' DESC,created_at,rowid) seq
      FROM service_tasks
      WHERE party_id IN (SELECT value FROM json_each(?)) AND state='completed'
        AND activity_id IN ('server-contextual-greeting','server-seat-order')
        AND NOT coalesce(json_extract(context_json,'$.practice'),0)
        AND coalesce(json_extract(context_json,'$.guestChallenge'),0)=0
        AND json_extract(context_json,'$.reorderStage') IS NULL
        AND coalesce(json_extract(context_json,'$.part'),'')<>'refill'
        AND (activity_id<>'server-contextual-greeting' OR json_array_length(history_json)>=2)
    )
    SELECT o.party_id AS party,coalesce(worker.id,json_extract(step,'$.npcId')) workerId,
      coalesce(worker.name,json_extract(step,'$.npcName')) name
    FROM orders o JOIN parties p ON p.id=o.party_id
    LEFT JOIN characters worker ON worker.id=json_extract(step,'$.characterId')
    LEFT JOIN characters guest ON guest.id=p.guest_character_id
    WHERE seq=1 AND (json_extract(step,'$.npcId') IS NOT NULL OR
      (worker.id IS NOT NULL AND worker.account_id IS NOT guest.account_id AND NOT coalesce(json_extract(step,'$.npc'),0)))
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
export function tipRecipients(db:Database,frame:Snapshot) {
  let leads=byFrame.get(frame);
  if(!leads){
    leads=leadServers(db,frame.parties.map(p=>String(p.id)));
    byFrame.set(frame,leads);
  }
  return leads;
}
export function labelServerTickets(db:Database,frame:Snapshot,view:Snapshot) {
  const tickets=view.tasks.filter(t=>t.ownerRoleId==="server" && t.partyId);
  if(!tickets.length)return;
  const leads=tipRecipients(db,frame);
  for(const task of tickets){
    const lead=leads.get(String(task.partyId));
    task.context={...task.context as object,assignedServerId:lead?.workerId??null,serverName:lead?.name??null};
  }
  // The host's seating assignment stays separate from the tip leader.
  for(const task of tickets){
    if(task.activityId!=="server-contextual-greeting" || task.state!=="open" ||
      task.claimedByCharacterId || (task.context as any).guestChallenge)continue;
    const seat=view.hostStand?.tables.find(t=>t.partyId===task.partyId);
    if(seat?.serverId && !seat.greeterId)
      task.context={...task.context as object,suggestedServerId:seat.serverId,suggestedName:seat.serverName};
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

export function gratuity(check:number,service:number,food:number,friendly=false){
  const experience=.75*service+.25*food;
  const percent=friendly?30:Math.max(0,Math.min(20,Math.round((experience-1)*5)));
  return {percent,amount:Math.round(check*percent/100)};
}

export function payServerTip(db:Database,partyId:string) {
  const worker=tipRecipient(db,partyId)?.workerId;
  if(!worker || worker.startsWith("npc/"))return;
  const party=db.prepare(`
    SELECT p.service_shift_id AS shiftId,(p.party_kind='npc' AND p.special_guest='friend') AS friendly,
      COALESCE(json_extract(v.dimensions_json,'$.service'),v.rating) AS service,
      json_extract(v.dimensions_json,'$.food') AS food
    FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN restaurant_reviews v ON v.party_id=p.id AND v.restaurant_id=s.restaurant_id
    WHERE p.id=? AND p.state='departed' AND p.departed_at IS NOT NULL`).get(partyId);
  if(!party)return;
  const check=checkCents(db,partyId);
  const {percent,amount}=gratuity(check,Number(party.service),Number(party.food??party.service),!!party.friendly);
  // The party is the idempotency key. Guest tips are separate from house
  // sales and from any amount the guest spent to increase the difficulty.
  transaction(db,()=>{
    const credit=db.prepare(`INSERT INTO server_tips
      (party_id,shift_id,character_id,check_cents,percent,tip_cents,created_at)
      VALUES (?,?,?,?,?,?,?) ON CONFLICT(party_id) DO NOTHING`)
      .run(partyId,party.shiftId!,worker,check,percent,amount,Date.now());
    if(!credit.changes || !amount)return;
    const working=db.prepare(`SELECT 1 FROM shift_presences WHERE service_shift_id=? AND character_id=?
      AND kind='employee' AND left_at IS NULL`).get(party.shiftId!,worker);
    if(working)db.prepare(`INSERT INTO shift_work(shift_id,character_id,pending_tips) VALUES(?,?,?)
      ON CONFLICT(shift_id,character_id) DO UPDATE SET pending_tips=pending_tips+excluded.pending_tips`)
      .run(party.shiftId!,worker,amount);
    // A visit may finish after the server has gone home.
    else db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(amount,worker);
  });
}

export function serverTips(db:Database,shiftId:string,characterId:string) {
  const totals=db.prepare(`SELECT COUNT(*) AS tables,COALESCE(SUM(tip_cents),0) AS tipCents
    FROM server_tips WHERE shift_id=? AND character_id=?`).get(shiftId,characterId)!;
  return {tables:Number(totals.tables),tipCents:Number(totals.tipCents)};
}
