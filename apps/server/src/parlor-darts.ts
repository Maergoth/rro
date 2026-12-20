// The shooter sends only a reticle and release power for each dart. Server
// scoring follows the same board wires and ballistic drop as the local game.
const beds=[20,1,18,4,13,6,10,15,2,17,3,19,7,16,8,11,14,9,12,5];
function bed(x:number,y:number){
  const radius=Math.hypot(x,y)/1.5;
  if(radius>170)return 0;
  if(radius<=6.35)return 125;
  if(radius<=15.9)return 25;
  const index=(Math.round((Math.atan2(y,x)+Math.PI/2)*10/Math.PI)+20)%20;
  return beds[index]!+(radius>=162?100:radius>=99 && radius<=107?200:0);
}
export class DartsMatch {
  turn=0;
  private initial=301;
  scores=[301,301];
  private darts=[0,0];
  private round=1;
  private marks:number[]=[];
  private phase=0;
  private aim=[0,0,3620,3600,3620,3600];
  private lastDart=0;
  get finished(){return this.phase===5;}
  get started(){return !!this.lastDart;}
  get releasedAt(){return this.lastDart;}
  frame(){
    return [1,this.phase,1,this.turn,...this.scores,this.initial,this.round,...this.darts,...this.aim,this.marks.length/3,...this.marks];
  }
  play(b:Record<string,unknown>,now:number){
    const throws=b.darts;
    if(!Array.isArray(throws) || throws.length>9 || throws.length%3 || !throws.every(Number.isSafeInteger))return false;
    let changed=false;
    for(let i=this.marks.length;i<throws.length && this.phase<3;i+=3){
      const x=throws[i]/10,y=throws[i+1]/10,power=throws[i+2]/1000;
      if(power<0 || power>1 || Math.hypot(x-362,y-360)>319 || now-this.lastDart<160)break;
      const speed=7.4+Math.sign(power-.58)*Math.max(0,Math.abs(power-.58)-.04)*2.3;
      const impact=y+.5*9.81*2.37**2*(1/speed**2-1/7.4**2)*1500;
      const id=bed(x-362,impact-360);
      this.marks.push(id,Math.round(x*10),Math.round(impact*10));
      this.darts[this.turn]!++;
      this.lastDart=now;
      const left=this.scores[this.turn]!-(id%100)*(1+Math.floor(id/100));
      const bust=left<0 || left===1 || left===0 && (id<100 || id>=200);
      this.scores[this.turn]=bust?this.initial:left;
      this.phase=bust?4:left===0?5:this.marks.length===9?3:0;
      changed=true;
    }
    if(b.pass===true && (this.phase===3 || this.phase===4)){
      this.turn=1-this.turn;
      if(!this.turn)this.round++;
      this.initial=this.scores[this.turn]!;
      this.marks=[];
      this.phase=0;
      this.aim=[0,0,3620,3600,3620,3600];
      return true;
    }
    if(this.phase<3 && Array.isArray(b.frame) && [0,1,2].includes(b.frame[1])){
      const aim=b.frame.slice(10,16);
      if(aim.length===6 && aim.every(n=>Number.isSafeInteger(n) && Math.abs(n)<=15000)){
        this.aim=aim;
        this.phase=b.frame[1];
        changed=true;
      }
    }
    return changed;
  }
}
