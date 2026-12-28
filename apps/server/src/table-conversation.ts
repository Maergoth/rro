import {createHash} from "node:crypto";
import {guestCadence,guestVoice} from "./guest-cadence.js";
import {orderLine} from "./guest-order.js";
import {barRecipe} from "./bar-stock.js";
import {ApiError,type Database} from "./types.js";
import type {planVisit} from "./meal-sequence.js";
import {mains,drinks,sides,starters,desserts} from "./menu.js";
import {tableParty,type Seating,type SeatPlan} from "./seat-service.js";
import {customize,dressings,menuPrice,recipeItem,topping,toppingsFor,servingTemps,type Board} from "./menu-board.js";
import {portionFor} from "./portions.js";
import {reserveMain} from "./protein-cuts.js";
import type {VisitChoice,VisitCourse} from "./visit-menu.js";

const voices=["Warm","Playful","Direct","Formal"];
type DinnerTray={menuId:string, places:{index:number,side:string}[]};
type Preferences=Partial<Seating>&{trays?:DinnerTray[],courseSeats?:number[],lineOffset?:number,board?:Board,starters?:string[],desserts?:string[],favorite:number,hint:number,pace:number,side:string,sides:string[],table:string,bulk:boolean,tone?:number,plan?:ReturnType<typeof planVisit>,
  sharedChoices?:(VisitChoice & {seat:number,tray?:number})[],
  npcDrinks?:Record<number,{slot:string,modifier:string}>,
  playerChoice?:VisitChoice,playerChoices?:Partial<Record<VisitCourse,VisitChoice>>,npcChoice?:OrderDetails,varietyHappiness?:number,rapport?:number};
type Context=Record<string,unknown>;
type Task={id:string,activity_id:string,party_id?:string|null,phase_index:number};
export type ServingRequest={temperature:string,modifiers:string[],sideModifiers:string[]};
export type ServingDetails=Pick<VisitChoice,"course"|"slot"|"id"|"temperature"|"modifiers"|"sideSlot"|"side"|"sideModifiers">;
type OrderDetails=ServingDetails & Pick<VisitChoice,"temperatureLabel"|"modifierLabels"|"sideModifierLabels"|"modifierCents">;

// Independent of the ticket id. A refill, a bar handoff or a replacement
// must agree with the speaker, even for two teas at the same table.
function drinkTemperature(person:Preferences,slot:string,seat=1){
  const item=recipeItem(slot,person.board);
  const temps=servingTemps(slot,person.board);
  const usual=temps.find(t=>t.id===item?.defaultTemperatureId);
  if(temps.length<2)return usual;
  const key=person.plan?.opening && seat>1?slot+"/"+seat:slot;
  const roll=createHash("sha256").update("drink/"+person.pace+"/"+key).digest()[0]!;
  // Brewed tea is equally likely hot or cold. Most coffee is served hot.
  return roll<(item?.askTemperature?128:48)?temps.find(t=>t!==usual):usual;
}

function nameDrinkTemperature(slot:string,board:Board|undefined,temperature:string){
  const item=recipeItem(slot,board);
  return item?.askTemperature || temperature!==item?.defaultTemperatureId;
}

function drinkSeat(c:Context){
  return (c.drinkSeats as number[]|undefined)?.[0]??Number(c.refillSeat??0)+1;
}

// Keep only the seat's slot and requested ingredient on the visit. Resolve
// its labels, price and the same temperature from that party's frozen menu.
function drinkRequest(person:Preferences,seat:number){
  const request=person.npcDrinks?.[seat];
  if(!request)return;
  const {slot,modifier}=request;
  const item=recipeItem(slot,person.board),extra=topping(modifier);
  if(!item || !extra)return;
  const temp=drinkTemperature(person,slot,seat);
  return {npcDrink:true,course:"drink" as const,slot,id:item.id,temperature:temp?.id??"",temperatureLabel:temp?.label??"",
    modifiers:[extra.id],modifierLabels:[extra.label],modifierCents:extra.priceCents,
    sideSlot:"",side:"",sideModifiers:[],sideModifierLabels:[]};
}

function visitor(person:Preferences,course:VisitCourse,c:Context,seat=drinkSeat(c)){
  if(person.sharedChoices){
    const picks=person.sharedChoices;
    if(picks.length===1)return picks[0]?.course===course?picks[0]:undefined;
    return picks.find(p=>p.course===course && (course==="main"?p.tray===Number(c.dinnerTray??1):p.seat===seat));
  }
  // Companion trays belong to the other diners, even when everyone
  // ordered the same dish. They never inherit the player's preferences.
  if(Number(c.dinnerTray)>1)return;
  if(course==="drink" && !c.barExtra && (c.part!=="refill" || c.repeatDrink)){
    const request=drinkRequest(person,seat);
    if(request && (c.conversation || !c.drinkId || c.drinkId===request.slot || c.drinkId===request.id))return request;
  }
  if(person.npcChoice?.course===course){
    if(course==="drink" && person.plan?.opening && seat!==1)return;
    if(c.part!=="refill" || c.repeatDrink)return person.npcChoice;
  }
  return person.playerChoice?.course===course?person.playerChoice:person.playerChoices?.[course];
}

