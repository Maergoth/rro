import {portionFor} from "./portions.js";
import type {checkbackNeeds} from "./checkback.js";
import {cleaningBonus} from "./equipment-ranks.js";
import {cuts,recipeProtein} from "./protein-cuts.js";
import {customize,recipeItem,servingTemps,topping,type Board} from "./menu-board.js";
import { createHash, randomInt } from "node:crypto";
import { isRivalryMetadata, RIVALRY_INTENSITIES } from "./rivalry.js";
import { ApiError } from "./types.js";
import {loadTray,judgeTray,type TrayGroup} from "./tray.js";
import type {DrinkLoad} from "./drink-service.js";
import {PREBUS,readSeating,type Seating,type Turnover} from "./host-service.js";
import {judgeSeats,type SeatPlan} from "./seat-service.js";
import {courseItem} from "./meal-sequence.js";
import {talk,judgeConversation,greetingSequence,type Conversation,type ServingRequest,type ServingDetails} from "./table-conversation.js";
import {cookPlan,grillFit,sideOrder,type PanFinish} from "./grill-cooking.js";
import { mains, drinks, sides, ingredients, courseDish, drinkById } from "./menu.js";

const games = {
  server: ["order", "tray", "pour"],
  bartender: ["pour","tray"],
  dishwasher: ["scrub", "rack", "trash", "spill", "maintenance"],
  cook: ["prep", "sear"],
  chef: ["inspect", "prep"],
  "host-busser": ["reset", "seat", "restock"],
  manager: ["dispatch", "staff"],
} as const;
type Role = keyof typeof games;
type Kind = typeof games[Role][number];
const alternate: Record<Role, string[]> = {
  server: ["course-conductor", "tray-route", "delivery-seat-match", "attention-circuit"],
  bartender: ["pickup","service"],
  dishwasher: ["intake-triage", "rack-geometry", "pit-priority", "clean-distribution"],
  cook: ["heat-control", "doneness-read", "pickup-sync"],
  chef: ["line-check", "ticket-rail", "call-acknowledgment", "pickup-orchestration", "refire-recovery", "yield-order-guide", "kitchen-coaching"],
  "host-busser": ["reservation-graph", "wait-forecast", "arrival-dialogue", "seating-graph", "escort-handoff", "table-combine", "room-scan"],
  manager: ["lineup-deployment", "operations-board", "labor-breaks", "guest-recovery", "coaching-intervention"],
};
const titles: Record<Role, string> = {
  server: "Server", dishwasher: "Dishwasher", cook: "Cook", chef: "Chef",
  bartender: "Bartender",
  "host-busser": "Host", manager: "Manager",
};

type Ticket = { id: string; party_id?:string|null; activity_id: string; owner_role_id: Role; phase_index: number };
export function challengeKind(task: Pick<Ticket, "owner_role_id" | "activity_id">): Kind {
  const role = task.owner_role_id;
  const activity = task.activity_id.slice(role.length + 1);
  if(role==="host-busser" && activity==="restroom-entry-standard")return "restock";
  if(role==="host-busser" && activity==="closing-room")return "scrub";
  if (role === "dishwasher") {
    if (activity === "scrape-waste") return "trash";
    if (activity === "breakage-containment") return "spill";
    if (activity === "preventative-maintenance") return "maintenance";
  }
  if (role === "server" && (activity === "beverage-discovery" || activity === "pour-setup")) return "pour";
  return games[role][alternate[role].includes(activity) ? 1 : 0];
}

export function isCleaning(kind: Kind) {
  return kind === "scrub" || kind === "spill";
}

// Recipe stages replace the three generic phases only on recipe tickets.
// A pre-update save can already be on a later step. Finish that step once.
function finishingTouch(context:Record<string,unknown>){
  const dish=recipeItem(context.menuId,context.board as Board);
  if(dish?.family==="Burger")return context.omitTomato?"":"Tomato";
  const modifiers=(context.servingDetails as ServingDetails|undefined)?.modifiers;
  if(modifiers?.length)return modifiers.length>1?"Toppings":topping(modifiers[0]!)?.label??"Topping";
  if(!dish?.original)return "";
  return dish.id==="special"?"Herb butter":"Caramelized onion";
}

export function phaseCount(task:Ticket,context:Record<string,unknown>){
  const kind=challengeKind(task);
  if(task.activity_id==="dishwasher-clean-distribution" && Array.isArray(context.cleanLoad))return 1;
  if(kind==="tray" && context.seatPlan)return context.drinkOnly && !context.drinkTray?1:2;
  if(context.conversation && task.activity_id==="server-contextual-greeting" && context.drinkLines)return 1+Number(context.drinkLines);
  if(context.conversation && context.part==="refill" && Array.isArray(context.refillSeats))return context.refillSeats.length;
  if(context.conversation && context.withSide)return context.pairedSides?2:1;
  if(context.conversation)return context.pairedSides?3:["starter","dessert","refill"].includes(String(context.part))?1:2;
  if(kind==="inspect" && (context.extra || context.tomato))return Math.max(1,task.phase_index+1);
  if(kind==="inspect" && context.menuId && !finishingTouch(context))return Math.max(2,task.phase_index+1);
  if(context.surface || kind==="restock")return Math.max(1,task.phase_index+1);
  if(kind==="seat" && context.seating)return Math.max(1,task.phase_index+1);
  if(kind==="reset" && turnoverTicket(task,context))return 1;
  if(context.cleanup==="dishes"){
    if(kind==="rack")return Math.max(task.phase_index+1,(context.separateStorage===true?0:1)+Number(context.rackPieces??2));
    if(kind==="scrub")return Math.max(task.phase_index+1,Number(context.dishPieces??3));
  }
  const meal=courseDish(context.menuId,context.course,context.tomato);
  if(!meal)return 3;
  let count=3;
  if(kind==="pour")count=customize(drinkById(context.drinkId),context.board as Board|undefined).mix.length;
  if(kind==="prep" || kind==="sear" || kind==="inspect" || kind==="tray")count=meal.phaseCounts[kind];
  if(kind==="order" && !context.practice){
    if(task.activity_id==="server-contextual-greeting")count=1;
    else if(task.activity_id==="server-seat-order")count=meal.phaseCounts.order;
    else if(serviceStage(task,context))count=1;
  }
  return Math.max(count,task.phase_index+1);
}

export interface Challenge {
  kind: Kind;
  seed: number;
  variant: number;
  target: number;
  sequence: number[];
  tolerance: number;
  timeLimitMs: number;
  assist: string;
  ingredients?: number[];
  mix?: {parts:typeof drinks[number]["mix"],slots:number[]};
  brew?: {method:"tea"|"coffee",temperatureC:number,steepMs?:number,pressure?:number};
  parts?: Array<{kind:"main"|"side"|"garnish"|"plate"|"drink"|"tray",label:string,plate:number}>;
  balance?:ReturnType<typeof loadTray>["balance"];
  conversation?:Conversation;
  surface?:string;
  surfaceName?:string;
  floorTool?:"broom"|"vacuum"|"mop";
  scrubRadius?: number;
  stains?: {hp:number[],power:number,scour:number,machine?:number,pan?:boolean};
  washLoad?:number[];
  panRack?:number;
  senseRank?: number;
  senseRoll?: number;
  flipRequired?:boolean;
  crosshatch?:boolean;
  grillMarks?:string;
  flipCount?:number;
  firstFlipHeat?:number;
  targetTempF?:number;
  startTempF?:number;
  tempRiseF?:number;
  checkReadyAt?:number;
  recipe?: NonNullable<ReturnType<typeof ticketRecipe>>;
  service?: ReturnType<typeof serviceBoard>["service"];
  seating?: Seating;
  turnover?: Turnover;
}

// Only new dining-room tickets carry the table's actual remaining load.
// Leave old saves, practice, and unrelated Host activities on their boards.
function turnoverTicket(task:Ticket,context:Record<string,unknown>){
  return (task.activity_id==="host-busser-reset-sequence" || task.activity_id===PREBUS && context.prebus) && task.phase_index===0 &&
    !!context.turnover && !context.practice && !context.guestChallenge;
}

