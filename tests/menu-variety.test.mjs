import assert from "node:assert/strict";
import test from "node:test";
import {randomUUID} from "node:crypto";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {foundRestaurant} from "../dist/server/layout-service.js";
import {restaurantMenu,menuDraft,setMenu} from "../dist/server/menu.js";
import {assortment,catalog,dressings,topping,toppingsFor} from "../dist/server/menu-board.js";
import {newPreferences,planTopping,talk,applyPreferences,drinkBatches,orderUnitCents} from "../dist/server/table-conversation.js";
import {chooseCourse,visitMenu} from "../dist/server/visit-menu.js";
import {visualAnswer} from "./visual-inputs.mjs";
import {ServiceAfterPrep} from "./serving.mjs";

const reg=loadContent();
const short={mains:["house"],sides:["salad"],drinks:["soda"],starters:[],desserts:[],bulk:false};
function venue(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg);
  const live=new ServiceAfterPrep(db,reg,10,5,false,true);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"Salad",displayName:"Salad",email:"salad@example.invalid",password:randomUUID()});
  const id=foundRestaurant(db,reg,account,{name:"On the side",regionId:"us-mid-atlantic",finance:true}).id;
  return {db,live,account,id,save:draft=>setMenu(db,id,account.characterId,draft),
    preview:draft=>menuDraft(db,id,account.characterId,draft),visit:()=>visitMenu(db,id,reg)};
}

test("Old menus start with four dressings. Explicitly serving none persists, including on old-client edits",t=>{
  const {db,id,save,visit}=venue(t);
  const original=restaurantMenu(db,id);
  assert.deepEqual(original.dressings,["ranch","caesar","balsamic","honey-mustard"]);
  assert.deepEqual(original.dressingChoices.map(d=>d.id),dressings);
  const earlier=visit();
  const updated=save({...short,dressings:[]});
  assert.deepEqual(updated.dressings,[]);
  assert.deepEqual(save(short),updated);
  const salad=visit().find(r=>r.id==="salad");
  assert.deepEqual(salad.dressings,[]);
  assert.ok(salad.modifiers.includes("extra-bacon"));
  for(const key of ["ranch","side-ranch","extra-ranch"]){
    const request={course:"main",id:"house",side:"salad",sideModifiers:[key]};
    assert.deepEqual(chooseCourse(earlier,request).sideModifiers,[key]);
    assert.throws(()=>chooseCourse(visit(),request),{status:400});
  }
  for(const bad of ["ranch",null,["side-ranch"],["garlic"],["ranch","ranch"]])
    assert.throws(()=>save({...short,dressings:bad}),{status:400});
  assert.deepEqual(restaurantMenu(db,id),updated);
});

test("Dressing options follow the posted recipe, including substitutions. One per salad, all portions",t=>{
  const {save,visit}=venue(t);
  for(const row of catalog.filter(i=>i.offersDressings)){
    const slot=row.kind==="side"?"sides":"starters";
    const active=save({...short,[slot]:[row.base],variations:{[row.base]:row.id},dressings:["pesto","italian"]});
    assert.equal(active.offersDressings,true);
    const menu=visit(),item=menu.find(i=>i.id===row.id);
    assert.deepEqual(item.dressings,["italian","pesto"]);
    const quote=modifiers=>chooseCourse(menu,{course:row.kind,id:row.id,modifiers});
    for(const prefix of ["","side-","extra-"]){
      assert.ok(quote([prefix+"pesto","bacon"]).modifierLabels[0].toLowerCase().includes("pesto"));
      assert.throws(()=>quote([prefix+"pesto","extra-italian"]),{status:400});
      assert.throws(()=>quote([prefix+"ranch"]),{status:400});
    }
  }
  const noSalad=save({...short,sides:["fries"],dressings});
  assert.equal(noSalad.offersDressings,false);
  assert.deepEqual(assortment(noSalad),{recipes:3,dressings:0});
  assert.equal(noSalad.varietyHappiness,0);
});

function diner(board,i){
  const party="special-order-"+i;
  const person={...newPreferences(party,"T1",["salad"],false,2),
    board:{prices:board.prices,variations:board.variations,dressings:board.dressings},
    plan:{starter:"",dessert:"",refill:"",after:"",pair:false}};
  planTopping(person,party,"house","soda",1,800,board);
  return person;
}

