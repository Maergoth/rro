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
const character=prepareOnce("SELECT name FROM characters WHERE id=?");
const leaseMs=5500, requestMs=20000, moveMs=90000;
type Peer={session:string;at:number;lease:string;key:string;walking:string;address:Message;name:string;notice?:string;cooldown?:number};
type Match={guest:string;turn:number;serial:number;finished:boolean;deadline:number;start:number;again?:string};
type Game={host:string;viewers:Set<string>;frame:number[];seq:number;at:number;epoch:number;
  request?:{id:string;guest:string;expires:number};match?:Match};
type Message=Record<string,unknown>;

// The active client simulates a shot or visit. Pass control only at rest,
// never from a rolling/flight pose. No awards depend on a client's scores.
function readFrame(input:unknown,pool:boolean,match?:Match,previous:number[]=[]){
  function invalid():never{throw new ApiError(400,"Invalid game frame.");}
  if(!Array.isArray(input) || !input.length || input.length>256 ||
    !input.every(n=>Number.isSafeInteger(n)&&Math.abs(n)<=2147483647))return invalid();
  if(!match)return {frame:input as number[]};
  const actor=match.turn,other=1-actor;
  const turn=Number(input[pool?2:3]),phase=Number(input[pool?4:1]);
  const moves=Number(input[pool?3:8+actor]),old=previous[pool?3:8+actor]??0;
  if(input[0]!==1 || input[pool?1:2]!==1 || (turn!==actor && turn!==other) || phase<0 ||
      moves<old || input.some(n=>Math.abs(n)>(pool?20000:1000000)))return invalid();
  const finished=phase===(pool?3:5);
  if(pool){
    const result=Number(input[5]);
    if(input.length!==56 || phase>3 || result<0 || result>10 || input[6]<1 || input[6]>9 ||
      input[7]<0 || input[7]>3 || input[8]<0 || input[8]>3 ||
      finished && result!==(turn===actor?8:10) ||
      turn!==actor && (phase===1 || input[14] || input.some((n,i)=>i>=16 && i%4>=2 && n!==0)))return invalid();
  }else{
    const hits=Number(input[16]);
    if(phase>5 || hits<0 || hits>3 || input.length!==17+hits*3 || input[4]<0 || input[4]>301 ||
      input[5]<0 || input[5]>301 || input[4+other]!==(previous[4+other]??301) ||
      input[8+other]!==(previous[8+other]??0) || moves-match.start>3 ||
      (finished && input[4+actor]!==0) || turn!==actor && (phase!==0 || hits!==0 || input[6]!==input[4+other]))return invalid();
    for(let i=17;i<input.length;i+=3){
      const hit=Number(input[i]);
      if(![0,25,125].includes(hit) && !(hit>0 && hit<=220 && hit%100>=1 && hit%100<=20))return invalid();
    }
  }
  if((turn!==actor || finished) && moves<=match.start)return invalid();
  return {frame:input as number[],turn,finished,moved:moves>old,next:pool?moves:Number(input[8+turn])};
}

