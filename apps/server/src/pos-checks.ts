import {ApiError,type Database} from "./types.js";
import {transaction} from "./database.js";
import {groupedChecks} from "./split-checks.js";
import {prepareOnce} from "./statements.js";
import type {VisitItem} from "./visit-menu.js";

type CheckItem={
  label:string;modifier?:string;quantity:number;totalCents?:number;unitCents?:number;
  posEntry?:boolean;slot?:string;seat?:number;openingDrink?:boolean;refunded?:boolean;shared?:boolean;
};
type Charge=CheckItem & {lineId:string;origin:string;sourceSeat?:number;revision:number;totalCents:number};
type Glass=Charge & {seat:number};
type Allocation={entries:Charge[];barLines:Glass[];itemized:boolean;refund:number};

function individual(line:CheckItem,seats=Number.MAX_SAFE_INTEGER){
  return !line.shared && (line.quantity===1 || ("revision" in line && Number(line.revision)>0)) &&
    Number.isSafeInteger(line.seat) && line.seat!>0 && line.seat!<=seats;
}

// Keep the quoted price on the original ticket across recooks and tray
// handoffs. A later POS entry can turn an NPC tab into an itemized check.
export function creditRefusedOrder(db:Database,party:string,c:Record<string,any>,drink:boolean,seats:number[]){
  const part=drink?(c.part==="refill" || c.refillSeat!=null?"refill":"drink"):
    c.tomato?"starter":c.part??"main";
  const entry=c.openingRound
    ?db.prepare(`SELECT id,history_json FROM service_tasks WHERE party_id=?
      AND activity_id='server-contextual-greeting' AND state='completed' LIMIT 1`).get(party)
    :db.prepare(`SELECT id,history_json FROM service_tasks t
      WHERE t.party_id=? AND t.activity_id=?
        AND (?='drink' OR COALESCE(json_extract(t.context_json,'$.part'),'main')=?)
        AND json_extract(t.context_json,'$.calledAt') IS ?
        AND json_extract(t.context_json,'$.dinnerTray') IS ?
        AND (json_extract(t.context_json,'$.refillSeat') IS ? OR ? IN (SELECT value FROM json_each(t.context_json,'$.refillSeats')))
        AND EXISTS (SELECT 1 FROM json_each(t.history_json) h WHERE json_type(h.value,'$.order')='object')
      ORDER BY t.rowid DESC LIMIT 1`).get(party,part==="drink"?"server-contextual-greeting":"server-seat-order",
        part,part,c.requestSeat?null:c.calledAt??null,part==="main"?c.sourceDinnerTray??c.dinnerTray??null:null,
        part==="refill"?c.refillSeat??null:null,part==="refill"?c.refillSeat??null:null);
  if(!entry)return;
  const history=JSON.parse(String(entry.history_json)) as {order?:CheckItem}[];
  const lines=history.flatMap(({order})=>order && (!c.openingRound || order.openingDrink)?[order]:[]);
  const total=lines.reduce((n,l)=>n+(l.totalCents??0),0);
  const bySeat=lines.some(l=>individual(l));
  let credit=0;
  if(bySeat){
    for(const line of lines){
      if(line.refunded || !seats.includes(line.seat!) || !individual(line))continue;
      line.refunded=true;
      credit+=line.totalCents??0;
    }
  }else{
    // Older tickets have one quantity for the entire tray. Their speaker
    // is not the owner of the whole charge.
    const unit=lines.find(l=>Number(l.unitCents)>0)?.unitCents??0;
    credit=seats.length*unit;
  }
  db.prepare(`UPDATE service_tasks SET history_json=?,context_json=json_set(context_json,'$.posRefundCents',
      MIN(?,COALESCE(json_extract(context_json,'$.posRefundCents'),0)+?)) WHERE id=?`)
    .run(JSON.stringify(history),total,credit,entry.id!);
}

