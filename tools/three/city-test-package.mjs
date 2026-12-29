// Copy just the requested engine's project. Imports can change on first
// launch, so the source remains reusable for a second clean install check.
import assert from "node:assert/strict";
import {cpSync,existsSync,readdirSync} from "node:fs";
import {resolve} from "node:path";

export function copyCityProject(root,work,name,local=false){
  assert.ok(["game","rtx-game"].includes(name));
  const exe=resolve(root,name==="game"?"godot.exe":"rtx-engine/godot.windows.editor.x86_64.exe");
  assert.ok(existsSync(exe),exe);
  const project=resolve(work,name);
  cpSync(resolve(root,name),project,{recursive:true});
  // Mirror Initialize-RTXProject. Fresh archives ship the shared files once,
  // with the fork's own imports and UID files alongside.
  if(name==="rtx-game")for(const dir of ["assets","scripts","runtime3d"]){
    cpSync(resolve(root,"game",dir),resolve(project,dir),{recursive:true,force:false});
  }
  // Apply local code to this temporary project only. Keep the fork's own
  // logger, assets and imports when testing development changes.
  if(local)for(const dir of ["scripts","runtime3d"]){
    const from=resolve("apps/client-godot",dir);
    for(const file of readdirSync(from))if(/\.(gd|gdshader|gdshaderinc)$/.test(file)&&file!=="streamline_watch.gd"){
      cpSync(resolve(from,file),resolve(project,dir,file));
    }
  }
  return {exe,project};
}
