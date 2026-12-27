import {randomUUID} from "node:crypto";
import {ApiError} from "./types.js";

export type PlayerError={status:number;message:string;requestId?:string};

type LinkOperation="http.join"|"http.leave"|"http.snapshot"|"ws.auth"|"ws.subscribe"|"ws.session"|"ws.transport"|"shift.presence";
type LinkCause="rejected"|"auth_timeout"|"session_changed"|"heartbeat_timeout"|"backpressure"|"abnormal_close"|"expired"|"rate_limit";
const recentLinks=new Map<string,{at:number;skipped:number}>();

// Only fixed server labels and server-generated references. Socket reasons,
// URLs and rejection text can all contain player input. Bound noisy retries
// independently of unexpected exceptions, which always go to reportFailure.
export function reportLinkIssue(operation:LinkOperation,kind:LinkCause,code:number,elapsedMs?:number,requestId?:string){
  const key=operation+"."+kind,now=Date.now(),prior=recentLinks.get(key);
  if(prior && now>=prior.at && now-prior.at<5000){prior.skipped++;return;}
  recentLinks.set(key,{at:now,skipped:0});
  console.error(JSON.stringify({event:"server.connection",at:new Date(now).toISOString(),operation,kind,code,
    elapsedMs,requestId,suppressed:prior?.skipped||undefined}));
}

// Messages, Error.cause, absolute paths and even the first line of a stack
// can contain submitted text, account details or credentials. Record only
// trusted operation names, built-in categories and server source locations.
export function reportFailure(operation:string,error:unknown,requestId:string=randomUUID()){
  const kind=error instanceof ApiError?"ApiError":error instanceof TypeError?"TypeError":
    error instanceof SyntaxError?"SyntaxError":error instanceof RangeError?"RangeError":
    error instanceof ReferenceError?"ReferenceError":error instanceof Error?"Error":"Unknown";
  const frames:string[]=[];
  let code:string|number|undefined;
  if(error instanceof Error){
    const e=error as NodeJS.ErrnoException & {errcode?:number};
    if(e.code==="ERR_SQLITE_ERROR")code=Number.isInteger(e.errcode)?"SQLITE_"+e.errcode:e.code;
    else if(e.code && ["ENOENT","EACCES","ENOSPC","ECONNRESET","EPIPE","ERR_INVALID_ARG_TYPE","ERR_OUT_OF_RANGE"].includes(e.code))code=e.code;
    else if(error instanceof ApiError)code=error.status;
    const stack=typeof error.stack==="string"?error.stack:"";
    for(const line of stack.split("\n")){
      const source=/^\s+at .*[\\/](?:dist[\\/]server|apps[\\/]server[\\/]src)[\\/]([\w.-]+\.[jt]s:\d+:\d+)\)?$/.exec(line);
      if(source)frames.push(source[1]!);
      if(frames.length===6)break;
    }
  }
  console.error(JSON.stringify({event:"server.error",at:new Date().toISOString(),requestId,operation,kind,code,frames}));
  return requestId;
}

export function playerError(operation:string,error:unknown,requestId?:string):PlayerError{
  if(error instanceof ApiError && Number.isInteger(error.status) && error.status>=400 && error.status<500)
    return {status:error.status,message:error.message};
  return {status:500,message:"Something went wrong. Please try again.",requestId:reportFailure(operation,error,requestId)};
}
