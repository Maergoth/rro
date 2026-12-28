import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import test from "node:test";
import {brotliDecompressSync} from "node:zlib";
import {cityPlans} from "../dist/server/city-atlas.generated.js";
import {shapeCityBlocks} from "../dist/server/city-urban.js";
import {neighborhood} from "../dist/server/market-sites.js";

const region="jp-kanto";
const terms=JSON.parse(readFileSync("packages/game-data/core/world.json","utf8"))
  .flatMap(c=>c.regions).find(r=>r.id===region);
const cells=Array.from({length:terms.capacity},(_,i)=>neighborhood(terms,i))
  .sort((a,b)=>a.demand-b.demand);

test("restaurant demand and household concentration both contribute to the skyline",()=>{
  const network={nodes:[[450,490],[860,490]],edges:[[0,1,3,0,0]],names:[""]};
  const street=Array.from({length:96},(_,i)=>({id:"flat-"+i,x:512+i%12*14,z:512+Math.floor(i/12)*16,
    width:12,depth:15,stories:3,model:"studio",setback:4.5}));
  function shape(rows,cell,x=590,z=490){
    const copy=structuredClone(rows);
    shapeCityBlocks(region,network,copy,[{venue:{cell},access:{entrance:[x,z]}}]);
    return copy;
  }
  const strong=cells.at(-1).cell;
  const busy=shape(street,strong),quiet=shape(street,cells[0].cell);
  const floors=lots=>lots.reduce((total,p)=>total+p.stories,0);
  assert.ok(floors(busy)>floors(quiet));
  assert.deepEqual(shape(street.toReversed(),strong).reverse(),busy);
  assert.deepEqual(shape(street,strong,10000,8100),street);
  assert.deepEqual(shape(street.slice(0,4),strong),street.slice(0,4));
  assert.ok(busy.every(p=>p.paved));
  assert.ok(busy.some(p=>p.tower));
});

test("the Tokyo approach is a mix of towers and houses while the nearby sparse street stays low",()=>{
  const city=JSON.parse(brotliDecompressSync(Buffer.from(cityPlans[region],"base64")));
  const selected=city.ordinary.filter(p=>Math.hypot(p.x-353.55,p.z-7820.83)<650);
  const original=structuredClone(selected);
  const before=new Map(original.map(p=>[p.id,p]));
  shapeCityBlocks(region,city.network,city.ordinary,city.venues);
  for(const [i,lot] of selected.entries()){
    const {paved,tower,...home}=lot;
    const prior=original[i];
    if(tower){
      assert.equal(lot.model,"studio");
      assert.equal(paved,true);
      if(prior.model==="house"){
        assert.ok(lot.stories>=3&&lot.stories<=7&&lot.setback===4.5);
        assert.ok(!prior.hasGarage&&!lot.hasGarage&&!lot.homePlan);
        home.model=prior.model;
        home.setback=prior.setback;
        for(const key of ["hasGarage","homePlan"])if(key in prior)home[key]=prior[key];
      }else{
        assert.equal(prior.model,"studio");
        assert.ok(lot.stories>=6&&lot.stories<=20&&lot.stories>prior.stories);
      }
      assert.ok(lot.width>=12&&lot.depth>=12);
      home.stories=prior.stories;
    }
    if(lot.model==="plot"||lot.width>=22||lot.depth>=24)assert.equal(paved,undefined);
    assert.deepEqual(home,prior);
  }
  const within=(x,z)=>selected.filter(p=>Math.hypot(p.entrance[0]-x,p.entrance[1]-z)<120);
  const downtown=within(353.55,7820.83),outlying=within(688.78,7402.7);
  assert.ok(downtown.some(p=>p.stories===20));
  const infill=downtown.filter(p=>p.tower&&before.get(p.id).model==="house");
  assert.ok(infill.length>=15&&downtown.some(p=>p.model==="house"));
  assert.ok(infill.some(p=>p.lateral)&&infill.some(p=>!p.lateral));
  assert.ok(downtown.filter(p=>p.paved).length>downtown.length*.8);
  assert.ok(outlying.length>8&&!outlying.some(p=>p.tower));
  assert.ok(outlying.filter(p=>p.paved).length<outlying.length*.5);
  const towers=city.ordinary.filter(p=>p.tower);
  assert.ok(towers.length>1000);
  assert.deepEqual(new Set(towers.map(p=>p.stories)),new Set(Array.from({length:18},(_,i)=>i+3)));
  // Existing detached owners keep the same door, building and floor count.
  // Protecting one home cannot change the shape of the surrounding stock.
  const pristine=JSON.parse(brotliDecompressSync(Buffer.from(cityPlans[region],"base64")));
  const index=city.ordinary.indexOf(infill[0]);
  shapeCityBlocks(region,pristine.network,pristine.ordinary,pristine.venues,i=>i===index);
  assert.deepEqual(pristine.ordinary[index],{...before.get(infill[0].id),paved:true});
  for(const p of downtown)if(p!==infill[0])assert.deepEqual(pristine.ordinary[city.ordinary.indexOf(p)],p);
});