type VisitLine=Pick<VisitItem,"course"|"slot"|"label"|"priceCents">&{seat?:number,delivered:boolean,refunded?:boolean};
const companionOrder=prepareOnce(`SELECT o.guest_voice->'trays' AS trays,v.menu_json,
  (SELECT json_group_array(json_array(t.context_json->>'dinnerTray',t.context_json->'replacing'))
    FROM service_tasks t WHERE t.party_id=o.party_id AND t.context_json->>'dinnerTray'>1
    AND t.activity_id='server-delivery-seat-match' AND t.state='completed'
    AND NOT COALESCE(t.context_json->>'spilled',0) AND NOT COALESCE(t.context_json->>'refused',0)) AS delivered
  FROM party_orders o JOIN dining_visits v ON v.party_id=o.party_id WHERE o.party_id=?`);

// Invited players each have private menu lines. On a solo visit with NPC
// companions, only seat one prepays. The remaining seats have their own
// dinner trays and use the same frozen menu quote as the visiting player.
export function visitSeatItems(db:Database,party:string,size:number,lines:VisitLine[]){
  const items=lines.filter(l=>l.delivered && !l.refunded)
    .map(l=>({seat:l.seat??1,label:l.label,totalCents:l.priceCents,quantity:1,course:l.course}));
  if(size>1 && lines.some(l=>!l.seat && l.course==="main")){
    const row=companionOrder(db).get(party);
    if(row?.trays){
      const menu=JSON.parse(String(row.menu_json)) as VisitItem[];
      const trays=JSON.parse(String(row.trays)) as {menuId:string,places:{index:number}[]}[];
      const delivered=JSON.parse(String(row.delivered)) as [number,number[]|null][];
      for(const [index,tray] of trays.entries()){
        if(!index)continue;
        const meal=menu.find(m=>m.course==="main" && m.slot===tray.menuId);
        if(!meal)continue;
        for(const [i,place] of tray.places.entries()){
          // A partial remake retains the plate numbers of the original tray.
          if(delivered.some(([n,plates])=>n===index+1 && (!plates || plates.includes(i+1))))
            items.push({seat:place.index+1,label:meal.label,totalCents:meal.priceCents,quantity:1,course:"main"});
        }
      }
    }
  }
  return items;
}