// Use the menu frozen for this party, even if prices change while the
// server is writing. A side and a bundled starter are included in the main.
export function orderUnitCents(c:Context,part:string,slot:string,seat?:number){
  const person=c.guestVoice as Preferences;
  if(part==="side" || part==="starter" && person.plan?.pair)return 0;
  if(c.reorderStage==="call")return Number(c.unitCents);
  const detail=visitor(person,part==="refill"?"drink":part as VisitCourse,c,seat);
  return menuPrice(slot,person.board)+(detail?.slot===slot?Number(detail.modifierCents??0):0);
}

// One job for like preparations, even at a joined table. Different
// temperatures and modifiers need their own pour and tray.
export function drinkBatches(plan:ReturnType<typeof planVisit>,person:Preferences){
  if(person.sharedChoices)return person.sharedChoices.map(p=>({drinkId:p.slot,drinkSeats:[p.seat]}));
  const batches=new Map<string,{drinkId:string,drinkSeats:number[]}>();
  for(const [i,slot] of (plan.opening??[]).entries()){
    const special=i===0 && person.npcChoice?.course==="drink"?"custom":person.npcDrinks?.[i+1]?.modifier??"";
    const key=slot+"/"+(drinkTemperature(person,slot,i+1)?.id??"")+"/"+special;
    const batch=batches.get(key)??{drinkId:slot,drinkSeats:[]};
    batch.drinkSeats.push(i+1);
    batches.set(key,batch);
  }
  // Joined tables can seat sixteen. Keep every guest on one ticket small
  // enough for a single pass tray, with the original seat assignments.
  return [...batches.values()].flatMap(({drinkId,drinkSeats})=>
    Array.from({length:Math.ceil(drinkSeats.length/8)},(_,i)=>({drinkId,drinkSeats:drinkSeats.slice(i*8,i*8+8)})));
}

// A burger comes with one slice. A separate slice still needs prep. The
// private order supplies the initial quantity and the kitchen ticket a refire.
export function tomatoSlices(c:Context){
  if(c.tomato || c.extra || (c.part && c.part!=="main") || Number(c.dinnerTray)>1 && !c.servingDetails)return 1;
  const choice=c.guestVoice?visitor(c.guestVoice as Preferences,"main",c):undefined;
  const ids=choice?.slot===c.menuId?choice?.modifiers:(c.servingDetails as ServingDetails|undefined)?.modifiers;
  return ids?.includes("extra-sliced-tomato")?2:ids?.includes("side-sliced-tomato")?1:
    ids?.includes("no-tomato") || c.omitTomato?0:1;
}

// Each diner's drink gets its own roll. A long list of dressings must
// never reduce the chance of someone asking for lemon in their tea.
export function planTopping(person:Preferences,party:string,main:string,drink:string,quantity:number,remaining:number,
  variety={customOrderChance:25,varietyHappiness:0}){
  const plan=person.plan;
  if(!plan)return;
  for(const slot of [plan.pair?"":plan.starter,plan.refill,plan.dessert,plan.after,...(plan.rounds??[]).map(r=>r.slot)])
    if(slot)remaining-=menuPrice(slot,person.board);
  const chance=12+Math.round(.45*variety.customOrderChance);
  const rolls=createHash("sha256").update("drink-extras/"+party).digest();
  for(const [i,slot] of (plan.opening??[drink]).entries()){
    if(rolls[2*i]!*100>=256*chance)continue;
    const servings=1+Number(!!plan.refillSeats?.includes(i))+Number(!i && !!plan.after);
    const budget=Math.max(0,remaining+menuPrice(drink,person.board)-menuPrice(slot,person.board));
    const options=toppingsFor(slot,person.board).filter(t=>t.priceCents*servings<=budget);
    if(!options.length)continue;
    const extra=options[rolls[2*i+1]!%options.length]!;
    (person.npcDrinks??={})[i+1]={slot,modifier:extra.id};
    person.varietyHappiness=variety.varietyHappiness;
    if(i===0)remaining-=extra.priceCents*servings;
  }
  // The shared food request retains its own variety roll and budget.
  const seed=createHash("sha256").update("topping/"+party).digest();
  if((person.diners?.length??1)>4 || seed[0]!*100>=256*variety.customOrderChance)return;
  if(person.trays){
    const first=person.trays[0]!;
    quantity=first.places.length;
    person.side=first.places[0]!.side;
  }
  const slots:[Exclude<VisitCourse,"drink">,string][]=[["starter",plan.starter],["dessert",plan.dessert]];
  if(quantity===1)slots.push(["main",main],["side",person.side]);
  const options=slots.flatMap(([part,key])=>key?toppingsFor(key,person.board)
    .filter(t=>t.priceCents<=remaining).map(t=>({part,t})):[]);
  if(!options.length)return;
  const selected=options[seed.readUInt16LE(1)%options.length]!;
  person.varietyHappiness=variety.varietyHappiness;
  const {part,t}=selected,side=part==="side",course=side?"main":part;
  const slot=course==="main"?main:plan[course];
  const dish=recipeItem(slot,person.board)!;
  const temps=servingTemps(slot,person.board);
  const cut=mains.find(m=>m.id===slot);
  const temp=cut && temps.length?temps.find(o=>o.label===portionFor(cut.protein,party+"/"+slot+"/"+(plan.starter?2:1),
    cut.sear,cut.grillRate,false,0,undefined,temps.map(t=>t.label)).doneness):temps.find(o=>o.id===dish.defaultTemperatureId);
  const sideSlot=course==="main"?person.side:"";
  person.npcChoice={course,id:dish.id,slot,temperature:temp?.id??"",temperatureLabel:temp?.label??"",
    modifiers:side?[]:[t.id],modifierLabels:side?[]:[t.label],modifierCents:t.priceCents,
    sideSlot,side:recipeItem(sideSlot,person.board)?.id??"",sideModifiers:side?[t.id]:[],sideModifierLabels:side?[t.label]:[]};
}

