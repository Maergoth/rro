import {spawn} from "node:child_process";
import {isAbsolute,join,normalize} from "node:path";
import {createInterface} from "node:readline";

// A single helper checks process names once a second. No window queries,
// WMI subscriptions, or repeated PowerShell launches during the drive.
const monitor=String.raw`
$ErrorActionPreference='Stop'
$owner=[Diagnostics.Process]::GetProcessById([int]$env:RRO_WATCH_PARENT)
while(-not $owner.HasExited){
  $line=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds().ToString()
  foreach($p in Get-Process -Name 'Godot*'){
    $record=$p.Id.ToString()
    try {
      if($p.Path -eq $env:RRO_DRIVE_ENGINE){
        $record+=',' + [long]$p.TotalProcessorTime.TotalMilliseconds + ',' + $p.WorkingSet64
      }
    } catch {} finally {$p.Dispose()}
    $line+=' '+$record
  }
  [Console]::WriteLine($line)
  [Threading.Thread]::Sleep(1000)
}
`;

export async function watchDrive(engine,report){
  if(process.platform!=="win32")throw new Error("Driving monitor requires Windows.");
  if(!isAbsolute(engine)||!/[\\]run\\world-pass\\playtest-[^\\]+\\client\\rtx-engine\\godot[^\\]*\.exe$/i.test(normalize(engine)))
    throw new Error("Expected an isolated playtest Godot executable.");
  const ps=join(process.env.SystemRoot||"C:\\Windows","System32","WindowsPowerShell","v1.0","powershell.exe");
  const helper=spawn(ps,["-NoProfile","-NonInteractive","-Command",monitor],{
    env:{...process.env,RRO_DRIVE_ENGINE:normalize(engine),RRO_WATCH_PARENT:String(process.pid)},
    windowsHide:true,stdio:["ignore","pipe","ignore"]
  });
  const samples=[],waiting=[];
  let pid=0,latest,busy=true,reported=false,stopping=false,failure,timer;
  const closed=new Promise(resolve=>helper.once("close",resolve));
  function update(){
    busy=!!failure||latest.rows.some(row=>row[0]!==pid||row.length!==3);
    if(!busy)reported=false;
    if(pid&&busy&&!reported){
      reported=true;
      report();
    }
    for(const notify of waiting.splice(0))notify();
  }
  function fail(error){
    if(stopping||failure)return;
    failure=error;
    update();
  }
  function watchdog(){
    clearTimeout(timer);
    timer=setTimeout(()=>fail(new Error("Godot process monitor timed out.")),7000);
  }
  async function stop(){
    stopping=true;
    clearTimeout(timer);
    for(const notify of waiting.splice(0))notify();
    if(helper.exitCode===null)helper.kill();
    await closed;
  }
  helper.once("error",fail);
  closed.then(()=>fail(new Error("Godot process monitor closed unexpectedly.")));
  watchdog();
  createInterface({input:helper.stdout}).on("line",line=>{
    if(stopping||failure)return;
    const [time,...values]=line.trim().split(" ");
    const rows=values.map(value=>value.split(",").map(Number));
    if(!Number.isSafeInteger(+time)||!+time||rows.some(row=>![1,3].includes(row.length)||!row.every(Number.isSafeInteger)))
      return fail(new Error("Invalid Godot process sample."));
    watchdog();
    latest={rows};
    const own=rows.find(row=>row[0]===pid&&row.length===3);
    if(own)samples.push({utc_ms:+time,cpu_ms:own[1],working_set_bytes:own[2]});
    update();
  });
  await new Promise(resolve=>waiting.push(resolve));
  if(failure){
    await stop();
    throw failure;
  }
  return {
    get busy(){return busy;},
    get samples(){return samples;},
    async waitForIdle(){
      while(busy&&!failure&&!stopping)await new Promise(resolve=>waiting.push(resolve));
      if(failure)throw failure;
      if(stopping)throw new Error("Godot process monitor stopped.");
    },
    start(childPid){
      if(pid||stopping||!Number.isSafeInteger(childPid)||childPid<=0)throw new Error("Expected one benchmark child PID.");
      pid=childPid;
      // A poll might have observed the child before its spawn callback.
      // Only this PID at the dedicated path belongs to the trial.
      update();
    },
    stop
  };
}
