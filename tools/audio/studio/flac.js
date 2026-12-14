// A small, self-contained FLAC profile for the studio's original mono PCM16.
// Fixed blocks, no resampling. Only read files in the exact profile we write.
const {encodeFlac,decodeFlac}=(()=>{
  const block=1024, header=42;
  function check(ok){
    if(!ok)throw Error('Invalid or unsupported Voice Studio audio.');
  }
  function validate(count,rate){
    check(Number.isInteger(count) && rate>=8000 && rate<=96000 && count>0 && count<=rate*13);
  }
  function waveHeader(v,count,rate){
    v.setUint32(0,0x52494646);v.setUint32(8,0x57415645);
    v.setUint32(12,0x666d7420);v.setUint32(36,0x64617461);
    for(const [at,n] of [[4,count*2+36],[16,16],[24,rate],[28,rate*2],[40,count*2]])v.setUint32(at,n,true);
    for(const [at,n] of [[20,1],[22,1],[32,2],[34,16]])v.setUint16(at,n,true);
  }
  function crcTable(width,poly){
    const mask=(1<<width)-1;
    return Uint16Array.from({length:256},(_,i)=>{
      let value=i<<(width-8);
      for(let n=0;n<8;n++)value=((value<<1)^((value&(1<<(width-1)))?poly:0))&mask;
      return value;
    });
  }
  const crc8=crcTable(8,0x07),crc16=crcTable(16,0x8005);
  function checksum(bytes,start,end,table){
    let sum=0;
    if(table===crc8)for(let i=start;i<end;i++)sum=table[sum^bytes[i]];
    else for(let i=start;i<end;i++)sum=((sum<<8)&65535)^table[(sum>>8)^bytes[i]];
    return sum;
  }
  // The 13 s cap keeps the fixed-block frame number below 2048 (one or
  // two UTF-8 bytes). The sample rate comes from STREAMINFO.
  function frameHeader(number,length){
    const id=number<128?[number]:[192|(number>>6),128|(number&63)];
    const bytes=[255,248,0x70,8,...id,(length-1)>>8,(length-1)&255];
    bytes.push(checksum(bytes,0,bytes.length,crc8));
    return bytes;
  }
  function predict(s,i,order){
    switch(order){
      case 0:return 0;
      case 1:return s[i-1];
      case 2:return 2*s[i-1]-s[i-2];
      case 3:return 3*(s[i-1]-s[i-2])+s[i-3];
      case 4:return 4*(s[i-1]+s[i-3])-6*s[i-2]-s[i-4];
    }
  }
  function writeBlock(bytes,v,at,s,n,residual){
    let i=1;
    while(i<n && s[i]===s[0])i++;
    if(i===n){
      bytes[at]=0; // Constant
      v.setInt16(at+1,s[0]);
      return at+3;
    }
    // Choose the fixed predictor with the smallest mean absolute error.
    // Equal windows keep higher orders from winning just by skipping samples.
    if(n>8){
      const error=[0,0,0,0,0];
      for(i=4;i<n;i++){
        const d1=s[i]-s[i-1],d2=d1-s[i-1]+s[i-2],d3=d2-s[i-1]+2*s[i-2]-s[i-3];
        error[0]+=Math.abs(s[i]);
        error[1]+=Math.abs(d1);
        error[2]+=Math.abs(d2);
        error[3]+=Math.abs(d3);
        error[4]+=Math.abs(d3-s[i-1]+3*(s[i-2]-s[i-3])+s[i-4]);
      }
      const order=error.indexOf(Math.min(...error));
      // Approximate the optimal Rice parameter for Laplacian residuals.
      const k=Math.min(14,Math.max(0,Math.floor(Math.log2(1.386*error[order]/(n-4)))));
      let bits=order*16+10+(1+k)*(n-order);
      for(i=order;i<n;i++){
        const diff=s[i]-predict(s,i,order);
        residual[i]=(diff<<1)^(diff>>31);
        bits+=residual[i]>>>k;
      }
      if(bits<n*16){
        bytes[at++]=(8+order)<<1;
        for(i=0;i<order;i++,at+=2)v.setInt16(at,s[i]);
        // Rice method 0, partition order 0, then the four-bit parameter.
        bytes[at]=k>>2;
        bytes[at+1]=(k&3)<<6;
        let bit=at*8+10;
        const marker=1<<k;
        for(i=order;i<n;i++){
          bit+=residual[i]>>>k; // Unary zeros are already in the buffer.
          const pos=bit>>3;
          const word=(marker|(residual[i]&(marker-1)))<<(23-k-(bit&7));
          bytes[pos]|=word>>>16;
          bytes[pos+1]=word>>>8;
          bytes[pos+2]=word;
          bit+=1+k;
        }
        return (bit+7)>>3;
      }
    }
    bytes[at++]=2; // Verbatim is smaller for short or noisy blocks.
    for(i=0;i<n;i++,at+=2)v.setInt16(at,s[i]);
    return at;
  }
  function encodeFlac(wav){
    check(wav instanceof Uint8Array && wav.length>=46);
    const input=new DataView(wav.buffer,wav.byteOffset,wav.length);
    const rate=input.getUint32(24,true),count=(wav.length-44)/2;
    validate(count,rate);
    const prefix=new Uint8Array(44);
    waveHeader(new DataView(prefix.buffer),count,rate);
    check(prefix.every((b,i)=>b===wav[i]));
    const bytes=new Uint8Array(header+count*2+12*Math.ceil(count/block));
    const v=new DataView(bytes.buffer);
    v.setUint32(0,0x664c6143);v.setUint32(4,0x80000022); // fLaC + last STREAMINFO
    v.setUint16(8,block);v.setUint16(10,block);
    v.setUint32(18,(rate<<12)|(15<<4));v.setUint32(22,count);
    // Zero frame size bounds and MD5 indicate unknown. Each frame has CRC16.
    const samples=new Int16Array(block),residual=new Uint32Array(block);
    let at=header;
    for(let base=0;base<count;base+=block){
      const n=Math.min(block,count-base),start=at;
      const frame=frameHeader(base/block,n);
      bytes.set(frame,at);at+=frame.length;
      for(let i=0;i<n;i++)samples[i]=input.getInt16(44+2*(base+i),true);
      at=writeBlock(bytes,v,at,samples,n,residual);
      v.setUint16(at,checksum(bytes,start,at,crc16));at+=2;
    }
    return bytes.slice(0,at);
  }
  function readBlock(bytes,v,at,s,n){
    const type=bytes[at++];
    check(at+4<=bytes.length); // At least one sample or coding header, plus CRC.
    if(type===0){
      s.fill(v.getInt16(at),0,n);
      return at+2;
    }
    const order=type===2?n:(type>>1)-8;
    check(type===2 || (!(type&1) && order>=0 && order<=4 && order<n));
    check(at+2*order+(type===2?2:4)<=bytes.length);
    for(let i=0;i<order;i++,at+=2)s[i]=v.getInt16(at);
    if(type===2)return at;
    const k=v.getUint16(at)>>6;
    check(k<15);
    let bit=at*8+10;
    const limit=Math.min(bytes.length-2,at+2*(n-order))*8;
    for(let i=order;i<n;i++){
      const start=bit;
      while(bit<limit && !(bytes[bit>>3]&(128>>(bit&7))))bit++;
      check(bit+1+k<=limit);
      const high=bit-start;
      bit++;
      const pos=bit>>3;
      const word=(bytes[pos]<<16)|(bytes[pos+1]<<8)|bytes[pos+2];
      const folded=(high<<k)|((word>>>(24-k-(bit&7)))&((1<<k)-1));
      bit+=k;
      const sample=predict(s,i,order)+((folded>>>1)^-(folded&1));
      check(sample>=-32768 && sample<=32767);
      s[i]=sample;
    }
    if(bit&7)check(!(bytes[bit>>3]&((1<<(8-(bit&7)))-1)));
    return (bit+7)>>3;
  }
  function decodeFlac(bytes){
    check(bytes instanceof Uint8Array && bytes.length>=header);
    const v=new DataView(bytes.buffer,bytes.byteOffset,bytes.length);
    check(v.getUint32(0)===0x664c6143 && v.getUint32(4)===0x80000022 &&
      v.getUint16(8)===block && v.getUint16(10)===block &&
      !v.getUint32(12) && !v.getUint16(16) && (v.getUint32(18)&4095)===(15<<4) &&
      bytes.subarray(26,42).every(b=>b===0));
    const count=v.getUint32(22),rate=v.getUint32(18)>>>12;
    validate(count,rate);
    const frames=Math.ceil(count/block);
    check(bytes.length>=header+frames*13 && bytes.length<=header+frames*12+count*2);
    const wav=new Uint8Array(44+count*2),out=new DataView(wav.buffer);
    waveHeader(out,count,rate);
    const samples=new Int16Array(block);
    let at=header;
    for(let base=0;base<count;base+=block){
      const n=Math.min(block,count-base),start=at;
      for(const b of frameHeader(base/block,n))check(b===bytes[at++]);
      at=readBlock(bytes,v,at,samples,n);
      check(at+2<=bytes.length && checksum(bytes,start,at,crc16)===v.getUint16(at));
      at+=2;
      for(let i=0;i<n;i++)out.setInt16(44+(base+i)*2,samples[i],true);
    }
    check(at===bytes.length);
    return wav;
  }
  return {encodeFlac,decodeFlac};
})();
