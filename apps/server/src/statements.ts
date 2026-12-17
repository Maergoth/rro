import type {Database} from "./types.js";

// This module must stay independent of migrations and the content registry.
// Bind fresh parameters on every use. Only the compiled query is cached.
export function prepareOnce(sql:string){
  const statements=new WeakMap<Database,ReturnType<Database["prepare"]>>();
  return (db:Database)=>{
    let statement=statements.get(db);
    if(!statement)statements.set(db,statement=db.prepare(sql));
    return statement;
  };
}
