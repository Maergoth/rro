// Direction for human actors only. These pieces never go into the audio or caption.
const dialogue = {
  'lead.have':['“What can I get you?”','house burger with fries, please.'],
  'lead.just':['“Anything else for you?”','the burger, please.'],
  'lead.could':['“Are you ready to order?”','chicken club with a side salad?'],
  'lead.like':['“What looks good to you?”','garlic ribeye, medium rare.'],
  'lead.can':['“Have you decided?”','lemon chicken skillet, please?'],
  'lead.mine':['“And for you?”','double smash burger.'],
  'lead.another':['“Can I get you a refill?”','lemonade would be great.'],
  'lead.start':['“Would you like an appetizer?”','crab cakes.'],
  'lead.dessert':['“Anything sweet tonight?”','apple pie with a scoop of vanilla.'],
  'lead.drink':['“Can I bring you something first?”','ginger pear sparkler.'],
  'bridge.with':['I’ll have the steak sandwich','a side salad, please.'],
  'bridge.plus':['I’d like the grilled chicken burger,','fries with extra cheddar.'],
  'bridge.also':['That’s it for me.','could we get some water for the table?'],
  'bridge.correction':['I’ll have the cola.','a ginger ale, please.'],
  'bridge.for-me':['“And what would you like?”','the cedar salmon, please.'],
  'bridge.no-extras':['“Anything on the burger?”','“All right, I’ll put that in.”'],
  'close.please':['“Would you like a refill?”','“Of course. I’ll grab that now.”'],
  'close.thanks':['That’s everything.','“Great, I’ll take those menus.”'],
  'close.thats-all':['“Anything else?”','“I’ll get that started for you.”'],
  'joke.sharing':['I’ll have the banana split.','“One spoon, coming right up.”'],
  'joke.share':['I’m getting the last piece of pie.','“I’ll bring you a fork.”'],
  'joke.doctor':['Extra whipped cream, please.','“I won’t tell.”'],
  'tone.warm':['“Hi, thanks for seating us.”','“Pretty good, thanks!”'],
  'tone.playful':['“We’ve been waiting all week for this.”','“We’re starving!”'],
  'tone.direct':['“We’re ready to order.”','“I’ll have the steak.”'],
  'tone.formal':['“Good evening.”','“Yes, a glass of the house red.”'],
  'temperature.iced':['“How would you like your tea?”','with a lemon wedge, please.'],
  'temperature.chilled':['“How would you like the glass?”','if that’s possible.'],
  'temperature.ambient':['“How would you like the water?”','would be great, thanks.'],
  'temperature.warm':['“How would you like the pie?”','with a scoop of vanilla.'],
  'temperature.cold':['“How do you take your black tea?”','with a lemon wedge.'],
  'temperature.hot':['“How would you like your tea?”','with honey, please.'],
  'temperature.extra-hot':['“How do you like your latte?”','if you can, thanks.'],
  'temperature.frozen':['“How would you like your drink?”','would be perfect.'],
  'temperature.soft':['“How do you like your butter?”','a little, please.']
};
const pauses={
  'bridge.um':[['“What would you like?”','I’ll have the burger.'],['I think I’ll try the…','peppercorn steak.'],['“Have you picked a side?”','the onion rings, please.']],
  'bridge.uh':[['“What can I get you?”','a lemonade, please.'],['Could I get the…','chicken club?'],['“What else?”','some fries, too.']],
  'bridge.uh-and':[['One house burger.','a cola, please.'],['I’ll have the house red.','let’s split the nachos.'],['The fries look good.','a side salad, too.']],
  'bridge.um-and':[['I’ll have the crab cakes.','one ginger ale.'],['We’ll start with the soup.','what’s the special?'],['A shake for me.','extra whipped cream!']],
  'bridge.and':[['I’d like bacon','cheddar on the burger.'],['I’ll have the steak','maybe the roasted potatoes.'],['A slice of apple pie','a scoop of vanilla, please.']],
  'bridge.let-me-see':[['“Would you like a side?”','the fries sound good.'],['“Do you know what you’d like?”','I think I’ll try the salmon.'],['“Any dessert?”','oh, the lemon tart!']],
  'bridge.thought':[['I was going to get the soup.','I’ll take the salad.'],['Just water for me.','could I try that peach tea?'],['I’m fine, thanks.','yes, I’d love a refill.']]
};
const lower = s=>/^(New York|New Orleans|Greek|Caesar|Denver|Philly|Cobb)\b/.test(s)?s:s[0].toLowerCase()+s.slice(1);
export function context(row,take,items){
  const {id,kind}=row;
  if(dialogue[id])return dialogue[id];
  if(pauses[id])return pauses[id][take-1];
  if(kind==='temperature')return ['“How would you like your steak?”','with roasted potatoes, please.'];
  const code=id.split('.')[1];
  if(kind==='topping'){
    const dish=items.find(i=>i.modifierIds.includes(code)) || (code==='sliced-tomato'?items.find(i=>i.id==='house'):null);
    if(!dish)throw Error('Add a recording context for '+id);
    if(code==='no-tomato')return ['I’ll have the house burger,','and extra pickles, please.'];
    const separate=code.startsWith('side-');
    return ['Could I get the '+lower(dish.label)+(separate?',':' with'),separate?'if that’s possible?':'please?'];
  }
  const dish=items.find(i=>i.fragmentId===id) || (id==='item.tasting-duo'?items.find(i=>i.id==='tasting'):null);
  if(!dish)throw Error('Add a recording context for '+id);
  switch(dish.kind){
    case 'drink':return ['To drink, I’ll have the',dish.askTemperature?'hot, please.':'to start, please.'];
    case 'starter':return ['Could we start with the','for the table?'];
    case 'side':{
      const main=items.find(i=>i.defaultSideId===dish.id);
      return main?['I’ll have the '+lower(main.label)+' with','please.']:['“Which side would you like?”','would be great, thanks.'];
    }
    case 'dessert':return ['I think I’ll try the','for dessert, please.'];
    case 'main':{
      const side=items.find(i=>i.id===dish.defaultSideId);
      return ['I’ll have the',side?'with '+lower(side.label)+', please.':'for me, thanks.'];
    }
  }
  throw Error('Missing cue '+id);
}
