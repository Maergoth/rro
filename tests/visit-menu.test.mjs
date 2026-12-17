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
import {newPreferences,applyPreferences,planTopping} from "../dist/server/table-conversation.js";
import {visualChallenge,phaseCount} from "../dist/server/visual-tasks.js";
import {produce,storeIngredient} from "../dist/server/pantry.js";
import {servicePass} from "../dist/server/service-pass.js";
import {compose,selection} from "../tools/menu/order.mjs";
import {buildSpeech} from "../tools/menu/speech.mjs";
import {readFileSync} from "node:fs";
import {recipeForClient} from "../dist/server/perception.js";
import {ServiceAfterPrep} from "./serving.mjs";
import {visualAnswer,pourTime} from "./visual-inputs.mjs";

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
  assert.equal(chosen.priceCents,audience(db,id,reg).base+300+750+100);
  assert.equal(chosen.bandCents,300);
  assert.equal(chosen.supplementCents,850);
  assert.equal(chosen.modifierCents,100);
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
    const extras=row.toppingIds.slice(0,row.maxToppings).reduce((sum,key)=>sum+item.modifierPrices[key],0);
    assert.equal(quote.priceCents,price+extras,row.id);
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
  assert.equal(other.trial.conversation.prompt,"How would they like it cooked?");
  assert.doesNotMatch(other.trial.conversation.line,/one plate|two plates/i);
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

test("Cold starters come as prepared, with toppings but no temperature request",t=>{
  const {db,id,save}=venue(t);
  const data=JSON.parse(readFileSync("packages/game-data/menu/catalog.json","utf8"));
  const speech=buildSpeech(data.items,data.toppings);
  const starters=data.items.filter(row=>row.kind==="starter" && row.base==="garden");
  assert.ok(starters.some(row=>row.id==="caprese"));
  for(const row of starters){
    assert.deepEqual(row.temperatureIds,[],row.id);
    const order=compose(data,speech,{starter:selection(row)},"m1");
    assert.ok(!order.phrases.some(p=>p.id.startsWith("temperature.")),row.id);
  }
  const board=save({variations:{garden:"caprese"}});
  const menu=visitMenu(db,id,reg);
  const starter={id:"caprese",course:"starter"};
  for(const temperature of ["chilled","ambient"])assert.throws(()=>chooseCourse(menu,{...starter,temperature}),{status:400});
  const choice=chooseCourse(menu,{...starter,modifiers:["olive-oil"]});
  assert.equal(choice.temperatureLabel,"");
  const guest={...newPreferences("party","T1",board.sides,false,1),board,plan:{starter:"garden",starters:["garden"]}};
  for(const person of [guest,{...guest,playerChoice:choice}]){
    const {conversation}=ticket(person,"server-seat-order",0,{part:"starter",item:"garden"}).trial;
    assert.match(conversation.line,/tomato and mozzarella/i);
    assert.doesNotMatch(conversation.line,/chilled|room temperature/i);
    if(person.playerChoice)assert.match(conversation.line,/olive oil/i);
    else assert.deepEqual(conversation.modifiers,[]);
  }
});

test("Drink and dessert temperature choices match their recipe, and frozen visit menus keep their original choices",t=>{
  const {menu}=venue(t);
  for(const item of catalog){
    if(item.kind==="drink"){
      const brewed=["coffee","black-tea","mint-tea","latte","mocha"].includes(item.id);
      const hot=["espresso","hot-cocoa"].includes(item.id);
      assert.deepEqual(item.temperatureIds,brewed?["hot","cold"]:hot?["hot"]:["cold"],item.id);
      assert.equal(!!item.askTemperature,["black-tea","mint-tea"].includes(item.id),item.id);
    }
    if(item.kind==="dessert")assert.ok(!item.temperatureIds.includes("ambient"),item.id);
  }
  const order={course:"drink",id:"coffee",temperature:"warm"};
  assert.throws(()=>chooseCourse(menu,order),{status:400});
  const earlier=menu.map(m=>m.id==="coffee"?{...m,temperatures:["warm"],temperatureLabels:{warm:"Warm"}}:m);
  assert.equal(chooseCourse(earlier,order).temperatureLabel,"Warm");
});

