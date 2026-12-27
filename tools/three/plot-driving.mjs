// Run after profile-driving. Only complete pairs are plotted during collection.
import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {existsSync,readFileSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {cpus} from "node:os";
import {fileURLToPath} from "node:url";

const root=resolve(process.argv[2]??"run/driving");
const names=["Performance","Balanced","High","Ultra","UltraRT"];
const paths=names.map(name=>["old","new"].map(build=>resolve(root,build+"-"+name)));
const pairs=paths.filter(pair=>pair.every(dir=>existsSync(resolve(dir,"drive.json"))));
assert(pairs.length,"No complete drive pairs in "+root);
const report=fileURLToPath(new URL("./report-driving.mjs",import.meta.url));
const results=JSON.parse(execFileSync(process.execPath,[report,"--json",...pairs.flat()],{encoding:"utf8"}));
let adapter;

function extract(dir,i){
  const {columns,frames,meta,gpu}=JSON.parse(readFileSync(resolve(dir,"drive.json"),"utf8"));
  adapter??=gpu;
  const {preset,quality,size,count,seconds,fps,low,p99,max,over240,draws,render,street}=results[i];
  const engine=meta?.engine??readFileSync(resolve(dir,"stdout.log"),"utf8").match(/Godot Engine v([^ ]+)/)?.[1];
  const number=engine?.match(/^\d+\.\d+(?:\.\d+)?/)?.[0];
  const version=number&&number+(/dev/.test(engine)?" dev":"");
  assert(version&&gpu===adapter&&dir.endsWith("-"+preset.replaceAll(" ","")),dir+" setup mismatch");
  if(meta)assert(!meta.repeat&&meta.output.join("x")==="1920x1080",dir+" unexpected output");
  const d=columns.indexOf("distance"),t=columns.indexOf("us");
  const peaks=Array(250).fill(null);
  for(const row of frames){
    const bin=Math.min(249,Math.floor(row[d]/2));
    if(!peaks[bin]||peaks[bin].ms<row[t]/1000)peaks[bin]={ms:row[t]/1000,at:+row[d].toFixed(2)};
  }
  assert(peaks.every(Boolean),dir+" route gaps");
  return {preset,version,quality,size,count,seconds,fps,low,p99,max,over240,draws,render,street,gpuMs:results[i].gpu,peaks};
}
const drives=pairs.map((pair,i)=>{
  const [before,after]=pair.map((dir,j)=>extract(dir,2*i+j));
  for(const k of ["preset","version","quality","size"])assert.deepEqual(before[k],after[k],pair[0]+" mismatched "+k);
  return [before,after];
});
// The old telemetry lacks CPU metadata. Use the local CPU for local captures only.
const cpu=process.argv[2]?"":cpus()[0]?.model.trim().replace(/^AMD /,"").replace(/ \d+-Core Processor$/,"");
const system=[cpu,adapter.replace(/^NVIDIA GeForce /,"")].filter(Boolean).join("  /  ");

function display(drives){
  const $=id=>document.getElementById(id);
  const fmt=(v,k=1)=>v.toFixed(k);
  const change=(a,b)=>((b>=a?"+":"−")+fmt(Math.abs(b/a-1)*100)+"%");
  const initial=Math.max(0,drives.findIndex(p=>p[0].preset==="Ultra"));
  const maxFps=Math.ceil(Math.max(...drives.flat().map(d=>d.fps))/100)*100;
  const metric=(a,b,key)=>{
    const max=key==="fps"?maxFps:Math.ceil(Math.max(...drives.flat().map(d=>d.low))/50)*50;
    const bar=x=>'<span><i style="width:'+100*x[key]/max+'%"></i></span>';
    return '<td>'+fmt(a[key])+'</td><td>'+fmt(b[key])+'</td><td class="delta">'+change(a[key],b[key])+
      '</td><td class="bars" style="--goal:'+24000/max+'%">'+bar(a)+bar(b)+'</td>';
  };
  $("rows").innerHTML=drives.map(([a,b],i)=>
    '<tr><th scope="row"><button data-id="'+i+'">'+a.preset+'</button><small>'+a.size.replace("x"," × ")+' · '+a.quality.scale+
    '%</small></th>'+metric(a,b,"fps")+metric(a,b,"low")+'<td>'+b.over240+'<small>'+fmt(100*b.over240/b.count,2)+'%</small></td></tr>').join("");
  const traces=["Before","After"];
  const plot=$("chart"),canvas=$("curves");
  const tabs=Array.from($("rows").querySelectorAll("button"));
  const show=[$("before"),$("after")];
  let active=initial,pos=15;
  const best=(d,from,to)=>d.peaks.slice(from,to).reduce((a,b)=>a.ms>b.ms?a:b);
  function inspect(bin){
    pos=Math.max(0,Math.min(249,bin));
    plot.setAttribute("aria-valuenow",pos);
    const info=drives[active].map((d,i)=>{
      const p=d.peaks[pos];
      return traces[i]+"  "+fmt(p.ms,2)+" ms at "+fmt(p.at)+" m";
    });
    const label=(2*pos)+"–"+(2*pos+2)+" m";
    plot.setAttribute("aria-valuetext",[label,...info].join(", "));
    $("readout").innerHTML='<b>'+label+'</b><span class="old">'+info[0]+'</span><span class="new">'+info[1]+'</span>';
    $("cursor").style.left=(pos+.5)*.4+"%";
  }
  function draw(){
    const pair=drives[active],context=canvas.getContext("2d");
    const w=plot.clientWidth,h=plot.clientHeight,dpr=window.devicePixelRatio||1;
    canvas.width=Math.round(w*dpr);
    canvas.height=Math.round(h*dpr);
    context.scale(dpr,dpr);
    const ceiling=Math.max(10,Math.ceil(Math.max(...pair.map((d,i)=>show[i].checked?d.max:0))/10)*10);
    const y=v=>h-h*v/ceiling;
    $("scale").innerHTML="";
    for(let i=0;i<=4;i++){
      const ms=i*ceiling/4;
      context.fillStyle="#2b3941";
      context.fillRect(0,y(ms),w,1);
      $("scale").innerHTML+='<span style="bottom:'+i*25+'%">'+ms+'</span>';
    }
    const budget=y(1000/240);
    context.setLineDash([5,4]);
    context.strokeStyle="#ffd085";
    context.beginPath();
    context.moveTo(0,budget);
    context.lineTo(w,budget);
    context.stroke();
    context.setLineDash([]);
    $("goal").style.top=budget+"px";
    pair.forEach((d,i)=>{
      if(!show[i].checked)return;
      context.beginPath();
      d.peaks.forEach((p,k)=>context.lineTo(w*(k+.5)/250,y(p.ms)));
      context.strokeStyle=i?"#52e5c1":"#a3aeff";
      context.lineWidth=1.7;
      context.stroke();
    });
    inspect(pos);
  }
  function activate(i){
    active=i;
    const [a,b]=drives[i];
    tabs.forEach((tab,k)=>{
      tab.setAttribute("aria-pressed",i===k);
      tab.closest("tr").classList.toggle("selected",i===k);
    });
    $("preset").textContent=b.preset;
    $("engine").textContent="Godot "+b.version+"   /   "+b.size.replace("x"," × ")+"   /   "+b.count.toLocaleString("en-US")+" frames after";
    $("hitches").innerHTML=[[0,50,"Peak in first 100 m"],[50,150,"Peak at 100–300 m"],[150,250,"Peak at 300–500 m"]].map(([l,r,title])=>{
      const now=best(b,l,r);
      const bin=b.peaks.indexOf(now);
      return '<button data-bin="'+bin+'">'+title+' <small>'+fmt(now.at)+' m</small><strong>'+fmt(now.ms,2)+' ms</strong></button>';
    }).join("");
    for(const button of $("hitches").children)button.onclick=()=>inspect(+button.dataset.bin);
    $("costs").innerHTML=[["99th percentile","p99"," ms"],["Street GPU","gpuMs"," ms"],["Render CPU","render"," ms"],
      ["Street script","street"," ms"],["Draw calls","draws",""]].map(([label,k,u])=>
      '<div>'+label+'<strong><span class="old">'+fmt(a[k],u?2:0)+'</span> → <span class="new">'+fmt(b[k],u?2:0)+u+'</span></strong></div>').join("");
    pos=b.peaks.indexOf(best(b,0,250));
    draw();
  }
  for(const control of show)control.onchange=()=>{
    if(!show.some(c=>c.checked))show.find(c=>c!==control).checked=true;
    draw();
  };
  tabs.forEach((tab,i)=>tab.onclick=()=>activate(i));
  plot.onpointermove=plot.onpointerdown=e=>inspect(Math.floor((e.clientX-plot.getBoundingClientRect().left)*250/plot.clientWidth));
  plot.onkeydown=e=>{
    if(["ArrowLeft","ArrowRight","Home","End"].includes(e.key)){
      e.preventDefault();
      inspect(({ArrowLeft:pos-1,ArrowRight:pos+1,Home:0,End:249})[e.key]);
    }
  };
  activate(initial);
  window.addEventListener("resize",draw);
}

const html=`<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Relay · Driving performance</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#0b1217;color:#ebf3f6;font:14px/1.5 system-ui,sans-serif;font-variant-numeric:tabular-nums}
main{max-width:1110px;margin:auto;padding:28px 24px}header,.line,#readout,#costs,#hitches{display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap}
h1,h2,p{margin:0}h1{font-size:32px;letter-spacing:-1px}h2{font-size:19px}p,small,#engine,#costs,.sub{color:#9eb3be}small{display:block;font-size:12px;font-weight:400}
header{margin-bottom:18px}.new,td:nth-child(3),td:nth-child(7){color:#52e5c1}.old,td:nth-child(2),td:nth-child(6){color:#b1baff}
section{background:#111d24;border:1px solid #293942;border-radius:15px;padding:18px 22px;margin-bottom:14px}
.eyebrow,thead{font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:1px}.eyebrow{letter-spacing:2px}
table{border-collapse:collapse;width:100%;min-width:660px;text-align:right}thead{color:#9eb3be}th,td{padding:6px 9px;border-bottom:1px solid #25343b}
th:first-child{text-align:left}thead tr:first-child th[colspan]{text-align:center;color:#edf6fa}tbody tr:last-child>*{border:0}
.bars{width:15%}.bars span{display:block;height:6px;background:#273744;margin:4px auto;position:relative}
.bars span:after{content:"";position:absolute;left:var(--goal);top:-2px;height:10px;border-left:1px solid #ffd085}
i{display:block;height:100%;background:#a3aeff}.bars span+span i{background:#52e5c1}.delta{color:#c4d2da;font-size:13px}
button{background:none;border:0;color:inherit;cursor:pointer;font:inherit;padding:0}button:hover{text-decoration:underline}.selected{background:#193137}.selected button{color:#52e5c1}
.scroll{overflow-x:auto}.sub,#engine,#costs{font-size:12px}.sub{margin-top:9px}.gold,#goal{color:#ffd085}label{margin-left:10px;cursor:pointer}input{vertical-align:middle;accent-color:currentColor}
#chart{height:195px;position:relative;margin:26px 12px 26px 34px;cursor:crosshair;touch-action:pan-y}
canvas,#cursor,#scale,#goal,#ticks{position:absolute;pointer-events:none}canvas{width:100%;height:100%}
#cursor{top:0;height:100%;border-left:1px solid #d7ebf9aa}#goal{right:0;background:#111d24;transform:translateY(-100%);padding:0 4px;font-size:11px}
#scale,#ticks{color:#96aab8;font-size:11px}#scale{height:100%;left:-7px}#scale span{position:absolute;transform:translate(-100%,50%)}
#ticks{top:100%;width:100%;display:flex;justify-content:space-between}#ticks span{width:0;display:flex;justify-content:center;white-space:nowrap}
#readout{justify-content:flex-start;gap:18px;font-size:13px;margin-top:10px}#hitches{margin:14px 0}#hitches button{background:#192a33;border-radius:8px;padding:8px 12px;text-align:left;flex:1;min-width:145px;font-size:12px}
#hitches small{float:right}strong{display:block;color:#f0f6f7;font-size:16px}#costs{border-top:1px solid #25343b;padding-top:12px}#costs strong{font-size:14px;font-weight:500}
footer{padding:4px;font-size:13px;display:grid;grid-template-columns:1fr 1fr;gap:20px}footer b{color:#cedbe1}
@media(max-width:730px){main{padding:14px 9px}section{padding:14px 10px}.bars{display:none}table{min-width:550px}th,td{padding:6px 5px}footer{grid-template-columns:1fr}#readout{gap:6px}}
</style>
<main><header><div><div class="new eyebrow">Rush & Revenue Online &nbsp; / &nbsp; Relay</div><h1>Driving performance</h1>
<p>500 m · 12 cars · 14 pedestrians · 3 live chunk updates</p></div>
<div><b>${system.replaceAll("&","&amp;").replaceAll("<","&lt;")}</b><p>1920 × 1080 output · Uncapped · Vulkan</p></div></header>
<section><div class="line"><h2>Before and after the visual update</h2><b class="gold">240 FPS &nbsp; / &nbsp; 4.17 ms per frame</b></div>
${drives.length<5?'<p>Collection in progress. Showing '+drives.length+' of 5 complete pairs.</p>':""}
<div class="scroll"><table><thead><tr><th></th><th colspan="4">Average FPS</th><th colspan="4">1% low FPS</th><th>After</th></tr>
<tr><th>Preset</th>${'<th class="old">Before</th><th class="new">After</th><th>Change</th><th class="bars"></th>'.repeat(2)}<th>Over budget</th></tr></thead><tbody id="rows"></tbody></table></div>
<p class="sub">Choose a preset to inspect the drive. Gold ticks mark 240 FPS. Over budget counts individual frames longer than 4.17 ms.</p></section>
<section><div class="line"><div><h2><span id="preset"></span> · Peak frame time</h2><div id="engine"></div></div>
<div><label class="old"><input id="before" type="checkbox" checked> Before</label><label class="new"><input id="after" type="checkbox" checked> After</label></div></div>
<div id="chart" role="slider" tabindex="0" aria-label="Inspect a two-metre section" aria-valuemin="0" aria-valuemax="249">
<canvas id="curves"></canvas><div id="scale"></div><div id="cursor"></div><div id="goal">4.17 ms</div>
<div id="ticks">${[0,100,200,300,400,500].map(n=>'<span>'+n+' m</span>').join("")}</div></div>
<div id="readout"></div><p class="sub">Each point is the slowest frame in 2 m. Lower is better. Hover or use the arrow keys. Select a peak below to jump to it.</p>
<div id="hitches"></div><div id="costs"></div>
<p class="sub">CPU, GPU and draw calls are means for the street view. Work can overlap and other views add cost. These timings cannot be summed to explain a hitch.</p></section>
<footer><p><b>Method.</b> One pass per build and preset after 7 seconds of warm-up. Same local server setup, seeded traffic, driver view and late-afternoon route. Average FPS uses all elapsed frame time. The 1% low is 1,000 divided by the mean duration in milliseconds of the slowest 1% of frames, rounded up in count.</p>
<p><b>Scope.</b> A background game window measures engine frames, excluding initial loading. No VSync, DLSS, FSR, generated frames or rim light. Preset scales vary. Check the engine version above when comparing RT to other presets. Single runs include background activity and cannot predict RTX 5060 performance or a remote multiplayer session.</p></footer>
</main><script>(${display.toString()})(${JSON.stringify(drives).replaceAll("<","\\u003c")})</script></html>`;
const destination=resolve(root,"Relay-driving.html");
writeFileSync(destination,html);
console.log(destination,drives.length+" of 5 matched presets");
