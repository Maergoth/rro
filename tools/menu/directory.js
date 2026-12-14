// Generated with catalog, speech, compose(), selection() and illustration() in scope.
const el=id=>document.getElementById(id);
const index=rows=>Object.fromEntries(rows.map(r=>[r.id,r]));
const items=index(catalog.items),tops=index(catalog.toppings),temps=index(catalog.temperatures);
const fragments=index(speech.fragments);
const groups={all:"All",main:"Mains",side:"Sides",drink:"Drinks",starter:"Starters",dessert:"Desserts"};
const slots={drink:"Drink",starter:"Starter",main:"Main",side:"Side",dessert:"Dessert"};
const backgrounds={main:"#eed2ae",drink:"#c9e5de",starter:"#dce5c6",side:"#f1dcaf",dessert:"#f3d6d1"};
const featured="house orange baked-potato cake special garden lime fries sundae tasting tomato sunset".split(" ");
const normal=s=>s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g,"").replaceAll("-"," ");
const money=c=>"$"+(c/100).toFixed(2);
const chosen=id=>selection(items[id]);
const initial=()=>({drink:chosen("lime"),main:chosen("house"),side:chosen("baked-potato")});
let ticket=initial(),active="main",category="all",voice="m1",order;
// Actor previews use fixed wording for an A/B comparison. The full ticket
// remains editable while the short samples are playing.
let sample="order";
const samples={
  drink:[["lead.just"],["bridge.the"],["item.cola"],["close.thanks",", "]],
  aside:[["aside.usual"],["bridge.the"],["item.house"],["close.please",", "]],
  change:[["item.soda"],["bridge.sorry","… "],["bridge.the"],["item.lime"],["close.thanks",", "]],
  joke:[["lead.have"],["item.fries"],["joke.vegetable",". "],["close.thanks"]]
};
function samplePhrases(name){
  return samples[name].map(([id,sep],i,parts)=>{
    const text=fragments[id].text;
    const sentence=!i || sep===". " || /[.!?]$/.test(fragments[parts[i-1][0]].text);
    return {id,word:sentence?text:text[0].toLowerCase()+text.slice(1),prefix:i?sep??" ":""};
  });
}
const narrow=()=>matchMedia("(max-width:785px)").matches;
const go=id=>el(id).scrollIntoView({block:"start"});
const results=catalog.items.map(i=>({item:i,keys:normal([i.label,i.id,i.family,i.protein,...i.toppingIds.map(t=>tops[t].label),...i.temperatureIds.map(t=>temps[t].label)].join(" "))}));
function drawCatalog(){
  const words=normal(el("search").value.trim()).split(/\s+/);
  const matches=results.filter(r=>words.every(word=>r.keys.includes(word))).map(r=>r.item);
  const filter=k=>matches.filter(i=>k==="all" || i.kind===k);
  el("tabs").innerHTML=Object.entries(groups).map(([key,name])=>`<button class="tab" data-kind="${key}" aria-pressed="${key===category}">${name}<span>${filter(key).length}</span></button>`).join("");
  const rows=filter(category);
  const by=el("sort").value;
  const rank=i=>featured.includes(i.id)?featured.indexOf(i.id):100;
  rows.sort((a,b)=>by==="featured"?rank(a)-rank(b):by==="label"?a.label.localeCompare(b.label):by==="new"?a.original-b.original:a[by]-b[by]);
  el("count").textContent=rows.length+" "+(rows.length===1?"item":"items");
  el("empty").hidden=rows.length>0;
  el("cards").innerHTML=rows.map(i=>`<button class="food" data-food="${i.id}" aria-label="${i.label}">
    <div class="art" style="--bg:${backgrounds[i.kind]}"><span class="mark"></span></div>
    <div class="info"><h3>${i.label}</h3><div class="row spread"><span>${i.family}</span><b>${i.priceCents?(i.kind==="main"?"+":"")+money(i.priceCents):"Included"}</b></div></div></button>`).join("");
  markPicked();
}
function markPicked(){
  for(const card of el("cards").children){
    const i=items[card.dataset.food];
    const picked=ticket[i.kind]?.id===i.id;
    const row=picked?ticket[i.kind]:undefined;
    const fingerprint=JSON.stringify(row??null);
    if(card.dataset.plate!==fingerprint){
      const surface=card.querySelector(".art");
      surface.querySelector(".serving")?.remove();
      surface.insertAdjacentHTML("afterbegin",illustration(i,row));
      card.dataset.plate=fingerprint;
    }
    card.classList.toggle("picked",picked);
    card.setAttribute("aria-pressed",String(picked));
    card.querySelector(".mark").textContent=picked?"✓":"+";
  }
}
const chip=(key,id,label,selected,locked=false)=>`<button class="chip" data-${key}="${id}" aria-pressed="${selected}" ${locked?"disabled":""}>${label}</button>`;
const field=(name,contents)=>`<div class="field"><h3>${name}</h3><div class="choices">${contents}</div></div>`;
const baseOf=id=>tops[id]?.baseId??id;
const fee=id=>tops[id].priceCents?' <span class="price">+'+money(tops[id].priceCents)+'</span>':"";
function portions(id){
  const base=baseOf(id), tomato=base==="sliced-tomato";
  const variants=[[tomato?"no-tomato":base,tomato?"None":"Regular"],["extra-"+base,"Extra"],["side-"+base,"On the side"]];
  return '<div class="portion"><strong>'+tops[base].label+fee(id)+'</strong><div role="group" class="choices" aria-label="'+tops[base].label+'">'+
    variants.map(([value,label])=>chip("portion",value,label,id===value)).join("")+'</div></div>';
}
function edit(){
  const row=ticket[active];
  if(!row)return '<p class="description small">Choose a dish or drink to start an order.</p>';
  const i=items[row.id];
  let prep="Ingredients "+money(i.ingredientCents+row.toppings.reduce((sum,id)=>sum+tops[id].ingredientCents,0));
  if(i.kind==="main")prep+=" · Heat "+i.stageSeconds.map((seconds,n)=>{
    const s=Math.round(seconds*(n?1:temps[row.temperature]?.multiplier??1));
    return Math.floor(s/60)+":"+String(s%60).padStart(2,"0");
  }).join(" → ");
  if(i.mix)prep+=" · "+i.mix.map(p=>p.ml+" ml "+p.label).join(" + ");
  let html=`<div class="dishhead">${illustration(i,row)}<div><h2 class="editname">${i.label}</h2><p class="description small">${prep}</p></div></div>`;
  if(i.temperatureIds.length>1)html+=field(temps[row.temperature].mode==="doneness"?"Doneness":"Serve",i.temperatureIds.map(t=>chip("temp",t,temps[t].label,row.temperature===t)).join(""));
  if(i.toppingIds.length){
    if(i.dressingIds){
      const selected=baseOf(row.toppings.find(t=>i.dressingIds.includes(baseOf(t))));
      const full=!selected && row.toppings.length>=i.maxToppings;
      html+=field("Dressing",'<select aria-label="Dressing" id="dressing" '+(full?"disabled":"")+'><option value="">No dressing</option>'+
        i.dressingIds.map(t=>'<option value="'+t+'" '+(t===selected?'selected':'')+'>'+tops[t].label+(tops[t].priceCents?' +'+money(tops[t].priceCents):'')+'</option>').join('')+'</select>');
    }
    html+=field(`Toppings <span>· ${row.toppings.length} of ${i.maxToppings}${i.dressingIds?" including dressing":""}</span>`,i.toppingIds.filter(t=>!i.dressingIds?.includes(t)).map(t=>{
      const selected=row.toppings.find(key=>baseOf(key)===baseOf(t));
      return chip("top",t,tops[selected??t].label+fee(selected??t),!!selected,!selected && row.toppings.length>=i.maxToppings);
    }).join(""));
    html+=row.toppings.map(portions).join("");
  }
  if(i.kind==="main")html+=field("Side",`<select id="side" aria-label="Side"><option value="">Skip side</option>${catalog.items.filter(s=>s.kind==="side").map(s=>`<option value="${s.id}" ${ticket.side?.id===s.id?"selected":""}>${s.label}</option>`).join("")}</select>${ticket.side?'<button class="link" data-edit="side">Edit side</button>':""}`);
  return html;
}
function update(keepSample=false){
  if(!keepSample)sample="order";
  stop();
  const preview=banks.has("guest");
  order=compose(catalog,speech,ticket,preview?"m1":voice);
  if(sample!=="order")order.phrases=samplePhrases(sample);
  el("builder").classList.toggle("preview",preview);
  el("samples").hidden=!preview;
  for(const b of el("samples").children)b.setAttribute("aria-pressed",b.dataset.sample===sample);
  el("receipt").innerHTML=Object.entries(slots).map(([kind,name])=>{
    const row=ticket[kind];
    return `<div class="course ${kind===active?"active":""}"><span class="slot">${name}</span>${row?
      `<button data-edit="${kind}">${items[row.id].label}</button><button class="del" aria-label="Remove ${name}" data-del="${kind}">×</button>`:
      `<button class="missing" data-add="${kind}">+ Choose ${name.toLowerCase()}</button>`}</div>`;
  }).join("")+`<div class="row spread sum"><span>Above regional base</span><strong>+${money(order.cents)}</strong></div>`;
  el("editor").innerHTML=edit();
  const custom=preview?`<button data-voice="guest" aria-pressed="${voice==="guest"}" title="Your local recording">Yours</button>`:"";
  el("voices").innerHTML=custom+speech.voices.map(v=>`<button data-voice="${v.id}" aria-pressed="${v.id===voice}" title="${v.gender} · ${v.direction}">${v.id.toUpperCase()}</button>`).join("");
  el("quote").innerHTML=order.phrases.map(p=>p.prefix+"<span>"+p.word+"</span>").join("") || "Your order will appear here.";
  el("play").disabled=!order.phrases.length;
  showDuration();
  const local=location.protocol==="file:" && !packed && !banks.has(voice);
  el("status").textContent=voice==="guest"?"Your recording · Local preview":local?"Load "+voice+".bank from apps/client-godot/assets/sound/guests.":speech.voices.find(v=>v.id===voice).direction+" · "+(voice[0]==="m"?"Male":"Female")+" "+voice[1];
  markPicked();
}
function randomOrder(){
  randomPause();
  const pick=list=>list[Math.floor(Math.random()*list.length)];
  ticket={};
  for(const kind of Object.keys(slots)){
    if(["starter","dessert"].includes(kind) && Math.random()<.5)continue;
    const i=pick(catalog.items.filter(i=>i.kind===kind));
    const row=selection(i);
    if(i.temperatureIds.length)row.temperature=pick(i.temperatureIds);
    if(i.modifierIds.length && Math.random()<.7)row.toppings.push(pick(i.modifierIds));
    ticket[kind]=row;
  }
  active="main";
  update();
  if(narrow())go("builder");
}
function filterFor(kind){
  category=kind;
  el("search").value="";
  drawCatalog();
}
el("search").oninput=drawCatalog;
el("listen").onclick=()=>el("play").scrollIntoView({block:"center"});
el("sort").onchange=drawCatalog;
el("random").onclick=randomOrder;
el("reset").onclick=()=>{ticket=initial();active="main";el("pause").value=speech.cadence.center;update()};
el("clearTicket").onclick=()=>{ticket={};active="";update()};
el("clear").onclick=()=>filterFor("all");
el("editor").onchange=e=>{
  if(e.target.id==="dressing"){
    const row=ticket[active];
    row.toppings=row.toppings.filter(id=>!catalog.dressings.includes(baseOf(id)));
    if(e.target.value)row.toppings.push(e.target.value);
    update();
    el("dressing").focus({preventScroll:true});
    return;
  }
  if(e.target.id!=="side")return;
  if(e.target.value)ticket.side=chosen(e.target.value);
  else delete ticket.side;
  update();
};
document.addEventListener("click",e=>{
  const b=e.target.closest("button");
  if(!b)return;
  const d=b.dataset;
  const current=ticket[active];
  if(d.food){
    const i=items[d.food];
    active=i.kind;
    if(ticket[active]?.id!==i.id)ticket[active]=selection(i);
    if(i.kind==="main" && !ticket.side)ticket.side=chosen(i.defaultSideId);
    if(narrow())go("builder");
    else el("paper").scrollTop=0;
  }else if(d.kind){category=d.kind;drawCatalog();return}
  else if(d.add){filterFor(d.add);go("catalog");return}
  else if(d.edit)active=d.edit;
  else if(d.del){
    delete ticket[d.del];
    if(d.del===active)active=Object.keys(ticket)[0]??"";
  }else if(d.temp)current.temperature=d.temp;
  else if(d.top){
    const keep=current.toppings.filter(t=>baseOf(t)!==baseOf(d.top));
    current.toppings=keep.length<current.toppings.length?keep:[...keep,d.top];
  }
  else if(d.portion)current.toppings=current.toppings.map(t=>baseOf(t)===baseOf(d.portion)?d.portion:t);
  else if(d.voice)voice=d.voice;
  else if(d.sample)sample=d.sample;
  else return;
  update(!!(d.voice||d.sample));
  if(banks.has("guest") && (d.sample||d.voice))el("paper").scrollTop=0;
  if(d.temp||d.top||d.portion||d.voice||d.edit){
    const key=Object.keys(d)[0];
    document.querySelector('[data-'+key+'="'+d[key]+'"]')?.focus({preventScroll:true});
  }
});
const atOrder=()=>banks.has("guest")?el("catalog").getBoundingClientRect().top>innerHeight*.35:el("builder").getBoundingClientRect().top<innerHeight*.65;
el("mobile").onclick=()=>go(atOrder()?"catalog":"builder");
addEventListener("scroll",()=>{el("mobile").textContent=atOrder()?"Back to menu":"View order"},{passive:true});

