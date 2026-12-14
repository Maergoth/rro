import {orderProteins} from "./protein-stock.js";
import {randomUUID} from "node:crypto";
import {ApiError,type AuthenticatedAccount as Player,type Database} from "./types.js";
import {type ContentRegistry} from "./content.js";
import {type LiveService,ROLE_SLOT_COUNTS,GUEST_SEATS} from "./live-service.js";
import {signup} from "./auth.js";
import {foundRestaurant} from "./layout-service.js";
import {starter} from "./plots.js";
import {regionalMarket} from "./market.js";
import {opposition,houseChallenge,district,freeAddress} from "./opponents.js";

const seats:Record<string,number>={...ROLE_SLOT_COUNTS,guest:GUEST_SEATS};
type Seat={account:Player;role:string;ready:boolean;seen:number;cash:number};

// Only injected by the disposable localhost launcher. Never bind this to a career database.
export class Rehearsal {
  private players=new Map<string,Seat>();
  private phase:"lobby"|"service"|"results"="lobby";
  private region="us-mid-atlantic";
  private house="";
  private houses=new Map<string,string>();
  private startingSites=new Map<string,number>();
  private shift="";
  private shifts:string[]=[];
  private round=0;
  private visitor:Player;
  private landlord:Player;
  private closeAt=0;
  private startRating=0;
  private report:ReturnType<Rehearsal["measure"]>|undefined;
  constructor(private db:Database,private reg:ContentRegistry,private live:LiveService,private captain:string){
    const bot=(username:string,displayName:string)=>signup(db,reg,{username,displayName,
      password:randomUUID(),email:username+"@example.invalid"}).account;
    this.visitor=bot("rival_demo","Scout");
    this.landlord=bot("house_demo","House");
    live.on("shift-closed",(id:string)=>{
      if(this.shift!==id||this.phase!=="service")return;
      this.report=this.measure();
      this.phase="results";
    });
  }
  private balance(id:string){
    return Number(this.db.prepare("SELECT cash_cents AS amount FROM characters WHERE id=?").get(id)!.amount);
  }
  private register(member:Player,restaurant:string,role:string){
    this.db.prepare("DELETE FROM employments WHERE character_id=?").run(member.characterId);
    this.db.prepare(`INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at)
      VALUES(?,?,?,?,?,?)`).run(randomUUID(),member.characterId,restaurant,this.region,role,Date.now());
    this.db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(this.region,member.characterId);
  }
  private start(){
    const team=[...this.players.values()];
    const site=this.startingSites.get(this.region);
    const rivals=opposition(this.db,this.region,this.houses.get(this.region),site).nearby;
    if(!rivals.length)throw new ApiError(409,"Choose a region with a rival.");
    const owner=this.landlord;
    // Each region keeps its own house. Moving an existing row would reassign old arrivals.
    if(this.house)this.db.prepare("UPDATE restaurants SET owner_character_id=NULL WHERE id=?").run(this.house);
    this.house=this.houses.get(this.region)??"";
    if(!this.house){
      // The disposable landlord buys each new rehearsal venue outright.
      this.db.prepare("UPDATE characters SET cash_cents=? WHERE id=?").run(starter.priceCents,owner.characterId);
      this.house=String(foundRestaurant(this.db,this.reg,this.landlord,{regionId:this.region,site,name:"Olive & Oak"}).id);
      // The three-minute rehearsal omits the normal supply screen. Its
      // landlord places a real opening order before handing off the keys.
      orderProteins(this.db,this.house,this.landlord.characterId,{requestId:randomUUID(),
        items:["patty","steak","medallion"].map(protein=>({protein,portions:80}))});
      this.houses.set(this.region,this.house);
    }
    this.db.prepare("UPDATE restaurants SET owner_character_id=? WHERE id=?").run(owner.characterId,this.house);
    this.startRating=Number(this.db.prepare("SELECT rating FROM restaurants WHERE id=?").get(this.house)!.rating);
    for(const member of team){
      const visiting=member.role==="guest";
      this.register(member.account,visiting?String(rivals[0]!.id):this.house,visiting?"cook":member.role);
      member.cash=this.balance(member.account.characterId);
    }
    this.shift=String(this.live.openShift(this.house,owner,team.filter(p=>p.role!=="guest").length).id);
    this.shifts=[this.shift,...rivals.map(r=>String(this.live.openShift(String(r.id),null).id))];
    this.closeAt=Date.now()+180000;
    for(const id of this.shifts)this.db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(this.closeAt,id);
    this.report=undefined;
    this.round++;
    this.phase="service";
    // The scout has a separate wallet, origin, real guest party and the same caps as any human.
    const previous=this.db.prepare("SELECT MAX(created_at) AS at FROM command_log WHERE character_id=? AND command_type='guest.challenge'").get(this.visitor.characterId);
    if(!team.some(p=>p.role==="guest") && Date.now()-Number(previous?.at??0)>=45000){
      this.register(this.visitor,String(rivals[0]!.id),"server");
      this.live.join(this.visitor,this.shift,{kind:"guest",partySize:2});
      this.live.handleCommand(this.visitor,{id:randomUUID(),type:"guest.challenge",shiftId:this.shift,
        payload:{challenge:"special-request",dimension:"timing-window",intensity:"focused"}});
    }
  }
  private measure(){
    const jobs=this.db.prepare(`SELECT claimed_by_character_id AS staff,score_total AS points,action_count AS actions,context_json AS context
      FROM service_tasks WHERE service_shift_id=? AND state='completed'`).all(this.shift);
    const human=jobs.filter(j=>j.staff && this.players.has(String(j.staff)));
    const quality=human.length?Math.round(human.reduce((n,j)=>n+Number(j.points)/Number(j.actions),0)/human.length):0;
    const reviews=Number(this.db.prepare(`SELECT COUNT(*) AS count FROM restaurant_reviews rv JOIN parties p ON p.id=rv.party_id
      WHERE p.service_shift_id=?`).get(this.shift)!.count);
    const rating=Number(this.db.prepare("SELECT rating FROM restaurants WHERE id=?").get(this.house)!.rating);
    const needed=[...this.players.values()].filter(p=>p.role!=="guest").length*3;
    const outcomes=jobs.map(j=>JSON.parse(String(j.context)).rivalry?.status);
    const landed=outcomes.filter(status=>status==="pressure-landed").length;
    const defended=outcomes.filter(status=>status==="overcome").length;
    const won=needed?human.length>=needed && quality>=70 && reviews>0:landed>0;
    return {won,needed,jobs:human.length,quality,reviews,rating,prior:this.startRating,landed,defended};
  }
  public command(account:Player,body:Record<string,unknown>){
    const id=account.characterId,isCaptain=id===this.captain,action=String(body.action??"state");
    if(this.phase==="lobby")for(const [key,p] of this.players)
      if(key!==this.captain && Date.now()-p.seen>45000)this.players.delete(key);
    let me=this.players.get(id);
    const count=(role:string)=>[...this.players.values()].filter(p=>p.role===role).length;
    if(!me){
      if(this.phase!=="lobby")throw new ApiError(409,"Service underway. Waiting for the next lobby.");
      const role=["server","cook","host-busser","chef","dishwasher","manager","guest"].find(r=>count(r)<seats[r]!);
      if(!role)throw new ApiError(409,"This group is full.");
      me={account,role,ready:false,seen:Date.now(),cash:this.balance(id)};
      this.db.prepare("UPDATE characters SET home_region_id=? WHERE id=?").run(this.region,id);
      this.players.set(id,me);
    }
    me.seen=Date.now();
    if(["start","region","site","finish","retry"].includes(action)&&!isCaptain)throw new ApiError(403,"Only the captain can do that.");
    if(action==="finish" && this.phase==="service"){
      this.closeAt=Date.now();
      for(const key of this.shifts)this.db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(this.closeAt,key);
    }else if(action==="retry" && this.phase==="results"){
      this.phase="lobby";
      this.shift="";
      this.report=undefined;
      for(const p of this.players.values())p.ready=false;
    }else if(this.phase==="lobby"){
      if(action==="role"){
        const role=String(body.role);
        if(!Object.hasOwn(seats,role) || (role!==me.role && count(role)>=seats[role]!))throw new ApiError(409,"Pick another open duty.");
        me.role=role;
        me.ready=false;
      }else if(action==="site"){
        if(body.region!==this.region || this.houses.has(this.region))throw new ApiError(409,"This starting address is locked.");
        if(typeof body.site!=="number")throw new ApiError(400,"Select a site.");
        const site=freeAddress(this.db,this.region,body.site);
        this.startingSites.set(this.region,site);
        for(const p of this.players.values())p.ready=false;
      }else if(action==="region"){
        const region=String(body.region);
        if(!this.db.prepare("SELECT 1 FROM regions WHERE id=?").get(region))throw new ApiError(400,"Unknown region.");
        this.region=region;
        for(const p of this.players.values())p.ready=false;
      }else if(action==="ready")me.ready=body.ready===true;
      else if(action==="start"){
        if([...this.players.values()].some(p=>!p.ready))throw new ApiError(409,"Wait for every player to be ready.");
        this.start();
      }
    }
    const market=regionalMarket(this.db,this.reg,this.region);
    const local=this.houses.get(this.region)??"";
    const place=market.places.find(p=>p.id===local);
    const challenge=houseChallenge(this.db,local);
    const plan={...opposition(this.db,this.region,local,this.startingSites.get(this.region)),canPlace:!local && isCaptain && this.phase==="lobby"};
    return {phase:this.phase,region:this.region,round:this.round,shift:this.shift,captain:isCaptain,
      challenge,plan,sites:this.phase==="lobby"?district(this.db,this.region):undefined,
      role:me.role,ready:me.ready,seats,closeAt:this.closeAt,remaining:market.remaining,budget:market.budget,
      draw:place?.share??0,covers:market.served.get(this.house)??0,earnings:this.balance(id)-me.cash,
      team:[...this.players.values()].map(p=>({name:p.account.displayName,role:p.role,ready:p.ready})),
      score:this.report??(this.phase==="service"?this.measure():null)};
  }
}
