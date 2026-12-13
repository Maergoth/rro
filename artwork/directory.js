(() => {
"use strict";
const {rows,characters,palettes,roles,feature}=window.DIRECTORY;
const $=id=>document.getElementById(id);
const toast=$("toast");
const portable=window.ART_PREVIEWS;
const src=path=>portable?"data:image/webp;base64,"+portable[path]:"../"+path;
const find=code=>rows.find(r=>r.code===code);
const words=v=>v.replaceAll("-"," ").replace(/\b\w/g,s=>s.toUpperCase()).replace("Host Busser","Host / Busser");
const esc=v=>String(v).replaceAll("&","&amp;").replaceAll("<","&lt;").replaceAll(">","&gt;").replaceAll('"',"&quot;");
const uniq=a=>[...new Set(a)];
const normalize=x=>x.normalize("NFD").toLowerCase().replace(/[’']/g,"").replace(/×/g,"x").replace(/[^a-z0-9]+/g," ").trim();
const money=c=>"$"+(c/100).toLocaleString("en-US",{minimumFractionDigits:c%100?2:0,maximumFractionDigits:2});
const price=r=>r.price==null?'<span class="subtle">'+(r.kind==="Crew"?"Wardrobe":r.kind==="Originals"?"Vector art":r.kind==="Construction"?"Marker":"Symbol")+'</span>':'<span class="price">'+money(r.price)+(r.unit?'<small> / '+r.unit+'</small>':'')+'</span>';
const paths={
  search:"M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0M15 15l6 6",
  saved:"M6 3h12v18l-6-4-6 4Z",compare:"M3 5h7v14H3zM14 5h7v14h-7z",plus:"M12 5v14M5 12h14",
  check:"M4 12l5 5L20 6",close:"M6 6l12 12M6 18L18 6",left:"M15 5l-7 7 7 7",right:"M9 5l7 7-7 7",
  list:"M8 6h13M8 12h13M8 18h13M3 6h1M3 12h1M3 18h1",grid:"M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z",
  turn:"M4 4v6h6M4 10a8 8 0 1 1 1 7"
};
const icon=k=>'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="'+paths[k]+'"/></svg>';
const act=(doIt,label,content,attrs="")=>'<button data-act="'+doIt+'" aria-label="'+esc(label)+'" title="'+esc(label)+'" '+attrs+'>'+content+'</button>';
const opt=(a,sel)=>a.map(v=>'<option value="'+esc(v)+'" '+(v===sel?'selected':'')+'>'+esc(v)+'</option>').join("");
const img=(path,cls="")=>'<img class="'+cls+'" alt="" loading="lazy" src="'+src(path)+'">';
const department=uniq(rows.map(x=>x.kind));
const codes=rows.map(r=>r.code);
const labels={group:"All categories",tier:"All tiers",role:"All roles"};
let scope="",savedOnly=false,list=false,page=0,results=[],picks=[],saved=[],notice;
const perPage=24;
let current,angle,variant,person,palette;
function restore(){
  try{const s=JSON.parse(localStorage.getItem("rro-directory-1")||"{}");
    if(Array.isArray(s.saved))saved=uniq(s.saved.filter(v=>codes.includes(v)));
    if(Array.isArray(s.picks))picks=uniq(s.picks.filter(v=>codes.includes(v))).slice(0,3);
    list=!!s.list;
  }catch{}
}
function store(){try{localStorage.setItem("rro-directory-1",JSON.stringify({saved,picks,list}))}catch{}}
function message(text){
  const target=document.querySelector("dialog[open]")||document.body;
  target.append(toast);toast.textContent=text;
  clearTimeout(notice);notice=setTimeout(()=>toast.textContent="",2600);
}
$("bell").src=src("artwork/props/service-bell.png");
$("lens").innerHTML=icon("search");
for(const x of rows){
  const vals=[x.code,x.name,x.kind,x.group,x.id,x.keys,x.tag,x.tier,...(x.roles||[]),...(x.links||[]),...Object.values(x.fields||{}).flatMap(fields=>Object.entries(fields).flat())];
  x.index=normalize(vals.join(" "));x.rank=feature.includes(x.code)?feature.indexOf(x.code):feature.length;
}
function filters(){
  const set=rows.filter(x=>!scope||x.kind===scope);
  for(const [id,values] of Object.entries({group:uniq(set.map(x=>x.group)),tier:uniq(set.map(x=>x.tier).filter(Boolean)),role:roles.map(words).filter(r=>set.some(x=>x.roles?.map(words).includes(r)))})){
    const select=$(id);
    select.innerHTML='<option value="">'+labels[id]+'</option>'+opt(values,select.value);
    select.disabled=!values.length;
  }
}
function header(){
  $("department").value=scope;
  const filterCount=Object.keys(labels).filter(k=>$(k).value).length;
  $("toggleFilters").textContent=filterCount?"Filters ("+filterCount+")":"Filters";
  $("depts").innerHTML=["",...department].map(k=>act("scope:"+k,k||"All entries",esc(k||"All entries")+'<span>'+rows.filter(r=>!k||r.kind===k).length+'</span>','aria-pressed="'+(scope===k)+'"')).join("");
  $("saved").innerHTML=icon("saved")+" Saved <span>"+saved.length+"</span>";
  $("saved").setAttribute("aria-pressed",savedOnly);
  $("compare").innerHTML=icon("compare")+" Compare <span>"+picks.length+"/3</span>";
  $("density").innerHTML=icon(list?"grid":"list");$("density").setAttribute("aria-label",list?"Show grid":"Show compact list");
  $("title").textContent=savedOnly?"Saved items":scope||"Item directory";
}
const addBtn=r=>{const added=picks.includes(r.code);return act("add:"+r.code,(added?"Remove from comparison, ":"Compare ")+r.name,icon(added?"check":"plus")+(added?"Added":"Compare"),'class="add" aria-pressed="'+added+'"')};
const saveBtn=(r,card)=>{const on=saved.includes(r.code);return act("save:"+r.code,(on?"Unsave ":"Save ")+r.name,icon("saved")+(card?"":on?"Saved":"Save"),'class="'+(card?"save":"actionIcon")+'" aria-pressed="'+on+'"')};
function card(r){
  return '<article class="gridItem">'+act("open:"+r.code,"View "+r.name+" "+r.code,
    '<span class="photo">'+img(r.img)+'</span><span class="summary"><span class="cardMeta"><span class="code">'+r.code+'</span>'+esc(r.group)+'<span class="quality">'+esc(r.tier||"")+'</span></span><span class="itemName">'+esc(r.name)+'</span></span>','class="look"')+
    '<div class="cardFooter">'+price(r)+addBtn(r)+'</div>'+saveBtn(r,true)+'</article>';
}
function draw(resetPage=false){
  if(resetPage)page=0;
  const terms=normalize($("query").value).split(" "),order=$("order").value;
  const group=$("group").value,tier=$("tier").value,role=$("role").value;
  results=rows.filter(x=>(!scope||x.kind===scope)&&(!savedOnly||saved.includes(x.code))&&(!group||x.group===group)&&(!role||x.roles?.map(words).includes(role))&&(!tier||tier===x.tier)&&terms.every(k=>x.index.includes(k)));
  results.sort((a,b)=>{
    if(order==="featured")return a.rank-b.rank;
    if(order==="id")return a.code.localeCompare(b.code);
    if(order==="az")return a.name.localeCompare(b.name);
    if(a.price==null||b.price==null)return Number(a.price==null)-Number(b.price==null);
    return (a.price-b.price)*(order==="low"?1:-1);
  });
  const count=results.length,pages=Math.max(1,Math.ceil(count/perPage));
  page=Math.max(0,Math.min(page,pages-1));const start=page*perPage;
  const pageEntries=results.slice(start,start+perPage);
  header();
  $("matches").textContent=count===1?"1 entry":count+" entries";
  $("range").textContent=count?(start+1)+"–"+(start+pageEntries.length)+" of "+count:"";
  $("pages").innerHTML=$("more").innerHTML=pages===1?"":act("prev","Previous page",icon("left"),!page?"disabled":"")+'<span>Page '+(page+1)+' of '+pages+'</span>'+act("next","Next page",icon("right"),page+1===pages?"disabled":"");
  $("results").classList.toggle("compact",list);
  $("results").innerHTML=pageEntries.map(card).join("")||'<div class="empty"><h2>'+(savedOnly&&!saved.length?'No saved items yet':'No matches')+'</h2><p>'+(savedOnly&&!saved.length?'Use the bookmark on an item to save it here.':'Try another name or broaden your filters.')+'</p>'+act("clear","Browse everything","Browse everything")+'</div>';
}
function clear(kind=""){
  scope=kind;savedOnly=false;
  $("query").value="";for(const key in labels)$(key).value="";
  filters();draw(true);
}
function changePick(code){
  if(picks.includes(code))picks=picks.filter(c=>c!==code);
  else if(picks.length===3){message("Comparison is full. Remove an entry to add another.");return}
  else picks.push(code);
  store();sync(code);
}
function sync(code){
  if(savedOnly)draw();else{
    header();
    for(const b of document.querySelectorAll('[data-act="save:'+code+'"]'))b.outerHTML=saveBtn(find(code),b.classList.contains("save"));
    for(const b of document.querySelectorAll('[data-act="add:'+code+'"]'))b.outerHTML=addBtn(find(code));
  }
  if($("detail").open){
    $("actions").innerHTML=detailActions(current);
  }
  if($("matrix").open)compare();
}
function detailActions(r){
  return price(r)+saveBtn(r,false)+addBtn(r)+(picks.length>=2?act("compareNow","Compare selected items","View "+picks.length):"");
}
function show(code,setHash=true){
  current=find(code);if(!current)return;
  const r=current;
  person=r.person??characters.findIndex(c=>c.person===2&&c.outfit===({manager:"manager-jacket",owner:"manager-jacket",chef:"chef-coat",cook:"chef-coat",dishwasher:"utility"}[r.roles?.[0]]||"apron"));
  angle=r.kind==="Crew"||r.wear?4:0;palette=0;variant=r.wear?"Icon":r.kind==="Crew"?"Uniform":"Standard";
  const index=results.indexOf(r);
  if(setHash)try{history.replaceState(null,"","#"+code)}catch{}
  const bar='<div class="modalbar"><span class="sub">'+r.code+' &nbsp; / &nbsp; '+esc(r.group)+'</span><div class="actions">'+
    act("back","Previous item",icon("left"),'class="actionIcon" '+(index<=0?"disabled":""))+
    act("forward","Next item",icon("right"),'class="actionIcon" '+(index<0||index===results.length-1?"disabled":""))+
    act("close","Close detail",icon("close"),'class="actionIcon"')+'</div></div>';
  const metrics=Object.entries(r.fields||{}).map(([section,fields])=>'<section class="metrics"><h3>'+esc(section)+'</h3>'+
    (section.startsWith("Proposed")?'<p class="hint">Inactive proposal. Higher effort and noise are drawbacks.</p>':'')+
    Object.entries(fields).map(([label,value])=>'<div><span>'+esc(label)+'</span><b>'+esc(value)+'</b></div>').join("")+'</section>').join("");
  const links=r.links?.length?'<section class="metrics"><h3>'+r.links.length+' linked '+(r.group==="Skills"?"skills":"activities")+'</h3><ul class="links">'+r.links.map(x=>'<li>'+esc(x)+'</li>').join("")+'</ul></section>':"";
  const detail=$("detail");
  detail.innerHTML=bar+'<div class="spread"><figure class="exhibit" id="exhibit"></figure><div class="information"><div class="kicker">'+esc([r.kind,r.tier].filter(Boolean).join(" · "))+'</div><h2 id="name">'+esc(r.name)+'</h2><div id="actions" class="actions">'+detailActions(r)+'</div>'+(r.note?'<p>'+esc(r.note)+'</p>':'')+
    (r.family?'<p>'+act("family","Browse "+r.family+" collection",r.model?"View all four "+esc(r.family)+" pieces":"All "+esc(r.family)+" designs")+'</p>':'')+metrics+links+'<p class="subtle">'+esc(r.id)+'</p></div></div>';
  if(!detail.open)detail.showModal();
  detail.scrollTop=0;display();
}
function display(){
  const r=current,model=variant==="Try on"||variant==="Uniform";
  const variants=r.alt?["Standard","Alternate","Overhead"]:r.wear?["Icon","Try on"]:[];
  const path=variant==="Overhead"?r.top:r.views?(variant==="Alternate"?r.alt:r.views)[angle]:r.img;
  const options=variants.map(v=>act("view:"+v,v,v,'aria-pressed="'+(variant===v)+'"')).join("");
  const rotating=(r.views&&variant!=="Overhead")||model;
  let tools=rotating?'<div class="actions">'+act("turnLeft","Rotate left",icon("left"))+(model?act("face","Front","Front",'aria-pressed="'+(angle===4)+'"'):"")+
    (angle<4?'<span>'+angle*90+'°</span>':'')+act("turnRight","Rotate right",icon("right"))+'</div>':"";
  let caption="",content="";
  if(model){
    const c=characters[person],base=c.uniforms[palette].views[angle];
    const gear=r.wear?c.gear.find(v=>v.id===(r.artId??r.id)).views[angle]:null;
    const layers=[base,gear].filter(Boolean);
    const left=Math.max(...layers.map(v=>v[1])),right=Math.max(...layers.map(v=>v[3]-v[1])),up=Math.max(...layers.map(v=>v[2])),down=Math.max(...layers.map(v=>v[4]-v[2]));
    const w=left+right,h=up+down;
    content='<div style="position:relative;aspect-ratio:'+w+'/'+h+';height:100%;max-width:100%;min-height:0">'+layers.map(v=>'<img class="layer" alt="" src="'+src(v[0])+'" style="left:'+100*(left-v[1])/w+'%;top:'+100*(up-v[2])/h+'%;width:'+100*v[3]/w+'%;height:'+100*v[4]/h+'%">').join("")+'</div>';
    tools+='<div class="actions">'+(r.wear?'<select aria-label="Staff and uniform" id="person">'+characters.map((p,i)=>'<option value="'+i+'" '+(i===person?'selected':'')+'>Staff '+(p.person+1)+' · '+words(p.outfit)+'</option>').join("")+'</select>':'')+'<select id="palette" aria-label="Palette">'+opt(palettes,palettes[palette])+'</select></div>';
    caption=r.wear&&!gear?"The body hides this item at this angle.":words(c.outfit)+" · "+palettes[palette];
  }else{
    content=img(path,"single");
    const format=path.endsWith(".webp")?"WebP":path.endsWith(".svg")?"SVG":"PNG";
    caption='<a href="'+src(path)+'" download="'+(portable?r.code+"-"+variant+"-"+angle*90+".webp":path.split("/").pop())+'">Save '+(portable?"preview":format)+'</a>';
    if(r.model&&!portable)caption+=' · <a href="3d/wardrobe/'+esc(r.model)+'.glb" download>Save 3D model</a>';
  }
  const active=document.activeElement,previous=active?.closest("#exhibit")&&(active.dataset.act||active.id);
  $("exhibit").innerHTML='<div class="showcase" role="img" aria-label="'+esc(r.name+" "+variant+" "+(angle===4?"front":angle*90+" degrees"))+'">'+content+'</div>'+(options?'<div class="actions">'+options+'</div>':'')+tools+'<figcaption aria-live="polite">'+caption+'</figcaption>';
  if(previous)$("exhibit").querySelector('[data-act="'+previous+'"],[id="'+previous+'"]')?.focus({preventScroll:true});
}
function compare(){
  const dialog=$("matrix"),set=picks.map(find);
  const line=(name,values)=>'<tr><th scope="row">'+esc(name)+'</th>'+values.map(x=>'<td>'+esc(x??"—")+'</td>').join("")+'</tr>';
  let body="";
  if(!set.length)body='<div class="empty"><h3>Choose up to three entries</h3><p>Use Compare on the items you want to see side by side.</p>'+act("close","Browse directory","Browse directory")+'</div>';
  else{
    const sections=uniq(set.flatMap(x=>Object.keys(x.fields||{})));
    body='<div class="scroll"><table><thead><tr><th scope="col">Selection<br>'+set.length+' / 3</th>'+set.map(x=>'<th scope="col">'+img(x.img)+'<span>'+esc(x.name)+'</span>'+act("add:"+x.code,"Remove "+x.name,"Remove")+'</th>').join("")+'</tr></thead><tbody>'+
      line("Catalog ID",picks)+line("Category",set.map(x=>x.group))+line("Price",set.map(x=>x.price==null?null:money(x.price)+(x.unit?" / "+x.unit:"")))+line("Tier",set.map(x=>x.tier))+
      (set.some(x=>x.note)?line("Notes",set.map(x=>x.note)):"")+sections.map(s=>'<tr class="sectionTitle"><th colspan="'+(set.length+1)+'">'+esc(s)+'</th></tr>'+
      uniq(set.flatMap(x=>Object.keys(x.fields?.[s]||{}))).map(k=>line(k,set.map(x=>x.fields?.[s]?.[k]))).join("")).join("")+'</tbody></table></div>';
  }
  dialog.innerHTML='<div class="modalbar"><h2 id="compareTitle">Compare items</h2><div class="actions">'+(set.length?act("unpick","Clear comparison","Clear"):"")+act("close","Close comparison",icon("close"),'class="actionIcon"')+'</div></div>'+body;
  if(!dialog.open)dialog.showModal();
}
function step(delta){
  const i=results.indexOf(current);if(i<0||!results[i+delta])return;
  const next=Math.floor((i+delta)/perPage);
  if(next!==page){page=next;draw()}
  show(results[i+delta].code);
}
document.addEventListener("click",event=>{
  const btn=event.target.closest("[data-act]");
  if(!btn)return;
  const [action,value]=btn.dataset.act.split(":");
  switch(action){
    case "clear":clear();break;
    case "scope":clear(value);break;
    case "next":case "prev":page+=action==="next"?1:-1;draw();document.querySelector(".heading").scrollIntoView({block:"start"});break;
    case "open":show(value);break;
    case "save":saved=saved.includes(value)?saved.filter(x=>x!==value):[...saved,value];store();sync(value);break;
    case "add":changePick(value);break;
    case "close":btn.closest("dialog").close();break;
    case "compareNow":compare();break;
    case "unpick":picks=[];store();draw();if($("detail").open)$("actions").innerHTML=detailActions(current);$("matrix").close();break;
    case "forward":step(1);break;
    case "back":step(-1);break;
    case "family":
      $("detail").close();clear(current.kind);
      if(current.model)$("group").value=current.group;
      $("query").value=current.family;draw(true);$("query").focus();break;
    case "view":variant=value;display();break;
    case "turnLeft":case "turnRight":angle=angle===4?(action==="turnLeft"?3:0):(angle+(action==="turnLeft"?3:1))%4;display();break;
    case "face":angle=4;display();break;
  }
});
document.addEventListener("change",e=>{
  if(e.target.id==="person"){person=Number(e.target.value);display()}
  if(e.target.id==="palette"){palette=palettes.indexOf(e.target.value);display()}
});
document.addEventListener("keydown",e=>{
  if(e.target.matches("input,select,textarea")||e.altKey||e.ctrlKey||e.metaKey)return;
  if($("matrix").open)return;
  if($("detail").open){
    if(e.key==="ArrowLeft")step(-1);
    if(e.key==="ArrowRight")step(1);
  }else if(e.key==="/"){e.preventDefault();$("query").focus()}
});
for(const dialog of document.querySelectorAll("dialog")){
  dialog.addEventListener("click",e=>{
    const box=dialog.getBoundingClientRect();
    if(e.target===dialog&&(e.clientX<box.left||e.clientX>box.right||e.clientY<box.top||e.clientY>box.bottom))dialog.close();
  });
  dialog.addEventListener("close",()=>{if(dialog.contains(toast))document.body.append(toast)});
}
$("detail").addEventListener("close",()=>{try{history.replaceState(null,"",location.href.split("#")[0])}catch{}});
$("saved").onclick=()=>{const next=!savedOnly;clear();savedOnly=next;draw(true)};
$("compare").onclick=compare;
$("density").onclick=()=>{list=!list;store();draw()};
$("query").oninput=()=>draw(true);
for(const id of ["group","role","tier","order"])$(id).onchange=()=>draw(true);
$("reset").onclick=()=>clear();
$("department").innerHTML=["",...department].map(k=>'<option value="'+esc(k)+'">'+esc(k||"All entries")+' ('+rows.filter(r=>!k||r.kind===k).length+')</option>').join("");
$("department").onchange=e=>clear(e.target.value);
$("toggleFilters").onclick=()=>$("toggleFilters").setAttribute("aria-expanded",$("filters").classList.toggle("open"));
restore();filters();draw();
const followHash=()=>{const code=location.hash.slice(1).toUpperCase();if(find(code))show(code,false)};
window.addEventListener("hashchange",followHash);followHash();
})();
