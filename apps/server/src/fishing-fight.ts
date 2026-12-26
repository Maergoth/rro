import {ApiError} from "./types.js";

// Reel transitions are quantized to 50 ms. The client previews the same integer
// simulation in fishing_cast.gd. Only the settlement request replays the fight.
export const tickMs=50, maxFrames=640, warningFrames=25;
export type Fight={
  bite:number;window:number;rod:number;line:number;stamina:number;distance:number;
  pulls:[number,number][];
};
export function fightPlan(difficulty:number,size:number,rod:number,line:number,rank:number,roll:(n:number)=>number):Fight{
  const bite=2400+roll(2000);
  const pulls:Fight["pulls"]=[];
  let end=0;
  while(end<maxFrames){
    pulls.push([end+=30+roll(12)-difficulty,12+roll(8)]);
    pulls.push([end+=16+roll(8)+difficulty,70+4*difficulty+roll(7)]);
  }
  return {bite,window:790-45*difficulty+rod+Math.min(60,rank*3),
    rod:106+Math.floor(rod/3),line:112+14*line,
    stamina:158+56*difficulty+Math.floor(size*48/1000),distance:90+24*difficulty+Math.floor(size/24),pulls};
}

export function newFight(plan:Fight){
  // The stiffer part of the rig helps cushion the weaker one. There is
  // only one load to manage, and only the two ends of its scale can fail.
  const limit=Math.floor((plan.rod+plan.line+Math.min(plan.rod,plan.line))/3);
  return {frames:0,pull:0,stamina:plan.stamina,distance:plan.distance,tension:42,limit};
}
function approach(value:number,target:number){
  return value+Math.max(-4,Math.min(4,target-value));
}
export function fightStep(plan:Fight,state:ReturnType<typeof newFight>,reel:boolean){
  while(state.frames>=plan.pulls[state.pull]![0])state.pull++;
  const force=state.stamina?plan.pulls[state.pull]![1]:12;
  const running=force>=60;
  state.frames++;
  const {tension,limit}=state;
  // Cross into either red zone exactly at its edge. Even on the hardest
  // run it takes another 1.25 s of wrong input to reach the end. Reversing
  // the input immediately starts backing out, with no delayed damage.
  if(reel){
    if(tension>=limit)state.tension++;
    else if(running)state.tension=Math.min(limit,tension+Math.floor(force/20));
    else state.tension=approach(tension,58+force);
  }else{
    if(tension<=warningFrames)state.tension--;
    else state.tension=approach(tension,running?Math.floor(force*.7):warningFrames);
  }
  if(state.tension>=limit+warningFrames)return plan.line<plan.rod?"line":"rod";
  if(state.tension<=0)return "slack";
  if(state.tension>=40&&(running||reel))state.stamina=Math.max(0,state.stamina-2);
  state.distance=Math.max(0,state.distance+(running?(reel?0:1):reel?-3:0));
  if(!state.stamina&&!state.distance)return "landed";
  return state.frames>=maxFrames?"escape":"";
}

export function replayFight(plan:Fight,body:Record<string,unknown>,elapsed:number){
  const {hookMs,changes,frames}=body;
  if(typeof hookMs!=="number"||!Number.isSafeInteger(hookMs)||hookMs< -1||hookMs>plan.bite+plan.window||
    typeof frames!=="number"||!Number.isSafeInteger(frames)||frames<0||frames>maxFrames||
    !Array.isArray(changes)||changes.length>frames||!changes.every((n,i)=>Number.isSafeInteger(n)&&n>=0&&n<frames&&(!i||n>changes[i-1])))
    throw new ApiError(400,"Invalid reeling inputs.");
  const end=hookMs===-1?plan.bite+plan.window:hookMs+frames*tickMs;
  if(elapsed<end||elapsed>end+12000)throw new ApiError(409,"That cast is outside its time window.");
  if(hookMs<plan.bite){
    if(frames)throw new ApiError(400,"Set the hook before reeling.");
    return hookMs===-1?"miss":"early";
  }
  const state=newFight(plan);
  let edge=0,held=true;
  while(state.frames<frames){
    if(changes[edge]===state.frames){held=!held;edge++;}
    const outcome=fightStep(plan,state,held);
    if(outcome){
      if(state.frames!==frames)throw new ApiError(400,"Reeling continued after the fight.");
      return outcome;
    }
  }
  throw new ApiError(400,"The fish is still fighting.");
}
