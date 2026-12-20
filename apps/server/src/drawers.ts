import {prepareOnce} from "./statements.js";
import {transaction} from "./database.js";
import {drawerSpace} from "./equipment-ranks.js";
import {restaurantMenu} from "./menu.js";
import {cuts,recipeProtein} from "./protein-cuts.js";
import {ApiError,type Database} from "./types.js";

export type DrawerKind="protein"|"produce";
export const CARRY_SPACE=24;
const kinds:DrawerKind[]=["protein","produce"];
// Space measures the footprint of one portion in a pan or food bin.
const produce=[
  {id:"tomato",label:"Tomato",space:2},{id:"onion",label:"Onion",space:2},
  {id:"basil",label:"Basil",space:1},{id:"cheese",label:"Cheese",space:3}
];
const catalog={
  protein:cuts.map(({protein:id,label})=>({id,label,space:id==="lobster"?5:
    ["steak","pork","lamb","swordfish","cauliflower"].includes(id)?4:
    ["egg","shrimp","scallops","halloumi","vegetables"].includes(id)?2:3})),
  produce
};
const tables={protein:"protein_lots",produce:"ingredient_lots"};
type Lot={id:number;item:string;total:number;ready:number;held:number};
type Portion={id:string;label:string;space:number;ready:number;reserve:number};

export function hasDrawers(db:Database,house:string){
  return !!db.prepare("SELECT 1 FROM kitchen_drawers WHERE restaurant_id=?").get(house);
}

// The lot owns cost, age, quality, cut and quantity. A portion can be
// in the drawer or in a worker's hands. Everything else is in the walk-in.
function lotQuery(kind:DrawerKind){
  const meat=kind==="protein";
  return prepareOnce(`SELECT id,${meat?"protein":"ingredient"} AS item,${meat?"portions":"quantity"} AS total,
      drawer_qty AS ready,COALESCE((SELECT SUM(c.count) FROM stock_carries c WHERE c.${kind}_lot=l.id),0) AS held
    FROM ${tables[kind]} l WHERE restaurant_id=? AND (expires_at IS NULL OR expires_at>?) ${meat?"":"AND whole=0"}
    ORDER BY ${meat?"reserved DESC,":""}expires_at IS NULL,expires_at,${meat?"ABS(thickness)":"prep_day"},id`);
}
const lotReads={protein:lotQuery("protein"),produce:lotQuery("produce")};
const drawerRank=prepareOnce(`SELECT MAX(equipment_rank) AS rank FROM object_instances
  WHERE restaurant_id=? AND drawer_kind=?`);
function lots(db:Database,house:string,kind:DrawerKind){
  return lotReads[kind](db).all(house,Date.now()) as unknown as Lot[];
}

// Installed drawer hardware still holds its contents while the appliance
// needs a repair. Removing or downgrading it returns excess to the walk-in.
function drawer(db:Database,house:string,kind:DrawerKind,rows:Lot[]){
  const rank=drawerRank(db).get(house,kind)?.rank;
  let used=0,held=0;
  const items:Portion[]=[];
  for(const product of catalog[kind]){
    let ready=0,reserve=0,present=false;
    for(const lot of rows)if(lot.item===product.id){
      present=true;
      ready+=lot.ready;
      reserve+=lot.total-lot.ready-lot.held;
      held+=lot.held*product.space;
    }
    if(present){
      used+=ready*product.space;
      items.push({...product,ready,reserve});
    }
  }
  return {kind,capacity:drawerSpace(Number(rank??1)),used,held,items};
}

export function drawerView(db:Database,house:string){
  return hasDrawers(db,house)?kinds.map(kind=>drawer(db,house,kind,lots(db,house,kind))):[];
}

function move(db:Database,kind:DrawerKind,id:number,count:number){
  db.prepare(`UPDATE ${tables[kind]} SET drawer_qty=drawer_qty+? WHERE id=?`).run(count,id);
}

export function ensureDrawers(db:Database,house:string){
  if(hasDrawers(db,house))return;
  transaction(db,()=>{
    if(!db.prepare("INSERT OR IGNORE INTO kitchen_drawers(restaurant_id) VALUES(?)").run(house).changes)return;
    // The first shift starts partly stocked, with room to prep. Rotate
    // across recipes so the largest shipment cannot crowd out other dishes.
    const menu=restaurantMenu(db,house);
    const active=new Set<string|null>(menu.mains.map(id=>recipeProtein(id,menu)));
    for(const kind of kinds){
      const rows=lots(db,house,kind);
      const {items,capacity}=drawer(db,house,kind,rows);
      if(kind==="protein")items.sort((a,b)=>Number(active.has(b.id))-Number(active.has(a.id)));
      let free=capacity/2;
      const counts=new Map<number,number>();
      while(true){
        let changed=false;
        for(const item of items){
          if(item.space>free)continue;
          const lot=rows.find(l=>l.item===item.id && l.ready<l.total);
          if(!lot)continue;
          lot.ready++;
          counts.set(lot.id,(counts.get(lot.id)??0)+1);
          changed=true;
          free-=item.space;
        }
        if(!changed)break;
      }
      for(const [id,count] of counts)move(db,kind,id,count);
    }
  });
}

