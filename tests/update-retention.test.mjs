import test from "node:test";
import assert from "node:assert/strict";
import {mkdtempSync,mkdirSync,writeFileSync,rmSync,existsSync,readFileSync,readdirSync,symlinkSync,lstatSync} from "node:fs";
import {spawnSync} from "node:child_process";
import {tmpdir} from "node:os";
import {basename,join} from "node:path";

for(const kind of ["Client","Server"])test("Windows updater retires only inactive verified "+kind+" packages after startup",{skip:process.platform!=="win32"},t=>{
  const scratch=mkdtempSync(join(tmpdir(),"rro-release-"));
  t.after(()=>rmSync(scratch,{recursive:true,force:true}));
  const root=join(scratch,"RushRevenue",kind);
  function fixture(id,verified=true) {
    const folder=join(root,"build-"+id+"-0011223344556677");
    const [exe,data]=kind==="Client"?["godot.exe","game/project.godot"]:["node.exe","app/index.js"];
    mkdirSync(join(folder,data,".."),{recursive:true});
    for(const file of [exe,data,...(verified?["installed.ok"]:[])])writeFileSync(join(folder,file),"");
    return folder;
  }
  const current=fixture(3),old=fixture(1),running=fixture(2),mine=fixture(4,false),save=fixture(5),linked=fixture(6);
  const currentVersion=JSON.parse(readFileSync(new URL("../package.json",import.meta.url),"utf8")).version;
  for(const [id,folder,version] of [[1,old,"0.2.0-alpha.2"],[3,current,currentVersion]]){
    writeFileSync(join(folder,"rro-release.json"),JSON.stringify({tag:"playtest-"+id+"-1",version:version+"+build."+id+".1"}));
  }
  const data=kind==="Client"?"game":"app";
  const protect=(folder,name)=>{
    const file=join(folder,name);
    mkdirSync(join(file,".."),{recursive:true});
    writeFileSync(file,"keep");
    return file;
  };
  const preserved=[
    protect(fixture(22),"rro-release.json"),
    protect(save,"own.sqlite"),protect(fixture(7),"notes.txt"),protect(fixture(8),data+"/display.cfg"),
    protect(fixture(9),data+"/settings.json"),protect(fixture(10),data+"/player.sav"),
    protect(fixture(11),data+"/private.txt"),protect(fixture(12),data+"/world/player.sqlite-wal"),
    protect(root,"world/rro-v1.sqlite"),protect(root,"world/config.json"),protect(scratch,"outside/mine.txt"),
  ];
  symlinkSync(join(scratch,"outside"),join(linked,data,"linked"),"junction");
  symlinkSync(old,join(root,"build-13-0011223344556677"),"junction");
  // A file in an older installation is private if the new package has
  // a directory at the same path, despite their identical names.
  preserved.push(protect(fixture(20),data+"/my-project"));
  mkdirSync(join(current,data,"my-project"));
  const guarded=fixture(21),note=join(guarded,data,"retry-note.txt");
  const inventory=fixture(14);
  writeFileSync(join(inventory,data,"removed-in-next-release.data"),"");
  const entries=[data,data+"\\"+(kind==="Client"?"project.godot":"index.js"),data+"\\removed-in-next-release.data"];
  if(kind==="Client"){
    for(const project of ["game","rtx-game"]) {
      mkdirSync(join(inventory,project,"assets"),{recursive:true});
      writeFileSync(join(inventory,project,"assets","photo.png"),"");
    }
    entries.push("game\\assets","game\\assets\\photo.png");
    writeFileSync(join(inventory,"rtx-game","shared-assets.ready"),"");
    writeFileSync(join(inventory,"client-launch.log"),"");
  } else {
    preserved.push(protect(fixture(15),"logs/unknown.txt"),protect(fixture(16),"logs/server.log/notes.txt"),
      protect(fixture(17),"run/settings.ini"),protect(fixture(18),"logs/other/server.log"));
    symlinkSync(join(scratch,"outside"),join(fixture(19),"logs"),"junction");
    for(const folder of [old,running,current])protect(folder,"logs/server.log");
    // An earlier visit to this version already has its own log archive.
    preserved.push(protect(root,"log-history/"+basename(old)+"/server.log"));
    writeFileSync(join(old,"logs/server.log"),"old session");
  }
  writeFileSync(join(inventory,"installed.ok"),entries.join("\r\n"));
  writeFileSync(join(root,"current.txt"),"build-3-0011223344556677");
  const file=join(running,kind==="Client"?"godot.exe":"node.exe");
  const script=String.raw`
    # A Windows temp folder can use an alternate spelling (e.g. RUNNER~1).
    # Exercise normalization even on a machine with 8.3 names disabled.
    $env:LOCALAPPDATA=Join-Path $env:RRO_TEST_BASE '.'
    . .\tools\three\share-update.ps1
    if ([IO.Path]::GetFullPath($root) -ne [IO.Path]::GetFullPath($env:RRO_TEST_EXPECTED)) {throw "Test root not isolated"}
    $cached=Get-CachedInstall
    if (!$cached -or (Split-Path $cached -Leaf) -ne 'build-3-0011223344556677') {throw "Missing current build"}
    $old=Get-Item -LiteralPath $env:OLD
    if (Test-RetiredBuild $old $cached @($env:OLD_EXE)) { throw "Retired a running process" }
    # Get-Process and the filesystem can use different spellings for the
    # same parent. Keep this check effective on volumes without short names.
    $aliasPath=[IO.Path]::Combine($old.Parent.FullName,'.',$old.Name,[IO.Path]::GetFileName($env:OLD_EXE))
    if (Test-RetiredBuild $old $cached @($aliasPath)) { throw "Lost running executable through alternate path" }
    Confirm-Install $old.FullName
    if (!(Test-Path -LiteralPath $env:OLD)) { throw "Mismatched pointer retired the wrong build" }
    Write-Host "Resolved $kind fixture $root with active build $cached"
    $editing=[IO.File]::Open($env:EDITING,'Open','Read','None')
    $busy=[IO.File]::Open($env:BUSY,'Open','Read','None')
    try {
      Confirm-Install (Get-CachedInstall)
      if (!(Test-Path -LiteralPath $env:BUSY)) {throw "Removed a running game"}
    } finally {$busy.Dispose()}
    # Hold a real exclusive handle through the first attempt only. Releasing
    # it during backoff must retire the old build on this same launch.
    $transient=[IO.File]::Open($env:BUSY,'Open','Read','None')
    function Start-Sleep($Milliseconds) {
      $transient.Dispose()
      $editing.Dispose()
      # An edit during a retry must invalidate the earlier inventory scan.
      [IO.File]::WriteAllText($env:RETRY_NOTE,"keep")
    }
    try { Confirm-Install (Get-CachedInstall) } finally { $transient.Dispose(); $editing.Dispose() }
  `;
  const result=spawnSync("powershell.exe",["-NoProfile","-NonInteractive","-Command",script],{encoding:"utf8",windowsHide:true,
    env:{...process.env,RRO_TEST_BASE:scratch,RRO_TEST_EXPECTED:root,RRO_CLIENT_ROOT:root,RRO_KIND:kind,RRO_UPDATE_LIBRARY:"1",
      OLD:old,OLD_EXE:join(old,basename(file)),BUSY:file,EDITING:join(guarded,basename(file)),RETRY_NOTE:note}});
  assert.equal(result.status,0,result.stdout+result.stderr);
  assert.equal(readFileSync(note,"utf8"),"keep");
  assert.deepEqual([current,old,running,mine,save,linked,inventory].map(p=>existsSync(p)),
    [true,false,false,true,true,true,false],result.stdout+result.stderr);
  assert.ok(lstatSync(join(root,"build-13-0011223344556677")).isSymbolicLink());
  for(const file of preserved)assert.equal(readFileSync(file,"utf8"),"keep",file);
  if(kind==="Server"){
    const history=join(root,"log-history");
    const archived=readdirSync(history).filter(p=>p.startsWith(basename(old)+"-"));
    assert.equal(archived.length,1);
    assert.equal(readFileSync(join(history,archived[0],"server.log"),"utf8"),"old session");
    assert.equal(readFileSync(join(current,"logs/server.log"),"utf8"),"keep");
  }
});

