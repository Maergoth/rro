// The launcher owns the pipes for the whole session, including the local
// server and additional Godot windows. Godot keeps its normal file logger.
import {spawn} from "node:child_process";
import {appendFileSync,existsSync,mkdirSync,readFileSync,renameSync,statSync} from "node:fs";
import {dirname,isAbsolute,join,resolve} from "node:path";
import {homedir} from "node:os";
import {stripVTControlCharacters} from "node:util";

const rtxFiles=["godot.windows.editor.x86_64.exe","sl.interposer.dll","sl.common.dll","sl.dlss.dll","nvngx_dlss.dll"];
// A Linux install can be read-only. Keep the world independent of the
// versioned game directory, and read the same preferences as Godot.
export function desktopPaths(env=process.env,platform=process.platform){
  if(platform!=="linux")return {profile:"data",run:"run",settings:env.APPDATA&&join(env.APPDATA,"Godot")};
  const home=env.HOME||homedir();
  const data=isAbsolute(env.XDG_DATA_HOME||"")?env.XDG_DATA_HOME:join(home,".local","share");
  const state=isAbsolute(env.XDG_STATE_HOME||"")?env.XDG_STATE_HOME:join(home,".local","state");
  return {profile:join(data,"rush-revenue-online"),run:join(state,"rush-revenue-online"),settings:join(data,"godot")};
}
function preference(appData){
  if(!appData)return;
  try{
    const cfg=readFileSync(join(appData,"app_userdata","Rush & Revenue Online","display.cfg"),"utf8");
    let display=false;
    for(const text of cfg.split(/\r?\n/)){
      const line=text.trim();
      if(line.startsWith("["))display=line==="[display]";
      const match=display && /^renderer\s*=\s*"(OpenGL|Vulkan|RTX)"\s*(?:;.*)?$/.exec(line);
      if(match)return match[1];
    }
  }catch{/* A new profile has no settings yet. */}
}

export function desktopRuntime(flags,root=process.cwd(),env=process.env,platform=process.platform){
  const engine=join(root,"run","rtx-test","engine");
  const linux=platform==="linux";
  const available=!linux && rtxFiles.every(file=>existsSync(join(engine,file)));
  const requested=flags.includes("--gl")?"OpenGL":flags.includes("--vulkan")?"Vulkan":
    flags.includes("--rtx")?"RTX":preference(desktopPaths(env,platform).settings)??(available?"RTX":"Vulkan");
  const fallback=requested==="RTX" && !available;
  const renderer=fallback?"Vulkan":requested;
  const standard=env.RRO_STANDARD_GODOT||env.GODOT||"godot";
  return {renderer,fallback,flag:renderer==="RTX"?"--rtx":renderer==="Vulkan"?"--vulkan":"--gl",
    project:renderer==="RTX"?"run/rtx-test/client":"apps/client-godot",
    env:{...env,RRO_STANDARD_GODOT:standard,GODOT:renderer==="RTX"?join(engine,rtxFiles[0]):standard,
      RRO_RENDERERS:available?"OpenGL,Vulkan,RTX":"OpenGL,Vulkan"}};
}

// Only retain the transport operation and response metadata. Validation
// messages can quote submitted names and other private input.
function diagnostic(text,stderr){
  const line=stripVTControlCharacters(text).trim();
  if(!line)return;
  const app=/^\[[\d:T.Z-]+\] ((?:HTTP|WS)(?: [\w.]+)? status=-?\d+ result=-?\d+ ref=[\w-]{0,64})(?: |$)/.exec(line);
  if(app)return app[1];
  if(line.startsWith("{")){
    // server-errors.ts emits vetted categories and source locations only.
    try{
      const data=JSON.parse(line);
      if(data.event==="server.error" || data.event==="server.connection"){
        const fields=[data.event,data.operation,data.kind,data.code,data.requestId,...(data.frames??[])];
        return fields.filter(f=>/^[\w.:-]{1,64}$/.test(String(f)) && f!=null).join(" ");
      }
    }catch{}
    return;
  }
  if(!stderr && !/^(?:(?:SCRIPT |USER )?(?:ERROR|WARNING):|at:|\[\d+\]|.*\berror TS\d+:)/i.test(line))return;
  if(/password|passwd|secret|token|authorization|bearer|cookie|nonce|payload|credential|command|argv|spawnargs|cmdline|api[_-]?key|username|input:|RRO_|https?:\/\/|@|[{}]|[\w-]{43,}/i.test(line))
    return "[private diagnostic omitted]";
  return line;
}