test("drink extras roll per seat regardless of table size, dressing options or food requests",()=>{
  const counts=Array(8).fill(0);
  let both=0;
  for(let i=0;i<1024;i++){
    const id="drink-extra-"+i;
    const request=(n,options)=>{
      const guest={...newPreferences(id,"T1",["salad"],false,n),
        board:{prices:{},variations:{},dressings:options},
        plan:{starter:"",dessert:"",refill:"",after:"",opening:Array(n).fill("soda"),pair:false}};
      planTopping(guest,id,"house","soda",1,0,{customOrderChance:32,varietyHappiness:2});
      return guest;
    };
    const pair=request(2,[]),wide=request(2,dressings),group=request(8,dressings);
    assert.deepEqual(pair.npcDrinks,wide.npcDrinks);
    if(pair.npcDrinks && pair.npcChoice)both++;
    for(let j=0;j<counts.length;j++){
      const drink=group.npcDrinks?.[j+1];
      if(j<2)assert.deepEqual(drink,pair.npcDrinks?.[j+1]);
      if(!drink)continue;
      counts[j]++;
      assert.equal(topping(drink.modifier).priceCents,0);
      assert.equal(group.varietyHappiness,2);
    }
  }
  assert.ok(both>75);
  for(const count of counts)assert.ok(count>210 && count<320,"Modified drinks per 1024 seats: "+count);
});

test("mixed extras survive the spoken request, prices, tray grouping and refills without changing other seats",()=>{
  const party="seat-specific-drinks",seatCount=4;
  const guest={...newPreferences(party,"T1",["fries"],false,seatCount),
    board:{prices:{soda:150},variations:{soda:"cola"}},varietyHappiness:2,
    plan:{opening:Array(seatCount).fill("soda"),starter:"",dessert:"",refill:"soda",after:""},
    npcDrinks:{1:{slot:"soda",modifier:"cherry"},2:{slot:"soda",modifier:"extra-cherry"},3:{slot:"soda",modifier:"cherry"}}};
  const ticket=(activity,data={})=>{
    const context={menuId:"house",drinkId:"soda",offeredMains:["house"],offeredDrinks:["soda"],...data};
    applyPreferences(context,activity,JSON.stringify(guest),party,true);
    return context;
  };
  const activity="server-contextual-greeting",order=ticket(activity);
  assert.equal(order.servingDetails,undefined);
  for(let seat=1;seat<=4;seat++){
    const {conversation:c}=talk({activity_id:activity,phase_index:seat,id:"hello",party_id:party},order);
    assert.equal(c.speaker.seat,seat);
    assert.equal(orderUnitCents(order,"drink","soda",seat),[175,200,175,150][seat-1]);
    const id=guest.npcDrinks[seat]?.modifier;
    if(id)assert.ok(c.line.toLowerCase().includes(topping(id).label.toLowerCase()),c.line);
    else assert.doesNotMatch(c.line,/cherry/i);
  }
  const batches=drinkBatches(guest.plan,guest);
  assert.deepEqual(batches.map(b=>b.drinkSeats),[[1,3],[2],[4]]);
  const pour="server-beverage-discovery";
  for(const batch of batches){
    const prepared=ticket(pour,batch),delivered=ticket("server-delivery-seat-match",{...batch,drinkOnly:true});
    assert.deepEqual(delivered.servingDetails,prepared.servingDetails);
    const id=guest.npcDrinks[batch.drinkSeats[0]]?.modifier;
    assert.deepEqual(prepared.servingDetails?.modifiers??[],id?[id]:[]);
    assert.equal(prepared.modifierCents??0,id?topping(id).priceCents:0);
  }
  const refill={part:"refill",refillSeat:1};
  assert.deepEqual(ticket(pour,{...refill,repeatDrink:true}).servingDetails.modifiers,["extra-cherry"]);
  assert.equal(ticket(pour,refill).servingDetails,undefined);
});

