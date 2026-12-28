import {stairFootprint,type CommercialSite} from "./commercial-site-record.js";
import {STOREY} from "./commercial-walk.js";
import {barSections} from "./dining-tables.js";
import type {ContentRegistry} from "./content.js";
import {ApiError,type Database} from "./types.js";
import {midnight,worldDate,dateLabel} from "./calendar.js";
import {newId,transaction} from "./database.js";
import {floorAccess} from "./floor-visits.js";
import {markWorkPoints,near,workStop} from "./floor-work.js";
import {recoveryLayout} from "./recovery-spots.js";
import {amenities} from "./facilities.js";
import {canHeat} from "./burners.js";

// Store the restaurant-wide kit with other purchased supplies. It doesn't
// occupy a furnishing bay and stays with the restaurant on a sale.
export const TABLET_SKU="service-tablets";
export const TABLET_PRICE=120_000;
export const TABLET_MONTHLY=2_400;

// Renew on the same New York calendar day. A January 31 purchase renews
// on the last day of February, then on March 31.
function nextBill(at:number,day:number){
  const {year,month}=worldDate(at);
  const last=new Date(Date.UTC(year,month+1,0)).getUTCDate();
  return midnight(Date.UTC(year,month,Math.min(last,day))/86_400_000);
}

function debit(db:Database,id:string,at:number,purchase=false){
  const cents=purchase?TABLET_PRICE:TABLET_MONTHLY;
  if(!db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=? AND treasury_cents>=?")
    .run(cents,id,cents).changes)return false;
  db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
    VALUES(?,?,?,?,'supply',?,?)`).run(newId("ledger"),id,purchase?"handheld-pos":"handheld-pos-renewal",-cents,TABLET_SKU,at);
  return true;
}

// Calendar catch-up runs before the next service day, even on closed days.
// Stop at the first unpaid period. No arrears or surprise retry after a sale.
export function settleTablets(db:Database,now:number,house?:string){
  const due=db.prepare(`SELECT h.restaurant_id,h.billing_day,h.paid_until FROM handheld_pos h
    JOIN restaurants r ON r.id=h.restaurant_id WHERE r.status='active' AND h.auto_renew=1
    AND h.paid_until<=? AND (? IS NULL OR h.restaurant_id=?)`).all(now,house??null,house??null);
  if(!due.length)return;
  transaction(db,()=>{
    for(const row of due){
      const id=String(row.restaurant_id),day=Number(row.billing_day);
      let until=Number(row.paid_until);
      while(until<=now && debit(db,id,until))until=nextBill(until,day);
      db.prepare("UPDATE handheld_pos SET paid_until=?,auto_renew=? WHERE restaurant_id=?").run(until,Number(until>now),id);
    }
  });
}

export function serviceTablets(db:Database,id:string,now=Date.now()){
  const row=db.prepare(`SELECT h.paid_until,h.auto_renew FROM restaurant_supplies s
    LEFT JOIN handheld_pos h USING(restaurant_id,sku) WHERE s.restaurant_id=? AND s.sku=?`).get(id,TABLET_SKU);
  const owned=!!row;
  let renewsAt=row?.paid_until==null?null:Number(row.paid_until);
  if(owned && !renewsAt){
    // An older outright purchase gets a month to opt in. Never silently
    // enroll a previous owner in recurring charges.
    const day=worldDate(now).day;
    renewsAt=nextBill(now,day);
    db.prepare("INSERT INTO handheld_pos(restaurant_id,billing_day,paid_until,auto_renew) VALUES(?,?,?,0)").run(id,day,renewsAt);
  }
  const autoRenew=!!row?.auto_renew;
  if(autoRenew && renewsAt && renewsAt<=now){
    settleTablets(db,now,id);
    const updated=db.prepare("SELECT paid_until,auto_renew FROM handheld_pos WHERE restaurant_id=?").get(id)!;
    renewsAt=Number(updated.paid_until);
    if(!updated.auto_renew)return {...rates,owned,tablets:false,autoRenew:false,renewsAt,renewalDate:null};
  }
  const tablets=renewsAt!=null && renewsAt>now;
  return {...rates,owned,tablets,autoRenew,renewsAt,renewalDate:tablets?dateLabel(worldDate(renewsAt!).ordinal):null};
}
const rates={priceCents:TABLET_PRICE,monthlyCents:TABLET_MONTHLY};

// Called inside the owner-authorized supplier transaction. Buying hardware
// includes a month. Restarting a lapsed subscription never buys it twice.
export function changeTablets(db:Database,id:string,action:string,now:number){
  const kit=serviceTablets(db,id,now);
  const buy=action==="buyTablets";
  if(buy && kit.owned)throw new ApiError(409,"Handheld POS already purchased.");
  if(!buy && !kit.owned)throw new ApiError(409,"Buy handheld POS first.");
  if(buy || action==="renewTablets"){
    if(kit.tablets)throw new ApiError(409,"Handheld POS is already active.");
    if(!debit(db,id,now,buy))throw new ApiError(409,"Insufficient restaurant funds.");
    if(buy)db.prepare("INSERT INTO restaurant_supplies(restaurant_id,sku) VALUES(?,?)").run(id,TABLET_SKU);
    const day=worldDate(now).day;
    db.prepare(`INSERT INTO handheld_pos(restaurant_id,billing_day,paid_until,auto_renew) VALUES(?,?,?,1)
      ON CONFLICT(restaurant_id) DO UPDATE SET billing_day=excluded.billing_day,paid_until=excluded.paid_until,auto_renew=1`)
      .run(id,day,nextBill(now,day));
  }else{
    if(!kit.tablets)throw new ApiError(409,"Renew handheld POS to restart service.");
    db.prepare("UPDATE handheld_pos SET auto_renew=? WHERE restaurant_id=?").run(Number(action==="enableTablets"),id);
  }
}

const faces=[[0,1],[-1,0],[0,-1],[1,0]] as const;
const sides=["south","west","north","east"];
type Layout=Record<string,unknown> & {objects:Record<string,unknown>[]};
type Terminal={id:string,definitionId:"pos-terminal",x:number,y:number,rotation:number,level?:number};
type Worker={x:number,y:number,elevation:number};

// Pick a reachable floor cell beside the counter, with a distinct standing
// point on the screen side. Reject any cut that would disconnect an aisle.
function placeTerminal(layout:Layout,reg:ContentRegistry,anchor:string,occupied:Worker[]):Terminal|undefined{
  const plan={...layout,...recoveryLayout(layout,reg),walkToWork:true};
  const access=floorAccess(plan,reg.furnitureById);
  if(!access)return;
  const {width,height,room,reachable,reached,fixtures,interactionPoints,blocked}=access;
  const counter=fixtures.find(f=>f.id===anchor);
  if(!counter)return;
  const level=counter.level,offset=level*width*height;
  const layer=(layout.site as CommercialSite|undefined)?.upper?.[level-1];
  if(level&&!layer)return;
  const index=(x:number,y:number)=>access.index(x,y,level);
  const dock=level?null:amenities(layout,reg).janitorDock;
  const clear=new Set([...stairFootprint({site:layout.site},width,level)].map(n=>n+offset));
  const tiles=layer?.cells??layout.cells as {x:number;y:number}[];
  const finished=layout.site?new Set(tiles.map(c=>index(c.x,c.y))):null;
  // Keep the included terminal out of the guest aisle and leave room to
  // extend either end by a two-stool section plus its aisles.
  for(const {def,x,y,w,h,turn,level:storey} of fixtures){
    if(storey!==level)continue;
    if(!barSections.has(def.id) && def.id!=="bar-well")continue;
    const dx=turn%2?1:3,dy=turn%2?3:1;
    for(let cy=y-dy;cy<y+h+dy;cy++)for(let cx=x-dx;cx<x+w+dx;cx++){
      if(cx>=0 && cx<width && cy>=0 && cy<access.height)clear.add(index(cx,cy));
    }
  }
  for(const wall of layer?.walls??plan.walls){
    if(!["door","arch","service-door"].includes(wall.openingType))continue;
    const [dx,dy]=faces[sides.indexOf(wall.edge)]!;
    clear.add(index(wall.x,wall.y));
    clear.add(index(wall.x+dx,wall.y+dy));
  }
  const approaches=new Set(Object.values(interactionPoints).flat().filter(p=>(p.elevation??0)===level*STOREY)
    .map(p=>index(Math.floor(p.x),Math.floor(p.y))));
  const candidates:(Terminal & {score:number})[]=[];
  const id=newId("pos");
  for(const cell of reachable){
    if(finished&&!finished.has(cell))continue;
    const x=cell%width,y=Math.floor((cell-offset)/width);
    if(clear.has(cell) || approaches.has(cell) || ["restroom","janitor"].includes(room[cell]!))continue;
    const cold=level?null:plan.walkIn;
    if(cold && x>=cold.x && x<cold.x+cold.width && y>=cold.y && y<cold.y+cold.height)continue;
    if(dock && Math.abs(x+.5-dock.x)<1 && Math.abs(y+.5-dock.y)<1)continue;
    if(occupied.some(p=>Math.abs(p.elevation-level*STOREY)<.2 && Math.abs(x+.5-p.x)<.71 && Math.abs(y+.5-p.y)<.71))continue;
    const distance=Math.hypot(x+.5-counter.x-counter.w/2,y+.5-counter.y-counter.h/2);
    for(const [turn,[dx,dy]] of faces.entries()){
      const front=index(x+dx,y+dy);
      if(!reached[front] || (blocked[cell]! & (1<<((turn+1)%4))) || clear.has(front))continue;
      const score=distance+(turn===counter.turn?0:1)+(room[cell]==="dining"?0:4)+
        (approaches.has(front)?5:0)+(reached[index(x+dx*2,y+dy*2)]?0:1)+(blocked[cell]?0:1);
      candidates.push({id,definitionId:"pos-terminal",x,y,rotation:turn*90,score,...(level?{level}:{})});
    }
  }
  candidates.sort((a,b)=>a.score-b.score || a.y-b.y || a.x-b.x);
  for(const {score,...terminal} of candidates){
    const next=floorAccess({...plan,objects:[...layout.objects,terminal]},reg.furnitureById);
    if(next?.interactionPoints[id]?.length && next.reachable.length===reachable.length-1)return terminal;
  }
}

// A free-standing unit is saved like other furniture. Existing owner purchases
// remain usable, and moving a host stand never moves a terminal with it.
export function posLayout(db:Database,reg:ContentRegistry,id:string,layout:Layout){
  const kit=serviceTablets(db,id);
  let terminalIds=layout.objects.filter(o=>o.definitionId==="pos-terminal" && canHeat(String(o.state),Number(o.wear))).map(o=>String(o.id));
  // A decorative POS on an older floor may face a wall. Keep the purchase,
  // but only let it replace the included equipment if a worker can use it.
  if(terminalIds.length && !terminalIds.some(unit=>unit.startsWith("pos_"))){
    const current=floorAccess({...layout,...recoveryLayout(layout,reg),walkToWork:true},reg.furnitureById);
    terminalIds=terminalIds.filter(unit=>current?.interactionPoints[unit]?.length);
  }
  if(terminalIds.length)return {...kit,terminalIds};
  const anchors=["service-station","host-stand","pass"].flatMap(sku=>
    layout.objects.filter(o=>o.definitionId===sku).map(o=>String(o.id)));
  if(!anchors.length){
    const table=layout.objects.find(o=>(reg.furnitureById.get(String(o.definitionId))?.stats.seats??0)>0);
    if(table)anchors.push(String(table.id));
  }
  if(!anchors.length)return {...kit,terminalIds};
  const occupied=db.prepare(`SELECT position_x x,position_y y,p.elevation FROM shift_presences p
    JOIN service_shifts s ON p.service_shift_id=s.id WHERE s.restaurant_id=? AND p.left_at IS NULL`).all(id) as Worker[];
  // Check the permanent positions and any slides already present on an old save.
  const slides=db.prepare("SELECT object_id id,x,y FROM active_table_slides WHERE restaurant_id=?").all(id);
  const base={...layout,tableSlides:[]};
  transaction(db,()=>{
    const now=Date.now();
    for(const anchor of anchors){
      const level=layout.objects.find(o=>o.id===anchor)?.level??0;
      if(layout.objects.filter(o=>(o.level??0)===level).length>=Number(layout.objectLimit))continue;
      const terminal=placeTerminal(base,reg,anchor,occupied);
      if(!terminal)continue;
      if(slides.length){
        const before={...base,...recoveryLayout(base,reg),tableSlides:slides,walkToWork:true};
        const current=floorAccess(before,reg.furnitureById);
        const after=floorAccess({...before,objects:[...base.objects,terminal]},reg.furnitureById);
        if(!current || !after?.interactionPoints[terminal.id]?.length || after.reachable.length!==current.reachable.length-1)continue;
      }
      db.prepare(`INSERT INTO object_instances(id,restaurant_id,definition_id,grid_x,grid_y,rotation,placed_at,updated_at,level)
        VALUES(?,?,?,?,?,?,?,?,?)`).run(terminal.id,id,terminal.definitionId,terminal.x,terminal.y,terminal.rotation,now,now,terminal.level??0);
      // The included equipment has no purchase value or monthly ownership charge.
      db.prepare("DELETE FROM house_assets WHERE source='object_instances' AND unit=?").run(terminal.id);
      layout.objects.push({...terminal,wear:0,state:"operational",primaryColor:null,secondaryColor:null,
        rank:1,rarity:"common",width:1,height:1});
      terminalIds.push(terminal.id);
      if(terminalIds.length===2)break;
    }
  });
  return {...kit,terminalIds};
}

export function canUsePos(layout:Record<string,unknown>,registry:ContentRegistry,worker:unknown,objectId?:unknown):boolean{
  const pos=layout.pos as ReturnType<typeof posLayout>|undefined;
  if(!pos)return false;
  if(pos.tablets)return true;
  markWorkPoints(layout,registry);
  return pos.terminalIds.some(id=>{
    if(objectId && objectId!==id)return false;
    const terminal=workStop(layout,registry,"",{},0,id);
    return !!terminal && near(worker,terminal,layout);
  });
}
