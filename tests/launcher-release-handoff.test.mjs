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

// Two actual Windows processes, hidden forms, a local release fixture and
// an embedded startup script recording each attempt to boot a world.
const restartProbe = String.raw`
using System;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Diagnostics;
using System.Reflection;
#if NEXT
[assembly: AssemblyInformationalVersion("0.2.0+build.38.1")]
#else
[assembly: AssemblyInformationalVersion("0.2.0+build.37.1")]
#endif
namespace RushRevenueLauncher {
    sealed partial class ServerForm {
        static string FileAt(string name) { return Path.Combine(Environment.GetEnvironmentVariable("TEST_ROOT"),name); }
        static string Mode { get { return Environment.GetEnvironmentVariable("TEST_MODE"); } }
        internal static byte[] Fetch(string url) {
            if(url.StartsWith("https://api.github.com/")) {
                File.AppendAllText(FileAt("checks"),"check ");
                if(Mode=="offline") throw new IOException("Test offline");
                return File.ReadAllBytes(FileAt("releases.json"));
            }
            if(!url.EndsWith("/RRO-Server.exe")) throw new Exception("Unexpected request");
            return File.ReadAllBytes(FileAt("updated.exe"));
        }
        static void WaitUntil(Func<bool> done) {
            var elapsed=Stopwatch.StartNew();
            while(!done()) {
                if(elapsed.Elapsed.TotalSeconds>25) throw new Exception("Timeout");
                Application.DoEvents();
                System.Threading.Thread.Sleep(10);
            }
        }
        static void Pump(Task t) {
            WaitUntil(()=>t.IsCompleted);
            t.GetAwaiter().GetResult();
        }
        [STAThread] public static int Main(string[] args) {
            try {
                using(var form=new ServerForm()) {
                    Directory.CreateDirectory(form.root);
                    var handle=form.Handle;
                    if(args.Length>0) {
                        if(Mode=="broken") return 2;
                        if(Mode=="migration") {
                            if(args.Length!=4 || args[2]!="123" || Int32.Parse(args[3])<=0) throw new Exception("Legacy handshake");
                            args=new[]{args[0],args[1]};
                        }
                        if(!form.ReceiveUpdate(args)) throw new Exception("Handoff refused");
                        if(Mode=="migration") Pump(form.StartWorld(true));
                        else Pump(form.OpenPanel());
                    } else if(Mode=="start") {
                        Pump(form.RemoteCommand(new System.Collections.Generic.Dictionary<string,object>{{"action","start"}}));
                        WaitUntil(()=>form.allowedClose || !form.busy);
                    } else {
                        form.restartPending=Mode!="cancel";
                        Pump(form.WaitForRestart("",form.restartGeneration));
                    }
                    if(form.allowedClose) {
                        if(form.launcher!=null) throw new Exception("Two world owners");
                        WaitUntil(()=>File.Exists(FileAt("finished")));
                    } else if(Mode!="cancel") {
                        if(form.launcher==null || !form.launcher.WaitForExit(15000) || form.launcher.ExitCode!=0)
                            throw new Exception("Startup failed " + form.notice.Text + form.startupLog);
                        bool failed = Mode=="broken" || Mode=="offline" || Mode=="bad";
                        if((form.launcherWarning!="") != failed) throw new Exception("Missing or unexpected launcher warning");
                        File.WriteAllText(FileAt("finished"), Program.ReleaseVersion);
                    } else if(form.launcher!=null) throw new Exception("Cancelled restart launched");
                }
                return 0;
            } catch(Exception e) {
                File.WriteAllText(FileAt("failure"),e.ToString());
                return 1;
            }
        }
    }
}
`;