export function desktopLog(file=resolve(desktopPaths().run,"logs/desktop.log"),limit=2*1024*1024){
  return (stage,message)=>{
    // Open only for the append. A second launcher can rotate the log while
    // the original host is running. Log failures never stop the game.
    try{
      mkdirSync(dirname(file),{recursive:true});
      const entry=`${new Date().toISOString()} [${stage}] ${message}\n`;
      const bytes=Buffer.byteLength(entry);
      if(bytes>limit)return;
      if((statSync(file,{throwIfNoEntry:false})?.size??0)+bytes>limit)renameSync(file,file+".1");
      appendFileSync(file,entry,{mode:0o600});
    }catch{}
  };
}

function capture(stream,stderr,write){
  let pending="";
  function flush(){
    if(pending!==null){
      const line=diagnostic(pending,stderr);
      if(line)write(line);
    }
    pending="";
  }
  stream.setEncoding("utf8").on("data",chunk=>{
    const parts=chunk.split("\n");
    for(let i=0;i<parts.length;i++){
      if(i)flush();
      if(pending!==null)pending=pending.length+parts[i].length>8192?null:pending+parts[i];
    }
  }).on("end",flush);
}

export function runQuiet(stage,program,args,env,log){
  return new Promise(resolveStatus=>{
    const child=spawn(program,args,{env,stdio:["ignore","pipe","pipe"],windowsHide:true});
    capture(child.stdout,false,line=>log(stage,line));
    capture(child.stderr,true,line=>log(stage+" stderr",line));
    child.on("error",error=>log(stage,"Could not start ("+(error.code??"unknown")+")"));
    child.once("close",code=>{
      const status=code==null || code<0?1:code;
      log(stage,"Exit "+status);
      resolveStatus(status);
    });
  });
}

// Only the window host can tell a graphics startup failure from a later
// crash. Never retry merely because the client returned a nonzero exit code.
export const failedBeforeStartup=Symbol("graphics startup failed");

// Keep the local service and the window's seat alive while replacing only
// the graphics process. Exit 75 is reserved by main.gd for Restart now.
export async function runDesktopWindow(flag,play,env=process.env,root=process.cwd(),log=desktopLog(),platform=process.platform){
  let runtime=desktopRuntime([flag],root,env,platform);
  for(;;){
    const status=await play(runtime);
    const retry=status===failedBeforeStartup;
    if(retry && runtime.flag==="--gl")return 1;
    if(!retry && status!==75)return status;
    const next=desktopRuntime(retry?[runtime.flag==="--rtx"?"--vulkan":"--gl"]:[],root,env,platform);
    if(next.flag===runtime.flag){
      log("desktop","Restart requested without a different available renderer");
      return 1;
    }
    log("desktop",retry?runtime.renderer+" failed at startup, retrying with "+next.renderer:"Restarting "+runtime.renderer+" as "+next.renderer);
    if(next.project!==runtime.project && env.RRO_SOURCE_CLIENT==="1"){
      if(next.renderer==="RTX" && await runQuiet("stage RTX",process.execPath,["tools/three/rtx-stage.mjs"],next.env,log))return 1;
      if(await runQuiet("import",next.env.GODOT,["--headless","--path",next.project,"--import"],next.env,log))return 1;
    }
    runtime=next;
  }
}

export async function launchDesktop(flags){
  const log=desktopLog(),{renderer,fallback,flag,project,env}=desktopRuntime(flags);
  env.RRO_SOURCE_CLIENT=flags.includes("--source")?"1":"0";
  log("desktop",fallback?"RTX runtime missing, using "+renderer:"Starting "+renderer);
  const steps=[];
  if(flags.includes("--source")){
    if(!existsSync("node_modules/typescript/bin/tsc")||!existsSync("node_modules/meshoptimizer/package.json"))
      steps.push(process.platform==="win32"?["install",process.env.ComSpec||"cmd.exe",["/d","/c","npm ci"]]:["install","npm",["ci"]]);
    steps.push(["build",process.execPath,["node_modules/typescript/bin/tsc","-p","apps/server/tsconfig.json"]],
      ["stage",process.execPath,["tools/three/stage.mjs"]]);
    if(renderer==="RTX")steps.push(["stage RTX",process.execPath,["tools/three/rtx-stage.mjs"]]);
  }
  if(flags.includes("--source") || flags.includes("--portable") && !existsSync(join(project,".godot/global_script_class_cache.cfg")))
    steps.push(["import",env.GODOT,["--headless","--path",project,"--import"]]);
  steps.push(["session",process.execPath,["--no-warnings","tools/three/career.mjs","--desktop-host",flag]]);
  for(const [stage,program,args] of steps){
    const status=await runQuiet(stage,program,args,env,log);
    if(status)return status;
  }
  return 0;
}

if(process.argv[1] && resolve(process.argv[1])===import.meta.filename)
  process.exitCode=await launchDesktop(process.argv.slice(2));
