import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import test from "node:test";
import {signup} from "../dist/server/auth.js";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {LiveService} from "../dist/server/live-service.js";
import {holdMain} from "../dist/server/held-mains.js";
import {beginVisit,orderCourse,visitFor} from "../dist/server/dining-visit.js";
import {newPreferences} from "../dist/server/table-conversation.js";

const reg=loadContent(),house="rr-bellwether";
function fixture(t){
  t.mock.timers.enable({apis:["Date"],now:Date.UTC(2027,3,16,16)});
  const db=createDatabase(":memory:",reg),live=LiveService.career(db,reg);
  t.after(()=>{live.stop();db.close()});
  const {account}=signup(db,reg,{username:"CookTickets",displayName:"Alex",email:"kitchen@test.invalid",password:randomUUID()});
  db.prepare("UPDATE restaurants SET is_npc=0,npc_staff=0,owner_character_id=? WHERE id=?").run(account.characterId,house);
  const shift=live.openShift(house,account).id;
  live.join(account,shift,{kind:"employee",roleId:"cook"});
  t.mock.timers.tick(300000);
  live.heartbeat(account,shift);
  live.advancePrep(Date.now());
  const party="joined";
  db.prepare(`INSERT INTO parties(id,service_shift_id,size,state,service_phase,table_label,created_at)
    VALUES(?,?,4,'dining','cook-heat-control','T2+T3',?)`).run(party,shift,Date.now());
  db.prepare(`INSERT INTO party_tables(party_id,object_id) SELECT ?,id FROM object_instances
    WHERE restaurant_id=? AND definition_id LIKE 'table-%' LIMIT 1`).run(party,house);
  const voice=newPreferences(party,"T2+T3",["fries","salad","potatoes"],true,4);
  voice.trays=[
    {menuId:"house",places:[{index:3,side:"salad"},{index:1,side:"fries"}]},
    {menuId:"special",places:[{index:2,side:"potatoes"},{index:0,side:"salad"}]},
  ];
  voice.board={variations:{fries:"wedges",garden:"chowder"},prices:{}};
  db.prepare(`INSERT INTO party_orders(party_id,menu_id,quantity,order_cents,offered_json,guest_voice)
    VALUES(?,'house',2,800,'["house"]',?)`).run(party,JSON.stringify(voice));
  const snapshot=()=>live.snapshot(shift);
  const tickets=(frame=snapshot())=>live.view(frame,account.characterId).kitchen.tickets;
  const add=(activity,c)=>live.createTask(shift,activity,party,null,c);
  const finish=id=>db.prepare("UPDATE service_tasks SET state='completed',completed_at=? WHERE id=?").run(Date.now(),id);
  const greet=add("server-contextual-greeting",{});
  finish(greet);
  db.prepare("UPDATE service_tasks SET history_json=? WHERE id=?")
    .run(JSON.stringify([{}, {npcId:"npc:2",npcName:"Bella"}]),greet);
  return {db,live,shift,party,snapshot,tickets,add,finish,worker:account.characterId};
}

test("a short dessert moves ahead of an older long cook and a remake takes priority even over late food",t=>{
  const {add,tickets}=fixture(t);
  const orderedAt=Date.now();
  add("cook-heat-control",{part:"main",plate:1,course:1,orderedAt,targetSeconds:900});
  t.mock.timers.tick(30000);
  add("chef-plate-inspection",{part:"dessert",extra:"cake",orderedAt:Date.now(),targetSeconds:120});
  assert.deepEqual(tickets().map(r=>r.dueAt),[orderedAt+150000,orderedAt+900000]);
  t.mock.timers.tick(130000);
  const remake=add("cook-heat-control",{part:"main",plate:1,quantity:1,course:1,recook:true,replacing:[2],orderedAt,targetSeconds:900});
  const stamp=Date.now();
  t.mock.timers.tick(5000);
  const [rush,dessert]=tickets();
  assert.ok(dessert.dueAt<stamp);
  assert.equal(rush.dueAt,stamp);
  assert.equal(rush.orderedAt,orderedAt);
  assert.ok(rush.recook);
  assert.deepEqual(rush.items.filter(i=>i.recook).map(i=>i.taskId),[remake]);
});

