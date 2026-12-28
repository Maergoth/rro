import {ownerReports} from "./owner-report.js";
import {advertisingPlan,setAdvertising} from "./advertising.js";
import {randomBytes,scrypt,timingSafeEqual} from "node:crypto";
import {promisify} from "node:util";
import type {ContentRegistry} from "./content.js";
import {transaction} from "./database.js";
import {equipmentShop} from "./equipment.js";
import {changeEmployee,hiringBoard} from "./employee-roster.js";
import {ranked} from "./equipment-ranks.js";
import {markWorkPoints,near,workStop} from "./floor-work.js";
import {monthlyUpkeep} from "./house-upkeep.js";
import {getLayout,repairObject,repairPrice,upgradeObject} from "./layout-service.js";
import type {LiveService} from "./live-service.js";
import {marketTerms} from "./market.js";
import {estimatedBuyoutCents,propertyCards} from "./market-card.js";
import {lotProfile} from "./market-sites.js";
import {npcStaffSettings} from "./npc-staff.js";
import {schedule} from "./operations.js";
import {wageSettings} from "./payroll.js";
import {debt} from "./plots.js";
import {restaurantLogo,saveRestaurantLogo} from "./restaurant-logos.js";
import {serviceTablets} from "./pos.js";
import {sectionBoard,saveSections} from "./server-sections.js";
import {ApiError,type AuthenticatedAccount,type Database} from "./types.js";
import {requireFit} from "./vitals.js";
import {barOffice,barPurchase} from "./bar-service.js";

const hash=promisify(scrypt);
const scopes=["purchasing","equipment","deliveries"];
const loginMs=20*60*1000;
const attempts=new WeakMap<Database,Map<string,{count:number,until:number}>>();

function checkGrants(input:unknown):string[]{
  if(!Array.isArray(input)||input.length>scopes.length||input.some(k=>!scopes.includes(k)))
    throw new ApiError(400,"Choose which company tools to share.");
  return [...new Set<string>(input)];
}

function duty(db:Database,id:string,worker:string){
  const now=Date.now();
  return db.prepare(`SELECT p.service_shift_id,p.position_x,p.position_y,p.elevation,p.role_id FROM shift_presences p
    JOIN service_shifts s ON s.id=p.service_shift_id WHERE s.restaurant_id=? AND p.character_id=?
    AND s.state='open' AND s.opened_at<=? AND s.closes_at>? AND p.kind='employee' AND p.left_at IS NULL`)
    .get(id,worker,now,now);
}

// Staff access requires a physical office workstation, even in small venues.
function atComputer(db:Database,reg:ContentRegistry,id:string,worker:ReturnType<typeof duty>){
  if(!worker)return false;
  const layout=getLayout(db,reg,id,false);
  markWorkPoints(layout,reg);
  return (layout.objects as {id:string,definitionId:string}[]).some(o=>{
    if(o.definitionId!=="office-desk" && o.definitionId!=="manager-console")return false;
    const stop=workStop(layout,reg,"",{},0,o.id);
    return stop && near(worker,stop,layout);
  });
}

function access(db:Database,id:string,account:AuthenticatedAccount,session:string){
  const house=db.prepare(`SELECT r.name,r.is_npc,r.owner_character_id,r.region_id,r.playlist,c.salt,c.password_hash,c.grants,
    l.expires_at FROM restaurants r JOIN sessions s ON s.id=? AND s.character_id=? AND s.expires_at>?
    LEFT JOIN company_access c ON c.restaurant_id=r.id
    LEFT JOIN company_logins l ON l.restaurant_id=r.id AND l.character_id=s.character_id AND l.session_id=s.id
      AND l.shift_id IN (SELECT id FROM service_shifts WHERE restaurant_id=r.id AND state='open')
    WHERE r.id=? AND r.status='active'`).get(session,account.characterId,Date.now(),id);
  if(!house)throw new ApiError(403,"No access to this restaurant.");
  const npc=!!house.is_npc,owner=!npc&&house.owner_character_id===account.characterId;
  const unlocked=owner||npc||Number(house.expires_at)>Date.now();
  const grants=house.grants?checkGrants(JSON.parse(String(house.grants))):[];
  const permissions=owner?scopes:unlocked&&!npc?grants:[];
  return {house,npc,owner,unlocked,grants,permissions};
}

