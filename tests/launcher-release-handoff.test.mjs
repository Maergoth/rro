import test from "node:test";
import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {createHash} from "node:crypto";
import {existsSync,mkdirSync,mkdtempSync,readFileSync,rmSync,writeFileSync} from "node:fs";
import {join,resolve} from "node:path";
import {tmpdir} from "node:os";

const sha = bytes => createHash("sha256").update(bytes).digest("hex");
const read = file => readFileSync(file,"utf8");
const tools = resolve("tools/three");

// Run the real shell methods with a console entry point (never open a form).
// Embed test-only startup sources and substitute the network and profile path.
const probe = String.raw`
using System;
using System.IO;
using System.Text;
using System.Windows.Forms;
using System.Web.Script.Serialization;
using RushRevenueLauncher;
[assembly: System.Reflection.AssemblyInformationalVersion("1.0.0+build.1.1")]
class Probe {
    static int requests;
    public static TimeSpan advance;
    public static byte[] Fetch() {
        requests++;
        if (requests == 3) throw new IOException("Offline test");
        string json = File.ReadAllText("releases.json").Replace("SHELL_DIGEST", Program.Hash(File.ReadAllBytes(Application.ExecutablePath)));
        if (requests == 4) json = json.Replace("large-tag", new String('a', 14000));
        return Encoding.UTF8.GetBytes(json);
    }
    static void Main() {
#if SERVER
        if (!ServerForm.RemoteSelfTest()) throw new Exception("Missing dashboard resources.");
#endif
        var root = Environment.GetEnvironmentVariable("TEST_ROOT");
        // Windows runners can pass an 8.3 TEMP path while the working
        // directory uses the expanded spelling. Compare canonical paths.
        string testDir = Path.GetFullPath(Directory.GetCurrentDirectory()) + Path.DirectorySeparatorChar;
        if (!Path.GetFullPath(Program.AppDirectory).StartsWith(testDir,StringComparison.OrdinalIgnoreCase))
            throw new Exception("Test profile must be isolated.");
        if (ShellUpdate.FindNewShell() != null || requests != 1) throw new Exception("Expected one current shell lookup.");
        var first = Program.StartupProcess(root);
        var replay = Program.StartupProcess(root);
        if (first.EnvironmentVariables.ContainsKey("RRO_FULL_SCAN")) throw new Exception("Inherited scan mode.");
        if (first.EnvironmentVariables.ContainsKey("RRO_WAIT_FOR_PLAY")) throw new Exception("Inherited countdown mode.");
        ShellUpdate.FindNewShell();
        try { ShellUpdate.FindNewShell(); } catch (IOException) { }
        var failure = Program.StartupProcess(root);
        ShellUpdate.FindNewShell();
        var oversized = Program.StartupProcess(root);
        ShellUpdate.FindNewShell();
        advance = TimeSpan.FromSeconds(61);
        var expired = Program.StartupProcess(root);
        Console.WriteLine(new JavaScriptSerializer().Serialize(new {
            bootstrap = first.EnvironmentVariables["RRO_BOOTSTRAP_FILE"], fallback = first.EnvironmentVariables["RRO_FALLBACK_FILE"],
            first = first.Arguments, replay = replay.Arguments, failure = failure.Arguments, oversized = oversized.Arguments, expired = expired.Arguments
        }));
    }
}
`;
const network = String.raw`
function Invoke-RestMethod($Uri,$TimeoutSec,$Headers) {
    Add-Content -LiteralPath $env:TEST_REQUESTS -Value $Uri
    if ($env:TEST_OFFLINE) { throw 'Offline test' }
    return ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($env:TEST_RELEASES))
}
function Invoke-WebRequest([switch]$UseBasicParsing,$Uri,$OutFile,$TimeoutSec) {
    throw 'Unexpected download'
}
`;
const legacy = String.raw`
param($release)
$prior=$release.RroPrevious
if ($release) {
    $env:RRO_UPDATE_LIBRARY='1'
    . ([scriptblock]::Create([IO.File]::ReadAllText($env:TEST_UPDATER))) -PinnedRelease $release
    if (!(Get-LatestAsset).RroIndex) { throw 'The updater could not resolve the newest package and index.' }
    if ($prior) { $index=(Get-LatestAsset $prior).RroIndex }
}
[pscustomobject]@{
    source='cache'; selected=$release.tag_name; prior=$prior.tag_name; index=$index.id; digest=$index.digest; size=$index.size
    progress=[string]$ProgressPreference
} | ConvertTo-Json -Compress
`;
const embedded = String.raw`
param($release)
[pscustomobject]@{source='embedded';scan=$env:RRO_FULL_SCAN;wait=$env:RRO_WAIT_FOR_PLAY;selected=$release.tag_name} | ConvertTo-Json -Compress
`;

