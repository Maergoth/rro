// Compress the audio before packing the ZIP. Both formats work offline.
const utf8 = new TextEncoder();
const crcTable = Uint32Array.from({length:256},(_,value)=>{
  for(let bit=0;bit<8;bit++) value = (value>>>1)^((value&1)?0xedb88320:0);
  return value;
});
function crc32(bytes) {
  let value=0xffffffff;
  for(let i=0;i<bytes.length;i++) value=(value>>>8)^crcTable[(value^bytes[i])&255];
  return (value^0xffffffff)>>>0;
}
// Session keys stay .wav even for a compressed export. Never rename a saved take.
const flacPath=path=>path.replace(/\.wav$/,'.flac');
function scriptCsv(rows,compact=true) {
  const data = [['Line','Role','Section','Before (silent)','Record only this','After (silent)','Version','Direction','Clip ID',compact?'FLAC file':'WAV file'],
    ...rows.map((r,i)=>[i+1,r.role,r.group,r.before,r.text,r.after,r.take,r.note,r.id,compact?flacPath(r.path):r.path])];
  return '\ufeff'+data.map(fields=>fields.map(v=>'"'+String(v).replaceAll('"','""')+'"').join(',')).join('\r\n')+'\r\n';
}
function wave(samples, rate) {
  const bytes = new Uint8Array(44+samples.length*2), v = new DataView(bytes.buffer);
  for(const [at,text] of [[0,'RIFF'],[8,'WAVEfmt '],[36,'data']]) bytes.set(utf8.encode(text),at);
  for(const [at,n] of [[4,bytes.length-8],[16,16],[24,rate],[28,rate*2],[40,samples.length*2]])v.setUint32(at,n,true);
  for(const [at,n] of [[20,1],[22,1],[32,2],[34,16]])v.setUint16(at,n,true);
  for(let i=0;i<samples.length;i++)v.setInt16(44+i*2,Math.max(-32768,Math.min(32767,Math.round(samples[i]*32768))),true);
  return bytes;
}
function sessionZip(rows,actor,clips,cleaned=null) {
  return packSession(rows,actor,clips,{light:!!cleaned,cleaned});
}
async function compactZip(rows,actor,clips,light,progress) {
  const compressed=new Map();
  for(const [path,clip] of clips){
    if(progress && compressed.size%8===0)await progress(compressed.size);
    compressed.set(path,encodeFlac(clip.bytes));
  }
  if(progress)await progress(compressed.size);
  return packSession(rows,actor,clips,{light,compressed});
}
function packSession(rows,actor,clips,{light,compressed,cleaned}) {
  const date = new Date();
  const compact=!!compressed;
  const lines=rows.map(({id,text,take,path})=>{
    const clip=clips.get(path);
    return {id,text,take,file:clip?(compact?flacPath(path):path):null,durationMs:clip?.ms??0};
  });
  const manifest = {format:compact?'rro-actor-v2':'rro-actor-v1',actor,createdAt:date.toISOString(),noiseReduction:light?'light':'off',lines};
  const entries = [['manifest.json',utf8.encode(JSON.stringify(manifest,null,2))],['script.csv',utf8.encode(scriptCsv(rows,compact))]];
  for(const {path} of rows) if(clips.has(path)){
    const raw=clips.get(path).bytes;
    if(compact)entries.push([flacPath(path),compressed.get(path)]);
    else{
      entries.push([path,cleaned?cleaned.get(path):raw]);
      if(cleaned)entries.push([path.replace('audio/','originals/'),raw]);
    }
  }
  const chunks=[],directory=[];
  let offset=0, size=0;
  for(const [path,body] of entries) {
    const name=utf8.encode(path);
    const data=new Uint8Array(30+name.length), v=new DataView(data.buffer);
    v.setUint32(0,0x04034b50,true);
    v.setUint16(4,20,true);
    v.setUint16(6,0x800,true);
    v.setUint16(10,(date.getHours()<<11)|(date.getMinutes()<<5)|(date.getSeconds()>>1),true);
    v.setUint16(12,((date.getFullYear()-1980)<<9)|((date.getMonth()+1)<<5)|date.getDate(),true);
    v.setUint32(14,crc32(body),true);
    v.setUint32(18,body.length,true);
    v.setUint32(22,body.length,true);
    v.setUint16(26,name.length,true);
    data.set(name,30);
    const cd = new Uint8Array(46+name.length), w=new DataView(cd.buffer);
    w.setUint32(0,0x02014b50,true);
    w.setUint16(4,20,true);
    cd.set(data.subarray(4,30),6);
    w.setUint32(42,offset,true);
    cd.set(name,46);
    chunks.push(data,body);
    directory.push(cd);
    offset+=data.length+body.length;
    size+=cd.length;
  }
  const footer = new Uint8Array(22), e=new DataView(footer.buffer);
  e.setUint32(0,0x06054b50,true);
  e.setUint16(8,entries.length,true);
  e.setUint16(10,entries.length,true);
  e.setUint32(12,size,true);
  e.setUint32(16,offset,true);
  return new Blob([...chunks,...directory,footer],{type:'application/zip'});
}
// Read only this studio's own exports. No archive path is ever extracted to disk.
function restoreZip(rows,buffer) {
  const bytes=new Uint8Array(buffer),v=new DataView(buffer), decode=new TextDecoder();
  const u32=i=>v.getUint32(i,true),u16=i=>v.getUint16(i,true);
  const ensure=ok=>{if(!ok)throw Error('Choose an intact Voice Studio ZIP.')};
  // Released scripts can add or reorder prompts. The recording key has always
  // been the phrase ID and take number, never the row number or spoken text.
  const prompts=new Map(rows.map(r=>[r.path,r]));
  const retired=new Set(['tone.warm','tone.playful','tone.direct','tone.formal']);
  const maxRows=rows.length+retired.size;
  const end=bytes.length-22;
  ensure(end>=30 && u32(end)===0x06054b50 && u32(end+16)+u32(end+12)===end &&
    !u32(end+4) && u16(end+8)===u16(end+10) && !u16(end+20));
  const files = new Map();
  const central=u32(end+16);
  let at=0,entry=central;
  while(at<central){
    ensure(at+30<=central && u32(at)===0x04034b50 && u16(at+6)===0x800 && u16(at+8)===0 &&
      u32(at+18)===u32(at+22) && !u16(at+28));
    const start=at+30+u16(at+26);
    const name=decode.decode(bytes.subarray(at+30,start));
    const finish=start+u32(at+18);
    ensure(!files.has(name) && finish<=central && files.size<2*maxRows+2);
    const next=entry+46+u16(at+26);
    ensure(next<=end && u32(entry)===0x02014b50 && u32(entry+42)===at &&
      u32(entry+16)===u32(at+14) && u32(entry+20)===u32(at+18) && u32(entry+24)===u32(at+22) &&
      u16(entry+28)===u16(at+26) && !u32(entry+30) && decode.decode(bytes.subarray(entry+46,next))===name);
    entry=next;
    const data=bytes.subarray(start,finish);
    ensure(crc32(data)===u32(at+14));
    files.set(name,data);
    at=finish;
  }
  ensure(entry===end && files.size===u16(end+10) && files.has('manifest.json') &&
    files.get('manifest.json').length<=1024*1024 && files.has('script.csv'));
  const manifest=JSON.parse(decode.decode(files.get('manifest.json')));
  const compact=manifest.format==='rro-actor-v2';
  ensure((compact || manifest.format==='rro-actor-v1') && typeof manifest.actor==='string' &&
    (!compact || ['light','off'].includes(manifest.noiseReduction)) &&
    Array.isArray(manifest.lines) && manifest.lines.length<=maxRows);
  const clips=new Map(),seen=new Set();
  const cleanup=manifest.noiseReduction==='light';
  const paired=cleanup&&!compact;
  let skipped=0,totalBytes=0;
  for(const line of manifest.lines){
    ensure(typeof line?.id==='string' && typeof line.text==='string' && Number.isSafeInteger(line.take));
    const path='audio/'+line.id+'.'+String(line.take).padStart(2,'0')+'.wav';
    const row=prompts.get(path);
    ensure(!seen.has(path) && (row ? line.id===row.id && line.text===row.text && line.take===row.take :
      retired.has(line.id) && line.take===1));
    seen.add(path);
    if(line.file===null)continue;
    const file=compact?flacPath(path):path;
    ensure(line.file===file && files.has(file));
    const wav=compact?decodeFlac(files.get(file)):files.get(paired?path.replace('audio/','originals/'):path);
    ensure(wav && (!paired || wav.length===files.get(file).length) && wav.length>=46);
    totalBytes+=wav.length;
    ensure(totalBytes<=768*1024**2);
    const data=new DataView(wav.buffer,wav.byteOffset,wav.length);
    const d=i=>data.getUint32(i,true),w=i=>data.getUint16(i,true),rate=d(24);
    ensure(d(0)===0x46464952 && d(4)===wav.length-8 && d(8)===0x45564157 &&
      d(12)===0x20746d66 && d(16)===16 && w(20)===1 && w(22)===1 &&
      d(28)===rate*2 && w(32)===2 && w(34)===16 && d(36)===0x61746164 && d(40)===wav.length-44 &&
      rate>=8000 && rate<=96000 && wav.length<=44+rate*26 && wav.length%2===0);
    // Retired takes stay in the original ZIP. Never add them to a guest voice.
    if(!row){skipped++;continue}
    const ms=Math.round((wav.length-44)*500/rate);
    ensure(!compact || line.durationMs===ms);
    clips.set(path,{bytes:compact?wav:wav.slice(),ms});
  }
  ensure(clips.size+skipped>0 && files.size===(clips.size+skipped)*(paired?2:1)+2);
  return {actor:manifest.actor.slice(0,60),clips,cleanup,skipped};
}
