// World units match parlor_rack.gd. Only a live, accepted match needs this
// solver. Advance in bounded batches on cabinet heartbeats while a shot rolls.
type Ball={x:number;y:number;u:number;v:number};
const sockets=[[105,89],[640,87],[1175,89],[105,631],[640,633],[1175,631]] as const;
const cushions:{x:number;y:number;dx:number;dy:number;length2:number}[]=[];
function rail(...points:[number,number][]){
  for(let i=1;i<points.length;i++){
    const [x,y]=points[i-1]!,[x2,y2]=points[i]!,dx=x2-x,dy=y2-y;
    cushions.push({x,y,dx,dy,length2:dx*dx+dy*dy});
  }
}
for(const s of [-1,1]){
  const x=640+528*s;
  rail([x+16*s,115],[x,129],[x,591],[x+16*s,605]);
  for(const d of [-1,1]){
    const y=360+264*d;
    rail([x-19*s,y+16*d],[x-33*s,y],[640+26*s,y],[640+19*s,y+16*d]);
  }
}
const snap=(x:number)=>Math.floor(x*64+.5)/64;
const groupOf=(id:number)=>id===8?0:id<8?1:2;
const DRAG=175, RATE=240;
const enum Phase { Aim,Roll,Hand,Over }
const enum Result { Break,Play,Pot,Scratch,Miss,Wrong,Soft,NoRail,Win,Out,Three,Early }

