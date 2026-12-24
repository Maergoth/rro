import {ApiError} from "./types.js";
import {SaltCrypt} from "./salt-crypt.js";

// Mirrors scripts/phone_run.gd. Each pair is a zero-based tick and a single
// control. Integer physics keeps the two implementations in lockstep.
export const games=["kite","kiln","pearl","crypt"];
export const MAX_TICKS=4800;
const bad=():never=>{throw new ApiError(400,"Invalid arcade replay.");};
const sq=(x:number)=>x*x;
class Run {
  points=0; level=1; bonus=0; ended=false; draft=-1;
  constructor(private seed:number){}
  roll(n:number){this.seed=this.seed*48271%2147483647;return this.seed%n;}
  reward(){this.level++;this.points+=100;this.draft=this.roll(4);}
  choose(action:number){
    if(action<1 || action>3)bad();
    const perk=(this.draft+action-1)%4;
    this.draft=-1;
    if(perk===3)this.bonus+=10;
    return perk;
  }
}

class Kite extends Run {
  y=180; dy=0; shield=1; grace=0; gates=0; wide=0; magnet=0;
  boost=false; gold=50; fallLimit=11; protection=16; clean=0;
  options:number[]=[];
  override reward(){
    this.level++;this.points+=100;this.draft=0;
    this.options=[];
    const weights=[20,this.wide>=60?0:13,20,13,8,8,this.fallLimit<=6?0:4,10,4,1];
    for(let i=0;i<3;i++){
      let ticket=this.roll(weights.reduce((sum,n)=>sum+n,0));
      const perk=weights.findIndex(n=>(ticket-=n)<0);
      this.options.push(perk);weights[perk]=0;
    }
  }
  towers=[{x:335,y:180},{x:610,y:110+this.roll(141)},{x:885,y:110+this.roll(141)}];
  step(action:number){
    if(this.draft>=0){
      if(action<1||action>3)bad();
      this.draft=-1;
      switch(this.options[action-1]){
        case 0:this.shield++;break;
        case 1:this.wide+=6;break;
        case 2:this.magnet+=16;break;
        case 3:this.bonus+=15;break;
        case 4:this.gold+=50;break;
        case 5:this.shield+=2;break;
        case 6:this.fallLimit=Math.max(6,this.fallLimit-3);break;
        case 7:this.protection+=24;break;
        case 8:this.clean+=30;break;
        case 9:this.gold*=2;this.shield+=2;break;
      }
      return;
    }
    if(action!==0 && action!==1 && action!==4 && action!==5)bad();
    if(action&4)this.boost=!this.boost;
    const speed=Math.min(10,5+this.level)*(this.boost?2:1);
    this.dy=action&1?-8:Math.min(this.fallLimit,this.dy+1);
    this.y+=this.dy;
    this.grace--;
    let hit=this.y<10 || this.y>350;
    for(const t of this.towers){
      t.x-=speed;
      const offset=Math.abs(t.y-this.y);
      if(Math.abs(t.x-105)<=28 && offset+10>Math.min(104,Math.max(43,74-3*this.level)+this.wide))hit=true;
      if(t.x<105 && t.x+speed>=105){
        this.points+=60+this.bonus+(offset<=18+this.magnet?this.gold:0)+(!hit&&this.grace<=0?this.clean:0);
        if(++this.gates%40===0)this.reward();
      }
      if(t.x< -24){t.x+=825;t.y=110+this.roll(141);}
    }
    if(hit){
      if(this.grace<=0 && this.shield--<=0){this.ended=true;return;}
      this.grace=this.protection;this.dy=0;this.y=180;
    }
  }
}