// One stroke per occupied place can clear all its crumbs. A spotless table
// only needs a fresh runner. A late delivery leaves one stack for the tub.
function turnoverBoard(context:Record<string,unknown>) {
  const {table,guests,covers,spotless=false,piles,prebus}=context.turnover as Turnover;
  const turnover={table,guests,covers:spotless?0:covers,spotless,...(piles?{piles}:{}),...(prebus?{prebus}:{})};
  const sequence:number[]=[];
  const top=Math.ceil(guests/2);
  const place=(seat:number)=>{
    const row=seat<top?top:guests-top;
    const x=358+((seat%top)-(row-1)/2)*Math.min(282,Math.floor(624/row));
    const y=guests===1?228:seat<top?135:321;
    return {x:Math.round(x),y};
  };
  for(const i of piles??[]){
    const {x,y}=place(i);
    sequence.push(y*BOARD_STRIDE+x);
  }
  if(turnover.covers>0)sequence.push(180*BOARD_STRIDE+832);
  if(prebus)return {turnover,sequence};
  if(spotless){
    for(let x=108;x<=608;x+=50)sequence.push(228*BOARD_STRIDE+x);
  }else{
    for(let seat=0;seat<guests;seat++){
      const {x,y}=place(seat);
      for(const dx of guests>6?[-22,0,22]:[-72,-36,0,36,72])
        sequence.push((y+(dx%72===0?0:seat%2===0?-12:12))*BOARD_STRIDE+Math.round(x+dx));
    }
  }
  return {turnover,sequence};
}

function judgeTurnover(challenge:Challenge,inputs:unknown) {
  const {table,covers,spotless,piles,prebus}=challenge.turnover!;
  const {sequence,tolerance}=challenge;
  if(!Array.isArray(inputs) || !inputs.length || inputs.length>sequence.length ||
    [...inputs].some(p=>!Number.isInteger(p) || p<0 || p>=460*BOARD_STRIDE || p%BOARD_STRIDE>=960))
    throw new ApiError(400,"Finish preparing the table.");
  const sets=piles?.length??0;
  const start=covers>0?sets+1:0;
  const x=(p:number)=>p%BOARD_STRIDE,y=(p:number)=>Math.floor(p/BOARD_STRIDE);
  if(sets && !sequence.slice(0,sets).every(dot=>inputs.slice(0,sets).some(p=>Math.hypot(x(dot)-x(p),y(dot)-y(p))<=(challenge.turnover!.guests>6?36:64))))
    throw new ApiError(400,"Pick up each empty setting before returning the dishes.");
  if(start && (inputs.length<start || Math.abs(x(inputs[sets])-832)>90 || Math.abs(y(inputs[sets])-180)>60))
    throw new ApiError(400,"Put the remaining dishes in the bus tub.");
  const path=inputs.slice(start);
  if(!sequence.slice(start).every(dot=>path.some(p=>(x(dot)-x(p))**2+(y(dot)-y(p))**2<=tolerance**2)))
    throw new ApiError(400,spotless?"Finish laying the runner.":"Wipe the remaining crumbs.");
  return {success:true,accuracy:100,coverage:100,modifier:8,softened:false,outcome:prebus?table+" · Empty dishes collected":table+" ready for the next party"};
}

// A seated table has one request after each handoff. Existing saves without
// the table context finish their current order game, as do menu drills.
function serviceStage(task:Ticket,context:Record<string,unknown>) {
  if(context.practice || !context.partySize || !context.menuId || task.owner_role_id!=="server")return;
  switch(task.activity_id) {
    case "server-two-bite-check": return "checkback";
    case "server-dessert-check-read": return "dessert";
    case "server-split-payment": if(context.checkCents!=null)return "payment";
  }
}

import {groupedChecks} from "./split-checks.js";
export {groupedChecks};

function serviceBoard(stage:NonNullable<ReturnType<typeof serviceStage>>,hash:Uint8Array,context:Record<string,unknown>) {
  const guests=Math.min(16,Math.max(1,Math.floor(Number(context.partySize))));
  const seat=hash[6]!%guests+1;
  const two=guests>1 && (context.expectation==="high-touch" || hash[7]!%2===0);
  const seats=two ? [seat,seat%guests+1] : [seat];
  const service:{stage:typeof stage,guests:number,seats:number[],main:string,checkCents:number,
    checks?:ReturnType<typeof groupedChecks>,seatCents?:number[],allAway?:boolean}={stage,guests,seats,checkCents:Number(context.checkCents??0),
    main:courseDish(context.menuId,1)!.label};
  if(stage==="checkback") {
    const needs=context.checkback as ReturnType<typeof checkbackNeeds>|undefined;
    if(needs){
      service.seats=needs.requests.map(r=>r.seat);
      if(!service.seats.length){
        service.allAway=needs.allAway;
        return {service,sequence:[3],assist:""};
      }
      return {service,sequence:needs.requests.map(r=>r.item),assist:"Bring each guest the item they asked for."};
    }
    // Legacy tickets and standalone demonstrations have no live table.
    const first=hash[11]!%3;
    return {service,sequence:two?[first,(first+1+hash[12]!%2)%3]:[first],
      assist:"Bring each guest the item they asked for."};
  }
  if(stage==="dessert") {
    // The meal is finished. Leave drinks in use, clear empties and box food
    // by request. This step never sells a dessert the menu doesn't offer.
    return {service,sequence:[hash[12]!%2+1,hash[13]!%2],
      assist:"Keep drinks in use. Only box food when asked."};
  }
  const shares=context.checkSeatCents;
  if(Array.isArray(shares) && shares.length===guests && shares.every(n=>Number.isSafeInteger(n) && n>=0) &&
      shares.reduce((sum,n)=>sum+n,0)===service.checkCents)service.seatCents=shares;
  const grouped=guests>=5 && hash[13]!%3!==0;
  // If the guests want separate checks and someone ordered extras,
  // ask for seat groups even for a two-top. One shared bill is still valid.
  const together=hash[14]!%guests===0;
  const asked=Array.isArray(context.splitAfter) && context.splitAfter.length>0 &&
    context.splitAfter.every((n,i,a)=>Number.isInteger(n) && n>(i?a[i-1]:0) && n<guests);
  if(asked || grouped || (service.seatCents && !together)){
    const count=guests>=12?4:guests>=8?3:2;
    const breaks=asked?context.splitAfter as number[]:Array.from({length:count-1},(_,i)=>Math.min(guests-1,Math.floor(guests*(i+1)/count)+hash[16+i]!%2));
    service.checks=groupedChecks(service.checkCents,guests,breaks,service.seatCents);
    return {service,sequence:[...breaks,hash[15]!%2],assist:"Split after the last seat on each check. Tap a split again to undo."};
  }
  return {service,sequence:[hash[14]!%guests+1,hash[15]!%2],
    assist:"Check the split before you send the receipt. Tips come after service."};
}

function judgeService(challenge:Challenge,inputs:unknown,elapsed:number,resist:number) {
  const {stage,guests,seats}=challenge.service!;
  const {sequence,timeLimitMs}=challenge;
  const valid=(value:number,index:number)=>{
    if(!Number.isInteger(value))return false;
    if(challenge.service!.checks)return index===sequence.length-1 ? value===0 || value===1 : value>0 && value<guests;
    if(stage==="checkback")return seats.length?value>=0 && value<=2:value===3;
    if(index===1)return value===0 || value===1;
    return value>=1 && value<=(stage==="payment"?guests:2);
  };
  if(!Array.isArray(inputs) || inputs.length!==sequence.length || ![...inputs].every(valid))
    throw new ApiError(400,"Finish the table request using the available choices.");
  if(timeLimitMs && elapsed>timeLimitMs)return missedStep(40,"Time expired",resist);
  const wrong=sequence.findIndex((value,i)=>inputs[i]!==value);
  if(wrong>=0) {
    const expected=sequence[wrong]!;
    let outcome:string;
    if(stage==="checkback")outcome="Seat "+seats[wrong]+" asked for "+["water","a napkin","a fork"][expected];
    else if(stage==="dessert"){
      if(wrong===0)outcome=expected===2?"Box the leftovers":"Clear the plate";
      else outcome=expected?"Clear the glass":"Leave the drink";
    }else if(challenge.service!.checks && wrong<sequence.length-1)outcome="Split the check after seat "+expected;
    else if(wrong===0)outcome=expected===1?"Keep the check together":"Split "+expected+" ways";
    else outcome=expected?"Send the digital receipt":"Print a paper receipt";
    return missedStep(40,outcome,resist);
  }
  return {success:true,modifier:8,softened:false,outcome:
    stage==="checkback"?(seats.length?"Guests looked after":"No requests"):stage==="dessert"?"Ready for dessert":"Check settled"};
}

