import type { ContentRegistry } from "./content.js";
import type { SeasonalEventDefinition } from "./types.js";

// All copies of the world use one civil clock, including daylight-saving changes.
export const WORLD_ZONE = "America/New_York";
// Fixed Eastern standard time keeps every auction eight hours long, even
// when the civil clock changes. Each round closes at 05, 13 or 21 UTC.
const AUCTION_ANCHOR=5*3600000, AUCTION_LENGTH=8*3600000;
export function auctionWindow(now=Date.now()){
  const round=Math.floor((now-AUCTION_ANCHOR)/AUCTION_LENGTH);
  return {round,endsAt:AUCTION_ANCHOR+(round+1)*AUCTION_LENGTH};
}

const civil = new Intl.DateTimeFormat("en-US", {
  timeZone: WORLD_ZONE, year: "numeric", month: "2-digit", day: "2-digit"
});
export function worldDate(now = Date.now()) {
  const [m,d,y] = civil.format(now).split("/").map(Number) as [number,number,number];
  const period = y*12+m-1;
  return {ordinal:Date.UTC(y,m-1,d)/86400000,year:y, month:m, day:d, period, zone:WORLD_ZONE,
    monthDays:new Date(Date.UTC(y,m,0)).getUTCDate(),
    season:["Winter","Spring","Summer","Autumn"][Math.floor((m%12)/3)]!};
}
export function activeEvents(registry: ContentRegistry, now = Date.now()): SeasonalEventDefinition[] {
  const {month,day}=worldDate(now);
  const today=month*100+day;
  const md=(stamp:string)=>Number(stamp.slice(5,7))*100+Number(stamp.slice(8,10));
  return registry.content.events.filter(event=>{
    if(!event.tags.includes("annual"))return Date.parse(event.startsAt)<=now && now<=Date.parse(event.endsAt);
    const first=md(event.startsAt),last=md(event.endsAt);
    return first<=last ? today>=first && today<=last : today>=first || today<=last;
  });
}
export function adjustedDemand(base:number,events:SeasonalEventDefinition[]) {
  return Math.min(100,Math.max(0,base+events.reduce((sum,event)=>sum+(event.modifiers.demand??0),0)));
}

// A date ordinal is a label for a civil day, independent of its 23/24/25 hour length.
export function dateLabel(day:number){return new Date(day*86400000).toISOString().slice(0,10);}
export function midnight(day:number) {
  const first=day*86400000+4*3600000;
  return worldDate(first).ordinal===day?first:first+3600000;
}
