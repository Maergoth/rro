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
const DURATION=60_000, START=17*60, END=20*60;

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
  const rush=local>=START && local<END;
  const change=rush?END:START;
  const until=(change-local+1440)%1440;
  // A transition overnight may skip an hour or repeat it. Recheck the
  // predicted instant in the target zone before advertising it to the crew.
  const drift=minutes(timeZone,minute+until)-change;
  return {
    timeZone,localTime:String(Math.floor(local/60)).padStart(2,"0")+":"+String(local%60).padStart(2,"0"),
    rush,nextChangeAt:(minute+until-drift)*DURATION,
    label:rush?"Dinner rush":"Focused service",arrivalSeconds:rush?6:12,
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
