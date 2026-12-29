import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {copyFileSync,mkdirSync,mkdtempSync,readFileSync,readdirSync,rmSync,statSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join,resolve} from "node:path";
import {test} from "node:test";
import {desktopClientArgs,desktopLog,desktopPaths,desktopRuntime,graphicsStartup,showDriverError} from "../tools/three/desktop.mjs";

function fixture(t){
  const root=mkdtempSync(join(tmpdir(),"rro desktop-"));
  t.after(()=>rmSync(root,{recursive:true,force:true}));
  const env={...process.env,APPDATA:root,HOME:root,XDG_DATA_HOME:join(root,"xdg"),XDG_STATE_HOME:join(root,"state"),GODOT:"standard-godot",RRO_RENDERERS:"OpenGL,Vulkan,RTX",RRO_STANDARD_GODOT:"obsolete"};
  const profile=join(root,"Godot","app_userdata","Rush & Revenue Online");
  mkdirSync(profile,{recursive:true});
  const cfg=text=>writeFileSync(join(profile,"display.cfg"),text);
  const runtime=()=>desktopRuntime(root,env,"win32");
  return {root,env,cfg,runtime};
}

test("Linux uses only Forward+ Vulkan and keeps the local world outside the installation",t=>{
  const {root,env}=fixture(t);
  const paths=desktopPaths(env,"linux");
  assert.equal(paths.profile,join(root,"xdg","rush-revenue-online"));
  assert.equal(paths.run,join(root,"state","rush-revenue-online"));
  assert.equal(desktopPaths({HOME:root},"linux").profile,join(root,".local","share","rush-revenue-online"));
  const folder=join(root,"xdg","godot","app_userdata","Rush & Revenue Online");
  mkdirSync(folder,{recursive:true});
  writeFileSync(join(folder,"display.cfg"),'[display]\nrenderer="OpenGL"');
  installRTX(root);
  const run=desktopRuntime(root,env,"linux");
  assert.equal(run.rtx,false);
  assert.equal(run.env.GODOT,"standard-godot");
  assert.equal(run.env.RRO_RENDERERS,undefined);
  assert.deepEqual(desktopClientArgs(run),["--path","apps/client-godot","--rendering-method","forward_plus","--rendering-driver","vulkan"]);
});

function installRTX(root,complete=true){
  const engine=join(root,"run","rtx-test","engine");
  mkdirSync(engine,{recursive:true});
  for(const file of ["godot.windows.editor.x86_64.exe","sl.interposer.dll","sl.common.dll","sl.dlss.dll"])
    writeFileSync(join(engine,file),"");
  if(complete)writeFileSync(join(engine,"nvngx_dlss.dll"),"");
  return engine;
}

test("Windows ignores stale renderer preferences for both Vulkan builds",t=>{
  const {root,env,cfg,runtime}=fixture(t);
  const engine=installRTX(root,false);
  for(const setting of ["OpenGL","Vulkan","RTX"]){
    cfg('[display]\r\nrenderer = "'+setting+'"\r\n');
    const run=runtime();
    assert.equal(run.rtx,false);
    assert.equal(run.env.RRO_RENDERERS,undefined);
    assert.deepEqual(desktopClientArgs(run),["--path","apps/client-godot","--rendering-method","forward_plus","--rendering-driver","vulkan"]);
  }
  assert.deepEqual(desktopClientArgs({rtx:false,env:{...env,RRO_CLIENT_PACK:"fixture.pck"}}),
    ["--main-pack","fixture.pck","--rendering-method","forward_plus","--rendering-driver","vulkan"]);
  writeFileSync(join(engine,"nvngx_dlss.dll"),"");
  for(const setting of ["OpenGL","Vulkan","RTX"]){
    cfg('[display]\nrenderer="'+setting+'"');
    const run=runtime();
    assert.equal(run.rtx,true);
    assert.equal(run.env.GODOT,join(engine,"godot.windows.editor.x86_64.exe"));
    assert.equal(run.env.RRO_RENDERERS,undefined);
    assert.deepEqual(desktopClientArgs(run),["--path","run/rtx-test/client","--rendering-method","forward_plus","--rendering-driver","vulkan"]);
  }
});

