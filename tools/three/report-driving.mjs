// Each input directory represents one complete drive. Never pool different presets.
import {readFileSync} from "node:fs";
import {resolve,basename} from "node:path";
import assert from "node:assert/strict";

const mean=a=>a.reduce((sum,v)=>sum+v,0)/a.length;
const sorted=a=>a.slice().sort((a,b)=>a-b);
const percentile=(a,p)=>sorted(a)[Math.ceil(a.length*p)-1];
const round=v=>Number(v.toFixed(3));
const metrics=frames=>{
  const us=sorted(frames.map(f=>f.us)), count=us.length;
  const slow=us.slice(-Math.ceil(count*.01));
  const spans=frames.map(f=>f.span_ms).filter(v=>v>0);
  const results={
    count, seconds:mean(us)*count/1e6, fps:1e6/mean(us), low:1e6/mean(slow),
    p50:percentile(us,.5)/1000,p95:percentile(us,.95)/1000,p99:percentile(us,.99)/1000,max:us.at(-1)/1000,
    over240:us.filter(u=>u>1e6/240).length,over120:us.filter(u=>u>1e6/120).length,
    over60:us.filter(u=>u>1e6/60).length,
    gpu:mean(frames.map(f=>f.gpu_ms)),gpu99:percentile(frames.map(f=>f.gpu_ms),.99),
    ...(spans.length?{span:mean(spans),span99:percentile(spans,.99)}:{}),
    render:mean(frames.map(f=>f.render_ms)),
    street:mean(frames.map(f=>f.street_us))*.001,camera:mean(frames.map(f=>f.camera_us))*.001,
    draws:mean(frames.map(f=>f.draws)),primitives:mean(frames.map(f=>f.primitives)),
    streamPeak:Math.max(...frames.map(f=>f.stream_us))*.001,
    applyPeak:Math.max(...frames.map(f=>f.apply_us))*.001,
    pipelines:frames.at(-1).pipelines-frames[0].pipelines,
    slowStream:frames.filter(f=>f.us>=slow[0]&&(f.stream_us>=500||f.apply_us>=500)).length,
    slowFrames:frames.filter(f=>f.us>=slow[0]).length
  };
  return Object.fromEntries(Object.entries(results).map(([k,v])=>[k,round(v)]));
};
function read(dir){
  const {smoke,preset,quality:q,chunks,gpu,end,columns,frames,meta}=JSON.parse(readFileSync(resolve(dir,"drive.json"),"utf8"));
  assert(!smoke&&gpu&&q.fps===0&&!q.vsync&&!q.frame_gen&&!q.rim,dir+": uncapped rendering required");
  assert(args.includes("--allow-scaled")||(!q.dlss&&!q.fsr),dir+": unexpected upscaler");
  if(preset==="Ultra RT")assert(meta?.rt_mask===5&&q.lighting===4&&q.reflections===3,dir+": Ultra RT fallback");
  assert(chunks===3&&end.driving&&end.automatic&&end.visible,dir+": invalid route");
  const rows=frames.map(row=>Object.fromEntries(columns.map((k,i)=>[k,row[i]])));
  assert(rows.length>=100&&rows[0].distance<1&&rows.at(-1).distance>=500&&rows.at(-1).distance<501,dir+": incomplete data");
  assert(rows.every(f=>f.cars===12&&f.walkers===14&&f.us>0),dir+": invalid population or timing");
  assert(rows.some(f=>f.gpu_ms>0&&f.draws>0),dir+": no GPU samples");
  const sectors=[];
  for(const [from,to] of [[0,140],[140,270],[270,420],[420,501]]){
    sectors.push({from,...metrics(rows.filter(f=>f.distance>=from&&f.distance<to))});
  }
  const worst=rows.slice().sort((a,b)=>b.us-a.us).slice(0,6).map(f=>
    [f.us,round(f.distance),f.stream_us,f.apply_us,round(f.gpu_ms)]);
  return {dir:basename(dir),adapter:gpu,preset,quality:q,meta,size:end.resolution.join("x"),...metrics(rows),sectors,worst};
}
const args=process.argv.slice(2);
const results=args.filter(arg=>!arg.startsWith("--")).map(read);
if(args.includes("--json"))console.log(JSON.stringify(results,null,2));
else {
  const columns=["dir","size","count","seconds","fps","low","p99","max","over240","gpu","render","street","draws","primitives","streamPeak","applyPeak","slowStream","slowFrames","span","span99"];
  console.log(columns.join("\t"));
  for(const row of results)console.log(columns.map(k=>row[k]).join("\t"));
}
