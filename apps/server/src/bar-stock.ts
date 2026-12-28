import {ApiError,type Database} from "./types.js";
import {newId} from "./database.js";
import {catalog,recipeItem} from "./menu-board.js";

// Each well draws from one open 2 L pack per product shared by the house.
// Supplier quotes are [reference ml, reference cents, label]. Keep the
// original per-ml economics when pricing the standard replacement.
export const PACK_ML=2000;
const products:Record<string,[number,number,string]>={
  lager:[10000,6200,"Lager"],"amber-ale":[10000,7800,"Amber ale"],
  "red-wine":[750,1120,"House red"],"white-wine":[750,1000,"House white"],
  "sparkling-wine":[750,1370,"Sparkling wine"],rum:[750,1840,"Rum"],
  whiskey:[750,2390,"Whiskey"],vodka:[750,1490,"Vodka"],
  lime:[1000,480,"Lime"],lemon:[1000,460,"Lemon"],syrup:[1000,280,"Syrup"],
  pineapple:[1000,370,"Pineapple"],mango:[1000,615,"Mango"],grenadine:[750,560,"Grenadine"],
  "ginger-beer":[1000,390,"Ginger beer"],peach:[1000,490,"Peach"],cola:[2000,195,"Cola"],
  vanilla:[1000,900,"Vanilla"],chocolate:[1000,820,"Chocolate"],strawberry:[1000,640,"Strawberry"],
  banana:[1000,550,"Banana"],caramel:[1000,780,"Caramel"],"shake-mix":[3000,880,"Shake mix"],
  orange:[2000,580,"Orange"],soda:[10000,480,"Soda"],berry:[1000,610,"Berry"],
  cranberry:[2000,490,"Cranberry"],"iced-tea":[4000,510,"Iced tea"],"cherry-syrup":[1000,550,"Cherry syrup"],
  raspberry:[1000,605,"Raspberry"],lemonade:[4000,680,"Lemonade"],espresso:[1000,1200,"Espresso"],
  milk:[2000,370,"Milk"],ginger:[1000,520,"Ginger"],pear:[2000,740,"Pear"],
  "sparkling-water":[10000,760,"Sparkling water"],watermelon:[2000,630,"Watermelon"],
  "orange-juice":[2000,575,"Orange juice"],hibiscus:[1000,650,"Hibiscus"],
  "diet-cola":[2000,195,"Diet cola"],"root-beer":[2000,220,"Root beer"],
  "ginger-ale":[2000,215,"Ginger ale"],"apple-juice":[2000,530,"Apple juice"],
  "cold-brew":[2000,860,"Cold brew"]
};
const barList:Record<string,[string,string,string,number]>={
  lager:["pint","dfa130","",0],"amber-ale":["pint","a64718","",0],
  "red-wine":["wine","902748","",0],"white-wine":["wine","edcf89","",0],
  "rum-cola":["rocks","723920","Lime",0],"peach-bellini":["wine","ed9e47","Orange",0],
  sunset:["tall","ed663d","Cherry",0],"citrus-sour":["coupe","d99135","Orange",0],
  "ginger-mule":["rocks","e3b451","Mint",0],island:["hurricane","ffab36","Lime",3400],
  "vanilla-shake":["tall","f6e3bb","Cherry",2700],"chocolate-shake":["tall","925339","Cherry",3200],
  "berry-shake":["hurricane","f584a2","Cherry",2800],"banana-shake":["tall","f5c76d","Cherry",3600],
  orange:["tall","ef781b","Orange",0],berry:["tall","c53058","Mint",0],lime:["tall","96bc36","Lime",0],
  "cherry-cola":["tall","993232","Cherry",0],"vanilla-cola":["tall","9d6535","",0],
  "pink-lemonade":["tall","ed7682","Mint",0],"peach-tea":["tall","bd642a","Orange",0],
  "half-and-half":["tall","ea9334","",0],latte:["mug","c49365","",0],mocha:["mug","854732","",0],
  "hot-cocoa":["mug","642a24","",0],"ginger-spark":["tall","fbbe3f","Mint",0],
  "melon-cooler":["hurricane","e8575d","Lime",0],sunrise:["hurricane","fd9232","Orange",0],
  hibiscus:["tall","a71745","Mint",0]
};
const spirits=new Set(["rum","whiskey","vodka"]);
const alcoholic=new Set([...spirits,"lager","amber-ale","red-wine","white-wine","sparkling-wine"]);
export const stockKey=(label:string)=>label.toLowerCase().replaceAll(" ","-");
// Route by the posted recipe, never its base slot. A one-step draught or
// wine still requires a well. A one-step soft drink stays at the fountain.
export const barIds=catalog.filter(item=>item.kind==="drink" && item.mix &&
  (item.mix.length>1 || item.mix.some(i=>alcoholic.has(stockKey(i.label))))).map(item=>item.id);