class Kiln extends Run {
  grid:number[]=Array(96).fill(0);
  options:number[]=[];big=0;multiplier=1;
  override reward(){
    this.level++;this.draft=0;this.options=[];
    const weights=[12,this.slow<18?20:0,8,20,12,8,4,1,4];
    for(let i=0;i<3;i++){
      let ticket=this.roll(weights.reduce((sum,n)=>sum+n,0));
      const perk=weights.findIndex(n=>(ticket-=n)<0);
      this.options.push(perk);weights[perk]=0;
    }
  }
  x=3; y=0; rot=0; fall=0; placed=0; slow=0; chain=0;
  pair=[this.roll(4)+1,this.roll(4)+1];
  next=[this.roll(4)+1,this.roll(4)+1];
  constructor(seed:number){
    super(seed);
    for(let i=88;i<96;i+=2)this.grid[i]=this.grid[i+1]=1+((i-88)/2+seed)%4;
  }
  valid(x:number,y:number,rot:number){
    for(let i=0;i<this.pair.length;i++){
      const a=x+i*[1,0,-1,0][rot]!,b=y+i*[0,1,0,-1][rot]!;
      if(a<0 || a>=8 || b<0 || b>=12 || this.grid[a+b*8])return false;
    }
    return true;
  }
  settle(){
    for(let combo=1;;combo++){
      for(let x=0;x<8;x++){
        let dst=x+88;
        for(let i=dst;i>=0;i-=8){
          const v=this.grid[i]!;
          if(v){this.grid[i]=0;this.grid[dst]=v;dst-=8;}
        }
      }
      const seen=new Set<number>();
      let cleared=0;
      for(let i=0;i<96;i++){
        if(!this.grid[i] || seen.has(i))continue;
        const group=[i];seen.add(i);
        for(const k of group){
          for(const j of [k-8,k+8,k%8?k-1:-1,k%8<7?k+1:-1]){
            if(this.grid[j]===this.grid[i] && !seen.has(j)){group.push(j);seen.add(j);}
          }
        }
        if(group.length>=4){
          for(const j of group)this.grid[j]=0;
          cleared+=group.length;
        }
      }
      if(!cleared)break;
      this.points+=cleared*(20+this.bonus)*(1+(combo-1)*this.multiplier)+this.chain+(cleared>=6?this.big:0);
    }
  }
  step(action:number){
    if(this.draft>=0){
      if(action<1||action>3)bad();
      this.draft=-1;
      const p=this.options[action-1];
      if(p===0||p===4||p===8){
        const col=this.grid.findIndex(v=>v!==0)%8;
        for(let i=0;i<96;i++){
          if(!this.grid[i] || (p===4?i%8!==col:i<(p===8?80:88)))continue;
          this.grid[i]=0;this.points+=20+this.bonus;
        }
        this.settle();
      }
      if(p===1)this.slow+=2;
      if(p===2)this.chain+=65;
      if(p===3)this.bonus+=10;
      if(p===5)this.next.fill(this.next[0]!);
      if(p===6)this.big+=100;
      if(p===7)this.multiplier+=2;
      return;
    }
    if(action<0 || action>4)bad();
    const x=this.x+(action===1?-1:action===2?1:0),rot=(this.rot+(action===3?1:0))%4;
    if(action && this.valid(x,this.y,rot)){this.x=x;this.rot=rot;}
    if(++this.fall<Math.min(22,Math.max(4,16-this.level)+this.slow) && action!==4)return;
    this.fall=0;
    while(this.valid(this.x,this.y+1,this.rot)){this.y++;if(action!==4)return;}
    const index=this.x+this.y*8;
    for(let i=0;i<this.pair.length;i++)this.grid[index+[1,8,-1,-8][this.rot]!*i]=this.pair[i]!;
    this.settle();
    this.x=3;this.y=0;this.rot=0;this.pair=this.next;this.next=[1+this.roll(4),1+this.roll(4)];
    if(this.placed+2>=12)this.next.push(1+this.roll(4));
    if(!this.valid(3,0,0))this.ended=true;
    else if(++this.placed%6===0)this.reward();
  }
}

