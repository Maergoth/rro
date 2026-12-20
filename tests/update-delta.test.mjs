import test from "node:test";
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {deflateRawSync,gzipSync} from "node:zlib";
import {mkdirSync,mkdtempSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {spawnSync} from "node:child_process";

const hash=bytes=>createHash("sha256").update(bytes).digest("hex");
function release(home,number,content,kind){
  const files=[],chunks=[];
  let length=0;
  for(const [path,data] of Object.entries(content)){
    const raw=Buffer.from(data),buf=deflateRawSync(raw);
    files.push({path,sha:hash(raw),size:raw.length,compressed:buf.length,method:8,offset:length+20000});
    chunks.push(Buffer.alloc(20000),buf);
    length+=20000+buf.length;
  }
  const zip=Buffer.concat(chunks),digest=hash(zip);
  const index=gzipSync(JSON.stringify({format:1,digest,length,files}));
  const folder=join(home,"build-"+number+"-"+digest.slice(0,16));
  const assets=[];
  for(const type of ["Client","Server"])for(const [ext,bytes] of [["zip",zip],["index.gz",index]]){
    const name="RRO-"+type+"-Windows."+ext;
    const url="https://github.com/Maergoth/rro/releases/download/test-"+number+"/"+name;
    assets.push({id:number,browser_download_url:url,name,state:"uploaded",size:bytes.length,digest:"sha256:"+hash(bytes)});
    if(type===kind)writeFileSync(join(home,"test-"+number+"-"+name),bytes);
  }
  return {folder,record:{assets,published_at:"2026-12-20",tag_name:"test-"+number}};
}

for(const kind of ["Client","Server"])test("Index patch and repair with an interrupted "+kind+" upgrade",{skip:process.platform!=="win32"},t=>{
  const work=mkdtempSync(join(tmpdir(),"rro-delta "));
  t.after(()=>rmSync(work,{recursive:true,force:true,maxRetries:4}));
  const root=join(work,"RushRevenue",kind);
  mkdirSync(root,{recursive:true});
  const client=kind==="Client";
  const exe=client?"godot.exe":"node.exe";
  const project=client?"game/project.godot":"app/index.js";
  const dir=client?"game/scripts/":"app/";
  const base={[exe]:"game",[project]:"title",[dir+"stable"]:"1",[dir+"update"]:"2","rro-release.json":"one"};
  const old={...base,[dir+"removed"]:"3"};
  const next={...base,[dir+"update"]:"4",[dir+"added"]:"5","rro-release.json":"ten"};
  if(client){
    old["rtx-game/scripts/pinned.uid"]=next["rtx-game/scripts/pinned.uid"]="x";
    old[dir+"pinned.uid"]="A";next[dir+"pinned.uid"]="B";
  }
  const before=release(root,1,old,kind),after=release(root,10,next,kind);
  writeFileSync(join(root,"source.json"),JSON.stringify({...after.record,RroPrevious:before.record}));
  function save(path,bytes){
    const file=join(before.folder,path);
    mkdirSync(join(file,".."),{recursive:true});
    writeFileSync(file,bytes);
  }
  for(const [path,data] of Object.entries(old)){
    save(path,data);
    if(client&&path.startsWith(dir)&&!("rtx-"+path in old))save("rtx-"+path,data);
  }
  if(client)save("rtx-game/shared-assets.ready","");
  save("installed.ok",Object.keys(old).join("\n"));
  save(dir+"personal.txt","mine");
  writeFileSync(join(root,"current.txt"),before.folder.split("\\").at(-1));
  const script=String.raw`
    $ErrorActionPreference="Stop"
    $env:PSModulePath=Join-Path $PSHOME 'Modules'
    # Compare the same canonical paths that the updater returns for 8.3 TEMP aliases.
    $before=[IO.Path]::GetFullPath($env:OLD_PATH)
    $after=[IO.Path]::GetFullPath($env:NEW_PATH)
    $folder=[IO.Path]::GetDirectoryName($before)
    $release=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText("$folder\source.json"))
    . .\tools\three\share-update.ps1 -PinnedRelease $release
    function Fixture($url) { return "$root\"+($url.Split('/')[-2..-1] -join '-') }
    function Invoke-WebRequest([switch]$UseBasicParsing,$Uri,$OutFile,$TimeoutSec) {
      if (!$Uri.EndsWith('.index.gz')) { throw 'Unexpected full ZIP' }
      [IO.File]::Copy((Fixture $Uri),$OutFile,$true)
      if ($script:bad) { [IO.File]::AppendAllText($OutFile,'!') }
    }
    $script:reads=0
    function Read-PackageRange([ref]$url,[long]$first,[long]$last,[long]$length,$stream) {
      $script:reads++
      $bytes=[IO.File]::ReadAllBytes((Fixture $url.Value))
      $stream.Write($bytes,$first,$last-$first+1)
    }
    function Check([string]$file,[string]$expected) {
      if ([IO.File]::ReadAllText($file) -cne $expected) { throw "Wrong file contents: $file" }
    }
    $dir=$env:CONTENT
    $client=$kind -eq 'Client'
    $count=if($client){4}else{3}
    $script:bad=$true
    if ((Install-Latest) -ne $before) { throw 'Accepted damaged index' }
    $script:bad=$false

    if ($client) {
      $script:queries=0
      function Get-CimInstance($class) {
        $script:queries++
        return [PSCustomObject]@{Name='NVIDIA'}
      }
      $cfg="$root\display.cfg"
      if ((Get-ClientRenderer $cfg $true) -ne 'RTX' -or $script:queries -ne 1) { throw 'Hardware detection missing' }
      [IO.File]::WriteAllText($cfg,'renderer="Vulkan"')
      if ((Get-ClientRenderer $cfg $true) -ne 'Vulkan' -or $script:queries -ne 1) { throw 'Redundant hardware query' }
    }

    # New names must never overwrite files outside the prior package.
    [IO.File]::WriteAllText("$before\$dir\added",'mine')
    if ((Install-Latest) -ne $before -or $script:pendingPatch) { throw 'Overwrote an unrelated file' }
    Check "$before\$dir\added" 'mine'
    [IO.File]::Delete("$before\$dir\added")

    # A locked destination must cancel the switch without losing prior files.
    $lock=[IO.File]::Open("$before\$dir\update",'Open','Read','None')
    try {
      if ((Install-Latest) -ne $before -or $script:pendingPatch) { throw 'Failed to roll back locked file' }
    } finally { $lock.Dispose() }
    Check "$before\$dir\removed" '3'
    Check "$before\$dir\update" '2'
    $script:reads=0
    $impl=(Get-Command Test-PackageHash).ScriptBlock
    function Test-PackageHash($path,$hash,$entry) {
      if (!$fullScan -and $entry.path -like '*/stable') { throw 'Rehashed an untouched file' }
      return (& $impl $path $hash $entry)
    }
    if ((Install-Latest) -ne $after -or $script:reads -ne $count) { throw 'Unexpected upgrade or file download' }
    if (!(Test-Path -LiteralPath "$after\$dir\added") -or (Test-Path -LiteralPath "$after\$dir\removed")) { throw 'Missing changes' }
    Check "$after\$dir\update" '4'
    Check "$after\$dir\personal.txt" 'mine'
    if ($client) {
      Check "$after\rtx-$dir\update" '4'
      Check "$after\rtx-$dir\added" '5'
      Check "$after\rtx-$dir\pinned.uid" 'x'
      if ([IO.File]::Exists("$after\rtx-$dir\removed")) { throw 'Orphaned NVIDIA file' }
    }
    # The patch landed, but the process exited before startup confirmation.
    $script:pendingPatch=$null
    Restore-InterruptedPatch
    if ((Get-CachedInstall) -ne $before -or (Test-Path -LiteralPath $after)) { throw 'Failed to restore pointer or folder' }
    Check "$before\$dir\update" '2'
    Check "$before\$dir\removed" '3'
    if ([IO.File]::Exists("$before\$dir\added")) { throw 'New file survived rollback' }
    if ($client) { Check "$before\rtx-$dir\update" '2' }

    $installed=Install-Latest
    if ($installed -ne $after) { throw 'Upgrade failed after recovery' }
    Confirm-Install $installed
    if (@(Get-ChildItem -LiteralPath $root -Directory -Filter '.install-*').Count) { throw 'Patch backup retained' }
    if (@(Get-ChildItem -LiteralPath $root -Directory -Filter 'build-*').Count -ne 1) { throw 'Stale build' }
    $script:reads=0
    [IO.File]::WriteAllText("$after\$dir\stable",'X')
    if ($client) { [IO.File]::WriteAllText("$after\rtx-$dir\added",'Y') }
    if ((Install-Latest) -ne $after -or $script:reads) { throw 'Unexpected rescan' }
    Check "$after\$dir\stable" 'X'
    [IO.File]::Delete("$after\$env:TEST_EXE")
    $fullScan=$true
    $script:bad=$true
    $failed=$false
    try { Install-Latest } catch { $failed=$true }
    if (!$failed) { throw 'Repair reported success with a bad index' }
    $script:bad=$false
    if ((Install-Latest) -ne $after -or $script:reads -ne 2) { throw "Incorrect repair reads $script:reads" }
    Confirm-Install $after
    Check "$after\$env:TEST_EXE" 'game'
    Check "$after\$dir\stable" '1'
    Check "$after\$dir\personal.txt" 'mine'
    if ($client) { Check "$after\rtx-$dir\added" '5' }
    if ((Install-Latest) -ne $after -or $script:reads -ne 2 -or $script:pendingPatch) { throw 'Redundant repair' }
  `;
  const proc=spawnSync("powershell.exe",["-NoProfile","-NonInteractive","-Command",script],{
    windowsHide:true,timeout:120000,encoding:"utf8",env:{...process.env,LOCALAPPDATA:work,RRO_KIND:kind,
      RRO_INITIAL_TAG:"playtest-0-1",RRO_CLIENT_ROOT:"",OLD_PATH:before.folder,NEW_PATH:after.folder,
      RRO_FULL_SCAN:"",RRO_UPDATE_LIBRARY:"1",TEST_EXE:exe,CONTENT:dir.slice(0,-1)}
  });
  assert.ifError(proc.error);
  assert.equal(proc.status,0,proc.stdout+proc.stderr);
});
