import type {Database} from "./types.js";

/** Additive revisions inside the rro.v1 save family. Never reuse a revision,
 * even after removing a feature. Restore the old file for a binary rollback. */
export type Migration={
  revision:number;
  id:string;
  install:(db:Database)=>void;
  verify:(db:Database)=>void;
};

const exists=(db:Database,name:string)=>!!db.prepare("SELECT 1 FROM sqlite_schema WHERE type='table' AND name=?").get(name);
function history(db:Database,steps:readonly Migration[]){
  const version=Number(db.prepare("PRAGMA user_version").get()!.user_version);
  if(version<0||version>steps.length)throw new Error("Unsupported world revision "+version+". Update the server or restore its matching backup.");
  const rows=exists(db,"world_migrations")?db.prepare("SELECT revision,id FROM world_migrations ORDER BY revision").all():[];
  if(rows.length!==version || steps.some((s,i)=>s.revision!==i+1) ||
     rows.some((r,i)=>r.revision!==i+1 || r.id!==steps[i]!.id))
    throw new Error("World migration history is incomplete or out of order. Restore a verified backup.");
  return version;
}

// Check compatibility *before* the v1 bootstrap can alter a newer world.
export function preflightWorld(db:Database,steps:readonly Migration[]){
  if(exists(db,"application_meta")){
    const family=db.prepare("SELECT value FROM application_meta WHERE key='schema_version'").get()?.value;
    if(family!==undefined && family!=="1")throw new Error("Unsupported world schema "+family+". Expected rro.v1.");
  }
  const version=history(db,steps);
  for(let i=0;i<version;i++)steps[i]!.verify(db);
}

export function migrateWorld(db:Database,steps:readonly Migration[]){
  db.exec("BEGIN IMMEDIATE");
  try{
    const from=history(db,steps);
    db.exec(`CREATE TABLE IF NOT EXISTS world_migrations(
      revision INTEGER PRIMARY KEY,id TEXT NOT NULL UNIQUE,applied_at INTEGER NOT NULL)`);
    const record=db.prepare("INSERT INTO world_migrations VALUES (?,?,?)");
    for(const step of steps.slice(from)){
      step.install(db);
      step.verify(db);
      record.run(step.revision,step.id,Date.now());
      db.exec("PRAGMA user_version="+step.revision);
    }
    if(from!==steps.length && db.prepare("PRAGMA foreign_key_check").get())
      throw new Error("Orphaned records found during world upgrade. The revision was rolled back.");
    db.exec("COMMIT");
  }catch(error){
    if(db.isTransaction)db.exec("ROLLBACK");
    throw error;
  }
}
