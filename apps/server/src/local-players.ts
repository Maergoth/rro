import {ApiError,type Database,type AuthenticatedAccount} from "./types.js";
import type {LiveService} from "./live-service.js";
import {leaveHome} from "./home-visits.js";
import {wallet} from "./wallet.js";
import {transaction} from "./database.js";
import {reportFailure} from "./server-errors.js";
import {recordModeration} from "./account-export.js";
import {bringCityCar,cityPlayer} from "./city-presence.js";

export class LocalPlayers {
  private locations=new Map<string,{at:number;location:string}>();
  private respawns=new Map<string,{expires:number;command:string}>();
  constructor(private db:Database,private live:LiveService){}

  list(){
    const now=Date.now();
    for(const [id,entry] of this.locations)if(entry.at<now-90000)this.locations.delete(id);
    for(const [id,order] of this.respawns)if(order.expires<now)this.respawns.delete(id);
    return this.db.prepare(`SELECT c.id,c.name,a.id accountId,a.username,c.skill_points skillPoints,w.cash_cents cashCents,MAX(s.last_seen_at) lastSeen,
      (SELECT r.name FROM shift_presences p JOIN service_shifts sh ON sh.id=p.service_shift_id JOIN restaurants r ON r.id=sh.restaurant_id
        WHERE p.character_id=c.id AND p.left_at IS NULL LIMIT 1) restaurant,
      (SELECT owner.name FROM home_visitors h JOIN characters owner ON owner.id=h.owner_id WHERE h.character_id=c.id AND h.expires_at>? LIMIT 1) residence
      FROM sessions s JOIN characters c ON c.id=s.character_id JOIN accounts a ON a.id=c.account_id JOIN account_wallets w ON w.account_id=a.id
      WHERE s.expires_at>? AND s.last_seen_at>=? GROUP BY c.id ORDER BY a.username,c.name`).all(now,now,now-60000).map(p=>({
        id:p.id,name:p.name,accountId:p.accountId,username:p.username,cashCents:p.cashCents,skillPoints:p.skillPoints,lastSeen:p.lastSeen,online:true,banned:false,
        location:p.restaurant?String(p.restaurant):p.residence?`${p.residence}'s home`:this.locations.get(String(p.id))?.location??"Location unavailable",
        respawnPending:this.respawns.has(String(p.id))}));
  }

  accounts(search:string,page:number){
    const query=search.trim().slice(0,80);
    const offset=Math.max(0,Math.min(1000000,Math.floor(page)||0))*100;
    const online=new Map(this.list().map(p=>[String(p.id),p]));
    const rows=this.db.prepare(`SELECT a.id accountId,a.username,c.id,c.name,c.skill_points skillPoints,w.cash_cents cashCents,
      b.reason banReason,b.banned_at bannedAt
      FROM accounts a JOIN account_wallets w ON w.account_id=a.id
      LEFT JOIN characters c ON c.account_id=a.id AND c.retired_period IS NULL
      LEFT JOIN account_bans b ON b.account_id=a.id
      WHERE instr(lower(a.username),lower(?))>0 OR instr(lower(COALESCE(c.name,'')),lower(?))>0 OR ?=''
      ORDER BY a.username,c.created_at,c.id LIMIT 101 OFFSET ?`).all(query,query,query,offset);
    return {hasMore:rows.length>100,players:rows.slice(0,100).map(p=>{
      const active=online.get(String(p.id));
      return {...p,lastSeen:active?.lastSeen??null,online:!!active,banned:p.bannedAt!=null,
        location:active?.location??"Offline",respawnPending:active?.respawnPending??false};
    })};
  }