// Claim, preview and practice all take the same subset of the ticket role's
// learned effects. The old global visualResist field is deliberately unused.
export function visualPerks(role?: { resist: number; pourMs: number; scrubRank: number }) {
  return {
    visualSafety: role?.resist ?? 0,
    visualPourMs: role?.pourMs ?? 0,
    visualScrubRank: role?.scrubRank ?? 0,
  };
}

// A plate is 460 × 440 in local canvas coordinates. Stride 512 keeps both
// coordinates exact when the samples travel through the Godot JSON client.
const STRIDE = 512;
function dirtSpots(hash: Uint8Array, phase: number) {
  const dots: number[] = [];
  const add = (x: number, y: number) => dots.push(Math.round(y)*STRIDE+Math.round(x));
  const clusters = 5 + (hash[28]! + phase) % 3;
  const rotation = 2*Math.PI*(hash[29]!/256 + phase/3);
  // A loose ring plus one central patch. The farthest satellite is at
  // radius 108 + 35, leaving room for rounding inside the plate rim.
  for (let i = 0; i < clusters; i++) {
    const b = i*4;
    const angle = rotation + 2*Math.PI*i/(clusters-1) + (hash[b]!%9-4)*Math.PI/180;
    const distance = i === clusters-1 ? hash[b+1]!%9 : 86+hash[b+1]!%23;
    const x = 230 + distance*Math.cos(angle), y = 220 + distance*Math.sin(angle);
    add(x,y);
    const satellites = 2 + hash[b+2]!%3;
    for (let j = 0; j < satellites; j++) {
      const a = angle + 2*Math.PI*(j/satellites + hash[b+3]!/256);
      const r = 18 + (hash[b]! + j*7)%18;
      add(x+r*Math.cos(a),y+r*Math.sin(a));
    }
  }
  // Sample the whole patch so wiping its edge clears only that edge.
  // Retain the centers first so the original target is stable.
  const field = new Set(dots);
  for (const dot of dots) {
    for (let i=0;i<8;i++) {
      const a = rotation + i*Math.PI/4;
      const x = Math.round(dot%STRIDE + 15*Math.cos(a));
      const y = Math.round(Math.floor(dot/STRIDE) + 15*Math.sin(a));
      if (Math.hypot(x-230,y-220)<=145) field.add(y*STRIDE+x);
    }
  }
  return [...field];
}

// Minimum fresh resistance and additional resistance after 45 minutes.
// Age is captured by the dish queue, never read from the clock mid-stroke.
const soilProfiles=new Map<string,[number,number]>([
  ["light",[54,98]],["sauce",[62,152]],["grease",[70,195]],
  ["cheese",[78,236]],["pan",[315,95]],
]);

function dishStains(context:Record<string,unknown>,dots:number[],hash:Uint8Array,phase:number,rack=false){
  const power=Math.max(100,Number(context.spongePower??100)+Number(context.visualScrubRank??0)*12);
  const piece=Array.isArray(context.washPieces)?context.washPieces[phase]:null;
  const profile=Number.isFinite(piece?.ageMs)?soilProfiles.get(piece.residue):undefined;
  const minutes=profile?Math.max(0,piece.ageMs/60000):0;
  const drying=Math.min(1,Math.max(0,minutes-5)/40);
  const remaining=context.washPhase===phase?context.washRemaining:null;
  const hp=Array.isArray(remaining) && remaining.length===dots.length
    && remaining.every(h=>Number.isInteger(h) && h>=0 && h<=500)
    ? remaining.slice() as number[] : dots.map((dot,i)=>{
    // Keep neighboring samples in the same patch. On the smaller rack
    // items the sequence runs around the rim, two samples per patch.
    const cell=Math.floor((dot%512)/60)+8*Math.floor((dot>>9)/60);
    // Existing saves and training retain the original two-pass boards.
    if(!profile)return (rack?i%4===0:hash[(cell+phase)%hash.length]!%3===0)?135:80;
    const [fresh,dried]=profile;
    const density=rack?((Math.floor(i/2)*3+hash[phase+7]!)%7)/6:hash[(cell+phase)%hash.length]!/255;
    const crust=40*density*density+(density>.78?26:0);
    return Math.round(fresh+crust+Math.min(minutes,5)+drying*dried*(.65+.55*density));
  });
  // Pans take 4–5 sponge passes or 2 with a scouring pad before rinsing.
  // The strongest dried patch remains within the five-contact input limit.
  const pan=profile && piece.residue==="pan";
  const machine=context.cleanup==="dishes" || context.practice;
  return {hp,power,scour:pan?3*power:profile?2*power:power+48,...(pan?{pan:true}:{}),...(machine?{machine:65}:{})};
}

// Each stroke can damage a spot once until the sponge exits it. Moving the
// pointer inside the same stain at a higher frame rate cannot scrub faster.
// Low 18 bits encode a sample, bit 18 starts a stroke, bit 19 selects scour.
function judgeStains(challenge:Challenge,inputs:unknown){
  const dots=challenge.sequence,stains=challenge.stains!;
  // Five contacts per spot at most, with up to four intervening exits.
  if(!Array.isArray(inputs) || (!inputs.length && !stains.machine) || inputs.length>dots.length*9)
    throw new ApiError(400,"Send the strokes used to clean this plate.");
  const health=stains.hp.slice(),contact=new Set<number>();
  for(const code of inputs){
    if(!Number.isSafeInteger(code) || code<0 || code>=1<<20)throw new ApiError(400,"Invalid sponge sample.");
    const p=code&0x3ffff,scouring=Boolean(code&0x80000);
    if(p%512>=460 || p>=440*512)throw new ApiError(400,"Keep the sponge on the washboard.");
    if(code&0x40000)contact.clear();
    const radius=challenge.scrubRadius!-(scouring?11:0);
    for(let i=0;i<dots.length;i++){
      if(health[i]!<=0)continue;
      const dot=dots[i]!;
      if((p%512-dot%512)**2+((p>>9)-(dot>>9))**2>radius**2){contact.delete(i);continue;}
      if(contact.has(i))continue;
      contact.add(i);
      health[i]=health[i]!-(scouring?stains.scour:stains.power);
    }
  }
  if(!stains.machine){
    if(health.some(x=>x>0))throw new ApiError(400,"Wipe the remaining spots before finishing.");
    return;
  }
  if(inputs.length && health.every((h,i)=>h===stains.hp[i]))
    throw new ApiError(400,"Send a stroke over the remaining spots or an empty rinse.");
  const washRemaining=health.map(h=>Math.max(0,h-stains.machine!));
  const residueHp=washRemaining.reduce((sum,h)=>sum+h,0);
  const machineHp=health.reduce((sum,h)=>sum+Math.max(0,h),0)-residueHp;
  return {machineHp,residueHp,rewash:residueHp>0,washRemaining};
}
function judgeCleaning(challenge: Challenge, inputs: unknown, elapsed: number) {
  const dots = challenge.sequence;
  const cycle=challenge.stains?judgeStains(challenge,inputs):undefined;
  if(!challenge.stains){
  if (!Array.isArray(inputs) || !inputs.length || inputs.length > dots.length ||
      [...inputs].some(p => !Number.isInteger(p) || p < 0 || p >= 440*STRIDE || p%STRIDE >= 460)) {
    throw new ApiError(400, "Send the sponge positions that cleaned the surface.");
  }
  // A sample clears every dot in reach. Coverage is independent of stroke
  // order and packet density, including a direct sample over each dot.
  const radiusSquared = challenge.scrubRadius! ** 2;
  const clean = dots.every(dot => inputs.some(p =>
    (dot%STRIDE - p%STRIDE)**2 + (Math.floor(dot/STRIDE) - Math.floor(p/STRIDE))**2 <= radiusSquared
  ));
  if (!clean) throw new ApiError(400, "Wipe the remaining spots before finishing.");
  }
  // The speed bonus scales with the amount of dirt. Sampling each stain
  // more densely must not increase the time budget. There is no cutoff.
  const totalHp=challenge.stains?.hp.reduce((sum,hp)=>sum+hp,0)??0;
  const work = (dots.length>35 ? Math.ceil(dots.length/9) : dots.length) * 500 * Math.max(1,totalHp/dots.length/135);
  const modifier = Math.round(8*work / (work + Math.max(0, elapsed)));
  if(cycle){
    // A clean dish earns the speed bonus in proportion to hand scrubbing.
    // A return to the sink costs more when there's still a lot to remove.
    const start=Math.max(1,totalHp);
    return {...cycle,success:!cycle.rewash,softened:false,
      accuracy:Math.round(100*(1-cycle.residueHp/start)),
      coverage:Math.round(100*cycle.washRemaining.filter(hp=>hp===0).length/dots.length),
      modifier:cycle.rewash?-Math.round(10+30*cycle.residueHp/start):Math.round(modifier*(1-cycle.machineHp/start)),
      outcome:cycle.rewash?"Back to the sink":"Scrubbed clean"};
  }
  return {success:true, modifier, softened:false, outcome:challenge.surface?"Station clean":challenge.kind==="scrub" ? "Scrubbed clean" : "Spill cleared"};
}

