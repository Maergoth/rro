// node tools/three/report-drive.mjs [run/world-pass/drives] [--out output-prefix] [--embed]
// Read only completed benchmark-drive.mjs trials. A release and a local candidate
// can share the same route without either set of frame times being pooled.
import assert from "node:assert/strict";
import {openSync,closeSync,readSync,readFileSync,readdirSync,existsSync,mkdirSync,writeFileSync} from "node:fs";
import {resolve,relative,dirname,basename} from "node:path";
import {parseArgs} from "node:util";

const {positionals,values}=parseArgs({allowPositionals:true,options:{out:{type:"string"},embed:{type:"boolean"}}});
assert(positionals.length<=1,"Expected [run root] [--out output-prefix] [--embed]");
const root=resolve(positionals[0]||"run/world-pass/drives");
const output=resolve(values.out||resolve(root,"report"));
const budget=1000/240;
const presets={
  // MSAA samples, lighting, shadows, surface, reflections, character tier
  Performance:[0,0,0,0,0,0],Balanced:[2,1,1,1,0,1],High:[4,2,2,2,0,2],
  Ultra:[4,3,3,3,1,2],"Ultra RT":[4,4,3,3,3,2]
};
const number=(x,d=1)=>x==null?"—":x.toFixed(d);
const sum=a=>a.reduce((n,x)=>n+x,0);
const mean=a=>a.length?sum(a)/a.length:null;
const pct=(n,total)=>100*n/total;
const escape=s=>String(s).replaceAll("&","&amp;").replaceAll("<","&lt;").replaceAll(">","&gt;").replaceAll('"',"&quot;");
const url=path=>relative(dirname(output),path).replaceAll("\\","/").split("/").map(encodeURIComponent).join("/");
function* discover(dir,depth=0){
  if(["verified.json","frames.json"].some(name=>existsSync(resolve(dir,name)))){
    yield dir;
    return;
  }
  if(depth<2)for(const entry of readdirSync(dir,{withFileTypes:true})){
    if(entry.isDirectory())yield* discover(resolve(dir,entry.name),depth+1);
  }
}
function checkImage(path){
  const fd=openSync(path,"r"),header=Buffer.alloc(24);
  try{readSync(fd,header,0,24,0);}finally{closeSync(fd);}
  assert(header.subarray(0,16).toString("hex")==="89504e470d0a1a0a0000000d49484452" &&
    header.readUInt32BE(16)===3840 && header.readUInt32BE(20)===2160,"Missing native 4K PNG header");
}
function decode(keys,required){
  assert(Array.isArray(keys)&&new Set(keys).size===keys.length&&required.split(" ").every(k=>keys.includes(k)),"Unexpected table columns");
  return row=>{
    assert(row.length===keys.length&&row.every(Number.isFinite),"Invalid sample");
    const data={};
    for(let i=0;i<keys.length;i++)data[keys[i]]=row[i];
    return data;
  };
}
function readTrial(dir){
  const file=name=>JSON.parse(readFileSync(resolve(dir,name),"utf8"));
  const {release,name,region,view,instant,target,process:monitor}=file("verified.json");
  const {meta,keys,legs,samples,sample_keys:columns,timestamps,errors,replies}=file("frames.json");
  assert(meta.foot && meta.clock && typeof meta.clock==="object" && Number.isFinite(instant),"Missing workload context");
  const g=meta.graphics;
  assert(release.tag&&release.version&&name===meta.preset&&Object.hasOwn(presets,name)&&region===meta.region&&region&&meta.gpu&&meta.engine,"Missing or inconsistent run identity");
  assert(meta.method==="forward_plus"&&meta.driver==="vulkan"&&meta.size.join("x")==="3840x2160"&&meta.scale===1,"Not native 4K Forward+ Vulkan");
  assert(g.scale===100&&g.vsync===false&&g.fps===0&&g.dlss===0&&g.fsr===0&&g.frame_gen===false&&g.rim===0,"Scaling, sync, cap, generation or rim mismatch");
  assert(presets[name].every((v,i)=>v===g[["aa","lighting","shadows","surfaces","reflections","characters"][i]])&&
    [0,2,4,8][meta.msaa]===g.aa&&meta.rt_mask===(name==="Ultra RT"?5:0),"Preset or active MSAA/RT mismatch");
  const foot=!!view;
  assert(foot?view.address&&view.address===meta.foot.address&&meta.speed===0&&meta.length===0:
    !Object.keys(meta.foot).length&&meta.length>0&&meta.speed===16,"Inconsistent replay mode");
  assert(errors===0&&replies>0&&legs.length===2&&legs.every(leg=>leg.length>20),"Incomplete replay or API errors");
  checkImage(resolve(dir,"street.png"));
  const frame=decode(keys,"us metres game_us submit_us tail_us view_cpu_ms view_gpu_ms setup_ms draws triangles pipelines active scan pending retiring signs terrain traffic_refresh replies nodes");
  const population=samples.map(decode(columns,"leg metres cars moving walkers walking guests crew live distance_to_door"));
  assert([1,-1].every(d=>population.some(s=>s.leg===d))&&population.some(s=>s.moving>0)&&population.some(s=>s.walking>0)&&
    (foot||population.some(s=>s.live&&s.guests>0)&&population.some(s=>s.live&&s.crew>0)),"Missing live workload samples");
  const rows=legs.map((leg,i)=>{
    const data=leg.map(frame);
    assert(data.every(r=>r.us>0),"Nonpositive frame time");
    if(!foot){
      const duration=sum(data.map(r=>r.us))/1e6;
      assert(duration>=meta.length/meta.speed-1e-5&&Math.abs((data.at(-1).metres-data[0].metres)*(1-2*i)-meta.speed*(duration-data.at(-1).us/1e6))<.1,"Incomplete route leg");
    }
    return data;
  });
  const id=relative(root,dir).replaceAll("\\","/")||basename(dir);
  return {id,release:{tag:release.tag,version:release.version},region,name,instant,target,meta,replies,
    overall:metrics(rows.flat()),legs:rows.map((data,i)=>({
      name:(foot?["Stationary","360° pan"]:["Outbound","Return"])[i],...metrics(data),
      trace:trace(data),population:workload(population.filter(s=>s.leg===1-2*i)),
      process:processLoad(monitor,timestamps?.[i]?.[0],sum(data.map(r=>r.us))/1000)
    }))};
}

