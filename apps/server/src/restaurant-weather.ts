// Game climates. Day length and cloud cover vary more in the north.
// The sky is shared by a region, independent of restaurant visits and shifts.
const climates:Record<string,readonly [number,number]>={
  "us-mid-atlantic":[2.4,.01],"us-pacific-northwest":[3.1,.14],"us-gulf-coast":[1.6,.05],
  "ca-great-lakes":[2.8,.06],"ca-british-columbia":[3.3,.15],"mx-central":[1.1,-.09],
  "mx-yucatan":[1.2,.07],"gb-london":[3.5,.13],"gb-northwest":[3.7,.17],
  "fr-idf":[3.1,.05],"fr-provence":[2.6,-.12],"jp-kanto":[2.0,.05],"jp-kansai":[1.9,.04]
};
const clamp=(n:number)=>Math.max(0,Math.min(1,n));
const smooth=(n:number)=>n*n*(3-2*n);
const rounded=(n:number)=>Math.round(n*1000)/1000;

function sample(region:string,slot:number) {
  let h=slot|0;
  for(let i=0;i<region.length;i++)h=Math.imul(h^region.charCodeAt(i),16777619);
  h=Math.imul(h^(h>>>16),0x7feb352d);
  h=Math.imul(h^(h>>>15),0x846ca68b);
  return ((h^(h>>>16))>>>0)/4294967296;
}

function clouds(region:string,time:number) {
  const index=Math.floor(time);
  const a=sample(region,index),b=sample(region,index+1);
  return a+(b-a)*smooth(time-index);
}

// A broad front and smaller passing showers. Sample elapsed time so midnight,
// daylight-saving transitions and restarting the server cannot reset the sky.
export function restaurantWeather(region:string,at:number) {
  const hour=at/3_600_000;
  const [amplitude,wetness]=climates[region]??[2,0];
  const season=Math.cos((hour/24-171)*(2*Math.PI/365.2425));
  const daylight=amplitude*season;
  const cover=clouds(region,hour/2)*.64+clouds(region,hour*2+.37)*.36+wetness;
  const cloud=smooth(clamp((cover-.2)/.61));
  const rain=smooth(clamp((cover-.67)/.31));
  return {sunrise:rounded(6-daylight),sunset:rounded(18+daylight),cloud:rounded(cloud),rain:rounded(rain)};
}

// One shared sample per region per minute, including after a reconnect.
// Water in a road hollow outlasts a shower. No separate simulation tick.
const recent=new Map<string,{minute:number,water:number}>();
export function streetWeather(region:string,at:number){
  const sky=restaurantWeather(region,at);
  const minute=Math.floor(at/60_000);
  let history=recent.get(region);
  if(history?.minute!==minute){
    let water=0;
    for(let age=0;age<55;age+=3){
      const rain=restaurantWeather(region,(minute-age)*60_000).rain;
      water=Math.max(water,rain*smooth(1-age/55));
    }
    history={minute,water:rounded(water)};
    recent.set(region,history);
  }
  return {...sky,standingWater:Math.max(sky.rain,history.water)};
}
