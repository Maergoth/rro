import {randomUUID} from "node:crypto";
import {transaction} from "./database.js";
import {training} from "./training.js";
import {requireFit} from "./vitals.js";
import {ranks} from "./mastery.js";
import {kitchenRank} from "./perception.js";
import {challengeKind, judgeStep, phaseCount, visualChallenge, visualPerks} from "./visual-tasks.js";
import type {ContentRegistry} from "./content.js";
import {ApiError, type Database} from "./types.js";
import {matchPercent} from "./work-assessment.js";
import {courseDish,drinkById,restaurantMenu} from "./menu.js";
import {freeTables} from "./floor-visits.js";
import {carriedSide} from "./side-batches.js";
import {stockCarry} from "./drawers.js";
import {hands} from "./hygiene.js";
import {markWorkPoints,near,workStop} from "./floor-work.js";
import {getLayout} from "./layout-service.js";
import {restedXp,restedClaimed,rewardTraining} from "./rested-xp.js";
import {cancelCooking,finishCooking,grillOffer,practiceCapacity,startCooking} from "./practice-grill.js";
import {barIds,barRecipe,judgePour,type Recipe} from "./bar-stock.js";
import {tableParty} from "./seat-service.js";

// Training uses one actual dining table until the worker returns to service.
// A passing exercise can bank rested XP. Drills create no mock party,
// invoice, equipment wear, skill ranks or immediate character XP.
type Ticket = Parameters<typeof visualChallenge>[0];
const menuKinds=new Set(["order","tray","pour","prep","sear","inspect"]);
const barKinds=["draw","mix","blend"] as const;
type BarKind=typeof barKinds[number];

function barDrill(kind:BarKind,key:string) {
  const choices=barIds.map(id=>barRecipe(id)!).filter(r=>(r.blendMs?"blend":r.ingredients.length===1?"draw":"mix")===kind);
  const recipe=choices[parseInt(key.slice(0,4),16)%choices.length]!;
  return {kind,recipe};
}

// One practice example owns all three boards. Skip the live party,
// kitchen reservations, payments and tip paths entirely.
function tableRun(task:Ticket,menu:ReturnType<typeof restaurantMenu>){
  const seed=Buffer.from(task.id.replaceAll("-",""),"hex");
  const menuId=menu.mains[seed[0]!%menu.mains.length]!,drinkId=menu.drinks[seed[1]!%menu.drinks.length]!;
  const recipe=courseDish(menuId,1)!;
  const sides=menu.sideChoices.map(s=>s.label);
  const first=sides[seed[2]!%sides.length]??recipe.side;
  const {diners,positions,secondSide}=tableParty(seed,2,sides,first);
  const targets=[positions.main+1,positions.second+1,positions.drink+1];
  const details={menuId,drinkId,partySize:2,quantity:2,includeDrink:true,orderSide:first,secondSide,
    seatPlan:{seats:diners,targets,sides:[first,secondSide]},
    board:{variations:menu.variations,prices:menu.prices,dressings:menu.dressings}};
  const pickup=visualChallenge(task,details);
  const handoff=visualChallenge({...task,phase_index:1},details);
  const meal=menu.choices.find(m=>m.id===menuId)!;
  const cents=meal.cents??recipe.cents;
  const extra=drinkById(drinkId).cents;
  const payment=visualChallenge({...task,activity_id:"server-split-payment"},{
    menuId,partySize:2,checkCents:2*cents+extra,checkSeatCents:diners.map((_,i)=>cents+(i===positions.drink?extra:0)),splitAfter:[1]
  });
  // Use the same placement, handoff and split rules without counting
  // pickup and delivery time against the final receipt.
  payment.timeLimitMs=0;
  return [pickup,handoff,payment];
}
function scoreRun(steps:ReturnType<typeof tableRun>,inputs:unknown,elapsed:number){
  if(!Array.isArray(inputs) || inputs.length!==3)throw new ApiError(400,"Complete pickup, delivery and payment.");
  const stages=["Pickup","Delivery","Closing"];
  const grades=steps.map((step,i)=>judgeStep(step,inputs[i],elapsed,0));
  const missed=grades.findIndex(g=>!g.success || g.modifier<0);
  let outcome=missed===-1?"Both meals delivered and both checks settled.":stages[missed]+" · "+grades[missed]!.outcome;
  const handoff=grades[1]!;
  if(missed===1 && "servingCorrection" in handoff && handoff.servingCorrection){
    const {seats}=handoff.servingCorrection as {seats:number[]};
    const wrong=seats.findIndex((seat,i)=>inputs[1][i]!==seat);
    const item=steps[1]!.parts![wrong]!;
    outcome="Delivery · Match the "+item.kind+" to seat "+seats[wrong]+" on the ticket.";
  }
  return {success:missed===-1,modifier:missed===-1?8:-1,
    outcome,
    matchPercent:Math.round(grades.filter(g=>g.success && g.modifier>=0).length*100/3)};
}

