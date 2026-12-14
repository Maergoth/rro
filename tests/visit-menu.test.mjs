import test from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {setMenu} from "../dist/server/menu.js";
import {audience} from "../dist/server/menu-demand.js";
import {catalog} from "../dist/server/menu-board.js";
import {visitMenu,chooseCourse} from "../dist/server/visit-menu.js";
import {newPreferences,applyPreferences} from "../dist/server/table-conversation.js";
import {visualChallenge} from "../dist/server/visual-tasks.js";
import {recipeForClient} from "../dist/server/perception.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer} from "./visual-inputs.mjs";

const reg=loadContent();
function venue(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,1,14,16)});
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account}=signup(db,reg,{username:"Dinner",displayName:"Dinner",email:"diner@example.invalid",password:randomUUID()});
  const id=foundRestaurant(db,reg,account,{name:"The Garden",regionId:"us-mid-atlantic",finance:true}).id;
  const save=(options={})=>setMenu(db,id,account.characterId,{mains:["house","special"],bulk:true,
    drinks:["soda"],sides:["fries","potatoes"],starters:["garden"],desserts:[],pricing:"premium",
    variations:{house:"chicken-club",potatoes:"baked-potato",soda:"coffee"},
    prices:{house:387,special:750,soda:210,garden:550},...options});
  const board=save(),menu=visitMenu(db,id,reg);
  return {board,menu,id,db,save,account};
}

const steak={course:"main",id:"special",temperature:"medium-rare",modifiers:["garlic-butter"],
  side:"baked-potato",sideModifiers:["butter","sour-cream","chives"]};

test("Menu honors the posted recipes, active courses, regional price and owner's edits",t=>{
  const {db,id,menu,save}=venue(t);
  assert.deepEqual(menu,visitMenu(db,id));
  assert.deepEqual(menu.map(x=>x.id),["coffee","garden","chicken-club","special","fries","baked-potato"]);
  assert.ok(menu.every(x=>x.description && !x.description.includes("undefined")));
  const chosen=chooseCourse(menu,{...steak,priceCents:1,label:"Injected",slot:"house"});
  assert.equal(chosen.priceCents,audience(db,id,reg).base+300+750);
  assert.equal(chosen.bandCents,300);
  assert.equal(chosen.supplementCents,750);
  assert.equal(chosen.label,"Butter-basted steak");
  assert.equal(chosen.slot,"special");
  assert.equal(chosen.sideSlot,"potatoes");
  assert.equal(chosen.sideLabel,"Baked potato");
  assert.deepEqual(chosen.sideModifierLabels,["Butter","Sour cream","Chives"]);
  assert.equal(chooseCourse(menu,{course:"drink",id:"coffee"}).priceCents,210);
  assert.equal(chooseCourse(menu,{course:"starter",id:"garden"}).priceCents,550);
  assert.equal(chooseCourse(menu,{course:"side",id:"baked-potato"}).priceCents,0);
  save({variations:{special:"ribeye"},prices:{special:330}});
  assert.throws(()=>chooseCourse(visitMenu(db,id,reg),steak),{status:409});
  assert.equal(chooseCourse(menu,steak).priceCents,chosen.priceCents);
});

test("Reject hidden recipes, wrong courses, impossible temperatures and invalid topping combinations",t=>{
  const {menu}=venue(t);
  for(const input of [{course:"dessert",id:"cake"},{course:"drink",id:"soda"},{course:"main",id:"coffee"},
      {...steak,temperature:"frozen"},{...steak,id:"chicken-club"},{...steak,side:"vegetables"},
      {...steak,sideModifiers:["butter","butter"]},{...steak,sideModifiers:["chives","butter","sour-cream","chili"]},
      {...steak,modifiers:["sugar"]},{...steak,modifiers:"sugar"},{...steak,sideModifiers:["garlic-butter"]},
      {course:"drink",id:"coffee",side:"fries"},{course:"side",id:"fries",temperature:"rare"}])
    assert.throws(()=>chooseCourse(menu,input));
  const club=chooseCourse(menu,{course:"main",id:"chicken-club"});
  assert.equal(club.temperature,"");
  assert.equal(club.side,"fries");
  assert.deepEqual(chooseCourse(menu,{...steak,modifiers:["sour-cream"],sideModifiers:[]}).sideModifiers,["sour-cream"]);
});

