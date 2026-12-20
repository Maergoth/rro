import {transaction} from "./database.js";
import {ApiError,type Database} from "./types.js";

const installed=new WeakSet<Database>();
// Cabinets live only on this world process. Recover interrupted games in the
// same transaction that clears the holds. A repeated launch cannot pay twice.
export function recoverStakes(db:Database){
  if(installed.has(db))return;
  transaction(db,()=>{
    db.exec(`CREATE TABLE IF NOT EXISTS parlor_stakes(
      account_id TEXT PRIMARY KEY REFERENCES account_wallets(account_id) ON DELETE CASCADE,
      game_id TEXT NOT NULL,seat INTEGER NOT NULL CHECK(seat IN (0,1)),
      cents INTEGER NOT NULL CHECK(cents IN (500,2500,10000)), UNIQUE(game_id,seat));
      CREATE TABLE IF NOT EXISTS parlor_results(
      account_id TEXT PRIMARY KEY REFERENCES account_wallets(account_id) ON DELETE CASCADE,
      net_cents INTEGER NOT NULL);
      CREATE INDEX IF NOT EXISTS parlor_paid_work ON shift_work(character_id) WHERE wage_cents>0;
      UPDATE account_wallets SET cash_cents=cash_cents+
        (SELECT cents FROM parlor_stakes WHERE account_id=account_wallets.account_id)
        WHERE account_id IN (SELECT account_id FROM parlor_stakes);
      DELETE FROM parlor_stakes;`);
  });
  installed.add(db);
}

export function holdStakes(db:Database,gameId:string,host:string,guest:string,cents:number,starterCash=500000){
  if(![500,2500,10000].includes(cents))throw new ApiError(400,"Choose a wager.");
  transaction(db,()=>{
    for(const [seat,player] of [host,guest].entries()){
      const wallet=db.prepare("SELECT account_id,cash_cents FROM characters WHERE id=? AND retired_period IS NULL").get(player);
      if(!wallet || db.prepare("SELECT 1 FROM parlor_stakes WHERE account_id=?").get(wallet.account_id!))
        throw new ApiError(409,"Use separate accounts with no active wagers.");
      // A throwaway account cannot forfeit its initial grant to a friend.
      // Profit and paid shifts unlock stakes even after the player buys a home.
      if(Number(wallet.cash_cents)>=cents && Number(wallet.cash_cents)-starterCash<cents){
        const earned=db.prepare(`SELECT COALESCE(SUM(w.wage_cents),0)+
          COALESCE((SELECT net_cents FROM parlor_results WHERE account_id=?),0) AS cents
          FROM characters c JOIN shift_work w ON w.character_id=c.id
          WHERE c.account_id=? AND w.wage_cents>0`).get(wallet.account_id!,wallet.account_id!);
        if(Number(earned?.cents)<cents)throw new ApiError(409,"Wager earned cash only. Try free play.");
      }
      const debit=db.prepare("UPDATE account_wallets SET cash_cents=cash_cents-? WHERE account_id=? AND cash_cents>=?")
        .run(cents,wallet.account_id!,cents);
      if(!debit.changes)throw new ApiError(409,"Both players need enough cash to wager.");
      db.prepare("INSERT INTO parlor_stakes(account_id,game_id,seat,cents) VALUES(?,?,?,?)")
        .run(wallet.account_id!,gameId,seat,cents);
    }
  });
}

export function settleStakes(db:Database,gameId:string,winner?:number){
  transaction(db,()=>{
    const holds=db.prepare("DELETE FROM parlor_stakes WHERE game_id=? RETURNING account_id,cents,seat").all(gameId);
    const credit=db.prepare("UPDATE account_wallets SET cash_cents=cash_cents+? WHERE account_id=?");
    const won=holds.length===2?holds.find(h=>h.seat===winner):undefined;
    if(won){
      const result=db.prepare(`INSERT INTO parlor_results(account_id,net_cents) VALUES(?,?)
        ON CONFLICT(account_id) DO UPDATE SET net_cents=net_cents+excluded.net_cents`);
      for(const hold of holds)result.run(hold.account_id!,hold===won?Number(hold.cents):-Number(hold.cents));
      credit.run(holds.reduce((total,h)=>total+Number(h.cents),0),won.account_id!);
    }
    else for(const hold of holds)credit.run(hold.cents!,hold.account_id!);
  });
}