test("a joined table's active trays share a single ticket, actor, targets and seat-specific side choices",t=>{
  const {db,live,snapshot,tickets,add,finish}=fixture(t);
  const orderedAt=Date.now();
  const first={orderedAt,targetSeconds:540,dinnerTray:1,course:1,part:"main"};
  const second={...first,orderedAt:orderedAt+15000,dinnerTray:2};
  const heat=plate=>add("cook-heat-control",{...first,plate});
  const a=heat(1),b=heat(2),prep=add("cook-knife-prep",second);
  const frame=snapshot();
  const [bill]=tickets(frame);
  assert.equal(bill.server,"Bella");
  assert.equal(bill.table,"T2+T3");
  assert.equal(bill.course,"Entree");
  assert.equal(bill.orderedAt,orderedAt);
  assert.equal(bill.dueAt,orderedAt+540000);
  assert.equal(bill.started,false);
  assert.equal(bill.ready,false);
  assert.deepEqual(bill.items.map(i=>[i.seat,i.name,i.side,i.stage]),[
    [1,"Butter-basted steak","Side salad","prep"],
    [2,"House burger","Potato wedges","heat"],
    [3,"Butter-basted steak","Roasted potatoes","prep"],
    [4,"House burger","Side salad","heat"],
  ]);
  assert.equal(frame.kitchen.tickets,undefined);
  assert.equal(live.view(frame,"outsider").kitchen.tickets,undefined);
  db.prepare("UPDATE service_tasks SET state='claimed' WHERE id=?").run(a);
  assert.deepEqual(tickets()[0].items.map(i=>i.started),[false,false,false,true]);
  finish(a);
  holdMain(db,a,first,"Burger",100);
  assert.equal(tickets()[0].items.find(i=>i.seat===4).stage,"held");
  finish(b);
  holdMain(db,b,first,"Burger",100);
  const plate=add("chef-plate-inspection",{...first});
  assert.deepEqual(tickets()[0].items.map(i=>i.stage),["prep","plate","prep","plate"]);
  finish(plate);
  const pass=add("server-delivery-seat-match",{...first});
  assert.equal(tickets()[0].ready,false);
  assert.deepEqual(tickets()[0].items.map(i=>i.ready),[false,true,false,true]);
  finish(prep);
  assert.equal(tickets()[0].ready,true);
  assert.deepEqual(tickets()[0].items.map(i=>i.seat),[2,4]);
  db.prepare("UPDATE service_tasks SET context_json=json_remove(context_json,'$.restingPan') WHERE id IN (?,?)").run(a,b);
  db.prepare("UPDATE service_tasks SET state='claimed',phase_index=1 WHERE id=?").run(pass);
  assert.deepEqual(tickets(),[],"the kitchen stops flashing when a runner takes the tray");
  finish(pass);
  assert.deepEqual(tickets(),[]);
});

test("show only fired food, with the ordered temperature, modifiers and the remade guest's seat",t=>{
  const {db,party,tickets,add,finish}=fixture(t);
  const at=Date.now();
  const ctx={orderedAt:at,course:1,targetSeconds:420,quantity:1};
  add("server-delivery-seat-match",{...ctx,drinkOnly:true});
  add("cook-heat-control",{...ctx,practice:true});
  assert.deepEqual(tickets(),[]);
  const starter=add("chef-plate-inspection",{...ctx,part:"starter",extra:"garden"});
  const dessert=add("chef-plate-inspection",{...ctx,part:"dessert",extra:"cake",targetSeconds:360});
  assert.deepEqual(tickets().map(t=>[t.course,t.items[0].name,t.items[0].side]),[
    ["Dessert","Chocolate cake",""],["Appetizer","Clam chowder",""]
  ]);
  finish(starter);
  finish(dessert);
  const remake=add("chef-plate-inspection",{...ctx,part:"main",dinnerTray:1,recook:true,replacing:[2]});
  assert.deepEqual(tickets()[0].items.map(i=>[i.seat,i.side]),[[2,"Potato wedges"]]);
  finish(remake);
  const voice=newPreferences(party,"T2+T3",["salad"],false,4);
  voice.npcChoice={course:"main",slot:"house",id:"house",temperature:"medium",temperatureLabel:"Medium",
    modifiers:["no-tomato"],modifierLabels:["No tomato"],sideSlot:"salad",side:"salad",
    sideModifiers:["side-ranch"],sideModifierLabels:["Ranch on the side"]};
  db.prepare("UPDATE party_orders SET guest_voice=? WHERE party_id=?").run(JSON.stringify(voice),party);
  add("cook-heat-control",{...ctx,plate:1});
  const [item]=tickets()[0].items;
  assert.equal(item.temperature,"Medium");
  assert.deepEqual(item.modifiers,["No tomato"]);
  assert.equal(item.side,"Side salad");
  assert.deepEqual(item.sideModifiers,["Ranch on the side"]);
  assert.equal(item.seat,voice.positions.main+1);
  db.prepare("UPDATE parties SET departed_at=? WHERE id=?").run(at,party);
  assert.deepEqual(tickets(),[]);
});

