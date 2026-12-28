import {DatabaseSync} from "node:sqlite";
import {resolve} from "node:path";
import {statSync} from "node:fs";
import {verifyCurrentWorld} from "../dist/server/world-revisions.js";
import {auditFile} from "../dist/server/world-audit.js";
import {historyFor} from "../dist/server/world-journal.js";

async function inspect(args){
  const [file,kind,ref,offset="0"]=args;
  if(![1,3,4].includes(args.length)||!file||
    (kind!==undefined&&(!["ledger","shift","wallet","treasury"].includes(kind)||!ref||ref.length>256))||
    !/^\d+$/.test(offset)||!Number.isSafeInteger(Number(offset)))
    throw Error("Usage: npm run audit:world -- FILE [ledger|shift|wallet|treasury ID [AFTER_SEQUENCE]]");
  const path=resolve(file);
  if(!statSync(path).isFile())throw Error("Expected an existing SQLite world file.");
  if(!kind){
    const {loadContent}=await import("../dist/server/content.js");
    const {catalogSkills,MAX_SKILL_RANK}=await import("../dist/server/mastery.js");
    const report=await auditFile(path,catalogSkills(loadContent()),MAX_SKILL_RANK);
    console.log(JSON.stringify(report));
    if(report.issues.length)process.exitCode=1;
    return;
  }
  const db=new DatabaseSync(path,{readOnly:true});
  try{
    db.exec("PRAGMA query_only=ON; BEGIN");
    verifyCurrentWorld(db);
    const records=historyFor(db,kind,ref,Number(offset));
    console.log(JSON.stringify({records,after:records.length===200?records.at(-1).seq:null}));
  }finally{db.close();}
}

inspect(process.argv.slice(2)).catch(error=>{
  console.error(error.message);
  process.exitCode=2;
});
