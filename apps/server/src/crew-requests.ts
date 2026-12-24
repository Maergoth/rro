import type {Snapshot} from "./types.js";

// Coworkers can point out work. They never reserve a task, change a deadline
// or complete it by talking to the player.
type Cue={key:string;from:string[];text:string;priority:number;preferred?:string;tip?:string};
type Position={id:string;x:number;y:number;round?:{intent:string;partnerId?:string}};
type Approach={slotId:string;playerId:string;key:string;name:string;until:number;spoken?:CrewRequest};
type Memory={next:number;seen:Map<string,number>;active?:Approach;x:number;y:number;idleAt:number;
  follow?:{key:string;until:number}};
export type CrewRequest={id:string;slotId:string;speaker:string;text:string;until:number};
const line=["chef","cook","manager"];
const floor=["host-busser","server","manager"];
const table=(label:string)=>label.replace(/^T(?=\d)/,"Table ").replaceAll("+T"," + ");

export function crewCues(s:Snapshot,role:string,player:string):Cue[]{
  const list:Cue[]=[];
  function ask(key:string,from:string[],text:string,priority:number,preferred?:string,tip?:string){
    list.push({key,from,text,priority,...(preferred?{preferred}:{}),...(tip?{tip}:{})});
  }
  const prep=s.shift.serviceMode==="prep";
  const stand=s.hostStand?.tables??[];
  const mine=new Set(stand.filter(t=>(t.greeterId??t.serverId)===player).map(t=>t.partyId));
  const kitchen=role==="cook" || role==="chef";
  const pit=s.cleanup.pit;
  const open=s.tasks.filter(t=>t.state==="open" && !t.claimedByCharacterId &&
    !(t.context as any)?.practice && !(t.context as any)?.guestChallenge);
  // Use the same private, sensed tasks as the floor. A manager can explain
  // the next step, never reveal a diner's hidden order or reserve their table.
  if(s.hygiene?.dirty && !s.hygiene.washingUntil){
    ask("wash/"+player,["manager"],"Have you washed your hands lately? Wash up at the dish station before handling food.",155,
      undefined,"Hands still dirty? Choose Wash hands at the dish station and stay there for five seconds.");
  }
  if(!prep){
    const ready=new Map((s.pass??[]).filter(tray=>tray.stage==="ready" && !tray.claimedByCharacterId)
      .map(tray=>[tray.taskId,tray]));
    for(const task of open){
      const c=(task.context??{}) as Record<string,unknown>;
      // Existing support picks one task the worker can cover while their
      // own queue is clear. Never redirect an entire crew to another section.
      const cover=s.support?.id===task.id;
      const cleaning=role==="host-busser" || role==="dishwasher" || cover;
      if(role==="host-busser" && typeof c.surface==="string" && /^(table|chairs):/.test(c.surface)){
        const object=c.surface.slice(c.surface.indexOf(":")+1);
        const place=s.hostStand?.floorTables?.find(t=>t.tableObjectId===object && !t.sat && !t.partyId);
        if(place){
          const label=table(place.label);
          ask("wipe/"+task.id,["manager"],`Can you wipe ${c.surface.startsWith("chairs:")?"the chairs at ":""}${label} before we seat anyone there?`,
            82,undefined,`Look for the Wipe mark at the stand. Walk to ${label} and wipe off the marks.`);
        }
      }
      if(cleaning && (c.surface==="restroom" || c.surface==="restroom-supplies") &&
          s.layout.restroom && s.sanitation?.stations.some(r=>r.key===c.surface)){
        const refill=c.surface==="restroom-supplies";
        ask("bathroom/"+task.id,["manager","host-busser","server"],
          refill?"Can you restock the bathroom? The dispensers need supplies.":"Can you clean the bathroom? The sink needs wiping.",
          refill?105:90,undefined,refill?"Go to the bathroom sink and choose Refill dispensers. Then wash your hands.":
            "At the bathroom sink, choose Wipe Restroom sink. Wash your hands when you’re done.");
      }
      if(s.hygiene?.dirty || !task.partyId)continue;
      const row=stand.find(t=>t.partyId===task.partyId);
      if(!cover && !(role==="server" && (mine.has(String(task.partyId)) || row && !row.greeterId && !row.serverId)))continue;
      const tray=ready.get(String(task.id));
      const place=row?.tableLabel??tray?.table.split(" · ")[0]??s.parties.find(p=>p.id===task.partyId)?.tableLabel;
      if(!place)continue;
      const label=table(String(place));
      if(tray && task.activityId==="server-delivery-seat-match" && !c.drinkOnly && !task.phaseIndex){
        ask("run/"+task.id,["manager","chef","cook"],`Can you run food to ${label}? It’s ready at the pass.`,130,
          undefined,`${label} is still waiting. At the pass, choose Load tray, then Deliver food at the table.`);
      }
      if(c.part!=="refill")continue;
      if(task.activityId==="server-seat-order"){
        if(c.deferredOrder)ask("register/"+task.id,["manager"],`Can you ring in ${label}’s drink refills?`,112,
          undefined,`The refills for ${label} still need entering. Open the order at a POS terminal.`);
        else ask("refill/"+task.id,["manager"],`Can you take drink refills for ${label}? Check with the guests.`,112,
          undefined,`Go over to ${label} and choose Take Order to hear who wants another drink.`);
      }else if(task.activityId==="server-beverage-discovery"){
        ask("pour/"+task.id,["manager"],`Can you pour the refill for ${label} at the drinks station?`,115,
          undefined,`Look for ${label}’s ticket at the drinks station. Pour the refill and take it back to them.`);
      }else if(task.activityId==="server-delivery-seat-match" && c.drinkOnly && !c.drinkCarried){
        const station=c.barWell?"bar":"drinks station";
        ask("glass/"+task.id,["manager"],`Can you bring ${label} their refill? Pick it up at the ${station}.`,120,
          undefined,`The refill for ${label} is at the ${station}. Pick up the glass, then choose Serve drinks at the table.`);
      }
    }
  }
  if(kitchen){
    for(const ticket of s.kitchen.tickets??[]){
      if(!ticket.table || ticket.ready || !ticket.items.some(i=>!i.ready && i.stage!=="pass" &&
        (!i.taskId || open.some(t=>t.id===i.taskId)) &&
        (role==="chef" || i.stage==="heat" || i.stage==="prep")))continue;
      const label=table(ticket.table);
      if(ticket.recook)ask("refire/"+ticket.id,["server","chef","manager"],
        `Can you get the remake for ${label} going first?`,110,ticket.server);
      else if(ticket.dueAt<=s.serverTime)ask("late/"+ticket.id,["server","manager","chef"],
        `${label}’s been waiting a while. Can you check their ${ticket.course.toLowerCase()}?`,100,ticket.server);
    }
    for(const side of s.kitchen.sideOrders??[]){
      const short=side.needed-side.cooking-side.ready;
      if(short>0)ask("side/"+side.sideId,line,
        `We need ${short} more ${short===1?"portion":"portions"} of ${side.label}. Can you ${side.hot?"start a pan":"prep a batch"}?`,80);
    }
    for(const item of s.wholeStock??[]){
      const needed=s.prepTargets?.proteins[item.protein]?.needed;
      const cut=s.proteinCatalog?.find(c=>c.protein===item.protein);
      if(needed && cut && item.units>0)ask("cut/"+item.protein,line,
        `We’ll need ${cut.label.toLowerCase()} today. Can you portion some at prep?`,55);
    }
    for(const item of s.pantry??[]){
      if(item.whole && s.prepTargets?.ingredients[item.ingredient]?.needed)
        ask("prep/"+item.ingredient,line,`Can you prep some ${item.label.toLowerCase()}? We’re short for today.`,54);
    }
  }
  if(kitchen || role==="dishwasher"){
    for(const bin of s.drawers??[])for(const item of bin.items){
      if(item.ready || !item.reserve || bin.capacity-bin.used-bin.held<item.space)continue;
      const plan=bin.kind==="protein"?s.prepTargets?.proteins:s.prepTargets?.ingredients;
      if(plan?.[item.id]?.remaining)ask("stock/"+item.id,line,
        `We’re out of ${item.label.toLowerCase()} on the line. Can you grab some from the walk-in?`,70);
    }
  }
  if(role==="server"){
    for(const task of open){
      if(!mine.has(String(task.partyId)) || s.serverTime-Number(task.createdAt)<18_000 || (task.context as any)?.part==="refill")continue;
      const row=stand.find(t=>t.partyId===task.partyId)!;
      const label=table(row.tableLabel);
      if(task.activityId==="server-contextual-greeting" && !row.greeterId)
        ask("greet/"+task.id,["host-busser","manager"],`I’ve got you down for ${label}. Can you say hello?`,75);
      if(task.activityId==="server-seat-order")
        ask("order/"+task.id,floor,`${label} looks ready. Can you go take their order?`,70);
    }
    if(!s.hygiene?.dirty)for(const glass of s.bar?.ready??[]){
      if(stand.some(t=>mine.has(t.partyId) && t.tableLabel===glass.tableLabel))
        ask("glass/"+glass.id,["bartender","server"],`The ${glass.label} for ${table(glass.tableLabel)} is ready at the bar.`,88);
    }
  }
  if(role==="bartender"){
    for(const drink of s.bar?.tickets??[]){
      if(!drink.claimedByCharacterId && drink.dueAt<=s.serverTime)
        ask("bar/"+drink.id,["server","manager"],`Still waiting on the ${drink.label} for ${table(drink.tableLabel)}. Can you make it next?`,95,drink.server);
    }
    for(const item of s.bar?.inventory??[]){
      if(item.available<item.unitMl*.2 && item.reserve>=item.unitMl)
        ask("load/"+item.id,["bartender","manager","server"],`We’re running low on ${item.label.toLowerCase()}. Can you restock the well?`,70);
    }
  }
  if(role==="host-busser" || role==="dishwasher"){
    if(pit && pit.clean>0 && pit.clean>=pit.cleanCapacity*.65)
      ask("clean",["dishwasher","chef","cook"],"The clean rack’s filling up. Could you put a stack away?",85);
    if(pit && pit.dirty>0 && (pit.waiting || pit.dirty>=pit.dirtyCapacity*.65))
      ask("dirty",["cook","chef","host-busser"],"The dish pit’s backing up. Can you run a load?",80);
    if(s.cleanup.cans?.some(c=>Number(c.count)>=c.capacity))
      ask("trash",line,"One of the kitchen bins is full. Can you take it out?",65);
  }
  if(role==="host-busser"){
    for(const task of open){
      if(task.activityId==="host-busser-arrival-dialogue" && s.serverTime-Number(task.createdAt)>15_000)
        ask("arrival/"+task.id,["server","manager"],"There’s a party waiting at the stand. Can you get them seated?",90);
      if(task.activityId==="host-busser-reset-sequence"){
        const place=s.parties.find(p=>p.id===task.partyId)?.tableLabel;
        if(place)ask("reset/"+task.id,["server","manager"],`Can you clear ${table(String(place))} for the next party?`,75);
      }
    }
  }
  if(role==="manager"){
    if(s.cleanup.maintenance)ask("repair",["dishwasher","chef","cook"],"Can you check the equipment? We’ve got a repair waiting.",85);
    if(s.kitchen.tickets?.some(t=>!t.ready && t.dueAt<s.serverTime))
      ask("backlog",["chef","server"],"We’re behind on food. Can you send someone to help the line?",75);
    if(s.cleanup.spills)ask("spill",floor,"We’ve got a spill. Can you get someone on the mop?",70);
  }
  if(prep){
    const queue=s.shift.openingQueue as {size:number}[]|undefined;
    const first=queue?.[0];
    if(first && role==="host-busser")ask("doors",["manager","server"],
      `First party outside has ${first.size}. Can you find them a table for opening?`,45);
    if(first && role==="server")ask("doors",["host-busser","manager"],
      "Guests are lining up. Check the rotation at the stand before we open.",40);
    if(first && role==="manager")ask("doors",["host-busser","chef"],
      "There’s a line outside. Can you check our coverage before we open?",40);
    const cold=kitchen && s.kitchen.sideOrders?.find(i=>!i.hot && !i.cooking && !i.ready);
    if(cold)ask("cold",line,`Can you prep a batch of ${cold.label} before the first tickets come in?`,25);
    if(role==="bartender" && s.bar?.inventory.some(i=>i.reserve>=i.unitMl && i.available+i.unitMl<=i.capacity))
      ask("open-bar",["manager","server"],"Can you top up the well before the first round?",25);
    if(role==="dishwasher" && pit && !pit.dirty && !pit.clean)
      ask("open-pit",line,"Can you check the dish pit and wash up before we open?",20);
  }
  return list.sort((a,b)=>b.priority-a.priority);
}

