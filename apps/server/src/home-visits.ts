import {randomBytes} from "node:crypto";
import {exteriorDoor,homeSnapshot,insetDoor,readResidencePlan} from "./home-snapshot.js";
import {sleepHere,wakePosition} from "./home-sleep.js";
import {visitorLimit} from "./home-occupancy.js";
import {characterLook} from "./character-look.js";
import {newId,transaction} from "./database.js";
import {apartmentUnit,location,parcelAt,residencePoint,streetAddress} from "./district-lots.js";
import {cityLot,isCityLot} from "./city-world.js";
import {cityRoomPoint} from "./city-home-frame.js";
import {cityPlayer} from "./city-presence.js";
import {requireCityGround} from "./property-sign.js";
import {leaveStreet,nearbyStreetPlayers,streetPlayer} from "./street-presence.js";
import {furnishings,furnitureById,homeFloors,storageLimit} from "./home-layout.js";
import {changeHousing,ensureResidence,homeModel,housing,rearrangeHome} from "./housing.js";
import {useWardrobe} from "./home-wardrobe.js";
import {Parlor} from "./parlor.js";
import {assertCanShop,equippedStyles,wardrobeSummary} from "./style-shop.js";
import {ApiError,type Database} from "./types.js";

// Keep the enclosed rectangles for each active custom address. The
// grant applies at a physical doorway, never at the edge of a large yard.
const visitRoofs=new WeakMap<Database,Map<string,{version:number;levels:number[][][]}>>();
function underRoof(db:Database,owner:string,version:number,room:{x:number;y:number;floor:number}){
  let cache=visitRoofs.get(db);
  if(!cache){cache=new Map();visitRoofs.set(db,cache);}
  let item=cache.get(owner);
  if(!item||item.version!==version){
    const row=db.prepare("SELECT layout_json,tenure,listing_id FROM player_housing WHERE character_id=?").get(owner)!;
    const plan=readResidencePlan(String(row.layout_json),row.tenure,row.listing_id,"suburb");
    const levels=homeSnapshot(plan,false).levels.map(level=>level.cover??(level.gaps?[]:[[0,0,plan.width,plan.height]]));
    item={version,levels};
    if(cache.size>=128)cache.delete(cache.keys().next().value!);
    cache.set(owner,item);
  }
  return item.levels[room.floor]?.some(r=>room.x>=r[0]!&&room.x<r[0]!+r[2]!&&room.y>=r[1]!&&room.y<r[1]!+r[3]!);
}

const invitationMs=30*60*1000;
const presenceMs=20_000;
type Body=Record<string,unknown>;

// A contact code lets the owner address an invitation without exposing a
// directory of account names. The receiving character must still accept.
function friendCode(db:Database,id:string){
  const known=db.prepare("SELECT code FROM home_codes WHERE character_id=?").get(id);
  if(known)return String(known.code);
  const add=db.prepare("INSERT OR IGNORE INTO home_codes(character_id,code) VALUES(?,?)");
  for(let attempt=0;attempt<3;attempt++){
    const code=randomBytes(5).toString("hex").toUpperCase();
    if(add.run(id,code).changes)return code;
  }
  throw new ApiError(503,"Try getting your friend code again.");
}

export function accessibleHomes(db:Database,id:string,now=Date.now()){
  return db.prepare(`SELECT a.owner_id,c.name AS owner_name,h.listing_id,h.region_id,r.name AS region_name,
      a.invite_until,a.can_move,s.site_id,s.lot,s.address,s.unit_floor,b.character_id AS resident
    FROM home_access a JOIN characters c ON c.id=a.owner_id JOIN player_housing h ON h.character_id=a.owner_id
    JOIN regions r ON r.id=h.region_id LEFT JOIN residential_sites s ON s.character_id=h.character_id
    LEFT JOIN home_sleep b ON b.character_id=a.visitor_id AND b.owner_id=a.owner_id
    WHERE a.visitor_id=? AND (a.invite_until IS NULL OR a.invite_until>?)
    ORDER BY a.invite_until DESC,c.name,a.owner_id`).all(id,now).map(row=>({
      ownerId:String(row.owner_id),ownerName:String(row.owner_name),name:homeModel(String(row.listing_id)).name,
      regionId:String(row.region_id),regionName:String(row.region_name),siteId:String(row.site_id??""),canMove:Boolean(row.can_move),
      address:row.lot==null?"":String(row.address??streetAddress(Number(row.lot),String(row.region_id))),
      ...(isCityLot(row.lot)?{cityLot:true,parcel:parcelAt(row.lot,"single",row.address,String(row.region_id)),
        ...(row.unit_floor?{apartmentFloor:Number(row.unit_floor)}:{})}:{}),
      ...(row.resident?{resident:true}:{}),access:row.invite_until===null?"key" as const:"invite" as const,expiresAt:row.invite_until
    }));
}