test("More choices increase real, affordable NPC custom requests with diminishing satisfaction gains",t=>{
  const {preview}=venue(t);
  const slim=preview({...short,dressings:[]});
  const wide=preview({...short,dressings});
  const medium=preview({...short,dressings:dressings.slice(0,10)});
  assert.equal(wide.varietyHappiness,3);
  assert.ok(medium.varietyHappiness-slim.varietyHappiness>wide.varietyHappiness-medium.varietyHappiness);
  assert.ok(medium.customOrderChance-slim.customOrderChance>wide.customOrderChance-medium.customOrderChance);
  for(const menu of [slim,wide]){
    let requested=0;
    const allowed=toppingsFor("salad",menu).map(t=>t.id);
    for(let i=0;i<2048;i++){
      const guest=diner(menu,i);
      if(!guest.npcChoice)continue;
      requested++;
      assert.equal(guest.varietyHappiness,menu.varietyHappiness);
      assert.ok(guest.npcChoice.modifierCents<=800);
      for(const id of guest.npcChoice.sideModifiers)assert.ok(allowed.includes(id));
    }
    assert.ok(Math.abs(requested*100/2048-menu.customOrderChance)<3);
  }
});

for(const late of [false,true])test("A specific dressing request earns its table bonus once only when accurate and timely, late="+late,t=>{
  const {db,live,account,id,save}=venue(t);
  const menu=save({...short,dressings});
  const shiftId=live.openShift(id,account).id;
  live.join(account,shiftId,{kind:"employee",roleId:"server"});
  const party=live.snapshot(shiftId).parties[0].id;
  let guest;
  for(let i=0;i<2048;i++){
    guest=diner(menu,i);
    if(guest.npcChoice?.sideModifiers.some(id=>id==="side-pesto"))break;
  }
  assert.deepEqual(guest.npcChoice.sideModifiers,["side-pesto"]);
  db.prepare("UPDATE party_orders SET guest_voice=? WHERE party_id=?").run(JSON.stringify(guest),party);
  db.prepare("UPDATE service_tasks SET state='expired' WHERE party_id=?").run(party);
  db.prepare("UPDATE parties SET satisfaction=60,traits_json='[]' WHERE id=?").run(party);
  save({...short,dressings:[]});
  const orderId=live.createTask(shiftId,"server-seat-order",party,null,{part:"main",menuId:"house",quantity:1,pauseMs:0});
  const order=db.prepare("SELECT * FROM service_tasks WHERE id=?").get(orderId);
  const context=JSON.parse(order.context_json);
  assert.equal(context.servingDetails,undefined);
  const lines=[0,1].map(phase_index=>talk({...order,phase_index},context).conversation);
  assert.match(lines[1].line,/pesto on the side/i);
  assert.ok(order.due_at-order.created_at>=lines[0].readMs+lines[1].readMs+12_000);
  db.prepare("UPDATE service_tasks SET state='completed' WHERE id=?").run(orderId);
  const send=(type,payload)=>live.handleCommand(account,{type,id:randomUUID(),shiftId,payload});
  const bonus=()=>db.prepare("SELECT delta FROM review_evidence WHERE party_id=? AND fact='Enjoyed a custom order'").all(party).map(e=>e.delta);
  assert.deepEqual(bonus(),[]);
  const taskId=live.createTask(shiftId,"server-delivery-seat-match",party,null,
    {part:"main",menuId:"house",quantity:1,course:1,tomato:false,pauseMs:0});
  const ticket=()=>live.snapshot(shiftId).tasks.find(t=>t.id===taskId);
  assert.deepEqual(ticket().context.servingDetails.sideModifiers,["side-pesto"]);
  if(late)db.prepare("UPDATE service_tasks SET due_at=? WHERE id=?").run(Date.now()-10_000,taskId);
  send("task.claim",{taskId,visual:true});
  let payload;
  for(let phase=0;phase<2;phase++){
    payload={taskId,phase,inputs:visualAnswer(ticket().challenge)};
    assert.ok(send("task.action",payload).success);
  }
  assert.throws(()=>send("task.action",payload));
  assert.deepEqual(bonus(),late?[]:[menu.varietyHappiness]);
  const satisfaction=db.prepare("SELECT satisfaction FROM parties WHERE id=?").get(party).satisfaction;
  assert.ok(late?satisfaction<60:satisfaction>=60+menu.varietyHappiness);
});