function scoreDrink(recipe:Recipe,inputs:unknown,elapsed:number){
  if(!inputs || typeof inputs!=="object" || Array.isArray(inputs))throw new ApiError(400,"Finish the drink first.");
  const mix=inputs as Record<string,unknown>;
  const grade=judgePour(recipe,mix,elapsed);
  const success=grade.score>=85;
  const outcome=recipe.garnish!==mix.garnish?"Check the garnish.":
    Math.abs(recipe.blendMs-Number(mix.blendMs))>350?"Check the blend time.":
    grade.score<95?"Check the measures.":"Ready to serve.";
  return {success,modifier:success?1:-1,matchPercent:grade.score,outcome};
}

function rest(db:Database,id:string,shift:string){
  return {restedXp:restedXp(db,id),restedClaimed:restedClaimed(db,id,shift)};
}
function stepKey(role:unknown,challenge:ReturnType<typeof visualChallenge>|ReturnType<typeof barDrill>,phase:number,count:number){
  const recipe=challenge.recipe;
  return JSON.stringify([role,challenge.kind,recipe?.id,recipe && "drinkIndex" in recipe?recipe.drinkIndex:null,
    recipe && "course" in recipe?recipe.course:null,phase,count]);
}

function submit(db:Database,id:string,shift:string,body:Record<string,unknown>,now:number,changed:()=>void,limit:number){
  if(typeof body.example!=="string" || (body.inputs===undefined && body.startCooking!==true))
    throw new ApiError(400,"Finish an existing drill.");
  const entry=db.prepare(`SELECT role_id,sample_json,safety,result_json,training_id FROM practice_drills
    WHERE character_id=? AND service_shift_id=? AND example=?`).get(id,shift,body.example);
  if(!entry)throw new ApiError(404,"No such drill on this shift.");
  if(!entry.training_id)throw new ApiError(409,"That training session ended. Start a new drill.");
  const {challenge,wash,run,started,phaseCount:count}=JSON.parse(String(entry.sample_json));
  if(body.kind!==(run?"tableside":challenge.kind) || body.roleId!==entry.role_id)throw new ApiError(409,"Choose the current drill.");
  const sear=challenge.kind==="sear";
  const bar=barKinds.includes(challenge.kind);
  if(body.startCooking===true){
    if(!sear || body.inputs!==undefined)throw new ApiError(400,"Choose an unsubmitted grill step to start cooking.");
    if(entry.result_json)throw new ApiError(409,"This pan is finished. Start a new drill.");
    return startCooking(db,String(entry.training_id),body.example,challenge,now,limit);
  }
  if(entry.result_json)return JSON.parse(String(entry.result_json));
  const washed=wash?judgeStep(wash,body.strokes,now-started,0):null;
  const failedWash=washed && !washed.success;
  const verdict=run?scoreRun(run,body.inputs,now-started):bar?scoreDrink(challenge.recipe,body.inputs,now-started):
    failedWash?washed:sear?finishCooking(db,body.example,challenge,body.inputs,now,Number(entry.safety)):
    judgeStep(challenge,body.inputs,now-started,Number(entry.safety));
  let restedGranted=0;
  if(verdict.success && verdict.modifier>=0){
    // Grade any chosen stage for practice. Only the current exercise can
    // advance the expected stage. A miss leaves it available for retry.
    const phase=challenge.recipe?.phase??0;
    const key=(n:number)=>stepKey(entry.role_id,challenge,n,count);
    const complete=phase+1===count;
    const advanced=sear?
      db.prepare("UPDATE practice_pans SET next_step=? WHERE example=? AND qualified=1")
        .run(complete?null:key(phase+1),body.example):
      db.prepare(`UPDATE training_tables SET next_step=? WHERE id=? AND next_step=?
      AND ?=(SELECT example FROM practice_drills WHERE training_id=?
        AND example NOT IN (SELECT example FROM practice_pans WHERE training_id=practice_drills.training_id)
        ORDER BY rowid DESC LIMIT 1)`)
      .run(complete?null:key(phase+1),entry.training_id,key(phase),body.example,entry.training_id);
    if(complete && advanced.changes && !restedClaimed(db,id,shift)){
      restedGranted=rewardTraining(db,id,shift);
      changed();
    }
  }
  const result={...verdict,...(sear || bar || run?{}:{matchPercent:failedWash?matchPercent(wash,body.strokes,verdict):
    matchPercent(challenge,body.inputs,verdict)}),restedGranted,...rest(db,id,shift)};
  db.prepare("UPDATE practice_drills SET result_json=? WHERE example=?").run(JSON.stringify(result),body.example);
  return result;
}

