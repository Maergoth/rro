import {ApiError} from "./types.js";

// Integer mirror of salt_crypt.gd. The tape contains only movement, casts
// and actual menu choices. Never accept a map, an item or a score from a phone.
const MAP=-2,SKILL=1,LOOT=2,MARKET=3,CLASS=4;
const HUNT=1,CHEST=2,TRADER=3,WARDEN=4,BOSS=5,ELITE=6,SPRING=7,FORGE=8;
const POTION=216003,PACK=216004;
const middle={x:300,y:180};
const doors=new Map<number,Point>([[-5,{x:300,y:28}],[1,{x:576,y:180}],[5,{x:300,y:332}],[-1,{x:24,y:180}]]);
const LAMP=0,BASTION=1,FROST=2;
const CRAB=0,MAGE=1,GUARD=2,KEEPER=3,LORD=4,RAM=5,MOTH=6,EEL=7;
const caps=[2,3,3,3,6,0,3,2];
type Point={x:number,y:number};
type Enemy=Point & {hp:number,kind:number,delay:number,slow:number,turn:number,stun:number,
  push:Point,aim:Point,wind:number,dash:number};
type Block=Point & {w:number,h:number,powder:boolean};
type Warning=Point & {radius:number,delay:number,power:number};
const invalid=():never=>{throw new ApiError(400,"Invalid Salt Crypt replay.");};
const sq=(n:number)=>n*n;
const distance=(a:Point,b:Point)=>sq(a.x-b.x)+sq(a.y-b.y);
function velocity(a:Point,b:Point,speed:number){
  const dx=b.x-a.x,dy=b.y-a.y,m=Math.max(speed,Math.abs(dx),Math.abs(dy));
  return {x:Math.trunc(dx*speed/m),y:Math.trunc(dy*speed/m)};
}
const clamp=(x:number,y:number)=>({x:Math.max(24,Math.min(576,x)),y:Math.max(28,Math.min(332,y))});
const same=(a:Point,b:Point)=>a.x===b.x&&a.y===b.y;
// Solids use centre / half extents. The last entry is an explosive salt keg.
// Spawn lanes run around the outside. Both inner alleys and the centre stay open.
const layouts:[number,number,number,number][][]=[
  [[204,132,21,21],[396,228,21,21],[395,111,12,12]],
  [[196,104,62,14],[404,256,62,14],[224,237,18,18],[376,123,18,18],[300,106,12,12]],
  [[152,180,19,65],[448,180,19,65],[300,99,36,14],[300,261,36,14],[216,182,12,12]],
  [[196,113,20,20],[404,113,20,20],[196,247,20,20],[404,247,20,20],[300,261,12,12]],
  [[238,180,14,51],[362,180,14,51],[134,104,21,14],[466,256,21,14],[468,122,12,12]],
  [[181,180,40,19],[419,180,40,19],[300,103,19,19],[300,257,19,19],[129,102,12,12]]
];
// Exact integer segment vs box test, including the perpendicular separating axis.
function cuts(a:Point,b:Point,wall:Block,pad:number){
  const w=wall.w+pad,h=wall.h+pad,x=a.x-wall.x,y=a.y-wall.y,dx=b.x-a.x,dy=b.y-a.y;
  return Math.abs(2*x+dx)<=2*w+Math.abs(dx)&&Math.abs(2*y+dy)<=2*h+Math.abs(dy)
    && Math.abs(x*dy-y*dx)<=w*Math.abs(dy)+h*Math.abs(dx);
}

