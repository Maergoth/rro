import {substitutes,type Assistant} from "./staff.js";
import type {Database} from "./types.js";

type Seat={id:string,roleId:string,slotIndex:number,staffing:string};
type Assignment={id:string;activityId:string;tableObjectId:string|null;until:number};
export type Worker=Assistant & {slot:string;roleId:string};
type Candidate={id:string;party_id:string|null;activity_id:string;updated_at:number;due_at:number;priority:number;context_json:string};

// The same worker can juggle heat and prep, but cannot simultaneously
// complete an entire backlog of fresh tickets on consecutive ticks.
export function workTime(ms:number,level:number){
  return Math.round(ms*(1.48-.1*level));
}
export function coworkerQuality(level:number,modifier:number,pressure:number,late:number,missed:boolean,roll=Math.random()){
  return Math.max(5,Math.min(92,55+level*5+Math.floor(roll*15)+modifier-pressure-late-(missed?30:0)));
}

export class Coworkers{
  private crews=new Map<string,Map<string,Assistant>>();
  private assignments=new Map<string,Map<string,Assignment>>();
  constructor(private db:Database){}
  close(shift:string){
    this.crews.delete(shift);
    this.assignments.delete(shift);
  }
  roster(shift:string,house:string,slots:Seat[]){
    if(!this.crews.has(shift)){
      const venue=this.db.prepare("SELECT id,is_npc,concept,build_width,build_height FROM restaurants WHERE id=?").get(house);
      this.crews.set(shift,substitutes(venue as Parameters<typeof substitutes>[0],slots));
      this.assignments.set(shift,new Map());
    }
    const roster=this.crews.get(shift)!;
    const workers:Worker[]=[];
    for(const seat of slots){
      if(seat.staffing!=="npc"){this.assignments.get(shift)!.delete(seat.id);continue;}
      const person=roster.get(seat.roleId+"/"+seat.slotIndex);
      if(person)workers.push({...person,roleId:seat.roleId,slot:seat.id});
    }
    return workers;
  }
  display(shift:string,person:Worker){
    const job=this.assignments.get(shift)?.get(person.slot);
    return {name:person.name,level:person.level,activityId:job?.activityId??null,tableObjectId:job?.tableObjectId??null};
  }
  // A suggested job is soft. A player can take it up to the tick of completion.
  // Higher skill notices impending deadlines and pickups earlier.
  plan<T extends Candidate>(shift:string,person:Worker,available:T[],now:number,base:(t:T)=>number){
    const team=this.assignments.get(shift)!;
    const current=team.get(person.slot);
    const held=available.find(t=>t.id===current?.id);
    if(current && held && held.updated_at<=now && current.until>=held.updated_at){
      if(now<current.until)return;
      team.delete(person.slot);
      return held;
    }
    team.delete(person.slot);
    const candidates=available.filter(t=>![...team.values()].some(a=>a.id===t.id));
    const urgency=(t:T)=>t.priority+Math.min(50,Math.max(0,(5*person.level-(t.due_at-now)/1000)*2))
      +(t.activity_id==="server-delivery-seat-match"?person.level*5:0);
    const pick=candidates.sort((a,b)=>urgency(b)-urgency(a)||a.due_at-b.due_at)[0];
    if(!pick)return;
    const context=JSON.parse(pick.context_json);
    // Never advertise an unseen reorder through the location of a helper.
    const table=pick.party_id && context.reorderStage!=="call"
      ? this.db.prepare("SELECT object_id FROM party_tables WHERE party_id=?").get(pick.party_id):null;
    team.set(person.slot,{id:pick.id,activityId:pick.activity_id,tableObjectId:table?String(table.object_id):null,
      // The first input interval has already passed before the worker can
      // act. Count it once, even when the last simulation tick ran late.
      until:Math.max(now-1000,pick.updated_at)+workTime(base(pick),person.level)});
  }
}
