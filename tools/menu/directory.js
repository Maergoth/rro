// Generated with catalog, speech, compose(), selection() and illustration() in scope.
const el=id=>document.getElementById(id);
const index=rows=>Object.fromEntries(rows.map(r=>[r.id,r]));
const items=index(catalog.items),tops=index(catalog.toppings),temps=index(catalog.temperatures);
const groups={all:"All",main:"Mains",side:"Sides",drink:"Drinks",starter:"Starters",dessert:"Desserts"};
const slots={drink:"Drink",starter:"Starter",main:"Main",side:"Side",dessert:"Dessert"};
const backgrounds={main:"#f5d9b9",drink:"#d1ebe2",starter:"#e4ebc6",side:"#ffe7ac",dessert:"#f5d5cf"};
const featured="house orange baked-potato cake special garden lime fries sundae tasting tomato sunset".split(" ");
const normal=s=>s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g,"").replaceAll("-"," ");
const money=c=>"$"+(c/100).toFixed(2);
const chosen=id=>selection(items[id]);
const initial=()=>({drink:chosen("lime"),main:chosen("house"),side:chosen("baked-potato")});
let ticket=initial(),active="main",category="all",voice="m1",order;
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
    <div class="art" style="--bg:${backgrounds[i.kind]}">${illustration(i)}<span class="mark"></span></div>
    <div class="info"><h3>${i.label}</h3><div class="row spread"><span>${i.family}</span><b>${i.priceCents?(i.kind==="main"?"+":"")+money(i.priceCents):"Included"}</b></div></div></button>`).join("");
  markPicked();
}
function markPicked(){
  for(const card of el("cards").children){
    const i=items[card.dataset.food];
    const picked=ticket[i.kind]?.id===i.id;
    card.classList.toggle("picked",picked);
    card.setAttribute("aria-pressed",String(picked));
    card.querySelector(".mark").textContent=picked?"✓":"+";
  }
}
const chip=(key,id,label,selected,locked=false)=>`<button class="chip" data-${key}="${id}" aria-pressed="${selected}" ${locked?"disabled":""}>${label}</button>`;
const field=(name,contents)=>`<div class="field"><h3>${name}</h3><div class="choices">${contents}</div></div>`;
function edit(){
  const row=ticket[active];
  if(!row)return '<p class="description small">Choose a dish or drink to start an order.</p>';
  const i=items[row.id];
  let prep="Ingredients "+money(i.ingredientCents);
  if(i.kind==="main")prep+=" · Heat "+i.stageSeconds.map((seconds,n)=>{
    const s=Math.round(seconds*(n?1:temps[row.temperature]?.multiplier??1));
    return Math.floor(s/60)+":"+String(s%60).padStart(2,"0");
  }).join(" → ");
  if(i.mix)prep+=" · "+i.mix.map(p=>p.ml+" ml "+p.label).join(" + ");
  let html=`<h2 class="editname">${i.label}</h2><p class="description small">${prep}</p>`;
  if(i.quantityIds.length>1)html+=field("Quantity",[1,2].map(n=>chip("qty",n,n===1?"One":"Two",row.quantity===n)).join(""));
  if(i.temperatureIds.length)html+=field(temps[row.temperature].mode==="doneness"?"Doneness":"Serve",i.temperatureIds.map(t=>chip("temp",t,temps[t].label,row.temperature===t)).join(""));
  if(i.toppingIds.length)html+=field(`Toppings <span>· up to ${i.maxToppings}</span>`,i.toppingIds.map(t=>{
    const on=row.toppings.includes(t);
    return chip("top",t,tops[t].label+(tops[t].priceCents?` <span class="price">+${money(tops[t].priceCents)}</span>`:""),on,!on && row.toppings.length>=i.maxToppings);
  }).join(""));
  if(i.kind==="main")html+=field("Side",`<select id="side" aria-label="Side"><option value="">Skip side</option>${catalog.items.filter(s=>s.kind==="side").map(s=>`<option value="${s.id}" ${ticket.side?.id===s.id?"selected":""}>${s.label}</option>`).join("")}</select>${ticket.side?'<button class="link" data-edit="side">Edit side</button>':""}`);
  return html;
}
function update(){
  stop();
  order=compose(catalog,speech,ticket,voice);
  el("receipt").innerHTML=Object.entries(slots).map(([kind,name])=>{
    const row=ticket[kind],amount=order.labels.find(l=>l.kind===kind)?.amount;
    return `<div class="course ${kind===active?"active":""}"><span class="slot">${name}</span>${row?
      `<button data-edit="${kind}">${amount>1?"2 × ":""}${items[row.id].label}</button><button class="del" aria-label="Remove ${name}" data-del="${kind}">×</button>`:
      `<button class="missing" data-add="${kind}">+ Choose ${name.toLowerCase()}</button>`}</div>`;
  }).join("")+`<div class="row spread sum"><span>Above regional base</span><strong>+${money(order.cents)}</strong></div>`;
  el("editor").innerHTML=edit();
  el("voices").innerHTML=speech.voices.map(v=>`<button data-voice="${v.id}" aria-pressed="${v.id===voice}" title="${v.gender} · ${v.direction}">${v.id.toUpperCase()}</button>`).join("");
  el("quote").innerHTML=order.phrases.map(p=>p.prefix+"<span>"+p.word+"</span>").join("") || "Your order will appear here.";
  el("play").disabled=!order.phrases.length;
  const local=location.protocol==="file:" && !packed && !banks.has(voice);
  el("status").textContent=local?"Load "+voice+".bank from apps/client-godot/assets/sound/guests.":speech.voices.find(v=>v.id===voice).direction+" · "+(voice[0]==="m"?"Male":"Female")+" "+voice[1];
  markPicked();
}
function randomOrder(){
  const pick=list=>list[Math.floor(Math.random()*list.length)];
  ticket={};
  for(const kind of Object.keys(slots)){
    if(["starter","dessert"].includes(kind) && Math.random()<.5)continue;
    const i=pick(catalog.items.filter(i=>i.kind===kind));
    const row=selection(i);
    if(i.temperatureIds.length)row.temperature=pick(i.temperatureIds);
    if(i.toppingIds.length && Math.random()<.7)row.toppings.push(pick(i.toppingIds));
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
el("reset").onclick=()=>{ticket=initial();active="main";update()};
el("clearTicket").onclick=()=>{ticket={};active="";update()};
el("clear").onclick=()=>filterFor("all");
el("editor").onchange=e=>{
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
  else if(d.qty)current.quantity=Number(d.qty);
  else if(d.top)current.toppings=current.toppings.includes(d.top)?current.toppings.filter(t=>t!==d.top):[...current.toppings,d.top];
  else if(d.voice)voice=d.voice;
  else return;
  update();
  if(d.temp||d.qty||d.top||d.voice||d.edit){
    const key=Object.keys(d)[0];
    document.querySelector('[data-'+key+'="'+d[key]+'"]')?.focus({preventScroll:true});
  }
});
const atOrder=()=>el("builder").getBoundingClientRect().top<innerHeight*.65;
el("mobile").onclick=()=>go(atOrder()?"catalog":"builder");
addEventListener("scroll",()=>{el("mobile").textContent=atOrder()?"Back to menu":"View order"},{passive:true});

// All banks stay local. Drop stale playback as soon as the ticket changes.
const banks=new Map();
let ctx,nonce=0,sources=[],playing=false;
function stop(){
  nonce++;
  for(const source of sources)source.stop();
  sources=[];
  playing=false;
  el("play").textContent="▶  Play order";
  el("quote").querySelector(".now")?.classList.remove("now");
}
function parseBank(bytes){
  const offset=4+new DataView(bytes).getUint32(0,true);
  if(offset>bytes.byteLength)throw Error("Invalid voice file.");
  const entries=JSON.parse(new TextDecoder().decode(bytes.slice(4,offset)));
  for(const part of speech.fragments){
    const entry=entries[part.id];
    if(!entry || entry[0]!==part.text || entry[1]<0 || entry[2]<4 || offset+entry[1]+entry[2]>bytes.byteLength)throw Error("This voice uses a different menu.");
  }
  return {entries,bytes,offset,clips:new Map()};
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
    const loaded=[];
    for(const file of files){
      const id=file.name.toLowerCase().replace(/\.bank$/,"");
      if(!speech.voices.some(v=>v.id===id))continue;
      banks.set(id,parseBank(await file.arrayBuffer()));
      loaded.push(id);
    }
    if(!loaded.length)throw Error("Choose m1.bank through m3.bank or f1.bank through f3.bank.");
    if(!loaded.includes(voice))voice=loaded[0];
    update();
    el("status").textContent="Loaded "+loaded.map(id=>id.toUpperCase()).join(", ")+".";
  }catch(error){el("status").textContent=error.message}
};
async function clip(bank,p){
  const [,start,size,,pause]=bank.entries[p.id];
  if(!bank.clips.has(p.id)){
    const pos=bank.offset+start;
    bank.clips.set(p.id,await ctx.decodeAudioData(bank.bytes.slice(pos,pos+size)));
  }
  return {buffer:bank.clips.get(p.id),pause:(pause??p.pauseMs)/1000};
}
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
    let t=ctx.currentTime+.06;
    const times=[];
    for(const {buffer,pause} of clips){
      const source=ctx.createBufferSource();
      source.buffer=buffer;
      source.connect(ctx.destination);
      source.start(t);
      sources.push(source);
      times.push(t);
      t+=buffer.duration+pause;
    }
    sources.at(-1).onended=()=>{if(nonce===current)stop()};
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
drawCatalog();
update();