// Event rows overlap. Compare each to the other frames of this same run.
const events={
  "Property scan":r=>r.scan>0,
  "Traffic refresh":r=>r.traffic_refresh>0,
  "Pipeline builds":r=>r.pipelines>0,
  "Server replies":r=>r.replies>0,
  "Property backlog":r=>r.pending+r.retiring+r.signs>0,
  "Terrain queue":r=>r.terrain>0
};
const flagNames=r=>Object.keys(events).filter(k=>events[k](r));
function metrics(rows){
  const slow=[...rows].sort((a,b)=>b.us-a.us);
  const count=rows.length,worst=Math.ceil(count*.01),us=rows.map(r=>r.us);
  const ms=p=>slow[count-Math.ceil(count*p)].us/1000;
  const over=fps=>us.filter(v=>v>1e6/fps).length;
  const timing=(key,scale=1)=>{
    const data=rows.map(r=>r[key]).filter(x=>scale===1?x>0:x>=0).sort((a,b)=>a-b);
    return data.length?{mean:mean(data)*scale,p95:data[Math.ceil(.95*data.length)-1]*scale,samples:data.length}:null;
  };
  const conditions={};
  for(const [label,test] of Object.entries(events)){
    const affected=rows.filter(test);
    const average=a=>a.length?mean(a.map(r=>r.us))/1000:null;
    conditions[label]={frames:affected.length,meanMs:average(affected),otherMs:average(rows.filter(r=>!test(r))),
      slowFrames:slow.slice(0,worst).filter(test).length};
  }
  return {count,seconds:sum(us)/1e6,fps:1e6/mean(us),low:1e6/mean(slow.slice(0,worst).map(r=>r.us)),slowCount:worst,
    p50Ms:ms(.5),p95Ms:ms(.95),p99Ms:ms(.99),maxMs:slow[0].us/1000,
    missed240:over(240),missed120:over(120),missed60:over(60),within240Pct:pct(count-over(240),count),
    timingMs:{game:timing("game_us",.001),submit:timing("submit_us",.001),tail:timing("tail_us",.001),
      viewCPU:timing("view_cpu_ms"),viewGPU:timing("view_gpu_ms"),setup:timing("setup_ms")},
    meanDraws:mean(rows.map(r=>r.draws)),meanPrimitives:mean(rows.map(r=>r.triangles)),
    meanProperties:mean(rows.map(r=>r.active)),pipelines:sum(rows.map(r=>r.pipelines)),conditions};
}
function trace(data){
  // Equal-time bins, preserving the largest spike and showing mean frame time alongside it.
  const us=sum(data.map(r=>r.us)),bins=new Map();
  let elapsed=0;
  for(const r of data){
    const i=Math.floor(220*elapsed/us);
    if(!bins.has(i))bins.set(i,{count:0,mean:0,peak:0});
    const b=bins.get(i);
    b.count++;
    b.mean+=r.us/1000;
    if(r.us>b.peak*1000)Object.assign(b,{peak:r.us/1000,at:elapsed/1e6,metres:r.metres,events:flagNames(r)});
    elapsed+=r.us;
  }
  return Array.from(bins.values(),b=>({...b,mean:b.mean/b.count}));
}
function workload(samples){
  const max=k=>Math.max(...samples.map(r=>r[k]));
  const meanCount=k=>mean(samples.map(r=>r[k]));
  const live=samples.filter(r=>r.live);
  const nearest=(live.length?live:samples).reduce((a,b)=>a.distance_to_door<=b.distance_to_door?a:b);
  return {count:samples.length,liveCount:live.length,meanCars:meanCount("cars"),meanMoving:meanCount("moving"),
    meanWalkers:meanCount("walkers"),meanWalking:meanCount("walking"),maxGuests:max("guests"),maxCrew:max("crew"),
    nearest};
}
function processLoad(monitor,start,duration){
  if(!start||!Array.isArray(monitor))return null;
  const samples=monitor.filter(r=>r.utc_ms>=start*1000&&r.utc_ms<=start*1000+duration);
  if(!samples.length)return null;
  const first=samples[0],last=samples.at(-1);
  return {samples:samples.length,peakGiB:Math.max(...samples.map(r=>r.working_set_bytes))/2**30,
    cores:last.utc_ms>first.utc_ms?(last.cpu_ms-first.cpu_ms)/(last.utc_ms-first.utc_ms):null};
}

