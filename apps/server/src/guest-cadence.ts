import {readFileSync} from "node:fs";
import {createHash} from "node:crypto";
import {resolve} from "node:path";

type Clip={id:string,kind:string,text:string,joinMs?:number,lengthMs?:Record<string,number>};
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

export function guestCadence(text:string,voice:string,party:string,seat:number){
  // Deterministic across courses, reconnects and server retries. Most diners
  // occupy the middle of the range; a few rush or think for longer.
  const roll=createHash("sha256").update("pauses/"+party+"/"+seat).digest().readUInt32LE()/2**32;
  const {min,step,cdf}=script.cadence;
  const pauseMs=min+step*cdf.findIndex(p=>roll<p);
  if(!text)return {readMs:0,pauseMs,phraseGaps:[],punchlineEndMs:0};
  const tokens=words(text);
  const clips:Clip[]=[];
  for(let start=0;start<tokens.length;){
    let end=Math.min(start+longest,tokens.length),clip:Clip|undefined;
    for(;end>start;end--){
      clip=lookup.get(tokens.slice(start,end).join(" "));
      if(clip)break;
    }
    if(!clip?.lengthMs?.[voice]){
      // Legacy/custom menu text can still be read word by word.
      return {readMs:680+tokens.length*415+pauseMs*(text.match(/[,….!?]/g)?.length??0),pauseMs,phraseGaps:[],punchlineEndMs:0};
    }
    clips.push(clip);
    start=end;
  }
  let elapsed=0,punchlineEndMs=0;
  const phraseGaps=clips.map((clip,i)=>{
    elapsed+=clip.lengthMs![voice]!;
    if(clip.kind==="joke")punchlineEndMs=elapsed;
    const next=clips[i+1];
    const gap=next?(clip.joinMs??next.joinMs??pauseMs):0;
    elapsed+=gap;
    return gap;
  });
  return {readMs:elapsed+370,pauseMs,phraseGaps,punchlineEndMs};
}
