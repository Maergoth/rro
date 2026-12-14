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
      entry.kind==="quantity" || (phrases.length && ["bridge","close"].includes(entry.kind))?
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
    const quantity=row.quantity??1;
    if(!item.quantityIds.includes(quantity===1?"one":quantity===2?"two":"") ||
      extras.length>item.maxToppings || new Set(extras).size!==extras.length ||
      extras.some(id=>!item.toppingIds.includes(id)) ||
      (item.temperatureIds.length?!item.temperatureIds.includes(row.temperature):row.temperature!=null))
      throw Error("Invalid modifier for "+item.label);
    if(!phrases.length)say(voice.lead);
    else if(kind==="side" && ticket.main)say(extras.length?"bridge.plus":"bridge.with",", ");
    else say(voice.bridge,", ");
    say(item.fragmentId);
    if(quantity>1)say("quantity.two",", ");
    if(row.temperature)say("temperature."+row.temperature,", ");
    if(kind==="side" && ticket.main && !extras.length)say("bridge.side");
    const amount=kind==="side" && ticket.main?ticket.main.quantity??1:quantity;
    let total=item.priceCents;
    let ingredients=item.ingredientCents;
    extras.forEach((id,i)=>{
      if(i===0)say("bridge.with",", ");
      else if(i===extras.length-1)say("bridge.and");
      say("topping."+id,i>0 && i<extras.length-1?", ":" ");
      total+=find(catalog.toppings,id).priceCents;
      ingredients+=find(catalog.toppings,id).ingredientCents;
    });
    cents+=total*amount;
    cost+=ingredients*amount;
    labels.push({kind,id:row.id,amount,total:total*amount});
  }
  if(phrases.length)say(voice.close,", ");
  return {voiceId,cents,cost,labels,phrases,text:phrases.map(p=>p.prefix+p.word).join("")};
}

export function selection(item){
  return {id:item.id,temperature:item.defaultTemperatureId,quantity:1,toppings:[]};
}
