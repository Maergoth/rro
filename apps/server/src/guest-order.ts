import {phrase} from "./guest-cadence.js";

type Course="drink"|"starter"|"main"|"side"|"dessert"|"refill";
type Request={
  part:Course,item:string,other:string,detail:string,style:string,group:boolean,seed:Uint8Array,
  singleExtra?:string,accompaniment?:string
};

const filler=["bridge.um","bridge.uh","bridge.let-me-see","bridge.thought","filler.hmm","filler.well",
  "filler.oh","filler.okay","filler.lets-see","filler.think","filler.you-know","filler.right",
  "filler.yeah","filler.sure","filler.so","filler.gosh"];
const openings=["lead.have","lead.like","lead.just","lead.could","lead.can","lead.mine",
  "lead.take","lead.try","lead.go-with","lead.could-have","bridge.id-love","lead.settled"];
const endings=["close.thanks","close.thank-you","close.much","close.perfect","close.thatll-do",
  "close.all-set","close.thats-all","close.that-is-it","close.appreciate","close.all-good"];
const pauses=["aside.lost","aside.torn","aside.everything","aside.usual","aside.friends",
  "aside.last-time","aside.new","aside.look","aside.back"];
const plateJokes=["joke.sharing","joke.share","joke.doctor","joke.button"];
const lower=(s:string)=>/^(New York|New Orleans|Greek|Caesar|Denver|Philly|Cobb|I[’ ])/u.test(s)?s:s[0]!.toLowerCase()+s.slice(1);

