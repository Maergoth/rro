import {ApiError,type Database} from "./types.js";
import {newId} from "./database.js";
import {prepareOnce} from "./statements.js";
import {STOREY} from "./commercial-walk.js";

// Acknowledging, speaking, holding the door, a tableside smile. The upper
// three bits are the same welcome in reverse when a paid party leaves.
const moments=[
  [15,"A wave at the entrance"],[10,"A personal welcome"],[5,"Held the door on arrival"],
  [10,"A smile from the host"],[15,"Acknowledged on departure"],[10,"Thanked on departure"],[5,"Held the door on departure"],
] as const;
const visits=prepareOnce(`SELECT p.id,coalesce(w.flags,0) AS flags,w.last_at AS servedAt,w.door_at AS openedAt,p.departed_at AS leftAt
  FROM parties p LEFT JOIN host_welcome w ON w.party_id=p.id
  WHERE p.service_shift_id=? AND p.party_kind='npc' AND p.state!='walked-out'
  AND (p.departed_at>=? OR (p.departed_at IS NULL AND w.flags IS NOT NULL))`);

export function hostVisits(db:Database,shift:string,now:number){
  return visits(db).all(shift,now-90_000);
}

type Values=Record<string,any>;
export function welcome(db:Database,shift:string,current:Values,layout:Values,request:Values,now:number){
  if(current.kind!=="employee" || current.role_id!=="host-busser")throw new ApiError(403,"Hosts only.");
  const {partyId,step}=request;
  if(typeof partyId!=="string" || !Number.isInteger(step) || !moments[step])throw new ApiError(400,"Choose a host greeting.");
  const party=db.prepare(`SELECT p.state,p.created_at,p.departed_at,w.flags,w.last_at,pt.object_id,
    EXISTS(SELECT 1 FROM service_tasks WHERE party_id=p.id AND activity_id='host-busser-arrival-dialogue'
      AND state='claimed' AND json_extract(context_json,'$.escort.ledAt') IS NOT NULL) AS following
    FROM parties p LEFT JOIN host_welcome w ON w.party_id=p.id LEFT JOIN party_tables pt ON pt.party_id=p.id
    WHERE p.id=? AND p.service_shift_id=? AND p.party_kind='npc' AND p.state!='walked-out'`).get(partyId,shift);
  const leaving=step>=4,smile=step===3;
  if(!party || (leaving ? !party.departed_at || now-Number(party.departed_at)>90_000 :
      party.departed_at || (smile ? party.state==="waiting" :
      party.state!=="waiting" || party.following || now-Number(party.created_at)>25_000)))
    throw new ApiError(409,"That party has moved on.");
  const bit=1<<step;
  if(Number(party.flags)&bit)throw new ApiError(409,"A host already took care of that.");
  if(party.last_at && now-Number(party.last_at)<300)throw new ApiError(409,"Give the guest a moment.");
  const [feet,description]=moments[step]!;
  // A floor cell is half a metre. Never accept client-supplied coordinates.
  // Diners interpolate along the aisle locally. Check the fixed work site
  // (threshold or table perimeter) as well as the local actor distance.
  const door=layout.entrance;
  let x=Number(door?.x),y=Number(door?.y),elevation=0;
  const px=Number(current.position_x),py=Number(current.position_y);
  if(smile){
    const table=layout.objects.find((o:Values)=>o.id===party.object_id);
    if(!table)throw new ApiError(409,"That table has moved.");
    const seat=layout.tableSlides?.find((o:Values)=>o.id===table.id)??table;
    const turn=table.rotation%180===90;
    x=Math.max(seat.x,Math.min(px,seat.x+((turn?table.height:table.width)??1)));
    y=Math.max(seat.y,Math.min(py,seat.y+((turn?table.width:table.height)??1)));
    elevation=(table.level??0)*STOREY;
  }
  if(Math.abs(Number(current.elevation??0)-elevation)>.01||!(Math.hypot(px-x,py-y)<=feet*.6096))
    throw new ApiError(409,smile?"Step closer to the table.":"Step closer to the entrance.");
  const opening=step===2 || step===6;
  db.prepare(`INSERT INTO host_welcome(party_id,flags,last_at,door_at) VALUES(?,?,?,?)
    ON CONFLICT(party_id) DO UPDATE SET flags=flags|excluded.flags,last_at=excluded.last_at,
    door_at=coalesce(excluded.door_at,door_at)`).run(partyId,bit,now,opening?now:null);
  // Reviews are final on checkout. A goodbye contributes host XP without
  // retroactively changing the guest's bill, rating or satisfaction.
  if(!leaving){
    db.prepare("UPDATE parties SET satisfaction=min(100,satisfaction+1) WHERE id=?").run(partyId);
    db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
      VALUES(?,?,?,'ambience',1,?,?)`).run(newId("evidence"),shift,partyId,description,now);
  }
  db.prepare(`UPDATE role_progress SET xp=xp+1,level=min(50,1+cast((xp+1)/500 AS INTEGER))
    WHERE character_id=? AND role_id='host-busser'`).run(current.character_id);
  db.prepare("UPDATE characters SET xp=xp+1 WHERE id=?").run(current.character_id);
  return {partyId,step,xp:1,satisfaction:leaving?0:1,description,...(opening?{openedAt:now}:{})};
}
