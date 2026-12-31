import type {Database} from "./types.js";
import {bodySize} from "./vehicle-geometry.js";
import {condition,settleVitals} from "./vitals.js";

type Event={seq:number,walker:string,x:number,z:number,dx:number,dz:number,speed:number,at:number};
type Activity={seq:number,events:Event[],receipts:{seq:number,cost:number}[]};
type Position={mode:string,x:number,z:number,yaw:number,at:number,speed:number,vehicle:string,street?:Activity};

// Walkers follow local, survey-derived paths. Only carry short-lived reactions
// on existing presence reports. No server actors, timers or player targets.
export function visibleEvents(activity:Activity|undefined,now:number){
  return activity?.events.filter(e=>now-e.at<(e.speed?2850:1800));
}

function valid(e:Event,a:Position,b:Position){
  if(typeof e.walker!=="string"||!e.walker||e.walker.length>160||
     ![e.x,e.z,e.dx,e.dz,e.speed].every(Number.isFinite)||Math.abs(Math.hypot(e.dx,e.dz)-1)>.02)return false;
  const x=b.x-a.x,z=b.z-a.z;
  const f=Math.min(1,Math.max(0,((e.x-a.x)*x+(e.z-a.z)*z)/Math.max(.0001,x*x+z*z)));
  const gap=Math.hypot(e.x-a.x-x*f,e.z-a.z-z*f);
  if(!e.speed)return a.mode==="foot"&&b.mode==="foot"&&gap<=3.25;
  if(a.mode!=="car"||b.mode!=="car"||a.vehicle!==b.vehicle||e.speed<2||e.speed>35)return false;
  const car=bodySize(a.vehicle);
  if(gap>Math.hypot(car.length,car.width)*.5+.58)return false;
  // Accept either bumper, including a reverse over the contact point.
  return Math.abs(e.dx*Math.sin(b.yaw)+e.dz*Math.cos(b.yaw))>.65&&
    x*e.dx+z*e.dz>.001&&e.speed<=Math.max(Math.abs(a.speed),Math.abs(b.speed))+6;
}

export function encounters(db:Database,id:string,a:Position,b:Position,raw:unknown){
  if(!Array.isArray(raw)||!raw.length)return;
  const live=b.street??{seq:0,events:[],receipts:[]};
  live.events=live.events.filter(e=>b.at-e.at<4000);
  const ack=[];
  let total=0;
  for(const event of raw.slice(0,8)){
    if(!event||!Number.isSafeInteger(event.seq)||event.seq<=0)continue;
    const {seq,walker,x,z,dx,dz,speed}=event;
    const e={seq,walker,x,z,dx,dz,speed,at:b.at};
    if(seq<=live.seq){
      ack.push(live.receipts.find(r=>r.seq===seq)??{seq,cost:0});
      continue;
    }
    live.seq=seq;
    const receipt={seq,cost:0};
    ack.push(receipt);
    live.receipts.push(receipt);
    if(!valid(e,a,b)||live.events.length>=16||live.events.some(old=>old.walker===walker&&
        (old.speed||!speed&&b.at-old.at<1800)))continue;
    live.events.push(e);
    if(speed){
      const v=condition(db,"",id,b.at);
      if(!v.zen){
        receipt.cost=Math.min(Math.max(0,v.mental-total),Math.min(12,3+Math.round(speed*.4)));
        total+=receipt.cost;
      }
    }
  }
  live.receipts=live.receipts.slice(-16);
  if(total){
    const v=condition(db,"",id,b.at);
    settleVitals(db,"",id,b.at,v,v.physical,0,total);
  }
  b.street=live;
  return ack;
}

export type {Activity};