// Never multiply a check by the number of joined tables.
// Only confirmed entries are priced. Spoken lines and drafts stay off the bill.
function checks(db:Database,scope:"party"|"open"|"closed"|"settled",id:string) {
  const where=scope==="party" || scope==="settled"?"p.id=?":scope==="open"?
    "p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'":
    "p.service_shift_id=? AND p.departed_at IS NOT NULL";
  const rows=db.prepare(`WITH requested AS MATERIALIZED (SELECT id FROM parties p WHERE ${where}),
    selected AS MATERIALIZED (
      SELECT p.id,p.size,p.created_at,p.table_label,coalesce(o.price_delta,0) price,
        r.demand,v.lines_json,p.id IN requested AS requested,
        (SELECT json_group_object(m.line_id,json_array(m.billed,m.seat,m.revision))
          FROM pos_line_moves m WHERE m.origin=p.id) moves
      FROM parties p JOIN service_shifts s ON s.id=p.service_shift_id
      JOIN restaurants h ON h.id=s.restaurant_id JOIN regions r ON r.id=h.region_id
      LEFT JOIN party_orders o ON o.party_id=p.id LEFT JOIN dining_visits v ON v.party_id=p.id
      WHERE p.id IN requested OR p.id IN (SELECT origin FROM pos_line_moves WHERE billed IN requested)
    ), tickets AS (
      SELECT t.id,t.party_id,t.activity_id,t.context_json,t.history_json,t.state FROM selected p
        JOIN service_tasks t ON t.party_id=p.id
    ), items AS (
      SELECT t.party_id,json_group_array(json_set(json_extract(h.value,'$.order'),
        '$.lineId','order:'||t.id||':'||h.key,'$.shared',t.context_json->>'part'='starter')) items
      FROM tickets t JOIN json_each(t.history_json) h
      WHERE t.activity_id IN ('server-contextual-greeting','server-seat-order')
        AND json_type(h.value,'$.order')='object'
      GROUP BY t.party_id
    ), sales AS (
      SELECT party_id,
       SUM(COALESCE(json_extract(context_json,'$.posRefundCents'),0)) pos_refund,
       SUM(CASE WHEN state='completed' AND json_extract(context_json,'$.servedOrder')=1
        THEN json_extract(context_json,'$.orderCents') ELSE 0 END) extras,
       MAX(activity_id='server-contextual-greeting' AND state='completed') greeted,
       MAX(CASE WHEN activity_id='server-contextual-greeting' AND state='completed' THEN context_json->>'splitAfter' END) split_after,
       MAX(activity_id='server-split-payment' AND state IN ('dining','open','claimed','completed')) settling,
       MAX(activity_id='server-split-payment' AND state IN ('open','claimed')) ready,
       MAX(activity_id='server-split-payment' AND state='claimed') locked,
       MAX(activity_id='server-split-payment' AND state='completed' AND json_extract(context_json,'$.guestChallenge') IS NULL) paid
       FROM tickets GROUP BY party_id
    )
    SELECT p.*,i.items,s.extras,s.pos_refund,s.ready,s.locked,s.paid,s.greeted,s.split_after,s.settling,c.discount_cents,c.percent,c.printed_at,c.printed_cents,
      rec.cost_cents AS recovery,
      (SELECT json_group_array(json_object('lineId','bar:'||b.id,'label',json_extract(b.recipe,'$.label'),'quantity',1,
         'modifier','Seat '||b.seat,'totalCents',b.price,'seat',b.seat)) FROM bar_glasses b
         LEFT JOIN service_tasks round ON round.id=b.source WHERE b.party_id=p.id
         AND (b.source IS NULL OR json_extract(round.context_json,'$.barExtra')=1)
         AND b.status<>'void' AND json_extract(b.recipe,'$.pendingPriceCents') IS NULL AND (b.status='served' OR ?=0)) bar_items,
      COALESCE((SELECT credit_cents FROM checkin_requests WHERE party_id=p.id AND resolved_at IS NOT NULL AND kind='credit'),0) credit,
      (SELECT json_group_array(json_array(seat,credit_cents)) FROM order_refusals
        WHERE party_id=p.id AND credit_cents>0) waivers
    FROM selected p LEFT JOIN items i ON i.party_id=p.id LEFT JOIN sales s ON s.party_id=p.id
    LEFT JOIN service_recoveries rec ON rec.party_id=p.id
    LEFT JOIN pos_checks c ON c.party_id=p.id`).all(id,Number(scope==="closed" || scope==="settled"));
  // Route charges once, independently of the party that ordered the food.
  // A settled source table can still have a charge on a different open check.
  const allocation=new Map<string,Allocation>();
  for(const row of rows)allocation.set(String(row.id),{entries:[],barLines:[],itemized:false,refund:0});
  for(const row of rows){
    const origin=String(row.id),source=allocation.get(origin)!;
    const moves=JSON.parse(String(row.moves)) as Record<string,[string,number,number]>;
    const items=JSON.parse(String(row.items??"[]")) as Charge[];
    source.itemized=!row.lines_json && items.some(l=>l.posEntry||l.openingDrink) && items.every(l=>Number.isSafeInteger(l.totalCents));
    if(source.itemized)source.refund+=Number(row.pos_refund);
    function send(line:Charge,glass:boolean){
      const move=moves[line.lineId];
      const target=move?allocation.get(move[0]):source;
      if(move && line.refunded)source.refund-=line.totalCents;
      if(!target)return;
      line.origin=origin;
      if(line.seat!==undefined)line.sourceSeat=line.seat;
      line.revision=move?.[2]??0;
      if(move){
        line.seat=move[1];
        line.shared=false;
        if(glass)line.modifier="Seat "+line.seat;
        if(line.refunded)target.refund+=line.totalCents;
      }
      if(glass)target.barLines.push(line as Glass);
      else target.entries.push(line);
    }
    if(source.itemized)for(const item of items)send(item,false);
    for(const glass of JSON.parse(String(row.bar_items)))send(glass,true);
  }
  return rows.filter(r=>r.requested).map(r=>{
    const {entries,barLines,itemized,refund}=allocation.get(String(r.id))!;
    const visit=!!r.lines_json;
    const visitLines=visit?JSON.parse(String(r.lines_json)) as VisitLine[]:[];
    const visitItems=visit?visitSeatItems(db,String(r.id),Number(r.size),visitLines):[];
    const seatItems=visit?visitItems:
      entries.filter(l=>individual(l,Number(r.size)) && !l.refunded);
    const extras=Number(r.extras??0);
    const cover=Math.round(Number(r.size)*(1700+11*Number(r.demand)+Number(r.price)));
    const barSales=barLines.reduce((sum,line)=>sum+line.totalCents!,0);
    const supplements=entries.reduce((sum,line)=>sum+line.totalCents,itemized?0:extras);
    const gross=(visit?seatItems.reduce((sum,line)=>sum+line.totalCents!,0)
      :cover+supplements)+barSales;
    const posRefund=Math.max(0,Math.min(supplements,refund));
    const waivers=visit?[]:JSON.parse(String(r.waivers)) as [number,number][];
    // The manager already paid for this offer from the treasury. Lower the
    // printed tab and tip basis here without expensing it again at close.
    const recoveryCents=Number(r.recovery??0);
    const credits=Math.min(gross,recoveryCents+(visit?0:Number(r.credit)+posRefund+waivers.reduce((n,[,cents])=>n+cents,0)));
    const subtotal=Math.max(0,gross-credits);
    const discount=Math.min(subtotal,Number(r.discount_cents??0));
    const total=subtotal-discount;
    return {partyId:String(r.id),tableLabel:String(r.table_label),subtotalCents:subtotal,creditCents:credits,
      splitAfter:r.split_after?JSON.parse(String(r.split_after)) as number[]:
        visit && seatItems.some(item=>Number(item.seat)>1)?[1]:undefined,
      discountCents:discount,percent:Number(r.percent??0),totalCents:total,
      printedAt:r.printed_cents===total?Number(r.printed_at):null,locked:!!r.locked,paid:!!r.paid,
      // An employee can inherit a party from an NPC server. Those checks
      // have a cover but may have no handwritten order entries at all.
      ready:!!r.ready,started:!!r.ready || !!r.greeted || itemized || entries.length>0 || visit,itemized,
      canOrderBar:!!r.greeted && !r.settling && !r.lines_json,barSales,recoveryCents,
      guests:Number(r.size),barLines,seatItems,waivers,undiscounted:gross-posRefund,
      visitCovers:visit?visitItems.filter(item=>item.course==="main").length:undefined,
      charges:[...entries,...barLines],
      lines:[...(visit?seatItems:[]),...[...entries,...barLines].map(line=>({
        label:line.label,modifier:line.modifier,quantity:line.quantity,totalCents:line.totalCents,
        ...(individual(line,Number(r.size))?{seat:line.seat}:{shared:true}),...(line.refunded?{refunded:true}:{}),
        ...(!line.refunded?{lineId:line.lineId,revision:line.revision}:{})}))],
      legacyCents:!itemized&&!visit?extras:0,
      coverCents:visit?0:cover,supplements:supplements-posRefund,extras,
      settlement:scope==="settled"?{visit,visitLines,entries,beforeCredits:gross-posRefund}:undefined};
  });
}