// Each base has its own tradeoff. Bonuses roll without replacement. Keep
// this order identical to the phone. No client-supplied items enter a run.
const FORCE=0,LIFE=1,RANGE=2,HASTE=3,PACE=4,FOCUS=5,SPLASH=6,CHILL=7,LEECH=8;
type Item={slot:number,base:number,quality:number,stats:number[],value:number};
function plain(slot:number):Item{
  return {slot,base:-1,quality:0,stats:Array(9).fill(0),value:0};
}
export class SaltCrypt {
  points=0;level=1;ended=false;draft=-1;floor=0;visited=0;cell=0;sealed=true;
  archetype=LAMP;guard=0;layout=0;blocks:Block[]=[];
  private corners:Point[]=[];
  private paths:number[][]=[];
  rooms:number[]=[];seen=new Set<number>();
  hero={x:300,y:180};target={x:300,y:180};
  hp=28;gold=0;tonics=1;xp=0;cooldown=0;strike=0;hurt=0;kills=0;elapsed=0;
  gear=[0,1,2].map(plain);skills:number[]=caps.map(()=>0);options:number[]=[];
  pack:Item[]=[];pending:Item|undefined;fromPack=-1;
  totals:number[]=Array(9).fill(0);
  event=false;walking=false;
  halls=new Map<number,{layout:number,blocks:Block[]}>();
  enemies:Enemy[]=[];warnings:Warning[]=[];
  constructor(private seed:number){this.nextFloor();this.draft=CLASS;}
  roll(n:number){this.seed=this.seed*48271%2147483647;return this.seed%n;}
  get maximum(){return [28,38,22][this.archetype]!+this.totals[LIFE]!+this.skills[5]!*6;}
  get power(){return [3,5,2][this.archetype]!+this.totals[FORCE]!+this.skills[4]!;}
  get reach(){return [146,98,188][this.archetype]!+this.totals[RANGE]!;}
  get speed(){return [7,6,8][this.archetype]!+this.totals[PACE]!;}
  get period(){return Math.max(3,[9,11,7][this.archetype]!-this.skills[2]!-this.totals[HASTE]!);}
  get radius(){return [155,131,185][this.archetype]!;}
  get threat(){return this.visited-1+3*(this.floor-1);}
  get required(){return 8+4*(this.level-1);}
  score(base:number){this.points+=Math.floor(base*(100+(this.visited-1)*12)/100);}
  adjacent(a:number,b:number){return Math.abs(a%5-b%5)+Math.abs(Math.floor(a/5)-Math.floor(b/5))===1;}
  nextFloor(){
    this.floor++;
    this.rooms=Array(20).fill(0);
    this.seen.clear();this.halls.clear();this.sealed=true;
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
    for(const room of [HUNT,CHEST,TRADER,ELITE,HUNT,SPRING,FORGE]){
      const options:number[]=[];
      for(let i=0;i<20;i++)if(!this.rooms[i]&&i%5<4&&this.rooms.some((r,k)=>r&&this.adjacent(i,k)))options.push(i);
      // Grow the new side rooms from the floor seed without rerolling the
      // opening encounter or breaking existing routes to the stairs.
      const branch=room===SPRING||room===FORGE?this.seed%options.length:this.roll(options.length);
      this.rooms[options[branch]!]=room;
    }
    this.visit(start);
  }
  visit(cell:number,entry=0){
    this.cell=cell;
    const room=this.rooms[cell]!;
    const gate=doors.get(-entry);
    this.hero=gate?{x:gate.x===300?300:gate.x<300?64:536,y:gate.y===180?180:gate.y<180?58:302}:{...middle};
    this.target={...this.hero};this.walking=false;
    this.warnings=[];this.enemies=[];
    this.hurt=entry?23:0;this.guard=0;this.strike=0;this.elapsed=0;this.cooldown=Math.min(this.cooldown,30);
    const hall=this.halls.get(cell);
    this.blocks=hall?.blocks??[];this.layout=hall?.layout??0;
    this.draft=MAP;this.event=false;
    if(this.seen.has(cell)){this.navigation();return;}
    this.seen.add(cell);this.visited++;
    if([SPRING,FORGE,TRADER,CHEST].includes(room)){
      this.event=true;this.navigation();return;
    }
    this.draft=-1;
    const chief=room===BOSS?4:room===WARDEN||room===ELITE?3:0;
    // A caster holds beyond the starter lantern's reach. Close the gap
    // while dodging its marked attacks and the slower armoured guard.
    const count=Math.min(14,6+Math.floor(this.threat/3))-(chief?1:0);
    const caster=chief?-1:this.roll(2);
    for(let i=0;i<count;i++){
      const kind=i===0&&chief?chief:i===caster?MAGE:!chief&&i===3?GUARD:
        this.visited===1?CRAB:i===4?RAM+this.roll(3):[CRAB,CRAB,GUARD,RAM,MOTH,EEL][this.roll(6)]!;
      const hp=[7,9,13,32,60,12,7,8][kind]!+Math.floor(this.threat/2)*(kind===LORD?5:kind===KEEPER?3:1)
        +Math.floor(sq(this.threat)/55)*(kind===LORD?3:kind===KEEPER?2:1);
      // Divide each wall into separated spawn lanes. Leave the centre
      // clear, with at least 16 ticks to escape a marked cast.
      const edge=i%4,lane=Math.floor((edge<2?280:432)/Math.ceil((count-edge)/4));
      const offset=Math.floor(i/4)*lane+this.roll(lane-32);
      const x=edge<2?(edge?564:36):100+offset;
      const y=edge<2?56+offset:edge===2?42:318;
      // The opening warning resolves before a guard can reach the centre.
      this.enemies.push({x,y,hp,kind,delay:22+this.roll(this.visited===1?18:30),slow:0,
        push:{x:0,y:0},aim:{x,y},wind:0,dash:0,stun:0,turn:i%2?1:-1});
    }
    this.layout=this.visited===1?0:1+this.roll(layouts.length-1);
    const shape=layouts[this.layout]!,flip=this.roll(2);
    this.blocks=shape.map(([x,y,w,h],i)=>({x:flip?600-x:x,y,w,h,powder:i===shape.length-1}));
    this.halls.set(cell,{layout:this.layout,blocks:this.blocks});
    this.navigation();
  }
  explore(action:number){
    if(action>=PACK){
      const item=this.pack[action-PACK];
      if(!item)return invalid();
      this.pending=item;this.fromPack=action-PACK;this.draft=LOOT;
      this.walking=false;this.target={...this.hero};return;
    }
    if(action<0||action>216001||action===1&&!this.event&&this.rooms[this.cell]!==BOSS)invalid();
    if(action){
      this.target=action===1?{...middle}:this.destination({x:(action-2)%600,y:Math.floor((action-2)/600)});
      this.walking=true;
    }
    if(!this.walking)return;
    this.walk(this.hero,this.target,this.speed);
    const room=this.rooms[this.cell]!;
    if((this.event||room===BOSS)&&distance(this.target,middle)<=40**2&&distance(this.hero,middle)<=38**2){
      this.walking=false;this.target={...this.hero};
      if(room===BOSS){this.hp=Math.min(this.maximum,this.hp+8);this.nextFloor();return;}
      this.event=false;
      if(room===CHEST)this.drop(1);
      else this.draft=room===TRADER?MARKET:room;
      return;
    }
    if(!this.event)for(const [step,door] of doors){
      const next=this.cell+step;
      if(!this.rooms[next]||!this.adjacent(this.cell,next)||(this.rooms[next]===BOSS&&this.sealed))continue;
      if(distance(this.target,door)<=32**2&&distance(this.hero,door)<=29**2){this.visit(next,step);return;}
    }
    if(same(this.hero,this.target))this.walking=false;
  }
  drop(extra:number,slot=this.roll(3)){
    const item=plain(slot),s=item.stats;
    const base=item.base=slot*3+this.roll(3);
    const luck=this.roll(100)+extra*12;
    const quality=item.quality=luck>=95?3:luck>=65?2:1;
    const strength=1+Math.min(5,Math.floor(this.threat/9))+this.roll(2);
    switch(base){
      case 0:s[FORCE]=strength+2;s[HASTE]=-2;break;
      case 1:s[HASTE]=2;s[RANGE]=-18;break;
      case 2:s[FORCE]=strength;s[SPLASH]=1;break;
      case 3:s[LIFE]=strength*5+6;s[PACE]=-1;break;
      case 4:s[LIFE]=strength*2;s[PACE]=2;break;
      case 5:s[LIFE]=strength*3;s[LEECH]=1;break;
      case 6:s[RANGE]=strength*14+20;break;
      case 7:s[FOCUS]=16;s[CHILL]=6;break;
      case 8:s[SPLASH]=2;s[RANGE]=-12;break;
    }
    const pool=s.flatMap((v,i)=>v?[]:[i]);
    for(let i=0;i<quality;i++){
      const stat=pool.splice(this.roll(pool.length),1)[0]!;
      s[stat]=[1,4,14,1,1,8,1,7,1][stat]!+(stat<=RANGE?this.roll(3):0);
    }
    item.value=2*quality+strength;
    this.pending=item;this.draft=LOOT;
  }
  decide(action:number){
    const item=this.pending;
    if(!item||action<1||action>4)return invalid();
    const old=this.gear[item.slot]!;
    if(this.fromPack>=0)this.pack.splice(this.fromPack,1);
    if(action===1){
      if(old.quality)this.pack.push(old);
      this.gear[item.slot]=item;
      this.totals=this.totals.map((value,i)=>value-old.stats[i]!+item.stats[i]!);
      this.hp=Math.min(this.hp,this.maximum);
    }else if(action===2)this.gold+=item.value;
    else if(action===3)this.tonics++;
    else if(this.fromPack>=0)this.pack.splice(this.fromPack,0,item);
    else this.pack.push(item);
    this.pending=undefined;this.fromPack=-1;this.draft=MAP;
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
    this.target={...this.hero};this.walking=false;this.warnings=[];
    this.drop(room===BOSS?2:room===WARDEN||room===ELITE?1:0);
    if(this.xp>=this.required){this.xp-=this.required;this.level++;this.offer();}
  }
  choose(action:number){
    if(this.draft===LOOT){this.decide(action);return;}
    if(action<1||action>3)invalid();
    if(this.draft===CLASS){
      this.archetype=action-1;this.hp=this.maximum;this.draft=-1;
    }else if(this.draft===SPRING){
      if(action===1&&this.hp>=this.maximum||action===3&&this.hp<=6)invalid();
      if(action===3){this.hp-=6;this.offer();return;}
      if(action===1)this.hp=Math.min(this.maximum,this.hp+16);
      else this.tonics++;
      this.draft=MAP;
    }else if(this.draft===FORGE){
      this.drop(2,action-1);
    }else if(this.draft===SKILL){
      const id=this.options[action-1]!;
      if(id===8)this.tonics++;
      else if(id===9)this.gold+=6;
      else this.skills[id]!++;
      if(id===5)this.hp+=6;
      this.draft=this.pending?LOOT:MAP;
    }else{
      const cost=[12,5,0][action-1]!;
      if(this.gold<cost)invalid();
      this.gold-=cost;
      if(action===1)this.offer();
      else {if(action===2)this.tonics++;this.draft=MAP;}
    }
  }
  hit(power:number){
    if(this.hurt<=0&&this.guard<=0){this.hp-=power;this.hurt=18;}
  }
  // Rebuild only when the room changes or a keg breaks. Walkers route around
  // the same expanded boxes used by the collision step, shots use the bare box.
  blocked(a:Point,b:Point,pad=10){return this.blocks.find(w=>cuts(a,b,w,pad));}
  navigation(){
    this.corners=[];
    for(const b of this.blocks)for(const dx of [-1,1])for(const dy of [-1,1]){
      this.corners.push({x:b.x+(b.w+13)*dx,y:b.y+(b.h+13)*dy});
    }
    this.paths=this.corners.map(a=>this.corners.map(b=>this.blocked(a,b)?100000:Math.floor(Math.sqrt(distance(a,b)))));
    for(const [k,via] of this.paths.entries())for(const row of this.paths){
      const leg=row[k]!;
      for(let i=0;i<row.length;i++)row[i]=Math.min(row[i]!,leg+via[i]!);
    }
  }
  destination(p:Point){
    const t=clamp(p.x,p.y),b=this.blocked(t,t);
    if(!b)return t;
    const dx=t.x-b.x,dy=t.y-b.y;
    if(Math.abs(dx)-b.w>Math.abs(dy)-b.h)t.x=b.x+(dx<0?-1:1)*(b.w+11);
    else t.y=b.y+(dy<0?-1:1)*(b.h+11);
    return t;
  }
  waypoint(a:Point,b:Point){
    if(!this.blocked(a,b))return b;
    let best=100000,next=a;
    const legs=this.corners.map(q=>this.blocked(q,b)?100000:Math.floor(Math.sqrt(distance(q,b))));
    for(let i=0;i<this.corners.length;i++){
      const p=this.corners[i]!;
      if(same(a,p)||this.blocked(a,p))continue;
      const first=Math.floor(Math.sqrt(distance(a,p)));
      for(let j=0;j<legs.length;j++){
        const cost=first+this.paths[i]![j]!+legs[j]!;
        if(cost<best){best=cost;next=p;}
      }
    }
    return next;
  }
  walk(a:Point,b:Point,speed:number){
    const goal=this.waypoint(a,b),v=velocity(a,goal,speed);
    // A rounded diagonal can graze a corner by one pixel. Slide on that face.
    const next=clamp(a.x+v.x,a.y+v.y);
    if(!this.blocked(a,next)){Object.assign(a,next);return;}
    // At grazing angles integer truncation can erase the lateral step.
    // Make that one pixel of progress before retrying the main axis.
    if(!v.x)next.x+=Math.sign(goal.x-a.x);
    if(!v.y)next.y+=Math.sign(goal.y-a.y);
    const side={x:next.x,y:a.y};
    if(!this.blocked(a,side))a.x=side.x;
    if(!this.blocked(a,{x:a.x,y:next.y}))a.y=next.y;
  }
  detonate(keg:Block){
    this.blocks.splice(this.blocks.indexOf(keg),1);
    this.navigation();
    for(const e of this.enemies)if(distance(e,keg)<=sq(97)){
      e.hp-=8;e.stun=12;e.wind=0;e.dash=0;
      e.push=velocity(keg,e,14);
    }
  }
  rush(e:Enemy,v:Point){
    const next=clamp(e.x+v.x,e.y+v.y),wall=this.blocked(e,next);
    if(!wall&&next.x===e.x+v.x&&next.y===e.y+v.y){Object.assign(e,next);return;}
    e.dash=0;e.push={x:0,y:0};e.stun=13;e.hp-=3;
    if(wall?.powder)this.detonate(wall);
  }
  enemyStep(e:Enemy){
    const kind=e.kind,chief=kind===KEEPER||kind===LORD;
    const speed=Math.max(1,Math.min(6,3+Math.floor(this.threat/7))-(kind===GUARD||kind===LORD?1:0)-(e.slow>0?2:0));
    e.slow--;
    if(e.push.x||e.push.y){
      const v=e.push;
      e.push={x:Math.trunc(v.x*2/3),y:Math.trunc(v.y*2/3)};
      this.rush(e,v);return;
    }
    if(e.stun>0){e.stun--;return;}
    if(e.wind>0){if(--e.wind===0)e.dash=16;return;}
    if(e.dash>0){
      e.dash--;
      this.rush(e,velocity(e,e.aim,kind===RAM?17:13));
      if(same(e,e.aim))e.dash=0;
      return;
    }
    const d=distance(e,this.hero);
    // Each turn lasts several ticks. Ranged foes strafe or retreat, eels
    // intercept, rams commit to a visible line even if the player moves.
    if(--e.delay<=0){
      e.turn=this.roll(2)?1:-1;
      e.delay=25+this.roll(22);
      if(kind===RAM||kind===GUARD&&this.elapsed>55||chief&&this.elapsed>64&&this.roll(2)){
        e.aim={...this.hero};e.wind=kind===RAM?13:17;return;
      }
      if(kind===MAGE||chief||kind===MOTH){
        const boss=kind===LORD;
        this.warnings.push({...this.hero,radius:boss?74:chief?56:kind===MOTH?33:40,delay:16,power:boss?6:3});
        e.delay=boss?33:48;
      }
    }
    let aim=this.hero;
    if(kind===MAGE&&d<=sq(this.archetype===FROST?210:172))return;
    if(kind===MOTH&&d<sq(143)||kind===EEL||kind===CRAB&&e.delay<16&&d>sq(75)){
      const side=kind===MOTH?91:kind===EEL?54:35;
      const offset=velocity(e,this.hero,side);
      const t=kind===MOTH?e:this.hero;
      aim=this.destination({x:t.x-e.turn*offset.y,y:t.y+e.turn*offset.x});
    }
    this.walk(e,aim,kind===EEL?speed+2:speed);
  }
  step(action:number){
    if(this.draft===MAP){this.explore(action);return;}
    if(this.draft>=0){this.choose(action);return;}
    if(action===POTION){
      if(!this.tonics||this.hp>=this.maximum)invalid();
      this.tonics--;this.hp=Math.min(this.maximum,this.hp+12);
    }else{
      if(action===1&&this.cooldown>0||action<0||action>216001)invalid();
      if(action>=2)this.target=this.destination({x:(action-2)%600,y:Math.floor((action-2)/600)});
    }
    this.walk(this.hero,this.target,this.speed);
    this.cooldown--;this.strike--;this.hurt--;
    if(this.guard>0)this.guard--;
    if(action===1){
      this.cooldown=Math.max(24,90-12*this.skills[3]!-this.totals[FOCUS]!);
      if(this.archetype===BASTION)this.guard=24;
      const keg=this.blocks.find(b=>b.powder&&distance(b,this.hero)<=sq(this.radius));
      if(keg)this.detonate(keg);
    }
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
      if(e.hp<=0)continue;
      this.enemyStep(e);
      if(action===1&&distance(e,this.hero)<=sq(this.radius)){
        e.hp-=this.power+3;e.dash=0;e.wind=0;
        if(this.archetype===FROST){e.stun=23;e.slow=38;}
        else e.push=velocity(this.hero,e,this.archetype===LAMP?18:13);
      }
    }
    if(this.strike<=0){
      const struck=new Set<Enemy>();
      for(let shot=0;shot<=this.skills[0]!;shot++){
        let nearest=sq(this.reach)+1,victim:Enemy|undefined;
        for(const e of this.enemies){
          const d=distance(e,this.hero);
          if(e.hp>0&&!struck.has(e)&&d<nearest&&!this.blocked(this.hero,e,0)){victim=e;nearest=d;}
        }
        if(!victim)break;
        struck.add(victim);
        victim.hp-=this.power;victim.slow=Math.max(victim.slow,this.skills[6]!*9+this.totals[CHILL]!+(this.archetype===FROST?9:0));
        this.strike=this.period;
        const splash=this.skills[1]!+this.totals[SPLASH]!+Number(this.archetype===BASTION);
        if(splash)for(const e of this.enemies)if(e!==victim&&distance(e,victim)<=sq(65))e.hp-=splash;
      }
    }
    for(const e of this.enemies){
      const chief=e.kind===KEEPER||e.kind===LORD;
      if(e.hp<=0){
        this.score([40,55,70,190,360,75,60,55][e.kind]!);
        this.gold+=chief?4:1;this.xp+=chief?3:1;
        if(++this.kills%5===0)this.hp=Math.min(this.maximum,this.hp+this.skills[7]!+this.totals[LEECH]!);
      }else{
        if(!e.stun&&!e.wind&&distance(e,this.hero)<=sq(chief?35:24))
          this.hit([3,2,4,4,6,5,2,3][e.kind]!+Math.floor(this.threat/9));
      }
    }
    this.enemies=this.enemies.filter(e=>e.hp>0);
    if(this.hp<=0)this.ended=true;
    else if(!this.enemies.length)this.clear();
  }
}