const atWell=new Set(barIds);
const cache=new Map<string,Recipe>();
export type Recipe={id:string,label:string,glass:string,color:string,garnish:string,blendMs:number,alcoholic:boolean,
  temperature?:string,modifiers?:string[],iceScoops?:number,shakeStrokes?:number,pendingPriceCents?:number,
  ingredients:{id:string,label:string,ml:number,mlPerSec:number,color:string}[]};

// Recalculate after guest substitutions and when reading already-open tickets.
export function prepSteps(recipe:Recipe){
  const iceScoops=["mug","wine","pint"].includes(recipe.glass) || recipe.temperature==="hot" ||
    recipe.modifiers?.some(m=>/^no[ -]?ice$/i.test(m)) ? 0 : recipe.blendMs?2:1;
  // Built, carbonated drinks stay in the glass. Frozen drinks go to the blender.
  const shakeStrokes=recipe.id==="citrus-sour"?6:["sunset","sunrise","berry"].includes(recipe.id)?4:0;
  return {iceScoops,shakeStrokes};
}

export function barRecipe(id:string):Recipe|undefined{
  if(!atWell.has(id))return;
  if(cache.has(id))return cache.get(id);
  const item=recipeItem(id);
  if(!item?.mix || !Object.hasOwn(barList,id))throw new Error("Missing bar presentation for "+id);
  const [glass,color,garnish,blendMs]=barList[id]!;
  const ingredients=item.mix.map(({label,ml,color})=>{
    const key=stockKey(label);
    if(!products[key])throw new Error("Missing bar product "+key);
    return {id:key,label,ml,color,mlPerSec:glass==="pint"?180:spirits.has(key)||ml<=50?45:90};
  });
  const recipe={id,label:item.label,glass,color,garnish,blendMs,ingredients,
    alcoholic:ingredients.some(i=>alcoholic.has(i.id))};
  Object.assign(recipe,prepSteps(recipe));
  cache.set(id,recipe);
  return recipe;
}

const productsById=Object.entries(products);
export function inventory(db:Database,house:string,now:number){
  const rows=db.prepare("SELECT * FROM bar_stock WHERE restaurant_id=? ORDER BY item").all(house);
  if(rows.length<productsById.length){
    // Existing wells get the new mixers once. Preserve depleted bottles,
    // incoming deliveries and the reserve count on every existing row.
    const stock=db.prepare("INSERT OR IGNORE INTO bar_stock(restaurant_id,item,loaded,reserve) VALUES(?,?,?,?)");
    for(const [key] of productsById)stock.run(house,key,PACK_ML,PACK_ML*2);
    return inventory(db,house,now);
  }
  return rows.map(r=>{
    const id=String(r.item),[size,price,label]=products[id]!;
    const cents=Math.round(price*PACK_ML/size);
    let available=Number(r.loaded),reserve=Number(r.reserve),incoming=Number(r.incoming);
    // An old keg or double-loaded well may exceed the new working volume.
    // Return all paid excess to the rack once, including partial packs.
    if(available>PACK_ML){
      reserve+=available-PACK_ML;
      available=PACK_ML;
      db.prepare("UPDATE bar_stock SET loaded=?,reserve=? WHERE restaurant_id=? AND item=?")
        .run(available,reserve,house,id);
    }
    if(incoming && now>=Number(r.arrives_at)){
      db.prepare("UPDATE bar_stock SET reserve=reserve+incoming,incoming=0,arrives_at=NULL WHERE restaurant_id=? AND item=?")
        .run(house,id);
      reserve+=incoming;
      incoming=0;
    }
    // A leftover fraction from the old pack sizes is prepaid against the
    // next order. It cannot be fitted on the line or promised to a guest.
    const creditMl=reserve%PACK_ML;
    return {id,label,unitMl:PACK_ML,cents,available,reserve:reserve-creditMl,capacity:PACK_ML,
      ...(creditMl?{creditMl,creditCents:Math.floor(creditMl*cents/PACK_ML)}:{}),
      incoming,arrivesAt:incoming?r.arrives_at:null};
  });
}