export function checkCents(db:Database,party:string){
  return checks(db,"party",party)[0]?.totalCents??0;
}

// The open tab includes unserved well tickets. A gratuity, like a bar
// commission, is based only on items paid for at the end of this visit.
export function paidCheckCents(db:Database,party:string){
  const bill=checks(db,"settled",party)[0];
  return bill?.paid?bill.totalCents:undefined;
}

// Split shared food and covers first. Return a missing cover to its own
// guest, then add the food and drinks that actually made it to each seat.
// Apply house credits and discounts proportionally to the remaining charges.
function paymentAmounts(bill:ReturnType<typeof checks>[number]){
  const {guests,totalCents,undiscounted,barSales}=bill;
  if(guests<2 || !(bill.barLines.length || bill.seatItems.length || bill.waivers.length))return;
  const shared=Math.max(0,undiscounted-barSales-bill.seatItems.reduce((n,line)=>n+line.totalCents!,0));
  const amounts=Array.from({length:guests},(_,i)=>Math.floor(shared/guests)+Number(i<shared%guests));
  for(const [seat,cents] of bill.waivers){
    if(seat>=1 && seat<=guests)amounts[seat-1]=Math.max(0,amounts[seat-1]!-cents);
  }
  for(const {seat,totalCents:price} of bill.barLines)amounts[seat-1]!+=price;
  for(const line of bill.seatItems)amounts[line.seat!-1]!+=line.totalCents!;
  return apportion(totalCents,amounts);
}

