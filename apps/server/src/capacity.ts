import {monitorEventLoopDelay,performance} from "node:perf_hooks";
import {getHeapStatistics} from "node:v8";
import type {Database} from "./types.js";
import {appendFile,rename,stat} from "node:fs/promises";

// Share bounded log rotation. Each producer allows a single outstanding write.
export async function appendDiagnostic(path:string,line:string){
  const size=await stat(path).then(s=>s.size,(e:NodeJS.ErrnoException)=>{
    if(e.code==="ENOENT")return 0;
    throw e;
  });
  if(size+Buffer.byteLength(line)>1024*1024)await rename(path,path+".1");
  await appendFile(path,line,"utf8");
}

const round=(n:number)=>Math.round(n*100)/100;
const stageTimes=(ms:Record<string,number>)=>Object.fromEntries(Object.entries(ms).map(([k,v])=>[k,round(v)]));
const MiB=1048576;
// Retain no requests, tokens, player names, URLs or arbitrary dimension keys.
class Window {
  count=0;
  max=0;
  private bins=new Uint32Array(3002);
  record(value:number){
    this.count++;
    this.max=Math.max(value,this.max);
    this.bins[Math.min(this.bins.length-1,Math.max(0,Math.ceil(value)))]!++;
  }
  read(){
    const rank95=Math.ceil(this.count*.95),rank99=Math.ceil(this.count*.99);
    let p95:number|undefined,p99=0,seen=0;
    for(let i=0;i<this.bins.length;i++){
      seen+=this.bins[i]!;
      if(seen<rank95)continue;
      p95??=i;
      if(seen>=rank99){p99=i;break;}
    }
    const result={samples:this.count,p95Ms:p95??0,p99Ms:p99,maxMs:round(this.max)};
    this.bins.fill(0);
    this.count=this.max=0;
    return result;
  }
}

export function population(db:Database,now:number){
  const rooms=db.prepare(`SELECT s.id,(SELECT COALESCE(SUM(size),0) FROM parties p WHERE p.service_shift_id=s.id
        AND p.departed_at IS NULL AND p.state<>'walked-out') guests,
      (SELECT COUNT(*) FROM shift_presences p WHERE p.service_shift_id=s.id AND p.left_at IS NULL) viewers,
      (SELECT COUNT(*) FROM shift_presences p WHERE p.service_shift_id=s.id AND p.kind='employee' AND p.left_at IS NULL) employees
    FROM service_shifts s WHERE s.state IN ('open','closing')`).all();
  const recent=db.prepare(`SELECT COUNT(*) n FROM (
      SELECT character_id FROM sessions WHERE expires_at>? AND last_seen_at>=?
      UNION SELECT character_id FROM shift_presences WHERE left_at IS NULL AND last_seen_at>?
      UNION SELECT character_id FROM home_visitors WHERE expires_at>?)`).get(now,now-60000,now-90000,now)!;
  const homes=db.prepare("SELECT COUNT(*) residents,COUNT(DISTINCT owner_id) homes FROM home_visitors WHERE expires_at>?").get(now)!;
  return {recentPlayers:Number(recent.n),homes:Number(homes.homes),homeVisitors:Number(homes.residents),
    venues:rooms.length,restaurantPlayers:rooms.reduce((sum,r)=>sum+Number(r.viewers),0),
    employeePlayers:rooms.reduce((sum,r)=>sum+Number(r.employees),0),
    largestRoomPlayers:rooms.reduce((max,r)=>Math.max(max,Number(r.viewers)),0),
    guests:rooms.reduce((sum,r)=>sum+Number(r.guests),0),largestPartyLoad:rooms.reduce((max,r)=>Math.max(max,Number(r.guests)),0)};
}

// Only the allowlisted prefix may enter a log. Drop every parameter, ID,
// query string and unknown route, even on malformed or failed requests.
export function httpFamily(url?:string){
  return /^\/(health|v1\/(?:auth|bootstrap|career|characters?|commute|content|crew|exterior|housing|local-admin|parlor|realtime|rehearsal|restaurants?|shifts?|world))(?=\/|\?|$)/.exec(url??"")?.[1]??"other";
}

type Job="tick"|"rooms"|"inputs"|"admission"|"capture"|"delivery"|"looks"|`http ${string}`;
type Turn={job:Job;end:number;ms:number};

export class Capacity {
  private started=performance.now();
  private loop=monitorEventLoopDelay({resolution:10});
  private utilization=performance.eventLoopUtilization();
  private cpu=process.cpuUsage();
  private previous=process.memoryUsage().rss;
  private ticks=new Window();
  private roomSlices=new Window();
  private cycles=new Window();
  private roomStages:Record<string,number>={};
  private jobs={capture:new Window(),delivery:new Window(),looks:new Window(),admission:new Window()};
  private worstAdmission:Record<string,number>={};
  private worstCapture:Record<string,number>={};
  private worstInput:Record<string,number>={};
  private fanout=new Window();
  private superseded=0;
  private resumed=0;
  private rebuilt=0;
  private asyncStages:Record<string,number>={};
  private movement=new Window();
  private actions=new Window();
  private betweenTicks=new Window();
  private quickActions=new Window();
  private requests=new Window();
  private families=new Map<string,{samples:number;maxMs:number}>();
  private maxLate=0;
  private stages:Record<string,number>={};
  private worst:Record<string,number>={};
  private maxBuffered=0;
  private bytes={httpOut:0,httpIn:0,wsOut:0,wsIn:0,backlogSkips:0,failedRequests:0};
  private timer?:NodeJS.Timeout|undefined;
  private writing?:Promise<void>|undefined;