// One to three ingredients on a 960 × 440 board. The ingredient, ticket and
// phase determine each angle. Coordinates are exact integers on the wire.
const BOARD_STRIDE=1024;
function cutGuides(ids:number[],hash:Uint8Array,phase:number) {
  return ids.flatMap((id,i)=>{
    const radians=(id*36+phase*60+hash[i+9]!%25-12)*Math.PI/180;
    const dx=Math.round(90*Math.cos(radians)),dy=Math.round(90*Math.sin(radians));
    const center=220*BOARD_STRIDE+480+320*(i-(ids.length-1)/2);
    return [center-dy*BOARD_STRIDE-dx,center+dy*BOARD_STRIDE+dx];
  });
}

export function missedStep(penalty:number,outcome:string,resist:number) {
  const softened = resist > 0 && randomInt(100) < resist;
  if (softened) outcome += " · penalty halved";
  return { success: false, modifier: -(softened ? Math.ceil(penalty / 2) : penalty), softened, outcome };
}

export function batchChallenge(shift:string,label:string):Challenge {
  const index=ingredients.indexOf(label),ids=[index,index,index];
  const hash=createHash("sha256").update(shift+"-"+label).digest();
  const sequence=cutGuides(ids,hash,0);
  return {kind:"prep",seed:hash[0]!,variant:0,target:sequence[0]!,ingredients:ids,
    sequence,tolerance:22,timeLimitMs:0,assist:"Follow all three guides."};
}

export function judgeSlicing(challenge:Challenge,inputs:unknown,elapsed:number,resist:number) {
  // A current swipe has 32 equal-length intervals. Accept the original
  // three-point trace only for clients still finishing an older ticket.
  const total=challenge.sequence.length/2;
  const count=Array.isArray(inputs)?inputs.length/total:0;
  if (!Array.isArray(inputs) || (count!==33 && count!==3) || [...inputs].some(p=>
      !Number.isInteger(p) || p<0 || p>=440*BOARD_STRIDE || p%BOARD_STRIDE>=960))
    throw new ApiError(400,"Trace each marked cut across the ingredient.");
  let precision=0, length=0, quality=0, clean=0;
  const x=(p:number)=>p%BOARD_STRIDE, y=(p:number)=>Math.floor(p/BOARD_STRIDE);
  for(let i=0;i<total;i++){
    const a=challenge.sequence[2*i]!, b=challenge.sequence[2*i+1]!;
    const dx=x(b)-x(a), dy=y(b)-y(a), span=Math.hypot(dx,dy);
    const samples=inputs.slice(i*count,(i+1)*count);
    const along=samples.map(p=>((x(p)-x(a))*dx+(y(p)-y(a))*dy)/span);
    const across=samples.map(p=>((x(p)-x(a))*dy-(y(p)-y(a))*dx)/span);
    if(along[0]!>along[count-1]!){along.reverse();across.reverse();}
    const progress=along[count-1]!-along[0]!;
    const covered=Math.max(0,Math.min(span,along[count-1]!)-Math.max(0,along[0]!))/span;
    let backtrack=0,travel=0,squares=0,peak=0;
    for(let j=0;j<count;j++){
      const deviation=Math.abs(across[j]!);
      peak=Math.max(peak,deviation);
      squares+=deviation**2;
      if(!j)continue;
      const delta=along[j]!-along[j-1]!;
      backtrack+=Math.max(0,-delta);
      travel+=Math.hypot(delta,across[j]!-across[j-1]!);
    }
    // Ignore small mouse jitter, but a long sawing path cannot score well
    // just by ending at the correct point. Overrun in a straight line is fine.
    const excess=Math.max(0,travel/Math.max(1,progress)-1.04);
    const offset=Math.sqrt(squares/count);
    const straight=backtrack<=2 && excess<=.12 && peak<=1.4*challenge.tolerance;
    const accurate=straight ? Math.max(0,1-.4*(offset/challenge.tolerance)**2-1.5*excess) : 0;
    if(straight && offset<=challenge.tolerance && covered>=.8)clean++;
    precision+=accurate;
    length+=covered;
    quality+=accurate*covered;
  }
  const accuracy=Math.round(100*precision/total),coverage=Math.round(100*length/total);
  const outcome=`${clean}/${total} clean cuts · ${accuracy}% accuracy · ${coverage}% coverage`;
  const score=quality/total;
  const result=challenge.timeLimitMs>0 && elapsed>challenge.timeLimitMs
    ? missedStep(40,"Time expired",resist)
    : clean<total ? missedStep(Math.round(18+40*(1-score)),outcome,resist)
    : {success:true,modifier:Math.max(0,Math.round(8-16*(1-score))),softened:false,outcome};
  return {...result,accuracy,coverage};
}