for(const [slot,dish,hot,first] of [["tomato","chowder",true,true],["garden","greek",false,false]]){
  test(dish+" joins the entree and both runners wait for the last plate",t=>{
    const {db,live,shift,party,tickets,add,finish,worker}=fixture(t);
    const voice=newPreferences(party,"T2+T3",["fries"],false,1);
    voice.plan={starter:slot,dessert:"",refill:"",pair:false,starters:[slot],desserts:[]};
    voice.board={variations:{[slot]:dish},prices:{}};
    db.prepare("UPDATE parties SET size=1 WHERE id=?").run(party);
    db.prepare("UPDATE party_orders SET guest_voice=?,quantity=1 WHERE party_id=?").run(JSON.stringify(voice),party);
    const tasks=()=>db.prepare("SELECT id,activity_id,context_json FROM service_tasks WHERE party_id=? AND state='open'")
      .all(party).map(t=>({id:t.id,activity:t.activity_id,context:JSON.parse(t.context_json)}));
    const advance=task=>{
      assert.ok(task);
      finish(task.id);
      live.advanceParty(party,task.activity,task.context);
    };
    add("server-seat-order",{part:"starter",item:slot});
    advance(tasks()[0]);
    assert.deepEqual(tasks().map(t=>[t.activity,t.context.part]),[["server-seat-order","main"]]);
    assert.deepEqual(tickets(),[]);
    advance(tasks()[0]);
    const companion=tasks().find(t=>t.context.withEntree);
    assert.equal(companion.context.sideOrders[0].sideId,dish);
    assert.equal(companion.context.sideOrders[0].hot,hot);
    assert.equal(tickets().length,1);
    assert.equal(tickets()[0].course,"Entree");
    assert.deepEqual(tickets()[0].items.map(i=>i.name).sort(),[hot?"Clam chowder":"Greek salad","House burger"]);
    const prep=tasks().find(t=>t.activity==="cook-knife-prep");
    if(prep)advance(prep);
    advance(tasks().find(t=>t.activity==="cook-heat-control"));
    const main=tasks().find(t=>t.activity==="chef-plate-inspection" && !t.context.withEntree);
    advance(first?companion:main);
    assert.equal(tickets()[0].items.length,2);
    assert.equal(tasks().some(t=>t.activity==="server-delivery-seat-match"),false);
    advance(first?main:companion);
    assert.equal(tickets()[0].ready,true);
    assert.equal(tickets()[0].items.length,2);
    assert.deepEqual(tasks().map(t=>t.activity),["server-delivery-seat-match","server-delivery-seat-match"]);
    if(hot){
      const initial=tasks().find(t=>t.context.withEntree);
      const mainId=tasks().find(t=>!t.context.withEntree).id;
      db.prepare("UPDATE service_tasks SET state='claimed',phase_index=1,claimed_by_character_id=? WHERE id=?")
        .run(worker,initial.id);
      const impact={};
      live.onImpact(shift,worker,{wet:true,force:1,fall:true},impact);
      assert.equal(impact.dropped,"tray");
      const remake=tasks().find(t=>t.context.recook);
      assert.equal(remake.activity,"chef-plate-inspection");
      assert.equal(remake.context.withEntree,true);
      assert.equal(remake.context.sideOrders[0].sideId,dish);
      assert.equal(tickets()[0].recook,true);
      advance(remake);
      assert.equal(tasks().length,2);
      assert.equal(tasks().find(t=>!t.context.withEntree).id,mainId);
      assert.equal(tasks().find(t=>t.context.withEntree).context.recook,true);
    }
    advance(tasks().find(t=>t.context.withEntree));
    assert.deepEqual(tickets()[0].items.map(i=>i.name),["House burger"]);
    advance(tasks()[0]);
    assert.deepEqual(tickets(),[]);
    assert.equal(tasks().some(t=>t.activity==="server-seat-order"),false);
  });
}

