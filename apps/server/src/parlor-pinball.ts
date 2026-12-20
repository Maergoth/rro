// High Tide head-to-head uses the same springs, bat angles, rails and bumpers
// as parlor_pinball.gd. No background stepping. Each batch consists of runs
// of (duration in 240 Hz steps << 3) | left | right << 1 | plunger << 2.
type Point=[number,number];
type Segment=[Point,Point];
const rails:Segment[]=[],slings:Segment[]=[];
const lights:Point[]=[[529,217],[612,311],[695,217]],pivots:Point[]=[[502,594],[722,594]];
const dome=(i:number):Point=>[638+256*Math.cos(-Math.PI+i*Math.PI/36),220+191*Math.sin(-Math.PI+i*Math.PI/36)];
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
  private ticks=0;
  score=0;
  launched=false;
  constructor(readonly start:number){}
  get finished(){return this.phase===Phase.Over;}
  frame(){
    return [1,this.phase,this.score,this.score,3,this.multiplier,this.lamps,+this.gate,+this.saved,
      this.power*100,this.saver*100,this.x*10,this.y*10,this.u,this.v,...this.angles.map(a=>a*1000),
      this.hits,this.high,this.flash*100,...this.lit.map(n=>n*100),+this.skill].map(Math.round);
  }
  // The active client uses exact contacts if it needs to correct prediction.
  snapshot(){
    return [this.x,this.y,this.u,this.v,this.power,this.saver,this.delay,this.idle,...this.angles,...this.lit,+this.charging];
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
  }
  private points(n:number){
    this.high=n*this.multiplier;
    this.score=Math.min(99999999,this.score+this.high);
    this.hits++;this.flash=.5;
  }
  private hit(a:Point,b:Point,width:number,bounce:number,kick=0,angular=0){
    const dx=b[0]-a[0],dy=b[1]-a[1],d=dx*dx+dy*dy;
    const along=d?Math.min(1,Math.max(0,((this.x-a[0])*dx+(this.y-a[1])*dy)/d)):0;
    const x=a[0]+dx*along,y=a[1]+dy*along;
    let nx=this.x-x,ny=this.y-y;
    const len2=nx*nx+ny*ny;
    if(len2>=(10+width)**2)return 0;
    if(!len2)ny=-1;
    else {const inv=1/Math.sqrt(len2);nx*=inv;ny*=inv;}
    this.x=x+nx*(10.001+width);this.y=y+ny*(10.001+width);
    const force=(-(y-a[1])*angular-this.u)*nx+((x-a[0])*angular-this.v)*ny;
    if(force<=0)return 0;
    this.u+=nx*(1+bounce)*force;this.v+=ny*(1+bounce)*force;
    if(kick && force>(kick===610?3:7)){
      const boost=Math.max(0,kick-this.u*nx-this.v*ny);
      this.u+=nx*boost;this.v+=ny*boost;
    }
    return force;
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
      this.angles[i]=(keys&(1<<i))?Math.max(-.51,old-14*dt):Math.min(.43,old+8.5*dt);
      angular[i]=(this.angles[i]!-old)*(1-2*i)/dt;
    }
    if(this.phase===Phase.Ready){
      if(keys&4){this.charging=true;this.power=Math.min(1,this.power+1.32*dt);}
      else if(this.charging){
        this.v=-1000-605*this.power;this.power=0;this.charging=false;
        this.phase=Phase.Rolling;this.saver=this.saved?0:4;this.launched=true;
      }
      if(this.phase===Phase.Ready){this.y=573+this.power*52;return;}
    }
    if(this.phase!==Phase.Rolling)return;
    this.saver=Math.max(0,this.saver-dt);
    this.v+=1080*dt;this.u*=1-.045*dt;this.v*=1-.045*dt;
    const prev=this.y;
    this.x+=this.u*dt;this.y+=this.v*dt;
    if(this.x<826)this.gate=true;
    if(!this.skill && prev<135 && this.y>=135 && Math.abs(this.x-612)<43){this.skill=true;this.points(750);}
    if(!this.gate && this.x>=852 && this.y>=573 && this.v>0){this.serve();return;}
    if(this.y>678){this.phase=Phase.Lost;this.delay=1.3;this.saved=this.saver>0;return;}
    for(const [a,b] of rails)if(this.y<=Math.max(a[1],b[1])+15 && this.y>=Math.min(a[1],b[1])-15)this.hit(a,b,4,.78);
    if(this.gate)this.hit([842,187],[890,186],3,.56);
    for(let i=0;i<3;i++){
      const c=lights[i]!;
      if(this.hit(c,c,31,.8,610)>3 && this.lit[i]!<.06){
        this.lit[i]=.27;this.lamps|=1<<i;
        if(this.lamps===7){
          this.points(2500);this.lamps=0;this.multiplier=Math.min(5,this.multiplier+1);this.lit.fill(.36);
        }else this.points(300);
      }
    }
    for(let i=0;i<2;i++){
      const [a,b]=slings[i]!,p=pivots[i]!,angle=this.angles[i]!;
      if(this.hit(a,b,5,.87,525)>7 && this.lit[i+3]!<.06){this.lit[i+3]=.23;this.points(75);}
      if((this.x-p[0])**2+(this.y-p[1])**2<=12200)
        this.hit(p,[p[0]+84*(1-2*i)*Math.cos(angle),p[1]+84*Math.sin(angle)],10,.53,0,angular[i]!);
    }
    const speed=Math.sqrt(this.u*this.u+this.v*this.v);
    if(speed>1630){this.u*=1630/speed;this.v*=1630/speed;}
    this.idle=speed<28?this.idle+dt:0;
    if(this.idle>1.9 && !keys){this.u=this.x>612?-92:92;this.v=-205;this.idle=0;}
    this.x=snap(this.x);this.y=snap(this.y);this.u=snap(this.u);this.v=snap(this.v);
  }
}
