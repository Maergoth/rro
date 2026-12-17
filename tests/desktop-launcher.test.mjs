import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {copyFileSync,mkdirSync,mkdtempSync,readFileSync,readdirSync,rmSync,statSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join,resolve} from "node:path";
import {test} from "node:test";
import {desktopLog,desktopPaths,desktopRuntime,failedBeforeStartup,runDesktopWindow} from "../tools/three/desktop.mjs";

function fixture(t){
  const root=mkdtempSync(join(tmpdir(),"rro desktop-"));
  t.after(()=>rmSync(root,{recursive:true,force:true}));
  const env={...process.env,APPDATA:root,HOME:root,XDG_DATA_HOME:join(root,"xdg"),XDG_STATE_HOME:join(root,"state"),GODOT:"standard-godot"};
  const profile=join(root,"Godot","app_userdata","Rush & Revenue Online");
  mkdirSync(profile,{recursive:true});
  const cfg=text=>writeFileSync(join(profile,"display.cfg"),text);
  const runtime=(...flags)=>desktopRuntime(flags,root,env,"win32");
  return {root,env,cfg,runtime};
}

test("Linux prefers Vulkan, accepts OpenGL and keeps the local world outside the installation",async t=>{
  const {root,env}=fixture(t);
  const paths=desktopPaths(env,"linux");
  const runtime=(...flags)=>desktopRuntime(flags,root,env,"linux");
  assert.equal(paths.profile,join(root,"xdg","rush-revenue-online"));
  assert.equal(paths.run,join(root,"state","rush-revenue-online"));
  assert.equal(desktopPaths({HOME:root},"linux").settings,join(root,".local","share","godot"));
  assert.equal(runtime().flag,"--vulkan");
  assert.equal(runtime("--rtx").env.RRO_RENDERERS,"OpenGL,Vulkan");
  const folder=join(paths.settings,"app_userdata","Rush & Revenue Online");
  mkdirSync(folder,{recursive:true});
  writeFileSync(join(folder,"display.cfg"),'[display]\nrenderer="OpenGL"');
  assert.equal(runtime().flag,"--gl");
  assert.equal(runtime("--vulkan").flag,"--vulkan");
  const seen=[];
  const result=await runDesktopWindow("--vulkan",r=>seen.push(r.flag)===1?75:0,env,root,()=>{},"linux");
  assert.deepEqual(seen,["--vulkan","--gl"]);
  assert.equal(result,0);
});

test("desktop respects display renderer and explicit shortcuts, including an incomplete RTX installation",t=>{
  const {root,cfg,runtime}=fixture(t);
  assert.equal(runtime().renderer,"Vulkan");
  cfg('[other]\nrenderer="Vulkan"');
  assert.equal(runtime().renderer,"Vulkan");
  cfg('[display]\r\nrenderer = "Vulkan"\r\n');
  assert.equal(runtime().renderer,"Vulkan");
  assert.equal(runtime("--gl").renderer,"OpenGL");
  cfg('[display]\nrenderer="RTX"');
  const engine=join(root,"run","rtx-test","engine");
  mkdirSync(engine,{recursive:true});
  for(const file of ["godot.windows.editor.x86_64.exe","sl.interposer.dll","sl.common.dll","sl.dlss.dll"])
    writeFileSync(join(engine,file),"");
  assert.equal(runtime().fallback,true);
  assert.equal(runtime("--rtx").renderer,"Vulkan");
  assert.equal(runtime().env.RRO_RENDERERS,"OpenGL,Vulkan");
  writeFileSync(join(engine,"nvngx_dlss.dll"),"");
  assert.equal(runtime().renderer,"RTX");
  assert.equal(runtime().env.GODOT,join(engine,"godot.windows.editor.x86_64.exe"));
  assert.equal(runtime().project,"run/rtx-test/client");
  assert.equal(runtime().env.RRO_RENDERERS,"OpenGL,Vulkan,RTX");
  assert.equal(runtime("--vulkan").renderer,"Vulkan");
  assert.equal(runtime("--vulkan").env.GODOT,"standard-godot");
  assert.equal(runtime("--gl").project,"apps/client-godot");
});

test("Restart now replaces just the selected engine, ignores the original shortcut, and never loops on an unchanged preference",async t=>{
  const {root,env,cfg}=fixture(t);
  const engine=join(root,"run","rtx-test","engine");
  mkdirSync(engine,{recursive:true});
  for(const file of ["godot.windows.editor.x86_64.exe","sl.interposer.dll","sl.common.dll","sl.dlss.dll","nvngx_dlss.dll"])
    writeFileSync(join(engine,file),"");
  const seen=[];
  const status=await runDesktopWindow("--rtx",runtime=>{
    seen.push([runtime.renderer,runtime.env.GODOT]);
    if(seen.length===3)return 0;
    cfg('[display]\nrenderer="'+(seen.length===1?"Vulkan":"OpenGL")+'"');
    return 75;
  },desktopRuntime(["--rtx"],root,env,"win32").env,root,()=>{},"win32");
  assert.equal(status,0);
  assert.deepEqual(seen,[["RTX",join(engine,"godot.windows.editor.x86_64.exe")],["Vulkan","standard-godot"],["OpenGL","standard-godot"]]);
  assert.equal(await runDesktopWindow("--gl",()=>75,env,root,()=>{},"win32"),1);
  assert.equal(await runDesktopWindow("--gl",()=>7,env,root,()=>{}),7);
});

