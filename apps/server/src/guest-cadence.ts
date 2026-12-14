import {readFileSync,statSync} from "node:fs";
import {createHash} from "node:crypto";
import {resolve} from "node:path";

type Clip={id:string,kind:string,text:string,pauseMs:number,joinMs?:number,lengthMs?:Record<string,number>};
type Speech={fragments:Clip[],cadence:{min:number,step:number,cdf:number[]}};
const script=JSON.parse(readFileSync(resolve("packages/game-data/menu/speech.json"),"utf8")) as Speech;
// Mirrors guest_voice.gd. The longest match keeps an item name like
// "honey mustard salmon" intact even if "honey mustard" is a dressing.
function words(line:string){return line.toLowerCase().replace(/[….,!?'"’“”:;—]/g,"").trim().split(/\s+/);}
const byId=new Map(script.fragments.map(clip=>[clip.id,clip.text]));
export function phrase(id:string){
  const text=byId.get(id);
  if(!text)throw Error("Missing guest phrase "+id);
  return text;
}
const lookup=new Map(script.fragments.map(clip=>[words(clip.text).join(" "),clip]));
const longest=Math.max(...script.fragments.map(clip=>words(clip.text).length));

// A local Career process can opt in to a private actor bank. Keep only
// durations in memory. The ordinary cast stays in saves and public content.
let localLengths:Map<string,number>|undefined;
export function registerLocalGuest(path:string):boolean{
  localLengths=undefined;
  try{
    if(statSync(path).size>64*1024*1024)return false;
    const data=readFileSync(path),base=4+data.readUInt32LE();
    if(base>1024*1024 || base>=data.length)return false;
    const index=JSON.parse(data.toString("utf8",4,base));
    if(Object.keys(index).length!==script.fragments.length)return false;
    const lengths=new Map<string,number>();
    let offset=0;
    for(const clip of script.fragments){
      const row=index[clip.id];
      if(!Array.isArray(row) || row.length<5 || row.length>6 || row[0]!==clip.text || row[4]!==clip.pauseMs)return false;
      const [,pos,size,ms,,variants=[]]=row;
      if(!Number.isInteger(ms) || ms<1 || ms>8000 || !Array.isArray(variants))return false;
      for(const span of [[pos,size],...variants]){
        if(!Array.isArray(span) || span.length!==2 || span[0]!==offset || !Number.isInteger(span[1]) || span[1]<=58)return false;
        const start=base+offset;
        offset+=span[1];
        if(base+offset>data.length)return false;
        // import_actor.py writes mono 24 kHz Vorbis, padding every alternate
        // to the same frame count. Check the final sample against the index.
        const take=data.subarray(start,base+offset),end=take.lastIndexOf("OggS");
        if(take.toString("ascii",0,4)!=="OggS" || take.toString("ascii",29,35)!=="vorbis" ||
          take[39]!==1 || take.readUInt32LE(40)!==24000 || end<58 || !(take[end+5]!&4) ||
          Math.abs(Number(take.readBigUInt64LE(end+6))/24-ms)>.5)return false;
      }
      lengths.set(clip.id,ms);
    }
    if(base+offset!==data.length)return false;
    localLengths=lengths;
    return true;
  }catch{return false;}
}

export function guestVoice(party:string|null|undefined,seat:number,count:number,stock:string){
  if(!localLengths)return stock;
  // Use the original drinks seat from tableParty, even if a visitor or
  // a second tray changes who is speaking on a later ticket.
  const first=party?createHash("sha256").update("table/"+party).digest()[10]!%count:0;
  return seat===first?"local":stock;
}

export function guestCadence(text:string,voice:string,party:string,seat:number){
  // Deterministic across courses, reconnects and server retries. Most diners
  // occupy the middle of the range; a few rush or think for longer.
  const roll=createHash("sha256").update("pauses/"+party+"/"+seat).digest().readUInt32LE()/2**32;
  const {min,step,cdf}=script.cadence;
  const pauseMs=min+step*cdf.findIndex(p=>roll<p);
  if(!text)return {readMs:0,pauseMs,phraseGaps:[],punchlineEndMs:0};
  const tokens=words(text);
  const clips:Clip[]=[];
  const duration=(clip:Clip)=>voice==="local"?localLengths?.get(clip.id):clip.lengthMs?.[voice];
  for(let start=0;start<tokens.length;){
    let end=Math.min(start+longest,tokens.length),clip:Clip|undefined;
    for(;end>start;end--){
      clip=lookup.get(tokens.slice(start,end).join(" "));
      if(clip)break;
    }
    if(!clip || !duration(clip)){
      // Legacy/custom menu text can still be read word by word.
      return {readMs:680+tokens.length*415+pauseMs*(text.match(/[,….!?]/g)?.length??0),pauseMs,phraseGaps:[],punchlineEndMs:0};
    }
    clips.push(clip);
    start=end;
  }
  let elapsed=0,punchlineEndMs=0;
  const phraseGaps=clips.map((clip,i)=>{
    elapsed+=duration(clip)!;
    if(clip.kind==="joke")punchlineEndMs=elapsed;
    const next=clips[i+1];
    const gap=next?(clip.joinMs??next.joinMs??pauseMs):0;
    elapsed+=gap;
    return gap;
  });
  return {readMs:elapsed+370,pauseMs,phraseGaps,punchlineEndMs};
}
