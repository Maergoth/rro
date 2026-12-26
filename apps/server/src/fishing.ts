import {randomInt} from "node:crypto";
import {discountPercent,retail} from "./attributes.js";
import {newId,transaction} from "./database.js";
import {businessLots,districtUtilities,fishingSites,location,nearShore,parcelLots,shopShape} from "./district-lots.js";
import {charms,tackle} from "./fishing-gear.js";
import {fightPlan,maxFrames,replayFight,tickMs,type Fight} from "./fishing-fight.js";
import {prepareOnce} from "./statements.js";
import {streetPlayer} from "./street-presence.js";
import {assertCanShop} from "./style-shop.js";
import {ApiError,type Database} from "./types.js";
import {wallet} from "./wallet.js";

const species=[
  ["Silver shiner",110,370,1,12],["Yellow perch",220,1080,2,29],
  ["Brook trout",480,1900,2,49],["Largemouth bass",820,3800,3,78],
  ["Channel catfish",1400,6900,3,104],["Chinook salmon",2200,11200,4,170],
  ["Northern pike",3700,14500,5,245],["Lake sturgeon",8700,38000,6,500]
] as const;
const rarities=["common","common","uncommon","uncommon","rare","rare","epic","legendary"] as const;
type Cast={token:string;region:string;x:number;z:number;at:number;plan:Fight;
  fish:number;grams:number;size:number;value:number;difficulty:number};
type Gear={owned:string[];bait:Record<string,number>;equipped:Record<string,string>;experience:number;
  catch:Record<string,{count:number;largest:number;value:number}>;cast?:Cast};
type Pos={x:number;z:number};
type Cmd=Record<string,unknown>;
// Explicit inventory reads can inspect possessions without a street session.
// Never expose a pending cast (including the outcome), location or action token.
export function fishingInventory(db:Database,id:string){
  const row=db.prepare("SELECT gear FROM fishing_gear WHERE character_id=?").get(id);
  const gear:Gear|undefined=row?JSON.parse(String(row.gear)):undefined;
  return {catalog:tackle,charms,owned:gear?.owned??[],bait:gear?.bait??{},
    equipped:gear?.equipped??{},basket:gear?.catch??{}};
}

const life=48*3600_000;
const level=(xp:number)=>Math.min(50,1+Math.floor(Math.sqrt(xp/32)));
const distance=(a:Pos,b:Pos)=>Math.hypot(a.x-b.x,a.z-b.z);
const block=(p:Pos)=>Math.floor(p.x/40)+Math.floor(p.z/40)*75;
const centre=(p:Pos)=>({x:Math.floor(p.x/40)*40+20,z:Math.floor(p.z/40)*40+20});
const byPier=prepareOnce("SELECT id,x,z FROM buried_chests WHERE region_id=? AND pier=? AND expires>?");
const ownedMap=prepareOnce("SELECT pier,expires FROM buried_chests WHERE finder=? AND region_id=? AND expires>?");

// The GPS can restore a chart across trips. Only nearby walkers ever receive coordinates.
export function treasureMap(db:Database,id:string,region:string,now:number){
  const row=ownedMap(db).get(id,region,now);
  return row?{pier:Number(row.pier),expires:Number(row.expires)}:undefined;
}

function requireThat(condition:unknown,message:string,status=409):asserts condition{
  if(!condition)throw new ApiError(status,message);
}

const bankHomes=prepareOnce(`SELECT s.lot,p.shape FROM residential_sites s
  LEFT JOIN residential_parcels p ON p.site_id=s.site_id WHERE s.region_id=?`);
