import type { Server as HttpServer, IncomingMessage } from "node:http";
import { WebSocket, WebSocketServer } from "ws";
import { authenticateSession } from "./auth.js";
import {lastPay} from "./payroll.js";
import {INPUT_INTERVAL,INPUT_GRACE,nextInputTick,type TimedPacket,type LiveService} from "./live-service.js";
import { ApiError, type AuthenticatedAccount, type Database, type Snapshot } from "./types.js";
import {playerError,reportFailure,type PlayerError} from "./server-errors.js";
import {serverTiming} from "./server-timing.js";
import {capacity} from "./capacity.js";
import {gzipSync} from "node:zlib";
import {StaffPackets} from "./staff-packets.js";
import {RoomTraffic,diningRoom,dinerView} from "./room-traffic.js";

type SessionSocket = WebSocket & {
  account?: AuthenticatedAccount;
  sessionId?: string;
  subscribedShiftId?: string;
  isAlive?: boolean;
  windowStartedAt?: number;
  windowMessages?: number;
  windowCommands?: number;
  windowLooks?: number;
  compact?: boolean;
  look?: boolean;
  liveLayout?: boolean;
  gzip?: boolean;
  roster?: boolean;
  dining?: boolean;
  diningRows?: boolean;
  lookBatch?: boolean;
  poseKeys?: boolean;
  priorLayout?: string;
  clocked?: boolean;
  quickActions?: boolean;
  lastActionDue?: number;
  enteredAt?: number;
  lastStamp?: number;
};

// These windows divide the normal second exactly. Only an actual action
// schedules work between simulation ticks. No polling or per-player timers.
export const ACTION_MS=50;
type Pending=TimedPacket & {socket:SessionSocket;single:boolean;queuedAt:number;due:number};
type InputQueue={waiting:Pending[];due:number;timer?:NodeJS.Timeout|undefined};

export function actionDeadline(issued:number,received:number) {
  // A packet which missed the grace period joins the oldest *open* window.
  const at=Math.max(received-INPUT_GRACE,issued);
  return (Math.floor(at/ACTION_MS)+1)*ACTION_MS+INPUT_GRACE;
}

function readMessage(text:string) {
  let message;
  try { message=JSON.parse(text); } catch { /* A JSON parser error can include the submitted text. */ }
  if(!message || typeof message!=="object" || Array.isArray(message))
    throw new ApiError(400,"Invalid realtime message.");
  return message;
}

// Client timestamps use the server epoch estimated at sign-in. Accept a small
// clock skew but never let a late packet rewrite a previously settled contest.
export function timedInputs(message:any,shiftId:string,received:number,earliest:number,clocked:boolean) {
  const commands=message.type==="command"?[message.command]:message.commands;
  if(!Array.isArray(commands) || !commands.length || commands.length>32)
    throw new ApiError(400,"Expected 1–32 shift inputs.");
  const sent=clocked?message.sentAt:received;
  if(!Number.isSafeInteger(sent) || sent>received+INPUT_GRACE || sent<received-5000)
    throw new ApiError(400,"Input clock is out of sync. Rejoin this shift.");
  const floor=Math.min(received,Math.max(earliest,received-INPUT_INTERVAL-INPUT_GRACE));
  let previous=-Infinity;
  return commands.map((c:any)=>{
    const stamp=clocked?c?.issuedAt:received;
    if(!c || typeof c.id!=="string" || !c.id || c.id.length>100 || typeof c.type!=="string" ||
       c.shiftId!==shiftId || !Number.isSafeInteger(stamp) || stamp<previous || stamp>sent ||
       stamp<sent-INPUT_INTERVAL-INPUT_GRACE || (message.type==="commands" && c.type==="move" && !c.payload?.runs))
      throw new ApiError(400,"Invalid or unordered shift inputs.");
    previous=stamp;
    const issuedAt=Math.max(floor,Math.min(stamp,received));
    return {id:c.id,type:c.type,shiftId,payload:c.payload,issuedAt,ageMs:received-issuedAt};
  });
}

const MAX_BUFFERED_BYTES = 1024 * 1024;
// Leave room for receipts and inputs queued in the same tick. A cold
// renderer can spend several seconds compiling the first crowded frame.
const UPDATE_BACKLOG_BYTES = 64 * 1024;

