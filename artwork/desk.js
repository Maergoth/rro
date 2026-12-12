// Read-only review tool. Asset coordinates come from the checked manifests.
const {objects,characters,items,slots,roles,appearance,construction,economy,props}=window.ART;
const $=id=>document.getElementById(id),view=$("view"),controls=$("controls");
const words=s=>s.replace(/([a-z])([A-Z])/g,"$1 $2").replaceAll("-"," ").replace(/\b\w/g,c=>c.toUpperCase());
const fmt=n=>"$"+(n/100).toLocaleString("en-US",{minimumFractionDigits:n%100?2:0,maximumFractionDigits:2});
const options=(arr,selected)=>arr.map(v=>'<option value="'+v+'" '+(v===selected?'selected':'')+'>'+words(v)+'</option>').join("");
const stats=values=>Object.entries(values||{}).map(([k,v])=>'<span class="stat">'+words(k)+' <b>'+v+'</b></span>').join("");
const button=(action,text,on=false)=>'<button data-action="'+action+'" class="'+(on?'selected':'')+'">'+text+'</button>';
const image=(src,name)=>'<img src="../'+src+'" alt="'+name+'" loading="lazy">';
const layer=(v,s,y=90,x=50,klass="")=>!v?"":'<img alt="" class="layer '+klass+'" src="../'+v[0]+'" style="left:calc('+x+'% - '+v[1]*s+'px);top:calc('+y+'% - '+v[2]*s+'px);width:'+v[3]*s+'px;height:'+v[4]*s+'px">';
let tab="Crew",role="server",person=2,outfit="apron",palette="house-green",angle=4,turn=0,alt=false,chosen=56,focus=19,kind="Floors",q="",cat="All",build=0,backdrop=4;
const loadouts={},roleUniform=["manager-jacket","manager-jacket","apron","utility","chef-coat","chef-coat","classic"];
const allowed=()=>items.filter(i=>i.allowedRoleIds.includes(role));
function setup(){
  const kit={};
  for(const key of roles[role]){
    const valid=allowed().filter(i=>i.equipSlots.includes(key));
    kit[key]=valid.at(-1)?.n;

  }
  loadouts[role]=kit;
}
const slotFor=i=>roles[role].find(k=>i.equipSlots.includes(k));
const slotName=k=>slots.find(s=>s.id===k).label;
const get=n=>items[n-1];
function heading(brow,title,html){
  $("section").textContent=brow;$("title").textContent=title;controls.innerHTML=html;
  document.querySelectorAll("nav button").forEach(b=>b.classList.toggle("active",b.dataset.tab===tab));
}
function crew(){
  if(!loadouts[role])setup();
  const kit=loadouts[role], equipped=Object.values(kit).filter(Boolean);
  const c=characters.find(v=>v.person===person&&v.outfit===outfit),body=c.uniforms.find(u=>u.palette===palette).views[angle];
  const priority=[1,2,43,36,25,37];
  const order=n=>priority.includes(n)?priority.indexOf(n):100;
  const layers=[body,...equipped.sort((a,b)=>order(a)-order(b)).map(n=>c.gear.find(g=>g.id===get(n).id).views[angle])];
  const item=get(focus),slot=slotFor(item);
  heading("Staff wardrobe  /  07 roles","Outfit your crew",'<label>Role <select id="role">'+options(Object.keys(roles),role)+'</select></label>'+button("reset","Suggested kit")+button("empty","Clear slots"));
  const r=window.innerWidth<=780?.59:.66;
  view.innerHTML='<div class="two"><section class="panel studio"><div class="row"><h2>'+words(role)+'</h2><div class="strip">'+button('left','↶ Turn')+button('front','Front',angle===4)+button('right','Turn ↷')+'</div></div>'+
  '<div id="portrait" class="stage">'+layers.map(v=>layer(v,angle===4?r:r*1.36,92)).join("")+'</div>'+
  '<div class="gear">'+roles[role].map(key=>{
    const e=get(kit[key]);return button("remove-"+key,(e?image(e.icon,""):"＋")+'<span><small>'+slotName(key)+'</small>'+(e?e.name:"Empty")+'</span>');
  }).join("")+'</div><div class="opt"><select aria-label="Character" id="person">'+[0,1,2,3].map(p=>'<option value="'+p+'" '+(person===p?'selected':'')+'>Staff '+(p+1)+'</option>').join("")+'</select><select aria-label="Outfit" id="outfit">'+options(appearance.outfitSilhouettes,outfit)+'</select></div><div class="opt">'+appearance.palettes.map(p=>'<button aria-label="'+p.id+'" title="'+words(p.id)+'" data-action="color-'+p.id+'" class="swatch '+(palette===p.id?'selected':'')+'" style="background:linear-gradient(130deg,'+p.primary+' 60%,'+p.secondary+' 60%)"></button>').join("")+' &nbsp; '+words(palette)+'</div></section>'+
  '<section class="panel"><div class="row"><h2>Equipment</h2><small>'+equipped.length+' of 4 slots filled</small></div><p>Pick an item to try it on. Select it again to remove it.</p>'+
  '<div class="catalog">'+allowed().map(e=>'<button class="tile '+(equipped.includes(e.n)?'selected':'')+'" data-action="item-'+e.n+'">'+image(e.icon,"")+e.name+'<small>'+e.qualityTier+' · '+fmt(e.priceCents)+'</small></button>').join("")+'</div>'+
  '<div class="detail"><div class="eyebrow">'+(slot?slotName(slot):'Consumable · use only')+' / Level '+item.requiredRoleLevel+'</div><h3>'+item.name+'</h3><p>'+item.description+'</p>'+stats(item.useEffects||item.modifiers)+'</div></section></div>';
}
function furniture(){
  heading("Builder  /  229 pieces × two designs","Furnish the floor",'<label>Category <select id="cat">'+options(["All",...new Set(objects.map(o=>o.category))],cat)+'</select></label><input type="search" aria-label="Find furniture" placeholder="Search furniture" id="search">');
  view.innerHTML='<div class="two"><div class="panel studio" id="object"></div><div class="panel"><div class="row"><h2>Catalog</h2><small id="matches"></small></div><div class="catalog" id="forms"></div></div></div>';
  $("search").value=q;$("search").oninput=e=>{q=e.target.value;forms()};forms();object();
}
function forms(){
  const set=objects.filter(o=>(cat==="All"||cat===o.category)&&[o.name,o.tier,o.style,o.id].join(" ").toLowerCase().includes(q.toLowerCase()));
  $("matches").textContent=set.length+" results";
  $("forms").innerHTML=set.map(o=>'<button class="tile '+(o.n===chosen?'selected':'')+'" data-action="obj-'+o.n+'">'+image((alt?o.alternate:o.standard)[turn][0],"")+o.name+'<small>'+o.tier+' · '+fmt(o.costCents)+'</small></button>').join("")||"No matching items.";
}
function object(){
  const o=objects[chosen-1],v=(alt?o.alternate:o.standard)[turn];
  const [w,d]=turn%2?[o.d,o.w]:[o.w,o.d];
  const above=Math.max(v[2],(w+d)*16),below=Math.max(v[4]-v[2],(w+d)*16);
  const size=Math.min(1.15,($("object").clientWidth-50)/Math.max(v[3],(w+d)*64),((window.innerWidth<=780?320:374)-30)/(above+below));
  const floor=construction.floors[backdrop];
  let ground="";
  const y=50+50*(above-below)*size/(window.innerWidth<=780?320:374);
  for(let i=0;i<w;i++)for(let j=0;j<d;j++){
    const a=i+.5-w/2,b=j+.5-d/2;
    ground+=layer([floor[0],64-64*(a-b),32-32*(a+b),128,64],size,y,50,"ground");
  }
  $("object").innerHTML='<div class="eyebrow">'+o.category+' / '+o.tier+' / '+fmt(o.costCents)+'</div><h2>'+o.name+'</h2><div class="stage" id="plinth">'+ground+layer(v,size,y)+'</div><div class="row"><div class="strip">'+button("turn","↻ "+turn*90+"°")+button("alt",alt?"Alternate":"Standard",alt)+'</div><small style="color:#fff">'+w+' × '+d+' cells</small></div><div class="opt"><select aria-label="Floor finish" id="backdrop">'+options(economy.floors.map(x=>x.id),economy.floors[backdrop].id)+'</select></div><p>'+stats(o.stats)+'</p><div class="row"><span>'+o.id+'</span><a style="color:#ffe4a4" href="../'+o.top+'">Overhead PNG</a></div>';
}
function buildView(){
  heading("Materials  /  proposed balance","Compare finishes",'<select id="kind" aria-label="Material type">'+options(["Floors","Walls","Utilities"],kind)+'</select>'+(kind==="Floors"?"":button("turn","↻ "+turn*90+"°")));
  const choices=kind==="Floors"?economy.floors.map((r,i)=>({id:r.id,file:construction.floors[i][0],data:r})):construction.models.filter(m=>m.id.startsWith(kind==="Walls"?"wall-":"utility-")).map(m=>({id:m.id,file:m.views[turn][0],data:economy.walls.find(v=>m.id.startsWith("wall-"+v.id+"-"))}));
  const e=choices[build],r=e.data;
  view.innerHTML='<div class="two"><div class="panel"><h2>'+words(e.id)+'</h2><div style="text-align:center;padding:20px"><img alt="" style="max-width:85%;max-height:240px;min-width:105px" src="../'+e.file+'"></div>'+
  (r?'<h3>'+fmt(r.costCents)+' per '+(kind==="Walls"?"edge":"cell")+'</h3><p>'+r.choice+'</p><p>'+stats({"Staff speed":r.walkPct+"%","Walking effort":r.walkEffortPct+"%","Standing effort":r.standEffortPct+"%","Guest flow":r.guestFlowPct+"%","Noise":r.noise,"Wear per hour":r.wearPerHour,"Ambience":r.ambience??r.ambienceDelta,"Sanitation":r.sanitation??r.sanitationDelta,...(kind==="Floors"?{"Wet drag":r.wetDragPct+"%"}:{})})+'</p><small>Proposed simulation values. Positive effort and noise are drawbacks.</small>':"Utility connection point.")+'</div><div class="panel"><h2>'+kind+'</h2><div class="catalog">'+choices.map((v,i)=>'<button data-action="build-'+i+'" class="tile '+(i===build?'selected':'')+'">'+image(v.file,"")+words(v.id.replace(/^wall-|^utility-/,""))+'</button>').join("")+'</div></div>';
}
function draw(){
  if(tab==="Room")room();else if(tab==="Crew")crew();
  else if(tab==="Furniture")furniture();
  else if(tab==="Construction")buildView();
  else{heading("Service, map and skills  /  76 sprites","Props & symbols","");view.innerHTML='<div class="catalog gallery">'+props.map(p=>'<a class="tile" href="../'+p.path+'">'+image(p.path,"")+words(p.id)+'</a>').join("")+'</div>'}
}
document.addEventListener("change",e=>{
  const {id,value}=e.target;
  if(id==="floor"||id==="collection")return;
  if(id==="role"){role=value;outfit=roleUniform[Object.keys(roles).indexOf(role)];focus=allowed()[3].n}
  if(id==="outfit")outfit=value;
  if(id==="person")person=Number(value);
  if(id==="cat")cat=value;
  if(id==="kind"){kind=value;build=0}
  if(id==="backdrop"){backdrop=economy.floors.findIndex(v=>v.id===value);object();return}
  draw();
});
document.addEventListener("click",event=>{
  const b=event.target.closest("button");if(!b)return;
  if(b.dataset.tab){tab=b.dataset.tab;draw();return}
  const action=b.dataset.action||"",val=action.slice(action.indexOf("-")+1);
  const kit=loadouts[role];
  if(action==="reset")setup();
  if(action==="empty")loadouts[role]={};
  if(action==="left")angle=angle===4?3:(angle+3)%4;
  if(action==="right")angle=angle===4?0:(angle+1)%4;
  if(action==="front")angle=4;
  if(action.startsWith("item-")){focus=Number(val);const k=slotFor(get(focus));if(k)kit[k]=kit[k]===focus?null:focus}
  if(action.startsWith("remove-")){if(kit[val])focus=kit[val];kit[val]=null}
  if(action.startsWith("color-"))palette=val;
  if(action.startsWith("obj-"))chosen=Number(val);
  if(action.startsWith("build-"))build=Number(val);
  if(action==="turn")turn=(turn+1)%4;
  if(action==="alt"||action==="finish")alt=!alt;
  if(tab==="Furniture"){const scroll=$("forms").scrollTop;forms();object();$("forms").scrollTop=scroll;return}
  draw();
});
window.addEventListener("resize",()=>{if(tab==="Furniture")object()});
draw();
