// Model deliberate swipes. The server sends pairs of cut endpoints. Each
// stroke reports press, midpoint and release on the 1024-stride board.
export function visualAnswer(challenge) {
  const {kind,sequence,target}=challenge;
  if(challenge.stains)return sequence.flatMap((dot,i)=>challenge.stains.hp[i]>challenge.stains.power?[dot+262144,dot+262144]:[dot+262144]);
  if(challenge.recipe?.serving && !sequence.length)return challenge.parts.map((_,i)=>i%challenge.recipe.serving.seats.length+1);
  if(challenge.conversation && !sequence.length){
    const c=challenge.conversation;
    // Simulate a reader remembering the guest's last request using only
    // the public line. A correction supersedes the first item mentioned.
    const remember=list=>list.reduce((best,text,i)=>c.line.toLowerCase().lastIndexOf(text.toLowerCase())>
      (best===-1?-1:c.line.toLowerCase().lastIndexOf(list[best].toLowerCase()))?i:best,-1);
    // A guest can attach one detail in a separate request. Match the
    // longest whole phrase so "medium rare" cannot turn into "medium".
    const request=c.line.toLowerCase().replace(/ (?:with (?:a little )?|and add |could you add )/g,", ");
    const modifier=c.modifiers.findIndex(s=>request.includes(", "+s.toLowerCase()) &&
      !c.modifiers.some(long=>long.startsWith(s) && long!==s && request.includes(", "+long.toLowerCase())));
    return [Math.max(0,remember(c.choices)),c.modifiers.length?Math.max(0,modifier):-1,-1];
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