test("Each catalog item works in the slot advertised to the diner",t=>{
  const {db,id,save}=venue(t);
  for(const row of catalog){
    save({mains:["house","special","tasting"],drinks:["soda","lime","orange","berry","sunset"],
      starters:["garden","tomato"],sides:["fries","vegetables","potatoes","salad"],desserts:["sundae","cake"],
      variations:{[row.base]:row.id},prices:{}});
    const menu=visitMenu(db,id,reg);
    const item=menu.find(i=>i.id===row.id);
    assert.ok(item?.description && !item.description.includes("undefined"),row.id);
    const quote=chooseCourse(menu,{course:row.kind,id:row.id,modifiers:row.toppingIds.slice(0,row.maxToppings)});
    assert.equal(quote.slot,row.base);
    assert.equal(quote.temperature,row.defaultTemperatureId??"");
    // The standalone directory includes potential side supplements. The
    // current playable board includes one side in every main.
    const price=row.kind==="side"?0:row.priceCents+(row.kind==="main"?audience(db,id,reg).base+300:0);
    assert.equal(quote.priceCents,price,row.id);
  }
});

function ticket(person,activity,phase=0,details={}){
  const context={menuId:"special",drinkId:"soda",offeredMains:["house","special"],offeredDrinks:["soda"],quantity:1,course:1,...details};
  applyPreferences(context,activity,JSON.stringify(person));
  const trial=visualChallenge({activity_id:activity,owner_role_id:activity.split("-")[0],
    party_id:"party",id:"task/"+activity,phase_index:phase},context);
  return {context,trial};
}

test("Only the visitor's tray uses their spoken finish and side. The pan, prep and pass retain the same request",t=>{
  const {board,menu}=venue(t);
  const choice=chooseCourse(menu,steak);
  const guest={...newPreferences("party","T1",board.sides,true,3),playerChoice:choice,board,
    trays:[{menuId:"special",places:[{index:0,side:"potatoes"}]},{menuId:"special",places:[{index:1,side:"fries"}]}]};
  const order=ticket(guest,"server-seat-order");
  assert.equal(order.context.servingRequest,undefined);
  assert.equal(order.trial.conversation.speaker.seat,1);
  assert.match(order.trial.conversation.line,/medium rare, garlic butter/i);
  assert.equal(order.trial.conversation.modifiers[order.trial.sequence[1]],"Medium rare, Garlic butter");
  const side=ticket(guest,"server-seat-order",1);
  assert.match(side.trial.conversation.line,/baked potato, butter, sour cream, chives/i);
  const other=ticket(guest,"server-seat-order",0,{dinnerTray:2});
  assert.equal(other.trial.conversation.speaker.seat,2);
  assert.equal(other.trial.conversation.prompt,"How many plates?");
  const details={temperature:"Medium rare",modifiers:["Garlic butter"],sideModifiers:["Butter","Sour cream","Chives"]};
  for(const activity of ["cook-knife-prep","cook-heat-control","chef-plate-inspection","server-delivery-seat-match"]){
    const {context,trial}=ticket(guest,activity,0,{dinnerTray:1,thicknessPct:6});
    assert.deepEqual(context.servingRequest,details);
    assert.deepEqual(trial.recipe.servingRequest,details);
    if(activity==="cook-heat-control"){
      assert.equal(trial.recipe.portion.doneness,"Medium rare");
      assert.equal(trial.recipe.portion.baseSeconds,422.4);
      assert.equal(trial.recipe.portion.thicknessPct,6);
    }
    if(activity==="server-delivery-seat-match")assert.deepEqual(context.seatPlan.targets,[1]);
    const other=ticket(guest,activity,0,{dinnerTray:2});
    assert.equal(other.context.servingRequest,undefined);
    assert.equal(other.context.orderSide,"Fries");
  }
});

