import {menuPrice} from "./menu-board.js";
import type {restaurantMenu} from "./menu.js";
import {bands,baseMealCents} from "./menu-demand.js";
import {newPreferences} from "./table-conversation.js";
import {tableParty} from "./seat-service.js";
import {judgeStep,phaseCount,visualChallenge,type Challenge} from "./visual-tasks.js";

type Ticket=Parameters<typeof visualChallenge>[0];
type Menu=ReturnType<typeof restaurantMenu>;

// Choose the actual activity for each exercise. Several live tickets share
// one challenge kind, but have different inputs (e.g. greeting and payment).
const stations:Partial<Record<Ticket["owner_role_id"],Record<string,string>>>={
  "host-busser":{seat:"seating-graph",prebus:"prebus-circuit",reset:"reset-sequence",restock:"restroom-entry-standard"},
  server:{greet:"contextual-greeting",order:"seat-order",pour:"beverage-discovery",tray:"delivery-seat-match",checkback:"two-bite-check",payment:"split-payment"},
  dishwasher:{scrub:"soil-treatment",pan:"soil-treatment",rack:"rack-geometry",spill:"breakage-containment",trash:"scrape-waste",maintenance:"preventative-maintenance"},
  cook:{prep:"knife-prep",sear:"heat-control"},
  chef:{prep:"line-check",inspect:"plate-inspection"},
  manager:{staff:"lineup-deployment",dispatch:"incident-command"},
};

export function stationChoices(role:string){
  const choices=new Map<string,Ticket>();
  for(const [id,activities] of Object.entries(stations)){
    if(role!=="manager" && role!==id)continue;
    for(const [key,activity] of Object.entries(activities)){
      if(choices.has(key))continue;
      choices.set(key,{id:"",activity_id:id+"-"+activity,owner_role_id:id as Ticket["owner_role_id"],phase_index:0});
    }
  }
  return choices;
}

// A custom main can omit the finishing touch of the slot it replaced.
// Match the step counter to the actual pass without changing the menu.
export function practiceDishes(menu:Menu){
  const ticket=stationChoices("chef").get("inspect")!;
  return menu.choices.map(dish=>{
    const inspect=phaseCount(ticket,{menuId:dish.id,board:menu});
    const phaseCounts={...dish.phaseCounts,inspect};
    return {...dish,phaseCounts,...(dish.secondCourse?{secondCourse:{...dish.secondCourse,phaseCounts}}:{})};
  });
}

// Freeze the same prices, seat assignments and artwork through pickup,
// handoff and payment. No party, invoice or live table is created.
function tableExample(task:Ticket,menu:Menu,demand:number,guests:number){
  const seed=Buffer.from(task.id.replaceAll("-",""),"hex");
  const menuId=menu.mains[seed[0]!%menu.mains.length]!,drinkId=menu.drinks[seed[1]!%menu.drinks.length]!;
  const sides=menu.sideChoices.filter(s=>menu.sides.includes(s.id)).map(s=>s.label);
  const first=sides[seed[2]!%sides.length]!;
  const {diners,positions,secondSide}=tableParty(seed,guests,sides,first);
  const targets=[positions.main+1,positions.second+1,positions.drink+1];
  const board={variations:menu.variations,prices:menu.prices,dressings:menu.dressings};
  const details={menuId,drinkId,partySize:guests,board};
  const cents=Math.round(baseMealCents(demand)+bands[menu.pricing])+menuPrice(menuId,board);
  const drink=menuPrice(drinkId,board);
  const checkSeatCents=diners.map((_,i)=>cents+(i===positions.drink?drink:0));
  const splitAfter=guests===2?[1]:[1,guests-1];
  const payment=visualChallenge({...task,activity_id:"server-split-payment"},{
    ...details,checkCents:guests*cents+drink,checkSeatCents,splitAfter
  });
  payment.service!.main=payment.recipe!.name;
  return {payment,delivery:{...details,quantity:2,includeDrink:true,orderSide:first,secondSide,
    seatPlan:{seats:diners,targets,sides:[first,secondSide]}}};
}