class Pearl extends Run {
  x=300; y=26; vx=0; vy=0; balls=6; age=0; cleared=0; wide=0; combo=0; clock=0; streak=0;
  pegs=this.rack();
  rack(){
    const rows=Math.min(7,4+this.level);
    const result=Array.from({length:rows*9},(_,i)=>{
      const col=i%9,row=Math.floor(i/9),dx=this.roll(21)-10,dy=this.roll(13)-6;
      let x=50+62*col+dx,y=86+Math.trunc(204*row/(rows-1))+dy;
      if(this.level>1){
        x=60+60*col+Math.trunc(dx/2);
        switch((this.level-2)%3){
          case 0:x+=row%2?16:-16;break;
          case 1:y+=9*(Math.abs(col-4)-2);break;
          case 2:x+=8*(row%3-1);y+=[0,18,24,18,0,-18,-24,-18,0][col]!;break;
        }
        y+=Math.trunc(dy/2)-dy;
      }
      return {x,y,orange:false};
    });
    for(let i=0;i<Math.min(9,2+this.level);i++){
      const row=(i*3+Math.floor(i/3))%rows,col=[4,1,7,3,6,2,5,0,8][i]!;
      result[row*9+col]!.orange=true;
    }
    return result;
  }
  step(action:number){
    if(this.draft>=0){
      const p=this.choose(action);
      if(p===0)this.balls+=2;
      if(p===1)this.wide+=18;
      if(p===2)this.combo+=10;
      return;
    }
    if(action<0 || action>29 || (this.age && action))bad();
    this.clock++;
    if(!this.age){
      if(!action)return;
      this.vx=action-15;this.vy=4;this.balls--;this.streak=0;
    }
    if(++this.age%3===0)this.vy=Math.min(15,this.vy+1);
    this.x+=this.vx;this.y+=this.vy;
    if(this.x<8 || this.x>592){this.x=Math.max(8,Math.min(592,this.x));this.vx=-this.vx;}
    if(this.y<9){this.y=9;this.vy=Math.abs(this.vy);}
    for(let i=0;i<this.pegs.length;i++){
      const peg=this.pegs[i]!,dx=this.x-peg.x,dy=this.y-peg.y,d=sq(dx)+sq(dy);
      if(d>sq(20))continue;
      const k=2*(this.vx*dx+this.vy*dy);
      if(d && k<0){
        this.vx-=Math.trunc(k*dx/d);this.vy-=Math.trunc(k*dy/d);
      }
      this.pegs.splice(i,1);
      if(peg.orange)this.cleared++;
      this.points+=35+this.bonus+this.streak++*(6+this.combo);
      break;
    }
    if(this.y<348 && this.age<220)return;
    if(this.y>=348 && Math.abs(this.x-70-Math.abs(this.clock*5%920-460))<=42+this.wide){this.balls++;this.points+=25;}
    this.age=0;this.x=300;this.y=26;
    if(this.cleared>=Math.min(9,2+this.level)){
      this.reward();this.cleared=0;this.balls+=4;this.pegs=this.rack();
    }else if(!this.balls)this.ended=true;
  }
}

export function replay(game:string,seed:number,ticks:number,tape:unknown[],activeBudget=MAX_TICKS){
  const run=game==="kite"?new Kite(seed):game==="kiln"?new Kiln(seed):game==="pearl"?new Pearl(seed):new SaltCrypt(seed);
  let index=0;
  for(let i=0;i<ticks;i++){
    if(run.ended)bad();
    // Picking a perk consumes a tape slot while the physics clock is
    // stopped. Charge elapsed time only for actual 50 ms simulation steps.
    if(run.draft<0 && --activeBudget<0)throw new ApiError(400,"Invalid arcade timing.");
    let action=0;
    if(tape[index]===i){
      const cmd=tape[index+1];
      if(typeof cmd!=="number" || !Number.isSafeInteger(cmd) || cmd<=0)return bad();
      action=cmd;index+=2;
    }
    run.step(action);
  }
  if(index!==tape.length)bad();
  return run.points;
}