function contacts(db:Database,id:string,now:number){
  return db.prepare(`WITH contacts AS (
      SELECT visitor_id AS id FROM home_access WHERE owner_id=?
      UNION SELECT character_id FROM crew_members WHERE leader_id=(SELECT leader_id FROM crew_members WHERE character_id=?)
    )
    SELECT c.id,c.name,a.invite_until,a.visitor_id,a.can_move,p.character_id AS here,b.character_id AS resident
    FROM contacts t JOIN characters c ON c.id=t.id
    LEFT JOIN home_access a ON a.owner_id=? AND a.visitor_id=t.id
    LEFT JOIN home_sleep b ON b.owner_id=a.owner_id AND b.character_id=t.id
    LEFT JOIN home_visitors p ON p.owner_id=? AND p.character_id=t.id AND p.expires_at>?
    WHERE c.id<>? ORDER BY here IS NOT NULL DESC,c.name,c.id`).all(id,id,id,id,now,id).map(row=>{
      const access=!row.visitor_id?"none":row.invite_until===null?"key":row.here||Number(row.invite_until)>now?"invite":"none";
      return {id:String(row.id),name:String(row.name),access,canMove:access!=="none" && Boolean(row.can_move),
        here:!!row.here,...(row.resident?{resident:true}:{}),expiresAt:row.invite_until};
    });
}

export function visitDirectory(db:Database,id:string,now=Date.now()){
  return {code:friendCode(db,id),friends:contacts(db,id,now),homes:accessibleHomes(db,id,now),wardrobe:wardrobeSummary(db,id)};
}

export function currentPresence(db:Database,id:string,now=Date.now()){
  const row=db.prepare("SELECT owner_id FROM home_visitors WHERE character_id=? AND expires_at>?").get(id,now);
  return row?String(row.owner_id):null;
}

export function leaveHome(db:Database,id:string){
  db.prepare("DELETE FROM home_visitors WHERE character_id=?").run(id);
}

function revoke(db:Database,owner:string,guest:string){
  // Preserve the contact for the next visit. Reissuing a key starts a fresh
  // visit, so a delayed save from the previous visit is never accepted.
  db.prepare("UPDATE home_access SET invite_until=0,can_move=0 WHERE owner_id=? AND visitor_id=?").run(owner,guest);
  db.prepare("DELETE FROM home_visitors WHERE owner_id=? AND character_id=?").run(owner,guest);
}

function grant(db:Database,id:string,body:Body,now:number){
  const residence=db.prepare("SELECT tenure FROM player_housing WHERE character_id=? AND tenure IS NOT NULL").get(id);
  if(!residence)throw new ApiError(409,"Choose a home before inviting friends.");
  const {access,canMove=false}=body;
  if((access!=="key"&&access!=="invite"&&access!=="none")||typeof canMove!=="boolean")
    throw new ApiError(400,"Choose the visit and furniture permissions.");
  if(canMove && access!=="none" && residence.tenure==="family")throw new ApiError(403,"Family furniture stays in place.");
  const code=typeof body.code==="string"?body.code.trim().toUpperCase():"";
  const friend=code?db.prepare("SELECT character_id AS id FROM home_codes WHERE code=?").get(code)
    :contacts(db,id,now).find(c=>c.id===body.friendId);
  if(!friend||friend.id===id)throw new ApiError(404,"Choose a friend or check their code.");
  const guest=String(friend.id);
  if(access==="none"){
    Parlor.checkHomeEdit(db,id,id,guest);
    return revoke(db,id,guest);
  }
  // Switching a current visitor to a one-time pass lets them finish this
  // visit. Changing rearrange rights must not issue an extra admission.
  const until=access==="key"?null:currentPresence(db,guest,now)===id?0:now+invitationMs;
  db.prepare(`INSERT INTO home_access(owner_id,visitor_id,invite_until,can_move) VALUES(?,?,?,?)
    ON CONFLICT(owner_id,visitor_id) DO UPDATE SET invite_until=excluded.invite_until,can_move=excluded.can_move`)
    .run(id,guest,until,Number(canMove));
}

