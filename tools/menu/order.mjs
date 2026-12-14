// Shared by the generated directory, examples and exhaustive legality checks.
export function compose(catalog,speech,ticket,voiceId){
  const find=(list,id)=>list.find(entry=>entry.id===id);
  const voice=find(speech.voices,voiceId);
  if(!voice)throw Error("Unknown voice");
  const phrases=[],labels=[];
  let cents=0,cost=0;
  const say=(id,prefix=" ")=>{
    const entry=find(speech.fragments,id);
    if(!entry)throw Error("Missing phrase "+id);
    const text=entry.kind==="item" && !/^(New York|Swiss)/.test(entry.text) || entry.kind==="temperature" || entry.kind==="topping" ||
      (phrases.length && ["bridge","close"].includes(entry.kind))?
      entry.text.charAt(0).toLowerCase()+entry.text.slice(1):entry.text;
    const word=phrases.length?text:text.charAt(0).toUpperCase()+text.slice(1);
    phrases.push({id,word,prefix:phrases.length?prefix:"",pauseMs:entry.pauseMs});
  };
  for(const kind of ["drink","starter","main","side","dessert"]){
    const row=ticket[kind];
    if(!row)continue;
    const item=find(catalog.items,row.id);
    if(!item || item.kind!==kind)throw Error("Wrong course");
    const extras=row.toppings??[];
    const allowed=item.modifierIds??item.toppingIds;
    const requested=Array.isArray(extras)?extras.map(id=>find(catalog.toppings,id)):[];
    const temperature=row.temperature??item.defaultTemperatureId;
    if((row.quantity!==undefined && row.quantity!==1) ||
      !Array.isArray(extras) || extras.length>item.maxToppings ||
      requested.some(t=>!t || !allowed.includes(t.id)) ||
      requested.filter(t=>item.dressingIds?.includes(t.baseId??t.id)).length>1 ||
      new Set(requested.map(t=>t.baseId??t.id)).size!==extras.length ||
      (item.temperatureIds.length?!item.temperatureIds.includes(temperature):temperature!=null))
      throw Error("Invalid modifier for "+item.label);
    if(!phrases.length){
      say(voice.lead);
      if(voice.lead==="lead.just")say("bridge.the");
    }
    else if(kind==="side" && ticket.main)say(extras.length?"bridge.plus":"bridge.with",", ");
    else say(voice.bridge,", ");
    say(item.fragmentId);
    if(temperature && item.temperatureIds.length>1 &&
      (kind!=="drink" || item.askTemperature || temperature!==item.defaultTemperatureId))
      say("temperature."+temperature,", ");
    let total=item.priceCents;
    let ingredients=item.ingredientCents;
    const separate=t=>t.portion==="side" || t.portion==="none" || t.id==="no-tomato";
    for(const detached of [false,true]){
      const group=requested.filter(t=>separate(t)===detached);
      group.forEach((t,i)=>{
        if(!i && !detached)say("bridge.with",", ");
        if(i>0 && i===group.length-1)say("bridge.and");
        say("topping."+t.id,(!i && detached || i>0 && i<group.length-1)?", ":" ");
        total+=t.priceCents;
        ingredients+=t.ingredientCents;
      });
    }
    cents+=total;
    cost+=ingredients;
    labels.push({kind,id:row.id,amount:1,total});
  }
  if(phrases.length)say(voice.close,", ");
  return {voiceId,cents,cost,labels,phrases,text:phrases.map(p=>p.prefix+p.word).join("")};
}

export function selection(item){
  return {id:item.id,temperature:item.defaultTemperatureId,toppings:[]};
}
