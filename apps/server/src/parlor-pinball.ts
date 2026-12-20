// High Tide head-to-head uses the same springs, bat angles, rails and bumpers
// as parlor_pinball.gd. No background stepping. Each batch consists of runs
// of (duration in 240 Hz steps << 3) | left | right << 1 | plunger << 2.
type Point=[number,number];
type Segment=[Point,Point];
const rails:Segment[]=[],slings:Segment[]=[];
const lights:Point[]=[[516,213],[607,316],[701,205]],pivots:Point[]=[[502,594],[722,594]];
const banks:Segment[][]=[402,822].map(x=>[249,307,365].map(y=>[[x,y-19],[x,y+19]] as Segment));
const pops=[980,1080,1020],beacons=[1,0,2];
const enum Award { None, Buoy, Bay, Skill, Sling, Drop, Beacon, Jackpot }
const gate:Segment=[[842,187],[890,186]];
const dome=(i:number):Point=>[638+Math.round(2048*Math.cos(-Math.PI+i*Math.PI/36))/8,
  220+Math.round(1528*Math.sin(-Math.PI+i*Math.PI/36))/8];
for(let i=0;i<36;i++)rails.push([dome(i),dome(i+1)]);
for(const sign of [-1,1]){
  const x=612+230*sign;
  const a:Point=[612+147*sign,406],b:Point=[612+90*sign,539],c:Point=[612+176*sign,480];
  rails.push([[x,sign<0?220:187],[x,518]],[[x,518],pivots[sign<0?0:1]!],[b,c],[c,a],
    [[612+45*sign,120],[612+45*sign,147]]);
  slings.push([a,b]);
}
rails.push([[894,220],[894,679]],[[842,518],[842,679]]);
const snap=(n:number)=>Math.floor(16*n+.5)/16;
const dt=1/240;
// The client stores its vectors in single precision between operations.
const f=Math.fround,drag=f(1-.045*dt),stepSeconds=f(dt);
const dot=(x:number,y:number,u:number,v:number)=>f(f(x*u)+f(y*v));
const enum Phase { Ready,Rolling,Lost,Over }

