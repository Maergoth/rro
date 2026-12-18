import {serverTiming} from "./server-timing.js";
import {capacity} from "./capacity.js";
import {ApiError} from "./types.js";

// A single initial view can already take the whole frame budget. Run one
// cold entry at a time across HTTP joins, refreshes and socket subscriptions.
// Always return to I/O between entries, even if the entire crew reconnects.
export class RoomAdmissions {
  private waiting:{run:()=>void;reject:(error:ApiError)=>void}[]=[];
  private turn:NodeJS.Immediate|undefined;

  enqueue<T>(read:()=>T):Promise<T>{
    return new Promise((resolve,reject)=>{
      if(this.waiting.length>=512)throw new ApiError(503,"The restaurant is busy. Try joining again shortly.");
      this.waiting.push({reject,run:()=>{
        try{resolve(serverTiming.measure("admission",read));}
        catch(error){reject(error);}
      }});
      this.schedule();
    });
  }

  private schedule(){
    if(this.turn || !this.waiting.length)return;
    this.turn=setImmediate(()=>{
      this.turn=undefined;
      this.waiting.shift()?.run();
      this.schedule();
    });
  }

  stop(){
    clearImmediate(this.turn);
    this.turn=undefined;
    for(const job of this.waiting.splice(0))job.reject(new ApiError(503,"The restaurant server is stopping."));
  }
}

// Only the newest publication of each room is useful. Keep the personal
// projections made with the frame. Never read newer orders into an old tick.
type Batch={start:number;next:number;deliver:(()=>void)[]};
const SLICE_MS=5;

export class RoomDelivery {
  private jobs=new Map<string,Batch>();
  private turn:NodeJS.Immediate|undefined;
  private start:NodeJS.Timeout|undefined;
  private waiters:(()=>void)[]=[];

  replace(shift:string,deliver:(()=>void)[],start:number){
    this.cancel(shift);
    if(!deliver.length)return;
    this.jobs.set(shift,{start,next:0,deliver});
    // An immediate can run in the same event-loop turn as the synchronous
    // database capture. Let already-due inputs run before encoding packets.
    if(!this.start && !this.turn)this.start=setTimeout(()=>{
      this.start=undefined;
      this.schedule();
    },1);
  }

  cancel(shift:string){
    const old=this.jobs.get(shift);
    if(!old)return;
    capacity.supersede(old.deliver.length-old.next);
    this.jobs.delete(shift);
  }

  private schedule(){
    if(this.turn)return;
    this.turn=setImmediate(()=>{
      this.turn=undefined;
      serverTiming.measure("delivery",()=>{
        const until=performance.now()+SLICE_MS;
        for(const [shift,batch] of this.jobs){
          do {batch.deliver[batch.next++]!();}
          while(batch.next<batch.deliver.length && performance.now()<until);
          if(batch.next===batch.deliver.length){
            this.jobs.delete(shift);
            capacity.delivered(performance.now()-batch.start);
          }else{
            // Round robin across busy rooms. No per-recipient timers.
            this.jobs.delete(shift);
            this.jobs.set(shift,batch);
            break;
          }
          if(performance.now()>=until)break;
        }
      });
      if(this.jobs.size)this.schedule();
      else this.release();
    });
  }
  private release(){for(const done of this.waiters.splice(0))done();}
  drained(){
    return !this.jobs.size?Promise.resolve():new Promise<void>(done=>this.waiters.push(done));
  }
  close(){
    clearTimeout(this.start);
    this.start=undefined;
    clearImmediate(this.turn);
    this.turn=undefined;
    this.jobs.clear();
    this.release();
  }
}
