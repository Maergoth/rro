import {preflightWorld,type Migration} from "./migrations.js";
import {journalMigration} from "./world-journal.js";
import type {Database} from "./types.js";

// Shared by the writer and read-only audit worker. Keep this dependency tree
// independent of the world generator, the atlas and game services.
export function installAccountExport(db:Database){
  db.exec(`
    CREATE TABLE IF NOT EXISTS moderation_events (
      account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
      action TEXT NOT NULL CHECK(action IN ('kick','ban','unban')),
      occurred_at INTEGER NOT NULL, public_reason TEXT
    );
    CREATE INDEX IF NOT EXISTS moderation_by_account ON moderation_events(account_id);
    INSERT INTO moderation_events(account_id,action,occurred_at,public_reason)
      SELECT account_id,'ban',banned_at,reason FROM account_bans b
      WHERE NOT EXISTS(SELECT 1 FROM moderation_events e WHERE e.account_id=b.account_id);
    CREATE TABLE IF NOT EXISTS account_exports (
      account_id TEXT PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
      started_at INTEGER NOT NULL, session_id TEXT, cursor TEXT, section INTEGER, after_row INTEGER
    );
    CREATE INDEX IF NOT EXISTS export_by_customer ON ledger_entries(character_id) WHERE character_id IS NOT NULL;
    CREATE INDEX IF NOT EXISTS export_by_bidder ON world_shop_purchases(character_id);
  `);
}

export const revisions:readonly Migration[]=[journalMigration,{
  revision:2,id:"self-service-account-history",install:installAccountExport,
  verify(db){
    db.prepare("SELECT account_id,action,occurred_at,public_reason FROM moderation_events LIMIT 0").all();
    db.prepare("SELECT account_id,session_id,started_at,cursor,section,after_row FROM account_exports LIMIT 0").all();
  }
}];
export function verifyCurrentWorld(db:Database){
  preflightWorld(db,revisions);
  if(db.prepare("PRAGMA user_version").get()?.user_version!==revisions.length)
    throw new Error("An older save needs an isolated upgrade before verification.");
}
