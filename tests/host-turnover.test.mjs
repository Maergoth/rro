import assert from "node:assert/strict";
import test from "node:test";
import {judgeStep,phaseCount,visualChallenge} from "../dist/server/visual-tasks.js";

const ticket={id:"reset",activity_id:"host-busser-reset-sequence",owner_role_id:"host-busser",phase_index:0};
const turnover={table:"T5",guests:4,covers:0,spotless:false};
const packed=(x,y)=>y*1024+x;
const sweep=y=>Array.from({length:13},(_,i)=>packed(95+i*43,y));
const reject=(board,inputs)=>assert.throws(()=>judgeStep(board,inputs,1,100),{status:400});

test("turnover reflects the party, accepts offset brush strokes and waits for every place without a time limit",()=>{
  for(let guests=1;guests<=6;guests++){
    const context={turnover:{...turnover,guests},orderCents:1800};
    const board=visualChallenge(ticket,context);
    assert.equal(phaseCount(ticket,context),1);
    assert.equal(board.timeLimitMs,0);
    assert.equal(board.sequence.length,guests*5);
    assert.deepEqual(visualChallenge(ticket,{...context,visualSafety:50}),board);
    reject(board,[]);
    reject(board,[packed(358,228)]);
    reject(board,[-1]);
    reject(board,[packed(999,230)]);
    reject(board,[packed(1,460)]);
    reject(board,[...board.sequence,0]);
    if(guests>1)reject(board,board.sequence.filter(p=>Math.floor(p/1024)<200));
    const path=board.sequence.map(p=>p+8).reverse();
    assert.equal(judgeStep(board,path,180000,0).success,true);
  }
  const board=visualChallenge(ticket,{turnover:{...turnover,guests:6}});
  assert.equal(judgeStep(board,[...sweep(135),...sweep(321)],2000,0).success,true);
});

test("a late stack has to land in the tub first, while friends need only the runner",()=>{
  const board=visualChallenge(ticket,{turnover:{...turnover,covers:2}});
  const marks=board.sequence.slice(1);
  reject(board,marks);
  reject(board,[packed(741,180),...marks]);
  reject(board,[packed(832,180)]);
  assert.ok(judgeStep(board,[packed(790,171),...marks],2000,0).success);
  const clean=visualChallenge(ticket,{turnover:{...turnover,covers:2,spotless:true}});
  assert.equal(clean.turnover.covers,0);
  assert.equal(clean.timeLimitMs,0);
  assert.ok(clean.sequence.every(p=>Math.floor(p/1024)===228));
  reject(clean,clean.sequence.slice(0,-1));
  assert.ok(judgeStep(clean,clean.sequence,60000,0).success);
});

test("older boards, rehearsals and extra requests keep the original reset sequence",()=>{
  for(const [step,context] of [[ticket,{}],[{...ticket,phase_index:1},{turnover}],
    [ticket,{turnover,practice:true}],[ticket,{turnover,guestChallenge:true}]]){
    const board=visualChallenge(step,context);
    assert.equal(phaseCount(step,context),3);
    assert.equal(board.turnover,undefined);
    assert.ok([4,5].includes(board.sequence.length));
    assert.ok(judgeStep(board,board.sequence,1000,0).success);
  }
});