// Search from the entrance, staying on the entry side of internal walls.
// This also avoids placing the camera inside a friend who just came in.
function arrival(db:Database,owner:string,width:number,height:number,door:unknown){
  const people=db.prepare("SELECT x,y FROM home_visitors WHERE owner_id=? AND floor=0").all(owner);
  const occupied=(x:number,y:number)=>people.some(p=>Math.hypot(Number(p.x)-x-.5,Number(p.y)-y-.5)<1.35);
  let x0=Math.floor(width/2),y0=height-1,yaw=0;
  const front=door===undefined||Array.isArray(door)&&door.length===2&&door[0]===2&&door[1]===x0;
  if(front&&!occupied(x0,y0))return [x0+.5,y0+.5,yaw] as const;
  const saved=db.prepare(`SELECT h.layout_json,h.tenure,h.listing_id,s.area FROM player_housing h
    LEFT JOIN residential_sites s USING(character_id) WHERE h.character_id=?`).get(owner)!;
  const plan=readResidencePlan(String(saved.layout_json),saved.tenure,saved.listing_id,saved.area);
  let yard:Uint8Array|undefined;
  if(!front){
    // The street may still show a removed door. Never accept coordinates
    // or an interior partition, and roll back a one-use invite on failure.
    const wall=Array.isArray(door)&&door.length===2&&(insetDoor(plan,door[0],door[1])??plan.walls.find(w=>{
      const key=exteriorDoor(plan,w);
      return key&&key[0]===door[0]&&key[1]===door[1];
    }));
    if(!wall)throw new ApiError(409,"That entrance has changed. Use the front door.");
    x0=wall.x;
    y0=wall.y;
    if("yard" in wall)yard=wall.yard;
    yaw=[Math.PI,Math.PI/2,0,-Math.PI/2][door[0]]!;
    if(!occupied(x0,y0))return [x0+.5,y0+.5,yaw] as const;
  }
  const blocked=new Set<number>(),cuts=new Set<number>();
  if(plan.stairs){
    const s=plan.stairs;
    for(let dy=0;dy<s.height;dy++)for(let dx=0;dx<s.width;dx++)blocked.add((s.y+dy)*width+s.x+dx);
  }
  for(const w of plan.walls)if(w.openingType!=="door"&&(w.edge==="east"||w.edge==="south"))
    cuts.add(2*(w.y*width+w.x)+Number(w.edge==="south"));
  for(const obj of plan.objects){
    const def=furnitureById.get(obj.definitionId)!;
    if(def.carpet)continue;
    for(let x=Math.floor(obj.x);x<obj.x+(obj.rotation%180?def.height:def.width);x++)
      for(let y=Math.floor(obj.y);y<obj.y+(obj.rotation%180?def.width:def.height);y++)
        blocked.add(y*width+x);
  }
  const queue=new Set([y0*width+x0]);
  for(const pos of queue){
    const x=pos%width,y=Math.floor(pos/width);
    if(!occupied(x,y))return [x+.5,y+.5,yaw] as const;
    // Two visitors using the same door must both land inside the room.
    const step=(n:number,edge:number)=>{if(!yard?.[n]&&!blocked.has(n)&&!cuts.has(edge))queue.add(n);};
    if(y)step(pos-width,2*(pos-width)+1);
    if(x)step(pos-1,2*(pos-1));
    if(x<width-1)step(pos+1,2*pos);
    if(y<height-1)step(pos+width,2*pos+1);
  }
  return [x0+.5,y0+.5,yaw] as const;
}

