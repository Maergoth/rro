const $ = id=>document.getElementById(id);
const groups = [...new Set(rows.map(r=>r.group))];
const sectionRows=groups.map(name=>rows.map((r,i)=>r.group===name?i:-1).filter(i=>i>=0));
const promptsByPath=new Map(rows.map(row=>[row.path,row]));
const sessions=new Map();
const filtered=new WeakMap();
function processed(clip){
  if(!filtered.has(clip))filtered.set(clip,lightCleanup(clip.bytes));
  return filtered.get(clip);
}
let db, current, at=0, expanded=0, busy=true, recording=false, capture=[], frames=0, peak=0;
let graph, activeAudio, playbackURL, history, meter=[], stored=true;
let onlyMissing=false;
const clips=()=>current.clips;
const line=()=>rows[at];
const saved=()=>clips().get(line().path);
const pad=n=>String(n).padStart(2,'0');
const elapsed=ms=>pad(Math.floor(ms/60000))+':'+pad(Math.floor(ms/1000)%60)+'.'+Math.floor(ms/100)%10;
const say=msg=>$('status').textContent=msg;
const node=(tag,text,css)=>{
  const n=document.createElement(tag); n.textContent=text; n.className=css||''; return n;
};
function download(blob,name){
  const a=document.createElement('a'), url=URL.createObjectURL(blob);
  a.href=url;a.download=name;document.body.append(a);a.click();a.remove();
  setTimeout(()=>URL.revokeObjectURL(url),60000);
}
function renderList(scroll=false){
  const box=$('list'), top=box.scrollTop, query=$('filter').value.trim().toLowerCase();
  box.replaceChildren();
  let here;
  groups.forEach((group,g)=>{
    const all=sectionRows[g],hits=all.filter(i=>(!onlyMissing||!clips().has(rows[i].path)) &&
      (!query||rows[i].text.toLowerCase().includes(query)||group.toLowerCase().includes(query)));
    if(!hits.length)return;
    const show=!!query||expanded===g;
    const b=node('button','','section');
    b.innerHTML='<svg><use href="#right"/></svg>';
    b.append(group,node('span',all.filter(i=>clips().has(rows[i].path)).length+' / '+all.length));
    b.setAttribute('aria-expanded',show);
    b.onclick=()=>{
      expanded=expanded===g&&!query?-1:g;$('filter').value='';renderList();
      if(expanded===g)box.scrollTop=box.querySelector('.section[aria-expanded=true]').offsetTop-box.children[0].offsetTop;
    };
    box.append(b);
    if(show)for(const i of hits){
      const r=rows[i],done=clips().has(r.path);
      const button=node('button','','lineRow'+(done?' done':''));
      button.append(node('small',String(i+1).padStart(3,'0')),r.text+(r.count>1?' · '+r.take:''),node('i',''));
      button.setAttribute('aria-label',r.text+' '+r.take+(done?', recorded':''));
      if(i===at){button.setAttribute('aria-current','true');here=button}
      button.onclick=()=>go(i);
      box.append(button);
    }
  });
  if(!box.children.length)box.append(node('p',onlyMissing&&clips().size===rows.length?'All lines recorded.':'No matches','empty'));
  box.scrollTop=top;
  if(scroll && here){
    const delta=here.getBoundingClientRect().top-box.getBoundingClientRect().top;
    if(delta<16||delta>box.clientHeight-60)box.scrollTop+=delta-box.clientHeight*.35;
  }
}
function adjacent(step){
  for(let i=at+step;i>=0 && i<rows.length;i+=step){
    if(!onlyMissing||!clips().has(rows[i].path))return i;
  }
  return -1;
}
function filterMissing(value){
  onlyMissing=value;
  $('filter').value='';
  if(value && saved() && clips().size<rows.length)nextMissing();
  else render(true);
}
function paintControls(){
  const locked=busy||recording;
  for(const id of ['guide','session','testOrder','csv','restore','device','off','filter','allReads','gapsOnly','missing','next','prev','advance','cleanup'])$(id).disabled=locked;
  $('list').inert=locked;
  $('prev').disabled=locked||adjacent(-1)<0;
  $('next').disabled=locked||adjacent(1)<0;
  $('missing').disabled=locked||clips().size===rows.length;
  $('export').disabled=locked||!clips().size;
  $('record').disabled=busy;
  $('play').disabled=locked||!saved();
  $('play').querySelector('span').textContent=activeAudio?'Stop':'Play';
  $('action').textContent=recording?'Stop':busy?'Wait…':saved()?'Retake':'Record';
  $('record').classList.toggle('on',recording);
  $('off').hidden=!graph;
  $('undo').hidden=locked||!history||history.path!==line().path;
  $('state').textContent=recording?'Recording':activeAudio?'Playing':saved()?'Recorded':'Unrecorded';
  $('state').className='chip'+(recording?' live':saved()?' ready':'');
  $('duration').textContent=elapsed(saved()?.ms||0);
  $('name').textContent=current.actor.trim().slice(0,18)||'Session';
  $('storage').textContent=stored?'Saved in this browser · Audio stays local':'Temporary session · Export a ZIP before closing';
  $('storage').style.color=stored?'':'#9b3b1b';
}
function render(scroll=false){
  const r=line();
  $('bar').max=rows.length;$('bar').value=clips().size;
  $('progress').textContent=clips().size+' / '+rows.length;
  $('allReads').setAttribute('aria-pressed',!onlyMissing);
  $('gapsOnly').setAttribute('aria-pressed',onlyMissing);
  $('gapCount').textContent=rows.length-clips().size;
  $('section').textContent=String(at+1).padStart(3,'0')+'   /   '+r.group;
  $('role').textContent=r.role+(r.count>1?' · Version '+r.take+' of '+r.count:'');
  $('read').textContent=r.text;
  $('before').textContent=r.before;
  $('after').textContent=r.after;
  $('read').className=r.text.length>20?'long':'';
  $('note').textContent=r.note;
  const next=rows[adjacent(1)];
  $('upcoming').textContent=next?'Up next · '+next.text:onlyMissing?'':'Last line';
  renderList(scroll);paintControls();draw();
}
function go(i){
  if(busy||recording||i<0||i>=rows.length)return;
  stopPlay();at=i;expanded=groups.indexOf(line().group);say('');
  if(saved())onlyMissing=false;
  if($('filter').value && document.activeElement!==$('filter'))$('filter').value='';
  render(true);
}
function nextMissing(){
  for(let i=1;i<=rows.length;i++){
    const j=(at+i)%rows.length;
    if(!clips().has(rows[j].path)){go(j);return}
  }
}
function newSession(actor='',takes=new Map(),cleanup=true){
  const uid=Date.now()+'-'+Math.random().toString(36).slice(2);
  sessions.set(uid,{uid,actor,clips:takes,cleanup});
  return uid;
}
function openDatabase(){
  return new Promise((resolve,reject)=>{
    const request=indexedDB.open('RRO-voice-studio-v1',1);
    request.onupgradeneeded=()=>{
      for(const store of ['sessions','takes','prefs'])request.result.createObjectStore(store);
    };
    request.onsuccess=()=>resolve(request.result);
    request.onerror=request.onblocked=()=>reject(request.error);
  });
}
function offDisk(){
  stored=false; db?.close(); db=null;
}
function save(keys=[]){
  if(!db)return;
  try{
    const tx=db.transaction(['sessions','takes','prefs'],'readwrite');
    const {uid,actor,cleanup,wavExport}=current;
    tx.objectStore('sessions').put({uid,actor,cleanup,wavExport},uid);
    tx.objectStore('prefs').put(uid,'last');
    const store=tx.objectStore('takes');
    for(const path of keys){
      const key=[uid,path];
      if(clips().has(path)) store.put({...clips().get(path),text:promptsByPath.get(path).text},key);
      else store.delete(key);
    }
    tx.onabort=()=>{offDisk();paintControls();say('Local save failed. Export a backup now.')};
  }catch{offDisk()}
}
function loadFrom(store,method,...args){
  return new Promise((resolve,reject)=>{
    const req=db.transaction(store).objectStore(store)[method](...args);
    req.onsuccess=()=>resolve(req.result);req.onerror=()=>reject(req.error);
  });
}
async function switchTo(uid){
  busy=true;stopPlay();disconnect();
  if(current)paintControls();
  const target=sessions.get(uid);
  try{if(!target.clips){
    const range=IDBKeyRange.bound([uid,''],[uid,'\uffff']);
    const [values,keys]=await Promise.all([loadFrom('takes','getAll',range),loadFrom('takes','getAllKeys',range)]);
    const loaded=new Map();
    // Keep the original database and keys. Retired takes remain on disk,
    // outside the current script's progress count and customer export.
    keys.forEach((key,i)=>{
      const prompt=promptsByPath.get(key[1]);
      if(prompt && prompt.text===values[i].text)loaded.set(key[1],values[i]);
    });
    target.clips=loaded;
  }}catch(err){
    if(!current)throw err;
    busy=false;paintControls();$('settings').close();
    say('Could not load that session. Your current takes are still here. Export a backup.');
    return;
  }
  current=target;history=null;busy=false;meter=[];
  current.cleanup??=true;$('cleanup').value=current.cleanup?'light':'off';
  $('format').value=current.wavExport?'wav':'compact';formatHint();
  onlyMissing=false;$('filter').value='';$('actor').value=current.actor;
  save();go(Math.max(0,rows.findIndex(r=>!clips().has(r.path))));
}
function showSessions(){
  $('sessions').replaceChildren();
  [...sessions.values()].forEach((s,i)=>$('sessions').add(new Option((i+1)+' · '+(s.actor.trim()||'Unnamed voice'),s.uid,false,s===current)));
}
function formatHint(){
  $('formatHint').textContent=current.wavExport?
    'Larger ZIP. Light includes separate cleaned and original recordings.':
    'Smaller ZIP. Keeps every original at full quality and saves your noise reduction setting.';
}
function disconnect(){
  if(!graph)return;
  const {context,stream,processor,url}=graph;
  graph=null;processor.disconnect();stream.getTracks().forEach(track=>track.stop());
  context.close().catch(()=>{});if(url)URL.revokeObjectURL(url);
  meter=[];draw();
}
async function devices(){
  try{
    const inputs=(await navigator.mediaDevices.enumerateDevices()).filter(d=>d.kind==='audioinput'&&d.deviceId&&d.deviceId!=='default');
    const old=$('device').value;
    $('device').options.length=1;
    inputs.forEach((d,i)=>$('device').add(new Option(d.label||'Mic '+(i+1),d.deviceId)));
    if(inputs.some(d=>d.deviceId===old))$('device').value=old;
  }catch{}
}
function samples(data){
  let high=0;
  for(let i=0;i<data.length;i++)high=Math.max(high,Math.abs(data[i]));
  meter.push(high);if(meter.length>160)meter.shift();
  if(recording){
    capture.push(data);frames+=data.length;peak=Math.max(peak,high);
    if(frames>=graph.context.sampleRate*7.75)stopRecord(true);
  }
}
async function connect(){
  if(graph?.context.state==='running'&&graph.stream.active)return;
  disconnect();
  if(!navigator.mediaDevices?.getUserMedia||!window.AudioContext)throw Error('Open the downloaded file directly in desktop Chrome or Edge for microphone access.');
  const id=$('device').value, settings={channelCount:1,autoGainControl:false,noiseSuppression:false,echoCancellation:false};
  if(id)settings.deviceId={exact:id};
  const context=new AudioContext({latencyHint:'interactive',sampleRate:48000});
  let stream,processor,url;
  try{
    await context.resume();
    stream=await navigator.mediaDevices.getUserMedia({audio:settings});
    const source=context.createMediaStreamSource(stream), silent=context.createGain();
    silent.gain.value=0;
    // The worklet sends blocks of ~21 ms, so a busy main thread cannot punch holes in words.
    if(context.audioWorklet){
      const worklet='class Input extends AudioWorkletProcessor { constructor(){super();this.block=new Float32Array(1024);this.n=0} process(inputs){const data=inputs[0][0];if(data)for(const s of data){this.block[this.n++]=s;if(this.n===1024){this.port.postMessage(this.block);this.n=0}}return true}} registerProcessor("voice-input",Input);';
      url=URL.createObjectURL(new Blob([worklet],{type:'text/javascript'}));
      try{
        await context.audioWorklet.addModule(url);
        processor=new AudioWorkletNode(context,'voice-input',{channelCount:1,channelCountMode:'explicit'});
        processor.port.onmessage=ev=>{if(graph?.context===context)samples(ev.data)};
      }catch{ /* Local-file policies can prevent worklet imports. */ }
    }
    if(!processor){
      processor=context.createScriptProcessor(1024,1,1);
      processor.onaudioprocess=ev=>{if(graph?.context===context)samples(ev.inputBuffer.getChannelData(0).slice())};
    }
    source.connect(processor).connect(silent).connect(context.destination);
    graph={context,stream,source,processor,url};
    stream.getAudioTracks()[0].onended=()=>{
      if(graph?.context!==context)return;
      recording=false;capture=[];disconnect();paintControls();
      say('Microphone disconnected. Try this line again.');
    };
    await devices();
  }catch(error){
    stream?.getTracks().forEach(t=>t.stop());context.close().catch(()=>{});
    if(url)URL.revokeObjectURL(url);
    throw error;
  }
}
async function toggleRecord(){
  if(busy)return;
  if(recording){stopRecord(false);return}
  stopPlay();busy=true;say(graph?'':'Allow microphone access, then wait for Recording.');paintControls();
  try{
    await connect();capture=[];frames=0;peak=0;meter=[];recording=true;say('');
  }catch(err){
    say(({NotAllowedError:'Microphone access was denied. Allow it in the browser, then try again.',NotFoundError:'No microphone found. Connect one and try again.',NotReadableError:'Microphone unavailable. Close other recording apps and retry.'})[err.name]||err.message);
  }finally{busy=false;paintControls()}
}
function stopRecord(limit){
  if(!recording)return;
  recording=false;
  const rate=graph.context.sampleRate, ms=Math.round(frames*1000/rate),path=line().path;
  const pcm=new Float32Array(frames);
  let pos=0,hot=0,power=0;
  for(const block of capture){
    pcm.set(block,pos);pos+=block.length;
    for(const n of block){if(Math.abs(n)>=.999)hot++;power+=n*n}
  }
  capture=[];
  if(ms<180 || peak<.003 || Math.sqrt(power/frames)<.0008){
    say(ms<180?'Take too short. Wait for Recording before you speak.':'Too quiet to save. Check your microphone and try again.');
    paintControls();draw();return;
  }
  history={path,clip:saved()};
  clips().set(path,{bytes:wave(pcm,rate),ms});
  current.dirty=true;save([path]);render();
  if(limit)say('Length limit reached. Listen for a cut-off ending before moving on.');
  else if(hot>=6)say('Possible clipping. Lower your microphone level and listen back.');
  else if(peak<.035)say('Quiet take. Listen back and check the microphone level.');
  else if(clips().size===rows.length)say('All reads are recorded. Export your ZIP and send it to the producer.');
  else if($('advance').checked)nextMissing();
  else say('');
}
function stopPlay(){
  if(activeAudio){
    activeAudio.pause();activeAudio.onended=null;activeAudio=null;
    URL.revokeObjectURL(playbackURL);paintControls();draw();
  }
}
function play(){
  if(busy||recording||!saved())return;
  if(activeAudio){stopPlay();return}
  playbackURL=URL.createObjectURL(new Blob([current.cleanup?processed(saved()):saved().bytes],{type:'audio/wav'}));
  activeAudio=new Audio(playbackURL);activeAudio.onended=stopPlay;
  activeAudio.play().catch(()=>{stopPlay();say('Playback failed. Check the selected audio output.')});
  paintControls();
}
function draw(){
  const canvas=$('wave'),ctx=canvas.getContext('2d');
  const w=canvas.clientWidth,h=canvas.clientHeight,dpr=Math.min(2,window.devicePixelRatio||1);
  if(!w||!h)return;
  if(canvas.width!==Math.round(w*dpr)||canvas.height!==Math.round(h*dpr)){
    canvas.width=Math.round(w*dpr);canvas.height=Math.round(h*dpr);
  }
  ctx.setTransform(dpr,0,0,dpr,0,0);ctx.clearRect(0,0,w,h);
  const cols=Math.max(1,Math.floor((w-24)/4));
  const clip=!recording&&saved(), wav=clip&&(current.cleanup?processed(clip):clip.bytes);
  const pcm=wav?new DataView(wav.buffer,wav.byteOffset+44,wav.length-44):null;
  const played=activeAudio?activeAudio.currentTime*1000/clip.ms:0;
  if(recording||activeAudio)$('duration').textContent=elapsed(recording?frames*1000/graph.context.sampleRate:activeAudio.currentTime*1000);
  for(let i=0;i<cols;i++){
    let level=0;
    if(pcm){
      const count=pcm.byteLength/2;
      for(let j=Math.floor(i*count/cols);j<Math.floor((i+1)*count/cols);j+=3)
        level=Math.max(level,Math.abs(pcm.getInt16(j*2,true)/32768));
    }else level=meter[meter.length-cols+i]||0;
    const length=Math.max(2,Math.round((h-10)*Math.sqrt(level)));
    ctx.fillStyle=level>.99?'#ff6447':i/cols<played?'#fff4d7':length===2?'#578379':recording?'#ff996f':'#8fe5bf';
    ctx.fillRect(12+i*4,(h-length)/2,2,length);
  }
}
$('filter').oninput=()=>renderList();
$('allReads').onclick=()=>filterMissing(false);
$('gapsOnly').onclick=()=>filterMissing(true);
$('prev').onclick=()=>go(adjacent(-1));$('next').onclick=()=>go(adjacent(1));$('missing').onclick=nextMissing;
$('record').onclick=toggleRecord;$('play').onclick=play;
$('advance').onchange=()=>$('record').focus({preventScroll:true});
$('cleanup').onchange=()=>{
  const replay=!!activeAudio;stopPlay();
  current.cleanup=$('cleanup').value==='light';save();draw();
  say(current.cleanup?'Light cleanup for all reads. Originals preserved.':'Original audio for all reads. No cleanup.');
  if(replay)play();
  $('record').focus({preventScroll:true});
};
$('off').onclick=$('device').onchange=()=>{disconnect();paintControls();say('')};
$('undo').onclick=()=>{
  const {path,clip}=history;
  stopPlay();if(clip)clips().set(path,clip);else clips().delete(path);
  history=null;current.dirty=true;save([path]);render();say('Last recording undone.');
};
$('guide').onclick=()=>{$('help').showModal()};
$('session').onclick=()=>{showSessions();$('settings').showModal()};
$('actor').oninput=()=>{current.actor=$('actor').value;save();paintControls();showSessions()};
$('format').onchange=()=>{current.wavExport=$('format').value==='wav';formatHint();save()};
$('new').onclick=async()=>{await switchTo(newSession());showSessions();$('actor').focus()};
$('sessions').onchange=async()=>{await switchTo($('sessions').value);showSessions()};
for(const b of document.querySelectorAll('[data-close]'))b.onclick=()=>b.closest('dialog').close();
$('csv').onclick=()=>download(new Blob([scriptCsv(rows,!current.wavExport)],{type:'text/csv;charset=utf-8'}),'RRO-Voice-Script.csv');
const fileSize=bytes=>bytes<1000000?Math.ceil(bytes/1000)+' KB':(bytes/1000000).toFixed(1)+' MB';
$('export').onclick=async()=>{
  stopPlay();busy=true;paintControls();
  const actor=current.actor.trim(),label=actor.replace(/[^a-z0-9_-]+/ig,'-').slice(0,40)||'Guest';
  const count=clips().size,compact=!current.wavExport;
  const progress=done=>{
    say((compact?'Compressing':'Preparing')+' audio · '+done+' of '+count);
    return new Promise(resolve=>setTimeout(resolve,0));
  };
  try{
    let zip;
    if(compact){
      zip=await compactZip(rows,actor,clips(),current.cleanup,progress);
    }else{
      const cleaned=current.cleanup?new Map():null;
      if(cleaned)for(const [path,clip] of clips()){
        if(cleaned.size%10===0)await progress(cleaned.size);
        cleaned.set(path,processed(clip));
      }
      zip=sessionZip(rows,actor,clips(),cleaned);
    }
    download(zip,'RRO-'+label+'-'+count+'-reads-'+(compact?'compact':'wav')+'.zip');
    current.dirty=false;
    say((compact?'Compact':'WAV')+' ZIP · '+fileSize(zip.size)+' · '+count+' of '+rows.length+' reads. Check your downloads before closing.');
  }catch{say('Your takes are still here. Try '+(compact?'WAV':'Compact')+' under Session → ZIP format and export again.')}
  finally{busy=false;paintControls()}
};
$('restore').onclick=()=>$('upload').click();
$('upload').onchange=async()=>{
  const file=$('upload').files[0];$('upload').value='';if(!file)return;
  busy=true;stopPlay();paintControls();
  try{
    if(file.size>768*1024**2)throw Error('This ZIP exceeds the session size limit.');
    say('Checking your backup · '+fileSize(file.size));
    const restored=restoreZip(rows,await file.arrayBuffer());
    await switchTo(newSession(restored.actor,restored.clips,restored.cleanup));save([...clips().keys()]);
    say('Backup opened in a new session with '+clips().size+' guest reads.'+
      (restored.skipped?' Retired takes remain in the original ZIP.':' Your previous session is unchanged.'));
  }catch(err){say('Could not open backup. '+err.message)}
  finally{busy=false;paintControls()}
};
window.addEventListener('keydown',e=>{
  if(e.ctrlKey||e.altKey||e.metaKey||e.target.matches('input,select,textarea')||document.querySelector('dialog[open]'))return;
  const action={Space:toggleRecord,KeyP:play,ArrowRight:()=>go(adjacent(1)),ArrowLeft:()=>go(adjacent(-1))}[e.code];
  if(action){e.preventDefault();if(!e.repeat)action()}
});
window.addEventListener('resize',draw);
window.addEventListener('pagehide',disconnect);
window.addEventListener('beforeunload',e=>{if(recording||(!stored&&[...sessions.values()].some(s=>s.dirty))){e.preventDefault();e.returnValue=true}});
setInterval(()=>{if(recording||activeAudio||(graph&&!saved()))draw()},45);
(async()=>{
  let uid;
  try{
    db=await openDatabase();
    for(const s of await loadFrom('sessions','getAll'))sessions.set(s.uid,s);
    uid=await loadFrom('prefs','get','last');
    await switchTo(sessions.has(uid)?uid:newSession());
  }catch{
    offDisk();await switchTo(newSession());
  }
  devices();
})();