test("Windows server leaves old files untouched when an archive is linked or a download fails",
  {skip:process.platform!=="win32"},t=>{
    const base=mkdtempSync(join(tmpdir(),"rro-update-retry-"));
    t.after(()=>rmSync(base,{recursive:true,force:true,maxRetries:5}));
    const root=join(base,"RushRevenue","Server"), outside=join(base,"outside");
    const old="build-1-0011223344556677", active="build-2-0011223344556677";
    for(const name of [old,active]){
      mkdirSync(join(root,name,"app"),{recursive:true});
      for(const path of ["node.exe","installed.ok","app/index.js"])writeFileSync(join(root,name,path),"");
    }
    const log=join(root,old,"logs/server.log");
    mkdirSync(join(root,old,"logs"));
    writeFileSync(log,"old diagnostics");
    writeFileSync(join(root,"current.txt"),active);
    mkdirSync(outside);
    symlinkSync(outside,join(root,"log-history"),"junction");
    const script=String.raw`
      $env:PSModulePath=Join-Path $PSHOME 'Modules'
      Import-Module Microsoft.PowerShell.Utility
      . .\tools\three\share-update.ps1
      function Get-LatestAsset { @{id=9;digest=('sha256:'+('0'*64))} }
      function Invoke-WebRequest([switch]$UseBasicParsing,$Uri,$OutFile,$TimeoutSec) {
        [IO.File]::WriteAllText($OutFile,'incomplete download')
      }
      $build=Install-Latest
      if ($build -ne (Get-CachedInstall)) {throw 'Lost the cached build'}
      Confirm-Install $build
    `;
    const result=spawnSync("powershell.exe",["-NoProfile","-NonInteractive","-Command",script],{
      windowsHide:true,encoding:"utf8",env:{...process.env,LOCALAPPDATA:base,RRO_KIND:"Server",RRO_UPDATE_LIBRARY:"1"}});
    assert.equal(result.status,0,result.stdout+result.stderr);
    assert.match(result.stdout,/failed its SHA-256 check/);
    assert.match(result.stdout,/Skipping build-1/);
    assert.equal(readFileSync(log,"utf8"),"old diagnostics");
    assert.equal(readFileSync(join(root,"current.txt"),"utf8"),active);
    assert.deepEqual(readdirSync(root).filter(p=>p.startsWith(".install-")),[]);
    assert.deepEqual(readdirSync(outside),[]);
  });