function fixture(kind){
  return Array.from({length:100},(_,i)=>{
    const tag_name=i===96?"prior":i===3?"large-tag":"'tag-"+i;
    const release={id:i+1,published_at:new Date(Date.UTC(2026,11,20-i)).toISOString(),draft:i===0,
      tag_name,body:"release notes ".repeat(300),assets:[]};
    function add(name,digest=sha(i+name)){
      const id=4200000000+i*10+release.assets.length;
      release.assets.push({name,id,state:"uploaded",digest:"sha256:"+digest,size:id*2,
        browser_download_url:"https://github.com/Maergoth/rro/releases/download/build-"+i+"/"+name});
    }
    add("RRO-Client-Windows.zip");
    if(i!==1)add("RRO-Server-Windows.zip",i===2?"bad":undefined);
    add("RRO-"+kind+"-Windows.index.gz");
    if(i===3)add("RRO-"+kind+".exe","SHELL_DIGEST");
    if(i===49)add("RRO-Launcher.ps1",sha(legacy));
    return release;
  });
}

for(const kind of ["Client","Server"])test("Windows "+kind+" shell reuses one release check, then refreshes and honors offline scan requests",
  {skip:process.platform!=="win32"},t=>{
    const dir=mkdtempSync(join(tmpdir(),"rro handoff "));
    t.after(()=>rmSync(dir,{recursive:true,force:true,maxRetries:5}));
    const root=kind==="Client"?join(dir,"custom play folder"):join(dir,"RushRevenue",kind);
    const cache=join(root,"launcher-cache");
    const history=fixture(kind);
    const zip=history[96].assets.find(a=>a.name==="RRO-"+kind+"-Windows.zip");
    const index=history[96].assets.find(a=>a.name.endsWith(".index.gz"));
    const write=(name,data)=>writeFileSync(join(dir,name),data);
    mkdirSync(cache,{recursive:true});
    write("releases.json",JSON.stringify(history));
    write("Probe.cs",probe);
    write("metadata.json",JSON.stringify({tag:"fixture",digest:"0".repeat(64)}));
    write("startup.ps1",embedded);
    write("bootstrap.ps1",read(join(tools,"share-bootstrap.ps1")).replace("$ErrorActionPreference = 'Stop'",network+"\n$ErrorActionPreference = 'Stop'"));
    writeFileSync(join(cache,sha(legacy)+".ps1"),legacy);
    writeFileSync(join(root,"current.txt"),"build-"+zip.id+"-"+zip.digest.slice(7,23));
    const shell=read(join(tools,"ClientLauncher.cs"))
      .replace("snapshot.Item1.Elapsed.TotalSeconds","(snapshot.Item1.Elapsed + Probe.advance).TotalSeconds")
      .replaceAll("Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData)",'Environment.GetEnvironmentVariable("LOCALAPPDATA")')
      .replace(/Get\("https:\/\/api\.github\.com\/repos\/Maergoth\/rro\/releases[^"]*", 8 \* 1024 \* 1024\)/,"Probe.Fetch()");
    assert.ok(shell.includes("Probe.Fetch()"));
    write("ClientLauncher.cs",shell);
    // Exercise alternate spellings even where 8.3 names are disabled.
    const env={...process.env,LOCALAPPDATA:dir+"\\.",TEST_ROOT:root,TEST_UPDATER:join(tools,"share-update.ps1"),
      RRO_KIND:kind,RRO_GUI_LAUNCHER:"1",RRO_FULL_SCAN:"1",RRO_WAIT_FOR_PLAY:"1",
      RRO_CLIENT_ROOT:kind==="Client"?root:"",TEST_RELEASES:join(dir,"releases.json"),TEST_REQUESTS:join(dir,"requests"),TEST_OFFLINE:""};
    function invoke(program,args,extra={},expected=0){
      const result=spawnSync(program,args,{cwd:dir,env:{...env,...extra},encoding:"utf8",windowsHide:true,timeout:45000});
      assert.ifError(result.error);
      assert.equal(result.status,expected,result.stdout+result.stderr);
      return result;
    }
    const server=kind==="Server"?["/define:SERVER",join(tools,"ServerLauncher.cs"),join(tools,"ServerPerformance.cs"),
      join(tools,"ServerRemote.cs"),...["bridge.mjs","index.html","app.css","app.js"].map(name=>"/resource:"+join(tools,"remote-admin",name)+",remote."+name)]:[];
    invoke(join(process.env.WINDIR,"Microsoft.NET/Framework64/v4.0.30319/csc.exe"),
      ["/nologo","/target:exe","/main:Probe","/out:probe.exe","/reference:System.Windows.Forms.dll","/reference:System.Drawing.dll",
        "/reference:System.Web.Extensions.dll","/reference:Microsoft.CSharp.dll","/resource:bootstrap.ps1","/resource:startup.ps1",
        "/resource:metadata.json","Probe.cs","ClientLauncher.cs",join(tools,"PackageCredits.cs"),...server]);
    const commands=JSON.parse(invoke(join(dir,"probe.exe"),[]).stdout);
    assert.ok(commands.first.length>commands.replay.length && commands.first.length<32000);
    assert.equal(commands.failure,commands.replay,"a failed shell check clears any earlier handoff");
    assert.equal(commands.expired,commands.replay,"an idle window refreshes its release data");
    assert.equal(commands.oversized,commands.replay,"large metadata falls back to ordinary bootstrap");
    const run=(cmd,extra={},expected=0)=>{
      const {stdout,stderr}=invoke("powershell.exe",cmd.split(" "),{RRO_FULL_SCAN:"",RRO_WAIT_FOR_PLAY:"",RRO_BOOTSTRAP_FILE:commands.bootstrap,
        RRO_FALLBACK_FILE:commands.fallback,...extra},expected);
      if(expected)return stdout+stderr;
      assert.doesNotMatch(stderr,/S="progress"/);
      return JSON.parse(stdout.split(/\r?\n/).find(line=>line.startsWith("{"))??"null");
    };
    const result=run(commands.first);
    assert.deepEqual(result,{source:"cache",selected:"large-tag",prior:"prior",index:index.id,digest:index.digest,size:index.size,progress:"SilentlyContinue"});
    assert.equal(existsSync(env.TEST_REQUESTS),false,"no second GitHub request");
    history[3].tag_name="new-check";
    write("releases.json",JSON.stringify(history));
    const refreshed=run(commands.replay);
    assert.equal(refreshed.selected,"new-check");
    assert.equal(refreshed.index,index.id);
    assert.equal(read(env.TEST_REQUESTS).trim().split(/\r?\n/).length,1);
    index.browser_download_url=index.browser_download_url.replace("build-96","different");
    write("releases.json",JSON.stringify(history));
    const older=run(commands.replay,{RRO_GUI_LAUNCHER:""});
    assert.equal(older.selected,"new-check");
    assert.equal(older.prior,null,"do not trust an unpaired old index");
    writeFileSync(join(root,"current.txt"),"build-"+zip.id+"-1111111111111111");
    assert.equal(run(commands.first).prior,null,"re-check the pointer at consumption");
    assert.equal(run(commands.replay,{TEST_OFFLINE:"1"}).source,"cache");
    assert.equal(run(commands.replay,{TEST_OFFLINE:"1",RRO_FULL_SCAN:"1"}).source,"embedded");
    if(kind==="Client")assert.equal(run(commands.replay,{TEST_OFFLINE:"1",RRO_WAIT_FOR_PLAY:"1"}).source,"embedded");
    writeFileSync(join(cache,sha(legacy)+".ps1"),"throw 'Changed cache was executed'");
    assert.equal(run(commands.replay,{TEST_OFFLINE:"1"}).source,"embedded");
    writeFileSync(commands.fallback,legacy);
    assert.match(run(commands.replay,{TEST_OFFLINE:"1",RRO_FULL_SCAN:"1"},1),/does not support a full file scan/);
    if(kind==="Client")assert.match(run(commands.replay,{TEST_OFFLINE:"1",RRO_WAIT_FOR_PLAY:"1"},1),/does not support the launch countdown/);
  });
