import {ApiError,type Database,type AuthenticatedAccount} from "./types.js";
import type {LiveService} from "./live-service.js";
import {leaveHome} from "./home-visits.js";
import {wallet} from "./wallet.js";

export class LocalPlayers {
  private locations=new Map<string,{at:number;location:string}>();
  private respawns=new Map<string,{expires:number;command:string}>();
  constructor(private db:Database,private live:LiveService){}

  list(){
    const now=Date.now();
    for(const [id,entry] of this.locations)if(entry.at<now-90000)this.locations.delete(id);
    for(const [id,order] of this.respawns)if(order.expires<now)this.respawns.delete(id);
    return this.db.prepare(`SELECT c.id,c.name,a.username,c.skill_points skillPoints,w.cash_cents cashCents,MAX(s.last_seen_at) lastSeen,
      (SELECT r.name FROM shift_presences p JOIN service_shifts sh ON sh.id=p.service_shift_id JOIN restaurants r ON r.id=sh.restaurant_id
        WHERE p.character_id=c.id AND p.left_at IS NULL LIMIT 1) restaurant,
      (SELECT owner.name FROM home_visitors h JOIN characters owner ON owner.id=h.owner_id WHERE h.character_id=c.id AND h.expires_at>? LIMIT 1) residence
      FROM sessions s JOIN characters c ON c.id=s.character_id JOIN accounts a ON a.id=c.account_id JOIN account_wallets w ON w.account_id=a.id
      WHERE s.expires_at>? AND s.last_seen_at>=? GROUP BY c.id ORDER BY a.username,c.name`).all(now,now,now-60000).map(p=>({
        id:p.id,name:p.name,username:p.username,cashCents:p.cashCents,skillPoints:p.skillPoints,lastSeen:p.lastSeen,
        location:p.restaurant?String(p.restaurant):p.residence?`${p.residence}'s home`:this.locations.get(String(p.id))?.location??"Location unavailable",
        respawnPending:this.respawns.has(String(p.id))}));
  }

  action(body:Record<string,unknown>){
    const id=String(body.id??"");
    if(!this.list().some(p=>p.id===id))throw new ApiError(404,"Player is no longer connected.");
    if(body.action==="respawn"){
      if(!this.locations.has(id))throw new ApiError(409,"Player must use the current client to receive respawn commands.");
      const now=Date.now();
      this.respawns.set(id,{expires:now+60000,command:String(now)});
      console.log(`[local-admin] Return home requested for ${id}`);
      return {message:"Return home queued. The player will receive it on their next check-in."};
    }
    const amount=body.amount;
    if(typeof amount!=="number"||!Number.isSafeInteger(amount)||amount<=0||amount>100000000)throw new ApiError(400,"Enter a positive amount within the allowed range.");
    if(body.action==="money"){
      this.db.prepare("UPDATE characters SET cash_cents=cash_cents+? WHERE id=?").run(amount,id);
      console.log(`[local-admin] Granted ${amount} cents to ${id}`);
      return {message:"Money granted to the account wallet.",...wallet(this.db,id)};
    }
    if(body.action==="skills"&&amount<=10000){
      this.db.prepare("UPDATE characters SET skill_points=skill_points+? WHERE id=?").run(amount,id);
      console.log(`[local-admin] Granted ${amount} skill points to ${id}`);
      return {message:"Skill points granted.",skillPoints:this.db.prepare("SELECT skill_points FROM characters WHERE id=?").get(id)?.skill_points};
    }
    throw new ApiError(400,"Unknown action or skill point amount exceeds 10,000.");
  }

  checkIn(account:AuthenticatedAccount,body:Record<string,unknown>){
    const id=account.characterId;
    this.locations.set(id,{at:Date.now(),location:String(body.location??"In game").slice(0,120)});
    let order=this.respawns.get(id);
    if(order&&(order.expires<Date.now()||body.respawnAck===order.command)){
      this.respawns.delete(id);
      order=undefined;
    }
    if(order){
      for(const row of this.db.prepare("SELECT service_shift_id FROM shift_presences WHERE character_id=? AND left_at IS NULL").all(id))
        this.live.leave(account,String(row.service_shift_id));
      leaveHome(this.db,id);
    }
    return {respawn:order?.command??null,...wallet(this.db,id),skillPoints:this.db.prepare("SELECT skill_points FROM characters WHERE id=?").get(id)?.skill_points};
  }
}