function ticketRecipe(context: Record<string, unknown>, phase: number,task?:Ticket) {
  const base=courseDish(context.menuId,context.course,context.tomato);
  if(!base)return;
  const board=context.board as Board|undefined;
  const slot=base.protein?base.id:"tomato";
  const item=recipeItem(slot,board);
  const dish={...customize({...base,id:slot},board),id:base.id};
  const seats=(context.seatPlan as SeatPlan|undefined)?.seats;
  const serving=seats && ((context.drinkOnly && !context.drinkTray) || phase===1)?{seats}:undefined;
  const originalDrink=drinks.find(d=>d.id===context.drinkId)??drinks[0]!;
  const drink=customize(originalDrink,board);
  const orderPart=task?.activity_id==="server-contextual-greeting" && !context.practice?"drink":
    phase===0?"main":phase===1?"side":"drink";
  const offered=orderPart==="drink"?context.offeredDrinks:context.offeredMains;
  const requested=orderPart==="drink"?drink.id:dish.id;
  const options=(orderPart==="drink"?drinks:mains)
    .filter(item=>item.id===requested || (Array.isArray(offered)?offered.includes(item.id):recipeItem(item.id)?.original));
  const smallItem=courseItem(context.extra);
  const extra=smallItem?customize(smallItem,board):undefined;
  const small=!!extra || !dish.protein;
  const omitTomato=!small && context.omitTomato===true;
  const isBurger=!small && item?.family==="Burger";
  const finish=small?"":finishingTouch(context);
  const skipFinish=!small && !finish;
  const onHeat=task && challengeKind(task)==="sear";
  const secondPan=onHeat && context.plate===2 && !!context.secondSide;
  const side=small?"":String(secondPan?context.secondSide:context.orderSide??dish.side);
  const direction=dish.id==="tasting"?-1:1;
  const offset=isBurger?0:dish.id==="house"?16:27;
  const layout={main:small?[0,0]:[direction*offset,-24],side:isBurger?[19,61]:[-direction*45,59],
    garnish:isBurger?[-34,-29]:[direction*offset,-24],finish};
  const availableSides=context.offeredSides;
  const useSides=orderPart==="side" && Array.isArray(availableSides);
  const sideOptions=useSides?sides.filter(s=>availableSides.includes(s.id) || s.label===side):[];
  const optionIds=useSides?sideOptions.map(s=>s.id):options.map(item=>item.id);
  const action=dish.heat[phase]??"grill";
  const carry=onHeat && action==="baste"?context.grillCarry as PanFinish|undefined:undefined;
  // The request survives handoffs. Cooks pick the actual cut from stock.
  const key=(context.reorderStage?task?.id:task?.party_id??task?.id)+"/"+dish.id+"/"+(context.course??1);
  const stageSeconds=onHeat?dish.heatSeconds[phase]:undefined;
  const request=context.servingRequest as ServingRequest|undefined;
  const details=context.servingDetails as ServingDetails|undefined;
  const onPass=task && ["inspect","tray"].includes(challengeKind(task));
  const food=extra?recipeItem(extra.id,board):item;
  const mealArt=details?.course!=="drink"?details:undefined;
  const sideArt=(label:unknown)=>{
    const slot=sides.find(s=>s.id===label || customize(s,board).label===label || s.label===label);
    return slot?{id:recipeItem(slot.id,board)?.id??slot.id,modifiers:[]}:undefined;
  };
  const drinkArt=recipeItem(originalDrink.id,board);
  const sideImage=(onHeat || onPass) && side?(mealArt?.side && !secondPan?
    {id:mealArt.side,modifiers:mealArt.sideModifiers??[]}:sideArt(side)):undefined;
  const sideCooking=onHeat && sideImage && !context.practice && context.orderSide && !context.sideOrders
    ?sideOrder(sideImage.id,side,dish.heatSeconds[0]!,context.sideStartedAt):undefined;
  const portion=onHeat && action==="grill" && dish.protein
    ? portionFor(item?.protein==="chicken"?"chicken":dish.protein,key,dish.sear,stageSeconds?stageSeconds*1000/dish.sear:dish.grillRate,
      !!context.practice || !!context.standardCut,Number(context.thicknessPct??0),
      request?.temperature,servingTemps(slot,board).map(t=>t.label)) : undefined;
  const protein=portion?recipeProtein(slot,board):null;
  return {
    ...(protein?{protein,proteinLabel:cuts.find(c=>c.protein===protein)!.label}:{}),
    ...(carry?{searedLevel:carry.level,searedMarks:carry.marks}:{}),
    ...(food && (onPass || onHeat)?{artId:food.id,family:food.family,modifiers:mealArt?.modifiers??[],
      temperature:mealArt?.temperature??String(context.orderedTemperature??food.defaultTemperatureId??"")}:{}),
    ...(sideImage?{sideArt:sideImage}:{}),
    ...(onPass && context.secondSide?{secondSideArt:sideArt(context.secondSide)}:{}),
    ...(sideCooking?{sideCooking}:{}),
    ...(onPass && drinkArt && (context.drinkOnly || context.includeDrink)?{drinkArt:{id:drinkArt.id,
      temperature:details?.course==="drink"?details.temperature:drinkArt.defaultTemperatureId??"",
      modifiers:details?.course==="drink"?details.modifiers:[]}}:{}),
    ...(isBurger && onPass?{
      burger:{id:item.id,modifiers:details?.modifiers??(omitTomato?["no-tomato"]:[])}
    }:{}),
    ...(request?{servingRequest:request}:{}),
    ...(omitTomato?{omitTomato:true}:{}),
    id:dish.id, name:extra?.label??(context.part==="main" && dish.id==="tasting" && item?.original?"Onion steak":dish.label),
    side,...(!onHeat && context.secondSide?{secondSide:String(context.secondSide)}:{}),layout,...(extra?{extra:extra.id}:{}),cut:extra?.label??dish.cut, crust:dish.crust, method:dish.method,
    heatSeconds:dish.heatSeconds,...(stageSeconds?{stageSeconds}:{}),
    tomato:!dish.protein,targetSeconds:Number(context.targetSeconds??dish.targetSeconds),steps:dish.steps,phaseCounts:extra || skipFinish?{...dish.phaseCounts,inspect:extra?1:2}:dish.phaseCounts,heat:dish.heat,action,...(portion?{portion}:{}),
    ...(task && challengeKind(task)==="order"?{orderPart,optionIds,optionArtIds:optionIds.map(id=>recipeItem(id,board)?.id??id),
      options:useSides?sideOptions.map(s=>customize(s,board).label):options.map(item=>orderPart==="side" && "side" in item?item.side:customize(item,board).label)}:{}),
    garnish:dish.garnish.filter(i=>!omitTomato || i!==0), mainIndex:mains.findIndex(d=>d.id===dish.id), drink:drink.label,
    sear:dish.sear,course:context.course===2?2:1,courses:context.courses===2 || (dish.id==="tasting" && !context.reorderStage && !context.guestChallenge)?2:1,
    drinkIndex:drinks.indexOf(originalDrink), ml:drink.ml, note:drink.note, phase,
    ...(serving?{serving}:{}),
    ...(context.drinkTray?{drinkCount:Number(context.drinkTray)}:{}),
    quantity:context.quantity===2 ? 2 : 1,
    includeDrink:!context.reorderStage && context.course!==2 && context.includeDrink!==false,
  };
}

// Derive every source and destination from the seated party's frozen recipe.
// The tray never carries a second round unless drinks were held for the food.
function assembly(kind:"inspect"|"tray",recipe:NonNullable<Challenge["recipe"]>) {
  const {phase,quantity}=recipe;
  const parts:NonNullable<Challenge["parts"]>=[];
  const sequence:number[]=[];
  const add=(type:typeof parts[number]["kind"],label:string,plate:number,x:number,y:number)=>{
    parts.push({kind:type,label,plate});
    sequence.push(y*BOARD_STRIDE+x);
  };
  if(kind==="tray" && phase===1){
    if(recipe.includeDrink)add("drink",recipe.drink,1,650,95);
    else add("tray","Loaded tray",1,650,220);
  }else{
    for(let plate=1;plate<=quantity;plate++){
      const x=quantity===1 ? 650 : plate===1 ? 505 : 795;
      if(kind==="tray")add("plate",recipe.name,plate,x,220);
      else{
        const part=phase===0?"main":phase===1?"side":"garnish";
        const offset=recipe.layout[part];
        const side=plate===2?recipe.secondSide??recipe.side:recipe.side;
        add(part,phase===0?recipe.cut:phase===1?side:recipe.layout.finish,plate,x+offset[0]!,220+offset[1]!);
      }
    }
  }
  const assist=kind==="inspect"
    ? ["Match the picture.","Add the side.","Add the finishing touch."][phase]!
    : ["Load the finished plates.",recipe.includeDrink?"Add the drink.":"Center the tray.","Serve the table."][phase]!;
  return {parts,sequence,assist};
}

