// Verify only what a player can see on each card, including replacements.
export function inspectCards(submit){
  let result=submit({});
  for(let i=0;result.idCard && i<48;i++){
    const {today,born,expires,photoKey,partyId,seat,number}=result.idCard;
    const age=Number(today.slice(0,4))-Number(born.slice(0,4))-Number(today.slice(5)<born.slice(5));
    const valid=age>=21 && expires>=today && photoKey===partyId+"/"+(seat-1);
    result=submit({idNumber:number,idDecision:valid?"accept":"refuse"});
    if(!result.idResult?.correct)throw new Error("Correct ID decision failed: "+JSON.stringify(result));
  }
  if(!result.idsChecked)throw new Error("ID check did not finish.");
  return result;
}

// Simulate reading the same facial reactions available to the player.
export function greetingPicks({approaches},target=100){
  const smiles=approaches.filter(a=>a.preference>0);
  const frowns=approaches.filter(a=>a.preference<0);
  return (target>50?smiles:target<50?frowns:[smiles[0],frowns[0]]).map(a=>a.id);
}

// Fill first, then immerse the tea bag. The two holds cannot overlap.
export function pourTime(challenge) {
  return challenge.target+(challenge.brew?.steepMs??0);
}

// Keep commits one complete training glass, including any later taps.
export function practicePour({challenge,drink},first=visualAnswer(challenge)){
  if(drink.well){
    const {ingredients,garnish,blendMs,iceScoops,shakeStrokes}=drink.well;
    return {pours:ingredients.map(p=>({id:p.id,ms:Math.round(p.ml*1000/p.mlPerSec)})),garnish,blendMs,iceScoops,shakeStrokes};
  }
  return [first,...drink.more.map(step=>step.sequence)].map(inputs=>({
    inputs,elapsedMs:inputs.at(-1)+(challenge.brew?.method==="tea"?inputs[2]:0)
  }));
}

// Model deliberate swipes. The server sends pairs of cut endpoints. Each
// stroke reports press, midpoint and release on the 1024-stride board.
export function visualAnswer(challenge) {
  const {kind,sequence,target}=challenge;
  if(challenge.stains)return sequence.flatMap((dot,i)=>Array(Math.ceil(challenge.stains.hp[i]/challenge.stains.power)).fill(dot+262144));
  if(challenge.recipe?.serving && !sequence.length)return challenge.parts.map((_,i)=>i%challenge.recipe.serving.seats.length+1);
  if(challenge.conversation && !sequence.length){
    const c=challenge.conversation;
    if(c.greeting)return greetingPicks(c.greeting);
    // Simulate a reader remembering the guest's last request using only
    // the public line. A correction supersedes the first item mentioned.
    const remember=list=>list.reduce((best,text,i)=>c.line.toLowerCase().lastIndexOf(text.toLowerCase())>
      (best===-1?-1:c.line.toLowerCase().lastIndexOf(list[best].toLowerCase()))?i:best,-1);
    // A guest can attach one detail in a separate request. Match the
    // longest whole phrase so "medium rare" cannot turn into "medium".
    const request=c.line.toLowerCase().replace(/ (?:with (?:a little )?|and add |could you add )/g,", ");
    const modifier=c.modifiers.findIndex(s=>request.includes(", "+s.toLowerCase()) &&
      !c.modifiers.some(long=>long.startsWith(s) && long!==s && request.includes(", "+long.toLowerCase())));
    const response=[Math.max(0,remember(c.choices)),c.modifiers.length?Math.max(0,modifier):-1,-1];
    if(c.withSide){
      const sides=c.menu.filter(row=>row.category==="sides");
      const side=sides[Math.max(0,remember(sides.map(row=>row.label)))];
      const detail=side.modifiers.findIndex(label=>request.includes(", "+label.toLowerCase()));
      response.push(side.id,side.modifiers.length?Math.max(0,detail):-1);
    }
    return response;
  }
  if(kind==="sear")return [target,challenge.recipe?.action==="baste"?3:challenge.recipe?.action==="onion"?180:90];
  if(kind!=="prep")return sequence.length?[...sequence]:[target];
  const strokes=[];
  for(let i=0;i<sequence.length;i+=2) {
    const start=sequence[i],end=sequence[i+1];
    strokes.push(start,(start+end)/2,end);
  }
  return strokes;
}