const MAX_GZIP_BYTES=2*1024*1024;

export function snapshotPacket(socket: Pick<SessionSocket,"compact"|"liveLayout"|"priorLayout">, state: Snapshot,
  fixedLayouts?: Map<Snapshot["layout"],string>) {
  if (!socket.compact) return {type:"snapshot",data:state};
  let fixed=state.layout, liveLayout:Record<string, unknown>|undefined;
  if(socket.liveLayout) {
    // Send the whole moving subset on each compact frame. Omitted keys clear
    // previous values, so even a trip ending needs no per-socket diff state.
    const {crewPositions,tools,impacts,restroomTrip,restroomTrips,...floor}=state.layout;
    fixed=floor;
    liveLayout={crewPositions,tools,impacts,restroomTrip,restroomTrips};
  }
  // This map lives for one broadcast. Share only the exact same floor
  // object and only between clients negotiating the moving subset.
  const reuse=socket.liveLayout?fixedLayouts:undefined;
  const layout=reuse?.get(state.layout)??serverTiming.measure("layoutJson",()=>JSON.stringify(fixed));
  reuse?.set(state.layout,layout);
  const changed=socket.priorLayout!==layout;
  socket.priorLayout=layout;
  return {type:"snapshot",data:changed?state:{...state,layout:undefined,liveLayout}};
}

function deliver(socket: SessionSocket, state: Snapshot,floors?:Map<Snapshot["layout"],string>) {
  transmit(socket,snapshotPacket(socket,state,floors),socket.gzip);
}

// Only compress an individual subscriber's filtered snapshot. No shared
// dictionary between users and no change to command/receipt ordering.
export function snapshotBytes(json:string,stage:"compress"|"staffGzip"="compress"){
  if(json.length<2048 || json.length>MAX_GZIP_BYTES)return json;
  return serverTiming.measure(stage,()=>gzipSync(json,{level:1}));
}

function transmit(socket: WebSocket, payload: unknown, gzip=false): void {
  const json=serverTiming.encode(payload);
  sendBytes(socket,gzip?snapshotBytes(json):json);
}

function sendBytes(socket:WebSocket,data:Buffer|string){
  if (socket.readyState !== WebSocket.OPEN) return;
  if (socket.bufferedAmount > MAX_BUFFERED_BYTES) {
    socket.close(4408, "Realtime client is too far behind");
    return;
  }
  try {
    serverTiming.measure("send",()=>socket.send(data));
    capacity.network("wsOut",Buffer.byteLength(data));
  } catch(error) {
    reportFailure("ws.send",error);
    socket.terminate();
  }
}

// Preserve command IDs even if the whole frame fails, so a waiting client
// can release each pending action without resubmitting the packet.
function rejectInputs(packet:Pending,error:PlayerError,now:number){
  if(packet.single)return transmit(packet.socket,{type:"error",error});
  const replies=packet.commands.map(command=>({commandId:command.id,error}));
  transmit(packet.socket,{type:"commands.ack",replies,serverTime:now,serverMs:Math.round(performance.now()-packet.queuedAt)});
}

