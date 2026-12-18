import {randomUUID} from "node:crypto";
import {ApiError} from "./types.js";
import type {LiveService} from "./live-service.js";

type Announcement={id:string;message:string;at:number;expires:number};
type Restart={id:string;deadline:number;reason:string};

export class WorldNotices {
  private announcements:Announcement[]=[];
  private restart:Restart|null=null;
  private timer:NodeJS.Timeout|undefined;
  constructor(private live:LiveService,private shutdown?:()=>void){}

  state(){
    const now=Date.now();
    this.announcements=this.announcements.filter(a=>a.expires>now);
    return {serverTime:now,announcements:this.announcements,restart:this.restart};
  }

  announce(body:Record<string,unknown>){
    const message=String(body.message??"").replace(/[\u0000-\u001f\u007f]/g," ").trim();
    if(!message||message.length>240)throw new ApiError(400,"Enter an announcement of 1–240 characters.");
    const at=Date.now();
    this.state();
    this.announcements.push({id:randomUUID(),message,at,expires:at+120000});
    this.announcements=this.announcements.slice(-12);
    console.log(`[local-admin] Announcement: ${message}`);
    return this.broadcast();
  }

  schedule(body:Record<string,unknown>){
    if(!this.shutdown)throw new ApiError(503,"Restart control is unavailable.");
    if(this.restart)throw new ApiError(409,"A restart is already scheduled.");
    const seconds=body.seconds;
    if(typeof seconds!=="number"||!Number.isInteger(seconds)||seconds<30||seconds>600)throw new ApiError(400,"Choose a countdown of 30–600 seconds.");
    const reason=String(body.reason??"").replace(/[\u0000-\u001f\u007f]/g," ").trim().slice(0,160)||"Server maintenance";
    this.restart={id:randomUUID(),deadline:Date.now()+seconds*1000,reason};
    this.timer=setTimeout(()=>{this.timer=undefined;this.shutdown?.();},seconds*1000);
    this.timer.unref();
    console.log(`[local-admin] Restart scheduled in ${seconds} seconds: ${reason}`);
    return this.broadcast();
  }

  cancel(){
    if(!this.restart||!this.timer)throw new ApiError(409,"No restart countdown can be cancelled.");
    clearTimeout(this.timer);this.timer=undefined;this.restart=null;
    console.log("[local-admin] Restart cancelled.");
    return this.broadcast();
  }

  private broadcast(){
    const state=this.state();
    this.live.emit("world-notices",state);
    return state;
  }
}
