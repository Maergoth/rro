import type { Server as HttpServer, IncomingMessage } from "node:http";
import { WebSocket, WebSocketServer } from "ws";
import { authenticateSession } from "./auth.js";
import {lastPay} from "./payroll.js";
import {INPUT_INTERVAL,INPUT_GRACE,nextInputTick,type TimedPacket,type LiveService} from "./live-service.js";
import { ApiError, type AuthenticatedAccount, type Database, type Snapshot } from "./types.js";

type SessionSocket = WebSocket & {
  account?: AuthenticatedAccount;
  sessionId?: string;
  subscribedShiftId?: string;
  isAlive?: boolean;
  windowStartedAt?: number;
  windowMessages?: number;
  compact?: boolean;
  liveLayout?: boolean;
  priorLayout?: string;
  clocked?: boolean;
  enteredAt?: number;
  lastStamp?: number;
};

type Pending=TimedPacket & {socket:SessionSocket;single:boolean};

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

function deliver(socket: SessionSocket, state: Snapshot) {
  if (!socket.compact) return transmit(socket,{type:"snapshot",data:state});
  let fixed=state.layout, liveLayout:Record<string, unknown>|undefined;
  if(socket.liveLayout) {
    // Send the whole moving subset on each compact frame. Omitted keys clear
    // previous values, so even a trip ending needs no per-socket diff state.
    const {crewPositions,tools,impacts,restroomTrip,...floor}=state.layout;
    fixed=floor;
    liveLayout={crewPositions,tools,impacts,restroomTrip};
  }
  const layout=JSON.stringify(fixed);
  const changed=socket.priorLayout!==layout;
  socket.priorLayout=layout;
  transmit(socket,{type:"snapshot",data:changed?state:{...state,layout:undefined,liveLayout}});
}

function transmit(socket: WebSocket, payload: unknown): void {
  if (socket.readyState !== WebSocket.OPEN) return;
  if (socket.bufferedAmount > MAX_BUFFERED_BYTES) {
    socket.close(4408, "Realtime client is too far behind");
    return;
  }
  socket.send(JSON.stringify(payload));
}

