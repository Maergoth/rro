import {capacity,appendDiagnostic} from "./capacity.js";
import type {Snapshot} from "./types.js";

type Stage="tick"|"rooms"|"inputs"|"looks"|"admission"|"stores"|"movement"|"shifts"|"service"|"npc"|"arrivals"|"ecology"|
  "inputMove"|"inputClaim"|"inputTask"|"inputKitchen"|"inputTable"|"inputBar"|"inputFloor"|"inputDining"|"inputOther"|
  "broadcast"|"capture"|"delivery"|"snapshot"|"layout"|"paths"|"view"|"dinerView"|"layoutJson"|"packetJson"|"staffJson"|"compress"|"staffGzip"|"send";
type Span={stage:Stage;at:number;ms:Partial<Record<Stage,number>>;
  inputCount:number;maxInputMs:number;
  snapshots:number;maxGuests:number;maxWorkers:number;maxTasks:number;maxPacketChars:number};

// Never let an arbitrary command name become a key in diagnostics.
function inputStage(type:string):Stage {
  if(type==="move")return "inputMove";
  if(type==="task.claim" || type==="task.release")return "inputClaim";
  if(type==="task.action")return "inputTask";
  if(type.startsWith("kitchen."))return "inputKitchen";
  if(type.startsWith("table."))return "inputTable";
  if(type.startsWith("bar."))return "inputBar";
  if(type.startsWith("floor."))return "inputFloor";
  if(type.startsWith("guest."))return "inputDining";
  return "inputOther";
}

// All measured work is synchronous. Attribute nested work to only its own
// stage so e.g. snapshot construction never appears again under NPC work.
// Only fixed stage names and numeric counters enter the file.
export class ServerTiming {
  private current?:Span|undefined;
  private writing?:Promise<void>|undefined;
  private next=0;
  private skipped=0;
  private path?:string;

  enable(path:string){this.path=path;}
  async drain(){await this.writing;}

  stage(stage:Stage){
    const current=this.current;
    if(!current)return;
    const now=performance.now();
    current.ms[current.stage]=(current.ms[current.stage]??0)+now-current.at;
    current.at=now;
    current.stage=stage;
  }

  snapshot(state:Snapshot){
    const s=this.current;
    if(!s)return;
    s.snapshots++;
    s.maxGuests=Math.max(s.maxGuests,state.parties.reduce((n,p)=>n+Number(p.size??0),0));
    s.maxWorkers=Math.max(s.maxWorkers,state.dutySlots.filter(d=>d.staffing==="npc").length+
      state.presences.filter(p=>p.kind==="employee").length);
    s.maxTasks=Math.max(s.maxTasks,state.tasks.length);
  }

  input<T>(type:string,work:()=>T):T{
    const span=this.current;
    if(!span)return work();
    const parent=span.stage;
    this.stage(inputStage(type));
    const start=span.at;
    span.inputCount++;
    try{return work();}finally{
      this.stage(parent);
      span.maxInputMs=Math.max(span.maxInputMs,span.at-start);
    }
  }

  encode(payload:unknown,stage:"packetJson"|"staffJson"="packetJson"){
    return this.measure(stage,()=>{
      const packet=JSON.stringify(payload);
      this.packetSize(packet.length);
      return packet;
    });
  }

  packetSize(length:number){
    if(this.current)this.current.maxPacketChars=Math.max(this.current.maxPacketChars,length);
  }

  measure<T>(stage:Stage,work:()=>T,lateMs=0):T{
    const path=this.path;
    if(!path)return work();
    const parent=this.current?.stage;
    if(parent){
      this.stage(stage);
      try{return work();}finally{this.stage(parent);}
    }
    const at=performance.now(),start=Date.now();
    const span:Span={stage,at,ms:{},inputCount:0,maxInputMs:0,snapshots:0,maxGuests:0,maxWorkers:0,maxTasks:0,maxPacketChars:0};
    this.current=span;
    try{return work();}finally{
      this.stage(stage);
      this.current=undefined;
      const elapsed=span.at-at;
      if(stage==="tick")capacity.tick(elapsed,lateMs,span.ms);
      if(stage==="rooms")capacity.roomSlice(elapsed,span.ms);
      if(stage==="capture" || stage==="delivery" || stage==="looks" || stage==="admission")capacity.publication(stage,elapsed,span.ms);
      if(stage==="inputs")capacity.inputBatch(elapsed,span.ms);
      if(elapsed>=40 || lateMs>=75 || (span.ms.npc??0)>=25 || (span.ms.packetJson??0)+(span.ms.staffJson??0)+(span.ms.layoutJson??0)>=20){
        if(this.writing || at<this.next)this.skipped++;
        else {
          const {ms,snapshots,maxGuests,maxWorkers,maxTasks,maxPacketChars}=span;
          const tenths=(n:number)=>Math.round(n*10)/10;
          for(const name of Object.keys(ms) as Stage[])ms[name]=tenths(ms[name]!);
          const line=JSON.stringify({event:"server.hitch",at:new Date(start).toISOString(),startMs:start,
            stage,durationMs:tenths(elapsed),lateMs,ms,snapshots,maxGuests,maxWorkers,maxTasks,maxPacketChars,
            inputCount:span.inputCount,maxInputMs:tenths(span.maxInputMs),
            suppressed:this.skipped})+"\n";
          this.skipped=0;
          this.next=at+5000;
          this.writing=appendDiagnostic(path,line).catch(()=>{}).finally(()=>{this.writing=undefined;});
        }
      }
    }
  }

}

export const serverTiming=new ServerTiming();
