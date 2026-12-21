import {prepareOnce} from "./statements.js";
import {transaction} from "./database.js";
import {creditShiftIncome} from "./housing.js";
import type {Database,Snapshot} from "./types.js";

// The first greeting owns the tip immediately, including while the guests
// are reading menus. The planned section and later helpers are independent.
type Lead={workerId:string;name:string};
export function tipRecipient(db:Database,party:string){
  return leadServers(db,[party]).get(party);
}

const readLeadServers=prepareOnce(`
    WITH greeted AS (
      SELECT h.party_id,h.greeter_id,h.greeter_name FROM host_rotation h
      WHERE h.party_id IN (SELECT value FROM json_each(?)) AND h.greeter_id IS NOT NULL
    ), orders AS (
      SELECT party_id, json_extract(history_json,'$[#-1]') step,
        ROW_NUMBER() OVER (PARTITION BY party_id ORDER BY activity_id='server-contextual-greeting' DESC,created_at,rowid) seq
      FROM service_tasks
      WHERE party_id IN (SELECT value FROM json_each(?)) AND state='completed'
        AND party_id NOT IN (SELECT party_id FROM greeted)
        AND activity_id IN ('server-contextual-greeting','server-seat-order')
        AND NOT coalesce(json_extract(context_json,'$.practice'),0)
        AND coalesce(json_extract(context_json,'$.guestChallenge'),0)=0
        AND json_extract(context_json,'$.reorderStage') IS NULL
        AND coalesce(json_extract(context_json,'$.part'),'')<>'refill'
        AND (activity_id<>'server-contextual-greeting' OR json_array_length(history_json)>=2)
    )
    SELECT g.party_id AS party,g.greeter_id workerId,coalesce(worker.name,g.greeter_name) name
    FROM greeted g JOIN parties p ON p.id=g.party_id
    LEFT JOIN characters worker ON worker.id=g.greeter_id
    LEFT JOIN characters guest ON guest.id=p.guest_character_id
    WHERE g.greeter_id LIKE 'npc/%' OR (worker.id IS NOT NULL AND worker.account_id IS NOT guest.account_id
      AND NOT EXISTS(SELECT 1 FROM dining_seats d JOIN characters c ON c.id=d.character_id
        WHERE d.party_id=g.party_id AND c.account_id=worker.account_id))
    UNION ALL
    SELECT o.party_id AS party,coalesce(worker.id,json_extract(step,'$.npcId')) workerId,
      coalesce(worker.name,json_extract(step,'$.npcName')) name
    FROM orders o JOIN parties p ON p.id=o.party_id
    LEFT JOIN characters worker ON worker.id=coalesce(json_extract(step,'$.order.takenBy'),json_extract(step,'$.characterId'))
    LEFT JOIN characters guest ON guest.id=p.guest_character_id
    WHERE seq=1 AND ((json_extract(step,'$.npcId') IS NOT NULL AND json_extract(step,'$.order.takenBy') IS NULL) OR
      (worker.id IS NOT NULL AND worker.account_id IS NOT guest.account_id AND
        NOT EXISTS(SELECT 1 FROM dining_seats d JOIN characters c ON c.id=d.character_id
          WHERE d.party_id=o.party_id AND c.account_id=worker.account_id) AND
        (json_extract(step,'$.order.takenBy') IS NOT NULL OR NOT coalesce(json_extract(step,'$.npc'),0))))
    `);

function leadServers(db:Database,ids:string[]) {
  const results=new Map<string,Lead>();
  if(!ids.length)return results;
  // Old saves without a greeting receipt retain their original order credit.
  // A self-visit or deleted greeter must never fall through to a later helper.
  const rows=readLeadServers(db).all(JSON.stringify(ids),JSON.stringify(ids));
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
export function labelServerTickets(db:Database,frame:Snapshot,view:Snapshot,recipients=()=>tipRecipients(db,frame)) {
  const tickets=view.tasks.filter(t=>t.ownerRoleId==="server" && t.partyId);
  if(!tickets.length)return;
  const leads=recipients();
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

const paidReceipts=prepareOnce(`SELECT t.party_id,t.character_id,t.check_cents,t.percent,t.tip_cents,c.name
    FROM server_tips t JOIN characters c ON c.id=t.character_id
    WHERE t.shift_id=? AND t.party_id IN (SELECT value FROM json_each(?))`);
const shiftTips=prepareOnce(`SELECT COUNT(*) AS tables,COALESCE(SUM(tip_cents),0) AS tipCents
    FROM server_tips WHERE shift_id=? AND character_id=?`);

// A helper can see who earned credit. Only the recipient sees the bill
// and gratuity. Key by visit, since another party may now occupy the table.
export function tipReceipts(db:Database,shift:string,worker:string,ids:string[]) {
  type Receipt={name:string}|{checkCents:number;percent:number;tipCents:number};
  const receipts=new Map<string,Receipt>();
  if(!ids.length)return receipts;
  const rows=paidReceipts(db).all(shift,JSON.stringify(ids));
  for(const r of rows)receipts.set("server/"+r.party_id,r.character_id===worker
    ? {checkCents:Number(r.check_cents),percent:Number(r.percent),tipCents:Number(r.tip_cents)}
    : {name:String(r.name)});
  return receipts;
}

import {checkCents,paidCheckCents} from "./pos-checks.js";
import {webEffects} from "./web-talents.js";
export {checkCents};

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
    WHERE p.id=? AND p.state='departed' AND p.departed_at IS NOT NULL AND s.service_mode<>'training'`).get(partyId);
  if(!party)return;
  const check=paidCheckCents(db,partyId);
  if(check===undefined)return;
  const {percent,amount:base}=gratuity(check,Number(party.service),Number(party.food??party.service),!!party.friendly);
  // Preserve the guest's percentage. Apply the employee's bonus only to their receipt.
  const amount=Math.round(base*(100+webEffects(db,worker).tips)/100);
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
    else creditShiftIncome(db,worker,amount);
  });
}

export function serverTips(db:Database,shiftId:string,characterId:string) {
  const totals=shiftTips(db).get(shiftId,characterId)!;
  return {tables:Number(totals.tables),tipCents:Number(totals.tipCents)};
}