export class PinballRound {
  private phase:Phase=Phase.Ready;
  private charging=false;
  private gate=false;
  private skill=false;
  private saved=false;
  private x=870;private y=573;private u=0;private v=0;
  private power=0;private saver=0;private delay=0;private idle=0;
  private angles=[.43,.43];
  private lit=[0,0,0,0,0];
  private multiplier=1;private lamps=0;private high=0;private hits=0;private flash=0;
  private drops=0;private beacon=0;private jackpots=0;private award=Award.None;
  private popChain=0;private slingChain=0;
  private ticks=0;
  score=0;
  launched=false;
  constructor(readonly start:number){}
  get finished(){return this.phase===Phase.Over;}
  frame(){
    return [1,this.phase,this.score,this.score,3,this.multiplier,this.lamps,+this.gate,+this.saved,
      this.power*100,this.saver*100,this.x*10,this.y*10,this.u,this.v,...this.angles.map(a=>a*1000),
      this.hits,this.high,this.flash*100,...this.lit.map(n=>n*100),+this.skill,
      this.drops,this.beacon,this.jackpots,this.award].map(Math.round);
  }
  // The active client uses exact contacts if it needs to correct prediction.
  snapshot(){
    return [this.x,this.y,this.u,this.v,this.power,this.saver,this.delay,this.idle,...this.angles,...this.lit,+this.charging,
      this.popChain,this.slingChain];
  }
  run(input:unknown,now:number){
    if(!Array.isArray(input) || !input.length || input.length>96 ||
      !input.every(n=>Number.isSafeInteger(n) && n>=8 && n<1441*8))return false;
    const total=input.reduce((sum,n)=>sum+(n>>3),0);
    if(total>1440 || this.ticks+total>Math.ceil((now-this.start)*.24)+24)return false;
    for(const run of input){
      for(let i=0;i<(run>>3) && !this.finished;i++){
        this.step(run&7);
        this.ticks++;
      }
    }
    return true;
  }
  private serve(){
    this.phase=Phase.Ready;this.x=870;this.y=573;this.u=this.v=this.idle=this.power=0;
    this.gate=this.skill=this.charging=false;
    this.popChain=this.slingChain=0;
  }
  private points(n:number,award:Award){
    this.award=award;
    this.high=n*this.multiplier;
    this.score=Math.min(99999999,this.score+this.high);
    this.hits++;this.flash=.5;
  }
  private hit(a:Point,b:Point,width:number,bounce:number,kick=0,angular=0){
    const dx=b[0]-a[0],dy=b[1]-a[1],d=dot(dx,dy,dx,dy);
    const along=d?Math.min(1,Math.max(0,f(dot(this.x-a[0],this.y-a[1],dx,dy)/d))):0;
    const x=f(a[0]+f(dx*along)),y=f(a[1]+f(dy*along));
    let nx=this.x-x,ny=this.y-y;
    const len2=dot(nx,ny,nx,ny);
    if(len2>=(10+width)**2)return 0;
    if(!len2)ny=-1;
    else {const length=f(Math.sqrt(len2));nx=f(nx/length);ny=f(ny/length);}
    this.x=f(x+f(nx*f(10.001+width)));this.y=f(y+f(ny*f(10.001+width)));
    const force=dot(f(f(-(y-a[1])*angular)-this.u),f(f((x-a[0])*angular)-this.v),nx,ny);
    if(force<=0)return 0;
    this.u=f(this.u+f(f(nx*f(1+bounce))*force));this.v=f(this.v+f(f(ny*f(1+bounce))*force));
    if(kick && force>(d?7:3)){
      nx=this.x-x;ny=this.y-y;
      const length=f(Math.sqrt(dot(nx,ny,nx,ny)));
      nx=f(nx/length);ny=f(ny/length);
      const boost=Math.max(0,f(kick-dot(this.u,this.v,nx,ny)));
      this.u=f(this.u+f(nx*boost));this.v=f(this.v+f(ny*boost));
    }
    return force;
  }
  private pop(i:number,c:Point){
    // A biased winding on each coil breaks symmetrical returns. A string
    // of quick hits gets a wider glancing kick without teleporting the ball.
    this.popChain++;
    const spin=(i===2?-1:1)*(this.popChain>=5?490:135);
    const x=this.x-c[0],y=this.y-c[1],length=f(Math.sqrt(dot(x,y,x,y)));
    this.u=f(this.u-f(f(y/length)*spin));
    this.v=f(this.v+f(f(x/length)*spin));
    if(this.popChain>=5)this.popChain=0;
    if(this.lit[i]!>=.06)return;
    this.lit[i]=.27;this.lamps|=1<<i;
    const jackpot=this.beacon>0 && beacons[this.jackpots%3]===i;
    const bay=this.lamps===7;
    let value=bay?2500:300;
    if(jackpot){
      value+=5000+1000*Math.min(3,this.jackpots++);
      this.drops=this.beacon=0;
      this.saver=Math.max(this.saver,3);
    }
    this.points(value,jackpot?Award.Jackpot:bay?Award.Bay:Award.Buoy);
    if(bay){this.lamps=0;this.multiplier=Math.min(5,this.multiplier+1);this.lit.fill(.36);}
  }
  private bank(){
    if(this.beacon || this.y<214 || this.y>400 || (this.x>418 && this.x<806))return;
    const targets=banks[this.x<612?0:1]!;
    for(let i=0;i<3;i++){
      if(this.drops&(1<<i))continue;
      const [a,b]=targets[i]!;
      if(this.hit(a,b,6,.8,660)<=7)continue;
      this.drops|=1<<i;
      if(this.drops===7)this.beacon=12*240;
      this.points(500,this.beacon?Award.Beacon:Award.Drop);
      return;
    }
  }
  private step(keys:number){
    this.flash=Math.max(0,this.flash-dt);
    for(let i=0;i<5;i++)this.lit[i]=Math.max(0,this.lit[i]!-dt);
    if(this.phase===Phase.Lost && (this.delay-=dt)<=0){
      if(this.saved)this.serve();
      else {this.phase=Phase.Over;return;}
    }
    const angular=[0,0];
    for(let i=0;i<2;i++){
      const old=this.angles[i]!;
      // Rotate the uncollected BAY lights one step per full flipper stroke.
      if(this.phase===Phase.Rolling && old===.43 && (keys&(1<<i)))
        this.lamps=i?((this.lamps<<1)&7)|(this.lamps>>2):(this.lamps>>1)|((this.lamps&1)<<2);
      this.angles[i]=(keys&(1<<i))?Math.max(-.51,old-14*dt):Math.min(.43,old+8.5*dt);
      angular[i]=(this.angles[i]!-old)*(1-2*i)/dt;
    }
    if(this.phase===Phase.Ready){
      if(keys&4){this.charging=true;this.power=Math.min(1,this.power+1.32*dt);}
      else if(this.charging){
        this.v=f(-1000-605*this.power);this.power=0;this.charging=false;
        this.phase=Phase.Rolling;this.saver=this.saved?0:4;this.launched=true;
      }
      if(this.phase===Phase.Ready){this.y=f(573+f(f(this.power)*52));return;}
    }
    if(this.phase!==Phase.Rolling)return;
    if(this.beacon>0 && --this.beacon===0)this.drops=0;
    this.saver=Math.max(0,this.saver-dt);
    this.v=f(f(this.v+1080*dt)*drag);this.u=f(this.u*drag);
    const prev=this.y;
    this.x=f(this.x+f(this.u*stepSeconds));this.y=f(this.y+f(this.v*stepSeconds));
    if(this.x<826)this.gate=true;
    if(!this.skill && prev<135 && this.y>=135 && Math.abs(this.x-612)<43){this.skill=true;this.points(750,Award.Skill);}
    if(!this.gate && this.x>=852 && this.y>=573 && this.v>0){this.serve();return;}
    if(this.y>678){this.phase=Phase.Lost;this.delay=1.3;this.saved=this.saver>0;return;}
    for(const [a,b] of rails)if(this.y<=Math.max(a[1],b[1])+15 && this.y>=Math.min(a[1],b[1])-15)this.hit(a,b,4,.78);
    if(this.gate)this.hit(gate[0],gate[1],3,.56);
    if(this.y>380)this.popChain=0;
    if(this.y<380 || this.y>550)this.slingChain=0;
    this.bank();
    for(let i=0;i<3;i++){
      const c=lights[i]!;
      if(this.hit(c,c,31,.8,pops[i])>3)this.pop(i,c);
    }
    for(let i=0;i<2;i++){
      const [a,b]=slings[i]!,p=pivots[i]!,angle=this.angles[i]!;
      if(this.hit(a,b,5,.87,810)>7){
        // Never feed a level orbit between the two lower slingshots.
        // Return the third consecutive hit to the player's flippers.
        if(++this.slingChain>=3){this.u=i?-255:255;this.v=430;this.slingChain=0;}
        else this.v=Math.min(this.v,-415);
        if(this.lit[i+3]!<.06){this.lit[i+3]=.23;this.points(75,Award.Sling);}
      }
      if((this.x-p[0])**2+(this.y-p[1])**2<=12200)
        this.hit(p,[f(p[0]+f(84*(1-2*i)*f(Math.cos(angle)))),f(p[1]+f(84*f(Math.sin(angle))))],10,.53,0,f(angular[i]!));
    }
    const speed=f(Math.sqrt(dot(this.u,this.v,this.u,this.v)));
    if(speed>1630){this.u=f(f(this.u/speed)*1630);this.v=f(f(this.v/speed)*1630);}
    this.idle=speed<28?this.idle+dt:0;
    if(this.idle>1.9 && !keys){this.u=this.x>612?-92:92;this.v=-205;this.idle=0;}
    this.x=snap(this.x);this.y=snap(this.y);this.u=snap(this.u);this.v=snap(this.v);
  }
}