export function attachRealtime(server: HttpServer, db: Database, live: LiveService,shareStaff=true) {
  const wss = new WebSocketServer({ noServer: true, maxPayload: 64 * 1024 });
  const rooms=new Map<string,RoomTraffic<SessionSocket>>();
  function detach(socket:SessionSocket){
    const shift=socket.subscribedShiftId;
    if(!shift)return;
    const room=rooms.get(shift);
    room?.leave(socket,socket.account!.characterId);
    if(!room?.members.size)rooms.delete(shift);
  }
  wss.on("error",error=>reportFailure("ws.server",error));
  // A socket is bound to its original worker. An HTTP logout or switch must
  // invalidate a stale connection, even if another session rejoins this shift.
  const binding=db.prepare("SELECT 1 FROM sessions WHERE id=? AND account_id=? AND character_id=? AND expires_at>?");
  const present=db.prepare("SELECT 1 FROM shift_presences WHERE service_shift_id = ? AND character_id = ? AND left_at IS NULL");
  const current=(s:SessionSocket)=>!!(s.account && s.sessionId &&
    binding.get(s.sessionId,s.account.id,s.account.characterId,Date.now()));
  const pending=new Map<string,InputQueue>();
  function arm(shiftId:string,q:InputQueue,due:number) {
    if(due>=q.due)return;
    clearTimeout(q.timer);
    q.due=due;
    // The world clock owns aligned boundaries, including the final action
    // window of each second. Manual fixtures need their own wake-up.
    if(live.clockedTicks && (due-INPUT_GRACE)%INPUT_INTERVAL===0)return;
    q.timer=setTimeout(()=>{
      // Timers measure elapsed time. A frozen or adjusted wall clock must
      // not repeatedly reschedule an input whose grace period has elapsed.
      const now=Math.max(due,Date.now());
      serverTiming.measure("inputs",()=>settle(shiftId,q,now),now-due);
    },Math.max(1,due-Date.now()+1));
    q.timer.unref();
  }

  function settle(shiftId:string,q:InputQueue,now:number) {
    clearTimeout(q.timer);
    q.due=Infinity;
    const ready:Pending[]=[];
    // A late movement packet must precede that player's next interaction.
    // Pull only their earlier packets forward, never another player's moves.
    const dueSockets=new Set<SessionSocket>();
    for(let i=q.waiting.length-1;i>=0;i--){
      const packet=q.waiting[i]!;
      if(packet.due<=now)dueSockets.add(packet.socket);
      else if(dueSockets.has(packet.socket))packet.due=now;
    }
    q.waiting=q.waiting.filter(packet=>{
      if(packet.due>now)return true;
      ready.push(packet);
      return false;
    });
    if(!q.waiting.length)pending.delete(shiftId);
    else arm(shiftId,q,q.waiting.reduce((min,p)=>Math.min(min,p.due),Infinity));
    const packets=ready.filter(packet=>{
      const {socket}=packet;
      if(socket.readyState!==WebSocket.OPEN || socket.subscribedShiftId!==shiftId)return false;
      try {
        if(current(socket))return true;
        socket.close(4401,"Session changed");
      } catch(error) { rejectInputs(packet,playerError("ws.session",error),now); }
      return false;
    });
    if(!packets.length)return;
    let results;
    try { results=live.resolveFrame(shiftId,packets,!live.clockedTicks); }
    catch(error) {
      const failure=playerError("ws.frame",error);
      for(const packet of packets)rejectInputs(packet,failure,now);
      return;
    }
    packets.forEach((packet,i)=>{
      const {socket,single}=packet;
      try {
        const replies=results[i]!;
        const delay=performance.now()-packet.queuedAt;
        if(single){
          const first=replies[0]!;
          transmit(socket,first.error?{type:"error",error:first.error}:{type:"command.ack",...first,serverTime:now});
        }else transmit(socket,{type:"commands.ack",replies,serverTime:now,serverMs:Math.round(delay)});
        for(const command of packet.commands)capacity.receipt(command.type==="move",delay,!!socket.quickActions && !single);
      } catch(error) { rejectInputs(packet,playerError("ws.receipt",error),now); }
    });
  }
  const resolveInputs=(now:number)=>{
    for(const [shiftId,q] of pending)if(q.due<=now)settle(shiftId,q,now);
  };
  live.on("input-tick",resolveInputs);
  function queue(socket:SessionSocket,message:any,received:number) {
    const single=message.type==="command";
    const shiftId=socket.subscribedShiftId;
    if(!shiftId || (!single && message.shiftId!==shiftId))
      throw new ApiError(403,"Subscribe to this shift before sending inputs.");
    const commands=timedInputs(message,shiftId,received,socket.lastStamp??socket.enteredAt??received,!!socket.clocked&&!single);
    // Two consecutive 1 Hz batches can land in the same window. Keep the
    // command budget independent of cosmetic updates between those batches.
    socket.windowCommands=(socket.windowCommands??0)+commands.length;
    if(socket.windowCommands>64)throw new ApiError(429,"Realtime command rate exceeded.");
    socket.lastStamp=commands.at(-1)!.issuedAt;
    const quick=socket.quickActions && !single && commands.some(c=>c.type!=="move");
    // A movement following a just-issued action cannot overtake it at the
    // regular tick, even when local and host clocks differ slightly.
    if(quick)socket.lastActionDue=actionDeadline(socket.lastStamp,received);
    const due=quick?socket.lastActionDue!:Math.max(socket.lastActionDue??0,nextInputTick(received));
    let q=pending.get(shiftId);
    if(!q)pending.set(shiftId,q={waiting:[],due:Infinity});
    q.waiting.push({socket,account:socket.account!,single,commands,queuedAt:performance.now(),due});
    arm(shiftId,q,due);
  }
  const upgrade = (req: IncomingMessage, socket: any, head: Buffer): void => {
    try {
      const url = new URL(req.url ?? "/", "http://local.rro");
      if (url.pathname !== "/v1/realtime") { socket.destroy(); return; }
      wss.handleUpgrade(req, socket, head, (ws) => wss.emit("connection", ws, req));
    } catch(error) {
      reportFailure("ws.upgrade",error);
      socket.destroy();
    }
  };
  server.on("upgrade", upgrade);

  wss.on("connection", (rawSocket) => {
    const socket = rawSocket as SessionSocket;
    socket.on("error",error=>reportFailure("ws.socket",error));
    socket.isAlive = true;
    socket.windowStartedAt = Date.now();
    socket.windowMessages = 0;
    const authTimeout = setTimeout(() => {
      if (!socket.account) socket.close(4401, "Authentication timeout");
    }, 5000);
    socket.on("pong", () => {
      socket.isAlive = true;
      try {
        if(socket.account && !current(socket))socket.close(4401,"Session changed");
        else if(socket.account && socket.subscribedShiftId)live.heartbeat(socket.account,socket.subscribedShiftId);
      } catch(error) { reportFailure("ws.heartbeat",error); }
    });
    socket.on("message", (data) => {
      capacity.network("wsIn",Array.isArray(data)?data.reduce((n,b)=>n+b.length,0):data.byteLength);
      let operation="ws.message";
      try {
        const now = Date.now();
        if (now - (socket.windowStartedAt ?? 0) > 1000) {
          socket.windowStartedAt=now;
          socket.windowMessages=socket.windowCommands=socket.windowLooks=0;
        }
        socket.windowMessages = (socket.windowMessages ?? 0) + 1;
        if (socket.windowMessages > 64) throw new ApiError(429, "Realtime message rate exceeded.");
        const message=readMessage(data.toString());
        if (!socket.account) {
          operation="ws.auth";
          if (message.type !== "auth") throw new ApiError(401, "Authenticate before using realtime commands.");
          const {account,sessionId}=authenticateSession(db,typeof message.token==="string"?message.token:"");
          socket.account=account;
          socket.sessionId=sessionId;
          clearTimeout(authTimeout);
          socket.clocked=message.clocked===true;
          socket.quickActions=socket.clocked && message.quickActions===true;
          socket.look=message.look===true;
          socket.lookBatch=message.lookBatch===true;
          transmit(socket, { type: "ready", protocol: "rro.v1", account: socket.account, serverTime: Date.now(),
            tickMs:INPUT_INTERVAL,graceMs:INPUT_GRACE,
            ...(socket.quickActions?{actionMs:ACTION_MS}:{}),
            ...(socket.look?{look:true}:{}),
            ...(socket.clocked && Number.isSafeInteger(message.clientSentMs)?{clientSentMs:message.clientSentMs}:{}) });
          return;
        }
        if(!current(socket))throw new ApiError(401,"Session changed. Rejoin with the selected character.");
        if (message.type === "subscribe") {
          operation="ws.subscribe";
          const shiftId=typeof message.shiftId==="string"?message.shiftId:"";
          const joined = present.get(shiftId, socket.account.characterId);
          if (!joined) throw new ApiError(403, "Join this shift before subscribing to its live state.");
          // A baseline refresh must not move a player's input window or
          // erase the ordering of clicks that are already queued.
          if(socket.subscribedShiftId!==shiftId){
            detach(socket);
            socket.subscribedShiftId = shiftId;
            socket.enteredAt=now;
            delete socket.lastStamp;
            delete socket.lastActionDue;
          }
          socket.compact = message.compact===true;
          socket.gzip = message.gzip===true;
          socket.roster = message.roster===true;
          socket.poseKeys=!!socket.lookBatch && socket.roster && message.poseKeys===true;
          socket.liveLayout = message.liveLayout===true;
          socket.dining=message.dining===true && socket.gzip && socket.compact && socket.liveLayout && socket.roster;
          socket.diningRows=socket.dining && message.diningRows===true;
          delete socket.priorLayout;
          live.heartbeat(socket.account,shiftId);
          const snapshot=live.snapshot(shiftId);
          let room=rooms.get(shiftId);
          if(!room)rooms.set(shiftId,room=new RoomTraffic());
          room.join(socket,snapshot,socket.account.characterId,!!socket.lookBatch);
          deliver(socket,live.view(snapshot,socket.account.characterId));
          return;
        }
        // A glance is visual only. It never moves a worker, takes a command
        // slot, writes to the simulation or changes the order of inputs.
        if (message.type==="look") {
          socket.windowLooks=(socket.windowLooks??0)+1;
          if(socket.windowLooks>12)return;
          const shiftId=socket.subscribedShiftId, characterId=socket.account.characterId;
          const {yaw,pitch}=message;
          if(!socket.look || !shiftId || shiftId!==message.shiftId ||
            !Number.isFinite(yaw) || Math.abs(yaw)>3.142 || !Number.isFinite(pitch) || Math.abs(pitch)>Math.PI/2 ||
            !present.get(shiftId,characterId))return;
          const room=rooms.get(shiftId);
          if(!room)return;
          room.look(socket,[characterId,yaw,pitch],now,peer=>{
            if(!peer.look || !peer.account || peer.readyState!==WebSocket.OPEN || peer.subscribedShiftId!==shiftId)return;
            if(!current(peer)){peer.close(4401,"Session changed");return;}
            const id=peer.account.characterId;
            return present.get(shiftId,id)?id:undefined;
          },(peer,angles,batch)=>{
            if(peer.bufferedAmount>=UPDATE_BACKLOG_BYTES)return;
            const poses=peer.poseKeys?room.poses(peer,angles):undefined;
            if(poses)transmit(peer,{type:"poses",shiftId,poses});
            else if(batch)transmit(peer,{type:"looks",shiftId,angles});
            else for(const [characterId,yaw,pitch] of angles)transmit(peer,{type:"look",shiftId,characterId,yaw,pitch});
          });
          return;
        }
        if (message.type==="commands" || message.type==="command") {
          operation="ws.queue";
          queue(socket,message,now);
          return;
        }
        throw new ApiError(400, "Unknown realtime message type.");
      } catch (error) {
        const failure=playerError(operation,error);
        const {status}=failure;
        transmit(socket,{type:"error",error:failure});
        if (status === 401 || status === 429) socket.close(status === 401 ? 4401 : 4429, "Realtime policy violation");
      }
    });
    socket.on("close", () => {
      clearTimeout(authTimeout);
      detach(socket);
      try {
        const shift=socket.subscribedShiftId;
        if(!socket.account || !shift || !current(socket))return;
        // A reconnect may already be receiving the room when the old
        // transport closes. Do not release the replacement's station.
        for(const peer of rooms.get(shift)?.members.keys()??[]){
          if(peer.account?.characterId===socket.account.characterId && peer.readyState===WebSocket.OPEN && current(peer))return;
        }
        live.leave(socket.account,shift,false);
      } catch(error) {
        // An HTTP leave or a closed shift may already have released presence.
        if(!(error instanceof ApiError && error.status<500))reportFailure("ws.leave",error);
      }
    });
  });

  function subscribers(shiftId:string,operation:string,send:(socket:SessionSocket,characterId:string)=>void){
    for(const socket of rooms.get(shiftId)?.members.keys()??[]){
      if(!socket.account || socket.subscribedShiftId!==shiftId)continue;
      try {
        if(!current(socket))socket.close(4401,"Session changed");
        else send(socket,socket.account.characterId);
      } catch(error) { reportFailure(operation,error); }
    }
  }
  const snapshotListener = (shiftId: string, snapshot: Snapshot): void => {
    const room=rooms.get(shiftId);
    if(!room)return;
    room.refresh(snapshot);
    const floors=new Map<Snapshot["layout"],string>();
    const staff=new Set(snapshot.presences.filter(p=>p.kind==="employee").map(p=>p.characterId));
    const packets=shareStaff && staff.size>2?new StaffPackets():undefined;
    const guests=new Set(snapshot.presences.filter(p=>p.kind==="guest").map(p=>p.characterId));
    let publicView:Snapshot|undefined;
    const shared=new Map<string,string|Buffer>();
    subscribers(shiftId,"ws.snapshot",(socket,id)=>{
      // A periodic view supersedes older views. Wait for a fresh tick
      // before building it, so a skipped layout never enters priorLayout.
      // Initial subscriptions, receipts and shift close still go directly.
      if(socket.readyState!==WebSocket.OPEN)return;
      const waiting=socket.bufferedAmount;
      capacity.beforeSnapshot(waiting);
      if(waiting>=UPDATE_BACKLOG_BYTES){
        capacity.network("backlogSkips",1);
        return;
      }
      if(socket.dining && guests.has(id)){
        publicView??=diningRoom(db,snapshot);
        const projected=room.project(socket,publicView,socket.poseKeys);
        const packet=snapshotPacket(socket,projected,floors);
        if(!packet.data.layout){
          // Encode both halves before sending either. This pair is contiguous
          // on the ordered socket. A skipped tick gets the full roster again.
          const rows=socket.diningRows?room.diningPatch(socket,publicView):undefined;
          const key=("rosterRemoved" in projected?"delta":"full")+(rows?("base" in rows?"-rows":"-baseline"):"")+(socket.poseKeys?"-poses":"");
          let common=shared.get(key);
          if(!common){
            const data=rows?{...packet.data,...rows}:packet.data;
            common=snapshotBytes(serverTiming.encode({type:"dining",data}));
            shared.set(key,common);
          }
          const personal=snapshotBytes(serverTiming.encode(dinerView(live,snapshot,id)));
          sendBytes(socket,common);
          sendBytes(socket,personal);
        }else{
          // The full layout still needs the new pose keys and a complete
          // roster, since it replaces the receiver's entire baseline.
          const view=live.view(snapshot,id);
          if(socket.poseKeys)view.presences=room.keyedRoster();
          transmit(socket,{type:"snapshot",data:view},true);
        }
      }else{
        const view=live.view(snapshot,id);
        const projected=socket.roster?room.project(socket,view,socket.poseKeys):view;
        if(staff.has(id)){
          const packet=snapshotPacket(socket,projected,floors);
          if(packets && socket.gzip && !packet.data.layout){
            sendBytes(socket,packets.encode(packet.data,MAX_GZIP_BYTES));
            return;
          }
          const json=serverTiming.encode(packet,"staffJson");
          sendBytes(socket,socket.gzip?snapshotBytes(json,"staffGzip"):json);
        }else deliver(socket,projected,floors);
      }
    });
  };
  const closedListener = (shiftId: string): void => {
    subscribers(shiftId,"ws.closed",(socket,id)=>transmit(socket,{type:"shift.closed",shiftId,pay:lastPay(db,shiftId,id)}));
    rooms.get(shiftId)?.close();
    rooms.delete(shiftId);
  };
  const errorListener = (error: unknown): void => { reportFailure("live.snapshot",error); };
  live.on("snapshot", snapshotListener);
  live.on("shift-closed", closedListener);
  live.on("error", errorListener);

  const heartbeat = setInterval(() => {
    for (const client of wss.clients) {
      const socket = client as SessionSocket;
      if (socket.isAlive === false) { socket.terminate(); continue; }
      socket.isAlive = false;
      socket.ping();
    }
  }, 20_000);
  heartbeat.unref?.();

  return {
    close: () => new Promise<void>((resolve) => {
      clearInterval(heartbeat);
      for(const room of rooms.values())room.close();
      rooms.clear();
      for(const q of pending.values())clearTimeout(q.timer);
      pending.clear();
      live.off("input-tick",resolveInputs);
      live.off("snapshot", snapshotListener);
      live.off("shift-closed", closedListener);
      live.off("error", errorListener);
      server.off("upgrade", upgrade);
      for (const client of wss.clients) client.close(1001, "Server shutting down");
      wss.close(() => resolve());
    }),
  };
}
