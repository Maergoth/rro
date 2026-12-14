import {customerLines} from "./customer-lines.mjs";
// A single voice throughout a visit. Punctuation belongs to captions.
// Connectors and punch lines each have a single stable recording ID.
export const voices=[
  ["m1","male","Conversational","lead.have","bridge.uh-and","close.please"],
  ["m2","male","Brisk","lead.just","bridge.and","close.thanks"],
  ["m3","male","Deliberate","lead.could","bridge.let-me-see","close.please"],
  ["f1","female","Friendly","lead.like","bridge.and","close.thanks"],
  ["f2","female","Thoughtful","lead.can","bridge.um-and","close.please"],
  ["f3","female","Decisive","lead.mine","bridge.also","close.thats-all"]
].map(([id,gender,direction,lead,bridge,close])=>({id,gender,direction,lead,bridge,close}));

export const temperatures=[
  ["rare","Rare",.76],["medium-rare","Medium rare",.88],["medium","Medium",1],
  ["medium-well","Medium well",1.12],["well-done","Well done",1.24],
  ["iced","Iced"],["chilled","Chilled"],["ambient","Room temperature"],["warm","Warm"],
  ["hot","Hot"],["extra-hot","Extra hot"],["frozen","Frozen"],["soft","Softened"],["cold","Cold"]
].map(([id,label,multiplier])=>({id,label,mode:multiplier?"doneness":"serving",multiplier:multiplier??1}));

const glue={
  "lead.have":"I’ll have the","lead.just":"Just","lead.could":"Could I get the",
  "lead.like":"I’d like the","lead.can":"Can I have the","lead.mine":"Make mine the",
  "lead.another":"Another","lead.start":"To start, I’ll have the","lead.dessert":"For dessert, I’d like the",
  "lead.drink":"To drink, I’ll have the",
  "bridge.uh-and":"Uh, and…","bridge.um":"Um…","bridge.uh":"Uh…","bridge.and":"And…",
  "bridge.um-and":"Um, and…","bridge.also":"Also…","bridge.let-me-see":"Let me see…",
  "bridge.with":"With","bridge.plus":"Plus","bridge.correction":"Wait, make that",
  "bridge.for-me":"For me","bridge.no-extras":"No extras","bridge.thought":"Actually…",
  "close.please":"Please.","close.thanks":"Thanks.","close.thats-all":"That’s all.",
  "joke.sharing":"I’m sharing. With myself.","joke.share":"No, I won’t share.",
  "joke.doctor":"Doctor’s orders. Probably.",
  "item.tasting-duo":"Onion steak duo"
};
// Both clients sample this discrete, truncated normal. Reweight inside the
// bounds so outliers don't pile up at the ends of the slider.
function guestPace(){
  const min=500,max=2000,step=10,center=1000,sigma=285;
  const cdf=[];
  let total=0;
  for(let ms=min;ms<=max;ms+=step){
    total+=Math.exp(-.5*((ms-center)/sigma)**2);
    cdf.push(total);
  }
  return {min,max,step,center,sigma,cdf:cdf.map(x=>Number((x/total).toFixed(10)))};
}
export function buildSpeech(items,toppings){
  const cadence=guestPace();
  // A determiner and its noun belong to the same spoken beat. The pause
  // slider and each guest's pace still separate complete thoughts.
  const joiners=new Set(["bridge.the","bridge.a","bridge.an","bridge.some"]);
  const fragments=[];
  function add(id,text){
    const kind=id.split(".")[0];
    fragments.push({id,kind,text,pauseMs:cadence.center,...(joiners.has(id)?{joinMs:60}:{})});
  }
  for(const [id,text] of Object.entries(glue))add(id,text);
  for(const entry of items)add("item."+entry.id,entry.id==="tasting"?"Onion steak":entry.label);
  for(const temp of temperatures)add("temperature."+temp.id,temp.label);
  for(const extra of toppings)add("topping."+extra.id,extra.label);
  // Keep the original recordings together and append the new service options.
  const firstExtension=toppings.findIndex(t=>t.id==="no-tomato");
  const extensions=new Map([["temperature.cold",1],["topping.no-tomato",2]]);
  if(firstExtension>=0)for(const t of toppings.slice(firstExtension+1))extensions.set("topping."+t.id,3);
  fragments.sort((a,b)=>(extensions.get(a.id)??0)-(extensions.get(b.id)??0));
  for(const [id,[text]] of Object.entries(customerLines))add(id,text);
  return {version:3,cadence,voices,fragments};
}