// The order pad has one row for recalling details. Offer complete combinations
// when multiple toppings are requested, with alternatives drawn from that recipe.
function recallOptions(choice:OrderDetails,side:boolean,board:Board|undefined,seed:number){
  const slot=side?choice.sideSlot:choice.slot;
  const extras=side?choice.sideModifierLabels:choice.modifierLabels;
  const implicit=side || (choice.course==="drink" && !nameDrinkTemperature(slot,board,choice.temperature));
  const temp=implicit?"":choice.temperatureLabel;
  const temps=implicit?[]:servingTemps(slot,board).map(x=>x.label);
  // A visit already in progress may have ordered from an older menu.
  if(temp && !temps.includes(temp))temps.push(temp);
  if(!extras.length)return {values:temps.length>1?temps:[],target:temp};
  const describe=(t:string,list:string[])=>[t,...list].filter(Boolean).join(", ");
  const target=describe(temp,extras);
  const values=[target];
  const ids=side?choice.sideModifiers:choice.modifiers;
  const used=new Set(ids.slice(0,-1).map(id=>topping(id)?.baseId??id));
  const dressed=dressings.some(id=>used.has(id));
  const options=toppingsFor(slot,board).filter(t=>!used.has(t.baseId??t.id) && !(dressed && dressings.includes(t.baseId??t.id)))
    .map(o=>o.label).filter(s=>!extras.includes(s));
  if(options.length)values.push(describe(temp,[...extras.slice(0,-1),options[seed%options.length]!]));
  const other=temps.find(t=>t!==temp);
  if(other)values.push(describe(other,extras));
  else if(extras.length>1)values.push(describe(temp,extras.slice(1)));
  else if(options.length>1)values.push(describe(temp,[options[(seed+1)%options.length]!]));
  if(values.length===1)values.push(temp||"No extras");
  const start=seed%values.length;
  return {values:[...values.slice(start),...values.slice(0,start)],target};
}

// Freeze preferences and side availability at admission. Edits to the menu
// apply to new arrivals. Existing tickets without these fields stay playable.
export function newPreferences(party:string,table:string,available:string[],bulk:boolean,size=1):Preferences{
  const seed=createHash("sha256").update("table/"+party).digest();
  const side=available[seed[4]!%available.length]!;
  return {...tableParty(seed,size,available,side),favorite:seed[0]!%4,hint:seed[1]!%2,pace:seed.readUInt16LE(2)%1301,table,bulk,
    sides:available,side};
}

// One main per person on group bookings. Keep a tray to two of the same
// entree so the cook can fire it together. Sides belong to diners, not trays.
// Save the plan with the greeting, never in the public order summary.
export function dinnerTrays(party:string,size:number,mains:string[],stock:Map<string,number>,sides:string[],individual=false,board?:Board){
  const seed=createHash("sha256").update("dinner/"+party).digest();
  const seats=Array.from({length:size},(_,i)=>i);
  for(let i=size-1;i>0;i--){
    const j=seed[i]!%(i+1);
    [seats[i],seats[j]]=[seats[j]!,seats[i]!];
  }
  const trays:DinnerTray[]=[];
  const left=new Map(stock);
  if(individual){
    // Reserve a real portion for each guest from today's affordable mains.
    // The first diner keeps the budget-weighted order. Pair matching plates
    // for the line, retaining each speaker, seat and side.
    for(const [i,index] of seats.entries()){
      const options=mains.filter(id=>(left.get(id)??0)>0);
      if(!options.length)return null;
      const menuId=options[i===0?0:seed[i]!%options.length]!;
      reserveMain(left,menuId,1,board);
      const place={index,side:sides[seed[index+16]!%sides.length]!};
      const pair=trays.find(t=>t.menuId===menuId && t.places.length<2);
      if(pair)pair.places.push(place);
      else trays.push({menuId,places:[place]});
    }
    return trays;
  }
  for(const menuId of mains){
    let count=Math.min(seats.length,left.get(menuId)??0);
    reserveMain(left,menuId,count,board);
    while(count>0){
      const places=seats.splice(0,Math.min(count,2)).map(index=>({index,side:sides[seed[index+16]!%sides.length]!}));
      trays.push({menuId,places});
      count-=places.length;
    }
  }
  return seats.length?null:trays;
}

function greetingReaction(rapport:number){
  return rapport>=65?1:rapport<=35?-1:0;
}