function enter(db:Database,id:string,owner:string,session:string,now:number,door:unknown,
    walking?:ReturnType<typeof cityRoomPoint>){
  assertCanShop(db,id);
  if(db.prepare("SELECT 1 FROM shift_presences WHERE character_id=? AND left_at IS NULL").get(id))
    throw new ApiError(409,"Leave the restaurant before visiting a home.");
  const prior=db.prepare("SELECT owner_id,session_id FROM home_visitors WHERE character_id=?").get(id);
  if(prior && prior.session_id!==session)throw new ApiError(409,"This character is already visiting from another session.");
  if(id!==owner){
    if(prior?.owner_id!==owner){
      const access=db.prepare("SELECT invite_until FROM home_access WHERE owner_id=? AND visitor_id=?").get(owner,id);
      if(!access || (access.invite_until!==null && Number(access.invite_until)<=now))
        throw new ApiError(403,"Ask for a new invitation.");
      const count=db.prepare("SELECT COUNT(*) AS n FROM home_visitors WHERE owner_id=? AND character_id<>?").get(owner,owner);
      if(Number(count!.n)>=visitorLimit)throw new ApiError(409,"Eight guests are already visiting. Try again later.");
      if(access.invite_until!==null)
        db.prepare("UPDATE home_access SET invite_until=0 WHERE owner_id=? AND visitor_id=?").run(owner,id);
    }
  }
  const profile=db.prepare("SELECT * FROM characters WHERE id=?").get(id)!;
  const appearance=characterLook(profile,equippedStyles(db,id));
  const visitId=(walking?"city-":"")+newId("visit");
  if(prior)leaveHome(db,id);
  // Do not re-enter moved buildings or resume into someone else's avatar.
  // An explicit street entrance takes precedence over a return marker.
  const wake=door===undefined&&!walking?wakePosition(db,id,owner):undefined;
  const saved=door!==undefined||wake||walking?undefined:db.prepare(`SELECT d.x,d.z,d.yaw,d.floor FROM district_returns d
    JOIN residential_sites s ON s.site_id=d.site_id JOIN player_housing h ON h.character_id=s.character_id
    WHERE d.kind='home' AND d.character_id=? AND s.character_id=? AND h.version=d.version AND NOT EXISTS (
      SELECT 1 FROM home_visitors v WHERE v.owner_id=s.character_id AND v.floor=d.floor AND
        abs(v.x-d.x)<1 AND abs(v.y-d.z)<1)`).get(id,owner);
  // Cache the actual saved dimensions once per visit. An existing home can
  // predate the current studio or land size. No JSON reads on pose updates.
  const levels=db.prepare(`SELECT 1+coalesce(json_array_length(layout_json,'$.upperFloors'),0) AS n,
    json_extract(layout_json,'$.width') AS w,json_extract(layout_json,'$.height') AS h
    FROM player_housing WHERE character_id=?`).get(owner)!;
  const width=Number(levels.w),height=Number(levels.h);
  const start=walking??wake;
  const [x,y,yaw]=start?[start.x,start.y,start.yaw] as const:saved?[Number(saved.x),Number(saved.z),Number(saved.yaw)] as const:arrival(db,owner,width,height,door);
  db.prepare(`INSERT INTO home_visitors
    (character_id,owner_id,session_id,visit_id,expires_at,x,y,yaw,display_name,appearance,floor_count,floor,map_width,map_height)
    VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)`)
    .run(id,owner,session,visitId,now+presenceMs,x,y,yaw,profile.name!,JSON.stringify(appearance),levels.n!,start?.floor??saved?.floor??0,width,height);
  return visitId;
}

