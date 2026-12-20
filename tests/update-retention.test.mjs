import test from "node:test";
import assert from "node:assert/strict";
import {mkdtempSync,mkdirSync,writeFileSync,rmSync,existsSync} from "node:fs";
import {spawnSync} from "node:child_process";
import {tmpdir} from "node:os";
import {join} from "node:path";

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
  const current=fixture(3),old=fixture(1),running=fixture(2),mine=fixture(4,false),save=fixture(5);
  writeFileSync(join(save,"own.sqlite"),"keep");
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
    Write-Host "Resolved $kind fixture $root with active build $cached"
    $busy=[IO.File]::Open($env:BUSY,'Open','Read','None')
    try {
      Confirm-Install (Get-CachedInstall)
      if (!(Test-Path -LiteralPath $env:BUSY)) {throw "Removed a running game"}
    } finally {$busy.Dispose()}
    Confirm-Install (Get-CachedInstall)
  `;
  const result=spawnSync("powershell.exe",["-NoProfile","-NonInteractive","-Command",script],{encoding:"utf8",windowsHide:true,
    env:{...process.env,RRO_TEST_BASE:scratch,RRO_TEST_EXPECTED:root,RRO_CLIENT_ROOT:root,RRO_KIND:kind,RRO_UPDATE_LIBRARY:"1",BUSY:file}});
  assert.equal(result.status,0,result.stdout+result.stderr);
  assert.deepEqual([current,old,running,mine,save].map(p=>existsSync(p)),[true,false,false,true,true],result.stdout+result.stderr);
});