function reactionText(match:number){
  return match>0?"They light up.":match<0?"They look away.":"They nod politely.";
}

function response(person:Preferences){
  const {tone,rapport}=person;
  const match=rapport!==undefined?greetingReaction(rapport):
    tone===undefined?0:tone===person.favorite?1:(tone+2)%4===person.favorite?-1:0;
  return {match,reaction:tone===undefined?"":reactionText(match)};
}

// Two lines draw a smile and two draw a frown. A given guest keeps the
// same preferences through retries, handoffs and subsequent courses.
function greetingRound(person:Preferences){
  const preferences=person.hint?[2,1,-2,-1]:[2,-1,-2,1];
  return {approaches:voices.map((label,i)=>({
    id:label.toLowerCase(),preference:preferences[(i-person.favorite+4)%4]!
  }))};
}
type Greeting=ReturnType<typeof greetingRound>;

export function greetingSequence(round:Greeting){
  return round.approaches.flatMap((a,i)=>a.preference>0?[i]:[]);
}

function judgeGreeting(round:Greeting,inputs:unknown){
  if(!Array.isArray(inputs) || inputs.length!==2)throw new ApiError(400,"Choose two different lines.");
  const picks=inputs.map(value=>typeof value==="string"?round.approaches.findIndex(a=>a.id===value):value);
  if(picks.some(i=>!Number.isInteger(i) || i<0 || i>=round.approaches.length) || picks[0]===picks[1])
    throw new ApiError(400,"Choose two different lines.");
  // Equal weight in either order. One smile and one frown cancel out.
  const preference=(i:number)=>round.approaches[i]!.preference;
  const match=picks.filter(i=>preference(i)>0).length-1;
  const tone=picks.reduce((a,b)=>Math.abs(preference(a))>=Math.abs(preference(b))?a:b);
  const rapport=50+24*match;
  return {success:true,modifier:8*match,softened:false,outcome:reactionText(match),
    tone,rapport,accuracy:50+50*match};
}

// Keep the menu the party saw on arrival, including custom recipes. A
// visit saved before the optional course lists were stored can still order
// from its original plan. IDs refer to menu slots, not illustrations.
function orderMenu(person:Preferences,c:Context,requested:string,details:string[],sideId?:string,sideDetails:string[]=[]){
  const sections=[
    ["drinks",drinks,c.offeredDrinks],["appetizers",starters,person.starters??person.plan?.starters],
    ["entrees",mains,c.offeredMains],["sides",sides,person.sides],
    ["desserts",desserts,person.desserts??person.plan?.desserts]
  ] as const;
  return sections.flatMap(([category,items,available])=>items.flatMap(item=>{
    const id=item.id;
    if(requested!==id && sideId!==id && !(Array.isArray(available) && available.includes(id)))return [];
    const labels=new Set([
      ...servingTemps(id,person.board).map(t=>t.label),
      ...toppingsFor(id,person.board).map(t=>t.label),
      ...(requested===id?details:id===sideId?sideDetails:[])
    ]);
    return [{id,category,label:customize(item,person.board).label,artId:recipeItem(id,person.board)?.id??id,
      modifiers:labels.size?["As served",...labels]:[]}];
  }));
}

// A previous server or an NPC may already have sent another tray, or one
// line of a pair. Reopening the draft must not ask for those dishes again.
export function remainingDinnerSeats(db:Database,party:string,c:Context){
  const person=c.guestVoice as Preferences|undefined;
  if(!c.withSide || !person?.courseSeats || c.reorderStage)return;
  const billed=db.prepare(`SELECT json_extract(step.value,'$.order.seat') seat
    FROM service_tasks t JOIN json_each(t.history_json) step
    WHERE t.party_id=? AND t.activity_id='server-seat-order' AND t.action_count>0
      AND coalesce(json_extract(t.context_json,'$.part'),'main')='main'
      AND json_extract(t.context_json,'$.reorderStage') IS NULL`).all(party);
  if(!billed.length)return;
  const seats=new Set(billed.map(row=>Number(row.seat)));
  person.courseSeats=person.courseSeats.filter(seat=>!seats.has(seat));
}

// Task deadlines need the exact spoken line, including the speaker and
// cadence. Build the POS catalog only when someone needs the conversation.
export function speechDuration(task:Task,c:Context){
  return prepareSpeech(task,c).readMs;
}

export function talk(task:Task,c:Context){
  return prepareSpeech(task,c).present();
}

