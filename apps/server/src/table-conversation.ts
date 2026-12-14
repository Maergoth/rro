import {createHash} from "node:crypto";
import {guestCadence,guestVoice} from "./guest-cadence.js";
import {orderLine} from "./guest-order.js";
import {ApiError,type Database} from "./types.js";
import type {planVisit} from "./meal-sequence.js";
import {mains,drinks,sides,starters,desserts} from "./menu.js";
import {tableParty,type Seating,type SeatPlan} from "./seat-service.js";
import {customize,dressings,menuPrice,recipeItem,topping,toppingsFor,servingTemps,type Board} from "./menu-board.js";
import {portionFor} from "./portions.js";
import type {VisitChoice,VisitCourse} from "./visit-menu.js";

const voices=[
  {tone:"Warm",hints:["They save you a seat at the end of the booth.","They ask your name and introduce the family."]},
  {tone:"Playful",hints:["They fold the napkin into a hat.","They start with a terrible pun and wait for your reaction."]},
  {tone:"Direct",hints:["They check the time and close the menu.","They have a train to catch."]},
  {tone:"Formal",hints:["They ask how the chef recommends serving tonight’s special.","They introduce their guests by title."]},
];
type DinnerTray={menuId:string, places:{index:number,side:string}[]};
type Preferences=Partial<Seating>&{trays?:DinnerTray[],board?:Board,favorite:number,hint:number,pace:number,side:string,sides:string[],table:string,bulk:boolean,tone?:number,plan?:ReturnType<typeof planVisit>,
  playerChoice?:VisitChoice,playerChoices?:Partial<Record<VisitCourse,VisitChoice>>,npcChoice?:OrderDetails,varietyHappiness?:number};
type Context=Record<string,unknown>;
type Task={id:string,activity_id:string,party_id?:string|null,phase_index:number};
export type ServingRequest={temperature:string,modifiers:string[],sideModifiers:string[]};
export type ServingDetails=Pick<VisitChoice,"course"|"slot"|"id"|"temperature"|"modifiers"|"sideSlot"|"side"|"sideModifiers">;
type OrderDetails=ServingDetails & Pick<VisitChoice,"temperatureLabel"|"modifierLabels"|"sideModifierLabels"|"modifierCents">;

// Derive this once per table and recipe, independently of the ticket id.
// A refill, a bar handoff or a replacement must agree with the order.
function drinkTemperature(person:Preferences,slot:string){
  const item=recipeItem(slot,person.board);
  const temps=servingTemps(slot,person.board);
  const usual=temps.find(t=>t.id===item?.defaultTemperatureId);
  if(temps.length<2)return usual;
  const roll=createHash("sha256").update("drink/"+person.pace+"/"+slot).digest()[0]!;
  // Brewed tea is equally likely hot or cold. Most coffee is served hot.
  return roll<(item?.askTemperature?128:48)?temps.find(t=>t!==usual):usual;
}

function nameDrinkTemperature(slot:string,board:Board|undefined,temperature:string){
  const item=recipeItem(slot,board);
  return item?.askTemperature || temperature!==item?.defaultTemperatureId;
}

function visitor(person:Preferences,course:VisitCourse,c:Context){
  // Companion trays belong to the other diners, even when everyone
  // ordered the same dish. They never inherit the player's preferences.
  if(Number(c.dinnerTray)>1)return;
  if(person.npcChoice?.course===course && c.part!=="refill")return person.npcChoice;
  return person.playerChoice?.course===course?person.playerChoice:person.playerChoices?.[course];
}

// A burger comes with one slice. A separate slice still needs prep. The
// private order supplies the initial quantity and the kitchen ticket a refire.
export function tomatoSlices(c:Context){
  if(c.tomato || c.extra || (c.part && c.part!=="main") || Number(c.dinnerTray)>1)return 1;
  const choice=c.guestVoice?visitor(c.guestVoice as Preferences,"main",c):undefined;
  const ids=choice?.slot===c.menuId?choice?.modifiers:(c.servingDetails as ServingDetails|undefined)?.modifiers;
  return ids?.includes("extra-sliced-tomato")?2:ids?.includes("side-sliced-tomato")?1:
    ids?.includes("no-tomato") || c.omitTomato?0:1;
}