// All banks stay local. Drop stale playback as soon as the ticket changes.
const banks=new Map();
let ctx,nonce=0,sources=[],playing=false,retime=null;
function stop(){
  nonce++;
  retime=null;
  for(const source of sources)source.stop();
  sources=[];
  playing=false;
  el("play").textContent=sample==="order"?"▶  Play order":"▶  Play sample";
  el("quote").querySelector(".now")?.classList.remove("now");
}
function parseBank(bytes){
  const offset=4+new DataView(bytes).getUint32(0,true);
  if(offset>bytes.byteLength)throw Error("Invalid voice file.");
  const entries=JSON.parse(new TextDecoder().decode(bytes.slice(4,offset)));
  const valid=span=>Array.isArray(span) && span.length===2 && span.every(Number.isSafeInteger) &&
    span[0]>=0 && span[1]>=4 && offset+span[0]+span[1]<=bytes.byteLength;
  for(const part of speech.fragments){
    const entry=entries[part.id];
    if(!Array.isArray(entry) || entry[0]!==part.text || !valid(entry.slice(1,3)) || !Number.isFinite(entry[3]) || entry[3]<=0)throw Error("This voice uses a different menu.");
    entry[5]=Array.isArray(entry[5])?entry[5].filter(valid):[];
  }
  return {entries,bytes,offset,clips:new Map(),previous:new Map()};
}
async function bankFor(id){
  if(banks.has(id))return banks.get(id);
  let bytes;
  if(packed)bytes=Uint8Array.from(atob(packed[id]),c=>c.charCodeAt(0)).buffer;
  else{
    if(location.protocol==="file:"){el("bank").click();return null}
    const res=await fetch("../../apps/client-godot/assets/sound/guests/"+id+".bank");
    if(!res.ok)throw Error("Use Load voices to choose "+id+".bank.");
    bytes=await res.arrayBuffer();
  }
  const bank=parseBank(bytes);
  banks.set(id,bank);
  return bank;
}
el("pickFiles").onclick=()=>el("bank").click();
el("bank").onchange=async e=>{
  const files=[...e.target.files];e.target.value="";
  if(!files.length)return;
  try{
    stop();
    const loaded=new Map();
    for(const file of files){
      const name=file.name.toLowerCase().replace(/\.bank$/,"");
      const id=speech.voices.some(v=>v.id===name)?name:"guest";
      if(id==="guest"&&loaded.has(id))throw Error("Load one recorded guest at a time.");
      loaded.set(id,parseBank(await file.arrayBuffer()));
    }
    for(const [id,bank] of loaded)banks.set(id,bank);
    if(loaded.has("guest"))voice="guest";
    else if(!loaded.has(voice))voice=loaded.keys().next().value;
    update();
    if(voice==="guest")el("paper").scrollTop=0;
    else el("status").textContent="Loaded "+[...loaded.keys()].map(id=>id.toUpperCase()).join(", ")+".";
  }catch(error){el("status").textContent=error.message}
};
async function decodeTake(bank,[start,size]){
  if(!bank.clips.has(start)){
    const pos=bank.offset+start;
    bank.clips.set(start,await ctx.decodeAudioData(bank.bytes.slice(pos,pos+size)));
  }
  return bank.clips.get(start);
}
async function clip(bank,p){
  const [,start,size,,,extras]=bank.entries[p.id];
  if(extras.length){
    const prev=bank.previous.get(p.id), count=extras.length+1;
    const n=prev===undefined?Math.floor(Math.random()*count):(prev+1+Math.floor(Math.random()*(count-1)))%count;
    bank.previous.set(p.id,n);
    if(n)try{return await decodeTake(bank,extras[n-1])}
    catch{bank.previous.set(p.id,0)}
  }
  return decodeTake(bank,[start,size]);
}
function gap(i){
  const next=order.phrases[i+1];
  return next?(fragments[order.phrases[i].id].joinMs??fragments[next.id].joinMs??Number(el("pause").value)):0;
}
function showDuration(){
  const entries=banks.get(voice)?.entries;
  const ms=order.phrases.reduce((sum,p,i)=>sum+(entries?.[p.id]?.[3]??fragments[p.id].lengthMs?.[voice]??0)+gap(i),0);
  el("length").textContent=(ms/1000).toFixed(1)+" s spoken order";
  el("pauseValue").value=el("pause").value+" ms";
}
function randomPause(){
  const {min,step,cdf}=speech.cadence,roll=Math.random();
  el("pause").value=min+step*cdf.findIndex(p=>roll<p);
}
el("pause").oninput=()=>{showDuration();retime?.()};
el("rollPause").onclick=()=>{randomPause();showDuration();retime?.()};
el("play").onclick=async()=>{
  if(playing){stop();return}
  const current=++nonce;
  playing=true;
  el("play").textContent="■  Stop";
  try{
    ctx??=new AudioContext();
    await ctx.resume();
    const bank=await bankFor(voice);
    if(current!==nonce)return;
    if(!bank){stop();return}
    const clips=await Promise.all(order.phrases.map(p=>clip(bank,p)));
    if(current!==nonce)return;
    const times=[];
    // Keep the phrase currently being spoken. Re-schedule only future
    // clips, so dragging the slider never replays or cuts off a word.
    retime=()=>{
      const now=ctx.currentTime;
      const keep=times.findLastIndex(start=>start<=now+.025)+1;
      if(keep===clips.length)return;
      for(const s of sources.splice(keep)){s.onended=null;s.stop()}
      times.length=keep;
      let t=keep?Math.max(now+.025,times[keep-1]+clips[keep-1].duration+gap(keep-1)/1000):now+.06;
      for(let i=keep;i<clips.length;i++){
        const source=ctx.createBufferSource();
        source.buffer=clips[i];
        source.connect(ctx.destination);
        source.start(t);
        sources.push(source);
        times.push(t);
        t+=clips[i].duration+gap(i)/1000;
      }
      sources.at(-1).onended=()=>{if(nonce===current)stop()};
    };
    retime();
    const words=el("quote").children;
    const show=()=>{
      if(current!==nonce)return;
      const n=times.findLastIndex(t=>t<=ctx.currentTime);
      for(let i=0;i<words.length;i++)words[i].classList.toggle("now",i===n);
      requestAnimationFrame(show);
    };
    show();
  }catch(error){
    if(current===nonce){stop();el("status").textContent="Could not play. "+error.message}
  }
};
if(packed?.guest){
  banks.set("guest",parseBank(Uint8Array.from(atob(packed.guest),c=>c.charCodeAt(0)).buffer));
  voice="guest";
  document.title="Your voice · Menu book · Rush & Revenue";
  el("mobile").textContent="Back to menu";
}
drawCatalog();
update();