// A cabinet only exists online while occupied. No physics tick, save writes,
// awards, arbitrary strings or game data in ordinary room broadcasts.
export class Parlor {
  private peers=new Map<string,Peer>();
  private games=new Map<string,Game>();
  private sweep:NodeJS.Timeout|undefined;
  constructor(private db:Database){}
  private notice(id:string,text:string){
    const peer=this.peers.get(id);
    if(peer)peer.notice=text;
  }
  private reset(game:Game,now:number,guest?:string){
    delete game.request;
    delete game.match;
    if(guest)game.match={guest,turn:0,serial:0,start:0,finished:false,deadline:now+moveMs};
    game.frame=[];game.seq++;game.epoch++;game.at=now-100;
  }
  private leave(id:string){
    const peer=this.peers.get(id);
    if(!peer)return;
    this.peers.delete(id);
    const game=this.games.get(peer.key);
    if(!game)return;
    if(game.host===id){
      for(const watcher of game.viewers)this.peers.delete(watcher);
      this.games.delete(peer.key);
    }else{
      game.viewers.delete(id);
      if(game.request?.guest===id)delete game.request;
      if(game.match?.guest===id){
        this.notice(game.host,peer.name+" left · Solo play");
        this.reset(game,peer.at);
      }else if(!game.viewers.size)game.frame=[];
    }
  }
  private expire(now:number){
    for(const [id,p] of this.peers)if(now-p.at>leaseMs)this.leave(id);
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
  private nearby(id:string,key:string,now:number){
    const peer=this.peers.get(id);
    if(!peer || now-peer.at>leaseMs || this.location(id,peer.session,peer.address,now,peer)?.key!==key){
      if(peer?.key===key)this.leave(id);
      return false;
    }
    return true;
  }
  private play(game:Game,id:string,peer:Peer,b:Message,now:number){
    const host=id===game.host, request=game.request, match=game.match;
    const seat=host?0:match?.guest===id?1:-1;
    if((b.epoch??0)!==game.epoch)return;
    if(b.action==="sync"){
      if(b.frame===undefined || !game.viewers.size || (match?
        seat!==match.turn || match.finished || b.serial!==match.serial:!host))return;
      const shot=readFrame(b.frame,b.sku==="pool-table",match,game.frame);
      if(now-game.at<100 && (!match || shot.turn===match.turn && !shot.finished))return;
      if(match && shot.turn!==undefined){
        if(shot.turn!==match.turn || shot.finished){
          // Recheck the next player at the boundary, including a revoked key
          // or a disconnected visitor whose HTTP lease hasn't expired yet.
          if(!this.nearby(host?match.guest:game.host,peer.key,now))return;
          match.turn=shot.turn;
          match.start=shot.next;
          match.serial++;
          match.finished=shot.finished;
          match.deadline=now+moveMs;
        }else if(shot.moved)match.deadline=now+moveMs;
      }
      game.frame=shot.frame;game.seq++;game.at=now;
      return;
    }
    if(match){
      if(b.action==="solo" && host){
        this.notice(match.guest,"Host returned to solo play");
        this.reset(game,now);
      }else if(b.action==="rematch" && seat>=0 && match.finished){
        if(match.again && match.again!==id && this.nearby(match.again,peer.key,now))this.reset(game,now,match.guest);
        else match.again=id;
      }
      return;
    }
    if(b.action==="ask" && !host && !request && b.sku!=="pinball"){
      if((peer.cooldown??0)>now){peer.notice="Please wait before asking again";return;}
      game.request={id:randomUUID(),guest:id,expires:now+requestMs};
      return;
    }
    if(!request || request.id!==b.request)return;
    if(b.action==="cancel" && request.guest===id){
      delete game.request;
    }else if(host && b.action==="decline"){
      this.notice(request.guest,"Host declined");
      const player=this.peers.get(request.guest);
      if(player)player.cooldown=now+8000;
      delete game.request;
    }else if(host && b.action==="accept"){
      if(this.nearby(request.guest,peer.key,now))this.reset(game,now,request.guest);
      else peer.notice="Player unavailable";
    }
  }
  update(id:string,session:string,b:Message,now=Date.now()){
    const open=b.action==="open";
    if(open)this.expire(now);
    const prior=this.peers.get(id);
    if(!open){
      if(!prior || prior.session!==session || prior.lease!==b.lease)return {ended:true};
      if(b.action==="leave" || now-prior.at>leaseMs){
        this.leave(id);
        return {ended:true};
      }
      if(!["sync","ask","accept","decline","cancel","solo","rematch"].includes(String(b.action)))
        throw new ApiError(400,"Choose a game action.");
    }
    const place=this.location(id,session,b,now,prior);
    if(!place || !open && prior?.key!==place.key){
      if(prior && !open)this.leave(id);
      return {ended:true,message:"Stand close to a working machine."};
    }
    const {key,walking}=place;
    let game=this.games.get(key);
    if(open){
      if(prior && prior.key!==key)this.leave(id);
      // A cabinet can have been revoked before the last heartbeat expires.
      if(game && game.host!==id && !this.nearby(game.host,key,now))game=undefined;
      if(!game){
        game={host:id,viewers:new Set(),frame:[],seq:0,at:now,epoch:0};
        this.games.set(key,game);
        this.sweep??=setInterval(()=>this.expire(Date.now()),2500).unref();
      }else if(game.host===id){
        // A fresh open rotates the lease. Never transfer consent or resume
        // a half-simulated shot on a replacement connection.
        if(game.match)this.notice(game.match.guest,"Host returned to solo play");
        this.reset(game,now);
      }else{
        if(prior?.key===key)this.leave(id);
        game.viewers.add(id);
      }
      const {objectId,sku,visitId,shiftId}=b;
      const name=String(character(this.db).get(id)?.name??"Player");
      this.peers.set(id,{session,at:now,lease:randomUUID(),key,walking,address:{objectId,sku,visitId,shiftId},name});
    }else if(prior && game){
      prior.at=now;
      prior.walking=walking;
      const other=id===game.host?game.match?.guest:game.host;
      if(other && now-(this.peers.get(other)?.at??0)>leaseMs)this.leave(other);
      if(this.games.get(key)!==game)return {ended:true};
      if(game.request && game.request.expires<=now){
        this.notice(game.request.guest,"Request expired");
        delete game.request;
      }
      if(game.match && !game.match.finished && game.match.deadline<=now){
        this.notice(game.host,"Match timed out · Solo play");
        this.notice(game.match.guest,"Match timed out");
        this.reset(game,now);
      }
      this.play(game,id,prior,b,now);
    }
    const peer=this.peers.get(id);
    if(!game || !peer)return {ended:true};
    const host=id===game.host, request=game.request, match=game.match;
    const seat=host?0:match?.guest===id?1:-1;
    const watching=match?match.finished || seat!==match.turn:!host;
    const notice=peer.notice;
    delete peer.notice;
    const changed=match && (match.serial!==b.serial || game.epoch!==b.epoch);
    return {watching,lease:peer.lease,epoch:game.epoch,viewers:game.viewers.size-(match?1:0),seq:game.seq,
      ...(notice?{notice}:{}),
      ...(!match && !request && peer.cooldown && peer.cooldown>now?{retry:Math.ceil((peer.cooldown-now)/1000)}:{}),
      ...(request?(host || request.guest===id?{request:request.id,applicant:this.peers.get(request.guest)?.name}: {busy:true}):{}),
      ...(match?{match:{seat,turn:match.turn,serial:match.serial,finished:match.finished,
        names:[this.peers.get(game.host)?.name,this.peers.get(match.guest)?.name],
        ...(match.again?{again:match.again===id?"sent":"received"}:{}),
        ...(!match.finished && match.deadline-now<=15000?{seconds:Math.ceil((match.deadline-now)/1000)}:{})}}:{}),
      ...((watching && b.seq!==game.seq || changed || open && watching)?{frame:game.frame}:{})};
  }
}
