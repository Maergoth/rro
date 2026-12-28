import {furnitureById} from "./home-layout.js";
import type {Database} from "./types.js";

export type HomePose={
  kind:"sit"|"rest"|"change"|"bath"|"shower",objectId:string,owner:string,version:number,floor:number,
  x:number,y:number,width:number,height:number
};

// Only a cosmetic anchor. A player stays at the accepted walkable point
// for movement, permissions and saving. Sleeping still requires sleepHere.
export function homePose(db:Database,id:string,input:unknown,prior:HomePose|undefined,now:number):HomePose|undefined{
  if(!input||typeof input!=="object")return;
  const {kind,objectId}=input as Record<string,unknown>;
  if(kind!=="rest"&&kind!=="sit"&&kind!=="change"&&kind!=="bath"&&kind!=="shower"||
    typeof objectId!=="string"||!objectId||objectId.length>96)return;
  const visit=db.prepare(`SELECT v.owner_id,v.floor,v.x,v.y,h.version,s.bed_id,a.invite_until,
    v.owner_id=coalesce(s.owner_id,v.character_id) AS resident
    FROM home_visitors v JOIN player_housing h ON h.character_id=v.owner_id
    LEFT JOIN home_sleep s ON s.character_id=v.character_id
    LEFT JOIN home_access a ON a.owner_id=v.owner_id AND a.visitor_id=v.character_id
    WHERE v.character_id=? AND v.visit_id LIKE 'city-%' AND v.expires_at>?`).get(id,now);
  if(!visit||(kind==="rest"||kind==="change")&&!visit.resident||
      kind==="rest"&&(visit.bed_id!==objectId||visit.invite_until!=null))return;
  const owner=String(visit.owner_id),version=Number(visit.version),floor=Number(visit.floor);
  let anchor=prior;
  if(!anchor||anchor.objectId!==objectId||anchor.kind!==kind||anchor.owner!==owner||
      anchor.version!==version||anchor.floor!==floor){
    // Read only the current floor's objects. Expanding a compact 500 m
    // site into individual tiles for a sitting animation is unnecessary.
    const row=db.prepare(`SELECT json_extract(layout_json,?) AS items FROM player_housing WHERE character_id=?`)
      .get(floor?`$.upperFloors[${floor-1}].objects`:"$.objects",owner);
    const items=JSON.parse(String(row?.items??"[]")) as Array<{id:string,definitionId:string,rotation:number,x:number,y:number}>;
    const piece=items.find(item=>item.id===objectId);
    if(!piece)return;
    const def=furnitureById.get(piece.definitionId);
    if(!def||!(kind==="bath"||kind==="shower"?(def.action||def.id)===kind:
      kind==="sit"?["chair","sofa","armchair"].includes(def.category):
      def.category===(kind==="rest"?"bed":"wardrobe")))return;
    anchor={kind,objectId,owner,version,floor,x:piece.x,y:piece.y,
      width:piece.rotation%180?def.height:def.width,height:piece.rotation%180?def.width:def.height};
  }
  const {x,y,width,height}=anchor,px=Number(visit.x),py=Number(visit.y);
  if(Math.hypot(Math.max(0,x-px,px-x-width),Math.max(0,y-py,py-y-height))>5.4)return;
  return anchor;
}

// Require current admission on both sides. An invitation revoked after
// the last pose report must not reveal a furnishing to a passer-by.
export function visibleHomePose(db:Database,viewer:string,id:string,pose:HomePose,now:number){
  const allowed=db.prepare(`SELECT 1 FROM home_visitors a JOIN home_visitors b
    ON b.owner_id=a.owner_id AND b.floor=a.floor
    JOIN player_housing h ON h.character_id=a.owner_id
    WHERE a.character_id=? AND b.character_id=? AND a.owner_id=? AND a.floor=? AND h.version=?
    AND a.visit_id LIKE 'city-%' AND b.visit_id LIKE 'city-%' AND min(a.expires_at,b.expires_at)>?`)
    .get(viewer,id,pose.owner,pose.floor,pose.version,now);
  if(allowed)return {kind:pose.kind,objectId:pose.objectId};
}