export function attachRealtime(server: HttpServer, db: Database, live: LiveService): { close: () => Promise<void> } {
  const wss = new WebSocketServer({ noServer: true, maxPayload: 64 * 1024 });
  // A socket is bound to its original worker. An HTTP logout or switch must
  // invalidate a stale connection, even if another session rejoins this shift.
  const binding=db.prepare("SELECT 1 FROM sessions WHERE id=? AND account_id=? AND character_id=? AND expires_at>?");
  const current=(s:SessionSocket)=>!!(s.account && s.sessionId &&
    binding.get(s.sessionId,s.account.id,s.account.characterId,Date.now()));
  const pending=new Map<string,Pending[]>();
  let fallback:NodeJS.Timeout|undefined;
  const resolveInputs=(now:number)=>{
    for(const [shiftId,waiting] of pending){
      pending.delete(shiftId);
      const packets=waiting.filter(({socket})=>{
        if(socket.readyState!==WebSocket.OPEN || socket.subscribedShiftId!==shiftId)return false;
        if(current(socket))return true;
        socket.close(4401,"Session changed");
        return false;
      });
      if(!packets.length)continue;
      const results=live.resolveFrame(shiftId,packets,!live.clockedTicks);
      packets.forEach(({socket,single},i)=>{
        const replies=results[i]!;
        if(single){
          const first=replies[0]!;
          transmit(socket,first.error?{type:"error",error:first.error}:{type:"command.ack",...first,serverTime:now});
        }else transmit(socket,{type:"commands.ack",replies,serverTime:now});
      });
    }
  };
  live.on("input-tick",resolveInputs);
  // Manual simulation fixtures and hosts with nondefault simulation rates
  // still arbitrate input on the same one-second boundaries.
  function queue(socket:SessionSocket,message:any,received:number) {
    const single=message.type==="command";
    const shiftId=socket.subscribedShiftId;
    if(!shiftId || (!single && message.shiftId!==shiftId))
      throw new ApiError(403,"Subscribe to this shift before sending inputs.");
    const commands=timedInputs(message,shiftId,received,socket.lastStamp??socket.enteredAt??received,!!socket.clocked&&!single);
    socket.windowMessages=(socket.windowMessages??0)+commands.length-1;
    if(socket.windowMessages>64)throw new ApiError(429,"Realtime command rate exceeded.");
    socket.lastStamp=commands.at(-1)!.issuedAt;
    const list=pending.get(shiftId)??[];
    list.push({socket,account:socket.account!,single,commands});
    pending.set(shiftId,list);
    if(!live.clockedTicks && !fallback){
      const deadline=nextInputTick(received);
      fallback=setTimeout(()=>{
        fallback=undefined;
        if(!live.clockedTicks)resolveInputs(Date.now());
      },deadline-received);
      fallback.unref();
    }
  }
  const upgrade = (req: IncomingMessage, socket: any, head: Buffer): void => {
    const url = new URL(req.url ?? "/", "http://local.rro");
    if (url.pathname !== "/v1/realtime") { socket.destroy(); return; }
    wss.handleUpgrade(req, socket, head, (ws) => wss.emit("connection", ws, req));
  };
  server.on("upgrade", upgrade);

  wss.on("connection", (rawSocket) => {
    const socket = rawSocket as SessionSocket;
    socket.isAlive = true;
    socket.windowStartedAt = Date.now();
    socket.windowMessages = 0;
    const authTimeout = setTimeout(() => {
      if (!socket.account) socket.close(4401, "Authentication timeout");
    }, 5000);
    socket.on("pong", () => {
      socket.isAlive = true;
      if(socket.account && !current(socket))socket.close(4401,"Session changed");
      else if(socket.account && socket.subscribedShiftId)live.heartbeat(socket.account,socket.subscribedShiftId);
    });
    socket.on("message", (data) => {
      try {
        const now = Date.now();
        if (now - (socket.windowStartedAt ?? 0) > 1000) { socket.windowStartedAt = now; socket.windowMessages = 0; }
        socket.windowMessages = (socket.windowMessages ?? 0) + 1;
        if (socket.windowMessages > 64) throw new ApiError(429, "Realtime message rate exceeded.");
        const message = JSON.parse(data.toString()) as any;
        if (!socket.account) {
          if (message.type !== "auth") throw new ApiError(401, "Authenticate before using realtime commands.");
          const {account,sessionId}=authenticateSession(db,String(message.token??""));
          socket.account=account;
          socket.sessionId=sessionId;
          clearTimeout(authTimeout);
          socket.clocked=message.clocked===true;
          transmit(socket, { type: "ready", protocol: "rro.v1", account: socket.account, serverTime: Date.now(),
            tickMs:INPUT_INTERVAL,graceMs:INPUT_GRACE,
            ...(socket.clocked && Number.isSafeInteger(message.clientSentMs)?{clientSentMs:message.clientSentMs}:{}) });
          return;
        }
        if(!current(socket))throw new ApiError(401,"Session changed. Rejoin with the selected character.");
        if (message.type === "subscribe") {
          const shiftId = String(message.shiftId ?? "");
          const joined = db.prepare("SELECT 1 FROM shift_presences WHERE service_shift_id = ? AND character_id = ? AND left_at IS NULL")
            .get(shiftId, socket.account.characterId);
          if (!joined) throw new ApiError(403, "Join this shift before subscribing to its live state.");
          socket.subscribedShiftId = shiftId;
          socket.enteredAt=now;
          delete socket.lastStamp;
          socket.compact = message.compact===true;
          socket.liveLayout = message.liveLayout===true;
          delete socket.priorLayout;
          live.heartbeat(socket.account,shiftId);
          deliver(socket,live.view(live.snapshot(shiftId),socket.account.characterId));
          return;
        }
        if (message.type==="commands" || message.type==="command") {
          queue(socket,message,now);
          return;
        }
        throw new ApiError(400, "Unknown realtime message type.");
      } catch (error) {
        const status = error instanceof ApiError ? error.status : 400;
        transmit(socket, { type: "error", error: { status, message: error instanceof Error ? error.message : "Invalid realtime message." } });
        if (status === 401 || status === 429) socket.close(status === 401 ? 4401 : 4429, "Realtime policy violation");
      }
    });
    socket.on("close", () => {
      clearTimeout(authTimeout);
      if (!socket.account || !socket.subscribedShiftId || !current(socket)) return;
      try { live.leave(socket.account, socket.subscribedShiftId,false); } catch { /* Presence may already be released by HTTP leave or shift close. */ }
    });
  });

  const snapshotListener = (shiftId: string, snapshot: Snapshot): void => {
    for (const client of wss.clients) {
      const socket = client as SessionSocket;
      if (socket.account && socket.subscribedShiftId === shiftId) {
        if(!current(socket))socket.close(4401,"Session changed");
        else deliver(socket,live.view(snapshot,socket.account.characterId));
      }
    }
  };
  const closedListener = (shiftId: string): void => {
    for (const client of wss.clients) {
      const socket = client as SessionSocket;
      if (socket.subscribedShiftId === shiftId && socket.account && current(socket))
        transmit(socket, {type:"shift.closed",shiftId,pay:lastPay(db,shiftId,socket.account.characterId)});
    }
  };
  const errorListener = (error: unknown): void => console.error("Realtime snapshot error", error);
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
    close: () => new Promise((resolve) => {
      clearInterval(heartbeat);
      if(fallback)clearTimeout(fallback);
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