// Existing supplier and kitchen stock routes only receive grants from here.
// A client cannot send permissions or use another character's session.
export function computerPermissions(db:Database,reg:ContentRegistry,id:string,account:AuthenticatedAccount,session:string){
  if(!db.prepare("SELECT 1 FROM company_logins WHERE restaurant_id=? AND session_id=? AND expires_at>?")
    .get(id,session,Date.now()))return [];
  const {permissions}=access(db,id,account,session);
  return permissions.length && atComputer(db,reg,id,duty(db,id,account.characterId))?permissions:[];
}

function currentShift(db:Database,id:string,now:number){
  return db.prepare("SELECT id FROM service_shifts WHERE restaurant_id=? AND state='open' AND opened_at<=? AND closes_at>?")
    .get(id,now,now)?.id??null;
}

function dashboard(db:Database,reg:ContentRegistry,live:LiveService,id:string,region:string,character:string,mayUpgrade:boolean,owner:boolean){
  const now=Date.now(),kit=serviceTablets(db,id,now);
  const house=db.prepare(`SELECT treasury_cents,rating,sanitation,
      (SELECT cell FROM district_sites WHERE restaurant_id=r.id) AS cell,
      (SELECT COUNT(*) FROM protein_orders WHERE restaurant_id=r.id AND delivered_at IS NULL AND due_at>?) +
      (SELECT COUNT(*) FROM supply_shipments WHERE restaurant_id=r.id AND arrives_at>?) AS pending
    FROM restaurants r WHERE id=?`).get(now,now,id)!;
  const opening=schedule(db,id,now),npcStaff=npcStaffSettings(db,id),wages=wageSettings(db,id,character,reg);
  const shift=currentShift(db,id,now);
  const sections=shift?sectionBoard(db,live.snapshot(String(shift)),reg.furnitureById,
    owner||duty(db,id,character)?.role_id==="manager").board:null;
  const staff=db.prepare(`SELECT COUNT(*) n FROM duty_slots WHERE service_shift_id=?
    AND (occupant_character_id IS NOT NULL OR (? AND staffing='npc'))`).get(shift,Number(npcStaff.enabled))!;
  const guests=db.prepare(`SELECT COALESCE(SUM(size),0) n FROM parties JOIN party_tables ON party_id=parties.id WHERE service_shift_id=?
    AND departed_at IS NULL AND state<>'walked-out'`).get(shift)!;
  const ledger=owner?db.prepare(`SELECT category,amount_cents amountCents,created_at createdAt FROM ledger_entries
    WHERE restaurant_id=? ORDER BY created_at DESC,rowid DESC LIMIT 25`).all(id):undefined;
  const venue=live.getRestaurant(id);
  const performance={rating:venue.rating,reviewRating:venue.reviewRating,furnitureRating:venue.furnitureRating,
    attraction:venue.attraction,inspectionWarningUntil:venue.inspectionWarningUntil,
    reviews:(venue.reviews as Record<string,unknown>[]).map(({rating,summary,createdAt})=>({rating,summary,createdAt}))};
  const terms=marketTerms(db.prepare("SELECT * FROM regions WHERE id=?").get(region)!,[]);
  const property=propertyCards(db,reg,region,terms.demand,now).get(id)!;
  const rating=Number(house.rating),lot=lotProfile(terms,Number(house.cell));
  const offers=mayUpgrade?equipmentShop(db,reg,id,now).offers:[];
  let tables=0,seats=0,repairCount=0;
  const equipment=[];
  for(const row of db.prepare(`SELECT id,definition_id,equipment_rank,grid_x,grid_y,level,wear,state
      FROM object_instances WHERE restaurant_id=? AND id NOT GLOB 'pos_*' ORDER BY definition_id,level,grid_y,grid_x`).all(id)){
    const rank=Number(row.equipment_rank),definitionId=String(row.definition_id);
    const def=ranked(reg.furnitureById.get(definitionId),rank);
    if(!def)continue;
    if(def.stats.seats){tables++;seats+=def.stats.seats;}
    const wear=Number(row.wear),state=String(row.state),repairCents=repairPrice(def,{wear,state});
    if(repairCents)repairCount++;
    const upgrades=offers.filter(o=>o.definitionId===definitionId && o.rank>rank && o.stock!==0 &&
      (!wages.locked || o.width===def.width && o.height===def.height));
    equipment.push({objectId:row.id,definitionId,name:def.name,rank,x:row.grid_x,y:row.grid_y,level:row.level,
      wear,state,repairCents,upgrades,form:def.ratings?.form??0,function:def.ratings?.function??0});
  }
  return {sections,bar:barOffice(db,id,shift?String(shift):undefined),opening:owner?opening:{...opening,recent:undefined},
    reports:owner?ownerReports(db,id):undefined,npcStaff,wages,ledger,equipment,performance,summary:{
    treasuryCents:house.treasury_cents,rating,sanitation:house.sanitation,debtCents:debt(db,id),
    buyoutCents:estimatedBuyoutCents(property,lot,rating),
    revenueCents:opening.recent.reduce((sum,d)=>sum+Number(d.revenue),0),
    expensesCents:opening.recent.reduce((sum,d)=>sum+Number(d.expenses)+Number(d.passive),0),
    upkeepCents:monthlyUpkeep(db,reg,id)+(kit.tablets&&kit.autoRenew?kit.monthlyCents:0),
    staff:staff.n,guests:guests.n,tables,seats,repairCount,pendingOrders:house.pending
  }};
}

