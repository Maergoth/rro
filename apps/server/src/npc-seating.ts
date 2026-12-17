import {kitchenCapacity} from "./burners.js";
import type {ContentRegistry} from "./content.js";
import type {Worker} from "./coworkers.js";
import {prepareOnce} from "./statements.js";
import {restaurantMenu} from "./menu.js";
import type {Database} from "./types.js";

const quarter=15*60_000;
// One bartender slot per working well at opening, four pickup spots
// each. A single delayed recipe should not close the door on its own.
// Use the glasses' real deadlines. Exclude canceled orders and trays
// already on their way, even before the next cleanup pass.
const backedUpBar=prepareOnce(`SELECT count(*) FROM bar_glasses g
  JOIN parties p ON p.id=g.party_id LEFT JOIN service_tasks t ON t.id=g.source
  WHERE g.shift_id=? AND g.status IN ('waiting','mixing','ready') AND g.due_at<=?
    AND p.departed_at IS NULL AND p.state<>'walked-out' AND (g.source IS NULL OR t.state='open')
  HAVING min(g.party_id)<>max(g.party_id) AND count(*)>=4*max(1,
    (SELECT count(*) FROM duty_slots WHERE service_shift_id=? AND role_id='bartender'))`);
// Leave part of each cook's time for prep, sides, remakes, hand washing
// and walking stock from the cooler. A free burner cannot do those jobs.
const mainShare=2/3;

export function panLimit(level:number,permanentLine:boolean){
  return (level>=3?2:1)+Number(permanentLine);
}

export function seatingTarget(burners:number,staffed:number,
  menu:Pick<ReturnType<typeof restaurantMenu>,"mains"|"choices"|"dailySales">){
  let seconds=0,portions=0;
  for(const dish of menu.choices){
    if(!menu.mains.includes(dish.id))continue;
    // The menu has already resolved the house's recipe substitutions.
    const weight=Math.max(1,menu.dailySales[dish.id]??1);
    seconds+=weight*dish.heatSeconds.reduce((total,s)=>total+s,0);
    portions+=weight;
  }
  const cycleMs=portions?1000*seconds/portions:0;
  const pans=Math.min(burners,staffed);
  const target=pans && cycleMs?Math.max(1,Math.floor(mainShare*quarter*pans/cycleMs)):0;
  return {pans,cycleMs,target};
}

// Take one snapshot for all the hosts (including manager cover). Rebuild
// from real seating times so a restart or a change of host grants no burst.
export function npcSeating(db:Database,registry:ContentRegistry,shift:string,house:string,now:number,
  crew:Worker[],permanentLine:boolean,humanCooks:number,leading:(id:string)=>boolean){
  const staffed=crew.reduce((n,p)=>n+(p.roleId==="cook"?panLimit(p.level,permanentLine):0),humanCooks);
  const plan=seatingTarget(kitchenCapacity(db,registry,house).capacity,staffed,restaurantMenu(db,house));
  const {pans,cycleMs}=plan;
  // In owner-run houses the opening two-top and three-top each share a
  // main (two at most). Two staffed pans can handle those in two rounds.
  // NPC employers issue an individual plate for every guest.
  const target=!permanentLine && pans>=2 ? Math.max(5,plan.target) : plan.target;
  const line=db.prepare(`SELECT count(*) FILTER(WHERE activity_id='cook-heat-control') jobs,
      min(created_at) FILTER(WHERE activity_id<>'cook-heat-control' OR
        (phase_index=0 AND json_extract(context_json,'$.panAt') IS NULL)) oldest
    FROM service_tasks WHERE service_shift_id=? AND state IN ('open','claimed') AND party_id IS NOT NULL
      AND activity_id IN ('cook-knife-prep','cook-heat-control','chef-plate-inspection')`).get(shift)!;
  // Only heat tickets are individual pans. A grouped tray stuck in prep
  // or at the pass can signal a stall too, even with every burner free.
  const paused=!target || Number(line.jobs)>pans+Math.ceil(target/4) ||
    (line.oldest!=null && now-Number(line.oldest)>=cycleMs);
  const rows=db.prepare(`SELECT t.id,t.state,p.size,p.created_at,p.party_kind,
      CASE WHEN t.state<>'completed' THEN json_extract(t.context_json,'$.escort') IS NOT NULL
        OR json_extract(t.context_json,'$.guestChallenge') IS NOT NULL
        OR json_extract(t.context_json,'$.practice')=1 END committed
    FROM service_tasks t JOIN parties p ON p.id=t.party_id
    WHERE t.service_shift_id=? AND t.activity_id='host-busser-arrival-dialogue'
      AND ((t.state='completed' AND t.completed_at>?) OR
        (t.state IN ('open','claimed') AND p.departed_at IS NULL AND p.state<>'walked-out'))
    ORDER BY p.created_at,p.rowid`).all(shift,now-quarter);
  const held=new Set<string>();
  let seats=0,next=0,waiting=0;
  const pending=[];
  for(const row of rows){
    const size=Number(row.size);
    // Space out regional arrivals as well as checking the rolling total.
    // The first two opening groups share a small head start.
    next=Math.max(next,Number(row.created_at))+size*quarter/Math.max(1,target);
    if(row.state==="completed" || row.committed || leading(String(row.id)))seats+=size;
    else if(row.state==="claimed" || row.party_kind==="player"){seats+=size;waiting++;}
    else pending.push(row);
  }
  // An idle line may consider one large group. The check at the stand
  // still requires enough actual burners and ready sides for that party.
  const fits=(size:number)=>!paused && (!seats || seats+size<=target);
  for(const row of pending){
    if(!fits(Number(row.size)))held.add(String(row.id));
    seats+=Number(row.size);
    waiting++;
  }
  // Only new walk-ins wait at the bar limit. Leave existing parties,
  // escort work, explicit player visits and human host discretion intact.
  return {target,seats,paused,held,waiting,accepts:(size:number,opening=false)=>
    fits(size) && (opening || now>=next) && size<=2*target &&
    !backedUpBar(db).get(shift,now,shift)};
}