function updatePose(db:Database,id:string,body:Body,width:number,height:number,floorCount:number,now:number){
  const {x,y,yaw,floor}=body;
  if(floor!==undefined && (typeof floor!=="number"||!Number.isInteger(floor)||floor<0||floor>=floorCount))
    throw new ApiError(400,"Choose an existing floor.");
  if(x===undefined&&y===undefined&&yaw===undefined){
    db.prepare("UPDATE home_visitors SET floor=coalesce(?,floor),expires_at=? WHERE character_id=?").run(floor??null,now+presenceMs,id);
    return;
  }
  if(typeof x!=="number"||!(x>=0&&x<width)||typeof y!=="number"||!(y>=0&&y<height)||typeof yaw!=="number"||!Number.isFinite(yaw))
    throw new ApiError(400,"Stay inside the home.");
  // A hint for nearby viewers only. Never take meshes, outfits or text from peers.
  const activity=body.activity==="change"||body.activity==="shower"||body.activity==="bath"?body.activity:null;
  db.prepare("UPDATE home_visitors SET x=?,y=?,yaw=?,floor=coalesce(?,floor),expires_at=?,activity=? WHERE character_id=?")
    .run(x,y,Math.atan2(Math.sin(yaw),Math.cos(yaw)),floor??null,now+presenceMs,activity,id);
}

export function leaveCityVisit(db:Database,id:string){
  db.prepare("DELETE FROM home_visitors WHERE character_id=? AND visit_id LIKE 'city-%'").run(id);
}

// Admission follows an accepted walking position. A sign, landing, preview
// or client-supplied address can never consume an invitation on its own.
export function syncCityVisit(db:Database,id:string,p:{session:string,regionId:string,
    x:number,y:number,z:number,yaw:number,at:number,mode:string},wasVisiting:boolean){
  const now=p.at;
  if(p.mode==="foot"){
    const grants=db.prepare(`SELECT s.character_id,s.lot,s.unit_floor,v.visit_id
      FROM home_access a JOIN residential_sites s ON s.character_id=a.owner_id
      LEFT JOIN home_visitors v ON v.owner_id=a.owner_id AND v.character_id=a.visitor_id
        AND v.session_id=? AND v.visit_id LIKE 'city-%' AND v.expires_at>?
      WHERE a.visitor_id=? AND s.region_id=? AND s.lot>=100000
        AND (a.invite_until IS NULL OR a.invite_until>? OR v.visit_id IS NOT NULL)
      UNION ALL
      SELECT s.character_id,s.lot,s.unit_floor,v.visit_id
      FROM residential_sites s LEFT JOIN home_visitors v ON v.character_id=s.character_id AND v.expires_at>?
      WHERE s.character_id=? AND s.region_id=? AND s.lot>=100000
        AND (v.visit_id IS NULL OR (v.session_id=? AND v.visit_id LIKE 'city-%' AND v.owner_id=s.character_id))`)
      .all(p.session,now,id,p.regionId,now,now,id,p.regionId,p.session);
    for(const grant of grants){
      const lot=cityLot(p.regionId,Number(grant.lot)),owner=String(grant.character_id);
      if(p.x<lot.x||p.x>lot.x+lot.width||p.z<lot.z||p.z>lot.z+lot.depth)continue;
      const row=db.prepare(`SELECT json_array(json_extract(h.layout_json,'$.width'),json_extract(h.layout_json,'$.height'),
          json_extract(h.layout_json,'$.buildSite'),json_array_length(h.layout_json,'$.upperFloors')) AS plan,
          coalesce(d.design,'{}') AS design,h.version,json_extract(h.layout_json,'$.buildSite') AS custom
        FROM player_housing h JOIN residential_sites s USING(character_id)
        LEFT JOIN property_exteriors d ON d.home_id=s.site_id WHERE h.character_id=?`).get(owner);
      if(!row)continue;
      const room=cityRoomPoint(lot,p,Number(grant.unit_floor),String(row.plan),String(row.design));
      if(!room||row.custom&&!underRoof(db,owner,Number(row.version),room))continue;
      if(grant.visit_id)updatePose(db,id,room,room.width,room.height,room.count,now);
      else{
        try{
          transaction(db,()=>{
            db.prepare("DELETE FROM home_visitors WHERE expires_at<=?").run(now);
            Parlor.checkHomeEdit(db,id);
            enter(db,id,owner,p.session,now,undefined,room);
          });
        }catch(error){
          if(!(error instanceof ApiError))throw error;
          // A full room or a changed permission cannot freeze street movement.
          break;
        }
      }
      return true;
    }
  }
  if(wasVisiting)leaveCityVisit(db,id);
  return false;
}

