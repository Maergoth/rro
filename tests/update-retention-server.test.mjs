import test from "node:test";
import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { once } from "node:events";
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { setTimeout as wait } from "node:timers/promises";
import { pathToFileURL } from "node:url";
import { worldBuild } from "../dist/server/config.js";

test("the health check reports only a valid world build from the package stamp",t=>{
  const scratch=mkdtempSync(join(tmpdir(),"rro-build-"));
  t.after(()=>rmSync(scratch,{recursive:true,force:true}));
  const stamp=pathToFileURL(join(scratch,"rro-release.json"));
  assert.equal(worldBuild(stamp),null);
  writeFileSync(stamp,'{"version":');
  assert.equal(worldBuild(stamp),null);
  for(const version of [null,["0.3.0+build.1.1"],"46.1","0.3.0+build.1.1 trailing"]){
    writeFileSync(stamp,JSON.stringify({version}));
    assert.equal(worldBuild(stamp),null);
  }
  writeFileSync(stamp,JSON.stringify({tag:"internal",version:"0.3.0-alpha.3+build.46.1"}));
  assert.equal(worldBuild(stamp),"46.1");
});

// Exercise the production updater and server. Only GitHub's response and file
// transfer are local substitutes. No release directory or live world is used.
const launch = String.raw`
  $ErrorActionPreference = 'Stop'
  $VerbosePreference = 'Continue'
  # CI can inherit PowerShell 7 module paths in a Windows PowerShell 5.1 host.
  $env:PSModulePath = Join-Path $PSHOME 'Modules'
  Import-Module Microsoft.PowerShell.Utility
  function Invoke-WebRequest([switch]$UseBasicParsing,$Uri,$OutFile,$TimeoutSec) {
    [IO.File]::Copy($env:FIXTURE_ZIP,$OutFile)
  }
  $release = @{
    published_at='2026-12-20'
    assets=@('Client','Server') | ForEach-Object {
      @{name="RRO-$_-Windows.zip";state='uploaded';id=$env:FIXTURE_ID;digest="sha256:$env:FIXTURE_DIGEST";
        browser_download_url='https://github.com/Maergoth/rro/releases/download/fixture/server.zip'}
    }
  }
  if ($env:RRO_KIND -eq 'Client') {
    . $env:FIXTURE_UPDATER -PinnedRelease $release
    # Keep both the launcher and game on loopback. Use the packaged engine
    # with a scripted SceneTree so no window or desktop input is needed.
    function Read-PublicWorld { return $env:FIXTURE_ORIGIN }
    function Test-RTXRuntime { return $false }
    $makeInfo = (Get-Command New-ClientStartInfo).ScriptBlock
    function New-ClientStartInfo($exe,$game,$method,$driver,$log) {
      $info = & $makeInfo $exe $game $method $driver $log
      $info.Arguments = '--headless --audio-driver Dummy --path "' + $game + '" --log-file "' + $log + '" --script "' + $env:FIXTURE_SCRIPT + '"'
      return $info
    }
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    $build = Install-Latest
    exit (Start-Client $build)
  }
  & $env:FIXTURE_UPDATER -PinnedRelease $release
  exit $LASTEXITCODE
`;

// The server inherits the launcher's pipes. Killing just PowerShell leaves a
// live server holding them open, so even the 'close' event can wait forever.
async function waitForLauncher(proc,closed,graceMs=15000){
  const timer=new AbortController();
  const exit=await Promise.race([closed,wait(graceMs,null,{signal:timer.signal})])
    .finally(()=>timer.abort());
  if(exit)return exit[0];
  if(proc.pid && proc.exitCode===null && proc.signalCode===null){
    const stop=spawnSync("taskkill.exe",["/PID",String(proc.pid),"/T","/F"],{windowsHide:true,timeout:5000});
    if(stop.status!==0)proc.kill();
  }
  proc.stdout.destroy();
  proc.stderr.destroy();
  throw new Error("Timed out waiting for the test launcher and its server to exit");
}