function chart(leg,foot){
  const highest=leg.trace.reduce((a,b)=>a.peak>b.peak?a:b);
  const x=t=>58+t/leg.seconds*668,y=ms=>166-Math.min(ms,1000/60)*8.4;
  const points=k=>leg.trace.map(b=>`${number(x(b.at))},${number(y(b[k]))}`).join(" ");
  const v=number(x(highest.at)),w=number(y(highest.peak));
  const refs=[60,120,240].map(fps=>`<path d="M58 ${y(1000/fps)}h668" class="${fps===240?"budget":"grid"}"/>
    <text x="48" y="${y(1000/fps)+4}" text-anchor="end">${number(1000/fps,2)}</text>`).join("");
  return `<figure><h4>${leg.name} <span>${number(leg.fps)} FPS &nbsp; / &nbsp; ${number(leg.low)} low</span></h4>
  <svg viewBox="0 0 750 192" aria-label="${leg.name} frame times in milliseconds" role="img">
   ${refs}<path d="M58 166h668" class="grid"/><text x="24" y="12">ms</text>
   <polyline class="max" points="${points("peak")}"/><polyline class="avg" points="${points("mean")}"/>
   <circle cx="${v}" cy="${w}" r="4" fill="#bb3d22"/><text x="${Math.max(93,Math.min(691,+v))}" y="${+w-10}" text-anchor="middle" fill="#aa321a">${number(highest.peak,2)} ms</text>
   <text x="58" y="185">0 s</text><text x="392" y="185" text-anchor="middle">${number(leg.seconds/2)} s</text>
   <text x="726" y="185" text-anchor="end">${number(leg.seconds)} s</text></svg>
  <figcaption>Peak at ${number(highest.at,2)} s${foot?"":` near ${number(highest.metres,0)} m on the route`} · ${highest.events.join(" + ")||"No tracked activity flags"}</figcaption></figure>`;
}
const cells=items=>items.map(x=>`<td>${x}</td>`).join("");
function table(header,body){
  return `<div class="wide"><table><thead><tr>${header.split("|").map(x=>`<th scope="col">${x}</th>`).join("")}</tr></thead><tbody>${body}</tbody></table></div>`;
}
function detail(run){
  const {meta,overall:m,legs}=run;
  const stats=table("Leg|Frames|Time|FPS|1% low|P95 ms|P99 ms|>4.17 ms|>8.33 ms|>16.67 ms",
    legs.map(l=>`<tr>${cells([l.name,l.count,number(l.seconds,2)+" s",number(l.fps),number(l.low),number(l.p95Ms,2),number(l.p99Ms,2),l.missed240,l.missed120,l.missed60])}</tr>`).join(""));
  const flags=table("Observed|Frames|In slow 1%|With · ms|Without · ms",Object.entries(m.conditions).map(([label,c])=>
    `<tr>${cells([label,c.frames,`${c.slowFrames} / ${m.slowCount}`,number(c.meanMs,2),number(c.otherMs,2)])}</tr>`).join(""));
  const inputs={game:"Before draw",submit:"Draw callbacks",tail:"After draw",setup:"Engine setup",viewCPU:"View CPU",viewGPU:"View GPU"};
  const times=table("Timing|Samples|Mean ms|P95 ms",Object.entries(inputs).map(([key,name])=>{
    const t=m.timingMs[key];
    return `<tr>${cells([name,t?.samples??"Unavailable",number(t?.mean,2),number(t?.p95,2)])}</tr>`;
  }).join(""));
  const people=table("Leg|Moving / cars|Walking / people|Live samples|Distance|Guests|Crew|CPU cores|Peak GiB",legs.map(l=>{
    const p=l.population,n=p.nearest;
    return `<tr>${cells([l.name,`${number(p.meanMoving)} / ${number(p.meanCars)}`,`${number(p.meanWalking)} / ${number(p.meanWalkers)}`,
      `${p.liveCount} / ${p.count}`,`${number(n.distance_to_door)} m`,n.live?n.guests:"—",n.live?n.crew:"—",number(l.process?.cores,2),number(l.process?.peakGiB,2)])}</tr>`;
  }).join(""));
  return `<details id="run${run.index}"><summary>${escape(run.name)} &nbsp; · &nbsp; ${escape(run.release.version)} <span>${number(m.fps)} FPS &nbsp; / &nbsp; ${number(m.low)} low</span></summary>
  <div class="panel"><p>${escape(run.id)} &nbsp; · &nbsp; ${escape(run.release.tag)} &nbsp; · &nbsp; Godot ${escape(meta.engine)} &nbsp; · &nbsp; ${meta.graphics.aa?meta.graphics.aa+"× MSAA":"AA off"} &nbsp; · &nbsp; ${meta.compositor?"Camera compositor present":"No camera compositor"}</p>
  <div class="pair">${legs.map(l=>chart(l,!!meta.foot.address)).join("")}</div>
  <p class="key"><b>Mean</b> and <strong>peak</strong> per time bin. The dashed line marks 4.17 ms. Peaks above 16.67 ms stop at the top line.</p>
  ${stats}<div class="pair"><div><h4>Frame timing</h4>${times}</div><div><h4>Activity on the same frames</h4>${flags}</div></div>
  <p>Per frame &nbsp; ${number(m.meanDraws,0)} visible draws &nbsp; · &nbsp; ${number(m.meanPrimitives/1e6,2)}M primitives &nbsp; · &nbsp; ${number(m.meanProperties)} active properties</p>
  <p>Over both legs &nbsp; ${m.pipelines} pipeline compilations &nbsp; · &nbsp; ${run.replies} city replies including setup</p>
  <h4>Street activity</h4>${people}
  <p>Moving and walking counts are means over samples. Guest and crew counts come from the closest live restaurant sample. CPU cores and memory refer to the game process during each leg.</p>
  </div></details>`;
}
function summary(run){
  const {overall:m}=run;
  const path=resolve(root,run.id===basename(root)&&existsSync(resolve(root,"frames.json"))?"":run.id,"street.png");
  const src=values.embed?"data:image/png;base64,"+readFileSync(path,"base64"):url(path);
  const photo=`<button class="thumb" aria-label="Inspect full-size capture"><img alt="${escape(run.name+" · "+run.release.version)}" src="${escape(src)}" width="96" height="54" loading="lazy"></button>`;
  const label=`<a href="#run${run.index}">${escape(run.name)}</a><small>${escape(run.release.version)}</small>`;
  const pctLabel=`<span class="share">${number(m.within240Pct)}%<i style="width:${number(m.within240Pct)}%"></i></span>`;
  return `<tr>${cells([photo,label,`<b>${number(m.fps)}</b>`,number(m.low),number(m.p99Ms,2),number(m.maxMs,2),pctLabel,number(m.timingMs.viewCPU?.mean,2),number(m.timingMs.viewGPU?.mean,2)])}</tr>`;
}
function section(group){
  const {meta,region}=group[0],foot=meta.foot.address;
  const route=foot?`On foot · ${escape(foot)}`:`Driving · ${meta.length} m each way at ${number(meta.speed*3.6)} km/h`;
  const location=({"us-gulf-coast":"Gulf Coast","jp-kanto":"Kantō"})[region]||region;
  const weather=meta.clock.weather??{};
  const names=new Set(group.map(r=>r.name));
  const missing=Object.keys(presets).filter(k=>!names.has(k));
  return `<section><h2>${escape(location)} <span>${route}</span></h2>
    <p>${escape(meta.gpu)} &nbsp; · &nbsp; ${escape(meta.clock.localTime??"")} local &nbsp; · &nbsp; Rain ${number(100*(weather.rain??0),0)}% &nbsp; · &nbsp; Cloud ${number(100*(weather.cloud??0),0)}%</p>
    ${table("View|Preset &amp; build|Avg FPS|1% low|P99 ms|Peak ms|≤4.17 ms|CPU ms|GPU ms",group.map(summary).join(""))}
    ${missing.length?`<p>No verified run for ${missing.join(", ")}.</p>`:""}
    <h3>Frame traces and activity</h3>${group.map(detail).join("")}</section>`;
}

