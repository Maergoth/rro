import assert from 'node:assert/strict';
import {sets} from './guide.mjs';
import {dressings} from './recipes.mjs';

// A serving is a plate plus ingredients, in a shared 320 × 256 coordinate system.
// Layouts are generated once, so the same burger reaches both clients even if
// the player tapped the modifier buttons in another order.
const burgerSpread={house:"house",smash:"ketchup",smokehouse:"bbq","mushroom-swiss":"garlic",
  "green-chile":"house","chicken-burger":"mustard","lamb-burger":"tzatziki",portobello:"pesto","bean-burger":"garlic"};

// Plate two halves as served at the pass. Place whole, perspective-matched
// ingredients on the exposed patty. Separate ramekins reserve a foreground row.
function openBurger(put,id,on,hasTomato,count){
  const scale=count>1?.85:count?.91:1;
  const draw=(key,x,y,width,height)=>put("+"+key,160+(x-160)*scale,
    (count>1?101:count?115:128)+(y-128)*scale,width*scale,height*scale);
  draw("oval",160,148,312,178);
  draw("open-"+burgerSpread[id],224,124,131,101);
  draw("base-"+id,100,154,141,111);
  const copies=name=>on.find(t=>t.id===name)?.extra?2:on.some(t=>t.id===name)?1:0;
  let surface=131;
  if(id==="smash"){draw("grill-smash",103,surface,145,93);surface-=10}
  for(let j=0;j<copies("cheddar");j++){
    draw("burger-cheese",j?98:106,surface,151,101);
    surface-=6;
  }
  draw("burger-lettuce",102,surface-3,149,94);
  surface-=10;
  if(hasTomato){
    if(copies("sliced-tomato")===2)draw("fan-tomato",102,surface,133,82);
    else draw("burger-tomato",101,surface,105,57);
    surface-=10;
  }
  const garnishes=["bacon","mushroom","onion","pickle"].filter(k=>copies(k));
  for(const [i,key] of garnishes.entries()){
    const width={bacon:144,mushroom:88,onion:116,pickle:100}[key];
    const height={bacon:77,mushroom:61,onion:62,pickle:58}[key];
    const n=copies(key);
    for(let j=0;j<n;j++){
      const dx=(j-(n-1)/2)*(key==="bacon"?14:37);
      const offset=(i-(garnishes.length-1)/2)*26;
      const f=n===2 && key!=="bacon"?.86:1;
      draw("fan-"+key,103+dx+offset,surface+offset*.7-j*11,width*f,height*f);
    }
  }
}
const cupY={"black-tea":.28,"mint-tea":.24,coffee:.2,espresso:.25,latte:.27,mocha:.21,
  "hot-cocoa":.21,"cold-brew":.12,"iced-tea":.12,"chocolate-shake":.17,"berry-shake":.18,
  "banana-shake":.19,"vanilla-shake":.17,"ginger-mule":.22,lemonade:.11};
const widthOf={"sour-cream":85,butter:58,"garlic-butter":60,broccoli:77,gravy:145,chili:135,
  "lime-wedge":74,"lemon-wedge":77,cherry:43,sprinkles:107,"whipped-cream":91,scoop:91,
  berries:81,cream:99,cinnamon:82,honey:141,"olive-oil":147,fudge:139,caramel:139,
  "chili-flakes":100,"lime-zest":111,peppercorn:144,mint:69,sugar:51,
  ranch:151,caesar:150,balsamic:151,"honey-mustard":151};