function prepareSpeech(task:Task,c:Context){
  const person=c.guestVoice as Preferences;
  const withSide=c.withSide===true && task.activity_id==="server-seat-order";
  const part=(c.part==="starter" || c.part==="dessert" || c.part==="refill")?c.part:task.activity_id==="server-contextual-greeting"?(task.phase_index?"drink":"tone"):(task.phase_index && !withSide?"side":"main");
  const drink=part==="drink" || part==="refill",main=part==="main",hello=part==="tone";
  const second=withSide?task.phase_index===1:part==="side" && task.phase_index===2;
  const refills=part==="refill" && Array.isArray(c.refillSeats)?c.refillSeats:undefined;
  const index=refills?Number(refills[task.phase_index]):part==="drink" && person.courseSeats?
    (person.courseSeats[task.phase_index-1]??task.phase_index)-1:person.positions?.[second?"second":part]??0;
  const speaker=person.diners?.[index];
  // Older saves copied the whole opening drink round into every later
  // conversation. An already open shared course still has only one speaker.
  const courseSeats=refills?refills.map(i=>Number(i)+1):person.courseSeats && speaker && ["starter","dessert","refill"].includes(part)?[speaker.seat]:person.courseSeats;
  const courseLine=courseSeats && speaker?courseSeats.indexOf(speaker.seat):0;
  const {reaction}=response(person);
  const guest=voices[person.favorite]!;
  const extra=part==="starter" || part==="dessert";
  const id=String(refills?person.plan?.opening?.[index]??c.item:extra || part==="refill"?c.item:drink?person.plan?.opening?.[person.sharedChoices?task.phase_index-1:index]??c.drinkId:
    main?c.menuId:second?person.secondSide:person.side);
  const active=(part==="starter"?person.plan?.starters:part==="dessert"?person.plan?.desserts:
    drink?c.offeredDrinks:main?c.offeredMains:person.sides) as string[];
  const list=part==="starter"?starters:part==="dessert"?desserts:drink?drinks:main?mains:sides;
  const options=list.filter(o=>o.id===id || active.includes(o.id));
  const choices=hello?voices:options.map(o=>o.id==="tasting" && !person.board?.variations[o.id]?"Onion steak":customize(o,person.board).label);
  const ids=hello?choices.map(t=>t.toLowerCase()):options.map(o=>o.id);
  const answer=hello?person.favorite:ids.indexOf(id);
  const item=choices[answer]!;
  const hash=createHash("sha256").update("voice/"+task.id+"/"+part+"/"+index).digest();
  const modifiers:string[]=[];
  let modifier=-1;
  const recipe=recipeItem(id,person.board);
  const choice=visitor(person,drink?"drink":extra?part:"main",c,speaker?.seat);
  const ordered=choice && !hello && (part==="side"?choice.sideSlot:choice.slot)===id &&
    (choice!==person.npcChoice || (part==="side"?choice.sideModifiers:choice.modifiers).length)?choice:undefined;
  let prompt="";
  if(ordered){
    const details=recallOptions(ordered,part==="side",person.board,hash[7]!);
    modifiers.push(...details.values);
    modifier=modifiers.indexOf(details.target);
    if(modifiers.length)prompt="How did they order it?";
  }else if(main){
    if(recipe?.temperatureIds.length){
      prompt="How would they like it cooked?";
      // Same order and course key as the actual heat ticket, including
      // the steak course after a tasting starter.
      const cut=mains.find(m=>m.id===id)!;
      modifiers.push(...servingTemps(id,person.board).map(t=>t.label));
      const finish=portionFor(cut.protein,task.party_id+"/"+id+"/"+(person.plan?.starter?2:1),cut.sear,cut.grillRate,!!c.standardCut,0,undefined,modifiers).doneness;
      modifier=modifiers.indexOf(finish);
    }
  }else if(drink){
    const temperature=drinkTemperature(person,id,speaker?.seat);
    if(temperature && nameDrinkTemperature(id,person.board,temperature.id)){
      prompt="How would they like it served?";
      modifiers.push(...servingTemps(id,person.board).map(t=>t.label));
      modifier=modifiers.indexOf(temperature.label);
    }
  }else if(!hello && recipe && !recipe.original){
    const temps=servingTemps(id,person.board);
    if(temps.length>1){
      prompt="How would they like it served?";
      modifiers.push(...temps.map(o=>o.label));
    }
    if(modifiers.length)modifier=hash[7]!%modifiers.length;
  }
  const detail=modifiers[modifier]??"";
  const extras=part==="side"?ordered?.sideModifierLabels:ordered?.modifierLabels;
  const add=extras?.length===1 && extras[0]===detail && !/^no |on the side$/i.test(detail);
  const sideId=withSide?(second?person.secondSide:person.side):undefined;
  const side=sideId?recipeItem(sideId,person.board):undefined;
  const sideDetails=side && !second && choice && choice.sideSlot===sideId && choice.sideModifiers.length?
    recallOptions(choice,true,person.board,hash[12]!):undefined;
  const accompaniment=side?[side.label,sideDetails?.target].filter(Boolean).join(", "):undefined;
  const spoken=hello?"":orderLine({part,item,detail,...(accompaniment?{accompaniment}:{}),other:choices[(answer+1)%choices.length]!,
    group:(person.diners?.length??1)>1,style:guest,seed:hash,...(add?{singleExtra:detail}:{})});
  const stockVoice=person.speakers?.[index]??"m1";
  const voice=guestVoice(task.party_id,index,person.diners?.length??1,stockVoice);
  const {readMs,pauseMs,phraseGaps,punchlineEndMs}=guestCadence(spoken,voice,task.party_id??person.table,index);
  function present(){
    const artIds=hello?[]:ids.map(id=>recipeItem(id,person.board)?.id??id);
    const seen=!hello && (c.voiceReplay===true || c.deferredOrder===true);
    const laughAtMs=punchlineEndMs && !seen?punchlineEndMs+100:0;
    const menu=hello?[]:orderMenu(person,c,id,modifiers,sideId,sideDetails?.values);
    const conversation={part,choices,ids,artIds,modifiers,menu,...(side?{withSide:true}:{}),prompt,
      ...(!hello && courseSeats?{courseSeats,courseLine,courseLast:courseLine===courseSeats.length-1}:{}),
      ...(hello?{greeting:greetingRound(person)}:{}),
      ...(person.rapport!==undefined?{rapport:person.rapport}:{}),
      ...(drink && c.verifyIds===true && (!person.plan?.opening || barRecipe(recipe?.id??"")?.alcoholic)?{verifyIds:true}:{}),
      tone:person.tone===undefined?"":voices[person.tone]!,reaction,table:person.table,
      ...(speaker?{speaker,diners:person.diners}:{}),voice,...(voice==="local"?{stockVoice}:{}),pauseMs,phraseGaps:seen?[]:phraseGaps,
      line:seen?"":spoken,readMs,laughAtMs,laughWindowMs:1200,seen};
    const sideRows=menu.filter(row=>row.category==="sides");
    const sideIndex=sideRows.findIndex(row=>row.id===sideId);
    const sideAnswer=side?[sideIndex,sideRows[sideIndex]!.modifiers.indexOf(sideDetails?.target??"As served")]:[];
    return {conversation,answer,modifier,sideAnswer};
  }
  return {readMs,present};
}

