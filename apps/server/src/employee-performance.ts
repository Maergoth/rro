import {createHash} from "node:crypto";
import {loadEmployeeRoster,type EmployeeProfile} from "./employee-roster.js";
import {staffName,substitutes} from "./staff.js";
import type {Database} from "./types.js";

type Profile=Omit<EmployeeProfile,"id">;
export type Worker=Profile & {
  slot:string;roleId:string;homeRoleId:string;
  bonusActive?:boolean;onBreak?:boolean;covering?:boolean;homeLevel?:number;
};

// Contract terms are fixed for the shift. Keep regular substitutes' public
// names, levels and established pace, with individual stamina and aptitudes.
export function shiftProfiles(db:Database,house:string,shift:string,slots:Parameters<typeof substitutes>[1]){
  const venue=db.prepare("SELECT id,is_npc,concept,build_width,build_height FROM restaurants WHERE id=?").get(house);
  const roster=new Map<string,Profile>();
  const employees=loadEmployeeRoster(db,house,shift);
  const names=new Set(Array.from(employees.values(),p=>p.name));
  for(const [seat,regular] of substitutes(venue as Parameters<typeof substitutes>[0],slots)){
    const contract=employees.get(seat);
    if(contract){
      const {id,...profile}=contract;
      roster.set(seat,profile);
      continue;
    }
    const bytes=createHash("sha256").update("crew/"+house+"/"+regular.name).digest();
    let name=regular.name,code=bytes.readUInt16LE();
    while(names.has(name))name=staffName(code++);
    names.add(name);
    const level=regular.level;
    const skill=(n:number)=>Math.min(10,level+bytes[n]!%6);
    roster.set(seat,{name,level,rarity:level>=4?"rare":level===3?"uncommon":"common",
      stamina:skill(2),dexterity:2*level,charisma:skill(3),intelligence:skill(4)});
  }
  return roster;
}

const setStat={sun:"stamina",wave:"dexterity",star:"charisma"} as const;
const legendaryStat={marathon:"stamina",quick:"dexterity",grace:"charisma",adapt:"intelligence"} as const;

// Count NPC-staffed seats only. The caller passes fresh copies so bonuses
// cannot accumulate when multiple clients request a view of the same shift.
export function applyBonuses(workers:Worker[]){
  const matches={sun:0,wave:0,star:0};
  for(const p of workers)if(p.rarity==="epic" && p.symbol)matches[p.symbol]++;
  for(const p of workers){
    if(p.rarity==="epic" && p.symbol && matches[p.symbol]>=2){
      p[setStat[p.symbol]]+=2;
      p.bonusActive=true;
    }else if(p.rarity==="legendary" && p.legend){
      p[legendaryStat[p.legend]]+=4;
      p.bonusActive=true;
    }
  }
}

export function covering(person:Worker):Worker{
  if(person.covering)return person;
  const prepared=person.legend==="adapt" || person.intelligence>=8;
  return {...person,covering:true,homeLevel:person.level,level:Math.max(1,person.level-(prepared?0:1))};
}

export function workTime(ms:number,level:number,dexterity=2*level){
  return Math.round(ms*(1.48-.1*level+.025*(2*level-dexterity)));
}

export function taskTime(ms:number,person:Worker){
  // Adaptability keeps improving beyond the point where a worker retains
  // their level, so even a legendary specialist can improve on unfamiliar work.
  const adjustment=person.covering?1+.015*(6-person.intelligence):1;
  const pace=person.legend==="adapt"?Math.min(1,adjustment):adjustment;
  return workTime(ms*pace*(person.legend==="quick"?0.94:1),person.level,person.dexterity);
}

export function failurePenalty(points:number,charisma=1,grace=false){
  return Math.max(0,Math.round(points*Math.max(.25,1-.055*(charisma-1)))-(grace?1:0));
}

type Effort={at:number;worked:number;until:number};
export class ShiftBreaks{
  private readonly effort=new Map<string,Effort>();
  remove(slot:string){this.effort.delete(slot)}
  resting(slot:string,now:number){return (this.effort.get(slot)?.until??0)>now}
  // Called from paced service only. Never start a break while carrying,
  // escorting, cooking or talking. Long idle gaps and snapshot fanout do
  // not count as work. Idle time between tickets gives some rest too.
  pause(worker:Worker,now:number,busy:boolean){
    let load=this.effort.get(worker.slot);
    if(!load){
      load={at:now,worked:0,until:0};
      this.effort.set(worker.slot,load);
    }
    const elapsed=Math.max(0,Math.min(2500,now-load.at));
    load.at=now;
    if(load.until>now)return true;
    if(busy)load.worked+=elapsed;
    else if(load.worked>=150_000+worker.stamina*30_000){
      load.worked=0;
      load.until=now+(worker.legend==="marathon"?8_000:15_000);
      return true;
    }else load.worked=Math.max(0,load.worked-elapsed*.5);
    return false;
  }
}
