// Service follows the clock on the restaurant door. The accounting calendar,
// daily openings, market listings and real elapsed shift hours are separate.
export const SERVICE_ZONES:Record<string,string>={
  "us-mid-atlantic":"America/New_York","us-pacific-northwest":"America/Los_Angeles",
  "us-gulf-coast":"America/Chicago","ca-great-lakes":"America/Toronto",
  "ca-british-columbia":"America/Vancouver","mx-central":"America/Mexico_City",
  "mx-yucatan":"America/Cancun","gb-london":"Europe/London","gb-northwest":"Europe/London",
  "fr-idf":"Europe/Paris","fr-provence":"Europe/Paris","jp-kanto":"Asia/Tokyo","jp-kansai":"Asia/Tokyo",
};
const zones=new Map<string,Intl.DateTimeFormat>();
const calendars=new Map<string,Intl.DateTimeFormat>();

// A kitchen date follows the local wall clock even on a daylight-saving
// transition. The ordinal is only a label, never an elapsed duration.
export function serviceDay(region:string,at:number){
  const zone=Object.hasOwn(SERVICE_ZONES,region)?SERVICE_ZONES[region]!:"UTC";
  let calendar=calendars.get(zone);
  if(!calendar){
    calendar=new Intl.DateTimeFormat("en-US",{timeZone:zone,year:"numeric",month:"2-digit",day:"2-digit"});
    calendars.set(zone,calendar);
  }
  const [m,d,y]=calendar.format(at).split("/").map(Number) as [number,number,number];
  return Date.UTC(y,m-1,d)/86_400_000;
}
const DURATION=60_000;
const periods=[
  {key:"breakfast",label:"Breakfast rush",start:7*60,end:10*60},
  {key:"lunch",label:"Lunch rush",start:11*60,end:14*60},
  {key:"dinner",label:"Dinner rush",start:17*60,end:20*60},
] as const;
function hhmm(minute:number){
  return String(Math.floor(minute/60)).padStart(2,"0")+":"+String(minute%60).padStart(2,"0");
}

function minutes(zone:string,utcMinute:number){
  let clock=zones.get(zone);
  if(!clock){
    clock=new Intl.DateTimeFormat("en-GB",{timeZone:zone,hourCycle:"h23",hour:"2-digit",minute:"2-digit"});
    zones.set(zone,clock);
  }
  const local=clock.format(utcMinute*DURATION);
  return Number(local.slice(0,2))*60+Number(local.slice(3,5));
}

function readClock(timeZone:string,minute:number){
  const local=minutes(timeZone,minute);
  const current=periods.find(p=>local>=p.start && local<p.end);
  const next=periods.find(p=>local<p.start)??periods[0];
  const rush=!!current;
  const change=current?.end??next.start;
  const until=(change-local+1440)%1440;
  // A transition overnight may skip an hour or repeat it. Recheck the
  // predicted instant in the target zone before advertising it to the crew.
  const drift=minutes(timeZone,minute+until)-change;
  return {
    timeZone,localTime:hhmm(local),period:current?.key??"off" as const,
    rush,nextChangeAt:(minute+until-drift)*DURATION,changeTime:hhmm(change),
    nextLabel:rush?"Off hours":next.label,
    label:current?.label??"Off hours",arrivalSeconds:rush?6:12,
  };
}

// A snapshot per connected player does not require new ICU formatting.
const sampled=new Map<string,{minute:number,value:ReturnType<typeof readClock>}>();
export function regionalTime(region:string,at=Date.now()){
  const zone=Object.hasOwn(SERVICE_ZONES,region)?SERVICE_ZONES[region]!:"UTC";
  const minute=Math.floor(at/DURATION);
  const sample=sampled.get(zone);
  if(sample?.minute===minute)return sample.value;
  const value=readClock(zone,minute);
  sampled.set(zone,{minute,value});
  return value;
}

export function waveBudget(demand:number,rush:boolean){
  const regular=24+Math.floor(demand*.6);
  return rush?Math.round(regular*1.35):regular;
}

export function checkPremium(revenue:number,covers:number,rushCovers:number){
  return covers>0 ? Math.round(revenue*.05*rushCovers/covers) : 0;
}