export type Conversation=ReturnType<typeof talk>["conversation"];

// Only the original line has an attention window. Time spent hearing a
// repeat or entering a saved note at the terminal cannot extend it.
export function eyeContactBonus(line:Conversation|undefined,reported:unknown,elapsed:number){
  if(!line?.line || line.seen || line.part==="tone" || line.readMs<=0 ||
      typeof reported!=="number" || !Number.isSafeInteger(reported) || reported<=0)return 0;
  return Math.round(10*Math.min(reported,Math.max(0,elapsed),line.readMs)/line.readMs);
}

export function timedLaugh(line:Conversation,at:unknown,elapsed:number){
  return typeof at==="number" && Number.isSafeInteger(at) && line.laughAtMs>0 &&
    at>=line.laughAtMs && at<line.laughAtMs+line.laughWindowMs && at<=elapsed+250;
}

export function judgeConversation(line:Conversation,target:number,modifier:number,inputs:unknown,elapsed:number,limit:number,sideAnswer:number[]=[]){
  if(line.greeting)return judgeGreeting(line.greeting,inputs);
  if(!Array.isArray(inputs) || !Number.isSafeInteger(inputs[1]) || !Number.isSafeInteger(inputs[2]) || inputs[2]<-1)
    throw new ApiError(400,"Choose a response and any requested detail.");
  const [choice,detail,at]=inputs;
  const menu=typeof choice==="string";
  const item=menu && line.menu.find(row=>row.id===choice);
  if(menu?!item:!Number.isSafeInteger(choice) || choice<0 || choice>=line.choices.length)
    throw new ApiError(400,"Choose an item on this table’s menu.");
  const modifiers=item?item.modifiers:line.modifiers;
  if(detail<(modifiers.length?0:-1) || detail>=modifiers.length)
    throw new ApiError(400,"Choose a response and any requested detail.");
  if(inputs.length!==(line.withSide?5:3))throw new ApiError(400,"Choose the entrée and its side.");
  let rightSide=true,rightSideDetail=true;
  if(line.withSide){
    const rows=line.menu.filter(row=>row.category==="sides");
    const index=typeof inputs[3]==="string"?rows.findIndex(row=>row.id===inputs[3]):inputs[3];
    const option=rows[index];
    if(!Number.isInteger(index) || !option || !Number.isInteger(inputs[4]) ||
      inputs[4]<(option.modifiers.length?0:-1) || inputs[4]>=option.modifiers.length)
      throw new ApiError(400,"Choose a side and its requested detail.");
    rightSide=index===sideAnswer[0];
    rightSideDetail=inputs[4]===sideAnswer[1];
  }
  if(line.part==="tone"){
    const match=choice===target?1:(choice+2)%4===target?-1:0;
    return {success:match>=0,modifier:match===1?8:match===0?0:-24,softened:false,
      outcome:match===1?"They light up.":match===0?"They nod politely.":"They look away."};
  }
  // A missed cue is optional. A fabricated, early or late tap earns nothing.
  const laugh=timedLaugh(line,at,elapsed);
  const late=limit>0 && elapsed>limit;
  const rightItem=item?item.id===line.ids[target]:choice===target;
  const rightDetail=item?(modifiers[detail]??"As served")===(line.modifiers[modifier]??"As served"):detail===modifier;
  const penalty=late?40:!rightItem?38:!rightDetail || !rightSide || !rightSideDetail?25:0;
  return {success:penalty===0,modifier:(penalty?-penalty:5)+(laugh?5:0),softened:false,
    outcome:(late?"Order took too long":penalty?"Guest corrected the order":"Order taken")+(laugh?" · Shared a laugh":"")};
}