export function apportion(totalCents:number,amounts:number[]){
  const gross=amounts.reduce((sum,n)=>sum+n,0);
  if(!gross || gross===totalCents)return amounts;
  const shares=amounts.map(n=>Math.floor(n*totalCents/gross));
  const remaining=totalCents-shares.reduce((sum,n)=>sum+n,0);
  const order=amounts.map((n,i)=>({i,remainder:n*totalCents%gross})).sort((a,b)=>b.remainder-a.remainder);
  for(const {i} of order.slice(0,remaining))shares[i]!++;
  return shares;
}

// Extra rounds are priced per glass. The initial round can instead be
// part of a guest's prepaid meal, individual POS lines or a single charge
// for a whole table. Match only the amounts actually included in that check.
export function paidBarSales(db:Database,party:string){
  // Match the greeter rule for solo and shared dining accounts. Keep their
  // glass in the denominator so a second mixer can't inherit its commission.
  const rows=db.prepare(`SELECT b.id,b.party_id,b.mixer,b.seat,b.source,b.price,
      b.bartender AND (b.mixer LIKE 'npc/%' OR (mixer.id IS NOT NULL AND mixer.account_id IS NOT guest.account_id
        AND NOT EXISTS(SELECT 1 FROM dining_seats d JOIN characters c ON c.id=d.character_id
          WHERE d.party_id=b.party_id AND c.account_id=mixer.account_id))) bartender,
      json_extract(t.context_json,'$.barExtra') extra,json_extract(t.context_json,'$.drinkId') slot,
      CASE WHEN t.state='completed' AND json_extract(t.context_json,'$.servedOrder')=1
        THEN json_extract(t.context_json,'$.orderCents') ELSE 0 END charge,
      COUNT(*) OVER (PARTITION BY b.source) glasses,
      ROW_NUMBER() OVER (PARTITION BY b.source ORDER BY b.seat) n
    FROM bar_glasses b LEFT JOIN service_tasks t ON t.id=b.source
    JOIN parties p ON p.id=b.party_id
    LEFT JOIN characters guest ON guest.id=p.guest_character_id
    LEFT JOIN characters mixer ON mixer.id=b.mixer
    WHERE b.party_id IN (SELECT ? UNION SELECT origin FROM pos_line_moves WHERE billed=?)
      AND b.status='served' ORDER BY b.ordered_at,b.seat,b.rowid`).all(party,party);
  if(!rows.some(row=>row.bartender))return [];
  const bill=checks(db,"settled",party)[0];
  if(!bill?.paid || !bill.totalCents || !bill.settlement)return [];
  const {visit,visitLines,entries,beforeCredits}=bill.settlement;
  const gross=rows.map(row=>{
    if(!row.source || row.extra)return bill.barLines.some(l=>l.lineId==="bar:"+row.id)?Number(row.price):0;
    if(visit){
      const line=visitLines.find(l=>l.course==="drink" && l.slot===row.slot && l.delivered && !l.refunded && (l.seat??1)===row.seat);
      if(!line)return 0;
      line.delivered=false; // Consume this receipt once, including repeated refills.
      return line.priceCents;
    }
    if(bill.itemized || row.party_id!==party){
      const line=entries.find(l=>l.origin===row.party_id && !l.refunded && l.slot===row.slot &&
        (!l.sourceSeat || l.sourceSeat===row.seat) && l.quantity>0);
      if(!line)return 0;
      const amount=Math.round(line.totalCents!/line.quantity);
      line.quantity--;
      line.totalCents!-=amount;
      return amount;
    }
    const total=Number(row.charge??0),count=Number(row.glasses);
    return Math.floor(total/count)+Number(Number(row.n)<=total%count);
  });
  // Direct refusals have already removed their itemized amount. Remaining
  // house credits and discounts reduce the food and drink shares pro rata.
  const bar=gross.reduce((sum,n)=>sum+n,0);
  const paid=apportion(bill.totalCents,[...gross,Math.max(0,beforeCredits-bar)]);
  const totals=new Map<string,number>();
  rows.forEach((row,i)=>{
    if(!row.bartender || !row.mixer || !paid[i])return;
    const worker=String(row.mixer);
    totals.set(worker,(totals.get(worker)??0)+paid[i]!);
  });
  return [...totals].map(([worker,sales])=>({worker,sales}));
}