test("One choice per guest, brewed tea calls out its temperature and ordinary drinks use the house default",t=>{
  const {board,menu,id,db,save}=venue(t);
  const data=JSON.parse(readFileSync("packages/game-data/menu/catalog.json","utf8"));
  const speech=buildSpeech(data.items,data.toppings);
  const say=(id,temperature)=>compose(data,speech,{drink:{id,temperature}},"m1").text;
  assert.throws(()=>compose(data,speech,{main:{id:"house",quantity:2}},"m1"),/Invalid modifier/);
  assert.throws(()=>chooseCourse(menu,{...steak,quantity:2}),{status:400});
  assert.equal(chooseCourse(menu,{id:"coffee",course:"drink"}).temperature,"hot");
  for(const drink of ["coffee","latte","mocha","espresso","hot-cocoa","soda","iced-tea"]){
    assert.doesNotMatch(say(drink),/\b(hot|cold)\b/i);
  }
  for(const drink of ["coffee","latte","mocha"])assert.match(say(drink,"cold"),/\bcold\b/i);
  for(const drink of ["black-tea","mint-tea"]){
    assert.match(say(drink),/tea, hot/i);
    assert.match(say(drink,"cold"),/tea, cold/i);
  }
  const teaBoard=save({variations:{...board.variations,soda:"black-tea"}});
  const teaMenu=visitMenu(db,id,reg);
  assert.equal(teaMenu.find(x=>x.id==="black-tea").askTemperature,true);
  for(const [active,item,options] of [[teaBoard,"black-tea",teaMenu],[board,"coffee",menu]]){
    const variants=new Set();
    for(let i=0;i<64;i++){
      const guest={...newPreferences("party-"+i,"T1",board.sides,true,2),board:active,plan:{}};
      if(i<2)guest.playerChoice=chooseCourse(options,{id:item,course:"drink",temperature:i?"cold":"hot"});
      const {trial}=ticket(guest,"server-contextual-greeting",1);
      const bar=ticket(guest,"server-beverage-discovery");
      const temp=bar.context.servingDetails.temperature;
      assert.equal(temp,ticket(guest,"server-delivery-seat-match",0,{drinkOnly:true}).context.servingDetails.temperature);
      if(i<2)assert.equal(temp,guest.playerChoice.temperature);
      else variants.add(temp);
      if(temp==="hot" && item==="coffee"){
        assert.doesNotMatch(trial.conversation.line,/\b(hot|cold)\b/i);
        assert.deepEqual(trial.conversation.modifiers,[]);
      }else{
        assert.ok(trial.conversation.line.includes(", "+temp));
        assert.equal(trial.conversation.modifiers[trial.sequence[1]].toLowerCase(),temp);
      }
    }
    assert.deepEqual(variants,new Set(["hot","cold"]));
  }
});

test("A burger omission is spoken separately from additions and never raises the price or ingredient cost",()=>{
  const data=JSON.parse(readFileSync("packages/game-data/menu/catalog.json","utf8"));
  const speech=buildSpeech(data.items,data.toppings);
  for(const row of data.items)assert.equal(row.toppingIds.includes("no-tomato"),row.family==="Burger",row.id);
  const burger=selection(data.items.find(x=>x.id==="house"));
  const say=toppings=>compose(data,speech,{main:{...burger,toppings}},"m1");
  assert.match(say(["no-tomato"]).text,/medium, no tomato, please/i);
  assert.match(say(["no-tomato","bacon"]).text,/with bacon, no tomato/i);
  assert.equal(say(["no-tomato"]).cents,say([]).cents);
  assert.equal(say(["no-tomato"]).cost,say([]).cost);
  assert.throws(()=>say(["no-tomato","no-tomato"]));
  assert.throws(()=>say(["no-tomato","extra-sliced-tomato"]));
  assert.throws(()=>say(["mushroom","side-mushroom"]));
  const mixed=say(["side-sliced-tomato","extra-cheddar"]);
  assert.match(mixed.text,/with extra cheddar, tomato on the side/i);
  assert.equal(mixed.cents,150);
  assert.equal(mixed.cost,say([]).cost+62+13);
});

