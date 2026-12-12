// Catalog-scale layout proof. Draw at native resolution before scaling the
// entire room. The same cell, pose and camera math applies to every PNG.
let collection=1, floorIndex=4;
const lines=["Essential","Craftsman","Endurance","Hospitality","Precision","Reclaimed"];
function room(){
  heading("Scale study  /  10 × 8 cells","The dining room",
    '<label>Collection <select id="collection">'+options(lines,lines[collection])+'</select></label>'+
    button("finish",alt?"Alternate design":"Standard design",alt)+
    '<label>Floor <select id="floor">'+options(economy.floors.map(v=>v.id),economy.floors[floorIndex].id)+'</select></label>');
  let base=[],walls=[],pieces=[],cost=0;
  const put=(v,x,y,group=pieces)=>{
    if(!v)return;
    const left=534+64*(x-y)-v[1],top=360+32*(x+y)-v[2];
    group.push({v,x,y,html:'<img alt="" style="left:'+left+'px;top:'+top+'px" src="../'+v[0]+'">'});
  };
  for(let y=0;y<8;y++)for(let x=0;x<10;x++)put(construction.floors[floorIndex],x+.5,y+.5,base);
  for(let x=0;x<10;x++){
    const wall="wall-oak-panel-"+(x===5?"arch":x===2||x===3||x===8?"window":"solid");
    put(construction.models.find(o=>o.id===wall).views[0],x+.5,0,walls);
  }
  for(let y=0;y<8;y++){
    const wall="wall-exposed-brick-"+(y===3||y===4?"window":"solid");
    put(construction.models.find(o=>o.id===wall).views[3],0,y+.5,walls);
  }
  const piece=(first,x,y,angle=0)=>{
    const f=objects[first+collection-1];
    cost+=f.costCents;
    put((alt?f.alternate:f.standard)[angle],x,y);
  };
  piece(89,2,1);piece(203,9,1);piece(83,1,4.5,3);
  piece(53,5.5,4);piece(47,9,5);piece(47,2,7);
  piece(77,5,7.5);piece(197,8,7.5);
  function staff(person,outfit,palette,x,y,heading,equipment){
    const c=characters.find(v=>v.person===person&&v.outfit===outfit);
    put(c.uniforms.find(v=>v.palette===palette).views[heading],x,y);
    for(const n of equipment)put(c.gear.find(v=>v.id===get(n).id).views[heading],x,y);
  }
  staff(1,"apron","house-green",3.18,3.38,0,[2,17,19]);
  staff(2,"manager-jacket","oxblood",5.12,6.18,3,[1,40]);
  const sorted=pieces.sort((a,b)=>a.x+a.y-b.x-b.y);
  const floor=economy.floors[floorIndex],fatigue=60*.78*(1+floor.standEffortPct/100);
  view.innerHTML='<section class="room"><div class="set"><div id="miniature">'+[...base,...walls,...sorted].map(p=>p.html).join("")+'</div></div>'+
    '<aside class="panel"><div class="eyebrow">Same footprint · eight pieces</div><h2>'+lines[collection]+'</h2><p>Switch collections to compare the same room at a fixed scale. Finish changes preserve price and stats.</p><div class="row"><span>Furniture</span><strong>'+fmt(cost)+'</strong></div><div class="row"><span>80 floor tiles</span><strong>'+fmt(80*floor.costCents)+'</strong></div><div class="row subtotal"><span>Subtotal before walls</span><strong>'+fmt(cost+80*floor.costCents)+'</strong></div><div class="eyebrow">Proposed floor effects</div><h2>'+words(floor.id)+'</h2><p>'+floor.choice+'</p><div>'+stats({"Walking speed":floor.walkPct+"%","Guest flow":floor.guestFlowPct+"%","Noise":floor.noise,"Sanitation":floor.sanitation,"Ambience":floor.ambience})+'</div><p><strong>'+fatigue.toFixed(2)+' fatigue / hour</strong><br><small>One employee standing on duty at 55 stamina with neutral gear, fresh flooring and no wall effects.</small></p><a href="../docs/SHIFT_TRADEOFFS.md">Read the balance proposal</a></aside></section>';
  fitRoom();
}
function fitRoom(){
  const el=document.getElementById("miniature");if(!el)return;
  const s=el.parentElement.clientWidth/1220;
  el.style.transform="scale("+s+")";
  el.parentElement.style.height=(s*990)+"px";
}
window.addEventListener("resize",fitRoom);
document.addEventListener("change",e=>{
  if(e.target.id==="collection"){collection=lines.indexOf(e.target.value);room()}
  if(e.target.id==="floor"){floorIndex=economy.floors.findIndex(v=>v.id===e.target.value);room()}
});