const bankShops=prepareOnce("SELECT cell FROM district_sites WHERE region_id=?");
function bankFrontages(db:Database,region:string,capacity:number){
  const {occupied,sites}=districtUtilities(db,region,capacity);
  const fronts=new Map<number,number>();
  // Match protected blocks and their street sides in district_roads.gd.
  function add(p:Pos&{facing:number},sides=0){
    const id=block(p);
    fronts.set(id,(fronts.get(id)??0)|(p.facing<0?1:2)|sides);
  }
  for(const home of bankHomes(db).all(region)){
    const lot=Number(home.lot);
    add(location(lot));
    for(const part of parcelLots(lot,home.shape??"single"))occupied.add(part);
  }
  const lots=businessLots(region,capacity);
  for(const shop of bankShops(db).all(region)){
    const lot=lots[Number(shop.cell)]!,p=location(lot);
    add(p,["block","wide"].includes(shopShape(lot,occupied))?24:p.x%40<20?8:16);
  }
  for(const site of sites){
    const lot=site.parkingLot;
    if(lot)add(lot,lot.x%40<20?8:16);
    add(site,site.kind==="fuel"||site.kind==="clinic"?24:site.kind==="fishing"?16:0);
  }
  return fronts;
}

// The quay is measured from the dark railing itself, not the wider
// collision rectangle. Everywhere else require an exposed riverbank.
function atWater(db:Database,region:string,capacity:number,sites:number[],p:Pos){
  const here=block(p);
  if(sites.some(lot=>block(location(lot))===here)){
    const middle=centre(p),dx=Math.abs(p.x-middle.x),dz=Math.abs(p.z-middle.z);
    return (dx>=7.17||dz>=13.29)&&Math.hypot(Math.max(0,dx-7.03),Math.max(0,dz-13.12))<=1;
  }
  return nearShore(region,p.x,p.z,()=>bankFrontages(db,region,capacity));
}

// Piggyback only on a walker already in this quay block. The map itself
// identifies a whole block. The actual mound appears only on approach.
const publicQuay=prepareOnce("SELECT pier FROM district_quays WHERE region_id=? AND first_lot=?");
export function nearbyChests(db:Database,id:string,now:number){
  const p=streetPlayer(db,id,now);
  if(!p||p.mode!=="foot")return [];
  const first=Math.floor(p.x/40)*2+Math.floor(p.z/40)*300;
  const pier=publicQuay(db).get(p.regionId,first);
  if(!pier)return [];
  return byPier(db).all(p.regionId,pier.pier!,now)
    .filter(r=>distance(p,{x:Number(r.x),z:Number(r.z)})<15);
}

function bury(db:Database,id:string,region:string,sites:number[],p:Pos,now:number,roll:(n:number)=>number){
  db.prepare("DELETE FROM buried_chests WHERE expires<=?").run(now);
  if(db.prepare("SELECT 1 FROM buried_chests WHERE finder=? AND region_id=?").get(id,region))return false;
  const candidates=sites.map(location).map((pos,pier)=>({pos,pier})).filter(s=>block(s.pos)!==block(p));
  const first=roll(candidates.length||1);
  for(let i=0;i<candidates.length;i++){
    const {pos,pier}=candidates[(first+i)%candidates.length]!;
    const taken=byPier(db).all(region,pier,now);
    const spots=[-1,1].flatMap(side=>[-11.5,-5.6,-3.1,3.1,5.6,11.5]
      .filter(d=>pier!==0||side===1||d>=3).map(d=>({x:pos.x+10+side*12.55,z:pos.z+10+d})))
      .filter(point=>taken.every(r=>distance(point,{x:Number(r.x),z:Number(r.z)})>2));
    if(!spots.length)continue;
    const site=spots[roll(spots.length)]!;
    db.prepare("INSERT INTO buried_chests VALUES(?,?,?,?,?,?,?)")
      .run(newId("cache"),region,id,pier,site.x,site.z,now+life);
    return true;
  }
  return false;
}

