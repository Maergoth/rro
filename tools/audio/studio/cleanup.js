// All processing is local, reversible and length preserving. Sum overlapping
// sine-windowed frames at 50% overlap. No time stretching, VAD cuts or gain riding.
const frameSize=1024, hop=frameSize/2;
const sinWindow=Float32Array.from({length:frameSize},(_,i)=>Math.sin(Math.PI*(i+.5)/frameSize));
const cosine=Float32Array.from({length:hop},(_,i)=>Math.cos(2*Math.PI*i/frameSize));
const sine=Float32Array.from({length:hop},(_,i)=>Math.sin(2*Math.PI*i/frameSize));
function fft(re,im,inverse){
  for(let i=1,j=0;i<frameSize;i++){
    let bit=hop;
    while(j&bit){j^=bit;bit>>=1}
    j^=bit;
    if(i<j){
      const a=re[i],b=im[i]; re[i]=re[j];im[i]=im[j];re[j]=a;im[j]=b;
    }
  }
  for(let width=2;width<=frameSize;width*=2){
    const half=width/2,step=frameSize/width;
    for(let k=0;k<frameSize;k+=width)for(let j=0;j<half;j++){
      const lo=k+j,hi=lo+half,c=cosine[j*step],s=inverse?sine[j*step]:-sine[j*step];
      const x=c*re[hi]-s*im[hi],y=s*re[hi]+c*im[hi];
      re[hi]=re[lo]-x;im[hi]=im[lo]-y;
      re[lo]+=x;im[lo]+=y;
    }
  }
}
function lightCleanup(raw){
  const wav=new DataView(raw.buffer,raw.byteOffset,raw.byteLength);
  const rate=wav.getUint32(24,true), count=(raw.byteLength-44)/2;
  const input=new Float32Array(count),out=new Float32Array(count);
  // Gently roll off low air and desk rumble below 65 Hz.
  const k=Math.tan(Math.PI*65/rate), a=1/(1+Math.SQRT2*k+k*k);
  const b=2*(k*k-1)*a, c=(1-Math.SQRT2*k+k*k)*a;
  let prev=0,older=0;
  for(let i=0;i<count;i++){
    const x=wav.getInt16(44+2*i,true)/32768;
    input[i]=a*(x-2*prev+older)-b*(input[i-1]||0)-c*(input[i-2]||0);
    older=prev; prev=x;
  }
  // Estimate a stationary noise spectrum from the quietest complete frames.
  // Cap the estimate relative to the loudest frame to protect short, soft reads.
  const levels=[];
  for(let i=0;i+frameSize<=count;i+=hop){
    let power=0;
    for(let j=0;j<frameSize;j++)power+=input[i+j]*input[i+j];
    levels.push([power,i]);
  }
  if(!levels.length)return raw;
  levels.sort((a,b)=>a[0]-b[0]);
  const re=new Float32Array(frameSize),im=new Float32Array(frameSize);
  function frame(start){
    im.fill(0);
    for(let j=0;j<frameSize;j++)re[j]=(input[start+j]||0)*sinWindow[j];
    fft(re,im,false);
  }
  const noise=new Float32Array(hop+1), smooth=new Float32Array(hop+1).fill(1);
  const n=Math.min(levels.length,Math.max(4,Math.floor(.14*levels.length)));
  for(let f=0;f<n;f++){
    const [energy,start]=levels[f];
    const scale=Math.min(1,.035*levels.at(-1)[0]/(energy+1e-12))/n;
    frame(start);
    for(let i=0;i<=hop;i++)noise[i]+=(re[i]**2+im[i]**2)*scale;
  }
  const gains=new Float32Array(hop+1);
  for(let start=-hop;start<count;start+=hop){
    frame(start);
    for(let i=0;i<=hop;i++){
      const power=re[i]**2+im[i]**2;
      const ratio=power/(noise[i]+1e-12);
      // A soft floor of -8 dB keeps breaths and consonants intact.
      const goal=.4+.6*Math.min(1,Math.max(0,(ratio-.65)/5));
      smooth[i]+=(goal-smooth[i])*(goal>smooth[i]?.92:.42);
      gains[i]=smooth[i];
    }
    for(let i=0;i<frameSize;i++){
      const j=Math.min(i,frameSize-i);
      const gain=(2*gains[j]+gains[Math.max(0,j-1)]+gains[Math.min(hop,j+1)])*.25;
      re[i]*=gain;im[i]*=gain;
    }
    fft(re,im,true);
    for(let j=Math.max(0,-start);j<Math.min(frameSize,count-start);j++)
      out[start+j]+=re[j]*sinWindow[j]/frameSize;
  }
  let peak=1;
  for(const sample of out)peak=Math.max(peak,Math.abs(sample));
  if(peak>1)for(let i=0;i<count;i++)out[i]/=peak;
  return wave(out,rate);
}