function judgeAssembly(challenge:Challenge,inputs:unknown,elapsed:number,resist:number){
  const {sequence,tolerance}=challenge;
  if(!Array.isArray(inputs) || inputs.length!==sequence.length || [...inputs].some(p=>
    !Number.isInteger(p) || p<0 || p>=440*BOARD_STRIDE || p%BOARD_STRIDE>=960))
    throw new ApiError(400,"Place each item on its marked spot.");
  const distances=sequence.map((target,i)=>Math.hypot(
    inputs[i]%BOARD_STRIDE-target%BOARD_STRIDE,
    Math.floor(inputs[i]/BOARD_STRIDE)-Math.floor(target/BOARD_STRIDE)));
  const placed=distances.filter(distance=>distance<=tolerance).length;
  const accuracy=Math.round(100*distances.reduce((sum,distance)=>sum+Math.max(0,1-.4*distance/tolerance),0)/sequence.length);
  const coverage=Math.round(100*placed/sequence.length);
  const outcome=`${placed}/${sequence.length} placed · ${accuracy}% accuracy`;
  const result=challenge.timeLimitMs>0 && elapsed>challenge.timeLimitMs
    ? missedStep(40,"Time expired",resist)
    : placed<sequence.length ? missedStep(Math.round(22+30*(1-coverage/100)),outcome,resist)
    : {success:true,modifier:Math.round((accuracy-60)/5),softened:false,outcome};
  return {...result,accuracy,coverage};
}