test("Single diner coffee temperature reaches the server, bartender and delivery station",t=>{
  const {board,menu}=venue(t);
  const coffee=chooseCourse(menu,{course:"drink",id:"coffee",temperature:"hot",modifiers:["sugar"]});
  const guest={...newPreferences("party","T1",board.sides,true,1),playerChoice:coffee,board,plan:{}};
  const {trial}=ticket(guest,"server-contextual-greeting",1);
  assert.match(trial.conversation.line,/coffee, hot, sugar/i);
  const bar=ticket(guest,"server-beverage-discovery");
  assert.equal(bar.context.deliverGlass,true);
  assert.equal(bar.trial.recipe.servingRequest.temperature,"Hot");
  assert.deepEqual(bar.trial.recipe.servingRequest.modifiers,["Sugar"]);
  const publicDrink=recipeForClient(bar.trial).recipe;
  assert.deepEqual(publicDrink.servingRequest,bar.trial.recipe.servingRequest);
  assert.equal(publicDrink.side,undefined);
  const pickup=ticket(guest,"server-delivery-seat-match",0,{drinkOnly:true});
  assert.deepEqual(pickup.context.seatPlan.targets,[1]);
});

test("Live guest order reaches the crew in the right sequence and sets the actual pan time",t=>{
  const {id,db,account,menu}=venue(t);
  const live=new ServiceAfterPrep(db,reg,10,5,false,true);
  const guest=signup(db,reg,{username:"Seated",displayName:"Seated",email:"guest@example.invalid",password:randomUUID()}).account;
  db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
    SELECT ?,?,id,region_id,'server',? FROM restaurants WHERE is_npc=1 AND region_id=? LIMIT 1`)
    .run(randomUUID(),guest.characterId,Date.now(),"us-mid-atlantic");
  const shiftId=live.openShift(id,account).id;
  live.join(account,shiftId,{kind:"employee",roleId:"server"});
  const {partyId}=live.join(guest,shiftId,{kind:"guest",partySize:1,dineIn:true});
  const view=who=>live.view(live.snapshot(shiftId),who.characterId);
  const visit=()=>view(guest).visit;
  const send=(who,type,payload)=>live.handleCommand(who,{id:randomUUID(),type,shiftId,payload});
  const order=options=>send(guest,"guest.course",{partyId,revision:visit().revision,...options});
  const current=()=>view(account).tasks.find(task=>task.partyId===partyId && !task.context.prebus);
  const play=activity=>{
    const task=current();
    assert.equal(task?.activityId,activity);
    if(!task.claimedByCharacterId)send(account,"task.claim",{taskId:task.id,visual:true});
    const row=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(task.id);
    const challenge=visualChallenge(row,JSON.parse(row.context_json));
    if(challenge.kind==="pour")t.mock.timers.tick(challenge.target);
    send(account,"task.action",{taskId:task.id,phase:row.phase_index,inputs:visualAnswer(challenge)});
    return challenge;
  };
  const balance=visit().balance;
  play("host-busser-arrival-dialogue");
  assert.equal(visit().stage,"drink");
  order({course:"drink",id:"coffee",temperature:"hot",modifiers:["sugar"]});
  assert.equal(current().context.drinkLabel,undefined);
  play("server-contextual-greeting");
  assert.match(play("server-contextual-greeting").conversation.line,/coffee, hot, sugar/i);
  assert.equal(current().context.drinkLabel,"House coffee");
  play("server-beverage-discovery");
  assert.equal(visit().stage,"waiting");
  play("server-delivery-seat-match");
  assert.equal(visit().stage,"starter");
  order({skip:true});
  assert.equal(visit().stage,"main");
  order(steak);
  const price=210+chooseCourse(menu,steak).priceCents;
  assert.equal(visit().balance,balance-price);
  assert.equal(visit().total,price);
  assert.equal(current().context.servingRequest,undefined);
  assert.match(play("server-seat-order").conversation.line,/medium rare, garlic butter/i);
  assert.match(play("server-seat-order").conversation.line,/baked potato, butter, sour cream, chives/i);
  if(current()?.activityId==="cook-knife-prep")play("cook-knife-prep");
  const heat=current();
  assert.equal(heat.activityId,"cook-heat-control");
  const pan={taskId:heat.id,phase:0};
  const claim=send(account,"task.claim",{taskId:heat.id,visual:true});
  assert.equal(claim.challenge.recipe.portion.doneness,"Medium rare");
  assert.deepEqual(claim.challenge.recipe.servingRequest.sideModifiers,["Butter","Sour cream","Chives"]);
  const start=send(account,"kitchen.start",{...pan,thicknessPct:0});
  assert.equal(Math.round(start.panScale*claim.challenge.target),422400);
});