test("other starters retain their own course and an order for two keeps custom requests on one seat",t=>{
  const {db,live,party,tickets,add,finish}=fixture(t);
  const voice=newPreferences(party,"T2+T3",["salad"],true,2);
  voice.plan={starter:"garden",dessert:"",refill:"",pair:false,starters:["garden"],desserts:[]};
  voice.board={variations:{garden:"shrimp-cocktail"},prices:{}};
  voice.npcChoice={course:"main",slot:"house",id:"house",temperature:"medium",temperatureLabel:"Medium",
    modifiers:["no-tomato"],modifierLabels:["No tomato"],sideSlot:"salad",side:"salad",
    sideModifiers:["side-ranch"],sideModifierLabels:["Ranch on the side"]};
  db.prepare("UPDATE parties SET size=2 WHERE id=?").run(party);
  db.prepare("UPDATE party_orders SET guest_voice=? WHERE party_id=?").run(JSON.stringify(voice),party);
  const ask=add("server-seat-order",{part:"starter",item:"garden"});
  const c=JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(ask).context_json);
  finish(ask);
  live.advanceParty(party,"server-seat-order",c);
  assert.equal(tickets()[0].course,"Appetizer");
  finish(tickets()[0].items[0].taskId);
  add("chef-plate-inspection",{part:"main",orderedAt:Date.now(),targetSeconds:600,quantity:2,course:2});
  const items=tickets()[0].items;
  const customized=items.find(i=>i.seat===voice.positions.main+1);
  const other=items.find(i=>i!==customized);
  assert.deepEqual(customized.modifiers,["No tomato"]);
  assert.deepEqual(customized.sideModifiers,["Ranch on the side"]);
  assert.deepEqual(other.modifiers,[]);
  assert.deepEqual(other.sideModifiers,[]);
});

test("a visiting diner orders a main after a salad and each handoff credits the correct line",t=>{
  const {db,live,party,shift,tickets,add,finish}=fixture(t);
  const {account}=signup(db,reg,{username:"DinerTickets",displayName:"Kim",email:"ticket-diner@test.invalid",password:randomUUID()});
  db.prepare("INSERT INTO protein_lots(restaurant_id,protein,thickness,portions,unit_cents) VALUES(?,'patty',0,2,250)").run(house);
  db.prepare("UPDATE parties SET size=1,party_kind='player',guest_character_id=? WHERE id=?").run(account.characterId,party);
  db.prepare("UPDATE party_orders SET guest_voice=? WHERE party_id=?")
    .run(JSON.stringify(newPreferences(party,"T2+T3",["fries","salad"],false,1)),party);
  beginVisit(db,reg,house,party);
  db.prepare("UPDATE dining_visits SET stage='starter' WHERE party_id=?").run(party);
  const read=()=>visitFor(db,shift,account.characterId);
  const confirm=selection=>{
    const order=orderCourse(db,shift,account.characterId,{partyId:party,revision:read().revision,...selection},add);
    const context=JSON.parse(db.prepare("SELECT context_json FROM service_tasks WHERE id=?").get(order.taskId).context_json);
    finish(order.taskId);
    live.advanceParty(party,"server-seat-order",context);
  };
  confirm({course:"starter",id:"garden",modifiers:["ranch"]});
  assert.equal(read().stage,"main");
  assert.equal(read().lines[0].delivered,false);
  confirm({course:"main",id:"house",side:"fries"});
  const [ticket]=tickets();
  assert.equal(ticket.items.length,2);
  assert.deepEqual(ticket.items.find(i=>i.name==="Garden salad").modifiers,["Ranch"]);
  assert.deepEqual(ticket.items.find(i=>i.name==="House burger").modifiers,[]);
  live.advanceParty(party,"server-delivery-seat-match",{part:"starter",withEntree:true});
  assert.deepEqual(read().lines.map(l=>l.delivered),[true,false]);
  assert.equal(read().stage,"waiting");
  live.advanceParty(party,"server-delivery-seat-match",{part:"main",course:2,courses:2});
  assert.deepEqual(read().lines.map(l=>l.delivered),[true,true]);
  assert.equal(read().stage,"eating");
});