function startCast(gear:Gear,p:Pos,region:string,now:number,roll:(n:number)=>number):Cast{
  const strength=(kind:string)=>tackle.find(i=>i.id===gear.equipped[kind])?.bonus??0;
  requireThat(gear.equipped.rod,"Pick up a rod at Tide & Timber first.");
  const bait=gear.equipped.bait,boost=strength("bait");
  if(bait){
    gear.bait[bait]=Math.max(0,(gear.bait[bait]??0)-1);
    if(!gear.bait[bait])delete gear.equipped.bait;
  }
  const rank=level(gear.experience);
  const draw=roll(1000)+boost*60+Math.min(rank-1,30);
  const fish=[210,490,705,855,955,1035,1120,1300].findIndex(end=>draw<end);
  const [,lo,hi,base,price]=species[fish]!;
  const size=roll(1001),grams=lo+Math.round(size*(hi-lo)/1000);
  const difficulty=Math.min(6,base+Number(size>850));
  const value=Math.round(price*(.74+size/1800));
  const plan=fightPlan(difficulty,size,strength("rod"),strength("line"),rank,roll);
  return {token:newId("cast"),region,x:p.x,z:p.z,at:now,fish,grams,difficulty,value,size,plan};
}

function finishCast(db:Database,id:string,gear:Gear,body:Cmd,region:string,sites:number[],p:Pos,now:number,roll:(n:number)=>number){
  const cast=gear.cast;
  requireThat(cast&&body.token===cast.token&&region===cast.region&&distance(p,cast)<2,"That line is no longer here.");
  const outcome=replayFight(cast.plan,body,now-cast.at);
  delete gear.cast;
  if(outcome!=="landed")return {escaped:true,reason:outcome};
  const [name]=species[cast.fish]!;
  const basket=gear.catch[name]??={count:0,largest:0,value:0};
  const record=cast.grams>basket.largest;
  basket.count++;
  basket.value+=cast.value;
  basket.largest=Math.max(basket.largest,cast.grams);
  const before=level(gear.experience);
  gear.experience+=7+cast.difficulty*3;
  const map=roll(250)===0&&bury(db,id,region,sites,p,now,roll);
  return {name,grams:cast.grams,value:cast.value,record,map,rarity:rarities[cast.fish],size:cast.size,
    ...(level(gear.experience)>before?{level:level(gear.experience)}:{})};
}

function dig(db:Database,id:string,region:string,body:Cmd,gear:Gear,now:number,roll:(n:number)=>number){
  requireThat(nearbyChests(db,id,now).some(row=>row.id===body.chest&&
    distance(streetPlayer(db,id,now)!,{x:Number(row.x),z:Number(row.z)})<=2.15),"Move closer to an unopened chest.");
  requireThat(db.prepare("DELETE FROM buried_chests WHERE id=? AND region_id=? AND expires>?")
    .run(String(body.chest),region,now).changes===1,"That chest was claimed.");
  const cash=1000+roll(99001);
  db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(cash,id);
  const choices=[...charms,...tackle.filter(i=>i.kind==="rod"||i.kind==="line")]
    .filter(i=>!gear.owned.includes(i.id));
  const loot=choices[roll(choices.length||1)];
  if(loot)gear.owned.push(loot.id);
  const bait=tackle[5+roll(3)]!;
  const quantity=Math.min(20,250-(gear.bait[bait.id]??0));
  gear.bait[bait.id]=(gear.bait[bait.id]??0)+quantity;
  return {chest:String(body.chest),cash,item:loot?.name??"",grade:loot&&"grade" in loot?loot.grade:"",bait:bait.name,quantity};
}