  // The native histogram can span several callbacks. Observe its high
  // water mark on the next measured job, without another polling timer.
  // A long gap before observation is visible in the offsets. These are
  // neighbouring jobs, not an assertion that their durations caused it.
  private recent:Turn[]=[];
  private peakMs=0;
  private beforePeak:{job:Job;durationMs:number;endedBeforeObservationMs:number}[]=[];
  private observePeak(now:number,peak:number){
    if(peak<40 || peak<=this.peakMs)return;
    this.peakMs=peak;
    this.beforePeak=this.recent.filter(t=>now-t.end<=Math.max(200,peak*2)).map(t=>({
      job:t.job,durationMs:round(t.ms),endedBeforeObservationMs:round(Math.max(0,now-t.end))
    }));
  }
  private recordTurn(job:Job,ms:number){
    const end=performance.now();
    // HTTP can await a body or a queue. Unlike a synchronous job, it can
    // only tell us when it finished relative to the observed stall.
    this.observePeak(job.startsWith("http ")?end:end-ms,this.loop.max/1e6);
    if(this.recent.length===10)this.recent.shift();
    this.recent.push({job,end,ms});
  }

  tick(ms:number,late:number,stages:Record<string,number>){
    this.recordTurn("tick",ms);
    // The detailed hitch log is throttled. Keep the actual worst tick of
    // the window even when another, shorter hitch filled that log slot.
    if(ms>this.ticks.max)this.worst={...stages};
    this.ticks.record(ms);
    this.maxLate=Math.max(this.maxLate,late);
    for(const [k,v] of Object.entries(stages))this.stages[k]=(this.stages[k]??0)+v;
  }
  roomSlice(ms:number,stages:Record<string,number>){
    this.recordTurn("rooms",ms);
    this.roomSlices.record(ms);
    for(const [k,v] of Object.entries(stages))this.roomStages[k]=(this.roomStages[k]??0)+v;
  }
  roomCycle(ms:number){this.cycles.record(ms);}
  publication(kind:keyof Capacity["jobs"],ms:number,stages:Record<string,number>){
    this.recordTurn(kind,ms);
    if(kind==="capture" && ms>this.jobs.capture.max)this.worstCapture={...stages};
    if(kind==="admission" && ms>this.jobs.admission.max)this.worstAdmission={...stages};
    this.jobs[kind].record(ms);
    for(const [k,v] of Object.entries(stages))this.asyncStages[k]=(this.asyncStages[k]??0)+v;
  }
  delivered(ms:number){this.fanout.record(ms);}
  supersede(count:number){this.superseded+=count;}
  resumeFrame(fresh:boolean){this.resumed++;if(!fresh)this.rebuilt++;}
  // Monotonic arrival-to-receipt time. Client timestamps are not involved.
  inputBatch(ms:number,stages:Record<string,number>={}){
    this.recordTurn("inputs",ms);
    if(ms>this.betweenTicks.max)this.worstInput={...stages};
    this.betweenTicks.record(ms);
  }
  receipt(move:boolean,ms:number,quick=false){
    (move?this.movement:this.actions).record(ms);
    if(!move && quick)this.quickActions.record(ms);
  }
  http(ms:number,status:number,length:number,url?:string){
    const family=httpFamily(url);
    this.recordTurn(`http ${family}`,ms);
    let stats=this.families.get(family);
    if(!stats)this.families.set(family,stats={samples:0,maxMs:0});
    stats.samples++;
    stats.maxMs=Math.max(stats.maxMs,round(ms));
    this.requests.record(ms);
    if(status>=500)this.bytes.failedRequests++;
    if(Number.isSafeInteger(length)&&length>0)this.bytes.httpIn+=length;
  }
  network(field:"wsOut"|"wsIn"|"httpOut"|"backlogSkips",n:number){this.bytes[field]+=n;}
  beforeSnapshot(buffered:number){this.maxBuffered=Math.max(this.maxBuffered,buffered);}