test("Windows prefers the complete DLSS build and falls back only during startup",async t=>{
  const {root,cfg,env,runtime}=fixture(t);
  const engine=join(root,"run","rtx-test","engine");
  mkdirSync(engine,{recursive:true});
  for(const name of ["godot.windows.editor.x86_64.exe","sl.interposer.dll","sl.common.dll","sl.dlss.dll","nvngx_dlss.dll"])
    writeFileSync(join(engine,name),"");
  assert.equal(runtime().flag,"--rtx");
  assert.equal(runtime("--vulkan").renderer,"Vulkan");
  cfg('[display]\nrenderer="OpenGL"');
  assert.equal(runtime().flag,"--gl");
  const seen=[];
  const status=await runDesktopWindow("--rtx",r=>{
    seen.push([r.flag,r.env.GODOT]);
    return r.flag==="--gl"?0:failedBeforeStartup;
  },runtime("--rtx").env,root,()=>{},"win32");
  assert.equal(status,0);
  assert.deepEqual(seen,[["--rtx",join(engine,"godot.windows.editor.x86_64.exe")],["--vulkan","standard-godot"],["--gl","standard-godot"]]);
  assert.equal(await runDesktopWindow("--rtx",()=>7,env,root,()=>{},"win32"),7);
});

test("a quiet portable launch retains errors and exit status without recording inputs",t=>{
  const {root,env,cfg}=fixture(t);
  cfg('[display]\nrenderer="Vulkan"');
  const scripts=join(root,"tools","three"),imports=join(root,"apps","client-godot",".godot");
  mkdirSync(scripts,{recursive:true});
  mkdirSync(imports,{recursive:true});
  writeFileSync(join(imports,"global_script_class_cache.cfg"),"");
  // Stand in for the host. No Godot, profile, world server or network.
  writeFileSync(join(scripts,"career.mjs"),`
    import {spawnSync} from "node:child_process";
    console.log("ignored stdout");
    console.log("[2026-12-14T20:32:00] WS task.claim status=409 result=0 ref=abc private-input");
    console.log("[2026-12-14T20:32:00] HTTP status=500 result=0 ref=ref-id");
    console.error(JSON.stringify({event:"server.error",operation:"ws.leave",kind:"Error",requestId:"ref-id",frames:["realtime.js:1:2"],body:"private-input"}));
    console.error("Authorization: Bearer private-input");
    console.error("RRO_CAREER_TOKEN=private-input");
    console.error("command: private-input");
    spawnSync(process.execPath,["-e",\`
      console.error("SCRIPT ERROR: Invalid access to property 'shift'");
      console.error("   at: refresh (res://scripts/shift_bar.gd:162)");
    \`],{stdio:"inherit",windowsHide:true});
    process.stderr.write("final diagnostic");
    process.exitCode=process.env.RRO_RENDERERS==="OpenGL,Vulkan" && process.argv.includes("--vulkan")?7:8;
  `);
  const run=spawnSync(process.execPath,[resolve("tools/three/desktop.mjs"),"--portable"],
    {cwd:root,env,windowsHide:true,encoding:"utf8",timeout:10000});
  assert.equal(run.status,7,run.stderr);
  assert.equal(run.stdout+run.stderr,"");
  const text=readFileSync(resolve(root,desktopPaths(env).run,"logs","desktop.log"),"utf8");
  for(const line of ["WS task.claim status=409","HTTP status=500","server.error ws.leave","realtime.js:1:2",
    "SCRIPT ERROR: Invalid access","shift_bar.gd:162","final diagnostic","Exit 7"])assert.ok(text.includes(line),text);
  assert.doesNotMatch(text,/private-input|ignored stdout|RRO_CAREER_TOKEN/);
});

test("desktop logs rotate in place and keep at most two bounded files",t=>{
  const {root}=fixture(t),dir=join(root,"logs"),file=join(dir,"desktop.log");
  const log=desktopLog(file,160);
  for(let i=0;i<80;i++)log("session","message "+i);
  assert.deepEqual(readdirSync(dir).sort(),["desktop.log","desktop.log.1"]);
  for(const name of [file,file+".1"])assert.ok(statSync(name).size<=160);
  assert.match(readFileSync(file,"utf8"),/message 79/);
});

test("Windows shortcuts only forward the requested renderer and keep startup output off screen",
  {skip:process.platform!=="win32"},t=>{
    const {root,env}=fixture(t);
    const scripts=join(root,"tools","three");
    mkdirSync(scripts,{recursive:true});
    for(const file of ["Play.cmd","Play Vulkan.cmd","Play RTX.cmd"])copyFileSync(file,join(root,file));
    writeFileSync(join(scripts,"desktop.mjs"),`
      import {writeFileSync} from "node:fs";
      console.error("startup diagnostic");
      writeFileSync("launch.json",JSON.stringify(process.argv.slice(2)));
    `);
    for(const [shortcut,flag] of [["Play.cmd",""],["Play.cmd --gl","--gl"],
      ['"Play Vulkan.cmd"',"--vulkan"],['"Play RTX.cmd"',"--rtx"]]){
      const result=spawnSync(process.env.ComSpec,["/d","/c","call "+shortcut],
        {cwd:root,env,windowsHide:true,windowsVerbatimArguments:true,encoding:"utf8",timeout:8000});
      assert.equal(result.status,0,result.stdout+result.stderr);
      assert.equal(result.stdout+result.stderr,"");
      assert.deepEqual(JSON.parse(readFileSync(join(root,"launch.json"),"utf8")),["--source",flag].filter(Boolean));
    }
  });
