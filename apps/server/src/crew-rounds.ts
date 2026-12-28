import {dishPitModel} from "./dish-machine.js";
import {passCounters,prepCounters} from "./equipment-ranks.js";
import {near} from "./floor-work.js";
import {crewTables as tables} from "./dining-tables.js";

type Point={x:number,y:number,elevation?:number};
type Cell=Point & {edges:number[]};
type Fixture=Point & {id:string,definitionId:string,rotation:number};
type Site={targetId:string,kind:string};
type Player=Point & {id:string};
export type RoundsOptions={mode:string,requests?:readonly {slotId:string,playerId:string}[]};
export type Round={targetId:string,intent:"prep"|"check"|"phone"|"lean"|"chat"|"coach",
  startedAt:number,until:number,partnerId?:string};
type Visit={role:string,site?:Site,route:number[],round?:Round,next:number,chatAfter:number,
  previous?:string,coach?:string,seed:number};

const sites:Record<string,string[]>={
  "host-busser":["host-stand","linen-storage","glass-rack-system","pos-terminal","table"],
  server:["service-station","espresso","pos-terminal","pass","glass-rack-system","table"],
  manager:["office-desk","manager-console","host-stand","pos-terminal","service-station","table"],
  cook:["prep","range","convection-oven","bain-marie","dry-storage-rack"],
  chef:["prep","pass","range","bain-marie","dry-storage-rack"],
  dishwasher:["dish-machine","three-comp-sink","glass-rack-system","linen-storage","mop-sink"],
  bartender:["bar-well","glass-rack-system","espresso","service-station"],
};
const counters=new Set(["host-stand","service-station","pass","pos-terminal","office-desk","bar-well"]);
const handsOn=new Set(["prep","table","three-comp-sink","dish-machine","bar-well","glass-rack-system","service-station","espresso"]);
function stationKind(id:string){
  if(tables.has(id))return "table";
  if(dishPitModel(id))return "dish-machine";
  if(passCounters.includes(id))return "pass";
  if(prepCounters.includes(id))return "prep";
  if(id.endsWith("-range") || id.includes("plancha"))return "range";
  return id;
}
function random(v:Visit){
  v.seed=(Math.imul(v.seed,1664525)+1013904223)>>>0;
  return v.seed/4294967296;
}
function startVisit(id:string,role:string,now:number):Visit{
  let seed=0;
  for(const c of id)seed=(Math.imul(seed,31)+c.charCodeAt(0))>>>0;
  return {role,seed,route:[],next:now,chatAfter:0};
}
const distance=(a:Point,b:Point)=>(a.x-b.x)**2+(a.y-b.y)**2;

