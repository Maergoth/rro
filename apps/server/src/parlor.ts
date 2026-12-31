import {randomUUID} from "node:crypto";
import {ApiError,type Database} from "./types.js";
import {furnitureById,games,homeFloors,type HomeLayout} from "./home-layout.js";
import {cityPlayer} from "./city-presence.js";
import {prepareOnce} from "./statements.js";
import {STOREY} from "./commercial-walk.js";
import {holdStakes,recoverStakes,settleStakes} from "./parlor-stakes.js";
import {PoolMatch} from "./parlor-pool.js";
import {DartsMatch} from "./parlor-darts.js";
import {PinballRound} from "./parlor-pinball.js";

const venue=prepareOnce(`SELECT o.definition_id sku,o.grid_x x,o.grid_y y,o.rotation,s.id space,
  p.position_x px,p.position_y py FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
  JOIN object_instances o ON o.restaurant_id=s.restaurant_id
  JOIN sessions u ON u.character_id=p.character_id AND u.id=? AND u.expires_at>?
  WHERE p.character_id=? AND p.service_shift_id=? AND p.left_at IS NULL AND o.id=? AND o.state!='broken'
  AND abs(p.elevation-o.level*${STOREY})<0.5
  AND o.wear<100 AND (p.kind='employee' OR p.away_from_table=1) AND s.state!='closed'`);
const house=prepareOnce(`SELECT v.x px,v.y py,v.floor,h.version,v.owner_id space
  FROM home_visitors v JOIN player_housing h ON h.character_id=v.owner_id
  JOIN sessions u ON u.id=v.session_id AND u.character_id=v.character_id AND u.expires_at>?
  WHERE v.character_id=? AND v.session_id=? AND v.visit_id=? AND v.expires_at>?`);
// Street visits never expose the visit token. Resolve it once from the
// accepted presence, then use the same placement, lease and stake checks.
const streetVisit=prepareOnce(`SELECT v.visit_id FROM home_visitors v
  JOIN residential_sites s ON s.character_id=v.owner_id
  JOIN player_housing h ON h.character_id=v.owner_id
  WHERE v.character_id=? AND v.session_id=? AND v.visit_id LIKE 'city-%'
    AND v.expires_at>? AND v.owner_id=? AND s.site_id=? AND h.version=? AND s.region_id=?`);
const plan=prepareOnce("SELECT layout_json FROM player_housing WHERE character_id=?");
const character=prepareOnce("SELECT name,cash_cents FROM characters WHERE id=?");
const leaseMs=5500, requestMs=20000, moveMs=90000;
type Peer={session:string;at:number;lease:string;key:string;walking:string;address:Message;name:string;notice?:string;cooldown?:number;refresh?:boolean};
type Terms={rules:"nine"|"eight"|"301"|"pin";stakeCents:number};
type Match={guest:string;turn:number;serial:number;finished:boolean;deadline:number;start:number;again?:string;
  terms?:Terms;hold?:string;started?:boolean;draw?:boolean;pool?:PoolMatch;darts?:DartsMatch;pin?:PinballRound;scores?:number[]};
type Game={host:string;viewers:Set<string>;frame:number[];seq:number;at:number;epoch:number;
  request?:{id:string;guest:string;expires:number;terms?:Terms};match?:Match;
  soloReplay?:{before:number[];shot:number[];start:number}};
type Message=Record<string,unknown>;

function proposed(b:Message):Terms|undefined{
  if(b.rules===undefined && b.stakeCents===undefined)return;
  const choices=b.sku==="pool-table"?["nine","eight"]:b.sku==="dart-board"?["301"]:["pin"];
  if(typeof b.rules!=="string" || !choices.includes(b.rules) || ![0,500,2500,10000].includes(b.stakeCents as number))
    throw new ApiError(400,"Choose a game and wager.");
  return {rules:b.rules as Terms["rules"],stakeCents:b.stakeCents as number};
}

// Pose-only compatibility for solo play and older free matches. A wager
// always requires server-scored turns and never accepts a client score.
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