// Targets depend on the ticket and step, never on which worker opens it or
// when a snapshot is requested. Changing workers only changes the assistance.
export function visualChallenge(task: Ticket, context: Record<string, unknown>): Challenge {
  const kind = challengeKind(task);
  const phase = task.phase_index;
  const hash = createHash("sha256").update("activity-v1/" + task.id).digest();
  const seed = (hash.readUInt32LE(0) + phase * 7919) % 1_000_000;
  let variant = (hash[4]! + phase) % 3;
  if(kind==="restock"){
    const first=(hash[5]!+phase)%3,step=1+hash[6]!%2;
    const sequence=[first,(first+step)%3,(first+step*2)%3];
    return {kind:"restock",seed,variant,target:first,sequence,tolerance:0,timeLimitMs:0,
      assist:"Drag each refill into its matching dispenser."};
  }
  if(task.activity_id==="dishwasher-clean-distribution" && Array.isArray(context.cleanLoad)){
    const washLoad=context.cleanLoad.slice();
    if(!washLoad.length || washLoad.length>3 || !washLoad.every(shape=>[0,1,2,3].includes(shape)))
      throw new ApiError(409,"Choose a clean load of one to three pieces.");
    // A load fits three pieces. For a pan load swap one unused destination
    // for cookware, preserving the three keys and old rack assignments.
    const panRack=washLoad.includes(3)?[2,1,0].find(slot=>!washLoad.includes(slot)):undefined;
    const sequence=washLoad.map(shape=>shape===3?panRack!:shape);
    return {kind:"rack",seed,variant:0,washLoad,target:sequence[0],sequence,...(panRack!==undefined?{panRack}:{}),tolerance:0,timeLimitMs:0,
      assist:"Put the clean pieces in their racks."};
  }
  if(kind==="rack" && (context.cleanup==="dishes" || context.practice)){
    // Fix the contents at intake. A handoff never rerolls the dishes.
    const count=Math.min(3,Number(context.rackPieces??(context.practice?3:2)));
    const washLoad=Array.from({length:count},(_,i)=>(hash[7]!+i*(1+hash[8]!%2))%3);
    if(phase<(context.practice?1:count)){
      const sequence:number[]=[];
      for(const [i,type] of washLoad.entries()){
        if(!context.practice && phase!==i)continue;
        const x=[125,326,220][i]!,y=[117,140,328][i]!;
        for(let j=0;j<14;j++){
          const angle=j*Math.PI/7,r=20+(j*13+hash[phase+2]!)%29;
          sequence.push((y+Math.round(Math.sin(angle)*r)-(type===2?28:0))*512+x+Math.round(Math.cos(angle)*r*(type===2?.38:1)));
        }
      }
      return {kind:"scrub",washLoad,variant:0,seed,target:sequence[0]!,sequence,tolerance:0,timeLimitMs:0,
        stains:dishStains(context,sequence,hash,phase,true),
        scrubRadius:32+8*Number(context.visualScrubRank??0),
        assist:context.practice?"Wash these pieces before sorting.":"Scrub the marked dish clean."};
    }
    return {kind,seed,variant:0,washLoad,target:washLoad[0]!,sequence:washLoad,tolerance:0,timeLimitMs:0,
      assist:"Put the clean pieces in their racks."};
  }
  if(kind==="reset" && turnoverTicket(task,context)){
    const {turnover,sequence}=turnoverBoard(context);
    return {kind,seed,variant,turnover,sequence,target:sequence[0]!,tolerance:39,timeLimitMs:0,
      assist:turnover.prebus?"Leave plates with food in place.":turnover.spotless?"Lay a fresh runner.":turnover.covers?"Collect empty dishes in the tub, then wipe the crumbs.":"Wipe the crumbs."};
  }
  if (isCleaning(kind)) {
    const sequence = dirtSpots(hash, phase);
    const tool=context.surface==="floor" && (context.floorTool==="broom" || context.floorTool==="vacuum")
      ?context.floorTool:context.cleanup==="spills" && context.floorTool==="mop"?"mop":null;
    const base=tool==="vacuum"?55:tool==="broom"?46:32;
    const scrubRadius = Math.round(base*(1+(tool?cleaningBonus(Number(context.floorToolRank??1)):0)/100)) + 8*Math.min(3, Math.max(0, Number(context.visualScrubRank ?? 0)));
    let stains:Challenge["stains"];
    if(kind==="scrub" && !context.surface && (context.cleanup==="dishes" || context.practice || context.spongePower)){
      stains=dishStains(context,sequence,hash,phase);
    }
    return {kind, seed, variant, target:sequence[0]!, sequence, scrubRadius, tolerance:0, timeLimitMs:0,...(stains?{stains}:{}),
      ...(context.surface?{surface:String(context.surface),surfaceName:String(context.surfaceName??"Work surface")}:{}),
      ...(tool?{floorTool:tool}:{}),
      assist:stains?.pan?"Scour the dark patches.":tool==="vacuum"?"Vacuum the tracks.":tool==="broom"?"Sweep the tracks.":
        context.surface?"Wipe the marks.":kind==="spill"?"Mop up the spill.":stains?.machine?"Release to run the washer.":"Scrub the dish."};
  }
  const recipe = ticketRecipe(context,phase,task);
  const rival = isRivalryMetadata(context.rivalry) && context.rivalry.status === "active" ? context.rivalry : null;
  const rank = rival ? RIVALRY_INTENSITIES[rival.intensity].rank : 0;
  const price = Math.max(Number(context.orderCents ?? 0),Number(context.stakesCents ?? 0));
  const tier = price >= 1800 ? 2 : price >= 800 ? 1 : 0;
  let timeLimitMs = rival || tier ? Math.max(3500, 11000 - 2000 * rank - 750 * tier) : 0;
  if(kind==="order" && context.conversation && context.guestVoice){
    const {conversation,answer,modifier,sideAnswer}=talk(task,context);
    const limit=conversation.part==="tone" || context.deferredOrder || !timeLimitMs?0:timeLimitMs+conversation.readMs+1500;
    const sequence=conversation.greeting?greetingSequence(conversation.greeting):[answer,modifier,-1,...sideAnswer];
    return {kind,seed,variant:0,target:answer,sequence,conversation,
      tolerance:0,timeLimitMs:limit,assist:""};
  }
  // A paid rush can shorten the time to start work. It cannot make a cut
  // cook faster or make a thick well-done steak impossible to complete.
  if(timeLimitMs && recipe?.portion)
    timeLimitMs+=Math.ceil(recipe.portion.baseSeconds*1120);
  else if(timeLimitMs && recipe?.stageSeconds)timeLimitMs+=recipe.stageSeconds*1000;
  let target = (hash[5]! + phase) % 3;
  let sequence: number[] = [];
  let tolerance = 0;
  let assist = "Exact match";
  let mix:Challenge["mix"];
  let brew:Challenge["brew"];
  if(kind==="seat" && context.seating) {
    const seating=context.seating as NonNullable<Challenge["seating"]>;
    const sequence=Array.from({length:seating.guests},(_,i)=>i);
    return {kind,seed,variant,seating,sequence,target:0,tolerance,timeLimitMs,
      assist:seating.choices?"Keep big tables free for larger groups. Guests can notice dirty chairs.":"Each guest needs a separate place. Your server can greet them once everyone has a menu."};
  }
  const stage=serviceStage(task,context);
  if(stage && recipe) {
    const board=serviceBoard(stage,hash,context);
    const chance=Number(context.visualSafety??0);
    if(timeLimitMs && board.service.checks)timeLimitMs+=2500*(board.service.checks.length-1);
    return {kind,seed,variant,recipe,service:board.service,sequence:board.sequence,target:board.sequence[0]!,
      tolerance,timeLimitMs,assist:board.assist+(chance?` · ${chance}% chance to halve a miss`:"")};
  }
  if(kind==="inspect" || kind==="tray"){
    const meal=recipe??ticketRecipe({...context,menuId:"house"},phase)!;
    if(kind==="tray" && recipe && (phase===0 || meal.serving)){
      const plan=context.seatPlan as SeatPlan|undefined;
      const pours=phase===0 && context.drinkLoad
        ?(context.drinkLoad as DrinkLoad).flatMap(d=>Array.from({length:d.count},()=>d)):[];
      const existing=phase===0 && context.trayPrior
        ?(context.trayPrior as TrayGroup[]).flatMap(group=>group.items):[];
      if(pours.length)meal.drinkCount=pours.length;
      const board=loadTray(meal,Number(context.trayDirt??0),existing);
      const incoming=board.parts.length-existing.length;
      const parts=board.parts.map((p,i)=>{
        if(i>=incoming)return existing[i-incoming]!;
        const pour=pours[i];
        return pour?{...p,label:pour.label,drinkArt:pour.drinkArt}:p.kind==="plate" && plan?.sides[i]
          ? {...p,label:p.label+" · "+plan.sides[i],side:plan.sides[i]}:p;
      });
      if(meal.serving && plan){
        return {kind,seed,variant,parts:context.drinkOnly && !context.drinkTray?[{kind:"drink",label:meal.drink,plate:1}]:parts,
          sequence:plan.targets,target:0,tolerance:0,timeLimitMs:0,recipe:meal,assist:"Serve each guest their order."};
      }
      return {kind,seed,variant,...board,parts,target:board.sequence[0]!,tolerance:18,timeLimitMs:0,recipe:meal};
    }
    const board=assembly(kind,meal);
    const chance=Number(context.visualSafety??0);
    assist=titles[task.owner_role_id]+(timeLimitMs?` · ${timeLimitMs/1000}s per step`:"")+" · "+board.assist
      +(chance?` · ${chance}% chance to halve a miss`:"");
    return {kind,seed,variant,target:phase,sequence:board.sequence,parts:board.parts,tolerance:60,timeLimitMs,assist,recipe:meal};
  }
  if(kind==="order" && recipe?.optionIds){
    target=recipe.orderPart==="side" && context.offeredSides?recipe.options!.indexOf(recipe.side):recipe.optionIds.indexOf(recipe.orderPart==="drink"?drinks[recipe.drinkIndex]!.id:recipe.id);
  } else if (kind === "pour" || kind === "sear") {
    target = 950 + (hash.readUInt16LE(6) + phase * 397) % 1151;
    if (recipe) {
      variant=kind==="pour" ? recipe.drinkIndex : recipe.mainIndex;
      if(kind==="pour"){
        // The same rack and drink stay with this order through every phase
        // and handoff. Sequence records a bottle slot and the duration held.
        const drink=customize(drinks[variant]!,context.board as Board|undefined);
        const parts=drink.mix.slice();
        // An in-progress save can already be on the retired third lime
        // step. Honor the original glass and let the guest finish it.
        if(drink.id==="lime" && phase===2){
          parts.splice(1,0,{label:"Mint",ml:40,msPerMl:28,color:"36ac83"});
          recipe.ml=390;
        }
        if(!parts[phase])throw new ApiError(400,"Choose a pour in this recipe.");
        // Tap labels stay alphabetical. Recipe order still controls the pour.
        const slots=parts.map((_,i)=>i).sort((a,b)=>parts[a]!.label.localeCompare(parts[b]!.label,"en"));
        mix={parts,slots};
        const part=parts[phase]!;
        target=part.ml*part.msPerMl;
        sequence=[slots.indexOf(phase),target];
        // The same menu slot can be a soda, a hot infusion or an iced
        // coffee. Use the order's frozen recipe, never the current menu.
        const item=recipeItem(drink.id,context.board as Board|undefined);
        const details=context.servingDetails as ServingDetails|undefined;
        const temp=details?.course==="drink"?details.temperature:item?.defaultTemperatureId;
        if(parts.length===1 && (temp==="hot" || temp==="warm")){
          switch(item?.id){
            case "black-tea":brew={method:"tea",temperatureC:96,steepMs:1850};break;
            case "mint-tea":brew={method:"tea",temperatureC:88,steepMs:2350};break;
            case "coffee":brew={method:"coffee",temperatureC:93,pressure:58};break;
            case "espresso":brew={method:"coffee",temperatureC:91,pressure:78};break;
          }
          if(brew){
            // The last value stays the pump duration for overflow checks.
            sequence=[0,brew.temperatureC,brew.steepMs??brew.pressure!,target];
            if(timeLimitMs)timeLimitMs+=3500+(brew.steepMs??0);
          }
        }
      }else target=recipe.action==="baste"?3500:recipe.action==="onion"?3900:recipe.portion?.heat??recipe.sear;
    }
    tolerance = 230 - (rival?.dimension === "precision" ? 20 * rank : 0) - 15 * tier;
    // Keep the ready window in seconds when a grill stage lasts minutes.
    // A standard burger has about 22 s each side, a baste about 4 s.
    if(recipe?.stageSeconds && recipe.action==="grill")tolerance=Math.round(tolerance*.30);
    if (kind === "pour") tolerance += (mix?drinks[variant]!.toleranceMs-230:0)+Number(context.visualPourMs ?? 0);
    assist = kind === "sear" ? recipe?.action==="baste"?"Spoon butter over the cut three times.":
      recipe?.action==="onion"?"Stir the onions through half a turn.":"Cook to the requested temperature." : `${mix?"Bar · ":""}Hold window ±${tolerance} ms`;
  } else if (kind==="rack" || kind==="trash") {
    // The response is indexed by the item's original position, independent
    // of drag order. Repeated categories prevent elimination by the last bin.
    const other=(target+1+hash[9+phase]!%2)%3;
    sequence=[target,other,hash[13+phase]!%3];
    assist=kind==="rack"?"Load all three pieces. Multiple dishes can share a rack.":"Sort all three items. A bin can take more than one.";
  } else if (kind==="maintenance") {
    assist="Match the part, then turn its pointer into the green zone.";
  } else if (["prep", "reset", "dispatch"].includes(kind)) {
    const order = [0, 1, 2, 3, 4];
    for (let i = 4; i > 0; i--) {
      const j = hash[8 + i]! % (i + 1);
      [order[i], order[j]] = [order[j]!, order[i]!];
    }
    const length = kind === "reset" ? 4 + (hash[13]! + phase) % 2 : 3;
    sequence = order.slice(phase).concat(order.slice(0, phase)).slice(0, length);
    if (kind==="prep") {
      const cuts=Array.isArray(context.prepNeeds) && context.prepNeeds.length
        ? context.prepNeeds as number[] : recipe?.garnish.slice()??sequence;
      sequence=cutGuides(cuts,hash,phase);
      const chance=Number(context.visualSafety??0);
      assist=titles[task.owner_role_id]+(timeLimitMs?` · ${timeLimitMs/1000}s per step`:"")
        +" · Remember each line, then drag to slice. "+cuts.map(i=>ingredients[i]).join(" · ")
        +(chance?` · ${chance}% chance to halve a miss`:"");
      return {kind,seed,variant,target:sequence[0]!,sequence,ingredients:cuts,tolerance:18,timeLimitMs,assist,...(recipe?{recipe}:{})};
    }
    target = sequence[0]!;
  }
  const chance = Number(context.visualSafety ?? 0);
  const timer = !timeLimitMs || (kind==="sear" && recipe) ? "" : ` · ${timeLimitMs / 1000}s per step`;
  if(brew)assist=`${recipe!.drink} · ${brew.temperatureC}°C · ${recipe!.ml} ml`;
  assist = titles[task.owner_role_id] + timer + " · " + assist + (chance ? ` · ${chance}% chance to halve a miss` : "");
  const senses = kind === "sear" ? {...cookPlan(recipe,context),senseRank:Number(context.visualSenseRank ?? 0), senseRoll:hash.readUInt32LE(16+4*phase) % 100} : {};
  return { kind, seed, variant, target, sequence, tolerance, timeLimitMs, assist, ...senses, ...(recipe ? {recipe} : {}), ...(mix ? {mix} : {}), ...(brew?{brew}:{}) };
}

