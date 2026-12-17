import {constants,crc32,deflateRawSync,gzipSync} from "node:zlib";
import {serverTiming} from "./server-timing.js";
import type {Snapshot} from "./types.js";

type View=Omit<Snapshot,"layout">;
const floorFields=["hostStand","bar","checkSpots","dutySlots","pantry","proteinCatalog",
  "meatDates","drawers","prepTargets","proteinDrawer","wholeStock"] as const;

// One instance per synchronous publication. Only already-filtered worker views
// enter here. Never retain a roster, inbox, checks or pending tasks in a prefix.
export class StaffPackets {
  private first?:{floor:Partial<View>;parties:View["parties"];prefix:string;block:Buffer;crc:number;size:number};

  encode(view:View,maxChars:number){
    return serverTiming.measure("staffJson",()=>{
      const first=this.first;
      // Check-in permissions can differ even when the party IDs match.
      // Only the exact same immutable projected rows and floor objects qualify.
      if(first && (first.parties!==view.parties || !floorFields.every(key=>first.floor[key]===view[key]))){
        const packet=serverTiming.encode({type:"snapshot",data:view},"staffJson");
        return packet.length>maxChars || packet.length<2048?packet:
          serverTiming.measure("staffGzip",()=>gzipSync(packet,{level:1}));
      }
      const {parties:_,...privateData}=view;
      for(const key of floorFields)delete privateData[key];
      const personal=JSON.stringify(privateData);
      const tail=personal.length===2?"}}":","+personal.slice(1)+"}";
      const floor=first?.floor??Object.fromEntries(floorFields.map(key=>[key,view[key]]));
      const prefix=first?.prefix??JSON.stringify({type:"snapshot",data:{...floor,parties:view.parties}}).slice(0,-2);
      const length=prefix.length+tail.length;
      serverTiming.packetSize(length);
      if(length>maxChars || length<2048)return prefix+tail;
      return serverTiming.measure("staffGzip",()=>{
        // One standard gzip member. FULL_FLUSH ends at a block boundary and
        // resets history. Each worker gets an independent final DEFLATE block.
        const shared=this.first??={floor,parties:view.parties,prefix,
          block:gzipSync(prefix,{level:1,finishFlush:constants.Z_FULL_FLUSH}),
          crc:crc32(prefix),size:Buffer.byteLength(prefix)};
        const body=deflateRawSync(tail,{level:1});
        const trailer=Buffer.allocUnsafe(8);
        trailer.writeUInt32LE(crc32(tail,shared.crc),0);
        trailer.writeUInt32LE((shared.size+Buffer.byteLength(tail))>>>0,4);
        return Buffer.concat([shared.block,body,trailer]);
      });
    });
  }
}
