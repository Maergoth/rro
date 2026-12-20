import {randomInt,randomUUID} from "node:crypto";
import {transaction} from "./database.js";
import {ApiError,type Database} from "./types.js";
import {games,replay,MAX_TICKS} from "./arcade-replay.js";

// One outstanding ticket and one best per character/game. No timer, event
// log or broadcast. A retry returns the original result until the next start.
export function installArcade(db:Database){
  db.exec(`
    CREATE TABLE IF NOT EXISTS arcade_runs(
      player TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
      game TEXT NOT NULL, ticket TEXT NOT NULL, seed INTEGER NOT NULL,
      started INTEGER NOT NULL, result INTEGER);
    CREATE TABLE IF NOT EXISTS arcade_bests(
      player TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      game TEXT NOT NULL, points INTEGER NOT NULL, achieved INTEGER NOT NULL,
      PRIMARY KEY(player,game));
    CREATE INDEX IF NOT EXISTS arcade_ranks ON arcade_bests(game,points DESC,achieved,player);`);
}

function board(db:Database,me:string,game:string){
  const rows=db.prepare(`SELECT c.name,s.points,s.player=? AS mine
    FROM arcade_bests s JOIN characters c ON c.id=s.player
    WHERE s.game=? AND c.retired_period IS NULL AND length(c.name)>0
      AND NOT EXISTS(SELECT 1 FROM account_bans WHERE account_id=c.account_id)
    ORDER BY s.points DESC,s.achieved,s.player LIMIT 7`).all(me,game);
  const best=db.prepare("SELECT points FROM arcade_bests WHERE player=? AND game=?").get(me,game)?.points??0;
  return {rows,best};
}

// Called after phone ownership and the active character have been checked.
export function arcade(db:Database,me:string,input:Record<string,unknown>,now:number){
  const game=input.game;
  if(typeof game!=="string" || !games.includes(game))throw new ApiError(400,"Choose an arcade game.");
  if(input.action==="arcade-board")return board(db,me,game);
  const run=db.prepare("SELECT * FROM arcade_runs WHERE player=?").get(me);
  if(input.action==="arcade-start"){
    if(run && now-Number(run.started)<1000)throw new ApiError(429,"Wait a second before starting again.");
    const ticket=randomUUID(),seed=randomInt(1,2147483647);
    db.prepare("INSERT OR REPLACE INTO arcade_runs VALUES(?,?,?,?,?,NULL)").run(me,game,ticket,seed,now);
    return {ticket,seed};
  }
  if(input.action!=="arcade-finish" || !run?.ticket || run.game!==game || run.ticket!==input.ticket)
    throw new ApiError(409,"This run was replaced. Start a new one.");
  const elapsed=now-Number(run.started);
  if(elapsed>1800000)throw new ApiError(409,"This run expired. Start a new one.");
  if(run.result!==null)return {...board(db,me,game),result:run.result};
  const {ticks,tape}=input;
  if(typeof ticks!=="number" || !Number.isSafeInteger(ticks) || ticks<1 || ticks>MAX_TICKS ||
    !Array.isArray(tape) || tape.length>ticks*2 || tape.length%2)
    throw new ApiError(400,"Invalid arcade timing.");
  // Do not let a malformed simulation replay in a loop on one ticket.
  let points:number;
  try{
    points=replay(game,Number(run.seed),ticks,tape,Math.floor((elapsed+250)/50));
  }catch(error){
    if(error instanceof ApiError)db.prepare("UPDATE arcade_runs SET ticket='' WHERE player=?").run(me);
    throw error;
  }
  return transaction(db,()=>{
    db.prepare("UPDATE arcade_runs SET result=? WHERE player=?").run(points,me);
    if(points>0)db.prepare(`INSERT INTO arcade_bests VALUES(?,?,?,?)
      ON CONFLICT(player,game) DO UPDATE SET points=excluded.points,achieved=excluded.achieved
      WHERE excluded.points>arcade_bests.points`).run(me,game,points,now);
    return {...board(db,me,game),result:points};
  });
}
