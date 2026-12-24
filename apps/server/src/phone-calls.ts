import {WebSocket} from "ws";
import {randomInt} from "node:crypto";
import {ApiError,type Database,type AuthenticatedAccount} from "./types.js";
import {hasPhone} from "./household.js";
import {unreadPhone,type PhoneUpdate} from "./phone.js";
import {reportFailure} from "./server-errors.js";

type Device=WebSocket & {account?:AuthenticatedAccount;sessionId?:string};
type Handset={socket:Device;id:string;name:string;lastDial:number;lastPulse:number};
type Call={caller:Handset;callee:Handset;id:number;active:boolean;ring?:NodeJS.Timeout};

// A handset is its own authenticated connection. Never route voice by room,
// by an untrusted destination in a frame, or to other sessions on the account.
export class PhoneCalls {
  private devices=new Map<string,Set<Handset>>();
  private sockets=new WeakMap<Device,Handset>();
  private calls=new Map<string,Call>();
  private authorized;

  constructor(private db:Database,private current:(s:Device)=>boolean,
    private send:(s:WebSocket,payload:unknown)=>void,private bytes:(s:WebSocket,payload:Buffer)=>void){
    // A single prepared read checks both session bindings and the contact
    // before forwarding each packet. No writes or simulation work per frame.
    this.authorized=db.prepare(`SELECT 1 FROM contacts f
      JOIN sessions a ON a.id=? AND a.character_id=? AND a.expires_at>?
      JOIN sessions b ON b.id=? AND b.character_id=? AND b.expires_at>?
      JOIN households ha ON ha.character_id=a.character_id AND ha.phone>0
      JOIN households hb ON hb.character_id=b.character_id AND hb.phone>0
      WHERE f.low=MIN(a.character_id,b.character_id) AND f.high=MAX(a.character_id,b.character_id)
        AND f.state='friends' AND a.account_id<>b.account_id
        AND NOT EXISTS(SELECT 1 FROM account_bans WHERE account_id IN (a.account_id,b.account_id))`);
  }

  register(socket:Device,character:unknown){
    const {characterId:id,displayName:name}=socket.account!;
    if(id!==character || !hasPhone(this.db,id))throw new ApiError(401,"Select this character and phone again.");
    const device={socket,id,name,lastDial:0,lastPulse:0};
    let peers=this.devices.get(id);
    if(!peers)this.devices.set(id,peers=new Set());
    peers.add(device);
    this.sockets.set(socket,device);
    this.send(socket,{type:"phone.ready",unread:unreadPhone(this.db,id)});
  }

  registered(socket:Device){return this.sockets.has(socket);}

  private permitted(a:Handset,b:Handset,now:number){
    return a.socket.readyState===WebSocket.OPEN && b.socket.readyState===WebSocket.OPEN &&
      !!this.authorized.get(a.socket.sessionId!,a.id,now,b.socket.sessionId!,b.id,now);
  }

  private announce(call:Call){
    const {caller,callee,active,id}=call;
    for(const device of [caller,callee]){
      const peer=device===caller?callee:caller;
      this.send(device.socket,{type:"phone.call",id,peer:peer.id,name:peer.name,
        state:active?"active":device===caller?"outgoing":"incoming"});
    }
  }

  private end(call:Call,reason:string){
    clearTimeout(call.ring);
    for(const device of [call.caller,call.callee]){
      this.calls.delete(device.id);
      this.send(device.socket,{type:"phone.end",id:call.id,reason});
    }
  }

  disconnect(socket:Device){
    const device=this.sockets.get(socket);
    if(!device)return;
    this.sockets.delete(socket);
    const peers=this.devices.get(device.id)!;
    peers.delete(device);
    if(!peers.size)this.devices.delete(device.id);
    const call=this.calls.get(device.id);
    if(call && (call.caller===device || call.callee===device))this.end(call,"Call disconnected.");
  }

  update=(id:string,kind:PhoneUpdate)=>{
    const peers=this.devices.get(id);
    if(!peers)return;
    try {
      const call=this.calls.get(id);
      if(kind==="friends" && call && !this.permitted(call.caller,call.callee,Date.now()))
        this.end(call,"Call ended.");
      const unread=unreadPhone(this.db,id);
      for(const {socket} of peers)if(this.current(socket))this.send(socket,{type:"phone.update",kind,unread});
    } catch(error){reportFailure("ws.phone-update",error);}
  };

  signal(socket:Device,message:Record<string,unknown>,now:number){
    const me=this.sockets.get(socket)!;
    const call=this.calls.get(me.id);
    if(message.type==="phone.dial"){
      if(call)throw new ApiError(409,"You are already in a call.");
      if(now-me.lastDial<3000)throw new ApiError(409,"Please wait before calling again.");
      me.lastDial=now;
      const peers=typeof message.peer==="string"?this.devices.get(message.peer):undefined;
      const other=peers && Array.from(peers).reverse().find(p=>this.permitted(me,p,now));
      if(!other)throw new ApiError(409,"This friend is unavailable.");
      if(this.calls.has(other.id))throw new ApiError(409,"This friend is on another call.");
      const next:Call={caller:me,callee:other,id:randomInt(1,0x100000000),active:false};
      this.calls.set(me.id,next);
      this.calls.set(other.id,next);
      next.ring=setTimeout(()=>this.end(next,"No answer."),30_000);
      next.ring.unref();
      this.announce(next);
      return;
    }
    if(!call || call.id!==message.id || (me!==call.caller && me!==call.callee))
      throw new ApiError(409,"That call has ended.");
    if(message.type==="phone.hangup"){
      this.end(call,call.active?"Call ended.":me===call.caller?"Call cancelled.":"Call declined.");
      return;
    }
    if(!this.permitted(call.caller,call.callee,now))return this.end(call,"Call disconnected.");
    if(message.type==="phone.answer" && me===call.callee && !call.active){
      clearTimeout(call.ring);
      call.caller.lastPulse=call.callee.lastPulse=now;
      call.active=true;
      this.announce(call);
      return;
    }
    if(message.type==="phone.pulse" && call.active){
      me.lastPulse=now;
      if(Math.min(call.caller.lastPulse,call.callee.lastPulse)<now-7000)return this.end(call,"Call disconnected.");
      this.send(socket,{type:"phone.pulse",id:call.id});
      return;
    }
    throw new ApiError(409,"Only the person receiving this call can answer.");
  }

  audio(socket:Device,data:Buffer,now:number){
    // 40 ms of companded, 12 kHz mono voice + little-endian call ID.
    // Discard late or excess audio rather than queueing delayed speech.
    if(data.length!==484)return;
    const me=this.sockets.get(socket);
    if(!me)return;
    const call=this.calls.get(me.id);
    if(!call?.active || data.readUInt32LE(0)!==call.id || (me!==call.caller && me!==call.callee))return;
    const peer=call.caller===me?call.callee:call.caller;
    if(Math.min(me.lastPulse,peer.lastPulse)<now-7000 || !this.permitted(me,peer,now))return this.end(call,"Call disconnected.");
    if(peer.socket.bufferedAmount<484*4)this.bytes(peer.socket,data);
  }

  close(){
    for(const call of new Set(this.calls.values()))this.end(call,"Call disconnected.");
    this.devices.clear();
    this.sockets=new WeakMap();
  }
}