// No idle physics tick, cabinet data in ordinary room broadcasts or writes
// for non-wagered games.
export class Parlor {
  private static worlds=new WeakMap<Database,Parlor>();
  // Room owners and visiting editors must settle their own wagers before
  // they can remove the cabinet or expel the other player. A third-party
  // owner can still revoke access immediately and both players get refunds.
  static checkHomeEdit(db:Database,id:string,owner?:string,opponent?:string){
    const service=this.worlds.get(db),peer=service?.peers.get(id);
    if(!service || !peer?.address.visitId)return;
    const game=service.games.get(peer.key),m=game?.match;
    if(!game || !m?.hold || id!==game.host && id!==m.guest)return;
    if(owner!==undefined && JSON.parse(peer.key)[1]!==owner)return;
    if(opponent!==undefined && opponent!==(game.host===id?m.guest:game.host))return;
    throw new ApiError(409,"Finish your wager or forfeit before changing this room.");
  }
  private peers=new Map<string,Peer>();
  private games=new Map<string,Game>();
  private sweep:NodeJS.Timeout|undefined;
  constructor(private db:Database,private starterCash=500000){
    recoverStakes(db);
    Parlor.worlds.set(db,this);
  }
  private notice(id:string,text:string){
    const peer=this.peers.get(id);
    if(peer)peer.notice=text;
  }
  private settle(game:Game,winner?:number){
    const m=game.match;
    if(!m?.hold)return;
    settleStakes(this.db,m.hold,winner);
    delete m.hold;
    for(const id of [game.host,m.guest]){
      const p=this.peers.get(id);
      if(p)p.refresh=true;
    }
  }
  private interrupt(game:Game,id:string,now:number,revoked=false){
    const m=game.match;
    if(!m?.hold)return;
    const other=id===game.host?m.guest:game.host;
    const peer=this.peers.get(other);
    const forfeit=m.started && !revoked && peer && now-peer.at<=leaseMs &&
      this.location(other,peer.session,peer.address,now,peer)?.key===peer.key;
    this.settle(game,forfeit?(other===game.host?0:1):undefined);
    this.notice(other,forfeit?"Opponent left · You won the pot":"Game interrupted · Wager refunded");
    this.notice(id,forfeit?"Match forfeited":"Wager refunded");
  }
  private reset(game:Game,now:number,guest?:string,terms?:Terms,hold?:string){
    this.settle(game);
    delete game.request;
    delete game.match;
    delete game.soloReplay;
    if(guest)game.match={guest,turn:0,serial:0,start:0,finished:false,deadline:now+moveMs};
    game.frame=[];game.seq++;game.epoch++;game.at=now-100;
    if(game.match && terms){
      const match=game.match;
      match.terms=terms;
      if(hold){
        match.hold=hold;
        for(const id of [game.host,match.guest])this.peers.get(id)!.refresh=true;
      }
      if(terms.rules==="pin"){
        match.pin=new PinballRound(now);
        match.scores=[0,0];
        game.frame=match.pin.frame();
      }else if(terms.rules==="301"){
        match.darts=new DartsMatch();
        game.frame=match.darts.frame();
      }else{
        match.pool=new PoolMatch(terms.rules==="eight");
        game.frame=match.pool.frame();
      }
    }
  }
  private leave(id:string,now:number,revoked=false){
    const peer=this.peers.get(id);
    if(!peer)return;
    const game=this.games.get(peer.key);
    const paid=game?.match?.hold;
    if(game && (game.host===id || game.match?.guest===id))this.interrupt(game,id,now,revoked);
    this.peers.delete(id);
    if(!game)return;
    if(game.host===id){
      if(game.match?.terms?.stakeCents && this.peers.has(game.match.guest)){
        game.host=game.match.guest;
        game.viewers.delete(game.host);
        this.reset(game,now);
        return;
      }
      for(const watcher of game.viewers)this.peers.delete(watcher);
      this.games.delete(peer.key);
    }else{
      game.viewers.delete(id);
      if(game.request?.guest===id)delete game.request;
      if(game.match?.guest===id){
        if(!paid)this.notice(game.host,peer.name+" left · Solo play");
        this.reset(game,peer.at);
      }else if(!game.viewers.size){
        game.frame=[];
        delete game.soloReplay;
      }
    }
  }
  private expire(now:number){
    if(!this.db.isOpen){
      if(this.sweep)clearInterval(this.sweep);
      return;
    }
    for(const [id,p] of this.peers)if(now-p.at>leaseMs)this.leave(id,now);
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
    if(!piece || !def)return;
    // A home cabinet's saved design selects its rules. Venue games keep
    // using the exact commercial SKU and the existing condition checks.
    const game=home?furnitureById.get(String(piece.definitionId))?.category:row.sku;
    if(game!==def.id)return;
    const turned=Number(piece.rotation)%180!==0;
    const w=turned?def.height:def.width,h=turned?def.width:def.height;
    const dx=Math.max(0,Math.abs(Number(row.px)-Number(piece.x)-w/2)-w/2);
    const dy=Math.max(0,Math.abs(Number(row.py)-Number(piece.y)-h/2)-h/2);
    if(Math.hypot(dx,dy)>3.25)return;
    return {key,walking};
  }
  private revoked(id:string,prior:Peer,now:number){
    const {visitId,shiftId,objectId}=prior.address;
    if(!visitId)return !venue(this.db).get(prior.session,now,id,String(shiftId),String(objectId));
    const row=house(this.db).get(now,id,prior.session,String(visitId),now);
    if(row)return row.version!==JSON.parse(prior.walking)[0];
    const owner=String(JSON.parse(prior.key)[1]);
    // An owner cannot revoke their own access, or revoke their opponent's
    // key while playing. Leaving a paid game that way is still a forfeit.
    const game=this.games.get(prior.key);
    return owner!==game?.host && owner!==game?.match?.guest;
  }
  private nearby(id:string,key:string,now:number){
    const peer=this.peers.get(id);
    if(!peer || now-peer.at>leaseMs || this.location(id,peer.session,peer.address,now,peer)?.key!==key){
      if(peer?.key===key)this.leave(id,now,now-peer.at<=leaseMs && this.revoked(id,peer,now));
      return false;
    }
    return true;
  }
  private score(game:Game,m:Match,now:number,turn:number,finished:boolean,frame:number[]){
    const host=this.peers.get(game.host);
    if(!host || !this.nearby(game.host,host.key,now) || !this.nearby(m.guest,host.key,now))return;
    if(finished)this.settle(game,m.draw?undefined:turn);
    m.turn=turn;m.finished=finished;m.deadline=now+moveMs;m.serial++;
    game.frame=frame;game.seq++;game.at=now;
  }
  private pinEnd(game:Game,m:Match,now:number){
    if(!m.pin || !m.scores)return;
    m.scores[m.turn]=m.pin.score;
    if(!m.turn){
      m.pin=new PinballRound(now);
      this.score(game,m,now,1,false,m.pin.frame());
    }else{
      m.draw=m.scores[0]===m.scores[1];
      const frame=m.pin.frame();
      frame[1]=3;
      this.score(game,m,now,m.scores[0]!>m.scores[1]!?0:1,true,frame);
    }
  }
  private verified(game:Game,m:Match,b:Message,now:number){
    if(m.pool){
      if(!m.pool.replay && b.shot!==undefined){
        if(!m.pool.start(b.shot,now))throw new ApiError(400,"Invalid stroke.");
        m.started=true;game.seq++;m.deadline=now+moveMs;
      }
    }else if(m.darts){
      const released=m.darts.releasedAt;
      if(m.darts.play(b,now)){
        m.started=m.darts.started;
        if(m.darts.releasedAt!==released)m.deadline=now+moveMs;
        const frame=m.darts.frame();
        if(m.darts.turn!==m.turn || m.darts.finished)this.score(game,m,now,m.darts.turn,m.darts.finished,frame);
        else {game.frame=frame;game.seq++;}
      }
    }else if(m.pin && m.pin.run(b.inputs,now)){
      if(m.pin.launched)m.started=true;
      m.scores![m.turn]=m.pin.score;
      if(m.pin.finished)this.pinEnd(game,m,now);
      else {game.frame=m.pin.frame();game.seq++;}
    }
  }
  private play(game:Game,id:string,peer:Peer,b:Message,now:number){
    const host=id===game.host, request=game.request, match=game.match;
    const seat=host?0:match?.guest===id?1:-1;
    if((b.epoch??0)!==game.epoch)return;
    if(b.action==="sync"){
      if(match?.terms){
        if(!match.finished && seat===match.turn && b.serial===match.serial)this.verified(game,match,b,now);
        return;
      }
      if(!match && host && b.sku==="pool-table" && b.shot!==undefined && game.viewers.size){
        const before=readFrame(b.before,true).frame;
        if(![56,81].includes(before.length) || !Array.isArray(b.shot) || b.shot.length!==4 ||
          !b.shot.every(n=>Number.isSafeInteger(n) && Math.abs(n)<32000))throw new ApiError(400,"Invalid stroke.");
        const elapsed=b.replayMs??0;
        if(typeof elapsed!=="number" || !Number.isSafeInteger(elapsed) || elapsed<0 || elapsed>12500)
          throw new ApiError(400,"Invalid replay time.");
        game.soloReplay={before,shot:b.shot,start:now-elapsed};
        game.frame=before;game.seq++;game.at=now;
        return;
      }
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
      delete game.soloReplay;
      game.frame=shot.frame;game.seq++;game.at=now;
      return;
    }
    if(match){
      if(b.action==="solo" && host){
        this.notice(match.guest,"Host returned to solo play");
        this.interrupt(game,id,now);
        this.reset(game,now);
      }else if(b.action==="rematch" && seat>=0 && match.finished && !match.terms?.stakeCents){
        if(match.again && match.again!==id && this.nearby(match.again,peer.key,now))this.reset(game,now,match.guest,match.terms);
        else match.again=id;
      }
      return;
    }
    if(b.action==="ask" && !host && !request){
      const terms=proposed(b);
      if(b.sku==="pinball" && !terms)return;
      if((peer.cooldown??0)>now){peer.notice="Please wait before asking again";return;}
      game.request={id:randomUUID(),guest:id,expires:now+requestMs,...(terms?{terms}:{})};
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
      if(!this.nearby(request.guest,peer.key,now)){peer.notice="Player unavailable";return;}
      const terms=request.terms;
      if(terms && (terms.stakeCents!==b.stakeCents || terms.rules!==b.rules)){
        peer.notice="Review the current wager and rules.";return;
      }
      if(terms?.stakeCents){
        try{holdStakes(this.db,request.id,id,request.guest,terms.stakeCents,this.starterCash);}
        catch(error){
          if(!(error instanceof ApiError))throw error;
          peer.notice=error.message;
          this.notice(request.guest,error.message);
          delete game.request;
          return;
        }
      }
      this.reset(game,now,request.guest,terms,terms?.stakeCents?request.id:undefined);
    }
  }
  update(id:string,session:string,b:Message,now=Date.now()){
    const open=b.action==="open";
    if(open)this.expire(now);
    const prior=this.peers.get(id);
    if(!open){
      if(!prior || prior.session!==session || prior.lease!==b.lease)return {ended:true};
      if(b.action==="leave" || now-prior.at>leaseMs){
        this.leave(id,now);
        return {ended:true,...this.refresh(id,prior)};
      }
      if(!["sync","ask","accept","decline","cancel","solo","rematch"].includes(String(b.action)))
        throw new ApiError(400,"Choose a game action.");
    }
    if(open && b.street===true){
      const player=cityPlayer(this.db,id,now);
      if(!player?.visiting||player.session!==session||player.journey!==b.journey||player.mode!=="foot")
        return {ended:true,message:"Walk inside this home first."};
      const visitId=streetVisit(this.db).get(id,session,now,String(b.ownerId),String(b.siteId),Number(b.version),player.regionId)?.visit_id;
      if(!visitId)return {ended:true,message:"This home changed. Check the game again."};
      b={...b,visitId};
    }else if(!open && prior?.address.street===true){
      b={...b,visitId:prior.address.visitId};
    }else if(typeof b.visitId==="string" && b.visitId.startsWith("city-")){
      return {ended:true,message:"Use the machine in the room."};
    }
    const place=this.location(id,session,b,now,prior);
    if(!place || !open && prior?.key!==place.key){
      // Trust the leased address only. A player cannot switch a submitted
      // cabinet ID or move to another floor to manufacture a refund.
      if(prior && !open){
        const here=this.location(id,session,prior.address,now,prior);
        this.leave(id,now,!here && this.revoked(id,prior,now));
        return {ended:true,message:prior.notice??"Stand close to a working machine.",...this.refresh(id,prior)};
      }
      return {ended:true,message:"Stand close to a working machine."};
    }
    const {key,walking}=place;
    let game=this.games.get(key);
    if(open){
      if(prior && prior.key!==key)this.leave(id,now);
      // A cabinet can have been revoked before the last heartbeat expires.
      if(game && game.host!==id && !this.nearby(game.host,key,now))game=this.games.get(key);
      if(!game){
        game={host:id,viewers:new Set(),frame:[],seq:0,at:now,epoch:0};
        this.games.set(key,game);
        this.sweep??=setInterval(()=>this.expire(Date.now()),2500).unref();
      }else if(game.host===id){
        // A fresh open rotates the lease. Never transfer consent or resume
        // a half-simulated shot on a replacement connection.
        if(game.match)this.notice(game.match.guest,"Host returned to solo play");
        this.interrupt(game,id,now);
        this.reset(game,now);
      }else{
        if(prior?.key===key)this.leave(id,now);
        game.viewers.add(id);
      }
      const {objectId,sku,visitId,shiftId}=b;
      const name=String(character(this.db).get(id)?.name??"Player");
      this.peers.set(id,{session,at:now,lease:randomUUID(),key,walking,address:{objectId,sku,visitId,shiftId,street:b.street===true},name});
    }else if(prior && game){
      prior.at=now;
      prior.walking=walking;
      const other=id===game.host?game.match?.guest:game.host;
      if(other && now-(this.peers.get(other)?.at??0)>leaseMs)this.leave(other,now);
      if(this.games.get(key)!==game)return {ended:true,message:prior.notice,...this.refresh(id,prior)};
      if(game.request && game.request.expires<=now){
        this.notice(game.request.guest,"Request expired");
        delete game.request;
      }
      const active=game.match;
      if(active?.pool?.advance(now))this.score(game,active,now,active.pool.turn,active.pool.finished,active.pool.frame());
      if(game.match && !game.match.finished && game.match.deadline<=now){
        if(game.match.pin && game.match.pin.launched)this.pinEnd(game,game.match,now);
        else{
          this.notice(game.host,"Match timed out · Solo play");
          this.notice(game.match.guest,"Match timed out");
          this.interrupt(game,game.match.turn?game.match.guest:game.host,now);
          this.reset(game,now);
        }
      }
      this.play(game,id,prior,b,now);
    }
    const peer=this.peers.get(id);
    if(!game || !peer)return {ended:true,...(prior?{message:prior.notice,...this.refresh(id,prior)}:{})};
    const host=id===game.host, request=game.request, match=game.match;
    const seat=host?0:match?.guest===id?1:-1;
    const watching=match?match.finished || seat!==match.turn:!host;
    const notice=peer.notice;
    delete peer.notice;
    const changed=match && (match.serial!==b.serial || game.epoch!==b.epoch);
    const replay=match?.pool?.replay??game.soloReplay;
    const update=watching && (b.seq!==game.seq || open) || changed;
    return {watching,lease:peer.lease,epoch:game.epoch,viewers:game.viewers.size-(match?1:0),seq:game.seq,
      hostName:this.peers.get(game.host)?.name,
      ...this.refresh(id,peer),
      ...(notice?{notice}:{}),
      ...(!match && !request && peer.cooldown && peer.cooldown>now?{retry:Math.ceil((peer.cooldown-now)/1000)}:{}),
      ...(request?(host || request.guest===id?{request:request.id,terms:request.terms,applicant:this.peers.get(request.guest)?.name}: {busy:true}):{}),
      ...(match?{match:{seat,turn:match.turn,serial:match.serial,finished:match.finished,
        ...match.terms,...(match.scores?{scores:match.scores,draw:!!match.draw}:{}),
        names:[this.peers.get(game.host)?.name,this.peers.get(match.guest)?.name],
        ...(match.again?{again:match.again===id?"sent":"received"}:{}),
        ...(!match.finished && match.deadline-now<=15000?{seconds:Math.ceil((match.deadline-now)/1000)}:{})}}:{}),
      ...(match?.pin && !watching && !changed && b.inputs?{snapshot:match.pin.snapshot(),frame:game.frame}:{}),
      ...(update && replay?{replay:{before:replay.before,shot:replay.shot,elapsed:now-replay.start}}:
        update?{frame:game.frame}:{})};
  }
  private refresh(id:string,peer:Peer){
    if(!peer.refresh)return {};
    delete peer.refresh;
    return {cashCents:Number(character(this.db).get(id)?.cash_cents??0)};
  }
}
