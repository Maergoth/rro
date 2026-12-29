// Copy just the requested engine's project. Imports can change on first
// launch, so the source remains reusable for a second clean install check.
import assert from "node:assert/strict";
import {cpSync,existsSync} from "node:fs";
import {resolve} from "node:path";

export function copyCityProject(root,work,name){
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
  return {exe,project};
}
