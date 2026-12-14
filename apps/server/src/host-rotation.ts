import type {Database,Snapshot} from "./types.js";

type Server={id:string;name:string;npc:boolean;turns:number;last:number};
type Row={turn:number;partyId:string;tableLabel:string;size:number;serverId:string|null;greeterId:string|null;greetedBy:string|null};
type Slot={name:string;roleId:string};
export const npcServerId=(slot:string)=>"npc/"+slot;

// A turn belongs to a visit, including when the host joined several tables.
// A claim, a release or a second copy of a command never spends a turn.
export function registerSeating(db:Database,shift:string,party:string) {
  db.prepare("INSERT OR IGNORE INTO host_rotation(shift_id,party_id) VALUES(?,?)").run(shift,party);
}

export function recordGreeting(db:Database,party:string,id:string,name?:string) {
  db.prepare(`UPDATE host_rotation SET greeter_id=?,greeter_name=COALESCE(?,(SELECT name FROM characters WHERE id=?))
    WHERE party_id=? AND greeter_id IS NULL`).run(id,name??null,id,party);
}

function order(a:Server,b:Server){return a.turns-b.turns || a.last-b.last}

export function hostStand(db:Database,shift:string,slots:Snapshot["dutySlots"]) {
  const players=new Map(db.prepare(`SELECT p.character_id,c.name FROM shift_presences p JOIN characters c ON c.id=p.character_id
    WHERE p.service_shift_id=? AND p.role_id='server' AND p.kind='employee' AND p.left_at IS NULL
    AND NOT EXISTS(SELECT 1 FROM training_tables t WHERE t.character_id=p.character_id)`).all(shift)
    .map(r=>[String(r.character_id),String(r.name)]));
  const servers=new Map<string,Server>();
  for(const slot of slots){
    const npc=slot.npc as Slot|null;
    const id=npc?npcServerId(String(slot.id)):String(slot.occupantCharacterId);
    const name=npc?(npc.roleId==="server"?npc.name:null):players.get(id);
    if(name)servers.set(id,{id,name,npc:!!npc,turns:0,last:0});
  }
  const rows=db.prepare(`SELECT h.turn,h.party_id partyId,p.table_label tableLabel,p.size,
    h.server_id serverId,h.greeter_id greeterId,h.greeter_name greetedBy
    FROM host_rotation h JOIN parties p ON p.id=h.party_id
    WHERE h.shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out' ORDER BY h.turn`).all(shift) as Row[];
  // A reserved turn follows the first actual greeter. The server responsible
  // for the rest of the meal and the eventual tip have independent rules.
  const tallies=db.prepare(`SELECT COALESCE(greeter_id,server_id) worker,COUNT(*) n,MAX(turn) last
    FROM host_rotation WHERE shift_id=? GROUP BY worker`).all(shift);
  for(const tally of tallies){
    const worker=servers.get(String(tally.worker));
    if(worker){worker.turns=Number(tally.n);worker.last=Number(tally.last)}
  }
  const queue=[...servers.values()];
  const tables=rows.map(row=>{
    let server=servers.get(row.serverId??"");
    // Keep seats stable through other tickets and reconnects. Reassign only
    // if their server leaves the rotation or a previously vacant job fills.
    if(!server && queue.length){
      server=queue.sort(order)[0]!;
      db.prepare("UPDATE host_rotation SET server_id=? WHERE party_id=?").run(server.id,row.partyId);
      if(!row.greeterId){server.turns++;server.last=Math.max(server.last,row.turn)}
    }
    return {partyId:row.partyId,tableLabel:row.tableLabel,size:row.size,
      serverId:server?.id??null,serverName:server?.name??null,greeterId:row.greeterId,greetedBy:row.greetedBy};
  });
  return {tables,rotation:queue.sort(order).map(({id,name,npc,turns})=>({id,name,npc,turns}))};
}