export function fishing(db:Database,id:string,session:string,body:Cmd,now=Date.now(),roll:(n:number)=>number=randomInt){
  return transaction(db,()=>{
    const p=streetPlayer(db,id,now);
    requireThat(p&&p.session===session&&p.mode==="foot"&&p.regionId===body.regionId,"Step outside on foot and wait for your street position to update.");
    const region=p.regionId;
    requireThat(db.prepare("SELECT 1 FROM district_returns WHERE character_id=? AND kind='street' AND region_id=?")
      .get(id,region)&&!db.prepare("SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL").get(id),"Leave the building first.");
    assertCanShop(db,id);
    const capacity=Number(db.prepare("SELECT capacity FROM regions WHERE id=?").get(region)!.capacity);
    const sites=fishingSites(db,region,capacity);
    const shop=sites.length>0&&distance(p,location(sites[0]!))<4.9;
    const water=atWater(db,region,capacity,sites,p);
    const row=db.prepare("SELECT version,gear FROM fishing_gear WHERE character_id=?").get(id);
    let version=Number(row?.version??0);
    const gear:Gear=row?JSON.parse(String(row.gear)):{owned:[],bait:{},equipped:{},experience:0,catch:{}};
    // Retire old strike-sequence casts without touching gear, records or the basket.
    if(gear.cast&&(!gear.cast.plan||gear.cast.at+gear.cast.plan.bite+gear.cast.plan.window+tickMs*maxFrames+12000<=now))delete gear.cast;
    const discount=discountPercent(db,id);
    const catalog=tackle.map(item=>({...item,cents:retail(item.cents,discount)}));
    let result:Record<string,unknown>={};
    if(body.action!=="view"){
      requireThat(body.version===version,"Your tackle changed. Reopen the tackle box.");
      if(gear.cast&&body.action!=="finish"&&body.action!=="cancel")throw new ApiError(409,"Finish the current cast or reel in.");
      switch(body.action){
        case "buy":{
          requireThat(shop,"Visit Tide & Timber to buy tackle.");
          const item=catalog.find(t=>t.id===body.item);
          requireThat(item&&item.cents===body.cents,"Check the price at the counter.");
          if(item.kind==="bait"){
            requireThat((gear.bait[item.id]??0)<=240,"You can carry 250 of this bait.");
            gear.bait[item.id]=(gear.bait[item.id]??0)+10;
          }else{
            requireThat(!gear.owned.includes(item.id),"You already own this item.");
            gear.owned.push(item.id);
          }
          requireThat(db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?")
            .run(item.cents,id,item.cents).changes,"You don’t have enough cash.");
          gear.equipped[item.kind]=item.id;
          result={message:"Equipped "+item.name};
          break;
        }
        case "equip":{
          const item=[...tackle,...charms].find(t=>t.id===body.item);
          requireThat(item&&(gear.owned.includes(item.id)||(gear.bait[item.id]??0)>0),"Choose tackle you own.");
          const remove=gear.equipped[item.kind]===item.id;
          if(remove)delete gear.equipped[item.kind];
          else gear.equipped[item.kind]=item.id;
          result={message:(remove?"Put away ":"Equipped ")+item.name};
          break;
        }
        case "sell":{
          requireThat(shop,"Take your fish to Tide & Timber.");
          let cash=0;
          for(const stack of Object.values(gear.catch)){cash+=stack.value;stack.count=0;stack.value=0;}
          requireThat(cash>0&&body.cents===cash,"Your catch changed. Check the new offer.");
          db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(cash,id);
          result={cash};
          break;
        }
        case "cast":
          requireThat(water,"Step up to a pier railing or riverbank to cast.");
          gear.cast=startCast(gear,p,region,now,roll);
          break;
        case "finish":
          requireThat(water,"Return to the water.");
          result=finishCast(db,id,gear,body,region,sites,p,now,roll);
          break;
        case "cancel":
          requireThat(gear.cast&&gear.cast.token===body.token,"The line is already in.");
          delete gear.cast;
          break;
        case "dig":result=dig(db,id,region,body,gear,now,roll);break;
        default:throw new ApiError(400,"Choose a fishing action.");
      }
      db.prepare("INSERT INTO fishing_gear VALUES(?,?,?) ON CONFLICT(character_id) DO UPDATE SET version=excluded.version,gear=excluded.gear")
        .run(id,++version,JSON.stringify(gear));
    }
    const active=gear.cast;
    const map=treasureMap(db,id,region,now);
    return {version,shop,water,catalog,charms,owned:gear.owned,bait:gear.bait,equipped:gear.equipped,
      basket:gear.catch,cashCents:wallet(db,id).cashCents,result,
      ...(active?{cast:{token:active.token,...active.plan}}:{}),
      ...(map?{map}:{})};
  });
}
