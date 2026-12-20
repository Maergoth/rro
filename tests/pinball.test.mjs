import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import test from "node:test";
import {PinballRound} from "../dist/server/parlor-pinball.js";

const left=1,right=2,spring=4;
const run=(ticks,buttons=0)=>(ticks<<3)|buttons;

test("every High Tide launch strength escapes the center without help",t=>{
  // Set RRO_PINBALL_TRACES for both check-parlor-pinball.gd and this test
  // to compare the real client prediction and the server every 40 ticks.
  const traces=process.env.RRO_PINBALL_TRACES && JSON.parse(readFileSync(process.env.RRO_PINBALL_TRACES,"utf8"));
  if(traces)assert.equal(traces.length,182);
  let samples=0,jackpots=0,boosts=0,skills=0;
  for(let power=1;power<=182;power++){
    const game=new PinballRound(0);
    assert.equal(game.run([run(power,spring)],1000),true);
    let batch=0;
    for(;batch<180;){
      batch++;
      assert.equal(game.run([run(40)],1000+batch*1000/6),true);
      const f=game.frame();
      assert.equal(f.length,30);
      assert.ok(f.every(Number.isSafeInteger));
      if(traces){
        const want=traces[power-1][batch-1];
        const where="power "+power+", sample "+batch;
        for(const i of [1,2,5,6,7,8,17,18,25,26,27,28,29])assert.equal(f[i],want[i],where+", field "+i);
        for(const i of [11,12])assert.ok(Math.abs(f[i]-want[i])<=3,where+", position "+i);
      }
      samples++;
      if(f[1]!==1)break;
    }
    if(traces)assert.equal(traces[power-1].length,batch);
    assert.notEqual(game.frame()[1],1,"orbit at power "+power);
    if(game.frame()[5]>1)boosts++;
    if(game.frame()[25])skills++;
    if(game.frame()[28])jackpots++;
  }
  assert.ok(jackpots>0 && boosts>0 && skills>0);
  t.diagnostic(samples+" samples across 182 launches, "+jackpots+" won jackpots"+(traces?" with Godot comparison":""));
});

test("the repeating sling orbit clears and a third return feeds a flipper",()=>{
  const game=new PinballRound(0);
  // Reproduce the old left/right limit cycle from a live shot.
  Object.assign(game,{phase:1,gate:true,x:640.625,y:480.5,u:479,v:64});
  for(let tick=0;tick<240 && game.y>380 && game.y<550;tick++)game.run([run(1)],1000);
  assert.ok(game.y<=380 || game.y>=550);
  Object.assign(game,{slingChain:2,x:512,y:480,u:-500,v:0});
  game.run([run(1)],1100);
  assert.ok(game.u>0 && game.v>0 && !game.slingChain);
});

test("target pairs retract, timed jackpots rotate, saves and multiplier caps stay authoritative",()=>{
  const game=new PinballRound(0);
  // Seed exact contacts to isolate timing and point values. Run through
  // the same command decoder and collision path as an ordinary wager.
  const contact=(x,y,u,v)=>{
    Object.assign(game,{phase:1,gate:true,x,y,u,v});
    assert.equal(game.run([run(1)],1000),true);
    return game.frame();
  };
  const bank=(i,left=true)=>contact(left?417:807,249+58*i,left?-500:500,0);
  assert.equal(bank(0)[26],1);
  assert.equal(bank(0,false)[2],500);
  bank(2,false);
  assert.equal(bank(1)[27],12*240);
  assert.equal(game.score,1500);
  assert.equal(contact(516,173,0,410)[28],0);
  assert.ok(game.v<=-970);
  assert.equal(contact(607,276,0,410)[28],1);
  assert.equal(game.score,7100);
  assert.equal(game.frame()[10],300);
  assert.deepEqual(game.frame().slice(26,29),[0,0,1]);
  assert.equal(contact(701,165,0,410)[5],2);
  assert.equal(game.score,9600);
  bank(0);bank(1);bank(2);
  game.beacon=1;
  assert.deepEqual(contact(615,413,0,0).slice(26,29),[0,0,1]);
  for(const index of [0,2,1,0]){
    const before=game.score,prize=5000+1000*Math.min(3,game.jackpots),factor=game.multiplier;
    bank(0);bank(1);bank(2);
    game.lit.fill(0);
    game.lamps=7^(1<<index);
    contact([516,607,701][index],[173,276,165][index],0,410);
    assert.equal(game.score,before+(prize+2500+1500)*factor);
    assert.equal(game.multiplier,Math.min(5,factor+1));
  }
  assert.equal(game.jackpots,5);
  assert.equal(game.multiplier,5);
  assert.equal(game.snapshot().length,18);
});

test("flipper strokes rotate lamps once and the packet boundary cannot change outcomes",()=>{
  const game=new PinballRound(0);
  Object.assign(game,{phase:1,gate:true,x:612,y:398,lamps:1});
  game.run([run(22,left)],200);
  assert.equal(game.frame()[6],4);
  game.run([run(22,left|right)],200);
  assert.equal(game.frame()[6],1);
  const a=new PinballRound(0),b=new PinballRound(0);
  const inputs=[run(179,spring),run(210),run(64,right),run(60,left),run(30,left|right),run(40)];
  assert.ok(a.run(inputs,3000));
  for(const command of inputs)assert.ok(b.run([command],3000));
  assert.deepEqual(a.snapshot(),b.snapshot());
  assert.deepEqual(a.frame(),b.frame());
  const frame=a.frame();
  for(const invalid of [undefined,[],[7],[NaN],["9"],Array(97).fill(8),[run(1441)],[run(1200),run(241)],[run(300)]]){
    assert.equal(a.run(invalid,3000),false);
    assert.deepEqual(a.frame(),frame);
  }
});
