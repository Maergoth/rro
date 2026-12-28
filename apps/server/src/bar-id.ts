import {createHash,randomUUID} from "node:crypto";
import {dateLabel,worldDate} from "./calendar.js";
import {restroomTrips} from "./guest-restroom.js";
import {ApiError,type Database} from "./types.js";

// These are fictional documents for this visit. Never read account details.
function age(party:string,seat:number){
  return 18+([...party].reduce((n,ch)=>n+ch.charCodeAt(0),0)+17*seat)%49;
}
export function adultSeat(party:string,seat:number){
  return age(party,seat)>=21;
}
export function allAdults(party:string,size:number){
  for(let seat=1;seat<=size;seat++)if(!adultSeat(party,seat))return false;
  return true;
}

function record(db:Database,party:string,seat:number,years:number,worker:string){
  db.prepare("INSERT OR IGNORE INTO bar_ids(party_id,seat,age,checked_by) VALUES(?,?,?,?)")
    .run(party,seat,years,worker);
  db.prepare("DELETE FROM bar_id_presentations WHERE party_id=? AND seat=?").run(party,seat);
}

// Automated servers check only the guests actually ordering alcohol. An
// earlier human check takes precedence, including its employee attribution.
export function houseIds(db:Database,party:string,seats:number[]){
  for(const seat of seats)record(db,party,seat,age(party,seat),"house");
}

function document(partyId:string,seat:number,visit:number,today:number,number:string,backup:boolean){
  const seed=createHash("sha256").update("visit-card/"+partyId+"/"+seat).digest();
  const month=seed[1]!%12+1,day=seed[2]!%28+1;
  const start=worldDate(visit);
  const year=start.year-age(partyId,seat)-Number(month*100+day>start.month*100+start.day);
  const born=dateLabel(Date.UTC(year,month-1,day)/86400000);
  const date=dateLabel(today);
  const years=Number(date.slice(0,4))-year-Number(date.slice(5)<born.slice(5));
  const flaw=backup || years<21?0:seed[0]!%10;
  const expires=dateLabel(start.ordinal+(flaw===1?-1-seed[3]!:30+seed[3]!*4));
  // live_diners.gd builds each face with this exact zero-based key and
  // seat index. The adjacent index changes both the head and hairstyle.
  const portrait=seat-1+Number(flaw===2);
  const card={partyId,seat,today:date,born,expires,number,photoKey:partyId+"/"+portrait};
  const issue=years<21?"Guest is under 21":expires<date?"ID has expired":portrait!==seat-1?"Photo does not match":"";
  return {card,years,issue};
}

type Reply={idCard?:ReturnType<typeof document>["card"],idsChecked?:boolean,message?:string,
  idResult?:{seat:number,correct:boolean,allowed:boolean,message:string}};

// Both callers verify the table and working position before every message
// and wrap the decision and order change in the same transaction.
export function inspectIds(db:Database,shift:string,party:string,seats:number[],worker:string,
    input:Record<string,unknown>,now:number):Reply{
  const visit=db.prepare(`SELECT size,created_at FROM parties WHERE service_shift_id=? AND id=?
    AND departed_at IS NULL AND state NOT IN ('waiting','walked-out','departed')`).get(shift,party);
  if(!visit || !seats.length || seats.some(s=>!Number.isInteger(s) || s<1 || s>Number(visit.size)))
    throw new ApiError(409,"Ask a seated guest for their ID.");
  const checked=new Set(db.prepare("SELECT seat FROM bar_ids WHERE party_id=?").all(party).map(r=>Number(r.seat)));
  const seat=seats.find(s=>!checked.has(s));
  const answering=input.idDecision!==undefined || input.idNumber!==undefined;
  if(seat===undefined){
    if(answering)throw new ApiError(409,"This guest’s ID was already checked.");
    return {idsChecked:true,message:"ID already checked for this visit."};
  }
  const away=restroomTrips(db,shift,now).filter(t=>t.partyId===party);
  const today=worldDate(now).ordinal;
  const show=(s:number,backup=false)=>{
    if(away.some(t=>t.seat===s-1))throw new ApiError(409,"Wait for the guest to return.");
    const pending=db.prepare("SELECT * FROM bar_id_presentations WHERE party_id=? AND seat=?").get(party,s);
    let number=String(pending?.number);
    if(!pending || pending.day!==today || backup){
      if(answering && s===seat && !backup)throw new ApiError(409,"Ask for this guest’s current ID first.");
      number=randomUUID().replaceAll("-","").slice(0,12).toUpperCase();
      db.prepare(`INSERT INTO bar_id_presentations(party_id,seat,number,day,backup,missed) VALUES(?,?,?,?,?,0)
        ON CONFLICT(party_id,seat) DO UPDATE SET number=excluded.number,day=excluded.day,backup=excluded.backup`)
        .run(party,s,number,today,Number(backup || !!pending?.backup));
    }
    return document(party,s,Number(visit.created_at),today,number,backup || !!pending?.backup);
  };
  const {card,years,issue}=show(seat);
  if(!answering)return {idCard:card};
  if(input.idNumber!==card.number)throw new ApiError(409,"Check the current card for this seat.");
  if(input.idDecision!=="accept" && input.idDecision!=="refuse")throw new ApiError(400,"Accept or refuse this ID.");
  if((input.idDecision==="accept")!==!issue){
    // A mistaken sale is stopped. Rechecking the same card cannot repeatedly
    // hurt the guest's experience or reveal a different document.
    if(db.prepare("UPDATE bar_id_presentations SET missed=1 WHERE party_id=? AND seat=? AND missed=0").run(party,seat).changes)
      db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-3) WHERE id=?").run(party);
    return {idCard:card,idResult:{seat,correct:false,allowed:false,
      message:(issue || "This ID is valid")+". Check again."}};
  }
  if(issue && years>=21)return {idCard:show(seat,true).card,
    idResult:{seat,correct:true,allowed:false,message:issue+". Check the replacement ID."}};
  record(db,party,seat,years,worker);
  const idResult={seat,correct:true,allowed:!issue,message:issue?"Under 21. Offer a nonalcoholic drink.":"ID verified."};
  const next=seats.find(s=>s!==seat && !checked.has(s));
  return next?{idResult,idCard:show(next).card}:{idResult,idsChecked:true};
}