export function judgeStep(challenge: Challenge, inputs: unknown, elapsed: number, resist: number, livePan=false) {
  const { kind, target, tolerance, sequence } = challenge;
  if(challenge.recipe?.serving)return judgeSeats(challenge.recipe.serving.seats,sequence,challenge.parts!,inputs);
  if(challenge.balance)return judgeTray(challenge.balance,inputs);
  if(challenge.conversation)return judgeConversation(challenge.conversation,target,sequence[1]!,inputs,elapsed,challenge.timeLimitMs,sequence.slice(3));
  if(challenge.turnover)return judgeTurnover(challenge,inputs);
  if(challenge.seating){
    const {guests,table}=challenge.seating;
    const choice=readSeating(challenge.seating,inputs);
    if(challenge.timeLimitMs && elapsed>challenge.timeLimitMs)return missedStep(40,"Time expired",resist);
    return {success:true,modifier:8,softened:false,outcome:`${guests} seated at ${choice?.table??table}`};
  }
  if (challenge.service) return judgeService(challenge,inputs,elapsed,resist);
  if (isCleaning(kind)) return judgeCleaning(challenge, inputs, elapsed);
  if (kind==="prep") return judgeSlicing(challenge, inputs, elapsed, resist);
  if (kind==="inspect" || kind==="tray") return judgeAssembly(challenge,inputs,elapsed,resist);
  const hold = kind === "pour" || kind === "sear";
  const withTurn=kind==="sear" && Array.isArray(inputs) && (inputs.length===2 || (inputs.length===3 && livePan));
  const length = withTurn ? inputs.length : sequence.length || 1;
  const sorting=kind==="rack" || kind==="trash" || kind==="restock";
  const limit = hold ? 5000 : sequence.length && !sorting ? 4 : kind==="order" && challenge.recipe?.options ? challenge.recipe.options.length-1:2;
  if (!Array.isArray(inputs) || inputs.length !== length ||
      [...inputs].some(value => !Number.isInteger(value) || value < 0 || value > limit)) {
    throw new ApiError(400, `Send ${length} whole input value(s) from 0 to ${limit}.`);
  }
  let penalty = 0;
  let outcome = "Correct";
  const part=challenge.mix?.parts[challenge.recipe!.phase];
  const duration=part?inputs.at(-1):inputs[0];
  if(withTurn && challenge.recipe?.action==="baste" && inputs[1]>4)throw new ApiError(400,"Use zero to four butter strokes.");
  if(withTurn && inputs[1]>180)throw new ApiError(400,"Invalid turn gesture.");
  if(part && inputs[0]>=challenge.mix!.slots.length)throw new ApiError(400,"Choose a bottle on this rack.");
  const brew=challenge.brew;
  if(brew){
    if(inputs[1]<75 || inputs[1]>100 || (brew.method==="coffee" && inputs[2]>100))
      throw new ApiError(400,"Invalid brewer setting.");
    if(brew.method==="tea" && inputs[2]+duration>elapsed+250)
      throw new ApiError(400,"Infusion and fill exceed elapsed time.");
  }
  // Live heat is computed on the host. A short rivalry deadline can increase
  // the heat faster than one unit per ms. Only reported holds need this cap.
  if ((kind==="pour" || (kind==="sear" && !livePan)) && duration > elapsed + 250)
    throw new ApiError(400, "Hold duration exceeds elapsed time.");
  if (challenge.timeLimitMs > 0 && elapsed > challenge.timeLimitMs) {
    penalty = 40;
    outcome = "Time expired";
  } else if (part && inputs[0]!==sequence[0]){
    penalty=45;
    outcome=`Wrong bottle · Needed ${part.ml} ml of ${part.label}`;
  } else if (kind==="sear" && challenge.recipe?.action==="grill" && challenge.targetTempF) {
    return grillFit(challenge,duration,inputs[2]??1);
  } else if (hold) {
    const gap = Math.abs(duration - target);
    if (gap > tolerance) {
      penalty = Math.min(58, 22 + Math.floor((gap - tolerance) / 16));
      outcome = kind === "sear" ? (duration < target ? "Too pale" : "Overdone")
        : part ? `${part.label} · ${Math.round(gap/part.msPerMl)} ml ${duration<target?"short":"over"}`
        : `${gap} ms ${duration < target ? "early" : "late"}`;
    } else outcome = part ? `${part.label} · On target` : "On target";
    if(brew){
      const heat=inputs[1]-brew.temperatureC;
      const force=inputs[2]-sequence[2]!;
      const tea=brew.method==="tea";
      const miss=Math.abs(force)-(tea?tolerance:8);
      if(Math.abs(heat)>2){
        penalty+=14+Math.abs(heat);
        outcome=heat>0?"Water too hot":"Water too cool";
      }
      if(miss>0){
        penalty+=18+Math.floor(miss/(tea?40:2));
        outcome=tea?(force>0?"Tea steeped too long":"Tea too weak"):(force>0?"Grounds overpacked":"Grounds too loose");
      }
      penalty=Math.min(58,penalty);
    }
  } else if (sequence.length) {
    const errors = sequence.filter((index, i) => inputs[i] !== index).length;
    if(kind==="restock"){
      if(errors)throw new ApiError(409,"Match the soap, paper and towels to their dispensers.");
      return {success:true,modifier:8,softened:false,outcome:"Dispensers refilled"};
    }
    if (errors) {
      penalty = 24 + Math.round(30 * errors / length);
      outcome = `${length - errors} of ${length} ${sorting?"sorted correctly":"in order"}`;
    } else outcome = sorting?"All sorted":"Perfect order";
  } else if (inputs[0] !== target) {
    penalty = 40;
    outcome = kind==="maintenance"?"Wrong replacement part":"Wrong choice";
    const recipe=challenge.recipe;
    if(recipe && kind==="order")outcome="Guest wanted "+recipe.options?.[target];
  }
  if(kind==="sear" && !penalty){
    const angle=withTurn?inputs[1]:0;
    if(challenge.recipe?.action==="baste"){
      const loss=Math.round(14*Math.abs(angle-3)/3);
      return {success:true,modifier:8-loss,softened:false,outcome:angle===3?"Butter basted · On target":`${angle} of 3 butter strokes`};
    }
    if(challenge.recipe?.action==="onion"){
      const loss=Math.round(14*Math.max(0,164-angle)/164);
      return {success:true,modifier:8-loss,softened:false,outcome:angle>=164?"Caramelized · On target":"Needs more stirring"};
    }
    return {success:true,modifier:8,softened:false,outcome:"On target"};
  }
  if (!penalty) return { success: true, modifier: 8, softened: false, outcome };
  return missedStep(penalty,outcome,resist);
}
