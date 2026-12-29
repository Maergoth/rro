// Run only with permission for a rendered check. Use the unpacked
// Windows release, not the active install or a player's display.cfg.
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {existsSync,mkdirSync,mkdtempSync,readFileSync} from "node:fs";
import {rm} from "node:fs/promises";
import {resolve} from "node:path";
import {copyCityProject} from "./city-test-package.mjs";

const [flag,source]=process.argv.slice(2);
assert(process.platform==="win32"&&flag==="--rendered"&&source,
  "Requires --rendered and a staged Windows release directory");
const release=JSON.parse(readFileSync(resolve(source,"rro-release.json"),"utf8"));
const scene=resolve("run/models/profile-lamps/scene.json");
assert(existsSync(scene),"Stage the lamp profiling room first");
const folder=resolve("run/world-pass");
mkdirSync(folder,{recursive:true});
const base=mkdtempSync(resolve(folder,"dlss-restart-"));
console.log(release.version,base);
const {exe,project}=copyCityProject(source,base,"rtx-game");
const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>!k.startsWith("RRO_")));
for(const k of ["APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CACHE_HOME","HOME","USERPROFILE","TEMP","TMP"])env[k]=base;
try{
  for(const phase of ["save","restart"]){
    const run=spawnSync(exe,["--position","-25000,-25000","--resolution","1920x1080","--disable-vsync",
      "--rendering-method","forward_plus","--rendering-driver","vulkan","--audio-driver","Dummy","--max-fps","60",
      "--path",project,"--log-file",resolve(base,phase+".log"),"--script",resolve("tools/three/check-dlss-restart.gd")],
    {cwd:base,env:{...env,RRO_DLSS_ROOT:base,RRO_DLSS_STEP:phase,RRO_DLSS_SCENE:scene},
      windowsHide:true,timeout:90000,encoding:"utf8"});
    if(run.error)throw run.error;
    const log=run.stdout+run.stderr;
    console.log(log.split(/\r?\n/).filter(line=>!line.includes("is signed by NVIDIA and the signature was verified.")).join("\n"));
    assert.equal(run.status,0);
    assert(log.includes("DLSS "+phase+" passed"));
    assert.doesNotMatch(log,/SCRIPT ERROR|ERROR: (?!Failed to read the root certificate store)|ObjectDB instances leaked/i);
  }
}finally{
  // Only the copy inside this invocation's private output directory.
  assert.equal(project,resolve(base,"rtx-game"));
  // Windows can hold the process working directory briefly after exit.
  await rm(project,{recursive:true,force:true,maxRetries:10,retryDelay:500});
}