  action(body:Record<string,unknown>){
    const id=String(body.id??"");
    const character=this.db.prepare("SELECT account_id,name FROM characters WHERE id=? AND retired_period IS NULL").get(id);
    const accountId=String(body.accountId??character?.account_id??"");
    const account=this.db.prepare("SELECT id,username FROM accounts WHERE id=?").get(accountId);
    if(!account || (character && character.account_id!==accountId))throw new ApiError(404,"Account not found.");
    if(body.action==="kick"||body.action==="ban"||body.action==="unban")return this.moderate(accountId,String(account.username),body);
    if(body.action==="bring-car"){
      const now=Date.now(),player=cityPlayer(this.db,id,now);
      if(!character||!this.list().some(p=>p.id===id))throw new ApiError(404,"Player is no longer connected.");
      if(this.respawns.has(id))throw new ApiError(409,"Wait for the player to return home.");
      if(!player||!this.db.prepare("SELECT 1 FROM sessions WHERE id=? AND character_id=? AND account_id=? AND expires_at>?")
        .get(player.session,id,accountId,now))throw new ApiError(409,"Wait for the player to enter the world on foot.");
      const meters=bringCityCar(this.db,id,now);
      console.log(`[local-admin] Brought selected car to ${id} in ${player.regionId} (${meters} m)`);
      return {message:`${character.name}’s car is parked ${meters} m away. No charge.`};
    }
    if(body.action==="respawn"){
      if(!character||!this.list().some(p=>p.id===id))throw new ApiError(404,"Player is no longer connected.");
      if(!this.locations.has(id))throw new ApiError(409,"Player must use the current client to receive respawn commands.");
      const now=Date.now();
      this.respawns.set(id,{expires:now+60000,command:String(now)});
      console.log(`[local-admin] Return home requested for ${id}`);
      return {message:"Return home queued. The player will receive it on their next check-in."};
    }
    const amount=body.amount;
    if(typeof amount!=="number"||!Number.isSafeInteger(amount)||amount<=0||amount>100000000)throw new ApiError(400,"Enter a positive amount within the allowed range.");
    if(body.action==="money"){
      this.db.prepare("UPDATE account_wallets SET cash_cents=cash_cents+? WHERE account_id=?").run(amount,accountId);
      console.log(`[local-admin] Granted ${amount} cents to ${accountId}`);
      return {message:"Money granted to the account wallet.",cashCents:this.db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?").get(accountId)?.cash_cents};
    }
    if(body.action==="skills"&&amount<=10000){
      if(!character)throw new ApiError(404,"Choose an active character.");
      this.db.prepare("UPDATE characters SET skill_points=skill_points+? WHERE id=?").run(amount,id);
      console.log(`[local-admin] Granted ${amount} skill points to ${id}`);
      return {message:"Skill points granted.",skillPoints:this.db.prepare("SELECT skill_points FROM characters WHERE id=?").get(id)?.skill_points};
    }
    throw new ApiError(400,"Unknown action or skill point amount exceeds 10,000.");
  }

  private moderate(accountId:string,username:string,body:Record<string,unknown>){
    if(body.action==="unban"){
      transaction(this.db,()=>{
        if(this.db.prepare("DELETE FROM account_bans WHERE account_id=?").run(accountId).changes)
          recordModeration(this.db,accountId,"unban");
      });
      console.log(`[local-admin] Unbanned ${accountId}`);
      return {message:`${username} can sign in again.`};
    }
    const banned=body.action==="ban";
    const reason=String(body.reason??"").replace(/[\u0000-\u001f\u007f]/g," ").trim().slice(0,240)||"Contact the server administrator.";
    const characters=this.db.prepare("SELECT id,name FROM characters WHERE account_id=?").all(accountId);
    transaction(this.db,()=>{
      if(banned)this.db.prepare(`INSERT INTO account_bans(account_id,reason,banned_at) VALUES(?,?,?)
        ON CONFLICT(account_id) DO UPDATE SET reason=excluded.reason,banned_at=excluded.banned_at`).run(accountId,reason,Date.now());
      recordModeration(this.db,accountId,banned?"ban":"kick",reason);
      this.db.prepare("DELETE FROM sessions WHERE account_id=?").run(accountId);
    });
    this.live.emit("account-revoked",accountId,banned);
    for(const character of characters){
      const id=String(character.id);
      this.locations.delete(id);this.respawns.delete(id);
      leaveHome(this.db,id);
      const account={id:accountId,username,characterId:id,displayName:String(character.name)};
      for(const row of this.db.prepare("SELECT service_shift_id FROM shift_presences WHERE character_id=? AND left_at IS NULL").all(id)){
        try{this.live.leave(account,String(row.service_shift_id));}catch(error){reportFailure("local-admin.leave",error);}
      }
    }
    console.log(`[local-admin] ${banned?"Banned":"Kicked"} ${accountId}${banned?`: ${reason}`:""}`);
    return {message:banned?`${username} is banned until you unban them.`:`${username} was signed out of all sessions.`};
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