export class PoolMatch {
  balls:Ball[];
  turn=0;
  shots=0;
  target=1;
  phase:Phase=Phase.Aim;
  result:Result=Result.Break;
  fouls=[0,0];
  solids=0; // 1 or 2 identifies the solids seat, zero is an open table.
  private first=-1;
  private rails=0;
  private pots:number[]=[];
  private steps=0;
  replay?:{start:number;before:number[];shot:number[]};
  constructor(readonly eight:boolean){
    this.balls=Array.from({length:eight?16:10},()=>({x:0,y:0,u:0,v:0}));
    Object.assign(this.balls[0]!,{x:376,y:360});
    const order=eight?[1,10,3,14,8,5,4,12,7,11,9,6,13,15,2]:[1,4,5,2,9,7,6,3,8];
    for(let col=0,k=0;col<5;col++){
      const n=eight?col+1:3-Math.abs(col-2);
      for(let row=0;row<n;row++){
        Object.assign(this.balls[order[k++]!]!,{x:Math.round(8*(870+col*Math.sqrt(3)*13.5))/8,y:360+(row*2+1-n)*13.5});
      }
    }
  }
  get finished(){return this.phase===Phase.Over;}
  frame(){
    const result=[1,1,this.turn,this.shots,this.phase,this.result,this.target,...this.fouls,10000,0,0,0,0,0,this.pots.length];
    for(const b of this.balls)result.push(Math.round(b.x*8),Math.round(b.y*8),Math.round(b.u),Math.round(b.v));
    if(this.eight)result.push(this.solids);
    return result;
  }
  private free(x:number,y:number){
    return x>=125.5 && x<1154.5 && y>=109.5 && y<610.5 &&
      !this.balls.some((b,i)=>i && (x-b.x)**2+(y-b.y)**2<27.25**2) &&
      !sockets.some(([px,py])=>(x-px)**2+(y-py)**2<625);
  }
  start(input:unknown,now:number){
    if(this.replay || this.finished || !Array.isArray(input) || input.length!==4 || !input.every(Number.isSafeInteger))return false;
    const [angle,power,x,y]=input as [number,number,number,number];
    if(Math.abs(angle)>31416 || power<35 || power>1000)return false;
    const cue=this.balls[0]!;
    if(this.phase===Phase.Hand){
      if(!this.free(x/8,y/8))return false;
      cue.x=x/8;cue.y=y/8;
      this.phase=Phase.Aim;
    }else if(x!==cue.x*8 || y!==cue.y*8)return false;
    this.replay={before:this.frame(),shot:input.slice(),start:now};
    this.first=-1;this.rails=0;this.pots=[];this.steps=0;
    this.shots++;this.phase=Phase.Roll;
    const speed=60+1.66*power;
    cue.u=snap(Math.cos(angle/10000)*speed);cue.v=snap(Math.sin(angle/10000)*speed);
    return true;
  }
  advance(now:number){
    if(!this.replay)return false;
    const end=Math.min(3000,this.steps+240,Math.floor((now-this.replay.start)*RATE/1000));
    while(this.steps<end){
      this.steps++;
      if(!this.step() || this.steps===3000){
        this.settle();
        delete this.replay;
        return true;
      }
    }
    return false;
  }
  private edge(b:Ball,i:number){
    for(const [x,y] of sockets)if((b.x-x)**2+(b.y-y)**2<23**2){
      b.u=b.v=b.x=b.y=0;
      if(i)this.pots.push(i);
      return;
    }
    for(const r of cushions){
      const f=Math.max(0,Math.min(1,((b.x-r.x)*r.dx+(b.y-r.y)*r.dy)/r.length2));
      let nx=b.x-r.x-f*r.dx,ny=b.y-r.y-f*r.dy;
      const d2=nx*nx+ny*ny;
      if(d2>=13.5**2 || !d2)continue;
      const d=Math.sqrt(d2);nx/=d;ny/=d;
      b.x+=(13.5-d)*nx;b.y+=(13.5-d)*ny;
      const speed=-(b.u*nx+b.v*ny)*1.81;
      if(speed<=0)continue;
      b.u+=nx*speed;b.v+=ny*speed;
      if(this.first>=0)this.rails|=1<<i;
    }
  }
  private step(){
    let moving=false;
    for(let i=0;i<this.balls.length;i++){
      const b=this.balls[i]!;
      if(!b.u && !b.v)continue;
      moving=true;
      b.x+=b.u/RATE;b.y+=b.v/RATE;
      const drag=Math.max(0,1-DRAG/RATE/Math.sqrt(b.u*b.u+b.v*b.v));
      b.u*=drag;b.v*=drag;
      if(b.x<127.5 || b.x>=1152.5 || b.y<111.5 || b.y>=608.5)this.edge(b,i);
    }
    if(!moving)return false;
    for(let i=0;i<this.balls.length;i++){
      const a=this.balls[i]!;
      if(!a.x)continue;
      for(let j=i+1;j<this.balls.length;j++){
        const b=this.balls[j]!;
        if(!b.x)continue;
        let nx=b.x-a.x,ny=b.y-a.y;
        const d2=nx*nx+ny*ny;
        if(!d2 || d2>=729)continue;
        const d=Math.sqrt(d2);nx/=d;ny/=d;
        const push=13.5001-.5*d;
        a.x-=nx*push;a.y-=ny*push;b.x+=nx*push;b.y+=ny*push;
        const speed=((a.u-b.u)*nx+(a.v-b.v)*ny)*.986;
        if(speed<=0)continue;
        if(!i && this.first<0)this.first=j;
        a.u-=nx*speed;a.v-=ny*speed;b.u+=nx*speed;b.v+=ny*speed;
      }
      a.x=snap(a.x);a.y=snap(a.y);a.u=snap(a.u);a.v=snap(a.v);
    }
    return true;
  }
  private legal(id:number){
    if(!this.eight || this.target===8)return id===this.target;
    return id!==8 && (!this.solids || groupOf(id)===groupOf(this.target));
  }
  private settle(){
    for(const b of this.balls){b.x=Math.round(b.x*8)/8;b.y=Math.round(b.y*8)/8;b.u=b.v=0;}
    const cue=this.balls[0]!,money=this.balls[this.eight?8:9]!;
    const rails=(this.rails>>>1).toString(2).split("1").length-1;
    const fault=!cue.x?Result.Scratch:this.first<0?Result.Miss:!this.legal(this.first)?Result.Wrong:
      this.pots.length?Result.Play:this.shots===1 && rails<4?Result.Soft:!this.rails?Result.NoRail:Result.Play;
    const foul=fault!==Result.Play;
    if(!money.x && (this.eight?this.shots>1:!foul)){
      const loss=foul || this.eight && this.target!==8;
      if(loss)this.turn=1-this.turn;
      this.phase=Phase.Over;this.result=loss?Result.Early:Result.Win;
      return;
    }
    if(!money.x){
      for(let x=870;x<1155;x++)if(this.free(x,360)){money.x=x;money.y=360;break;}
      if(!money.x)for(let x=869;x>=126;x--)if(this.free(x,360)){money.x=x;money.y=360;break;}
    }
    if(foul)cue.x=cue.y=0;
    this.fouls[this.turn]=foul?this.fouls[this.turn]!+1:0;
    if(this.eight && !this.solids && this.shots>1 && !foul && this.pots.length)
      this.solids=groupOf(this.pots[0]!)===1?this.turn+1:2-this.turn;
    const own=()=>this.solids===this.turn+1?1:2;
    if(foul || !this.pots.some(id=>!this.solids || groupOf(id)===own()))this.turn=1-this.turn;
    const next=this.balls.findIndex((b,i)=>i>0 && b.x && (!this.eight || i!==8 && (!this.solids || groupOf(i)===own())));
    this.target=next>0?next:8;
    if(!this.eight && this.fouls[1-this.turn]!>=3){
      this.phase=Phase.Over;this.result=Result.Three;
    }else{
      this.phase=foul?Phase.Hand:Phase.Aim;this.result=foul?fault:this.pots.length?Result.Pot:Result.Play;
    }
  }
}