const sauces=new Set([...dressings,"peppercorn","gravy","chili","olive-oil","fudge","caramel","honey","cream","maple-syrup"]);
const aliases={pickle:"gherkins",onion:"rings",mushroom:"saute","sliced-tomato":"slice","maple-syrup":"caramel"};
const cutout=id=>"+"+(aliases[id]??id);
const layerOrder=["gravy","chili","peppercorn","cheddar","broccoli","mushroom","bacon","sour-cream","butter","garlic-butter","whipped-cream","chives","sprinkles","cherry"];
function place(sprites,item,file,extras){
  const layers=[];
  const burger=Object.hasOwn(burgerSpread,item.id),drink=item.kind==="drink";
  const cold=file!==item.id, baked=["baked-potato","sweet-potato"].includes(file);
  const sides=extras.filter(x=>x.startsWith("side-")).map(x=>x.slice(5));
  const on=extras.filter(x=>!x.startsWith("side-") && x!=="no-tomato")
    .map(x=>({id:x.replace(/^extra-/,""),extra:x.startsWith("extra-")}));
  const put=(sprite,cx,cy,w,h)=>{
    assert(sprites[sprite],"No sprite "+sprite+" on "+file);
    w=Math.round(w);h=Math.round(h??w*sprites[sprite][3]/sprites[sprite][2]);
    const x=Math.max(0,Math.min(320-w,Math.round(cx-w/2)));
    const y=Math.max(0,Math.min(256-h,Math.round(cy-h/2)));
    layers.push([sprite,x,y,w,h]);
  };
  const [,,sw,sh]=sprites[file];
  const scale=Math.min((sides.length?245:296)/sw,(drink?207:sideHeight())/sh);
  function sideHeight(){return sides.length>1?186:226}
  const w=sw*scale,h=sh*scale,x=sides.length?131:160,y=sides.length>1?100:drink?144:129;
  const top=y-h/2;
  if(burger){
    openBurger(put,item.id,on,!extras.includes("no-tomato")&&!sides.includes("sliced-tomato"),sides.length);
  }else{
    put(file,x,y,w,h);
    on.sort((a,b)=>layerOrder.indexOf(a.id)-layerOrder.indexOf(b.id));
    on.forEach(({id,extra},index)=>{
      const sauce=sauces.has(id), n=on.length;
      const scatter=["bacon","chives","scallions","sprinkles","cinnamon","parmesan","breadcrumbs","lime-zest","chili-flakes"].includes(id);
      const offset=(index-(n-1)/2)*(drink?.19:baked?.15:.21);
      const centerX=drink?(cold?0:["coffee","espresso","latte","mocha","hot-cocoa","black-tea","mint-tea"].includes(file)?-.09:0):file==="chicken-skillet"?-.08:0;
      const centerY=drink?(cold?.12:cupY[file]??.125):baked?.355:item.kind==="dessert"?.23:.38;
      let cx=x+w*(centerX+offset),cy=top+h*(centerY+(baked?-offset*.55:index%2?.043:0));
      if(drink && ["lemon-wedge","lime-wedge","mint","cherry"].includes(id)){
        cx=x+(index%2===0?.31:-.31)*w;
        cy=top+h*(centerY-.035);
      }
      if(id==="whipped-cream")cy-=15;
      const width=Math.min((dressings.includes(id)?151:widthOf[id]??101)*(w/276)**.57*(n===3?.84:1),w*(drink?.8:.68));
      const art=cutout(id);
      const copies=extra?2:1;
      for(let j=0;j<copies;j++){
        const side=extra?(j===0?-1:1):0;
        const rw=width*(extra?.91:1);
        const rh=rw*sprites[art][3]/sprites[art][2];
        put(art,cx+side*width*(sauce?.17:.36),cy+side*(sauce?8:5),rw,rh*(sauce?.64:scatter?.62:1));
      }
    });
  }
  sides.forEach((id,i)=>{
    const cx=267-i*88,cy=215;
    const sauce=sauces.has(id);
    put(sauce?"+ramekin":"+saucer",cx,cy,94,sauce?71:53);
    put(cutout(id),cx,cy-(sauce?12:8),sauce?71:68,sauce?28:39);
  });
  return layers;
}

export function buildMenuArt(items,bank){
  const start=bank.readUInt32LE()+4;
  const sprites=JSON.parse(bank.subarray(4,start)),urls={},layouts={};
  for(const [key,[offset,size]] of Object.entries(sprites)){
    const bytes=bank.subarray(start+offset,start+offset+size);
    assert(bytes.length===size && bytes.toString("ascii",8,12)==="WEBP",key);
    urls[key]="data:image/webp;base64,"+bytes.toString("base64");
  }
  for(const item of items){
    const files=[item.id];
    if(item.kind==="drink" && item.temperatureIds.includes("hot") && item.temperatureIds.includes("cold"))files.push("cold-"+item.id);
    for(const file of files){
      assert(sprites[file],file);
      const options=layouts[file]={};
      for(const group of sets(item)){
        const key=group.sort().join(",");
        options[key]=place(sprites,item,file,group);
      }
    }
  }
  return {layouts,urls};
}

// Uses layered transparent images. No live requests, fonts, or graphics engine required.
export function illustration(item,row){
  const id=row?.temperature==="cold" && layouts["cold-"+item.id]?"cold-"+item.id:item.id;
  const choices=layouts[id];
  const layers=choices[[...(row?.toppings??[])].sort().join(",")]??choices[""];
  return '<span class="serving" aria-hidden="true">'+layers.map(([key,x,y,w,h])=>
    '<img alt="" draggable="false" style="left:'+x/3.2+'%;top:'+y/2.56+'%;width:'+w/3.2+'%;height:'+h/2.56+'%" src="'+sprites[key]+'">').join("")+'</span>';
}
