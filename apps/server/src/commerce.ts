import {transaction} from "./database.js";
import {ApiError,type Database} from "./types.js";

// Natural keys (one home per owner, one buyer per offer) cover most purchases.
// Repeatable writes need an identity independent of the connection. The guard
// and debit commit together. Never return a cached snapshot to a former manager.
export function oncePerOrder<T>(db:Database,account:string,body:Record<string,unknown>,write:()=>T):T {
  const id=body.operationId;
  if(id===undefined)return write(); // previous clients
  if(typeof id!=="string"||!/^[a-f0-9]{32}$/.test(id))throw new ApiError(400,"Invalid order reference.");
  return transaction(db,()=>{
    if(!db.prepare("INSERT OR IGNORE INTO commerce_orders(account_id,request) VALUES(?,?)").run(account,id).changes)
      throw new ApiError(409,"This order already went through. Check your balance before ordering again.");
    return write();
  });
}

export function checkWagers(db:Database,worker:string) {
  if(db.prepare("SELECT 1 FROM sqlite_master WHERE type='table' AND name='parlor_stakes'").get() &&
     db.prepare("SELECT 1 FROM parlor_stakes JOIN characters USING(account_id) WHERE characters.id=?").get(worker))
    throw new ApiError(409,"Finish your wager before resetting or deleting a character.");
}
