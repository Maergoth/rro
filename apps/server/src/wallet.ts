import {ApiError,type Database} from "./types.js";

// Both client field names refer to the same account cash.
export function wallet(db:Database,id:string){
  const row=db.prepare(`SELECT w.cash_cents
    FROM characters c JOIN account_wallets w ON w.account_id=c.account_id WHERE c.id=?`).get(id);
  if(!row)throw new ApiError(404,"Account wallet not found.");
  const cashCents=Number(row.cash_cents);
  return {sharedCents:cashCents,cashCents};
}