// Ambient work uses the same linked aisle cells as paid jobs. Only choose
// a route when a visit ends or the aisle ahead becomes blocked. No ticket,
// pay, inventory change or table contact is implied by looking at a station.
export class CrewRounds {
  private readonly stops=new Map<number,Site>();
  private readonly visits=new Map<string,Visit>();
  constructor(private graph:Map<number,Cell>,private width:number,private walls:unknown,
    objects:Fixture[],points:Record<string,Point[]>,entry:number,private height=0,private site?:{upper:{walls:unknown}[]}){
    for(const o of objects){
      const kind=stationKind(o.definitionId);
      const approaches=points[o.id]??[];
      // Don't occupy the only spot at a single-user terminal.
      if(approaches.length===1 && kind==="pos-terminal")continue;
      for(const p of approaches){
        const i=(Math.round((p.elevation??0)/3)*height+Math.floor(p.y))*width+Math.floor(p.x);
        if(i===entry || !graph.has(i))continue;
        this.stops.set(i,{targetId:o.id,kind});
      }
    }
  }
  get(id:string){return this.visits.get(id)?.round}
  cancel(id:string){
    const v=this.visits.get(id);
    if(!v)return;
    this.release(id,v);
    this.visits.delete(id);
  }
  private release(id:string,v:Visit){
    if(v.round?.intent==="chat" && v.round.partnerId){
      const other=this.visits.get(v.round.partnerId);
      if(other?.round?.partnerId===id){delete other.round;other.next=0}
    }
    delete v.round;
  }
  // Chats are short enough that we can require a clear aisle in addition
  // to checking sight through wall edges. Never talk through an appliance.
  private canTalk(p:Point,to:Point){
    if((p.elevation??0)!==(to.elevation??0)||(p.elevation??0)%3!==0||distance(p,to)>3.5**2)return false;
    if(this.walls && !near({position_x:p.x,position_y:p.y,elevation:p.elevation},{...to,label:"",reach:3.5},{walls:this.walls,site:this.site}))return false;
    for(let s=1;s<12;s++){
      const x=p.x+(to.x-p.x)*s/12,y=p.y+(to.y-p.y)*s/12;
      if(!this.graph.has((Math.round((p.elevation??0)/3)*this.height+Math.floor(y))*this.width+Math.floor(x)))return false;
    }
    return true;
  }
  private arrive(id:string,v:Visit,now:number,cells:Map<string,number>,opening:boolean){
    const p=this.graph.get(cells.get(id)!)!;
    const {targetId,kind}=v.site!;
    if(now>=v.chatAfter && random(v)<(opening ? .5 : .25)){
      let best=Infinity,partner:string|undefined;
      for(const [key,neighbor] of this.visits){
        if(key===id || !neighbor.round || neighbor.round.partnerId || now<neighbor.chatAfter ||
            now-neighbor.round.startedAt<1800 || neighbor.round.intent==="phone")continue;
        const q=this.graph.get(cells.get(key)!)!;
        const d=distance(p,q);
        if(d<best && this.canTalk(p,q)){best=d;partner=key}
      }
      if(partner){
        const other=this.visits.get(partner)!;
        const until=now+5000+Math.round(random(v)*2000);
        v.round={intent:"chat",targetId,partnerId:partner,startedAt:now,until};
        other.round={intent:"chat",targetId:other.site!.targetId,partnerId:id,startedAt:now,until};
        v.next=other.next=until;
        v.chatAfter=other.chatAfter=until+25_000;
        return;
      }
    }
    const roll=random(v);
    const intent=opening && roll<.10?"phone":counters.has(kind) && roll<(opening ? .26 : .1)?"lean":
      handsOn.has(kind) && roll<.85?"prep":"check";
    v.next=now+4000+Math.round(random(v)*4000);
    v.round={targetId,intent,startedAt:now,until:v.next};
  }
  // During service stay at the assigned post. Short station checks and
  // conversations can never take the only host or bartender off the floor.
  watch(id:string,role:string,now:number,cells:Map<string,number>){
    const site=this.stops.get(cells.get(id)!);
    if(!site || site.kind==="table" || !sites[role]?.includes(site.kind)){this.cancel(id);return}
    let v=this.visits.get(id);
    if(!v || v.role!==role || v.coach || v.site!==site){
      this.cancel(id);
      v=startVisit(id,role,now);
      v.site=site;
      v.next=now+1000+Math.round(random(v)*4000);
      this.visits.set(id,v);
    }
    if(now<v.next)return;
    if(v.round){
      this.release(id,v);
      v.next=now+2000+Math.round(random(v)*4000);
    }else this.arrive(id,v,now,cells,false);
  }
  // Return the next reachable station on this worker's circuit. A bounded
  // search keeps the crew in their own section of large restaurants.
  private plan(v:Visit,from:number,free:(i:number)=>boolean,player?:Player){
    const allowed=sites[v.role]??[];
    const range=player?24:18;
    const via=new Map([[from,from]]);
    let layer=[from],best=Infinity,goal=from;
    search:for(let depth=1;depth<=range && layer.length;depth++){
      const next:number[]=[];
      for(const i of layer)for(const j of this.graph.get(i)!.edges){
        if(via.has(j) || !free(j))continue;
        via.set(j,i);
        next.push(j);
        if(player){
          const p=this.graph.get(j)!;
          if(distance(p,player)>=2**2 && this.canTalk(p,player)){goal=j;break search}
          continue;
        }
        const site=this.stops.get(j);
        if(!site || !allowed.includes(site.kind))continue;
        const score=Math.abs(depth-7)+random(v)*10+(v.site?.targetId===site.targetId?30:0)+
          (v.previous===site.targetId?8:0);
        if(score<best){goal=j;best=score}
      }
      if(!player && depth>=10 && best<12)break;
      layer=next;
    }
    if(goal===from)return;
    if(!player){
      if(v.site)v.previous=v.site.targetId;
      v.site=this.stops.get(goal)!;
    }
    for(let j=goal;j!==from;j=via.get(j)!)v.route.push(j);
  }
  // A real job always cancels this visit. step returns false when a worker
  // needs the normal station planner, including yielding to an approaching player.
  step(id:string,role:string,now:number,cells:Map<string,number>,
    occupied:Set<number>,clearance:Map<number,number>,player?:Player){
    const here=cells.get(id);
    if(here===undefined || (clearance.get(here)??Infinity)<1.4**2){this.cancel(id);return false}
    const p=this.graph.get(here)!;
    if(player && distance(p,player)>24**2){this.cancel(id);return false}
    let v=this.visits.get(id);
    if(!v || v.role!==role || v.coach!==player?.id){
      this.cancel(id);
      v=startVisit(id,role,now);
      if(player)v.coach=player.id;
      this.visits.set(id,v);
    }
    if(player && distance(p,player)>=1.4**2 && this.canTalk(p,player)){
      if(!v.round)v.round={intent:"coach",partnerId:player.id,targetId:"",startedAt:now,until:now+7000};
      return true;
    }
    if(!player && v.next>now)return true;
    this.release(id,v);
    const free=(j:number)=>!occupied.has(j) && (clearance.get(j)??Infinity)>=1.4**2;
    if(player || !v.route.length || !free(v.route.at(-1)!)){
      v.route.length=0;
      this.plan(v,here,free,player);
    }
    const move=v.route.pop();
    if(move===undefined){
      if(!player)v.next=now+1500;
      return false;
    }
    occupied.delete(here);
    occupied.add(move);
    cells.set(id,move);
    if(!player && !v.route.length)this.arrive(id,v,now,cells,true);
    return true;
  }
}
