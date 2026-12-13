// Model deliberate swipes. The server sends pairs of cut endpoints. Each
// stroke reports press, midpoint and release on the 1024-stride board.
export function visualAnswer(challenge) {
  const {kind,sequence,target}=challenge;
  if(kind==="sear")return [target,challenge.recipe?.action==="baste"?3:challenge.recipe?.action==="onion"?180:90];
  if(kind!=="prep")return sequence.length?[...sequence]:[target];
  const strokes=[];
  for(let i=0;i<sequence.length;i+=2) {
    const start=sequence[i],end=sequence[i+1];
    strokes.push(start,(start+end)/2,end);
  }
  return strokes;
}
