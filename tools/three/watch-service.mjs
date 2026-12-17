// Local shift telemetry. Open as read-only for each sample so an idle watcher
// never pins a WAL checkpoint. Keep identities, notes and order details out.
import {DatabaseSync} from "node:sqlite";
import {parseArgs} from "node:util";
import {resolve} from "node:path";

export function sample(db,shift,now=Date.now()){
  const service=db.prepare("SELECT state,service_mode mode,opened_at FROM service_shifts WHERE id=?").get(shift);
  if(!service)return null;
  const seats=db.prepare(`WITH seated AS (
    SELECT p.size,t.completed_at,sum(p.size) OVER(ORDER BY t.completed_at
      RANGE BETWEEN 899999 PRECEDING AND CURRENT ROW) rolling
    FROM service_tasks t JOIN parties p ON p.id=t.party_id
    WHERE t.service_shift_id=? AND t.activity_id='host-busser-arrival-dialogue' AND t.state='completed')
    SELECT total(size) seated,total(size) FILTER(WHERE completed_at>?) last15,
      coalesce(max(rolling),0) peak15 FROM seated`).get(shift,now-900000);
  const parties=db.prepare(`SELECT total(size) arrived,
    total(size) FILTER(WHERE state='walked-out') walked,
    total(size) FILTER(WHERE departed_at IS NOT NULL AND state<>'walked-out') departed
    FROM parties WHERE service_shift_id=?`).get(shift);
  const reviews=db.prepare(`SELECT count(*) reviews,round(avg(r.rating),2) stars,
    count(*) FILTER(WHERE EXISTS(SELECT 1 FROM order_refusals f WHERE f.party_id=p.id)) refundReviews
    FROM restaurant_reviews r JOIN parties p ON p.id=r.party_id WHERE p.service_shift_id=?`).get(shift);
  const {refusals}=db.prepare(`SELECT count(*) refusals FROM order_refusals r
    JOIN parties p ON p.id=r.party_id WHERE p.service_shift_id=?`).get(shift);
  const trays=db.prepare(`SELECT (completed_at-coalesce(context_json->>'originalOrderedAt',
    context_json->>'calledAt',context_json->>'orderedAt'))/1000 waitSec
    FROM service_tasks WHERE service_shift_id=? AND activity_id='server-delivery-seat-match'
    AND state='completed' AND NOT coalesce(context_json->>'drinkOnly',0)
    AND NOT coalesce(context_json->>'spilled',0) AND NOT coalesce(context_json->>'sentBack',0)
    AND waitSec>=0 ORDER BY waitSec`).all(shift);
  const queue=db.prepare(`SELECT activity_id stage,count(*) pending,
    max((?-created_at)/1000) oldestSec,
    max((?-coalesce(context_json->>'originalOrderedAt',context_json->>'calledAt',
      context_json->>'drinkOrderedAt',context_json->>'orderedAt'))/1000) oldestOrderSec,
    count(*) FILTER(WHERE activity_id='cook-heat-control' AND context_json->>'panAt' IS NOT NULL) fired
    FROM service_tasks WHERE service_shift_id=? AND party_id IS NOT NULL AND state IN ('claimed','open','deferred')
    GROUP BY activity_id ORDER BY oldestSec DESC`).all(now,now,shift);
  return {utc:new Date(now).toISOString(),state:service.state,mode:service.mode,
    ...parties,...seats,foodTrays:trays.length,p90FoodSec:trays[Math.ceil(.9*trays.length)-1]?.waitSec??null,
    ...reviews,refusals,queue};
}

if(process.argv[1] && resolve(process.argv[1])===import.meta.filename){
  const {values}=parseArgs({options:{shift:{type:"string"},db:{type:"string",default:"data/career.sqlite"},follow:{type:"boolean"}}});
  if(!values.shift)throw new Error("Supply --shift with a service shift ID.");
  function tick(){
    const db=new DatabaseSync(values.db,{readOnly:true,timeout:100});
    let row;
    try{
      db.exec("BEGIN");
      row=sample(db,values.shift);
    }catch(error){
      if(!values.follow || ![5,6].includes(error.errcode))throw error;
      console.error("Database busy. Skipped one sample.");
    }finally{db.close();}
    if(row)console.log(JSON.stringify(row));
    if(values.follow && row!==null && (!row || row.state==="open"))setTimeout(tick,30000);
  }
  tick();
}