test("driver notices require a failed Vulkan startup, never a later crash or missing game files",()=>{
  function driverFailed(out,err,code=9){
    const boot=graphicsStartup();
    for(const text of out)boot.observe("stdout",text);
    for(const text of err)boot.observe("stderr",text);
    return boot.driverFailed(code);
  }
  const driver=["ERROR: Cannot initialize Vul","kan driver"];
  assert.ok(driverFailed([],driver));
  assert.ok(driverFailed(["Your video card drivers seem not to support the required Vulkan version."],[]));
  assert.ok(driverFailed([],["vkCreateInstance returned VK_ERROR_INCOMPATIBLE_DRIVER"]));
  assert.ok(driverFailed([],["Cannot find a compatible Vulkan installable client driver (ICD)."]));
  assert.ok(driverFailed([],["Your GPU (test) does not support the following features which are required to use Vul","kan-based renderers in Godot:"]));
  assert.ok(!driverFailed(["vkEnumerateInstanceVersion not available, assuming Vulkan 1.0."],[]));
  assert.ok(!driverFailed(["- Vulkan Variable Rate Shading not supported\n- Vulkan multiview not supported"],[]));
  assert.ok(!driverFailed(["Vulkan 1.4.357 - Forward+ - Using Dev","ice #0: NVIDIA"],driver));
  assert.ok(!driverFailed(["Vulkan 1.4.357 - Forward+ - Streamline - Using Device #0: NVIDIA"],driver));
  assert.ok(!driverFailed(["Client v42.1 sta","rted"],driver));
  assert.ok(!driverFailed(["Title menu ready"],driver));
  assert.ok(!driverFailed([],["Cannot open project.pck in Vulkan build"]));
  assert.ok(!driverFailed([],["SCRIPT ERROR: Invalid use of Vulkan"]));
  assert.ok(!driverFailed([],["Missing game files"]));
  assert.ok(!driverFailed([],[]));
  assert.ok(!driverFailed([],driver,0));
  assert.ok(!driverFailed([],driver,null));
});

test("both desktops log Vulkan guidance and Windows shows a standalone message",async ()=>{
  let notices=0;
  for(const platform of ["linux","win32"]){
    const logs=[];
    await showDriverError(platform,(stage,host,args)=>{
      notices++;
      assert.equal(platform,"win32");
      assert.equal(stage,"driver message");
      assert.match(host,/powershell\.exe$/i);
      assert.deepEqual(args.slice(0,-1),["-NoProfile","-NonInteractive","-Command"]);
      assert.match(args.at(-1),/MessageBox.*requires Vulkan.*Update your graphics driver/);
      assert.doesNotMatch(args.at(-1),/RRO_|process\.env/);
    },(_stage,message)=>logs.push(message));
    assert.equal(logs.length,1);
    assert.match(logs[0],/requires Vulkan.*Update your graphics driver/);
  }
  assert.equal(notices,1);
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
    process.exitCode=!process.env.RRO_RENDERERS && !process.env.RRO_STANDARD_GODOT && process.argv.includes("--desktop-host")?7:8;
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

test("Windows Play starts quietly and ignores obsolete renderer flags",
  {skip:process.platform!=="win32"},t=>{
    const {root,env}=fixture(t);
    const scripts=join(root,"tools","three");
    mkdirSync(scripts,{recursive:true});
    copyFileSync("Play.cmd",join(root,"Play.cmd"));
    writeFileSync(join(scripts,"desktop.mjs"),`
      import {writeFileSync} from "node:fs";
      console.error("startup diagnostic");
      writeFileSync("launch.json",JSON.stringify(process.argv.slice(2)));
    `);
    for(const shortcut of ["Play.cmd","Play.cmd --gl","Play.cmd --vulkan","Play.cmd --rtx"]){
      const result=spawnSync(process.env.ComSpec,["/d","/c","call "+shortcut],
        {cwd:root,env,windowsHide:true,windowsVerbatimArguments:true,encoding:"utf8",timeout:8000});
      assert.equal(result.status,0,result.stdout+result.stderr);
      assert.equal(result.stdout+result.stderr,"");
      assert.deepEqual(JSON.parse(readFileSync(join(root,"launch.json"),"utf8")),["--source"]);
    }
  });
