// Keep the studio offline. A stored ZIP needs no codec and every clip stays lossless.
const utf8 = new TextEncoder();
const crcTable = Uint32Array.from({length:256},(_,value)=>{
  for(let bit=0;bit<8;bit++) value = (value>>>1)^((value&1)?0xedb88320:0);
  return value;
});
function crc32(bytes) {
  let value=0xffffffff;
  for(const b of bytes) value=(value>>>8)^crcTable[(value^b)&255];
  return (value^0xffffffff)>>>0;
}
function scriptCsv(rows) {
  const data = [['Line','Role','Section','Before (silent)','Record only this','After (silent)','Version','Direction','Clip ID','WAV file'],
    ...rows.map((r,i)=>[i+1,r.role,r.group,r.before,r.text,r.after,r.take,r.note,r.id,r.path])];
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
  const date = new Date();
  const lines=rows.map(({id,text,take,path})=>{
    const clip=clips.get(path);
    return {id,text,take,file:clip?path:null,durationMs:clip?.ms??0};
  });
  const manifest = {format:'rro-actor-v1',actor,createdAt:date.toISOString(),noiseReduction:cleaned?'light':'off',lines};
  const entries = [['manifest.json',utf8.encode(JSON.stringify(manifest,null,2))],['script.csv',utf8.encode(scriptCsv(rows))]];
  for(const {file} of lines) if(file){
    const raw=clips.get(file).bytes;
    entries.push([file,cleaned?cleaned.get(file):raw]);
    if(cleaned)entries.push([file.replace('audio/','originals/'),raw]);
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
  const ensure=ok=>{if(!ok)throw Error('Choose an intact ZIP exported by this version of the studio.')};
  const end=bytes.length-22;
  ensure(end>=30 && u32(end)===0x06054b50 && u32(end+16)+u32(end+12)===end);
  const files = new Map();
  let at=0;
  while(at<u32(end+16)){
    ensure(u32(at)===0x04034b50 && u16(at+8)===0 && u32(at+18)===u32(at+22));
    const start=at+30+u16(at+26);
    const name=decode.decode(bytes.subarray(at+30,start));
    const finish=start+u32(at+18);
    ensure(!files.has(name) && finish<=u32(end+16) && files.size<2*rows.length+2);
    const data=bytes.subarray(start,finish);
    ensure(crc32(data)===u32(at+14));
    files.set(name,data);
    at=finish;
  }
  ensure(files.size===u16(end+10) && files.has('manifest.json') && files.has('script.csv'));
  const manifest=JSON.parse(decode.decode(files.get('manifest.json')));
  ensure(manifest.format==='rro-actor-v1' && typeof manifest.actor==='string' && manifest.lines.length===rows.length);
  const clips=new Map();
  const cleanup=manifest.noiseReduction==='light';
  for(const [i,row] of rows.entries()){
    const line=manifest.lines[i];
    ensure(line.id===row.id && line.text===row.text && line.take===row.take);
    if(line.file===null)continue;
    ensure(line.file===row.path && files.has(row.path));
    const wav=files.get(cleanup?row.path.replace('audio/','originals/'):row.path);
    ensure(wav && wav.length===files.get(row.path).length);
    const p=wav.byteOffset,rate=u32(p+24);
    ensure(wav.length>=46 && u32(p)===0x46464952 && u32(p+8)===0x45564157 &&
      u16(p+20)===1 && u16(p+22)===1 && u16(p+34)===16 && u32(p+40)===wav.length-44 &&
      rate>=8000 && rate<=96000 && wav.length<=44+rate*26 && wav.length%2===0);
    clips.set(row.path,{bytes:wav.slice(),ms:Math.round((wav.length-44)*500/rate)});
  }
  ensure(clips.size && files.size===clips.size*(cleanup?2:1)+2);
  return {actor:manifest.actor.slice(0,60),clips,cleanup};
}