export function paymentContext(db:Database,party:string,bill=checks(db,"party",party)[0]){
  return {checkCents:bill?.totalCents??0,
    ...(bill?.splitAfter?{splitAfter:bill.splitAfter}:{}),
    checkSeatCents:bill?paymentAmounts(bill)??null:null};
}

// json_patch removes obsolete seat shares when the last extra is voided.
export function refreshPayment(db:Database,party:string,bill?:ReturnType<typeof checks>[number]){
  db.prepare(`UPDATE service_tasks SET context_json=json_patch(context_json,?)
    WHERE party_id=? AND activity_id='server-split-payment' AND state IN ('dining','open','claimed')`)
    .run(JSON.stringify(paymentContext(db,party,bill)),party);
}

type Bill=ReturnType<typeof checks>[number];
function editable(bill:Bill){
  return !bill.locked && !bill.paid && bill.visitCovers===undefined && !bill.percent && !bill.creditCents;
}

export function openChecks(db:Database,shift:string){
  return checks(db,"open",shift).filter(c=>c.started && !c.paid).map(c=>{
    const seatCents=paymentAmounts(c)??Array.from({length:c.guests},(_,i)=>
      Math.floor(c.totalCents/c.guests)+Number(i<c.totalCents%c.guests));
    return {
    partyId:c.partyId,totalCents:c.totalCents,creditCents:c.creditCents,discountCents:c.discountCents,
    percent:c.percent,printedAt:c.printedAt,locked:c.locked,ready:c.ready,lines:c.lines,seatCents,editable:editable(c),
    ...(c.legacyCents?{legacyCents:c.legacyCents}:{}),
    ...(c.splitAfter?{requestedChecks:groupedChecks(c.totalCents,c.guests,c.splitAfter,seatCents)}:{}),
    ...(c.recoveryCents?{recoveryCents:c.recoveryCents}:{}),
    coverCents:c.coverCents,canOrderBar:c.canOrderBar
  }});
}

// The regular cover includes the house entree and drink. Only reconcile
// supplements that weren't already counted through the served-order path.
// Credits are subtracted once by the normal settlement path. Discounts are a
// reduction in sales, never a second withdrawal from the restaurant treasury.
export function posSettlement(db:Database,shift:string){
  let delta=0,visitCovers=0,visitSales=0;
  for(const bill of checks(db,"closed",shift)){
    delta+=bill.barSales-bill.discountCents;
    if(bill.visitCovers===undefined)delta+=bill.supplements-bill.extras;
    if(bill.visitCovers!==undefined){
      // Guests prepay the menu quote. Use their delivered items, including
      // companion plates, instead of estimating sales from party size.
      // The bar and served-order ledgers already include their own sales.
      visitCovers+=bill.visitCovers;
      visitSales+=bill.undiscounted-bill.barSales-bill.extras;
    }
  }
  return {adjustment:Math.round(delta),visitCovers,visitSales};
}

export function posAdjustment(db:Database,shift:string){
  return posSettlement(db,shift).adjustment;
}

