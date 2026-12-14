import {compose,selection} from "./order.mjs";
import assert from "node:assert/strict";

const sections={main:"Mains",side:"Sides",starter:"Starters",dessert:"Desserts",drink:"Drinks"};
const money=cents=>"$"+(cents/100).toFixed(2);
const time=s=>Math.floor(s/60)+":"+String(s%60).padStart(2,"0");
function table(headers,rows){
  const join=fields=>"| "+fields.join(" | ")+" |";
  return [join(headers),join(headers.map(()=>"---")),...rows.map(join)].join("\n");
}
export function sets(item){
  const result=[[]];
  for(const id of item.toppingIds){
    const base=id==="no-tomato"?"sliced-tomato":id;
    for(const group of [...result])if(group.length<item.maxToppings &&
        !(item.dressingIds?.includes(id) && group.some(t=>item.dressingIds.includes(t.replace(/^(extra|side)-/,"")))))
      for(const choice of [id,"extra-"+base,"side-"+base])result.push([...group,choice]);
  }
  return result;
}
export function guide(catalog,speech,emit){
  const {items,toppings,temperatures}=catalog;
  const names=(list,ids)=>ids.map(id=>list.find(row=>row.id===id).label).join(", ");
  const toc=Object.values(sections).map(h=>"["+h+"](#"+h.toLowerCase()+")").join(" · ");
  const blocks=[],voices=[];
  let total=0;
  for(const [kind,title] of Object.entries(sections)){
    const entries=items.filter(item=>item.kind===kind);
    const lines=[],examples=[];
    for(const item of entries){
      let combinations=0;
      for(const temperature of item.temperatureIds.length?item.temperatureIds:[null])
        for(const add of sets(item)){
            const draft={id:item.id,temperature,toppings:add};
            const order=compose(catalog,speech,{[kind]:draft},"m1");
            assert.equal(order.cents,item.priceCents+add.reduce((n,id)=>n+toppings.find(x=>x.id===id).priceCents,0));
            combinations++;
          }
      total+=combinations;
      const modifier=item.maxToppings?"0–"+item.maxToppings+" of "+names(toppings,item.toppingIds.filter(t=>!item.dressingIds?.includes(t)))+
        (item.dressingIds?", one [dressing](#dressings)":""):"None";
      const instructions=item.mix?item.mix.map(p=>p.label+" "+p.ml+" ml").join(" → "):
        item.stageSeconds.length?"Heat "+item.stageSeconds.map(time).join(" → "):
        kind==="side"?"Plate with main":"Plate at pass";
      lines.push([item.label+"<br>`"+item.id+"`",item.family,money(item.priceCents),money(item.ingredientCents),instructions,
        names(temperatures,item.temperatureIds)||"Fixed",modifier,...(kind==="main"?[names(items,[item.defaultSideId])]:[]),combinations]);
      examples.push([item.label,...speech.voices.map((voice,i)=>{
        const row=selection(item);
        if(item.temperatureIds.length)row.temperature=item.temperatureIds[i%item.temperatureIds.length];
        row.toppings=item.toppingIds.slice(0,i%(item.maxToppings+1));
        return compose(catalog,speech,{[kind]:row},voice.id).text;
      })]);
    }
    blocks.push("## "+title+"\n\n"+table(["Item and ID","Family","Charge","Ingredients","Work","Temperature choices","Topping choices",...(kind==="main"?["Suggested side"]:[]),"Ways"],lines));
    voices.push("## "+title+"\n\n"+table(["Item",...speech.voices.map(v=>v.id.toUpperCase())],examples));
  }
  emit("MENU.md",`# Rush & Revenue menu

[Open the interactive order builder](../../../docs/menu/index.html) · [Six voice line sets](ORDERS.md) · [Integration plan](IMPLEMENTATION.md)

${toc} · [Temperatures](#temperatures) · [Toppings](#toppings)

The catalog holds ${items.length} choices, including ${items.filter(i=>i.original).length} from the original menu. Its ${total.toLocaleString("en-US")} individual order variations count distinct topping combinations and temperatures. Each variation counts once regardless of voice, topping order or which side goes with the main.

Mains cost the regional cover plus the listed charge. Drink upgrades and side supplements add to that cover. Starters and desserts show their full extra charge. A paired tomato comes with the onion steak duo. Ingredient costs are design estimates in dollars before local supply adjustments.

Each diner orders their own main and side. Each added ingredient takes one slot. Regular and on the side cost the same. Extra doubles the ingredient and its listed charge. Burgers come with tomato unless the guest asks for it removed or served separately.

${blocks.join("\n\n")}

## Temperatures

The times above use a standard cut. Only the first grill stage changes with doneness. Chicken always uses its fixed cook. Cold starters and salads come as prepared. Guests can still choose toppings and dressings. Serving temperatures for drinks, hot starters and desserts change the request at the pass without changing the cook time.

${table(["Choice","Use","First grill stage"],temperatures.filter(t=>items.some(i=>i.temperatureIds.includes(t.id))).map(t=>[t.label,t.mode,t.mode==="serving"?"Unchanged":Math.round(t.multiplier*100)+"%"]))}

## Dressings

Choose up to one from the house selection. Each comes in regular, extra or on the side.

${names(toppings,catalog.dressings)}

## Toppings

${table(["Topping","ID","Charge","Ingredients"],toppings.map(t=>[t.label,t.id,money(t.priceCents),money(t.ingredientCents)]))}
`);
  const example={};
  for(const id of ["lime","special","baked-potato","cake"]){
    const item=items.find(i=>i.id===id);
    example[item.kind]=selection(item);
  }
  example.main.temperature="medium-rare";
  example.side.toppings=["butter","chives"];
  const examples=speech.voices.map(v=>compose(catalog,speech,example,v.id));
  emit("ORDERS.md",`# Guest order recording script

[Menu and modifiers](MENU.md) · [Integration plan](IMPLEMENTATION.md) · [Listen in the browser](../../../docs/menu/index.html)

${toc} · [Connecting phrases](#connecting-phrases)

Each of the ${speech.voices.length} voices can read all ${speech.fragments.length} clips. The ${items.length*speech.voices.length} examples below rotate modifiers for recording checks. Voice selection has no effect on a guest’s order or judgment. M1–M3 use male voices and F1–F3 use female voices.

## One ticket in six voices

${table(["Voice","Direction","Spoken preview"],examples.map((e,i)=>[e.voiceId.toUpperCase(),speech.voices[i].direction,e.text]))}

Only play the course the guest is currently ordering. A full ticket is useful for preview and recording review. The guest says “onion steak” when ordering the main in a duo.

${voices.join("\n\n")}

## Connecting phrases

The menu book starts at ${speech.cadence.center} ms between phrases. In service, each guest keeps one pace for their visit, drawn from a bell curve between ${speech.cadence.min} and ${speech.cadence.max} ms. A standalone “the”, “a”, “an” or “some” joins the surrounding words with a 60 ms gap. There is no trailing gap. Use “on the side” only for a topping or dressing served separately.

${table(["Clip","Words"],speech.fragments.filter(f=>!["item","temperature","topping"].includes(f.kind)).map(f=>[f.id,f.text]))}
`);
  console.log(total+" legal variations tested.");
}
