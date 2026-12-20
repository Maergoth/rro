// Keep the experimental Forward+ import cache away from the stable client.
// Copy source files only. Engine and SDK binaries stay local under run/.
import {cpSync,existsSync,mkdirSync,readFileSync,writeFileSync} from "node:fs";
import {join,resolve} from "node:path";

const source=resolve("apps/client-godot"),dest=resolve("run/rtx-test/client");
if(!existsSync(join(source,"runtime3d/data/catalog.json")))
  throw new Error("Stage the room and wardrobe assets first with node tools/three/stage.mjs.");
mkdirSync(dest,{recursive:true});
for(const name of ["assets","scripts","runtime3d","main.tscn"]){
  cpSync(join(source,name),join(dest,name),{recursive:true,preserveTimestamps:true});
}
// Only the fork exposes the native Logger and ScriptBacktrace classes.
cpSync("tools/three/streamline_watch.gd",join(dest,"scripts/streamline_watch.gd"));
const project=readFileSync(join(source,"project.godot"),"utf8")
  .replace('"GL Compatibility"','"Forward Plus"')
  .replace('renderer/rendering_method="gl_compatibility"','renderer/rendering_method="forward_plus"');
writeFileSync(join(dest,"project.godot"),project);