function activeBill(db:Database,shift:string,party:string,total:unknown){
  if(!db.prepare(`SELECT 1 FROM parties WHERE id=? AND service_shift_id=?
    AND departed_at IS NULL AND state<>'walked-out'`).get(party,shift))throw new ApiError(409,"This check is closed.");
  const bill=checks(db,"party",party)[0];
  if(!bill?.started || bill.paid)throw new ApiError(409,"This check is closed.");
  if(total!==bill.totalCents)throw new ApiError(409,"Review the updated check.");
  return bill;
}

function moveCharge(db:Database,shift:string,worker:string,payload:Record<string,unknown>,at:number,from:Bill){
  const {lineId,revision,seat}=payload;
  const to=activeBill(db,shift,String(payload.toPartyId??""),payload.toTotalCents);
  if(!editable(from)||!editable(to))throw new ApiError(409,"Use open checks before credits, discounts or payment.");
  if(typeof seat!=="number"||!Number.isSafeInteger(seat)||seat<1||seat>to.guests)
    throw new ApiError(400,"Choose a seat on the receiving check.");
  const line=from.charges.find(l=>l.lineId===lineId);
  if(!line || line.refunded || line.revision!==revision)throw new ApiError(409,"This item changed. Review the updated check.");
  if(from.partyId===to.partyId && individual(line) && line.seat===seat)
    throw new ApiError(409,"Choose a different seat.");
  // A correction updates one pointer, never the order, payment or food.
  // The revision protects moves back to the same seat and equal-price races.
  db.prepare(`INSERT INTO pos_line_moves(line_id,origin,billed,seat,worker,moved_at) VALUES(?,?,?,?,?,?)
    ON CONFLICT(line_id) DO UPDATE SET billed=excluded.billed,seat=excluded.seat,worker=excluded.worker,
      moved_at=excluded.moved_at,revision=revision+1`).run(line.lineId,line.origin,to.partyId,seat,worker,at);
  for(const party of new Set([from.partyId,to.partyId])){
    db.prepare("UPDATE pos_checks SET printed_at=NULL,printed_cents=NULL WHERE party_id=?").run(party);
    refreshPayment(db,party);
  }
  return {moved:true,partyId:to.partyId,seat,revision:line.revision+1};
}

export function changeCheck(db:Database,shift:string,worker:string,payload:Record<string,unknown>,at:number){
  const party=String(payload.partyId??"");
  return transaction(db,()=>{
    const bill=activeBill(db,shift,party,payload.totalCents);
    if(payload.action==="move")return moveCharge(db,shift,worker,payload,at,bill);
    if(payload.action==="print"){
      db.prepare(`INSERT INTO pos_checks(party_id,printed_at,printed_cents) VALUES(?,?,?)
        ON CONFLICT(party_id) DO UPDATE SET printed_at=excluded.printed_at,printed_cents=excluded.printed_cents`)
        .run(party,at,bill.totalCents);
      return {printedAt:at,totalCents:bill.totalCents};
    }
    const percent=payload.percent;
    if(payload.action!=="discount" || typeof percent!=="number" || ![5,10,20].includes(percent))
      throw new ApiError(400,"Choose a discount on the check.");
    if(bill.percent || bill.recoveryCents || bill.locked)throw new ApiError(409,"The check is already discounted or being settled.");
    const cents=Math.round(bill.totalCents*percent/100);
    if(!cents)throw new ApiError(409,"Nothing to discount.");
    db.prepare(`INSERT INTO pos_checks(party_id,discount_cents,percent,discounted_by) VALUES(?,?,?,?)
      ON CONFLICT(party_id) DO UPDATE SET discount_cents=excluded.discount_cents,percent=excluded.percent,
      discounted_by=excluded.discounted_by,printed_at=NULL,printed_cents=NULL`).run(party,cents,percent,worker);
    db.prepare("UPDATE parties SET satisfaction=MIN(100,satisfaction+?) WHERE id=?").run(percent*.4,party);
    const total=bill.totalCents-cents;
    refreshPayment(db,party,{...bill,totalCents:total,discountCents:cents});
    return {totalCents:total,discountCents:cents};
  });
}
