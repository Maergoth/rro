import {ApiError} from "./types.js";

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
  towers=[{x:335,y:180},{x:610,y:110+this.roll(141)},{x:885,y:110+this.roll(141)}];
  step(action:number){
    if(this.draft>=0){
      const p=this.choose(action);
      if(p===0)this.shield++;
      if(p===1)this.wide+=5;
      if(p===2)this.magnet+=12;
      return;
    }
    if(action<0 || action>1)bad();
    const speed=Math.min(10,5+this.level);
    this.dy=action?-8:Math.min(11,this.dy+1);
    this.y+=this.dy;
    this.grace--;
    let hit=this.y<10 || this.y>350;
    for(const t of this.towers){
      t.x-=speed;
      const offset=Math.abs(t.y-this.y);
      if(Math.abs(t.x-105)<=28 && offset+10>Math.min(104,Math.max(43,74-3*this.level)+this.wide))hit=true;
      if(t.x<105 && t.x+speed>=105){
        this.points+=60+this.bonus+(offset<=18+this.magnet?50:0);
        if(++this.gates%4===0)this.reward();
      }
      if(t.x< -24){t.x+=825;t.y=110+this.roll(141);}
    }
    if(hit){
      if(this.grace<=0 && this.shield--<=0){this.ended=true;return;}
      this.grace=16;this.dy=0;this.y=180;
    }
  }
}

class Kiln extends Run {
  grid:number[]=Array(96).fill(0);
  x=3; y=0; rot=0; fall=0; placed=0; slow=0; chain=0;
  pair=[this.roll(4)+1,this.roll(4)+1];
  next=[this.roll(4)+1,this.roll(4)+1];
  constructor(seed:number){
    super(seed);
    for(let i=88;i<96;i+=2)this.grid[i]=this.grid[i+1]=1+((i-88)/2+seed)%4;
  }
  valid(x:number,y:number,rot:number){
    const a=x+[1,0,-1,0][rot]!,b=y+[0,1,0,-1][rot]!;
    return x>=0 && x<8 && a>=0 && a<8 && y<12 && b>=0 && b<12 && !this.grid[x+y*8] && !this.grid[a+b*8];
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
      this.points+=cleared*(20+this.bonus)*combo+this.chain;
    }
  }
  step(action:number){
    if(this.draft>=0){
      const p=this.choose(action);
      if(p===0){this.grid.fill(0,88);this.settle();}
      if(p===1)this.slow+=2;
      if(p===2)this.chain+=65;
      return;
    }
    if(action<0 || action>4)bad();
    const x=this.x+(action===1?-1:action===2?1:0),rot=(this.rot+(action===3?1:0))%4;
    if(action && this.valid(x,this.y,rot)){this.x=x;this.rot=rot;}
    if(++this.fall<Math.min(22,Math.max(4,16-this.level)+this.slow) && action!==4)return;
    this.fall=0;
    while(this.valid(this.x,this.y+1,this.rot)){this.y++;if(action!==4)return;}
    const index=this.x+this.y*8;
    this.grid[index]=this.pair[0]!;
    this.grid[index+[1,8,-1,-8][this.rot]!]=this.pair[1]!;
    this.settle();
    this.x=3;this.y=0;this.rot=0;this.pair=this.next;this.next=[1+this.roll(4),1+this.roll(4)];
    if(!this.valid(3,0,0))this.ended=true;
    else if(++this.placed%6===0)this.reward();
  }
}

class Pearl extends Run {
  x=300; y=26; vx=0; vy=0; balls=6; age=0; cleared=0; wide=0; combo=0; clock=0; streak=0;
  pegs=this.rack();
  rack(){
    return Array.from({length:45},(_,i)=>({x:50+62*(i%9)+this.roll(21)-10,y:86+51*Math.floor(i/9)+this.roll(13)-6}));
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
      this.cleared++;
      this.points+=35+this.bonus+this.streak++*(6+this.combo);
      break;
    }
    if(this.y<348 && this.age<220)return;
    if(this.y>=348 && Math.abs(this.x-70-Math.abs(this.clock*5%920-460))<=42+this.wide){this.balls++;this.points+=25;}
    this.age=0;this.x=300;this.y=26;
    if(this.cleared>=Math.min(24,6+2*this.level)){
      this.reward();this.cleared=0;this.balls+=4;this.pegs=this.rack();
    }else if(!this.balls)this.ended=true;
  }
}

type Point={x:number,y:number};
function move(a:Point,x:number,y:number,speed:number){
  const dx=x-a.x,dy=y-a.y,m=Math.max(speed,Math.abs(dx),Math.abs(dy));
  a.x+=Math.trunc(dx*speed/m);a.y+=Math.trunc(dy*speed/m);
}
class Crypt extends Run {
  x=300; y=180; tx=300; ty=180; hp=10; damage=1; reach=115; cooldown=0; strike=0; hurt=0;
  enemies=this.wave();
  wave(){
    return Array.from({length:Math.min(15,3+this.level)},(_,i)=>{
      const boss=!i && this.level%3===0;
      return {x:i%2?575:25,y:26+this.roll(309),hp:(2+Math.floor(this.level/2))*(boss?3:1),boss};
    });
  }
  step(action:number){
    if(this.draft>=0){
      const p=this.choose(action);
      if(p===0)this.hp+=5;
      if(p===1)this.damage++;
      if(p===2)this.reach+=30;
      this.enemies=this.wave();
      return;
    }
    if(action===1 && this.cooldown>0 || action<0 || action>216001)bad();
    if(action>=2){
      this.tx=Math.max(20,Math.min(580,(action-2)%600));
      this.ty=Math.max(20,Math.min(340,Math.floor((action-2)/600)));
    }
    move(this,this.tx,this.ty,7);
    this.cooldown--;this.strike--;this.hurt--;
    if(action===1)this.cooldown=90;
    let nearest=sq(this.reach)+1,target=-1;
    for(const [i,e] of this.enemies.entries()){
      move(e,this.x,this.y,Math.min(6,2+Math.floor(this.level/3))-(e.boss?1:0));
      const d=sq(e.x-this.x)+sq(e.y-this.y);
      if(action===1 && d<=sq(155))e.hp-=this.damage+2;
      if(e.hp>0 && d<nearest){target=i;nearest=d;}
    }
    if(this.strike<=0 && target>=0){
      this.enemies[target]!.hp-=this.damage;
      this.strike=9;
    }
    for(const e of this.enemies){
      if(e.hp<=0)this.points+=(e.boss?200:40)+this.bonus;
      else if(this.hurt<=0 && sq(e.x-this.x)+sq(e.y-this.y)<=sq(e.boss?36:25)){
        this.hurt=18;this.hp-=e.boss?3:1;
      }
    }
    this.enemies=this.enemies.filter(e=>e.hp>0);
    if(this.hp<=0)this.ended=true;
    else if(!this.enemies.length)this.reward();
  }
}

export function replay(game:string,seed:number,ticks:number,tape:unknown[],activeBudget=MAX_TICKS){
  const run=game==="kite"?new Kite(seed):game==="kiln"?new Kiln(seed):game==="pearl"?new Pearl(seed):new Crypt(seed);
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