// Set RRO_TEST_WINDOWS_PACKAGES to the directory from share-windows.py to
// run the same rehearsal against both complete packages, including the player UI.
const packages=process.env.RRO_TEST_WINDOWS_PACKAGES;
const updater=packages?resolve(packages,"RRO-Launcher.ps1"):resolve("tools/three/share-update.ps1");
function checkPlayer(scratch,origin,step){
  const client=join(scratch,"RushRevenue","Client");
  const {digest}=JSON.parse(readFileSync(join(packages,"client-metadata.json"),"utf8"));
  const archive=join(packages,"RRO-Client-Windows.zip");
  const interrupted=join(scratch,"interrupted.zip");
  if(step==="fallback")writeFileSync(interrupted,"partial download");
  const run=spawnSync("powershell.exe",["-NoProfile","-NonInteractive","-Command",launch],{
    windowsHide:true,encoding:"utf8",timeout:150000,env:{...process.env,LOCALAPPDATA:scratch,APPDATA:scratch,
      RRO_KIND:"Client",RRO_CLIENT_ROOT:client,RRO_GUI_LAUNCHER:"1",RRO_RUN_LOCAL:"0",RRO_UPDATE_LIBRARY:"1",
      RRO_INITIAL_TAG:"playtest-00-1",RRO_INITIAL_DIGEST:"",RRO_INSTALL_STEP:step,RRO_INSTALL_EXPORT:scratch,
      FIXTURE_UPDATER:updater,FIXTURE_SCRIPT:resolve("tools/three/check-installed-account.gd"),FIXTURE_ORIGIN:origin,
      FIXTURE_ID:step==="create"?"1":"2",FIXTURE_DIGEST:digest,FIXTURE_ZIP:step==="fallback"?interrupted:archive}});
  const expected="build-"+(step==="updated"?2:1)+"-"+digest.slice(0,16);
  const path=join(client,expected,"client-launch.log");
  const log=existsSync(path)?readFileSync(path,"utf8"):"";
  assert.equal(run.status,0,[run.error,run.stdout,run.stderr,log.slice(-1800)].join("\n"));
  assert.match(log,new RegExp("Installed client verified "+step));
  assert.doesNotMatch(log,/SCRIPT ERROR|ERROR:(?! Failed to read the root certificate store\.)/);
  if(step==="fallback")assert.match(run.stdout,/failed its SHA-256 check/);
  assert.equal(readFileSync(join(client,"current.txt"),"utf8").trim(),expected);
  assert.deepEqual(readdirSync(client).filter(name=>name.startsWith("build-")||name.startsWith(".install-")),[expected]);
  const exports=readdirSync(scratch).filter(name=>name.startsWith("RRO-account-"));
  assert.equal(exports.length,1);
  const raw=readFileSync(join(scratch,exports[0]),"utf8");
  const data=JSON.parse(raw);
  assert.equal(data.account.email,"pilot@example.invalid");
  assert.deepEqual(data.records.characters.map(row=>row.name),["River"]);
  assert.deepEqual(data.records.starterSkills.map(row=>row.skillId),["server-timing-1"]);
  assert.doesNotMatch(raw,/Fixture\$Only42|password_hash|sessionToken/);
}

