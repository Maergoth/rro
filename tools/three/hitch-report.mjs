// Read the local rolling logs after a shift. Clock overlap only applies on
// the same machine. Never forward the raw rows or add timers nested in others.
import {readFileSync} from "node:fs";
import {dirname,join,resolve} from "node:path";
import {parseArgs} from "node:util";

function readLogs(path,valid){
  let skipped=0;
  const events=[];
  for(const file of [path+".1",path]){
    let body;
    try{body=readFileSync(file,"utf8");}
    catch(error){if(error.code==="ENOENT")continue;throw error;}
    for(const line of body.split(/\r?\n/)){
      if(!line.trim())continue;
      try{
        const row=JSON.parse(line);
        if(valid(row)){events.push(row);continue;}
      }catch{/* The writer might still be appending the final row. */}
      skipped++;
    }
  }
  return {events,skipped};
}

const positive=n=>Number.isFinite(n) && n>=0;
const stamp=n=>positive(n) && n<8.64e15;
const fmt=n=>positive(n)?n.toFixed(1):"—";
const utc=n=>new Date(n).toISOString();
const longest=(ms,limit=2)=>Object.entries(ms??{}).filter(([,n])=>positive(n))
  .sort((a,b)=>b[1]-a[1]).slice(0,limit).filter(([,n],i)=>i<2 || n>=1)
  .map(([k,n])=>k+" "+fmt(n)).join(", ")||"—";

export function actionReport(path,since=-Infinity,until=Infinity){
  const log=readLogs(path,r=>stamp(r?.utc_ms)&&positive(r.total_ms)&&positive(r.queue_ms)&&positive(r.reply_ms));
  const rows=log.events.filter(r=>r.utc_ms>=since&&r.utc_ms<=until);
  if(!rows.length)return "";
  const pct=(key,q)=>{
    const values=rows.map(r=>r[key]).filter(positive).sort((a,b)=>a-b);
    return fmt(values[Math.ceil(q*values.length)-1]);
  };
  const dropped=rows.reduce((n,r)=>n+(positive(r.additional_replies)?r.additional_replies:0),0);
  const worst=rows.reduce((a,b)=>a.total_ms>=b.total_ms?a:b);
  return [
    "Action replies · "+rows.length+" recorded · "+rows.filter(r=>r.rejected).length+" rejected · "+
      rows.filter(r=>r.total_ms>1150).length+" above 1150 ms · "+dropped+" suppressed · "+log.skipped+" unreadable",
    "Click to reply · median "+pct("total_ms",.5)+" · p95 "+pct("total_ms",.95)+" · server timing on "+
      rows.filter(r=>positive(r.server_ms)).length+" replies",
    "Slowest "+utc(worst.utc_ms)+" · total "+fmt(worst.total_ms)+" · client queue "+fmt(worst.queue_ms)+
      " · server "+fmt(worst.server_ms)+" · transport and polling "+fmt(worst.transit_and_poll_ms)
  ].join("\n");
}