const style=`
:root{--paper:#f4f2ea;--ink:#112f38;--teal:#006e64;--red:#bc4627;--line:#d7e1db;--muted:#4c6267}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font:16px/1.5 "Segoe UI",system-ui,sans-serif;font-variant-numeric:tabular-nums}
header{background:#102f38;color:white;border-bottom:5px solid #e4ad4c;padding:34px 0 30px}
.wrap,main{width:min(94%,1240px);margin:auto}
header b{color:#ffcc76;font-size:13px;letter-spacing:.12em;text-transform:uppercase}
h1,h2{font:700 clamp(26px,4vw,42px)/1.15 Georgia,serif;margin:8px 0}
h2{font-size:30px}h2 span{display:inline-block;color:var(--teal);font:600 17px "Segoe UI",sans-serif;margin-left:8px}
h3{font-size:18px;margin:26px 0 10px}h4{margin:14px 0 8px}h4 span,summary span{float:right;font-weight:500;font-size:14px}
p,figcaption,small{color:var(--muted);font-size:14px}p{margin:10px 0}
small{display:block;font-size:12px}header p{color:#daece8;font-size:16px}
section{margin:28px 0;background:white;border:1px solid var(--line);border-radius:14px;padding:clamp(12px,2.6vw,30px)}
a{color:var(--teal);font-weight:700;text-underline-offset:3px}
.wide{overflow:auto}table{border-collapse:collapse;width:100%;font-size:14px;white-space:nowrap}
th,td{text-align:right;padding:9px 10px;border-bottom:1px solid var(--line)}
th{background:#edf4ef;color:#375755;font-size:13px;font-weight:600}
th:first-child,td:first-child,section>.wide th:nth-child(2),section>.wide td:nth-child(2){text-align:left}
tbody tr:hover{background:#f7faf8}td b{font-size:19px;color:var(--teal)}
.share{display:inline-block;position:relative;min-width:72px;border-bottom:3px solid #dceae8}
.share i{position:absolute;left:0;bottom:-3px;height:3px;background:var(--teal)}
button,summary{cursor:pointer}button{border:0;font:inherit}
.thumb{display:block;padding:0;border-radius:5px;overflow:hidden;cursor:zoom-in}
img{display:block}details{border:1px solid var(--line);margin:7px 0;border-radius:7px;scroll-margin-top:12px}
summary{font-weight:600;padding:12px 16px;color:#14584e;background:#f0f6f2}
.panel{padding:2px 16px 12px}.pair{display:grid;grid-template-columns:1fr 1fr;gap:18px}.pair>*{min-width:0}
figure{margin:0}svg{width:100%;font-size:15px;display:block}
.grid,.budget{stroke:#d6dfdf;fill:none}.budget{stroke:#99502d;stroke-dasharray:4 5}
polyline{fill:none;stroke-width:2;stroke-linejoin:round}.avg{stroke:var(--teal)}.max{stroke:#d28054}
.key b{color:var(--teal)}.key strong{color:var(--red)}
dialog{border:0;background:#102f38;color:white;padding:12px;max-width:98vw;max-height:98vh}
dialog::backdrop{background:#001c24de}dialog button{background:white;color:var(--ink);border-radius:5px;padding:4px 12px;margin:0 0 10px 10px}
dialog div{max-width:94vw;max-height:82vh;overflow:auto}
dialog img{max-width:94vw;max-height:82vh;cursor:zoom-in}
dialog img.full{max-width:none;max-height:none;cursor:zoom-out}
@media(max-width:900px){.pair{grid-template-columns:1fr}summary span,h4 span,h2 span{display:block;float:none;margin:2px 0}}
@media print{header{background:white;color:var(--ink)}header p{color:var(--ink)}details{break-inside:avoid}.wide{overflow:visible}table{font-size:11px}td,th{padding:5px}}
`;
function controls(){
  const box=document.querySelector("dialog"),image=box.querySelector("img");
  for(const button of document.querySelectorAll(".thumb")){
    button.onclick=()=>{
      const source=button.querySelector("img");
      image.src=source.src;
      image.alt=source.alt;
      box.querySelector("span").textContent=source.alt;
      image.classList.remove("full");
      box.showModal();
    };
  }
  image.onclick=()=>image.classList.toggle("full");
  box.querySelector("button").onclick=()=>box.close();
  box.onclick=e=>{if(e.target===box)box.close();};
  function showRun(){
    const panel=document.getElementById(location.hash.slice(1));
    if(panel?.tagName==="DETAILS"){panel.open=true;panel.scrollIntoView();}
  }
  window.addEventListener("hashchange",showRun);
  showRun();
}
function html(trials,skipped){
  const groups=Object.groupBy(trials,r=>JSON.stringify([r.region,r.meta.foot,r.target,r.instant,r.meta.length,
    r.meta.speed,r.meta.gpu,r.meta.graphics.ink,r.meta.clock?.weather?.cloud,r.meta.clock?.weather?.rain]));
  return `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
  <title>Rush &amp; Revenue Online · Native 4K street performance</title><style>${style}</style>
  <header><div class="wrap"><b>Rush &amp; Revenue Online &nbsp; / &nbsp; ${trials.length} verified ${trials.length===1?"trial":"trials"}</b>
  <h1>Street performance at native 4K</h1><p>3840 × 2160 &nbsp; · &nbsp; Vulkan Forward+ &nbsp; · &nbsp; Uncapped &nbsp; · &nbsp; 240 FPS target &nbsp; / &nbsp; 4.17 ms per frame</p></div></header>
  <main><p>Choose an image for the full capture or a preset for the two timed legs. Each row covers one trial.</p>
  ${trials.some(r=>!r.overall.timingMs.viewGPU)?`<p><b>GPU timing unavailable for ${trials.filter(r=>!r.overall.timingMs.viewGPU).length} of ${trials.length} trials.</b> The renderer reported no positive GPU times for those trials.</p>`:""}
  ${Object.values(groups).map(section).join("")}
  <section><h2>Reading the results</h2>
  <p>The benchmark replays a route through the isolated game client against a local server. Driving follows a fixed path with traffic, pedestrians and restaurant service running. An address test holds position, then turns the camera once. Captures follow the timing window.</p>
  <p>Each preset keeps its material, lighting and antialiasing settings. Render scale is fixed at 100% with upscaling, frame generation, VSync and rim lighting off. Ultra RT is a settings selection. A street capture alone cannot establish whether hardware rays ran.</p>
  <p>Average FPS divides frames by elapsed time. The 1% low uses the slowest 1% of frame times, rounding the count up. P99 is the nearest-rank 99th percentile. Budget percentages use exactly 1/240 second. Frames over 8.33 and 16.67 ms miss 120 and 60 FPS respectively.</p>
  <p>CPU and GPU columns are mean timings for the city viewport. The callback intervals include waits. Renderer timestamps can arrive several frames late and overlap other work. Do not add them. A dash marks unavailable data.</p>
  <p>Property scans track focus changes, usually every 4 m. Queues show pending work. Each row compares frame times with and without its flag. Events can overlap and these associations do not establish the cause of a stall. Street counts are sampled approximately five times per second.</p>
  ${skipped.length?`<p>Excluded ${skipped.length} unverified or incomplete trials. See the JSON report for details.</p>`:""}</section>
  </main><dialog><span></span> &nbsp; · &nbsp; Click image to toggle actual pixels <button type="button">Close</button><div><img alt=""></div></dialog>
  <script>(${controls.toString()})()</script></html>`;
}
const trials=[],skipped=[];
for(const dir of discover(root)){
  try{trials.push(readTrial(dir));}
  catch(e){
    const reason=e.code==="ERR_ASSERTION"?e.message:e.code==="ENOENT"?"Incomplete run":"Unreadable trial data";
    const id=relative(root,dir)||basename(dir);
    skipped.push({id,reason});
    console.warn(`Excluded ${id} · ${reason}`);
  }
}
if(!trials.length){
  console.error("No verified native Vulkan 4K trials found.");
  process.exitCode=1;
}else{
  const order=Object.keys(presets);
  trials.sort((a,b)=>a.region.localeCompare(b.region)||order.indexOf(a.name)-order.indexOf(b.name)||a.id.localeCompare(b.id));
  for(const [index,r] of trials.entries()){
    r.index=index+1;
    const m=r.overall;
    console.log(`${r.id} · ${r.release.version} · ${number(m.fps)} FPS · ${number(m.low)} 1% low · ${number(m.within240Pct)}% in budget · GPU ${m.timingMs.viewGPU?number(m.timingMs.viewGPU.mean,2)+" ms":"unavailable"}`);
  }
  mkdirSync(dirname(output),{recursive:true});
  writeFileSync(output+".html",html(trials,skipped));
  writeFileSync(output+".json",JSON.stringify({targetFps:240,budgetMs:budget,trials,skipped},null,2)+"\n");
  console.log(`Report ${output}.{html,json}`);
}