// Keep requests deterministic across release, reconnect, replay and grading.
// Speech can change how the order sounds, never its contents or answer key.
export function orderLine({part,item,other,detail,style,group,seed,singleExtra,accompaniment}:Request){
  const pick=(at:number,list:string[])=>phrase(list[seed[at]!%list.length]!);
  const refill=part==="refill",drink=part==="drink"||refill,side=part==="side";
  const share=group && (part==="starter"||part==="dessert");
  const plural=/\b(fries|rings|potatoes|wedges|pickles|beans|vegetables|sprouts|plantains|biscuits|peas|noodles|grits|browns|skewers|chops|fajitas|cookies|tacos|churros|nachos|wings|sticks|cakes|dumplings|peppers|mushrooms|beignets|quarters|leeks|onions|pancakes|shallots|eggs|cannoli)$/i.test(item);
  const article=phrase("bridge.the");
  const drinkArticle=phrase(/^[aeiou]/i.test(item)?"bridge.an":"bridge.a");
  const noun=lower(item);
  // One incident at most per turn. A direct guest tends to get to the
  // point, a playful one is more likely to hang around for a reaction.
  const event=seed[0]!/256;
  const joke=event<(style==="Playful" ? .32 : style==="Direct" ? .08 : .18);
  const aside=!joke && event<(style==="Playful" ? .46 : style==="Direct" ? .14 : .34);
  const correction=!joke && !aside && !refill && other!==item && seed[1]!<35;
  let prefix="";
  if(aside){
    const available=refill?["aside.thirsty","aside.usual"]:drink?[...pauses,"aside.thirsty"]:
      part==="dessert"?[...pauses,"aside.space"]:[...pauses,"aside.smell"];
    prefix=pick(2,available);
  }else if(!correction && !joke && seed[2]!<88){
    const links=side?["bridge.with-that","bridge.plus","bridge.with","bridge.and-then","bridge.and",
      "bridge.um-and","bridge.uh-and","bridge.also"]:refill?["bridge.also","bridge.and"]:[];
    prefix=pick(3,[...filler,...links]);
  }

  let spoken:string;
  let bare=false,split=false;
  const form=seed[4]!%10;
  if(correction){
    const change=pick(5,["bridge.correction","bridge.or-rather","bridge.sorry"]);
    spoken=other+"… "+lower(change)+" "+lower(article)+" "+noun;
  }else if(refill){
    spoken=pick(5,["lead.refill","lead.another","lead.one-more"])+" "+noun;
  }else if(side && prefix){
    spoken=article+" "+noun;
  }else if(form===0){
    spoken=item;
    bare=true;
  }else if(side){
    const start=pick(5,["bridge.for-side","bridge.for-me","lead.just","lead.could-have","lead.take","bridge.the"]);
    spoken=start+" "+(start===article?"":lower(article)+" ")+noun;
  }else if(form===1){
    spoken=article+" "+noun;
    bare=true;
  }else if(form===2 && share && !joke){
    spoken=phrase("lead.split")+" "+lower(article)+" "+noun;
    split=true;
  }else if(form===3 && part!=="main"){
    const course=part==="drink"?["lead.drink","bridge.to-drink"]:
      part==="dessert"?["lead.dessert","bridge.for-dessert"]:
      ["lead.start","bridge.to-start",...(share?["bridge.for-table"]:[])];
    const intro=pick(5,course);
    spoken=intro+" "+(intro.endsWith(" the")?"":lower(article)+" ")+noun;
  }else{
    const intro=pick(5,openings);
    const determiner=drink && form%2===0?drinkArticle:plural && form===5?phrase("bridge.some"):article;
    spoken=intro+" "+(intro.endsWith(" the")?"":lower(determiner)+" ")+noun;
  }
  // A correction or a long customized plate is already a memory challenge.
  // Keep multi-part answers in the same order as the recall choices.
  let end=/^(Could |Can )/.test(spoken)?"?":".";
  if(singleExtra && !accompaniment && !correction && !joke && seed[8]!<128){
    const little=/^(cream|sugar|butter|honey|gravy|cinnamon|ranch|chili|chili flakes|sour cream)$/i.test(singleExtra);
    const add=pick(9,["bridge.with","bridge.and-add","bridge.could-you",...(little?["bridge.little"]:[])]);
    if(add.startsWith("Could")){
      spoken+=end+" "+add+" "+lower(singleExtra);
      end="?";
    }else spoken+=" "+lower(add)+" "+lower(singleExtra);
  }else if(detail)spoken+=", "+detail.toLowerCase();

  if(accompaniment)spoken+=", "+lower(phrase("bridge.with"))+" "+lower(accompaniment);
  if(prefix)spoken=prefix+" "+(/[.!?]$/.test(prefix)?spoken:lower(spoken));
  if(joke){
    const lines=refill?["joke.sip","joke.leak","joke.cheers"]:drink?
      ["joke.cheers","joke.doctor",...(/coffee|espresso|latte|mocha|brew/i.test(item)?["joke.coffee"]:[])]:
      part==="dessert"?[...plateJokes,"joke.budget","joke.birthday",...(/cream|sundae|split|sorbet|mousse|pudding/i.test(item)?["joke.spoon"]:[]),
        ...(/brûlée|tiramisu|beignets|cannoli/i.test(item)?["joke.finger"]:[])]:
      side?[...plateJokes,...(/fries|potato/i.test(item)?["joke.vegetable"]:[]),...(group?["joke.tax"]:[])]:
      [...plateJokes,"joke.fold","joke.dishes","joke.meeting",...(group?["joke.vote","joke.tax"]:[])];
    const quip=pick(10,lines);
    const thanks=seed[11]!<96?" "+pick(12,["close.thanks","close.much","close.thank-you"]):"";
    return spoken+end+" "+quip+thanks;
  }
  if(correction && seed[8]!<128)return spoken+" "+phrase("bridge.instead")+" "+phrase("close.thanks").toLowerCase();
  if(refill && seed[9]!<96){
    const extra=pick(10,["bridge.as-well","bridge.too","close.when-you-can"]);
    return spoken+" "+(extra.endsWith(",")?extra+" "+lower(phrase("close.please")):extra).replace(/\.$/,end);
  }
  if(bare && !detail && !prefix && seed[9]!<128){
    return spoken+" "+pick(10,["close.be-great","close.for-me",...(!plural?["close.sounds-good"]:[]),
      ...(share?["close.share"]:[]),...(drink||part==="starter"?["close.start"]:[])]);
  }
  if(!detail && !drink && !side && !split && seed[13]!<12)return spoken+end+" "+phrase("bridge.no-extras")+", "+lower(phrase("close.please"));
  if(detail && seed[13]!<60)return spoken+", "+phrase("close.if-possible").replace(/\.$/,end);
  if(seed[14]!<96)return spoken+", "+lower(phrase("close.please")).replace(/\.$/,end);
  if(seed[14]!<148)return spoken+end;
  return spoken+end+" "+pick(15,drink||part==="starter"||part==="main"?["close.thanks","close.thank-you",
    "close.for-now","close.much","close.appreciate"]:endings);
}