function capacityReport(path,since,until){
  const {events,skipped}=readLogs(path,r=>r?.event==="server.capacity" && stamp(Date.parse(r.at)) && positive(r.loopMaxMs));
  // A capacity row timestamps the end of a window. It cannot pinpoint a
  // particular client frame or identify the exact time of the worst delay.
  const windows=events.filter(r=>Date.parse(r.at)>=since && Date.parse(r.at)<=until);
  if(!windows.length)return [];
  const slow=windows.filter(r=>r.loopMaxMs>=40).sort((a,b)=>b.loopMaxMs-a.loopMaxMs);
  const lines=["\nEvent loop · "+slow.length+" of "+windows.length+" windows reached 40 ms · "+skipped+" unreadable rows"];
  if(!slow.length)return lines;
  lines.push("Worst windows · timestamps mark the window end · nearby work may fall outside the stall");
  for(const r of slow.slice(0,3)){
    const jobs={tick:r.tick?.maxMs,rooms:r.rooms?.slice?.maxMs,inputs:r.inputBatchMs?.maxMs,http:r.http?.maxMs};
    for(const k of ["capture","slice","looks","admission"])jobs[k]=r.publication?.[k]?.maxMs;
    lines.push(utc(Date.parse(r.at))+"  peak "+r.loopMaxMs.toFixed(2)+" · p99 "+fmt(r.loopP99Ms)+" · "+longest(jobs,3));
    if(r.http?.samples>0){
      const counts=Object.entries(r.http.families??{}).filter(([,v])=>positive(v?.samples))
        .sort(([,a],[,b])=>b.samples-a.samples).slice(0,3).map(([name,v])=>name+" × "+v.samples+" (max "+fmt(v.maxMs)+")");
      lines.push("  HTTP requests "+r.http.samples+(counts.length?" · "+counts.join(", "):""));
    }
    if(Array.isArray(r.beforeLoopPeak)){
      const trail=r.beforeLoopPeak.filter(j=>positive(j?.durationMs) && positive(j.endedBeforeObservationMs))
        .slice(-5).map(j=>j.job+" "+fmt(j.durationMs)+" ("+fmt(j.endedBeforeObservationMs)+" ms before)");
      if(trail.length)lines.push("  Before observation · "+trail.join(", "));
    }
  }
  return lines;
}