export function chooseTone(context:Context,tone:number,rapport?:number){
  const person=context.guestVoice as Preferences;
  if(person.tone!==undefined || !voices[tone])throw new ApiError(409,"This table already greeted you.");
  person.tone=tone;
  if(rapport!==undefined)person.rapport=rapport;
  context.toneEffect=response(person).match*3;
}

export function saveTone(db:Database,partyId:string,context:Context){
  const person=context.guestVoice as Preferences;
  // Seat order and the current position belong to this ticket alone.
  // Keep the live greeting intact while saving the party's preferences.
  const {courseSeats,lineOffset,...preferences}=person;
  const result=db.prepare(`UPDATE party_orders SET guest_voice=? WHERE party_id=?
    AND json_extract(guest_voice,'$.tone') IS NULL`).run(JSON.stringify(preferences),partyId);
  if(!result.changes)throw new ApiError(409,"This table has already been greeted.");
  if(person.rapport===undefined)return;
  // Guests react while reading their menus, even if someone else returns
  // to take orders. Commit once, alongside the first greeting.
  const delta=Math.sign(person.rapport-50)*Math.round(Math.abs(person.rapport-50)/6);
  const change=db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
    SELECT ?,service_shift_id,id,'service',MAX(-satisfaction,MIN(100-satisfaction,?)),?,? FROM parties
    WHERE id=? RETURNING delta`).get("greeting:"+partyId,delta,response(person).reaction,Date.now(),partyId);
  const applied=Number(change?.delta??0);
  if(applied)db.prepare("UPDATE parties SET satisfaction=satisfaction+? WHERE id=?").run(applied,partyId);
  return applied;
}

export function applyPreferences(c:Context,activity:string,serialized:unknown,party?:string|null,physical=false){
  if(!serialized || c.guestChallenge || c.practice)return;
  const person:Preferences=JSON.parse(String(serialized));
  delete person.courseSeats;
  delete person.lineOffset;
  if(person.board)c.board=person.board;
  if(c.reorderStage){
    if(!physical || c.requestSeat || c.recook)return;
    // An additional main belongs to one diner. Never substitute an original
    // table tray, repeat its modifiers or treat a manager's refire as a sale.
    delete person.trays;
    delete person.npcChoice;
    delete person.npcDrinks;
    delete person.playerChoice;
    delete person.playerChoices;
    delete person.sharedChoices;
    if(person.positions)person.positions.side=person.positions.main;
  }
  const takingDinner=activity==="server-seat-order" && (!c.part || c.part==="main");
  if(person.trays && person.positions && (takingDinner || c.dinnerTray)){
    const n=Number(c.dinnerTray??1);
    const tray=person.trays[n-1]!;
    if(physical && takingDinner){
      person.courseSeats=person.trays.flatMap(t=>t.places.map(p=>person.diners![p.index]!.seat));
    }
    const first=tray.places[0]!,second=tray.places[1]??first;
    c.dinnerTray=n;
    c.dinnerTrays=person.trays.length;
    c.menuId=tray.menuId;
    if(!c.recook)c.quantity=tray.places.length;
    person.positions.main=person.positions.side=first.index;
    person.positions.second=second.index;
    person.side=first.side;
    person.secondSide=second.side;
    person.bulk=true;
    delete person.trays;
  }
  if(person.plan?.pace && (activity==="server-two-bite-check" || activity==="server-dessert-check-read"))
    c.mainEatingMs=person.plan.pace.mainMs;
  const isDrink=activity==="server-contextual-greeting" || activity==="server-beverage-discovery" || c.part==="refill" || c.drinkOnly;
  const course=isDrink?"drink":c.part==="starter" || c.tomato?"starter":c.part==="dessert"?"dessert":"main";
  const choice=visitor(person,course,c);
  const talking=activity==="server-seat-order" || activity==="server-contextual-greeting";
  const inService=!talking && ["cook-knife-prep","cook-heat-control","chef-plate-inspection","server-beverage-discovery","server-delivery-seat-match"].includes(activity);
  if(inService){
    const meal=recipeItem(c.extra??(c.tomato?"tomato":c.menuId),person.board);
    const drink=recipeItem(c.drinkId,person.board);
    if(!choice && course==="main" && party && meal?.temperatureIds.length){
      const cut=mains.find(m=>m.id===c.menuId)!;
      const temperatures=servingTemps(cut.id,person.board);
      const ordered=portionFor(meal.protein==="chicken"?"chicken":cut.protein,party+"/"+cut.id+"/"+(c.course??1),
        cut.sear,cut.grillRate,!!c.standardCut,0,undefined,temperatures.map(t=>t.label));
      c.orderedTemperature=temperatures.find(t=>t.label===ordered.doneness)?.id;
    }
    if(!isDrink && meal && !meal.original)c.mealLabel=meal.label;
    if(activity==="cook-heat-control" && meal){
      c.artId=meal.id;
      c.family=meal.family;
    }
    if((isDrink || c.includeDrink) && drink && !drink.original)c.drinkLabel=drink.label;
    if(!choice && isDrink && drink && drink.temperatureIds.length>1){
      const slot=String(c.drinkId);
      const temperature=drinkTemperature(person,slot,drinkSeat(c))!;
      c.servingRequest={temperature:temperature.label,modifiers:[],sideModifiers:[]} satisfies ServingRequest;
      c.servingDetails={course:"drink",slot,id:drink.id,temperature:temperature.id,modifiers:[],sideSlot:"",side:"",sideModifiers:[]} satisfies ServingDetails;
    }
  }
  if(choice){
    const position=(person.sharedChoices?.find(l=>l===choice)?.seat??1)-1;
    const npc=choice===person.npcChoice || "npcDrink" in choice;
    if(person.positions && !npc)person.positions[c.part==="refill"?"refill":course]=position;
    if(course==="main" && !npc){
      if(person.positions)person.positions.side=position;
      person.side=choice.sideSlot;
      person.bulk=false;
    }
    // Conversation answers stay inside the private guest voice. Once the
    // order reaches the kitchen, the crew needs its exact preparation.
    if(inService){
      c.servingRequest={temperature:choice.temperatureLabel,modifiers:choice.modifierLabels,sideModifiers:choice.sideModifierLabels} satisfies ServingRequest;
      // The staff and the physical pass use the ordered recipe's artwork.
      // Keep the guest's quote private and expose IDs only after order recall.
      const {slot,id,temperature,modifiers,sideSlot,side,sideModifiers}=choice;
      c.servingDetails={course,slot,id,temperature,modifiers,sideSlot,side,sideModifiers} satisfies ServingDetails;
      if(person.varietyHappiness && npc && activity==="server-delivery-seat-match")
        c.varietyHappiness=person.varietyHappiness;
      if(course==="main" && modifiers?.some(id=>id==="no-tomato" || id==="side-sliced-tomato"))c.omitTomato=true;
      if(choice.modifierCents!==undefined && (modifiers.length || sideModifiers.length)){
        c.modifierCents=choice.modifierCents;
        c.modifierCost=[...modifiers,...sideModifiers].reduce((cost,id)=>cost+(topping(id)?.ingredientCents??0),0);
      }
    }
  }
  if(c.refillSeat!==undefined && person.positions && person.diners){
    // A specific diner requested this round. The opening drink's speaker
    // and the pre-rolled dinner refill may have been different people.
    const index=person.diners.findIndex(d=>d.seat===Number(c.refillSeat)+1);
    if(index>=0)person.positions.refill=index;
  }
  const sideName=(id?:string)=>sides.map(s=>customize(s,person.board)).find(s=>s.id===id)?.label;
  if(!c.tomato && !c.extra){
    const replacing=c.replacing as number[]|undefined;
    const serving=Number(c.plate??1);
    c.orderSide=sideName((replacing?.[serving-1]??serving)===2?person.secondSide:person.side);
    if(c.quantity===2 && !takingDinner && (inService || c.dinnerTray))c.secondSide=sideName(person.secondSide);
  }
  if(talking){
    c.guestVoice=person;
    c.conversation=true;
    if(physical && takingDinner && person.side)c.withSide=true;
    if(physical && person.diners && person.positions && !person.courseSeats){
      const pos=person.positions;
      if(activity==="server-contextual-greeting"){
        person.courseSeats=(person.sharedChoices??person.diners).map(d=>d.seat);
        c.drinkLines=person.courseSeats.length;
      }else{
        // A shared appetizer, dessert, or requested refill is a single sale.
        const at=c.part==="refill"?pos.refill:c.part==="dessert"?pos.dessert:c.part==="starter"?pos.starter:pos.main;
        person.courseSeats=[person.diners[at]!.seat];
        if(takingDinner && c.quantity===2)person.courseSeats.push(person.diners[pos.second]!.seat);
      }
    }
  }
  if(person.diners && person.positions && (person.diners.length>1 || choice || c.drinkOnly)){
    if(activity==="server-seat-order" && !["starter","dessert","refill"].includes(String(c.part)) && c.quantity===2)
      c.pairedSides=true;
    if(activity==="server-beverage-discovery" && person.plan)c.deliverGlass=true;
    if(activity==="server-delivery-seat-match"){
      const pos=person.positions;
      const guest=(i:number)=>person.diners![i]!.seat;
      const main=!c.drinkOnly && !c.tomato && !c.extra;
      const first=c.drinkOnly?c.part==="refill" || c.refillSeat!==undefined?pos.refill:pos.drink:
        c.tomato || c.part==="starter"?pos.starter:c.part==="dessert"?pos.dessert:pos.main;
      const original=(c.replacing as number[]|undefined)??(c.quantity===2?[1,2]:[1]);
      // The second guest chooses their own side. Replacing just plate 2
      // must preserve its original side and diner.
      const targets=original.map(n=>guest(n===2?(main?pos.second:(first+1)%person.diners!.length):first));
      const labels=original.map(n=>main?sideName(n===2?person.secondSide:person.side)??"":"");
      if(main)c.orderSide=labels[0];
      if(c.includeDrink)targets.push(guest(pos.drink));
      c.seatPlan={seats:person.diners,targets,sides:labels} satisfies SeatPlan;
    }
  }
  if(activity.startsWith("server-"))c.toneEffect=response(person).match*3;
}