export function buyBarStock(db:Database,house:string,item:string,count:number,at:number){
  const product=inventory(db,house,at).find(p=>p.id===item);
  if(!product || !Number.isInteger(count) || count<1 || count>12)throw new ApiError(400,"Choose one to twelve units.");
  if(product.incoming)throw new ApiError(409,"A delivery is on the way.");
  if(product.reserve+count*product.unitMl>12*product.unitMl)throw new ApiError(409,"Reserve rack full.");
  const cost=count*product.cents-(product.creditCents??0);
  if(!db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=?")
    .run(cost,house,cost).changes)throw new ApiError(409,"Insufficient restaurant funds.");
  db.prepare("UPDATE bar_stock SET reserve=?,incoming=?,arrives_at=? WHERE restaurant_id=? AND item=?")
    .run(product.reserve,count*product.unitMl,at+60_000,house,item);
  db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
    VALUES(?,?,'bar-stock',?,'supply',?,?)`).run(newId("ledger"),house,-cost,item,at);
}

export function readyBottle(db:Database,house:string,item:string,now:number){
  const p=inventory(db,house,now).find(row=>row.id===item);
  if(p&&p.available>=p.capacity)throw new ApiError(409,"The pack is already full.");
  if(!p || p.reserve<p.unitMl)throw new ApiError(409,"Order a replacement from the office.");
  return p;
}

export function loadBottle(db:Database,house:string,item:string,now:number,maximumWaste=PACK_ML){
  const p=readyBottle(db,house,item,now);
  if(p.available>maximumWaste)throw new ApiError(409,"Another bartender replaced this pack.");
  // The purchase already paid for the whole pack. Never top up or debit
  // the treasury here. A pour during the swap reduces the actual waste.
  db.prepare("UPDATE bar_stock SET reserve=reserve-?,loaded=? WHERE restaurant_id=? AND item=?")
    .run(p.unitMl,p.unitMl,house,item);
  return {restocked:item,unitMl:p.unitMl,discardedMl:p.available,discardedCents:Math.round(p.available*p.cents/p.unitMl)};
}

// Only a committed glass debits ingredients. A long pour costs the full
// amount of stock. No client-supplied scores or quantities are trusted.
export function judgePour(recipe:Recipe,input:Record<string,unknown>,elapsed:number,pourMs=0,blendMs=0){
  const pours=input.pours as {id:string,ms:number}[],blend=Number(input.blendMs);
  const valid=(n:number)=>Number.isSafeInteger(n) && n>=0 && n<=12_000;
  if(!Array.isArray(pours) || pours.length!==recipe.ingredients.length || !valid(blend) ||
    (!!recipe.blendMs!==!!blend) || !["","Lime","Orange","Mint","Cherry"].includes(String(input.garnish)))
    throw new ApiError(400,"Finish the drink first.");
  const {iceScoops,shakeStrokes}=prepSteps(recipe);
  if((input.iceScoops??0)!==iceScoops)throw new ApiError(400,"Check the ice on the ticket.");
  if((input.shakeStrokes??0)!==shakeStrokes)throw new ApiError(400,"Finish shaking the drink.");
  let time=blend+iceScoops*90+shakeStrokes*90,loss=0;
  const used=recipe.ingredients.map((step,i)=>{
    const part=pours[i];
    if(!part || part.id!==step.id || !valid(part.ms) || part.ms===0)throw new ApiError(400,"Follow the recipe in order.");
    time+=part.ms;
    const ml=Math.max(1,Math.round(part.ms*step.mlPerSec/1000));
    const error=Math.abs(ml-step.ml)/step.ml;
    if(error>.50 || (spirits.has(step.id) && ml>step.ml*1.15))throw new ApiError(409,"Measure again before serving.");
    // Timing tolerance affects points only. Stock, spirit and rejection
    // limits above use the actual volume even at maximum skill.
    const grace=pourMs*step.mlPerSec/(1000*step.ml);
    loss+=Math.max(0,error-.035-grace)*125/recipe.ingredients.length;
    return {id:step.id,ml};
  });
  if(elapsed+250<time)throw new ApiError(409,"Finish the pour first.");
  if(recipe.blendMs)loss+=Math.min(35,Math.max(0,Math.abs(blend-recipe.blendMs)-blendMs)/55);
  if(input.garnish!==recipe.garnish)loss+=10;
  return {used,score:Math.max(0,Math.round(100-loss))};
}