export function report({client,server,actions=join(dirname(client),"action-latency.jsonl"),
  capacity=join(dirname(server),"server-capacity.jsonl"),since=-Infinity,until=Infinity}){
  const frames=readLogs(client,r=>stamp(r?.utc_ms) && positive(r.frame_ms));
  const ticks=readLogs(server,r=>stamp(r?.startMs) && positive(r.durationMs));
  const recorded=frames.events.filter(f=>f.utc_ms>=since && f.utc_ms<=until);
  const focused=recorded.filter(f=>f.focused!==false).sort((a,b)=>b.frame_ms-a.frame_ms);
  const work=ticks.events.filter(t=>t.startMs+t.durationMs>=since && t.startMs<=until).sort((a,b)=>a.startMs-b.startMs);
  // Query the most recent interval that started before the end. Server timing
  // spans are synchronous and never overlap one another.
  function match(from,to){
    let lo=0,hi=work.length;
    while(lo<hi){
      const mid=(lo+hi)>>>1;
      if(work[mid].startMs<=to)lo=mid+1;
      else hi=mid;
    }
    const t=work[lo-1];
    return t && t.startMs+t.durationMs>=from?t:undefined;
  }
  const overlaps=focused.map(f=>match(f.utc_ms-f.frame_ms,f.utc_ms));
  const count=(rows,key)=>rows.reduce((n,r)=>n+(positive(r[key])?r[key]:0),0);
  const lines=[
    "Slow samples in retained logs · milliseconds · UTC",
    focused.length+" focused frames, "+(recorded.length-focused.length)+" unfocused, "+work.length+" server events",
    "Focused frames overlapping recorded server work · "+overlaps.filter(Boolean).length+". Overlap alone cannot establish cause.",
    "Suppressed samples · frames "+count(recorded,"additional_frames")+" · server "+count(work,"suppressed")+
      " · unreadable rows "+(frames.skipped+ticks.skipped)
  ];
  if(!recorded.length)lines.push("No matching client samples in "+client);
  if(!work.length)lines.push("No matching server samples in "+server);
  const responses=actionReport(actions,since,until);
  if(responses)lines.push("\n"+responses);
  lines.push(...capacityReport(capacity,since,until));
  const traced=focused.filter(f=>positive(f.scene?.draw_span_ms));
  if(traced.length){
    const longestPhase={before_draw_ms:0,draw_span_ms:0,after_draw_ms:0};
    for(const {scene} of traced){
      const phase=Object.keys(longestPhase).reduce((a,b)=>scene[a]>=scene[b]?a:b);
      longestPhase[phase]++;
    }
    lines.push("Longest interval on timed frames · before draw "+longestPhase.before_draw_ms+
      " · draw "+longestPhase.draw_span_ms+" · after draw "+longestPhase.after_draw_ms+
      " · frames with compilation "+traced.filter(f=>f.scene.pipeline_compilations>0).length,
      "After draw includes frame pacing, input and physics. GPU readings may be delayed.");
  }
  if(focused.length)lines.push("\nLongest focused frames · latest viewport CPU/GPU times may lag");
  for(const [i,f] of focused.slice(0,10).entries()){
    const scene=f.scene??{},applied=f.calls?.snapshot_total>0;
    const source=applied && stamp(scene.server_ms)?match(scene.server_ms,scene.server_ms):undefined;
    const street=scene.zone==="street";
    const population=street?"street · "+scene.blocks+" blocks ("+scene.pending_blocks+" pending), "+
      scene.cars+" cars, "+scene.pedestrians+" pedestrians":(scene.guest_actors??"—")+" guests";
    const detail=street?(scene.last_chunk_roundtrip_ms>0?" · last chunk round trip "+fmt(scene.last_chunk_roundtrip_ms):""):
      applied?" · update "+fmt(f.stages_ms?.snapshot_total)+" · source event "+
      (source?utc(source.startMs):"—")+" · queued "+(scene.packet_backlog??"—"):" · no update applied";
    lines.push(utc(f.utc_ms)+"  "+fmt(f.frame_ms)+" vs "+fmt(f.baseline_ms)+" · "+population+
      " · "+(f.draw_calls??"—")+" draws · CPU/GPU "+fmt(scene.render_cpu_ms)+"/"+fmt(scene.render_gpu_ms),
      "  "+longest(f.stages_ms,5)+detail+" · concurrent server "+(overlaps[i]?utc(overlaps[i].startMs):"—"));
    if(positive(scene.draw_span_ms)){
      const build=/^(local|\d+\.\d+)$/.test(f.build)?f.build:"unknown";
      const neighbors=values=>Array.isArray(values)?values.filter(positive).slice(0,3).map(fmt).join(", "):"";
      lines.push("  Build "+build+" · frame "+(positive(f.frame)?f.frame:"—")+
        " · before/draw/after "+[scene.before_draw_ms,scene.draw_span_ms,scene.after_draw_ms].map(fmt).join("/")+
        " · compiled "+(positive(scene.pipeline_compilations)?scene.pipeline_compilations:"—")+
        " · neighbors ["+neighbors(f.previous_ms)+"] ["+neighbors(f.next_ms)+"]"+
        (positive(scene.snapshot_sequence)?" · snapshot "+scene.snapshot_sequence:""));
    }
  }
  if(work.length)lines.push("\nLargest server delays · work and lateness shown separately");
  const delay=t=>Math.max(t.durationMs,t.lateMs||0);
  for(const t of work.sort((a,b)=>delay(b)-delay(a)).slice(0,10)){
    lines.push(utc(t.startMs)+"  work "+fmt(t.durationMs)+" · late "+fmt(t.lateMs)+" · "+
      (t.maxGuests??"—")+" guests · "+longest(t.ms)+
      (positive(t.inputCount) && t.inputCount>0?" · inputs "+t.inputCount+" · longest "+fmt(t.maxInputMs):""));
  }
  return lines.join("\n");
}

if(process.argv[1] && resolve(process.argv[1])===import.meta.filename){
  const {values}=parseArgs({options:{
    client:{type:"string",default:join(process.env.APPDATA??".","Godot","app_userdata","Rush & Revenue Online","logs","frame-hitches.jsonl")},
    server:{type:"string",default:join("run","logs","server-hitches.jsonl")},
    capacity:{type:"string"},
    actions:{type:"string"},
    since:{type:"string"},until:{type:"string"}
  }});
  const since=values.since===undefined?undefined:Date.parse(values.since);
  const until=values.until===undefined?undefined:Date.parse(values.until);
  if(Number.isNaN(since))throw new Error("Supply --since with an ISO timestamp, including the time zone.");
  if(Number.isNaN(until))throw new Error("Supply --until with an ISO timestamp, including the time zone.");
  if(until<since)throw new Error("--until must be at or after --since.");
  console.log(report({...values,since,until}));
}