// Freeze one small-table customization after the optional courses have
// taken their share of the budget. More variety means more specific orders.
export function planTopping(person:Preferences,party:string,main:string,drink:string,quantity:number,remaining:number,
  variety={customOrderChance:25,varietyHappiness:0}){
  const plan=person.plan;
  const seed=createHash("sha256").update("topping/"+party).digest();
  if(!plan || (person.diners?.length??1)>4 || seed[0]!*100>=256*variety.customOrderChance)return;
  if(person.trays){
    const first=person.trays[0]!;
    quantity=first.places.length;
    person.side=first.places[0]!.side;
  }
  for(const slot of [plan.pair?"":plan.starter,plan.refill,plan.dessert,plan.after])
    if(slot)remaining-=menuPrice(slot,person.board);
  const slots:[VisitCourse,string][]=[["drink",drink],["starter",plan.starter],["dessert",plan.dessert]];
  if(quantity===1)slots.push(["main",main],["side",person.side]);
  const options=slots.flatMap(([part,key])=>key?toppingsFor(key,person.board)
    .filter(t=>t.priceCents<=remaining).map(t=>({part,t})):[]);
  if(!options.length)return;
  const selected=options[seed.readUInt16LE(1)%options.length]!;
  person.varietyHappiness=variety.varietyHappiness;
  const {part,t}=selected,side=part==="side",course=side?"main":part;
  const slot=course==="main"?main:course==="drink"?drink:plan[course];
  const dish=recipeItem(slot,person.board)!;
  const temps=servingTemps(slot,person.board);
  const cut=mains.find(m=>m.id===slot);
  const temp=course==="drink"?drinkTemperature(person,slot):cut && temps.length?temps.find(o=>o.label===portionFor(cut.protein,party+"/"+slot+"/"+(plan.starter?2:1),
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
export function dinnerTrays(party:string,size:number,mains:string[],stock:Map<string,number>,sides:string[],individual=false){
  const seed=createHash("sha256").update("dinner/"+party).digest();
  const seats=Array.from({length:size},(_,i)=>i);
  for(let i=size-1;i>0;i--){
    const j=seed[i]!%(i+1);
    [seats[i],seats[j]]=[seats[j]!,seats[i]!];
  }
  const trays:DinnerTray[]=[];
  if(individual){
    // Reserve a real portion for each guest from today's affordable mains.
    // The first diner keeps the budget-weighted order. Pair matching plates
    // for the line, retaining each speaker, seat and side.
    const left=new Map(stock);
    for(const [i,index] of seats.entries()){
      const options=mains.filter(id=>(left.get(id)??0)>0);
      if(!options.length)return null;
      const menuId=options[i===0?0:seed[i]!%options.length]!;
      left.set(menuId,left.get(menuId)!-1);
      const place={index,side:sides[seed[index+16]!%sides.length]!};
      const pair=trays.find(t=>t.menuId===menuId && t.places.length<2);
      if(pair)pair.places.push(place);
      else trays.push({menuId,places:[place]});
    }
    return trays;
  }
  for(const menuId of mains){
    let count=Math.min(seats.length,stock.get(menuId)??0);
    while(count>0){
      const places=seats.splice(0,Math.min(count,2)).map(index=>({index,side:sides[seed[index+16]!%sides.length]!}));
      trays.push({menuId,places});
      count-=places.length;
    }
  }
  return seats.length?null:trays;
}

function response(person:Preferences,tone=person.tone){
  const match=tone===undefined?0:tone===person.favorite?1:(tone+2)%4===person.favorite?-1:0;
  return {match,reaction:tone===undefined?"":match>0?"They light up.":match<0?"They look away.":"They nod politely."};
}

export function talk(task:Task,c:Context){
  const person=c.guestVoice as Preferences;
  const part=(c.part==="starter" || c.part==="dessert" || c.part==="refill")?c.part:task.activity_id==="server-contextual-greeting"?(task.phase_index?"drink":"tone"):(task.phase_index?"side":"main");
  const drink=part==="drink" || part==="refill",main=part==="main",hello=part==="tone";
  const second=part==="side" && task.phase_index===2;
  const index=person.positions?.[second?"second":part]??0;
  const speaker=person.diners?.[index];
  const {reaction}=response(person);
  const guest=voices[person.favorite]!;
  const extra=part==="starter" || part==="dessert";
  const id=String(extra || part==="refill"?c.item:drink?c.drinkId:main?c.menuId:second?person.secondSide:person.side);
  const active=(part==="starter"?person.plan?.starters:part==="dessert"?person.plan?.desserts:
    drink?c.offeredDrinks:main?c.offeredMains:person.sides) as string[];
  const list=part==="starter"?starters:part==="dessert"?desserts:drink?drinks:main?mains:sides;
  const options=list.filter(o=>o.id===id || active.includes(o.id));
  const choices=hello?voices.map(v=>v.tone):options.map(o=>o.id==="tasting" && !person.board?.variations[o.id]?"Onion steak":customize(o,person.board).label);
  const ids=hello?choices.map(t=>t.toLowerCase()):options.map(o=>o.id);
  const artIds=hello?[]:ids.map(id=>recipeItem(id,person.board)?.id??id);
  const answer=hello?person.favorite:ids.indexOf(id);
  const item=choices[answer]!;
  const hash=createHash("sha256").update("voice/"+task.id+"/"+part+"/"+index).digest();
  const modifiers:string[]=[];
  let modifier=-1;
  const recipe=recipeItem(id,person.board);
  const choice=visitor(person,drink?"drink":extra?part:"main",c);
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
    const temperature=drinkTemperature(person,id);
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
  const spoken=hello?"":orderLine({part,item,detail,other:choices[(answer+1)%choices.length]!,
    group:(person.diners?.length??1)>1,style:guest.tone,seed:hash,...(add?{singleExtra:detail}:{})});
  const stockVoice=person.speakers?.[index]??"m1";
  const voice=guestVoice(task.party_id,index,person.diners?.length??1,stockVoice);
  const {readMs,pauseMs,phraseGaps,punchlineEndMs}=guestCadence(spoken,voice,task.party_id??person.table,index);
  const seen=!hello && c.voiceReplay===true;
  const laughAtMs=punchlineEndMs && !seen?punchlineEndMs+100:0;
  const conversation={part,choices,ids,artIds,modifiers,prompt,clue:hello?guest.hints[person.hint]!:"",
    tone:person.tone===undefined?"":voices[person.tone]!.tone,reaction,table:person.table,
    ...(speaker?{speaker,diners:person.diners}:{}),voice,...(voice==="local"?{stockVoice}:{}),pauseMs,phraseGaps:seen?[]:phraseGaps,
    line:seen?"":spoken,readMs,laughAtMs,laughWindowMs:1200,seen};
  return {conversation,answer,modifier};
}

export type Conversation=ReturnType<typeof talk>["conversation"];

export function judgeConversation(line:Conversation,target:number,modifier:number,inputs:unknown,elapsed:number,limit:number){
  if(!Array.isArray(inputs) || inputs.length!==3 || !inputs.every(Number.isSafeInteger)
    || inputs[0]<0 || inputs[0]>=line.choices.length || inputs[1]<(line.modifiers.length?0:-1)
    || inputs[1]>=line.modifiers.length || inputs[2]<-1)
    throw new ApiError(400,"Choose a response and any requested detail.");
  const [choice,detail,at]=inputs;
  if(line.part==="tone"){
    const match=choice===target?1:(choice+2)%4===target?-1:0;
    return {success:match>=0,modifier:match===1?8:match===0?0:-24,softened:false,
      outcome:match===1?"They light up.":match===0?"They nod politely.":"They look away."};
  }
  // A missed cue is optional. A fabricated, early or late tap earns nothing.
  const laugh=line.laughAtMs>0 && at>=line.laughAtMs && at<line.laughAtMs+line.laughWindowMs && at<=elapsed+250;
  const late=limit>0 && elapsed>limit;
  const penalty=late?40:choice!==target?38:detail!==modifier?25:0;
  return {success:penalty===0,modifier:(penalty?-penalty:5)+(laugh?5:0),softened:false,
    outcome:(late?"Order took too long":penalty?"Guest corrected the order":"Order taken")+(laugh?" · Shared a laugh":"")};
}

export function chooseTone(context:Context,tone:number){
  const person=context.guestVoice as Preferences;
  if(person.tone!==undefined || !voices[tone])throw new ApiError(409,"This table already greeted you.");
  person.tone=tone;
  context.toneEffect=response(person).match*3;
}

export function saveTone(db:Database,partyId:string,context:Context){
  const person=context.guestVoice as Preferences;
  const result=db.prepare(`UPDATE party_orders SET guest_voice=? WHERE party_id=?
    AND json_extract(guest_voice,'$.tone') IS NULL`).run(JSON.stringify(person),partyId);
  if(!result.changes)throw new ApiError(409,"This table has already been greeted.");
}

export function applyPreferences(c:Context,activity:string,serialized:unknown,party?:string|null){
  if(!serialized || c.guestChallenge || c.practice)return;
  const person:Preferences=JSON.parse(String(serialized));
  if(person.board)c.board=person.board;
  if(c.reorderStage)return;
  const takingDinner=activity==="server-seat-order" && (!c.part || c.part==="main");
  if(person.trays && person.positions && (takingDinner || c.dinnerTray)){
    const n=Number(c.dinnerTray??1);
    const tray=person.trays[n-1]!;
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
      const temperature=drinkTemperature(person,slot)!;
      c.servingRequest={temperature:temperature.label,modifiers:[],sideModifiers:[]} satisfies ServingRequest;
      c.servingDetails={course:"drink",slot,id:drink.id,temperature:temperature.id,modifiers:[],sideSlot:"",side:"",sideModifiers:[]} satisfies ServingDetails;
    }
  }
  if(choice){
    if(person.positions && choice!==person.npcChoice)person.positions[c.part==="refill"?"refill":course]=0;
    if(course==="main" && choice!==person.npcChoice){
      if(person.positions)person.positions.side=0;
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
      if(person.varietyHappiness && choice===person.npcChoice && activity==="server-delivery-seat-match")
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
    c.orderSide=sideName(replacing?.[0]===2?person.secondSide:person.side);
    if(c.dinnerTray && c.quantity===2 && !takingDinner)c.secondSide=sideName(person.secondSide);
  }
  if(talking){
    c.guestVoice=person;
    c.conversation=true;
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