export async function companyComputer(db:Database,reg:ContentRegistry,live:LiveService,account:AuthenticatedAccount,session:string,
  input:Record<string,unknown>){
  const id=String(input.restaurantId),worker=account.characterId,action=input.action??"view";
  const before=access(db,id,account,session);
  if(!before.owner && action!=="lock" && !atComputer(db,reg,id,duty(db,id,worker)))
    throw new ApiError(403,"Use the company computer while on duty here.");
  if(["setPassword","setGrants","clearPassword"].includes(String(action))&&!before.owner)
    throw new ApiError(403,"Only the restaurant owner can manage computer access.");
  if(action==="unlock" || action==="setPassword"){
    if(action==="unlock" && (!before.house.salt || before.npc || before.owner))
      throw new ApiError(403,"No shared password has been set.");
    const password=input.password;
    if(typeof password!=="string"||password.trim().length<6||password.length>64)
      throw new ApiError(400,"Use a company password of 6 to 64 characters.");
    const attemptsByUser=attempts.get(db)??new Map<string,{count:number,until:number}>();
    attempts.set(db,attemptsByUser);
    const key=account.id+":"+id,now=Date.now();
    for(const [name,attempt] of attemptsByUser)if(attempt.until<=now)attemptsByUser.delete(name);
    const attempt=attemptsByUser.get(key)??{count:0,until:now+60000};
    if(attempt.count>=5)throw new ApiError(429,"Wait a minute before trying again.");
    attempt.count++;
    attemptsByUser.set(key,attempt);
    const salt=action==="unlock"?String(before.house.salt):randomBytes(16).toString("hex");
    // Hash off the simulation thread, then recheck the session, current owner,
    // password revision and employee position before writing anything.
    const result=await hash(password,salt,64) as Buffer;
    const current=access(db,id,account,session);
    if(current.house.salt!==before.house.salt || current.owner!==before.owner || current.npc)
      throw new ApiError(409,"Company access changed. Reopen the computer.");
    if(action==="unlock"){
      const person=duty(db,id,worker);
      if(!atComputer(db,reg,id,person))throw new ApiError(403,"Use the company computer while on duty here.");
      if(!timingSafeEqual(result,Buffer.from(String(current.house.password_hash),"hex")))
        throw new ApiError(403,"Incorrect company password.");
      db.prepare(`INSERT OR REPLACE INTO company_logins(restaurant_id,session_id,shift_id,character_id,expires_at)
        VALUES(?,?,?,?,?)`).run(id,session,person!.service_shift_id!,worker,Date.now()+loginMs);
    }else{
      const grants=checkGrants(input.grants??[]);
      transaction(db,()=>{
        db.prepare("DELETE FROM company_access WHERE restaurant_id=?").run(id);
        db.prepare("INSERT INTO company_access(restaurant_id,salt,password_hash,grants) VALUES(?,?,?,?)")
          .run(id,salt,result.toString("hex"),JSON.stringify(grants));
      });
    }
    attemptsByUser.delete(key);
  }else if(action==="setGrants"){
    const grants=checkGrants(input.grants);
    if(!before.house.salt)throw new ApiError(409,"Set a company password first.");
    transaction(db,()=>{
      db.prepare("UPDATE company_access SET grants=? WHERE restaurant_id=?").run(JSON.stringify(grants),id);
      db.prepare("DELETE FROM company_logins WHERE restaurant_id=?").run(id);
    });
  }else if(action==="clearPassword"){
    db.prepare("DELETE FROM company_access WHERE restaurant_id=?").run(id);
  }else if(action==="lock"){
    db.prepare("DELETE FROM company_logins WHERE restaurant_id=? AND session_id=?").run(id,session);
  }else if(action==="setLogo"){
    saveRestaurantLogo(db,id,worker,input);
  }else if(action==="playlist"){
    const person=duty(db,id,worker);
    if(!before.unlocked || !(before.owner || person?.role_id==="manager"))
      throw new ApiError(403,"Only the owner or a manager can change the music.");
    if(person)requireFit(db,String(person.service_shift_id),worker);
    const key=input.playlist;
    if(typeof key!=="string" || !["mix","jazz","bossa","funk","synthwave","house","lo-fi","ambient","reggae","rock","folk","off"].includes(key))
      throw new ApiError(400,"Choose a playlist.");
    if(key!==before.house.playlist){
      db.prepare("UPDATE restaurants SET playlist=? WHERE id=?").run(key,id);
      const shift=currentShift(db,id,Date.now());
      if(shift)live.venueChanged(String(shift));
    }
  }else if(action==="assignSections" || action==="resetSections"){
    const person=duty(db,id,worker);
    if(!before.unlocked || !(before.owner || person?.role_id==="manager"))
      throw new ApiError(403,"Only the owner or a manager can assign tables.");
    const shift=currentShift(db,id,Date.now());
    if(!shift || shift!==input.shiftId)throw new ApiError(409,"Reopen the computer for the current shift.");
    if(person)requireFit(db,String(shift),worker);
    transaction(db,()=>saveSections(db,sectionBoard(db,live.snapshot(String(shift)),reg.furnitureById,true),input));
    live.sectionsChanged(String(shift));
  }else if(action==="hireEmployee" || action==="dismissEmployee"){
    const person=duty(db,id,worker);
    if(before.npc || !before.unlocked || !(before.owner || person?.role_id==="manager" && before.permissions.includes("purchasing")))
      throw new ApiError(403,"Only the owner or a manager with Purchasing access can change employee contracts.");
    if(person&&!before.owner)requireFit(db,String(person.service_shift_id),worker);
    changeEmployee(db,reg,id,input,Date.now());
  }else if(action==="setAdvertising"){
    const person=duty(db,id,worker);
    if(before.npc || !before.unlocked || !(before.owner || person?.role_id==="manager" && before.permissions.includes("purchasing")))
      throw new ApiError(403,"Only the owner or a manager with Purchasing access can change advertising.");
    if(person&&!before.owner)requireFit(db,String(person.service_shift_id),worker);
    setAdvertising(db,id,input,Date.now());
  }else if(action==="barStock" || action==="barPrice"){
    if(!before.permissions.includes("purchasing"))throw new ApiError(403,"Purchasing access required.");
    transaction(db,()=>barPurchase(db,id,input,Date.now()));
  }else if(action==="upgrade"||action==="repair"){
    if(!before.permissions.includes("equipment"))throw new ApiError(403,"Equipment access required.");
    const person=duty(db,id,worker);
    if(person)requireFit(db,String(person.service_shift_id),worker);
    const obj=String(input.objectId);
    if(action==="upgrade")upgradeObject(db,reg,account,id,obj,input,before.permissions);
    else repairObject(db,reg,account,id,obj,before.permissions);
  }else if(action!=="view")throw new ApiError(400,"Unknown company action.");
  const {house,npc,owner,unlocked,grants,permissions}=access(db,id,account,session);
  const person=duty(db,id,worker);
  const supplierAvailable=!npc && !!(person || owner && !db.prepare(
    "SELECT 1 FROM service_shifts WHERE restaurant_id=? AND state<>'crew-call'").get(id));
  const status={restaurantId:id,name:house.name,owner,npc,unlocked,configured:!!house.salt,
    logo:unlocked?restaurantLogo(db,id):undefined,
    playlist:house.playlist,canSetPlaylist:unlocked && (owner || person?.role_id==="manager"),
    grants:owner?grants:[],permissions,expiresAt:house.expires_at??null,supplierAvailable};
  if(action==="lock"&&!owner)return {...status,unlocked:false};
  if(!unlocked)return status;
  const data=dashboard(db,reg,live,id,String(house.region_id),worker,permissions.includes("equipment"),owner);
  const edit=owner || permissions.includes("purchasing");
  const management=!npc && (owner || person?.role_id==="manager")?
    {advertising:advertisingPlan(db,id,edit,Date.now()),hiring:hiringBoard(db,id,data.wages.barWells,edit,Date.now())}:{};
  return {...status,...management,...data};
}
