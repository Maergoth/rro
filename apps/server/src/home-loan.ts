import {midnight} from "./calendar.js";
import {ApiError,type Database} from "./types.js";

// The original day stays fixed over short months and clock changes.
export function paymentDate(anchor:number,period:number){
  const start=new Date(anchor*86400000);
  const year=start.getUTCFullYear(),month=start.getUTCMonth()+period;
  const last=new Date(Date.UTC(year,month+1,0)).getUTCDate();
  return Date.UTC(year,month,Math.min(start.getUTCDate(),last))/86400000;
}

export function homeTerms(priceCents:number){
  const downCents=Math.ceil(priceCents/5),principalCents=priceCents-downCents;
  const feeCents=Math.round(principalCents*.08),months=24;
  const balanceCents=principalCents+feeCents;
  const paymentCents=Math.ceil(balanceCents/months);
  return {downCents,principalCents,feeCents,months,paymentCents,
    finalCents:balanceCents-(months-1)*paymentCents,totalCents:priceCents+feeCents};
}

export function openLoan(db:Database,id:string,price:number,day:number,quotedTotal:unknown){
  const terms=homeTerms(price);
  if(quotedTotal!==terms.totalCents)throw new ApiError(409,"Review the fixed loan total before buying.");
  const {principalCents,feeCents,paymentCents}=terms;
  db.prepare(`INSERT INTO home_loans(character_id,principal,fee,payment,remaining,anchor_day,due_day) VALUES(?,?,?,?,?,?,?)`)
    .run(id,principalCents,feeCents,paymentCents,principalCents+feeCents,day,paymentDate(day,1));
  return terms.downCents;
}

export function loanSummary(db:Database,id:string){
  const row=db.prepare("SELECT * FROM home_loans WHERE character_id=?").get(id);
  if(!row)return null;
  const balanceCents=Number(row.remaining),payment=Number(row.payment);
  return {balanceCents,principalCents:Number(row.principal),feeCents:Number(row.fee),
    dueCents:Math.min(payment,balanceCents),nextAt:midnight(Number(row.due_day)),
    monthsLeft:Math.ceil(balanceCents/payment),finalCents:balanceCents%payment||payment};
}

export function payInstallment(db:Database,id:string){
  const row=db.prepare("SELECT * FROM home_loans WHERE character_id=?").get(id)!;
  const payment=Number(row.payment),left=Number(row.remaining)-payment;
  if(left<=0){
    db.prepare("DELETE FROM home_loans WHERE character_id=?").run(id);
    return true;
  }
  const next=(Number(row.principal)+Number(row.fee)-left)/payment+1;
  db.prepare("UPDATE home_loans SET remaining=?,due_day=? WHERE character_id=?")
    .run(left,paymentDate(Number(row.anchor_day),next),id);
  return false;
}
