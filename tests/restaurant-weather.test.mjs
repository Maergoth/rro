import test from "node:test";
import assert from "node:assert/strict";
import {restaurantWeather,streetWeather} from "../dist/server/restaurant-weather.js";
import {SERVICE_ZONES} from "../dist/server/regional-time.js";

test("day lengths follow the season and weather is continuous at local clock boundaries",()=>{
  for(const id of Object.keys(SERVICE_ZONES)){
    const summer=restaurantWeather(id,Date.UTC(2027,5,21));
    const winter=restaurantWeather(id,Date.UTC(2027,11,21));
    assert.ok(summer.sunrise<winter.sunrise && winter.sunset<summer.sunset);
    for(const instant of [Date.UTC(2027,2,14,7),Date.UTC(2027,10,7,6),Date.UTC(2027,11,31,23,59,59)]){
      const before=restaurantWeather(id,instant-1000),after=restaurantWeather(id,instant);
      for(const key of ["sunrise","sunset","rain","cloud"])assert.ok(Math.abs(before[key]-after[key])<.005);
    }
  }
});

test("players share one regional sky with clear, cloudy and rainy spells and no shift reroll",()=>{
  const at=Date.UTC(2027,3,1);
  const sample=id=>Array.from({length:168},(_,n)=>restaurantWeather(id,at+n*3_600_000));
  const week=sample("us-mid-atlantic");
  assert.deepEqual(week,sample("us-mid-atlantic"));
  assert.notDeepEqual(week,sample("jp-kanto"));
  assert.ok(week.some(w=>w.cloud<.1));
  assert.ok(week.some(w=>w.cloud>.6 && !w.rain));
  assert.ok(week.some(w=>w.rain>.5));
  assert.ok(week.every(w=>w.rain>=0 && w.rain<=w.cloud && w.cloud<=1));
});

test("road hollows stay wet after a shower, dry after an hour, and agree on re-entry",()=>{
  const start=Date.UTC(2027,3,1),id="jp-kanto";
  const minutes=Array.from({length:1440},(_,i)=>streetWeather(id,start+i*360_000));
  const wet=minutes.findIndex(w=>!w.rain&&w.standingWater>.12);
  assert.ok(wet>0);
  assert.deepEqual(minutes[wet],streetWeather(id,start+wet*360_000));
  assert.ok(minutes.slice(wet).some(w=>!w.standingWater));
  assert.ok(minutes.every(w=>w.rain<=w.standingWater&&w.standingWater<=1));
});