test("One portion per topping per dish. Dressings, side charges and posted prices survive other menu edits",t=>{
  const {db,id,save}=venue(t);
  save({variations:{},sides:["fries","salad"]});
  const menu=visitMenu(db,id,reg);
  const burger={course:"main",id:"house",side:"salad"};
  const plain=chooseCourse(menu,burger);
  const descriptor=menu.find(t=>t.id==="house");
  assert.equal(descriptor.modifierBases["no-tomato"],"sliced-tomato");
  assert.equal(descriptor.modifierPortions["no-tomato"],"none");
  assert.equal(descriptor.modifierPortions["side-sliced-tomato"],"side");
  assert.equal(descriptor.modifierPortions.bacon,"normal");
  assert.equal(descriptor.modifierPrices["extra-bacon"],250);
  for(const [key,fee] of [["bacon",125],["extra-bacon",250],["side-bacon",125]]){
    const order=chooseCourse(menu,{...burger,modifiers:[key],sideModifiers:["side-ranch","extra-bacon"],modifierCents:-1000});
    assert.deepEqual(order.sideModifierLabels,["Ranch on the side","Extra bacon"]);
    assert.equal(order.priceCents,plain.priceCents+fee+250);
  }
  for(const modifiers of [["no-tomato","side-sliced-tomato"],["extra-sliced-tomato","side-sliced-tomato"],
    ["sliced-tomato"],["cheddar","extra-cheddar"],["extra-no-tomato"],["side-ranch","extra-ranch"]])
    assert.throws(()=>chooseCourse(menu,{...burger,modifiers}),{status:400});
  assert.throws(()=>chooseCourse(menu,{...burger,sideModifiers:["ranch","side-ranch"]}),{status:400});
  const old=menu.map(({modifierPrices,...item})=>item);
  assert.equal(chooseCourse(old,{...burger,modifiers:["bacon"]}).priceCents,plain.priceCents);
});

test("An NPC's budgeted portion request survives from conversation to the matching plate",t=>{
  const {save}=venue(t),board=save({variations:{},sides:["salad"],bulk:false});
  const seen=new Set();
  for(let i=0;i<800;i++){
    const guest={...newPreferences("diner"+i,"T1",board.sides,false,2),board,plan:{starter:"",dessert:"",refill:"",after:""}};
    planTopping(guest,"diner"+i,"house","soda",1,0);
    const choice=guest.npcChoice;
    if(!choice)continue;
    assert.equal(choice.modifierCents,0);
    if(choice.course!=="main")continue;
    const side=choice.sideModifiers.length>0;
    const line=ticket(guest,"server-seat-order",Number(side),{menuId:"house"}).trial;
    const label=[...choice.modifierLabels,...choice.sideModifierLabels][0];
    assert.ok(line.conversation.line.toLowerCase().includes(label.toLowerCase()),label);
    assert.ok(line.conversation.modifiers.length<=5);
    const pass=ticket(guest,"chef-plate-inspection",0,{menuId:"house"}).context;
    assert.deepEqual(pass.servingDetails.modifiers,choice.modifiers);
    assert.deepEqual(pass.servingDetails.sideModifiers,choice.sideModifiers);
    if(label.startsWith("Extra "))seen.add("extra");
    if(label.endsWith(" on the side"))seen.add("side");
  }
  assert.deepEqual(seen,new Set(["extra","side"]));
});

test("Only the burger diner who declines tomato skips the finishing slice",t=>{
  const {db,id,save}=venue(t);
  const board=save({variations:{house:"smash"}});
  const menu=visitMenu(db,id,reg);
  const burger={course:"main",id:"smash",modifiers:["no-tomato"]};
  const choice=chooseCourse(menu,burger);
  assert.equal(choice.priceCents,chooseCourse(menu,{course:"main",id:"smash"}).priceCents);
  assert.throws(()=>chooseCourse(menu,{...burger,id:"special"}));
  assert.throws(()=>chooseCourse(menu,{...burger,modifiers:[],sideModifiers:["no-tomato"]}));
  const guest={...newPreferences("party","T1",board.sides,false,2),playerChoice:choice,board,
    trays:[0,1].map(index=>({menuId:"house",places:[{index,side:"fries"}]}))};
  const order=ticket(guest,"server-seat-order").trial.conversation;
  assert.match(order.line,/no tomato/i);
  assert.equal(order.artIds[order.ids.indexOf("house")],"smash");
  for(const dinnerTray of [1,2]){
    const {context,trial}=ticket(guest,"chef-plate-inspection",1,{dinnerTray});
    assert.equal(!!trial.recipe.omitTomato,dinnerTray===1);
    assert.equal(trial.recipe.layout.finish,dinnerTray===1?"":"Tomato");
    assert.equal(trial.parts[0].kind,"side");
    assert.equal(phaseCount({activity_id:"chef-plate-inspection",owner_role_id:"chef",phase_index:1},context),dinnerTray===1?2:3);
    assert.equal(trial.recipe.phaseCounts.inspect,dinnerTray===1?2:3);
    const tray=ticket(guest,"server-delivery-seat-match",0,{dinnerTray,recook:true});
    assert.equal(!!tray.trial.recipe.omitTomato,dinnerTray===1);
  }
});

