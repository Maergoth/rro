import {midnight} from "./calendar.js";

// Civil month boundaries in the world's time zone. The end belongs to the
// next bill. New York's two daylight saving changes move it by an hour.
export function monthBounds(period:number) {
  const year=Math.floor(period/12),month=period%12;
  return {
    start:midnight(Date.UTC(year,month,1)/86_400_000),
    end:midnight(Date.UTC(year,month+1,1)/86_400_000),
  };
}

export function prorate(monthlyCents:number,period:number,acquiredAt:number,releasedAt?:number) {
  const {start,end}=monthBounds(period);
  const held=Math.max(0,Math.min(releasedAt??end,end)-Math.max(start,acquiredAt));
  return Math.round(monthlyCents*held/(end-start));
}
