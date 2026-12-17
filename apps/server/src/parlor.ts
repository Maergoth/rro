import {randomUUID} from "node:crypto";
import {ApiError,type Database} from "./types.js";
import {games,homeFloors,type HomeLayout} from "./home-layout.js";
import {prepareOnce} from "./statements.js";

const venue=prepareOnce(`SELECT o.definition_id sku,o.grid_x x,o.grid_y y,o.rotation,s.id space,
  p.position_x px,p.position_y py FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
  JOIN object_instances o ON o.restaurant_id=s.restaurant_id
  JOIN sessions u ON u.character_id=p.character_id AND u.id=? AND u.expires_at>?
  WHERE p.character_id=? AND p.service_shift_id=? AND p.left_at IS NULL AND o.id=? AND o.state!='broken'
  AND o.wear<100 AND (p.kind='employee' OR p.away_from_table=1) AND s.state!='closed'`);
const house=prepareOnce(`SELECT v.x px,v.y py,v.floor,h.version,v.owner_id space
  FROM home_visitors v JOIN player_housing h ON h.character_id=v.owner_id
  JOIN sessions u ON u.id=v.session_id AND u.character_id=v.character_id AND u.expires_at>?
  WHERE v.character_id=? AND v.session_id=? AND v.visit_id=? AND v.expires_at>?`);
const plan=prepareOnce("SELECT layout_json FROM player_housing WHERE character_id=?");
type Peer={session:string;at:number;lease:string;key:string;walking:string;address:Message};
type Game={host:string;lease:string;viewers:Set<string>;frame:number[];seq:number;at:number};
type Message=Record<string,unknown>;

// A cabinet only exists online while occupied. No physics tick, save writes,
// awards, arbitrary strings or game data in ordinary room broadcasts.
export class Parlor {
  private peers=new Map<string,Peer>();
  private games=new Map<string,Game>();
  private sweep:NodeJS.Timeout|undefined;
  constructor(private db:Database){}
  private leave(id:string){
    const peer=this.peers.get(id);
    if(!peer)return;
    this.peers.delete(id);
    const game=this.games.get(peer.key);
    if(!game)return;
    if(game.host===id){
      for(const watcher of game.viewers)this.peers.delete(watcher);
      this.games.delete(peer.key);
    }else if(game.viewers.delete(id) && !game.viewers.size)game.frame=[];
  }
  private expire(now:number){
    for(const [id,p] of this.peers)if(now-p.at>5500)this.leave(id);
    if(this.games.size===0 && this.sweep){
      clearInterval(this.sweep);
      this.sweep=undefined;
    }
  }
  private location(id:string,session:string,b:Message,now:number,prior?:Peer){
    if(typeof b.objectId!=="string"||!b.objectId||b.objectId.length>96)return;
    const home=typeof b.visitId==="string";
    const row=home?house(this.db).get(now,id,session,String(b.visitId),now):
      venue(this.db).get(session,now,id,String(b.shiftId),b.objectId);
    if(!row)return;
    const key=JSON.stringify([home,row.space,row.floor??0,b.objectId,b.sku]);
    // Reuse a validated home placement until the floor, plan or player moves.
    const walking=JSON.stringify([row.version,row.px,row.py]);
    if(home && prior?.key===key && prior.walking===walking)return {key,walking};
    const piece=home?homeFloors(JSON.parse(String(plan(this.db).get(row.space!)!.layout_json)) as HomeLayout)
      [Number(row.floor)]?.objects.find(o=>o.id===b.objectId):row;
    const def=games.find(g=>g.id===b.sku);
    if(!piece || !def || (home?piece.definitionId:row.sku)!==def.id)return;
    const turned=Number(piece.rotation)%180!==0;
    const w=turned?def.height:def.width,h=turned?def.width:def.height;
    const dx=Math.max(0,Math.abs(Number(row.px)-Number(piece.x)-w/2)-w/2);
    const dy=Math.max(0,Math.abs(Number(row.py)-Number(piece.y)-h/2)-h/2);
    if(Math.hypot(dx,dy)>3.25)return;
    return {key,walking};
  }
  update(id:string,session:string,b:Message,now=Date.now()){
    if(b.action==="open")this.expire(now);
    const prior=this.peers.get(id);
    if(b.action!=="open"){
      if(!prior || prior.session!==session || prior.lease!==b.lease)return {ended:true};
      if(b.action==="leave" || now-prior.at>5500){
        this.leave(id);
        return {ended:true};
      }
      if(b.action!=="sync")throw new ApiError(400,"Choose a game action.");
    }
    const place=this.location(id,session,b,now,prior);
    if(!place || b.action!=="open" && prior?.key!==place.key){
      if(prior && b.action!=="open")this.leave(id);
      return {ended:true,message:"Stand close to a working machine."};
    }
    const {key,walking}=place;
    let game=this.games.get(key);
    if(b.action==="open"){
      if(prior && prior.key!==key)this.leave(id);
      // A room can be left, closed or revoked between heartbeats. A new
      // player shouldn't start watching a game whose host is already gone.
      if(game && game.host!==id){
        const host=this.peers.get(game.host);
        if(host && this.location(game.host,host.session,host.address,now,host)?.key!==key){
          this.leave(game.host);
          game=undefined;
        }
      }
      const lease=randomUUID();
      if(!game){
        game={host:id,lease,viewers:new Set(),frame:[],seq:0,at:now};
        this.games.set(key,game);
        this.sweep??=setInterval(()=>this.expire(Date.now()),2500).unref();
      }else if(game.host===id){
        game.frame=[];game.seq++;game.lease=lease;
      }else game.viewers.add(id);
      const {objectId,sku,visitId,shiftId}=b;
      this.peers.set(id,{session,at:now,lease,key,walking,address:{objectId,sku,visitId,shiftId}});
    }else if(prior && game){
      prior.at=now;
      prior.walking=walking;
      if(game.host===id && game.lease===b.lease && game.viewers.size && b.frame!==undefined && now-game.at>=100){
        if(!Array.isArray(b.frame) || b.frame.length>256 || !b.frame.every(n=>Number.isSafeInteger(n)&&Math.abs(n)<=2147483647))
          throw new ApiError(400,"Invalid game frame.");
        game.frame=b.frame;
        game.seq++;
        game.at=now;
      }
    }
    if(!game)return {ended:true};
    const watching=game.host!==id;
    return {watching,lease:this.peers.get(id)!.lease,viewers:game.viewers.size,seq:game.seq,
      ...(watching && b.seq!==game.seq?{frame:game.frame}:{})};
  }
}