test("server restarts hand off once, cancellation leaves the panel alone and update failures resume locally",
  {skip:process.platform!=="win32"},t=>{
    const dir=mkdtempSync(join(tmpdir(),"rro server update "));
    t.after(()=>rmSync(dir,{recursive:true,force:true,maxRetries:8,retryDelay:150}));
    const write=(name,data)=>writeFileSync(join(dir,name),data);
    write("Restart.cs",restartProbe);
    const shell=read(join(tools,"ClientLauncher.cs"))
      .replaceAll("Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData)",'Environment.GetEnvironmentVariable("LOCALAPPDATA")')
      .replace(/static byte\[\] Get\(string url, int maximum\)[\s\S]*?static string Text\(/,
               "static byte[] Get(string url,int maximum) { return ServerForm.Fetch(url); }\n        static string Text(");
    assert.match(shell,/return ServerForm.Fetch/);
    write("ClientLauncher.cs",shell);
    write("bootstrap.ps1","# Get-VerifiedStartup\n[IO.File]::AppendAllText((Join-Path $env:TEST_ROOT 'worlds'),$env:RRO_INITIAL_TAG)");
    write("startup.ps1","# Start-Server");
    for(const name of ["current","updated"]){
      write("metadata.json",JSON.stringify({tag:name,digest:"0".repeat(64)}));
      const compiled=spawnSync(join(process.env.WINDIR,"Microsoft.NET/Framework64/v4.0.30319/csc.exe"),
        ["/nologo","/target:winexe","/main:RushRevenueLauncher.ServerForm","/out:"+name+".exe","/define:SERVER",
          ...(name==="updated"?["/define:NEXT"]:[]),"/reference:System.Windows.Forms.dll","/reference:System.Drawing.dll",
          "/reference:System.Web.Extensions.dll","/reference:Microsoft.CSharp.dll","/resource:bootstrap.ps1","/resource:startup.ps1",
          "/resource:metadata.json","Restart.cs","ClientLauncher.cs",...["PackageCredits.cs","ServerLauncher.cs",
            "ServerPerformance.cs","ServerRemote.cs"].map(f=>join(tools,f)),
          ...["bridge.mjs","index.html","app.css","app.js"].map(f=>"/resource:"+join(tools,"remote-admin",f)+",remote."+f)],
        {cwd:dir,encoding:"utf8",windowsHide:true,timeout:20000});
      assert.equal(compiled.status,0,compiled.stdout+compiled.stderr);
    }
    for(const mode of ["cancel","current","bad","offline","broken","restart","start"]){
      const root=join(dir,mode);
      mkdirSync(root);
      const bytes=readFileSync(join(dir,mode==="current"?"current.exe":"updated.exe"));
      const history=fixture("Server").slice(3,4);
      const app=history[0].assets.find(a=>a.name==="RRO-Server.exe");
      app.digest="sha256:"+(mode==="bad"?"0".repeat(64):sha(bytes));
      app.size=bytes.length;
      writeFileSync(join(root,"updated.exe"),bytes);
      writeFileSync(join(root,"releases.json"),JSON.stringify(history));
      const output=f=>existsSync(join(root,f))?read(join(root,f)):"";
      const result=spawnSync(join(dir,"current.exe"),[],{cwd:root,env:{...process.env,
        TEST_MODE:mode,TEST_ROOT:root,LOCALAPPDATA:root},windowsHide:true,encoding:"utf8",timeout:40000});
      assert.ifError(result.error);
      assert.equal(result.status,0,mode+": "+output("failure")+result.stderr);
      assert.equal(output("checks"),mode==="cancel"?"":"check ",mode);
      assert.equal(output("worlds"),mode==="cancel"?"":mode==="restart"||mode==="start"?"updated":"current",mode);
    }
    // Exercise the verified startup route shipped to 35.1 and 36.1. The
    // fixture does not own a desktop window and must never close a real one.
    const profile=join(dir,"migration");
    mkdirSync(profile);
    writeFileSync(join(profile,"updated.exe"),readFileSync(join(dir,"updated.exe")));
    const tag="playtest-99999999999-1";
    const assets=["RRO-Client-Windows.zip","RRO-Server-Windows.zip","RRO-Server.exe"].map(name=>({
      name,id:123,state:"uploaded",digest:"sha256:"+sha(readFileSync(join(dir,"updated.exe"))),
      size:readFileSync(join(dir,"updated.exe")).length,browser_download_url:"https://github.com/Maergoth/rro/releases/download/"+tag+"/"+name
    }));
    writeFileSync(join(profile,"release.json"),JSON.stringify({tag_name:tag,published_at:"2026-12-26",draft:false,assets}));
    const migrate=String.raw`
      $env:PSModulePath = Join-Path $PSHOME 'Modules'
      $env:RRO_UPDATE_LIBRARY = '1'
      . $env:TEST_UPDATER
      function Get-CimInstance($ClassName,$Filter,$ErrorAction) { [pscustomobject]@{ParentProcessId=123} }
      function Invoke-WebRequest([switch]$UseBasicParsing,$Uri,$TimeoutSec) {
        [pscustomobject]@{Content=[IO.File]::ReadAllBytes((Join-Path $env:TEST_ROOT 'updated.exe'))}
      }
      $r=Get-Content (Join-Path $env:TEST_ROOT 'release.json') -Raw | ConvertFrom-Json
      if (Start-DashboardUpgrade $r) { throw 'Missing profile accepted' }
      $profilePath=Join-Path $root 'remote-admin'
      [void][IO.Directory]::CreateDirectory($profilePath)
      $settings=Join-Path $profilePath 'owner.json'
      [IO.File]::WriteAllText($settings,'{}')
      $env:RRO_INITIAL_TAG=$r.tag_name
      if (Start-DashboardUpgrade $r) { throw 'Native launcher relaunched' }
      $env:RRO_INITIAL_TAG='playtest-51979270683-1'
      $digest=$r.assets[2].digest
      $r.assets[2].digest='sha256:'+('0'*64)
      try { Start-DashboardUpgrade $r; throw 'Bad digest accepted' }
      catch { if ($_.Exception.Message -notlike '*failed verification*') { throw } }
      $r.assets[2].digest=$digest
      if (!(Start-DashboardUpgrade $r)) { throw 'Legacy launcher not updated' }
      $done=Join-Path $env:TEST_ROOT 'finished'
      for ($i=0; $i -lt 200 -and !(Test-Path $done); $i++) { Start-Sleep -Milliseconds 50 }
      if (!(Test-Path $done)) { throw 'Updated panel did not start' }
    `;
    const legacyRun=spawnSync("powershell.exe",["-NoProfile","-NonInteractive","-Command",migrate],
      {cwd:profile,encoding:"utf8",windowsHide:true,timeout:40000,env:{...process.env,TEST_MODE:"migration",TEST_ROOT:profile,
        TEST_UPDATER:join(tools,"share-update.ps1"),LOCALAPPDATA:profile,RRO_GUI_LAUNCHER:"1",RRO_KIND:"Server",
        RRO_INITIAL_TAG:"playtest-51979270683-1",RRO_FULL_SCAN:""}});
    assert.ifError(legacyRun.error);
    assert.equal(legacyRun.status,0,legacyRun.stdout+legacyRun.stderr);
    assert.equal(read(join(profile,"worlds")),"updated");
    assert.equal(read(join(profile,"RushRevenue","Server","remote-admin","owner.json")),"{}");
  });
