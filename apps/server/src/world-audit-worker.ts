import {DatabaseSync} from "node:sqlite";
import {workerData,parentPort} from "node:worker_threads";
import {inspectWorld} from "./world-audit.js";
import {verifyCurrentWorld} from "./world-revisions.js";

const start=performance.now();
const db=new DatabaseSync(workerData.path,{readOnly:true});
try{
  db.exec("PRAGMA busy_timeout=1500; PRAGMA query_only=ON; BEGIN");
  verifyCurrentWorld(db);
  const issues=inspectWorld(db,workerData.skills,workerData.maxRank);
  parentPort!.postMessage({issues,durationMs:Math.round(performance.now()-start)});
}finally{db.close();}
