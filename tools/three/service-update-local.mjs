// Two independent standard-engine installations. Keep their profiles outside
// the versioned directory, as the Windows launcher does.
import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {copyFileSync,mkdirSync,readFileSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {copyCityProject} from "./city-test-package.mjs";

export function prepareHostUpgrade(source,base){
  const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>!k.startsWith("RRO_")));
  const options={env,windowsHide:true,stdio:"inherit"};
  execFileSync("python",["-B","tools/three/service-update-package.py",resolve(source),base],options);
  const manifest=JSON.parse(readFileSync(resolve(base,"packages.json"),"utf8"));
  return ["800x450","3840x2160"].map(size=>{
    const root=resolve(base,size),profile=resolve(root,"profile");
    const prior="build-1-"+manifest.previous.digest.slice(7,23);
    const next="build-2-"+manifest.candidate.digest.slice(7,23);
    const old=resolve(root,prior);
    mkdirSync(profile,{recursive:true});
    const isolated={...env};
    for(const k of ["APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CACHE_HOME","HOME","USERPROFILE","TEMP","TMP"])isolated[k]=profile;
    copyCityProject(source,old,"game");
    for(const name of ["godot.exe","rro-release.json"])copyFileSync(resolve(source,name),resolve(old,name));
    writeFileSync(resolve(old,"installed.ok"),"godot.exe\r\ngame\r\nrro-release.json\r\n");
    writeFileSync(resolve(root,"current.txt"),prior);
    return {size,env:isolated,install(stage){
      if(stage==="updated"){
        execFileSync("powershell.exe",["-NoProfile","-NonInteractive","-File",
          resolve("tools/three/service-update-patch.ps1"),root],{...options,env:isolated});
      }
      const current=readFileSync(resolve(root,"current.txt"),"utf8").trim();
      assert.equal(current,stage==="updated"?next:prior);
      const dir=resolve(root,current);
      const {version}=JSON.parse(readFileSync(resolve(dir,"rro-release.json"),"utf8"));
      if(stage==="updated")assert.equal(version,"develop-local");
      console.log(size,version,current);
      return {exe:resolve(dir,"godot.exe"),project:resolve(dir,"game")};
    }};
  });
}