test("Single diner coffee temperature reaches the server, bartender and delivery station",t=>{
  const {board,menu}=venue(t);
  const coffee=chooseCourse(menu,{course:"drink",id:"coffee",temperature:"cold",modifiers:["sugar"]});
  const guest={...newPreferences("party","T1",board.sides,true,1),playerChoice:coffee,board,plan:{}};
  const {trial}=ticket(guest,"server-contextual-greeting",1);
  assert.match(trial.conversation.line,/coffee, cold, sugar/i);
  assert.equal(trial.conversation.artIds[trial.conversation.ids.indexOf("soda")],"coffee");
  const bar=ticket(guest,"server-beverage-discovery");
  assert.equal(bar.context.deliverGlass,true);
  assert.deepEqual(bar.context.servingDetails,{course:"drink",id:"coffee",slot:"soda",temperature:"cold",modifiers:["sugar"],
    side:"",sideSlot:"",sideModifiers:[]});
  assert.equal(bar.trial.recipe.servingRequest.temperature,"Cold");
  assert.deepEqual(bar.trial.recipe.servingRequest.modifiers,["Sugar"]);
  const publicDrink=recipeForClient(bar.trial).recipe;
  assert.deepEqual(publicDrink.servingRequest,bar.trial.recipe.servingRequest);
  assert.equal(publicDrink.side,undefined);
  const pickup=ticket(guest,"server-delivery-seat-match",0,{drinkOnly:true});
  assert.deepEqual(pickup.context.seatPlan.targets,[1]);
});

for(const omit of ["","no-tomato","side-sliced-tomato","extra-sliced-tomato"])test(omit?"A live "+omit+" request uses the right stock on the original and remake":
  "Live guest order reaches the crew in the right sequence and sets the actual pan time",t=>{
  const {id,db,account,menu,save}=venue(t);
  if(omit)save({variations:{soda:"coffee"}});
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
    if(challenge.kind==="pour")t.mock.timers.tick(pourTime(challenge));
    send(account,"task.action",{taskId:task.id,phase:row.phase_index,inputs:visualAnswer(challenge)});
    return challenge;
  };
  const balance=visit().balance;
  play("host-busser-arrival-dialogue");
  assert.equal(visit().stage,"drink");
  order({course:"drink",id:"coffee",modifiers:["sugar"]});
  assert.equal(current().context.drinkLabel,undefined);
  assert.equal(current().context.servingDetails,undefined);
  play("server-contextual-greeting");
  assert.match(play("server-contextual-greeting").conversation.line,
    /coffee(?:, | with (?:a little )?| and add |[.?] could you add )sugar\b/i);
  assert.equal(current().context.drinkLabel,"House coffee");
  play("server-beverage-discovery");
  assert.equal(visit().stage,"waiting");
  play("server-delivery-seat-match");
  assert.equal(visit().stage,"starter");
  order({skip:true});
  assert.equal(visit().stage,"main");
  if(omit){
    const needed=omit==="no-tomato"?0:omit==="side-sliced-tomato"?1:2;
    storeIngredient(db,id,null,produce.find(p=>p.ingredient==="tomato"),0,5,Date.now());
    const slices=()=>db.prepare("SELECT SUM(quantity) n FROM ingredient_lots WHERE restaurant_id=? AND ingredient='tomato' AND expires_at IS NOT NULL").get(id).n;
    assert.equal(slices(),5);
    order({course:"main",id:"house",modifiers:[omit,"extra-cheddar"]});
    assert.equal(current().context.servingDetails,undefined);
    assert.match(play("server-seat-order").conversation.line,/tomato.*extra cheddar/i);
    play("server-seat-order");
    assert.equal(current().activityId,"cook-heat-control");
    assert.equal(!!current().context.omitTomato,needed!==2);
    assert.equal(current().context.orderCents,387+150);
    assert.equal(slices(),5-needed);
    const heat=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(current().id);
    db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),heat.id);
    const row=servicePass(db,shiftId).find(o=>o.partyId===partyId);
    assert.equal(!!row.omitTomato,needed!==2);
    assert.deepEqual(row.servingDetails.modifiers,[omit,"extra-cheddar"]);
    assert.equal(row.servingDetails.priceCents,undefined);
    live.remake(heat,JSON.parse(heat.context_json),[1],0);
    assert.equal(current().activityId,"cook-heat-control");
    assert.equal(current().context.recook,true);
    assert.equal(current().context.orderCents,0);
    assert.equal(!!current().context.omitTomato,needed!==2);
    assert.equal(slices(),5-2*needed);
    return;
  }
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
