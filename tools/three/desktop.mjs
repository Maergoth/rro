// The launcher owns the pipes for the whole session, including the local
// server and additional Godot windows. Godot keeps its normal file logger.
import {spawn} from "node:child_process";
import {appendFileSync,existsSync,mkdirSync,renameSync,statSync} from "node:fs";
import {dirname,isAbsolute,join,resolve} from "node:path";
import {homedir} from "node:os";
import {stripVTControlCharacters} from "node:util";

const rtxFiles=["godot.windows.editor.x86_64.exe","sl.interposer.dll","sl.common.dll","sl.dlss.dll","nvngx_dlss.dll"];
// A Linux install can be read-only. Keep the world independent of the
// versioned game directory.
export function desktopPaths(env=process.env,platform=process.platform){
  if(platform!=="linux")return {profile:"data",run:"run"};
  const home=env.HOME||homedir();
  const data=isAbsolute(env.XDG_DATA_HOME||"")?env.XDG_DATA_HOME:join(home,".local","share");
  const state=isAbsolute(env.XDG_STATE_HOME||"")?env.XDG_STATE_HOME:join(home,".local","state");
  return {profile:join(data,"rush-revenue-online"),run:join(state,"rush-revenue-online")};
}

export function desktopRuntime(root=process.cwd(),env=process.env,platform=process.platform){
  const engine=join(root,"run","rtx-test","engine");
  const rtx=platform==="win32" && rtxFiles.every(file=>existsSync(join(engine,file)));
  const launchEnv={...env,GODOT:rtx?join(engine,rtxFiles[0]):env.GODOT||"godot"};
  delete launchEnv.RRO_RENDERERS;
  delete launchEnv.RRO_STANDARD_GODOT;
  return {rtx,project:rtx?"run/rtx-test/client":"apps/client-godot",env:launchEnv};
}

export function desktopClientArgs({rtx,env}){
  const args=rtx?["--path","run/rtx-test/client"]:
    env.RRO_CLIENT_PACK?["--main-pack",env.RRO_CLIENT_PACK]:["--path","apps/client-godot"];
  return [...args,"--rendering-method","forward_plus","--rendering-driver","vulkan"];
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

const driverMessage="Rush & Revenue Online requires Vulkan. Update your graphics driver from NVIDIA, AMD or Intel, then restart the game. If the problem continues, check that your graphics card supports Vulkan.";

// Startup output arrives on two streams and can split in the middle of a
// word. Keep the tails separate and retain only the classification for logs.
export function graphicsStartup(){
  const tails={};
  // Both engines can report a legacy loader or optional feature during a healthy startup.
  const optional=/vkEnumerateInstanceVersion not available, assuming Vulkan|Vulkan (?:Variable Rate Shading|multiview) not supported/i;
  let started=false,graphicsError=false,projectError=false;
  return {
    observe(pipe,chunk){
      if(started)return;
      const line=(tails[pipe]??"")+chunk;
      tails[pipe]=line.slice(-512);
      started=/Client v[^\r\n]+ started|Title menu ready/.test(line);
      started ||= /Vulkan [\d.]+ - Forward\+ - (?:Streamline - )?Using Device/.test(line);
      graphicsError ||= line.split(/[\r\n]+/).some(part=>/\bVK_ERROR_\w+/i.test(part) ||
        !optional.test(part) &&
        /vulkan|vkCreateInstance|display driver|rendering device|graphics driver|video (?:card )?driver/i.test(part) &&
        /error|fail|unable|cannot|could not|no suitable|does not support|not supported|not available|not found|not to support/i.test(part));
      projectError ||= /SCRIPT ERROR:|project\.godot|\.pck\b|project data|failed to load (?:script|resource)|main scene/i.test(line);
    },
    driverFailed(code){
      return code!==null && code!==0 && !started && graphicsError && !projectError;
    }
  };
}

// Play.cmd suppresses the host's stdout and stderr. Show a native message
// only when the actual desktop client diagnosed a Vulkan startup failure.
export function showDriverError(platform=process.platform,run=runQuiet,log=desktopLog()){
  log("desktop",driverMessage);
  if(platform!=="win32")return;
  const host=join(process.env.SystemRoot||"C:\\Windows","System32","WindowsPowerShell","v1.0","powershell.exe");
  const command="Add-Type -AssemblyName System.Windows.Forms; [void][System.Windows.Forms.MessageBox]::Show('"+driverMessage+"','Vulkan required','OK','Error')";
  return run("driver message",host,["-NoProfile","-NonInteractive","-Command",command],process.env,log);
}

export async function launchDesktop(flags){
  const log=desktopLog(),{rtx,project,env}=desktopRuntime();
  log("desktop",rtx?"Starting Vulkan with RTX":"Starting Vulkan");
  const steps=[];
  if(flags.includes("--source")){
    if(!existsSync("node_modules/typescript/bin/tsc")||!existsSync("node_modules/meshoptimizer/package.json"))
      steps.push(process.platform==="win32"?["install",process.env.ComSpec||"cmd.exe",["/d","/c","npm ci"]]:["install","npm",["ci"]]);
    steps.push(["build",process.execPath,["node_modules/typescript/bin/tsc","-p","apps/server/tsconfig.json"]],
      ["stage",process.execPath,["tools/three/stage.mjs"]]);
    if(rtx)steps.push(["stage RTX",process.execPath,["tools/three/rtx-stage.mjs"]]);
  }
  if(flags.includes("--source") || flags.includes("--portable") && !existsSync(join(project,".godot/global_script_class_cache.cfg")))
    steps.push(["import",env.GODOT,["--headless","--path",project,"--import"]]);
  steps.push(["session",process.execPath,["--no-warnings","tools/three/career.mjs","--desktop-host",...(rtx?["--rtx"]:[])]]);
  for(const [stage,program,args] of steps){
    const status=await runQuiet(stage,program,args,env,log);
    if(status)return status;
  }
  return 0;
}

if(process.argv[1] && resolve(process.argv[1])===import.meta.filename)
  process.exitCode=await launchDesktop(process.argv.slice(2));