// New prep fills free slots. Deliveries never refill a drawer on their own.
export function stockPrepared(db:Database,house:string,kind:DrawerKind,id:number,count:number){
  if(!hasDrawers(db,house))return count;
  const rows=lots(db,house,kind);
  const lot=rows.find(l=>l.id===id);
  if(!lot)return 0;
  const {used,held,items,capacity}=drawer(db,house,kind,rows);
  const space=items.find(i=>i.id===lot.item)!.space;
  const n=Math.min(count,lot.total-lot.held-lot.ready,Math.floor(Math.max(0,capacity-used-held)/space));
  if(n)move(db,kind,id,n);
  return n;
}

export function stockInTransit(db:Database,house:string,kind:DrawerKind,item?:string){
  const rows=lots(db,house,kind);
  if(item===undefined)return drawer(db,house,kind,rows).held;
  return rows.reduce((n,l)=>n+(l.item===item?l.held:0),0);
}

function checkShift(db:Database,house:string,shift:string){
  if(!hasDrawers(db,house) || !db.prepare(`SELECT 1 FROM service_shifts WHERE id=? AND restaurant_id=? AND state='open'`).get(shift,house))
    throw new ApiError(409,"That kitchen is unavailable.");
}

const carriedStock=prepareOnce(`SELECT COALESCE(p.protein,v.ingredient) item, SUM(c.count) n,
      CASE WHEN p.id IS NULL THEN 'produce' ELSE 'protein' END kind
    FROM stock_carries c LEFT JOIN protein_lots p ON p.id=c.protein_lot
    LEFT JOIN ingredient_lots v ON v.id=c.produce_lot
    WHERE c.shift_id=? AND c.worker_id=? AND (COALESCE(p.expires_at,v.expires_at) IS NULL OR COALESCE(p.expires_at,v.expires_at)>?)
    GROUP BY item,kind`);

export function stockCarry(db:Database,shift:string,worker:string){
  const carried=carriedStock(db).get(shift,worker,Date.now());
  if(!carried)return null;
  const kind=carried.kind as DrawerKind,item=String(carried.item);
  const {label,space}=catalog[kind].find(i=>i.id===item)!;
  return {kind,item,label,count:Number(carried.n),space,workerId:worker};
}

export function returnStock(db:Database,shift:string,worker?:string){
  if(worker===undefined)db.prepare("DELETE FROM stock_carries WHERE shift_id=?").run(shift);
  else db.prepare("DELETE FROM stock_carries WHERE shift_id=? AND worker_id=?").run(shift,worker);
}

export function pickStock(db:Database,house:string,shift:string,worker:string,kind:unknown,item:unknown,count:unknown){
  if((kind!=="protein" && kind!=="produce") || typeof item!=="string" || !worker ||
      typeof count!=="number" || !Number.isSafeInteger(count) || count<1)
    throw new ApiError(400,"Choose a food and a whole number of portions.");
  return transaction(db,()=>{
    checkShift(db,house,shift);
    if(stockCarry(db,shift,worker))throw new ApiError(409,"Put away the stock you're carrying first.");
    returnStock(db,shift,worker); // Retire any expired load still awaiting the spoilage sweep.
    const rows=lots(db,house,kind),{items,held,capacity}=drawer(db,house,kind,rows);
    const product=items.find(i=>i.id===item);
    if(!product || count>product.reserve)throw new ApiError(409,"There isn't that much left in the walk-in.");
    if(count*product.space>CARRY_SPACE)throw new ApiError(400,"Take a smaller load.");
    if((product.ready+count)*product.space+held>capacity)throw new ApiError(409,"That drawer has no room for this load.");
    const put=db.prepare(`INSERT INTO stock_carries(shift_id,worker_id,${kind}_lot,count) VALUES(?,?,?,?)`);
    let pending=count;
    for(const lot of rows)if(lot.item===item){
      const n=Math.min(pending,lot.total-lot.ready-lot.held);
      if(n>0)put.run(shift,worker,lot.id,n);
      pending-=n;
      if(!pending)break;
    }
    return stockCarry(db,shift,worker)!;
  });
}

export function trimDrawer(db:Database,house:string,kind:DrawerKind,item?:string,incoming=0){
  const rows=lots(db,house,kind),{items,used,capacity}=drawer(db,house,kind,rows);
  // Return surplus from other bins first. Keep older portions on the line.
  let need=used+incoming-capacity;
  if(need>0){
    const others=items.filter(i=>i.id!==item && i.ready>0);
    rows.reverse();
    while(need>0){
      const surplus=others.sort((a,b)=>b.ready*b.space-a.ready*a.space)[0];
      if(!surplus?.ready)throw new ApiError(409,"The drawer filled up. Return this load to the walk-in.");
      const lot=rows.find(l=>l.item===surplus.id && l.ready>0)!;
      move(db,kind,lot.id,-1);
      lot.ready--;surplus.ready--;need-=surplus.space;
    }
  }
  return rows;
}

export function dropStock(db:Database,house:string,shift:string,worker:string){
  return transaction(db,()=>{
    checkShift(db,house,shift);
    const carried=stockCarry(db,shift,worker);
    if(!carried)throw new ApiError(409,"Collect stock at the walk-in first.");
    const {kind,item,count,space}=carried;
    const rows=trimDrawer(db,house,kind,item,count*space);
    for(const row of db.prepare(`SELECT ${kind}_lot AS id,count FROM stock_carries WHERE shift_id=? AND worker_id=?`).all(shift,worker)){
      if(rows.some(l=>l.id===row.id))move(db,kind,Number(row.id),Number(row.count));
    }
    returnStock(db,shift,worker);
    return carried;
  });
}