export class CrewRequests{
  private shifts=new Map<string,Map<string,Memory>>();
  clear(shift:string){this.shifts.delete(shift)}

  // Pathfinding is shared by everyone. Only the addressed worker's private
  // view contains the words. Polling the same snapshot cannot repeat a line.
  routes(shift:string,people:{id:string}[],now:number){
    const crew=this.shifts.get(shift);
    const routes:{slotId:string;playerId:string}[]=[];
    if(crew)for(const [id,m] of crew){
      if(!people.some(p=>p.id===id)){crew.delete(id);continue}
      const a=m.active;
      if(a && a.until>now)routes.push({slotId:a.slotId,playerId:id});
    }
    return routes;
  }

  view(s:Snapshot,player:string,role:string):CrewRequest|undefined{
    const id=String(s.shift.id),now=s.serverTime;
    if(s.shift.state!=="open" || s.shift.closedTraining || !["prep","open"].includes(String(s.shift.serviceMode))){
      this.clear(id);return;
    }
    const me=s.presences.find(p=>p.characterId===player && p.kind==="employee");
    if(!me){this.shifts.get(id)?.delete(player);return}
    const team=this.shifts.get(id)??new Map<string,Memory>();
    this.shifts.set(id,team);
    const x=Number(me.x),y=Number(me.y);
    const m:Memory=team.get(player)??{next:now+2500,seen:new Map(),x,y,idleAt:now+10_000};
    team.set(player,m);
    // Existing snapshots double as an idle check. A worker heading to a
    // station doesn't need another instruction or an NPC following them.
    if(Math.hypot(m.x-x,m.y-y)>1.5){
      m.x=x;m.y=y;m.idleAt=now+10_000;
    }
    const a=m.active;
    if(!a && m.next>now)return;
    const positions=(s.layout.crewPositions??[]) as Position[];
    const busy=s.vitals?.exhausted || s.trainingTables.some(t=>t.characterId===player) || s.stockCarry ||
      s.walkingTo || s.hygiene?.washingUntil || s.busTubs?.some(t=>t.workerId===player) ||
      s.kitchen.sidePans?.some(p=>p.carrier===player || p.mixing && p.workerId===player) ||
      (s.layout.tools as {worker?:string}[]|undefined)?.some(t=>t.worker===player) ||
      s.tasks.some(t=>t.claimedByCharacterId===player) || s.bar?.tickets.some(t=>t.claimedByCharacterId===player);
    if(busy)m.idleAt=now+10_000;
    const choices=busy?[]:crewCues(s,role,player);
    if(!a && (!choices.length || choices[0]?.tip && now<m.idleAt)){m.next=now+2500;return}
    const free=s.dutySlots.flatMap(slot=>{
      const npc=slot.npc as (Record<string,unknown>&{roleId:string;name:string})|null;
      if(slot.staffing!=="npc" || !npc || npc.activityId || npc.applianceId || npc.tableObjectId ||
        npc.workSpot || npc.stop || npc.leadingPartyId || npc.pickup || npc.returnTo)return [];
      const pos=positions.find(p=>p.id===slot.id);
      if(!pos)return [];
      const distance=Math.hypot(pos.x-x,pos.y-y);
      return distance<=24?[{slotId:pos.id,npc,pos,distance}]:[];
    });
    if(a){
      const speaker=free.find(p=>p.slotId===a.slotId && p.npc.name===a.name);
      const cue=choices.find(c=>c.key===a.key && speaker && c.from.includes(speaker.npc.roleId));
      const reached=speaker?.pos.round?.intent==="coach" && speaker.pos.round.partnerId===player && speaker.distance<=3.6;
      if(!cue || now>=a.until || cue.tip && now<m.idleAt || (a.spoken && !reached)){
        delete m.active;
        if(!a.spoken)m.next=now+8000;
        return;
      }
      if(!reached)return;
      if(!a.spoken){
        a.until=now+7000;
        const manager=speaker?.npc.roleId==="manager" && !!cue.tip;
        const follow=manager && m.follow?.key===a.key && m.follow.until>now;
        a.spoken={id:a.slotId+"/"+now,slotId:a.slotId,speaker:manager?a.name+" · Manager":a.name,
          text:follow?cue.tip!:cue.text,until:a.until};
        if(manager){
          if(follow)delete m.follow;
          else m.follow={key:a.key,until:now+150_000};
          m.next=now+(follow?45_000:25_000);
          m.seen.set(a.key,m.next);
        }else{
          m.next=now+50_000;
          m.seen.set(a.key,now+(s.shift.serviceMode==="prep"?300_000:180_000));
        }
      }
      return a.spoken;
    }
    m.next=now+2500;
    for(const [key,until] of m.seen)if(until<=now)m.seen.delete(key);
    for(const cue of choices){
      if(m.seen.has(cue.key) || cue.tip && (now<m.idleAt || [...team.values()].some(p=>(p.seen.get(cue.key)??0)>now)))continue;
      let best=Infinity;
      for(const {slotId,npc,distance} of free){
        const rank=cue.from.indexOf(npc.roleId);
        if(rank<0 || npc.roleId===role && cue.from.length>1)continue;
        const score=distance+rank*3-(npc.name===cue.preferred || cue.tip && npc.roleId==="manager"?30:0);
        if(score>=best || [...team.values()].some(p=>p!==m && p.active && p.active.until>now &&
          (p.active.slotId===slotId || p.active.key===cue.key)))continue;
        best=score;
        m.active={slotId,playerId:player,key:cue.key,name:npc.name,until:now+12_000};
      }
      if(m.active)break;
    }
  }
}
