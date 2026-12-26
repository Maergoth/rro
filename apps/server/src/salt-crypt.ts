import {ApiError} from "./types.js";

// Integer mirror of salt_crypt.gd. The tape contains only movement, casts
// and actual menu choices. Never accept a map, an item or a score from a phone.
const MAP=0,SKILL=1,LOOT=2,MARKET=3;
const HUNT=1,CHEST=2,TRADER=3,WARDEN=4,BOSS=5,ELITE=6;
const POTION=216003,STAIRS=21;
const caps=[2,3,3,3,6,0,3,2];
type Point={x:number,y:number};
type Enemy=Point & {hp:number,kind:number,delay:number,slow:number};
type Warning=Point & {radius:number,delay:number,power:number};
const invalid=():never=>{throw new ApiError(400,"Invalid Salt Crypt replay.");};
const sq=(n:number)=>n*n;
const distance=(a:Point,b:Point)=>sq(a.x-b.x)+sq(a.y-b.y);
function move(a:Point,b:Point,speed:number){
  const dx=b.x-a.x,dy=b.y-a.y,m=Math.max(speed,Math.abs(dx),Math.abs(dy));
  a.x+=Math.trunc(dx*speed/m);a.y+=Math.trunc(dy*speed/m);
}

export class SaltCrypt {
  points=0;level=1;ended=false;draft=-1;floor=0;visited=0;cell=0;sealed=true;
  rooms:number[]=[];seen=new Set<number>();
  hero={x:300,y:180};target={x:300,y:180};
  hp=28;gold=0;tonics=1;xp=0;cooldown=0;strike=0;hurt=0;kills=0;elapsed=0;
  gear=[0,0,0];skills:number[]=caps.map(()=>0);options:number[]=[];
  slot=-1;rank=0;
  enemies:Enemy[]=[];warnings:Warning[]=[];
  constructor(private seed:number){this.nextFloor();}
  roll(n:number){this.seed=this.seed*48271%2147483647;return this.seed%n;}
  get maximum(){return 28+this.gear[1]!*5+this.skills[5]!*6;}
  get power(){return 3+this.gear[0]!+this.skills[4]!;}
  get reach(){return 146+this.gear[2]!*12;}
  get threat(){return this.visited-1+3*(this.floor-1);}
  get required(){return 8+4*(this.level-1);}
  score(base:number){this.points+=Math.floor(base*(100+(this.visited-1)*12)/100);}
  adjacent(a:number,b:number){return Math.abs(a%5-b%5)+Math.abs(Math.floor(a/5)-Math.floor(b/5))===1;}
  nextFloor(){
    this.floor++;
    this.rooms=Array(20).fill(0);
    this.seen.clear();this.sealed=true;
    // Carve a path with three vertical bends, then grow side passages.
    // The seal and staircase remain reachable on every seed.
    let row=1+this.roll(2);
    const start=row*5;
    this.rooms[start]=HUNT;
    for(let x=1;x<=3;x++){
      this.rooms[x+row*5]=HUNT;
      row+=row===0?1:row===3?-1:this.roll(2)?1:-1;
      this.rooms[x+row*5]=[0,CHEST,WARDEN,TRADER][x]!;
    }
    this.rooms[4+row*5]=BOSS;
    for(const room of [HUNT,CHEST,TRADER,ELITE,HUNT]){
      const options:number[]=[];
      for(let i=0;i<20;i++)if(!this.rooms[i]&&i%5<4&&this.rooms.some((r,k)=>r&&this.adjacent(i,k)))options.push(i);
      this.rooms[options[this.roll(options.length)]!]=room;
    }
    this.visit(start);
  }
  visit(cell:number){
    this.cell=cell;
    if(this.seen.has(cell))return;
    this.seen.add(cell);this.visited++;
    const room=this.rooms[cell]!;
    if(room===TRADER){this.draft=MARKET;return;}
    if(room===CHEST){this.drop(1);this.draft=LOOT;return;}
    this.draft=-1;
    this.hero={x:300,y:180};this.target={...this.hero};
    this.warnings=[];this.enemies=[];
    this.hurt=0;this.strike=0;this.elapsed=0;this.cooldown=Math.min(this.cooldown,30);
    const chief=room===BOSS?4:room===WARDEN||room===ELITE?3:0;
    // A caster holds beyond the starter lantern's reach. Close the gap
    // while dodging its marked attacks and the slower armoured guard.
    const count=Math.min(14,6+Math.floor(this.threat/3))-(chief?1:0);
    const caster=chief?-1:this.roll(2);
    for(let i=0;i<count;i++){
      const kind=i===0&&chief?chief:i===caster?1:!chief&&i===3?2:
        this.visited===1||this.roll(8)<5?0:1+this.roll(2);
      const hp=[7,9,13,32,60][kind]!+Math.floor(this.threat/2)*(kind===4?5:kind===3?3:1)
        +Math.floor(sq(this.threat)/55)*(kind===4?3:kind===3?2:1);
      // Divide each wall into separated spawn lanes. Leave the centre
      // clear, with at least 16 ticks to escape a marked cast.
      const edge=i%4,lane=Math.floor((edge<2?280:432)/Math.ceil((count-edge)/4));
      const offset=Math.floor(i/4)*lane+this.roll(lane-32);
      const x=edge<2?(edge?564:36):100+offset;
      const y=edge<2?56+offset:edge===2?42:318;
      // The opening warning resolves before a guard can reach the centre.
      this.enemies.push({x,y,hp,kind,delay:22+this.roll(this.visited===1?18:30),slow:0});
    }
  }
  drop(extra:number){
    this.slot=this.roll(3);
    this.rank=Math.min(10,1+Math.floor(this.threat/7)+extra+Number(this.roll(4)===0));
  }
  offer(){
    this.draft=SKILL;this.options=[];
    const pool=caps.map((_,i)=>i).filter(i=>!caps[i]||this.skills[i]!<caps[i]!);
    if(pool.length<3)pool.push(8,9);
    for(let i=0;i<3;i++)this.options.push(pool.splice(this.roll(pool.length),1)[0]!);
  }
  clear(){
    const room=this.rooms[this.cell]!;
    if(room===WARDEN)this.sealed=false;
    if(room===BOSS)this.score(480);
    if(room===BOSS||room===WARDEN||room===ELITE||this.roll(3)===0)this.drop(room===BOSS?2:0);
    this.draft=this.slot<0?MAP:LOOT;
    if(this.xp>=this.required){this.xp-=this.required;this.level++;this.offer();}
  }
  choose(action:number){
    if(this.draft===MAP){
      if(action===STAIRS&&this.rooms[this.cell]===BOSS){
        this.hp=Math.min(this.maximum,this.hp+8);this.nextFloor();return;
      }
      const dest=action-1;
      if(!this.rooms[dest]||!this.adjacent(this.cell,dest)||(this.rooms[dest]===BOSS&&this.sealed))invalid();
      this.visit(dest);return;
    }
    if(action<1||action>3)invalid();
    if(this.draft===SKILL){
      const id=this.options[action-1]!;
      if(id===8)this.tonics++;
      else if(id===9)this.gold+=6;
      else this.skills[id]!++;
      if(id===5)this.hp+=6;
      this.draft=this.slot<0?MAP:LOOT;
    }else if(this.draft===LOOT){
      if(action===1){
        const prior=this.maximum;
        this.gear[this.slot]=this.rank;
        this.hp=Math.max(1,this.hp+this.maximum-prior);
      }else if(action===2)this.gold+=this.rank*3;
      else this.tonics++;
      this.slot=-1;this.draft=MAP;
    }else{
      const cost=[12,5,0][action-1]!;
      if(this.gold<cost)invalid();
      this.gold-=cost;
      if(action===1)this.offer();
      else {if(action===2)this.tonics++;this.draft=MAP;}
    }
  }
  hit(power:number){
    if(this.hurt<=0){this.hp-=power;this.hurt=18;}
  }
  step(action:number){
    if(this.draft>=0){this.choose(action);return;}
    if(action===POTION){
      if(!this.tonics||this.hp>=this.maximum)invalid();
      this.tonics--;this.hp=Math.min(this.maximum,this.hp+12);
    }else{
      if(action===1&&this.cooldown>0||action<0||action>216001)invalid();
      if(action>=2)this.target={x:Math.max(24,Math.min(576,(action-2)%600)),y:Math.max(28,Math.min(332,Math.floor((action-2)/600)))};
    }
    move(this.hero,this.target,7);
    this.cooldown--;this.strike--;this.hurt--;
    if(action===1)this.cooldown=90-12*this.skills[3]!;
    for(const w of this.warnings)if(--w.delay===0&&distance(w,this.hero)<=sq(w.radius))this.hit(w.power);
    this.warnings=this.warnings.filter(w=>w.delay>0);
    // Garden flowers enclose the player's path. Foundry jets sweep a row.
    this.elapsed++;
    if(this.floor%3===2&&this.elapsed%62===30){
      for(const dir of [-1,1])this.warnings.push({x:this.hero.x+dir*60,y:this.hero.y,radius:65,delay:16,power:4});
    }else if(this.floor%3===0&&this.elapsed%68===28){
      for(let x=50;x<600;x+=100)this.warnings.push({x,y:this.hero.y,radius:58,delay:16,power:5});
    }
    for(const e of this.enemies){
      const speed=Math.max(1,Math.min(6,3+Math.floor(this.threat/7))-(e.kind===2||e.kind===4?1:0)-(e.slow>0?2:0));
      e.slow--;
      if(e.kind!==1||distance(e,this.hero)>sq(172))move(e,this.hero,speed);
      if(action===1&&distance(e,this.hero)<=sq(155))e.hp-=this.power+3;
    }
    if(this.strike<=0){
      const struck=new Set<Enemy>();
      for(let shot=0;shot<=this.skills[0]!;shot++){
        let nearest=sq(this.reach)+1,victim:Enemy|undefined;
        for(const e of this.enemies){
          const d=distance(e,this.hero);
          if(e.hp>0&&!struck.has(e)&&d<nearest){victim=e;nearest=d;}
        }
        if(!victim)break;
        struck.add(victim);
        victim.hp-=this.power;victim.slow=this.skills[6]!*9;
        this.strike=9-this.skills[2]!;
        if(this.skills[1])for(const e of this.enemies)if(e!==victim&&distance(e,victim)<=sq(65))e.hp-=this.skills[1]!;
      }
    }
    for(const e of this.enemies){
      if(e.hp<=0){
        this.score([40,55,70,190,360][e.kind]!);
        this.gold+=e.kind>=3?4:1;this.xp+=e.kind>=3?3:1;
        if(++this.kills%5===0)this.hp=Math.min(this.maximum,this.hp+this.skills[7]!);
      }else{
        if(distance(e,this.hero)<=sq(e.kind>=3?35:24))this.hit([3,2,4,4,6][e.kind]!+Math.floor(this.threat/9));
        if((e.kind===1||e.kind>=3)&&--e.delay<=0){
          const boss=e.kind===4;
          this.warnings.push({...this.hero,radius:boss?74:e.kind===3?56:40,delay:16,power:boss?6:3});
          e.delay=boss?33:48;
        }
      }
    }
    this.enemies=this.enemies.filter(e=>e.hp>0);
    if(this.hp<=0)this.ended=true;
    else if(!this.enemies.length)this.clear();
  }
}