function presence(db:Database,owner:string,readOnly:boolean){
  return db.prepare(`SELECT p.character_id AS id,p.display_name AS displayName,p.appearance,p.x,p.y,p.yaw,p.floor,p.activity,p.gathering,a.can_move
    FROM home_visitors p LEFT JOIN home_access a ON a.owner_id=p.owner_id AND a.visitor_id=p.character_id
    WHERE p.owner_id=? ORDER BY p.character_id`).all(owner).map(p=>({
      id:p.id,displayName:p.displayName,appearance:JSON.parse(String(p.appearance)),x:p.x,y:p.y,yaw:p.yaw,floor:p.floor,
      ...(p.activity?{activity:p.activity}:{}),...(p.gathering?{gathering:true}:{}),
      canMove:!readOnly && (p.id===owner||Boolean(p.can_move))
    }));
}

function visitorView(db:Database,owner:string){
  const row=db.prepare(`SELECT h.listing_id,h.region_id,h.layout_json,h.tenure,h.version,r.name,s.site_id,s.area,s.lot,s.unit_floor,s.address,p.shape FROM player_housing h
    JOIN regions r ON r.id=h.region_id LEFT JOIN residential_sites s ON s.character_id=h.character_id
    LEFT JOIN residential_parcels p ON p.site_id=s.site_id
    WHERE h.character_id=?`).get(owner)!;
  const model=homeModel(String(row.listing_id),row.shape??"single",row.area);
  const {id,name,objectLimit,bonusSlots}=model;
  const layout=readResidencePlan(String(row.layout_json),row.tenure,row.listing_id,row.area);
  const {width,height}=layout;
  const floorCount=homeFloors(layout).length;
  const apartment=layout.buildSite?undefined:apartmentUnit(id,row.area,String(row.region_id),Number(row.lot),floorCount,Number(row.unit_floor));
  return {version:row.version,regionId:row.region_id,home:{id,name,width,height,objectLimit,bonusSlots,listingId:id,
      ...("parents" in model?{parents:model.parents}:{}),
      regionId:row.region_id,regionName:row.name,siteId:row.site_id,address:row.lot==null?"":String(row.address??streetAddress(Number(row.lot),String(row.region_id))),
      ...(isCityLot(row.lot)?{cityLot:true,parcel:parcelAt(row.lot,"single",row.address,String(row.region_id))}:{}),
      area:row.area,tenure:"visit",layout,floorCount,...apartment},
    preview:false,furniture:furnishings,storageLimit,inventory:[],history:[],notice:"",bonuses:{},cashCents:0,listings:[]};
}

// A walker or an owner parking at home can stage one static ground floor.
// Never return inventory, occupants, account details or the full build catalog.
function approach(db:Database,id:string,owner:string,site:unknown,session:string,now:number){
  const city=cityPlayer(db,id,now),street=streetPlayer(db,id,now);
  if(typeof site!=="string"||!city&&!street)throw new ApiError(409,"Walk up to the house first.");
  const address=db.prepare(`SELECT s.lot,s.region_id FROM residential_sites s
    WHERE s.character_id=? AND s.site_id=? AND (s.character_id=? OR EXISTS (
      SELECT 1 FROM home_access WHERE owner_id=s.character_id AND visitor_id=? AND (invite_until IS NULL OR invite_until>?)
    ))`).get(owner,site,id,id,now);
  if(!address)throw new ApiError(403,"This home is unavailable.");
  const walker=isCityLot(address.lot)?city:street;
  if(!walker||(walker.mode!=="foot"&&id!==owner)||walker.session!==session||walker.regionId!==address.region_id)
    throw new ApiError(409,"Walk up to the house first.");
  const point=residencePoint(walker.regionId,Number(address.lot));
  if(Math.hypot(point.x-walker.x,point.z-walker.z)>40)throw new ApiError(409,"Walk up to the house first.");
  const {version,home}=visitorView(db,owner);
  const {upperFloors:_,...layout}=home.layout;
  const placed=new Set(layout.objects.map(piece=>piece.definitionId));
  const {apartmentFloor,apartmentStories}=home;
  return {version,home:{siteId:site,layout,...(apartmentStories?{apartmentFloor,apartmentStories}:{})},inventory:[],furniture:furnishings.filter(item=>placed.has(item.id))};
}