test("Windows server carries a real world and log history across a failed startup and a verified update",
  {skip: process.platform !== "win32"},async t=>{
    const scratch=mkdtempSync(join(packages?resolve(packages):tmpdir(),"rro server update "));
    t.after(()=>rmSync(scratch,{recursive:true,force:true,maxRetries:5}));
    const source=join(scratch,"package"), zip=packages?resolve(packages,"RRO-Server-Windows.zip"):join(scratch,"server.zip");
    const root=join(scratch,"RushRevenue","Server");
    const config=join(root,"world","config.json");
    const reservation=createServer().listen(0,"127.0.0.1");
    await once(reservation,"listening");
    const {port}=reservation.address();
    reservation.close();
    const origin="http://127.0.0.1:"+port;
    const settings={host:"127.0.0.1",port,database:"../world/rro-v1.sqlite",estimateNpcRivals:false};
    if(packages){
      mkdirSync(join(root,"world"),{recursive:true});
      writeFileSync(config,JSON.stringify(settings));
    }else{
      mkdirSync(source);
      cpSync(process.execPath,join(source,"node.exe"));
      cpSync("dist/server",join(source,"app"),{recursive:true,filter:path=>!path.endsWith(".map")&&!path.endsWith(".ts")});
      cpSync("node_modules/ws",join(source,"node_modules/ws"),{recursive:true});
      cpSync("packages/game-data",join(source,"packages/game-data"),{recursive:true});
      writeFileSync(join(source,"config.json"),JSON.stringify(settings));
      writeFileSync(join(source,"package.json"),'{"type":"module"}');
      writeFileSync(join(source,"rro-release.json"),JSON.stringify({tag:"playtest-123-2",version:"0.3.0-alpha.3+build.123.2"}));
      const archive=spawnSync("tar.exe",["-a","-cf",zip,"-C",source,"."],{windowsHide:true,timeout:90000});
      assert.equal(archive.status,0,String(archive.stderr));
    }
    const digest=createHash("sha256").update(readFileSync(zip)).digest("hex");
    const build=id=>"build-"+id+"-"+digest.slice(0,16);
    const current=()=>readFileSync(join(root,"current.txt"),"utf8").trim();
    const file=(id,name)=>join(root,build(id),name);
    const call=(route,body,headers={})=>fetch(origin+route,{method:"POST",body:JSON.stringify(body),
      headers:{"content-type":"application/json",connection:"close",...headers},signal:AbortSignal.timeout(5000)});
    async function run(id,login=false,fail=false){
      const proc=spawn("powershell.exe",["-NoProfile","-NonInteractive","-Command",launch],{
        windowsHide:true,stdio:["ignore","pipe","pipe"],env:{...process.env,LOCALAPPDATA:scratch,APPDATA:scratch,
          RRO_KIND:"Server",RRO_GUI_LAUNCHER:"1",RRO_RUN_LOCAL:"1",RRO_UPDATE_LIBRARY:"0",
          RRO_INITIAL_TAG:"playtest-00-1",RRO_INITIAL_DIGEST:"",FIXTURE_UPDATER:updater,FIXTURE_ID:String(id),FIXTURE_DIGEST:digest,FIXTURE_ZIP:zip}});
      let output="";
      for(const stream of [proc.stdout,proc.stderr])stream.on("data",data=>{output+=data;});
      const closed=once(proc,"close");
      const tokenPath=file(id,"run/rro-control.token");
      const pidPath=file(id,"run/rro-server.pid");
      const deadline=Date.now()+90000;
      try {
        while(proc.exitCode===null && Date.now()<deadline &&
          !(existsSync(tokenPath) && readFileSync(tokenPath,"utf8").trim().length>=32))await wait(100);
        if(fail){
          assert.notEqual(proc.exitCode,null,output);
          return;
        }
        assert.ok(existsSync(tokenPath),output);
        const health=await (await fetch(origin+"/health",{headers:{connection:"close"},signal:AbortSignal.timeout(5000)})).json();
        assert.equal(health.protocol,"rro.v1",output);
        const stamp=JSON.parse(readFileSync(file(id,"rro-release.json"),"utf8"));
        assert.equal(health.build,stamp.version.split("+build.")[1],output);
        const password="fixture-world";
        const response=login?await call("/v1/auth/login",{login:"fixture",password}):
          await call("/v1/auth/signup",{username:"fixture",email:"fixture@example.invalid",password});
        assert.ok(response.ok,output);
        const {account}=await response.json();
        assert.ok(account.characterId);
        assert.equal(current(),build(id));
        // The PID can appear up to one launcher poll before Confirm-Install.
        if(id!==1){
          while(existsSync(file(1,"")) && Date.now()<deadline)await wait(100);
          assert.equal(existsSync(file(1,"")),false,"Previous build retained after boot\n"+output);
        }
        else await wait(300);
        if(packages)checkPlayer(scratch,origin,id===2?"updated":login?"fallback":"create");
        return account.characterId;
      } catch(error) {
        t.diagnostic(error.message);
        throw error;
      } finally {
        let code;
        try {
          if(existsSync(tokenPath)){
            const token=readFileSync(tokenPath,"utf8").trim();
            const response=await call("/v1/local-admin/shutdown",{},{"x-rro-control-token":token});
            assert.equal(response.status,202,output);
            await response.text();
          }
        } finally {
          // Even a rejected shutdown or a failed boot must release the fixture.
          code=await waitForLauncher(proc,closed).catch(error=>{
            t.diagnostic(`Build ${id} (login=${login}, invalid config=${fail}): ${output}`);
            throw error;
          });
        }
        if(fail){
          assert.notEqual(code,0,output);
          assert.match(output,/tickRate/);
        }else assert.equal(code,0,output);
        assert.equal(existsSync(pidPath)||existsSync(tokenPath),false,output);
      }
    }
    const character=await run(1);
    assert.ok(existsSync(join(root,"world","rro-v1.sqlite")));
    const log=readFileSync(file(1,"logs/server.log"),"utf8");
    assert.match(log,/local server control/);
    // Reproduce the marker shipped before inventories were introduced.
    writeFileSync(file(1,"installed.ok"),"");
    const diagnostics=["server-hitches.jsonl","server-capacity.jsonl"].flatMap(name=>[name,name+".1"]);
    for(const name of diagnostics)writeFileSync(file(1,"logs/"+name),name);
    writeFileSync(config,JSON.stringify({...settings,tickRate:0}));
    await run(2,false,true);
    assert.equal(current(),build(1));
    assert.equal(readFileSync(file(1,"logs/server.log"),"utf8"),log);
    assert.ok(!existsSync(join(root,"log-history")));
    writeFileSync(config,JSON.stringify(settings));
    assert.equal(await run(1,true),character,"can still log in after the failed update");
    const restoredLog=readFileSync(file(1,"logs/server.log"),"utf8");
    assert.ok(restoredLog.includes(log));
    assert.equal(await run(2,true),character);
    assert.equal(current(),build(2));
    assert.deepEqual(readdirSync(root).filter(name=>name.startsWith("build-")),[build(2)]);
    const history=join(root,"log-history",build(1));
    assert.equal(readFileSync(join(history,"server.log"),"utf8"),restoredLog);
    for(const name of diagnostics)assert.equal(readFileSync(join(history,name),"utf8"),name);
    assert.ok(readFileSync(file(2,"installed.ok"),"utf8").includes("app\\index.js"));
    assert.ok(existsSync(file(2,"logs/server.log")));
  });
