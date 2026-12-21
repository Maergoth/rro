import {Worker} from "node:worker_threads";
import type {Database} from "./types.js";
import {skillRankLimit} from "./web-talents.js";

// Always run on a read-only connection in a short-lived worker. Each query
// checks a consistent SQLite view and returns only an issue category.
export function inspectWorld(db:Database,skills:string[],maxRank:number){
  const issues:string[]=[];
  const check=(name:string,sql:string,...args:(string|number)[])=>{
    if(db.prepare(sql).get(...args))issues.push(name);
  };
  if(db.prepare("PRAGMA quick_check(1)").get()?.quick_check!=="ok")issues.push("storage");
  check("references","PRAGMA foreign_key_check");
  check("wallet",`SELECT 1 FROM characters c LEFT JOIN account_wallets w ON w.account_id=c.account_id
    WHERE c.cash_cents IS NOT w.cash_cents OR w.cash_cents<0 LIMIT 1`);
  check("journal",`SELECT 1 FROM ledger_entries l WHERE NOT EXISTS(
    SELECT 1 FROM world_facts f WHERE f.kind='ledger' AND f.ref=l.id AND f.delta=l.amount_cents
    AND f.venue=l.restaurant_id AND f.reason=l.category AND f.source=l.reference_type
    AND f.source_id=l.reference_id AND f.at=l.created_at) LIMIT 1`);
  check("balance",`WITH balances(kind,ref,amount) AS (
    SELECT 'wallet',account_id,cash_cents FROM account_wallets UNION ALL SELECT 'treasury',id,treasury_cents FROM restaurants)
    SELECT 1 FROM balances b WHERE b.amount IS NOT (
      SELECT balance FROM world_facts WHERE kind=b.kind AND ref=b.ref ORDER BY seq DESC LIMIT 1) LIMIT 1`);
  check("inventory",`SELECT 1 FROM character_inventory WHERE quantity NOT BETWEEN 1 AND 999 OR typeof(quantity)<>'integer'
    UNION ALL SELECT 1 FROM bar_stock WHERE MIN(loaded,reserve,incoming)<0 LIMIT 1`);
  check("layout",`SELECT 1 FROM object_instances o JOIN restaurants r ON r.id=o.restaurant_id
    WHERE o.grid_x<0 OR o.grid_y<0 OR o.grid_x>=r.build_width OR o.grid_y>=r.build_height
      OR o.rotation NOT IN (0,90,180,270) LIMIT 1`);
  check("progression",`WITH caps AS MATERIALIZED (SELECT key,value FROM json_each(?)), learned AS (
    SELECT character_id,skill_id id,ranks FROM skill_unlocks
    UNION ALL SELECT character_id,perk,ranks FROM action_perks
  ), totals AS (
    SELECT character_id,learned.id,SUM(ranks) ranks,caps.value cap
    FROM learned JOIN caps ON learned.id=caps.key
    GROUP BY character_id,learned.id
  ), levels AS (
    SELECT character_id,SUM(ranks) expected,MIN(ranks) lo,MAX(ranks-cap) overcap FROM totals GROUP BY character_id
  )
  SELECT 1 FROM characters c LEFT JOIN levels l ON l.character_id=c.id
   WHERE c.level<>MAX(1,COALESCE(l.expected,0)) OR l.lo<1 OR l.overcap>0 LIMIT 1`,
    JSON.stringify(Object.fromEntries(skills.map(id=>[id,Math.min(maxRank,skillRankLimit(id))]))));
  return issues;
}

export type AuditResult={issues:string[];durationMs:number};
export function auditFile(path:string,skills:string[],maxRank:number,timeoutMs=15000){
  return new Promise<AuditResult>((resolve,reject)=>{
    const worker=new Worker(new URL("./world-audit-worker.js",import.meta.url),{
      workerData:{path,skills,maxRank},resourceLimits:{maxOldGenerationSizeMb:48}
    });
    const timeout=setTimeout(()=>{
      reject(new Error("Save inspection exceeded its time budget"));
      void worker.terminate();
    },timeoutMs);
    worker.once("message",result=>{clearTimeout(timeout);resolve(result);});
    worker.once("error",error=>{clearTimeout(timeout);reject(error);});
    worker.once("exit",()=>{clearTimeout(timeout);reject(new Error("Save inspection stopped without a result"));});
  });
}

export function scheduleAudit(path:string,skills:string[],maxRank:number){
  let timeout:NodeJS.Timeout|undefined,stopped=false;
  const run=async()=>{
    try{
      const {issues,durationMs}=await auditFile(path,skills,maxRank);
      const record=JSON.stringify({event:"server.world-audit",issues,durationMs});
      if(issues.length)console.error(record);
      else console.log(record);
    }catch{
      console.error("World verification failed. Check the database and its backup before making repairs.");
    }finally{
      if(!stopped)timeout=setTimeout(run,15*60*1000).unref();
    }
  };
  if(path!==":memory:")timeout=setTimeout(run,15000).unref();
  return ()=>{stopped=true;clearTimeout(timeout);};
}
