// A short listen-through before committing to a full session. Mirror the
// producer's 10 ms energy blocks and 60/100 ms consonant margins.
function auditionClip(wav){
  const input=new DataView(wav.buffer,wav.byteOffset,wav.byteLength),rate=input.getUint32(24,true);
  const pcm=new Float32Array((wav.length-44)/2);
  let mean=0;
  for(let i=0;i<pcm.length;i++)mean+=(pcm[i]=input.getInt16(44+i*2,true)/32768);
  mean/=pcm.length;
  const block=Math.floor(rate/100), levels=[];
  for(let i=0;i+block<=pcm.length;i+=block){
    let sum=0;
    for(let j=i;j<i+block;j++)sum+=(pcm[j]-mean)**2;
    levels.push(Math.sqrt(sum/block));
  }
  const threshold=Math.max(.001,Math.max(...levels)*.03);
  const first=levels.findIndex(x=>x>threshold), last=levels.findLastIndex(x=>x>threshold);
  return {rate,pcm:first<0?pcm:pcm.subarray(Math.max(0,first-6)*block,(last+11)*block)};
}
const auditions=[
  ['Quick order','lead.just','item.fries','close.please'],
  ['The cola','bridge.the','item.cola','close.please'],
  ['Just the cola','lead.just','bridge.the','item.cola','close.thanks'],
  ['Thinking aloud','aside.lost','filler.oh','bridge.the','item.house','close.for-me'],
  ['Refill with a joke','lead.one-more','item.cola','joke.leak','close.much'],
  ['Drink','lead.drink','item.black-tea','temperature.hot','close.thanks'],
  ['Burger & fries','lead.have','item.house','temperature.medium','topping.no-tomato','bridge.with','item.fries','close.please'],
  ['Second thought','bridge.um','bridge.thought','lead.dessert','item.apple-pie','close.thanks']
];
let orderAudio,orderURL;
function stopOrder(){
  if(orderAudio){
    orderAudio.onended=null;orderAudio.pause();orderAudio=null;URL.revokeObjectURL(orderURL);
  }
  $('listen').textContent='Play order';
}
function orderRows(){
  return auditions[Number($('sample').value)].slice(1).map(id=>rows.findIndex(r=>r.id===id&&r.take===1));
}
function showOrder(){
  stopOrder();
  const list=$('orderLines');
  list.replaceChildren();
  let missing=0;
  for(const i of orderRows()){
    const r=rows[i], got=clips().has(r.path), b=node('button',r.text,got?'has':'');
    b.append(node('span',got?'✓':'＋'));
    b.onclick=()=>{$('audition').close();go(i)};
    if(!got)missing++;
    list.append(b);
  }
  $('listen').disabled=!!missing;
  $('listenNote').textContent=missing?'Record '+missing+' more '+(missing===1?'line':'lines')+' to hear this order.':'Ready · In-game pacing';
}
auditions.forEach(([name],i)=>$('sample').add(new Option(name,String(i))));
$('testOrder').onclick=()=>{
  stopPlay();showOrder();$('audition').showModal();
};
$('audition').onclose=stopOrder;
$('sample').onchange=showOrder;
$('listen').onclick=()=>{
  if(orderAudio){stopOrder();return}
  const selected=orderRows();
  const parts=selected.map(i=>{
    const clip=clips().get(rows[i].path);
    return auditionClip(current.cleanup?processed(clip):clip.bytes);
  });
  const rate=parts[0].rate;
  const gaps=selected.map((row,i)=>i+1===parts.length?0:
    Math.round(rate*(rows[row].joinMs??rows[selected[i+1]].joinMs??1000)/1000));
  const samples=new Float32Array(parts.reduce((n,p,i)=>n+p.pcm.length+gaps[i],0));
  let at=0;
  for(const [i,part] of parts.entries()){samples.set(part.pcm,at);at+=part.pcm.length+gaps[i]}
  orderURL=URL.createObjectURL(new Blob([wave(samples,rate)],{type:'audio/wav'}));
  orderAudio=new Audio(orderURL);orderAudio.onended=stopOrder;
  $('listen').textContent='Stop';
  orderAudio.play().catch(()=>{stopOrder();$('listenNote').textContent='Playback failed. Check your audio output.'});
};