export function tableRun(task:Ticket,menu:Menu,demand:number){
  const {payment,delivery}=tableExample(task,menu,demand,2);
  return [visualChallenge(task,delivery),visualChallenge({...task,phase_index:1},delivery),payment];
}

export function floorExample(task:Ticket,kind:string,menu:Menu,demand:number,selection:Record<string,unknown>,paired:boolean){
  const seed=Buffer.from(task.id.replaceAll("-",""),"hex");
  const table="T"+(1+seed[4]!%12);
  const guests=2+seed[5]!%3;
  const board={variations:menu.variations,prices:menu.prices,dressings:menu.dressings};
  const menuId=menu.mains[seed[0]!%menu.mains.length]!,drinkId=menu.drinks[seed[1]!%menu.drinks.length]!;
  if(kind==="seat"){
    const capacity=2*Math.ceil(guests/2);
    const choices=Array.from({length:3},(_,i)=>{
      const variant=(seed[6]!+i)%3;
      return {table:"T"+(i+1),code:i+1,object:"practice-"+i,capacity:capacity+(variant===1?2:0),dirty:variant===2};
    });
    return visualChallenge(task,{seating:{guests,choices,table:choices[0]!.table,capacity:choices[0]!.capacity}});
  }
  if(kind==="reset" || kind==="prebus"){
    const prebus=kind==="prebus";
    const piles=Array.from({length:guests},(_,i)=>i).filter(i=>!prebus || i!==seed[2]!%guests);
    return visualChallenge(task,{prebus,turnover:{table,guests,covers:piles.length,spotless:false,piles,prebus}});
  }
  if(kind==="greet" || kind==="order" && !paired){
    const guestVoice={...newPreferences(task.id,table,menu.sides,false,guests),board,
      starters:menu.starters,desserts:menu.desserts};
    return visualChallenge({...task,party_id:task.id},{menuId,drinkId,guestVoice,conversation:true,
      offeredMains:menu.mains,offeredDrinks:menu.drinks,withSide:kind==="order"});
  }
  if(kind==="payment")return tableExample(task,menu,demand,4+seed[3]!%3).payment;
  if(kind==="checkback")return visualChallenge(task,{menuId,drinkId,board,partySize:guests,expectation:"high-touch"});
  if(kind==="pan")return visualChallenge(task,{...selection,cleanup:"dishes",washPieces:[{residue:"pan",ageMs:15*60000}]});
  if(kind==="spill")return visualChallenge(task,{...selection,cleanup:"spills",floorTool:"mop"});
  return visualChallenge(task,selection);
}

export function gradeStation(challenge:Challenge,body:Record<string,unknown>,elapsed:number,safety:number){
  const inputs=body.inputs;
  const grade=judgeStep(challenge,inputs,elapsed,safety);
  if(challenge.seating?.choices){
    // A live host can spend capacity or risk a complaint. Here the goal
    // is to spot the cleanest fit before placing a menu at each seat.
    const {guests,choices}=challenge.seating;
    const best=choices.filter(c=>!c.dirty && c.capacity>=guests).sort((a,b)=>a.capacity-b.capacity)[0]!;
    const choice=Array.isArray(inputs) && inputs.length===guests+1?choices.find(c=>c.code===inputs[0]):choices[0];
    if(choice!==best)return {success:false,modifier:-1,softened:false,accuracy:0,coverage:100,
      outcome:(choice?.dirty?"Dirty chairs. ":"Save the larger table. ")+best.table+" has "+best.capacity+" clean seats."};
    return {...grade,accuracy:100,coverage:100};
  }
  const line=challenge.conversation;
  if(line?.greeting && grade.modifier<0)return {...grade,success:false};
  if(line?.withSide){
    if(body.tableNumber!==Number(line.table.slice(1)))return {success:false,modifier:-1,softened:false,
      outcome:"Check the table number. This order belongs to "+line.table+"."};
    if(!grade.success){
      const detail=line.modifiers[challenge.sequence[1]!]??"";
      const side=line.menu.filter(row=>row.category==="sides")[challenge.sequence[3]!]!;
      return {...grade,outcome:"Guest wanted "+[line.choices[challenge.target],detail,side.label].filter(Boolean).join(" · ")};
    }
  }
  return grade;
}