  sample(db:Database,hz:number,now=Date.now()){
    const elapsed=Math.max(1,performance.now()-this.started),memory=process.memoryUsage();
    const cpu=process.cpuUsage(),util=performance.eventLoopUtilization();
    const corePct=round((cpu.system+cpu.user-this.cpu.system-this.cpu.user)/elapsed/10);
    const loopPct=round(100*performance.eventLoopUtilization(util,this.utilization).utilization);
    this.observePeak(performance.now(),this.loop.max/1e6);
    const p99=round(this.loop.percentile(99)/1e6),stall=round(this.loop.max/1e6);
    const rss=round(memory.rss/MiB),growth=round((memory.rss-this.previous)/MiB);
    const tick=this.ticks.read(),http={...this.requests.read(),families:Object.fromEntries(this.families)},bytes=this.bytes;
    this.families.clear();
    // Keep deferred work and time-to-last-send visible separately from simulation.
    const publication={capture:this.jobs.capture.read(),slice:this.jobs.delivery.read(),looks:this.jobs.looks.read(),
      admission:this.jobs.admission.read(),toLastSend:this.fanout.read(),
      worstCaptureStagesMs:stageTimes(this.worstCapture),worstAdmissionStagesMs:stageTimes(this.worstAdmission),
      superseded:this.superseded,resumed:this.resumed,rebuilt:this.rebuilt,
      stageTotalsMs:stageTimes(this.asyncStages)};
    this.superseded=0;
    this.resumed=this.rebuilt=0;
    this.worstCapture={};
    this.worstAdmission={};
    this.asyncStages={};
    const flags:string[]=[];
    const movement=this.movement.read(),actions=this.actions.read();
    const quickActions=this.quickActions.read(),inputBatchMs=this.betweenTicks.read();
    if(quickActions.p95Ms>250 || quickActions.maxMs>400)flags.push("slow-actions");
    if(Math.max(movement.maxMs,actions.maxMs)>1150)flags.push("late-receipts");
    if(tick.p95Ms>=500/hz)flags.push("tick-budget");
    const rooms={slice:this.roomSlices.read(),cycle:this.cycles.read(),stageTotalsMs:stageTimes(this.roomStages)};
    this.roomStages={};
    if(rooms.cycle.maxMs>=1000/hz)flags.push("late-service");
    const peak=Math.max(tick.maxMs,rooms.slice.maxMs,inputBatchMs.maxMs,publication.capture.maxMs,publication.slice.maxMs,
      publication.looks.maxMs,publication.admission.maxMs,stall);
    if(peak>=100 || p99>=40 || this.maxLate>=75)flags.push("event-loop-stall");
    else if(peak>=40)flags.push("isolated-stall");
    if(publication.superseded || publication.toLastSend.p95Ms>=500/hz)flags.push("slow-publication");
    if(loopPct>=75)flags.push("event-loop-busy");
    if(http.p95Ms>=100 || http.maxMs>=500)flags.push("slow-http");
    if(bytes.failedRequests)flags.push("server-errors");
    if(bytes.backlogSkips)flags.push("slow-receivers");
    if(growth>256 || memory.heapUsed>getHeapStatistics().heap_size_limit*.75)flags.push("memory-pressure");
    const load=population(db,now);
    const kbps=round((bytes.wsOut+bytes.httpOut)/elapsed);
    const report={event:"server.capacity",at:new Date(now).toISOString(),seconds:round(elapsed/1000),flags,...load,
      cpuCorePct:corePct,loopPct,loopP99Ms:p99,loopMaxMs:stall,beforeLoopPeak:this.beforePeak,rssMiB:rss,rssChangeMiB:growth,heapMiB:round(memory.heapUsed/MiB),
      tick:{...tick,budgetMs:round(1000/hz),maxLateMs:round(this.maxLate),
        meanStagesMs:Object.fromEntries(Object.entries(this.stages).map(([k,v])=>[k,round(v/Math.max(1,tick.samples))])),
        worstTickStagesMs:stageTimes(this.worst)},
      rooms,worstInputStagesMs:stageTimes(this.worstInput),
      publication,receiptMs:{movement,actions,quickActions},inputBatchMs,http,bytes,maxBufferedBeforeSnapshot:this.maxBuffered,outKBps:kbps};
    this.started+=elapsed;
    this.cpu=cpu;
    this.utilization=util;
    this.previous=memory.rss;
    this.maxLate=0;
    this.stages={};
    this.worst={};
    this.worstInput={};
    this.maxBuffered=0;
    this.loop.reset();
    this.peakMs=0;
    this.recent.length=0;
    this.beforePeak=[];
    this.bytes={httpOut:0,httpIn:0,wsOut:0,wsIn:0,backlogSkips:0,failedRequests:0};
    return report;
  }

  start(db:Database,hz:number,path?:string){
    this.loop.enable();
    // Controlled load tests drain the same counters on explicit boundaries.
    if(path===undefined)return;
    this.timer=setInterval(()=>{
      if(this.writing)return;
      try{
        const report=this.sample(db,hz);
        if(report.flags.length)process.stderr.write(`RRO capacity [${report.flags.join(", ")}] ${report.venues} venues, ${report.guests} guests. See server-capacity.jsonl\n`);
        this.writing=appendDiagnostic(path,JSON.stringify(report)+"\n").catch(()=>{}).finally(()=>{this.writing=undefined;});
      }catch{/* Telemetry cannot take down a shift. */}
    },30000);
    this.timer.unref();
  }

  async stop(){
    clearInterval(this.timer);
    this.loop.disable();
    await this.writing;
  }
}
export const capacity=new Capacity();
