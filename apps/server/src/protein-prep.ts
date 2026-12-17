import { transaction } from "./database.js";
import { takeWhole } from "./protein-stock.js";
import {cuts as catalog} from "./protein-cuts.js";
import { prepRewards,waste } from "./pantry.js";
import {handlePortion} from "./hygiene.js";
import { afterSlicing } from "./freshness.js";
import { ApiError, type Database } from "./types.js";
import {stockPrepared} from "./drawers.js";

// Board width is 1000. Each guide is one 200-unit portion from the
// previous one. Three crossings preserve a slanted or curved swipe.
export function portionCuts(input:unknown){
  if(!Array.isArray(input) || input.length!==4)throw new ApiError(400,"Make four cuts across the whole piece.");
  let miss=0;
  const positions=input.map((stroke,i)=>{
    const ideal=200*(i+1);
    if(!Array.isArray(stroke) || stroke.length!==3 ||
      stroke.some(x=>!Number.isInteger(x) || Math.abs(x-ideal)>90))
      throw new ApiError(400,"Slice all the way across each highlighted guide.");
    const [a,b,c]=stroke as [number,number,number];
    miss+=Math.abs(a-ideal)+2*Math.abs(b-ideal)+Math.abs(c-ideal);
    return (a+2*b+c)/4-ideal;
  });

  const accuracy=Math.round(100*(1-miss/(16*90)));
  // Check the real widths before snapping to drawer bins. A bad cut
  // cannot force its neighbors to make up the missing weight.
  const widths=[...positions,0].map((edge,i)=>edge-(positions[i-1]??0));
  const discarded=widths.filter(width=>Math.abs(width)>=36).length; // 18% of 200
  if(discarded){
    const thicknesses=widths.map(width=>Math.abs(width)>=36?null:
      Math.sign(width)*Math.min(2,Math.round(Math.abs(width)/12))*6||0);
    return {thicknesses,discarded,accuracy};
  }
  // Snap the boundaries together, never round the five widths independently.
  // A bin step is 6% of 200. Minimize squared error at the four boundaries
  // while requiring each width to be in [-12,+12]% and the last edge fixed.
  type Fit={loss:number,widths:number[]};
  let fits=new Map<number,Fit>([[0,{loss:0,widths:[]}]]);
  for(const desired of [...positions,0]){
    const next=new Map<number,Fit>();
    for(const [edge,fit] of fits){
      for(const step of [0,-1,1,-2,2]){
        const end=edge+step;
        const loss=fit.loss+(end*12-desired)**2;
        if(loss < (next.get(end)?.loss??Infinity))
          next.set(end,{loss,widths:[...fit.widths,step*6]});
      }
    }
    fits=next;
  }
  return {thicknesses:fits.get(0)!.widths,discarded,accuracy};
}

export function portionWhole(db:Database,house:string,shift:string,worker:string,payload:Record<string,unknown>,at:number,edition=0){
  const {runId,inputs}=payload;
  const protein=catalog.find(c=>c.protein===payload.protein)?.protein;
  if(typeof runId!=="string" || !runId.trim() || runId.length>100 || !protein)
    throw new ApiError(400,"Choose one whole cut.");
  const cuts=portionCuts(inputs);
  return transaction(db,()=>{
    const receipt=db.prepare("SELECT * FROM protein_prep_runs WHERE id=?").get(runId);
    if(receipt){
      if(receipt.character_id!==worker || receipt.shift_id!==shift || receipt.protein!==protein)
        throw new ApiError(409,"That batch was already prepared.");
      return JSON.parse(String(receipt.result_json)) as Record<string,unknown>;
    }
    const lot=takeWhole(db,house,protein);
    if(cuts.discarded)waste(db,house,protein,cuts.discarded,Math.round(lot.wholeCents*cuts.discarded/5),shift);
    handlePortion(db,shift,worker,protein,at);
    const expiresAt=afterSlicing(protein,lot.expiresAt,at);
    const add=db.prepare(`INSERT INTO protein_lots(restaurant_id,order_id,protein,thickness,portions,unit_cents,expires_at,hand_cut)
      VALUES(?,?,?,?,?,?,?,1)`);
    let overflow=0;
    for(const thickness of new Set(cuts.thicknesses)){
      if(thickness===null)continue;
      const count=cuts.thicknesses.filter(t=>t===thickness).length;
      const row=add.run(house,lot.orderId||null,protein,thickness,count,lot.unitCents,expiresAt);
      overflow+=count-stockPrepared(db,house,"protein",Number(row.lastInsertRowid),count);
    }
    const result={runId,protein,...cuts,overflow,expiresAt,...prepRewards(db,shift,worker,cuts.accuracy,edition)};
    db.prepare(`INSERT INTO protein_prep_runs(id,restaurant_id,shift_id,character_id,protein,result_json,created_at)
      VALUES(?,?,?,?,?,?,?)`).run(runId,house,shift,worker,protein,JSON.stringify(result),at);
    return result;
  });
}