export function practice(db:Database,reg:ContentRegistry,id:string,body:Record<string,unknown>,onChange?:(shift:string)=>void,walkToWork=false) {
  const shift=typeof body.shiftId==="string"?body.shiftId:"";
  let changed=false;
  const result=transaction(db,()=>{
    const update=()=>{
      db.prepare("UPDATE service_shifts SET version=version+1 WHERE id=?").run(shift);
      changed=true;
    };
    // Always permit a worker to free their own table, including retries
    // after a disconnect, a role switch or the start of closing time.
    if(body.leave===true){
      if(db.prepare("DELETE FROM training_tables WHERE service_shift_id=? AND character_id=?").run(shift,id).changes)update();
      return {left:true};
    }
    if(body.cancelCooking===true){
      cancelCooking(db,id,shift);
      return {cancelled:true};
    }
    return drill(db,reg,id,shift,body,update,walkToWork);
  });
  if(changed)onChange?.(shift);
  return result;
}

function drill(db:Database,reg:ContentRegistry,id:string,shift:string,body:Record<string,unknown>,changed:()=>void,walkToWork:boolean){
  const now=Date.now();
  const presence=db.prepare(`SELECT s.restaurant_id,p.role_id,p.position_x,p.position_y FROM shift_presences p
    JOIN service_shifts s ON s.id=p.service_shift_id JOIN restaurants r ON r.id=s.restaurant_id
    WHERE p.character_id=? AND p.service_shift_id=? AND p.kind='employee' AND p.left_at IS NULL
      AND s.state='open' AND s.opened_at<=? AND s.closes_at>? AND r.status='active'`).get(id,shift,now,now);
  if(!presence)throw new ApiError(403,"Clock in as an employee during open service to train.");
  if(body.kind!==undefined || body.inputs!==undefined || body.example!==undefined || body.startCooking===true)
    requireFit(db,shift,id,now);
  db.prepare("UPDATE shift_presences SET last_seen_at=? WHERE service_shift_id=? AND character_id=?").run(now,shift,id);
  const restaurantId=String(presence.restaurant_id);
  if(body.restaurantId!==undefined && body.restaurantId!==restaurantId)
    throw new ApiError(403,"Train at the restaurant where you are working.");
  const table=db.prepare("SELECT * FROM training_tables WHERE character_id=?").get(id);
  if(table && table.service_shift_id!==shift)throw new ApiError(409,"Stand up at your other table first.");
  if(body.sit!==undefined){
    if(carriedSide(db,shift,id))throw new ApiError(409,"Set down the side pan first.");
    if(hands(db,shift,id,now).washingUntil || stockCarry(db,shift,id) ||
      db.prepare(`SELECT 1 FROM floor_tools WHERE shift_id=? AND worker=?
        UNION ALL SELECT 1 FROM shift_bus_tubs WHERE shift_id=? AND character_id=? LIMIT 1`).get(shift,id,shift,id))
      throw new ApiError(409,"Finish washing or put down what you’re carrying before sitting down.");
    if(typeof body.sit!=="string" || !body.sit)throw new ApiError(400,"Choose an empty table.");
    if(table){
      if(table.object_id!==body.sit)throw new ApiError(409,"Stand up before moving to another table.");
      return {seated:true,tableLabel:table.table_label,tableObjectId:table.object_id};
    }
    if(db.prepare("SELECT 1 FROM service_tasks WHERE state='claimed' AND claimed_by_character_id=? LIMIT 1").get(id))
      throw new ApiError(409,"Finish or release your work before sitting down.");
    const layout=getLayout(db,reg,restaurantId,false);
    markWorkPoints(layout,reg);
    const seat=freeTables(db,shift,layout,reg.furnitureById).find(t=>t.tableObjectId===body.sit);
    if(!seat || !(layout.objects as {id:string;definitionId:string}[]).some(o=>o.id===body.sit && !o.definitionId.startsWith("bar-")))
      throw new ApiError(409,"Choose an empty dining table.");
    const stop=workStop(layout,reg,"order",{},0,body.sit);
    if(!stop || !near(presence,stop,layout))throw new ApiError(409,"Walk up to the table to sit down.");
    db.prepare("INSERT INTO training_tables(id,service_shift_id,character_id,object_id,table_label) VALUES(?,?,?,?,?)")
      .run(randomUUID(),shift,id,seat.tableObjectId,seat.label);
    changed();
    return {seated:true,tableLabel:seat.label,tableObjectId:seat.tableObjectId};
  }
  if(walkToWork && !table)throw new ApiError(409,"Sit down at an empty dining table to train.");
  const profile=training(db,reg,id);
  if (profile.starter) throw new ApiError(409,"Choose starting skills before practicing.");
  if(body.inputs!==undefined || body.example!==undefined || body.startCooking===true)
    return submit(db,id,shift,body,now,changed,body.startCooking===true?practiceCapacity(db,reg,restaurantId):0);
  const role=profile.roles.find(r=>r.id===(body.roleId??presence.role_id));
  if(!role)throw new ApiError(400,"Select a role.");
  const choices=new Map<string,Ticket>();
  for(const activity of reg.content.activities){
    if(activity.roleId==="bartender")continue;
    if(role.id==="manager"?!["host-busser","server","dishwasher","cook","chef"].includes(activity.roleId):activity.roleId!==role.id)continue;
    const ticket:Ticket={id:"",activity_id:activity.id,owner_role_id:activity.roleId as Ticket["owner_role_id"],phase_index:0};
    choices.set(challengeKind(ticket),ticket);
  }
  // Practice uses a self-contained well at the reserved table. It never
  // requests a real ticket, charges a guest or touches restaurant stock.
  if(role.id==="bartender" || role.id==="manager")for(const key of barKinds)
    choices.set(key,{id:"",activity_id:"bartender-"+key,owner_role_id:"bartender",phase_index:0});
  const menu=restaurantMenu(db,restaurantId);
  if(body.kind===undefined)return {kinds:[...choices.keys()],menu,restaurantId,shiftId:shift,...rest(db,id,shift),
    practiceBurners:practiceCapacity(db,reg,restaurantId),
    tableLabel:table?.service_shift_id===shift?table.table_label:null};
  if(db.prepare("SELECT 1 FROM service_tasks WHERE state='claimed' AND claimed_by_character_id=? LIMIT 1").get(id))
    throw new ApiError(409,"Finish or release your live work, including any pans, before training.");
  if(typeof body.kind!=="string")throw new ApiError(400,"Select a station for this role.");
  const task:Ticket|undefined=body.kind==="tableside" && role.id==="server"?
    {id:"",activity_id:"server-delivery-seat-match",owner_role_id:"server",phase_index:0}:choices.get(String(body.kind));
  if(!task) throw new ApiError(400,"Select a station for this role.");
  if(typeof body.requestId!=="string" || !body.requestId.trim() || body.requestId.length>128)
    throw new ApiError(400,"Provide a unique request ID for each drill.");
  const plateDrill=body.kind!=="order" && body.kind!=="pour";
  // An unnumbered tasting drill is the stand-alone steak. Its tray may
  // include a drink, unlike course two of a paired order.
  const requestedCourse=body.course??(body.menuId==="tasting" && plateDrill?null:1);
  // Retry the same cut in a one-step role exercise without converting it
  // into a whole menu recipe or carrying progress across practice modes.
  const practiceMain=body.practiceMainId;
  if(practiceMain!==undefined && (body.kind!=="sear" || body.menuId!==undefined ||
      body.drinkId!==undefined || body.course!==undefined || body.sideId!==undefined ||
      typeof practiceMain!=="string" || !menu.mains.includes(practiceMain)))
    throw new ApiError(400,"Choose a grill item on the current menu.");
  // Keep request keys from existing drills valid when no side was specified.
  const request=JSON.stringify([role.id,body.kind,body.menuId,body.drinkId,body.phase??0,requestedCourse,
    ...(body.sideId===undefined?[]:[body.sideId]),...(practiceMain===undefined?[]:[{practiceMain}])]);
  const existing=db.prepare(`SELECT request_json,sample_json,training_id FROM practice_drills
    WHERE character_id=? AND service_shift_id=? AND request_id=?`).get(id,shift,body.requestId);
  if(existing){
    if(!table || existing.training_id!==table.id)throw new ApiError(409,"That training session ended. Start a new drill.");
    if(existing.request_json!==request)throw new ApiError(409,"This request ID already started another drill.");
    return JSON.parse(String(existing.sample_json));
  }
  task.id=randomUUID();
  const perks=visualPerks(role);
  const selection:Record<string,unknown>={practice:true};
  // The role practice screen offers one station action, even if its
  // randomly illustrated drink would have several steps on the menu.
  let count=1;
  if(menuKinds.has(body.kind)) {
    if (body.menuId!==undefined || body.drinkId!==undefined) {
      if(typeof body.menuId!=="string" || !menu.mains.includes(body.menuId) ||
         typeof body.drinkId!=="string" || !menu.drinks.includes(body.drinkId))
        throw new ApiError(409,"The menu changed. Reopen Training to load the current menu.");
      selection.menuId=body.menuId;
      selection.drinkId=body.drinkId;
    } else {
      selection.menuId=practiceMain??menu.mains[task.id.charCodeAt(0)%menu.mains.length];
      selection.drinkId=menu.drinks[task.id.charCodeAt(1)%menu.drinks.length];
    }
    if(body.phase!==undefined) {
      if(body.phase!==0 && body.phase!==1 && body.phase!==2)throw new ApiError(400,"Choose a practice step.");
      task.phase_index=body.phase;
    }
    if(body.course!==undefined && body.course!==1 && !(body.course===2 && selection.menuId==="tasting" && menu.starters.includes("tomato")))
      throw new ApiError(400,"Select an available course.");
    selection.course=requestedCourse??1;
    // Order practice asks for the set by name. The kitchen rehearses
    // the particular plate the worker selected.
    selection.tomato=selection.menuId==="tasting" && menu.starters.includes("tomato") && body.course===1 && plateDrill;
    if(body.sideId!==undefined && (typeof body.sideId!=="string" || !menu.sides.includes(body.sideId)))
      throw new ApiError(409,"That side is no longer on the menu. Choose a side from today's menu.");
    if(!selection.tomato){
      selection.orderSide=menu.sideChoices.find(side=>side.id===body.sideId)?.label
        ??menu.choices.find(dish=>dish.id===selection.menuId)!.side;
      selection.offeredSides=menu.sides;
    }
    selection.board={variations:menu.variations,prices:menu.prices,dressings:menu.dressings};
    selection.offeredMains=menu.mains;
    selection.offeredDrinks=menu.drinks;
    selection.orderCents=body.kind==="pour"?drinkById(selection.drinkId).cents:
      body.kind==="order"?0:courseDish(selection.menuId,selection.course,selection.tomato)?.cents??0;
    if(body.menuId!==undefined)count=phaseCount({...task,phase_index:0},selection);
    if(task.phase_index>=count)
      throw new ApiError(400,"That recipe has no such step.");
  }
  const wash=body.kind==="rack"?visualChallenge(task,{...selection,...perks}):undefined;
  const bar=barKinds.find(k=>k===body.kind);
  const run=body.kind==="tableside"?tableRun(task,menu):undefined;
  const challenge=run?run[0]!:bar?barDrill(bar,task.id):
    visualChallenge(wash?{...task,phase_index:1}:task,{...selection,...perks,visualSenseRank:kitchenRank(ranks(db,id),role.id)});
  let held=table;
  if(!held){
    // Station-only simulations have no floor interaction. Live workers sat down above.
    const [seat]=freeTables(db,shift,getLayout(db,reg,restaurantId,false),reg.furnitureById).filter(t=>!t.tableObjectId.endsWith("/2"));
    if(!seat)throw new ApiError(409,"No free table for training. Try again when a table opens.");
    held={id:randomUUID(),object_id:seat.tableObjectId,table_label:seat.label};
    db.prepare(`INSERT INTO training_tables(id,service_shift_id,character_id,object_id,table_label)
      VALUES(?,?,?,?,?)`).run(held.id!,shift,id,seat.tableObjectId,seat.label);
    changed();
  }
  const sear=challenge.kind==="sear";
  if(!sear && task.phase_index===0)db.prepare("UPDATE training_tables SET next_step=? WHERE id=?")
    .run(stepKey(role.id,challenge,0,count),held.id!);
  const sample={example:task.id,started:now,challenge,...(run?{run}:{}),...(wash?{wash}:{}),phaseCount:count,tableLabel:held.table_label,
    tableObjectId:held.object_id,...rest(db,id,shift),
    ...(sear?{...grillOffer(challenge),practiceBurners:practiceCapacity(db,reg,restaurantId)}:{})};
  db.prepare(`INSERT INTO practice_drills
    (example,training_id,service_shift_id,character_id,request_id,request_json,role_id,sample_json,safety)
    VALUES(?,?,?,?,?,?,?,?,?)`).run(task.id,held.id!,shift,id,body.requestId,request,role.id,JSON.stringify(sample),perks.visualSafety);
  if(sear){
    // A second pan cannot invalidate the first. A pre-requested final
    // stage cannot become eligible retroactively while another pan cooks.
    const qualified=task.phase_index===0 || !!db.prepare("SELECT 1 FROM practice_pans WHERE training_id=? AND next_step=?")
      .get(held.id!,stepKey(role.id,challenge,task.phase_index,count));
    db.prepare("INSERT INTO practice_pans(example,training_id,qualified) VALUES(?,?,?)")
      .run(task.id,held.id!,Number(qualified));
  }
  return sample;
}
