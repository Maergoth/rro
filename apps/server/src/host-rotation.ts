import type {Database} from "./types.js";
import type {Sections} from "./server-sections.js";
export {npcServerId} from "./server-sections.js";

type Server={id:string;name:string;npc:boolean;sectionIndex:number;turns:number;last:number};
type Row={turn:number;partyId:string;tableId:string|null;tableLabel:string;size:number;serverId:string|null;greeterId:string|null;greetedBy:string|null};

// A turn belongs to a visit, including when the host joined several tables.
// A claim, a release or a second copy of a command never spends a turn.
export function registerSeating(db:Database,shift:string,party:string) {
  db.prepare("INSERT OR IGNORE INTO host_rotation(shift_id,party_id) VALUES(?,?)").run(shift,party);
}

export function recordGreeting(db:Database,party:string,id:string,name?:string,at=Date.now()) {
  db.prepare(`UPDATE host_rotation SET greeter_id=?,greeter_name=COALESCE(?,(SELECT name FROM characters WHERE id=?)),
    last_visit_at=? WHERE party_id=? AND greeter_id IS NULL`).run(id,name??null,id,at,party);
}

// Time spent eating or waiting for the kitchen is not a missed visit.
// Relief needs both a long gap in contact and a neglected, actionable task.
export function serviceCoverage(db:Database,shift:string,now:number,npcs:Set<string>){
  const visits=new Map<string,{greeter:string,last:number}>();
  for(const row of db.prepare(`SELECT h.party_id,h.greeter_id,COALESCE(h.last_visit_at,p.created_at) last,
    s.character_id active FROM host_rotation h JOIN parties p ON p.id=h.party_id
    LEFT JOIN shift_presences s ON s.service_shift_id=h.shift_id AND s.character_id=h.greeter_id
      AND s.kind='employee' AND s.left_at IS NULL
    WHERE h.shift_id=? AND h.greeter_id IS NOT NULL AND p.departed_at IS NULL AND p.state<>'walked-out'`).all(shift)){
    const greeter=String(row.greeter_id);
    if(row.active || npcs.has(greeter))visits.set(String(row.party_id),{greeter,last:Number(row.last)});
  }
  return (worker:string,party:string,waitingSince:number)=>{
    const visit=visits.get(party);
    return !visit || visit.greeter===worker || (now-visit.last>=300_000 && now-waitingSince>=90_000);
  };
}

function order(a:Server,b:Server){return a.turns-b.turns || a.last-b.last}

export function hostStand(db:Database,shift:string,plan:Sections) {
  const servers=new Map<string,Server>();
  for(const {id,name,npc,sectionIndex} of plan.servers)servers.set(id,{id,name,npc,sectionIndex,turns:0,last:0});
  const rows=db.prepare(`SELECT h.turn,h.party_id partyId,p.table_label tableLabel,p.size,
    t.object_id tableId,h.server_id serverId,h.greeter_id greeterId,h.greeter_name greetedBy
    FROM host_rotation h JOIN parties p ON p.id=h.party_id
    LEFT JOIN party_tables t ON t.party_id=p.id
    WHERE h.shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out' ORDER BY h.turn`).all(shift) as Row[];
  // Count a reserved turn for its actual greeter once the greeting lands.
  // Reassigning a section never transfers credit for a prior greeting.
  const tallies=db.prepare(`SELECT COALESCE(greeter_id,server_id) worker,COUNT(*) n,MAX(turn) last
    FROM host_rotation WHERE shift_id=? GROUP BY worker`).all(shift);
  for(const tally of tallies){
    const worker=servers.get(String(tally.worker));
    if(worker){worker.turns=Number(tally.n);worker.last=Number(tally.last)}
  }
  const queue=[...servers.values()];
  const tables=rows.map(row=>{
    // A combined party uses its primary table. A change to the floor plan
    // redirects waiting parties, without replacing a greeting already made.
    const previous=servers.get(row.serverId??"");
    const section=plan.byTable.get(row.tableId??"");
    if(section && !servers.has(section.id)){
      if(section.id!==row.serverId)db.prepare("UPDATE host_rotation SET server_id=? WHERE party_id=?").run(section.id,row.partyId);
      return {partyId:row.partyId,tableLabel:row.tableLabel,size:row.size,serverId:section.id,
        serverName:section.name,greeterId:row.greeterId,greetedBy:row.greetedBy};
    }
    const assigned=servers.get(section?.id??"");
    const server=(row.greeterId?previous:assigned)??assigned??previous??queue.sort(order)[0];
    if(server && server.id!==row.serverId){
      db.prepare("UPDATE host_rotation SET server_id=? WHERE party_id=?").run(server.id,row.partyId);
      if(!row.greeterId){
        if(previous)previous.turns--;
        server.turns++;server.last=Math.max(server.last,row.turn);
      }
    }
    return {partyId:row.partyId,tableLabel:row.tableLabel,size:row.size,
      serverId:server?.id??null,serverName:server?.name??null,greeterId:row.greeterId,greetedBy:row.greetedBy};
  });
  return {tables,rotation:queue.sort(order).map(({id,name,npc,sectionIndex,turns})=>({id,name,npc,sectionIndex,turns}))};
}