export function homeVisit(db:Database,id:string,session:string,body:Body,now=Date.now()){
  // Body upload is asynchronous. Re-check the selected character and session
  // before changing grants, consuming a pass or editing another player's room.
  if(!db.prepare("SELECT 1 FROM sessions WHERE id=? AND character_id=? AND expires_at>?").get(session,id,now))
    throw new ApiError(401,"Sign in to this character again.");
  const {action,ownerId:owner}=body;
  if(action==="approach"&&typeof owner==="string")return approach(db,id,owner,body.siteId,session,now);
  db.prepare("DELETE FROM home_visitors WHERE expires_at<=?").run(now);
  if(action==="grant")return transaction(db,()=>{
    grant(db,id,body,now);
    return visitDirectory(db,id,now);
  });
  if(typeof owner!=="string"||!owner)throw new ApiError(400,"Choose a home to visit.");
  if(action==="decline" && id!==owner)return transaction(db,()=>{
    Parlor.checkHomeEdit(db,id,owner);
    revoke(db,owner,id);
    return visitDirectory(db,id,now);
  });
  if(action==="leave"){
    Parlor.checkHomeEdit(db,id,owner);
    if(typeof body.visitId==="string")db.prepare(`DELETE FROM home_visitors
      WHERE owner_id=? AND character_id=? AND session_id=? AND visit_id=?`).run(owner,id,session,body.visitId);
    return {ok:true};
  }
  if(action==="clear-spawn")return transaction(db,()=>{
    const result=db.prepare("DELETE FROM home_sleep WHERE character_id=? AND owner_id=?").run(id,owner);
    if(!result.changes)throw new ApiError(409,"Your spawn point has changed. Refresh the directory.");
    return visitDirectory(db,id,now);
  });
  if(action!=="enter"&&action!=="sync"&&action!=="save"&&action!=="wardrobe"&&action!=="sleep")throw new ApiError(400,"Choose a visit action.");
  const perform=()=>{
    if(action==="enter")Parlor.checkHomeEdit(db,id);
    if(action==="enter"&&owner===id)ensureResidence(db,id,now);
    const room=db.prepare(`SELECT h.version,h.listing_id,h.region_id,s.site_id,s.lot,a.invite_until,a.can_move,
      h.character_id=coalesce((SELECT owner_id FROM home_sleep WHERE character_id=?),?) AS resident FROM player_housing h
      LEFT JOIN residential_sites s ON s.character_id=h.character_id
      LEFT JOIN home_access a ON h.character_id=a.owner_id AND a.visitor_id=?
      WHERE h.character_id=? AND h.tenure IS NOT NULL AND (h.character_id=? OR a.visitor_id IS NOT NULL)`).get(id,id,id,owner,id);
    if(!room)throw new ApiError(403,"This home is unavailable.");
    if(action==="enter"&&body.siteId!==undefined&&room.site_id!==body.siteId)
      throw new ApiError(409,"This address has changed. Check the map again.");
    // A compact client must not trade a city invitation for a renewable
    // remote visit while standing outside, even with a valid site ID.
    if(action==="enter"&&owner!==id&&isCityLot(room.lot))
      throw new ApiError(409,"Walk through the door to visit this home.");
    if((action==="enter"||action==="save")&&isCityLot(room.lot))
      requireCityGround(db,id,session,String(room.region_id),room.lot,now);
    // Street clients never enter a separate room or receive a visit token.
    // The accepted world pose is the only source of the floor and position.
    const street=body.street===true&&(action==="sleep"||action==="wardrobe");
    const walker=street?cityPlayer(db,id,now):undefined;
    if(street&&(!walker?.visiting||walker.session!==session||walker.journey!==body.journey||
        walker.regionId!==room.region_id||walker.mode!=="foot"||body.siteId!==room.site_id))
      throw new ApiError(409,"Walk inside this home first.");
    const visitId=street?db.prepare(`SELECT visit_id FROM home_visitors
      WHERE character_id=? AND owner_id=? AND session_id=? AND visit_id LIKE 'city-%'`).get(id,owner,session)?.visit_id:
      action==="enter"?enter(db,id,owner,session,now,body.door):body.visitId;
    const here=typeof visitId==="string" && db.prepare(`SELECT display_name,floor_count,map_width,map_height FROM home_visitors
      WHERE owner_id=? AND character_id=? AND session_id=? AND visit_id=?`).get(owner,id,session,visitId);
    if(!here)throw new ApiError(403,"Your visit has ended.");
    const access=owner===id?"owner":room.invite_until===null?"key":"invite";
    const isResident=!!room.resident;
    const readOnly=room.listing_id==="family";
    const canMove=!readOnly && (owner===id||Boolean(room.can_move));
    if(!street&&action!=="enter"&&action!=="sleep")updatePose(db,id,body,Number(here.map_width),Number(here.map_height),Number(here.floor_count),now);
    if(action==="sleep"){
      if(room.version!==body.version)throw new ApiError(409,"The layout changed. Check the bed again.");
      return {...sleepHere(db,id,owner,body.bedId,access),isResident:true,wardrobe:wardrobeSummary(db,id)};
    }
    if(action==="wardrobe"){
      if(!isResident)throw new ApiError(403,"Only residents can change clothes here. Use a wardrobe at your bed address.");
      if(room.version!==body.version)throw new ApiError(409,"The room changed. Reopen the wardrobe.");
      const worn=useWardrobe(db,id,body);
      if(walker)walker.look=worn.appearance;
      return worn;
    }
    let data;
    if(action==="save"){
      if(readOnly)throw new ApiError(403,"Family furniture stays in place.");
      if(!canMove)throw new ApiError(403,"Ask for permission to rearrange furniture.");
      if(owner!==id&&body.outside!==undefined)throw new ApiError(403,"Only the resident can change the yard.");
      if(owner!==id&&body.saleIds!==undefined)throw new ApiError(403,"Only the resident can sell furniture.");
      if(owner===id)data=changeHousing(db,id,{...body,regionId:room.region_id},now);
      else rearrangeHome(db,owner,id,String(here.display_name),body.version,body.layout,now);
    }
    if(!data && (action!=="sync"||room.version!==body.version))
      data=owner===id?housing(db,id):visitorView(db,owner);
    if(action==="enter")leaveStreet(db,id);
    // Only a validated visitor may watch this doorway. The parcel supplies
    // the region and block, independent of camera position and request data.
    const anchor=action==="sync" && Array.isArray(body.streetKnown) && room.lot!=null&&!isCityLot(room.lot)?location(Number(room.lot)):null;
    const streetPlayers=anchor?nearbyStreetPlayers(db,id,String(room.region_id),anchor.x,anchor.z,body.streetKnown,now):null;
    // The reused street can rebuild the frontage on exit directly from the
    // latest committed save, even if a co-builder rearranged the furniture.
    const result={ownerId:owner,visitId,access,canMove,isResident,version:data?.version??room.version,people:presence(db,owner,readOnly),
      ...(data?.home?{wardrobe:"wardrobe" in data?data.wardrobe:wardrobeSummary(db,id,{owner,layout:data.home.layout})}:{}),
      ...(streetPlayers?{streetPlayers}:{})};
    if(!data?.home)return {...result,data};
    const outside="outside" in data?data.outside:undefined;
    const snapshot=outside?.snapshot??homeSnapshot(data.home.layout,true);
    // Keep the visit snapshot at the original top level. Avoid sending a
    // second elevation, especially for buildings with many floors.
    if(outside)outside.snapshot=undefined;
    // A staged doorway already has this version of the ground floor.
    // Admission, current permissions, cash and occupants are always fresh.
    // A stale or legacy client gets the complete plan in the same response.
    if(action==="enter"&&body.siteId===room.site_id&&body.stagedVersion===data.version){
      const {layout,...home}=data.home;
      const {furniture,...rest}=data;
      return {...result,reuseGround:true,data:{...rest,snapshot,
        ...(body.hasCatalog===true?{}:{furniture}),home:{...home,layout:layout.upperFloors?{upperFloors:layout.upperFloors}:{}}}};
    }
    return {...result,data:{...data,snapshot}};
  };
  // Sync only touches ephemeral presence. Keep regular motion off the world
  // write lock, and send a full floor plan only on a revision change.
  return action==="sync"?perform():transaction(db,perform);
}
