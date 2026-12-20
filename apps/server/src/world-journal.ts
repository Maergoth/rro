import type {Database} from "./types.js";
import type {Migration} from "./migrations.js";

// Record facts in the writer's transaction. No copies of chat, payloads,
// names or tickets. A deleted restaurant must not erase earlier settlements.
const ledgerColumns="kind,at,venue,actor,ref,delta,reason,source,source_id";
const balanceTriggers=[
  ["account_wallets","wallet","account_id","cash_cents"],
  ["restaurants","treasury","id","treasury_cents"]
] as const;
const required=["fact_no_delete","fact_no_update","fact_no_replace","fact_ledger","fact_shift_open","fact_shift_state",
  "fact_wallet_open","fact_wallet_change","fact_treasury_open","fact_treasury_change"];
export const journalMigration:Migration={
  revision:1,id:"service-and-cash-journal",
  install(db){
    db.exec(`CREATE TABLE world_facts(
      seq INTEGER PRIMARY KEY,at INTEGER NOT NULL,kind TEXT NOT NULL,venue TEXT,actor TEXT,
      ref TEXT NOT NULL,delta INTEGER,balance INTEGER,reason TEXT,source TEXT,source_id TEXT
    ) STRICT;
    CREATE INDEX facts_ref ON world_facts(kind,ref,seq);
    CREATE INDEX facts_venue ON world_facts(venue,seq) WHERE venue IS NOT NULL;
    CREATE INDEX facts_actor ON world_facts(actor,seq) WHERE actor IS NOT NULL;
    CREATE INDEX facts_source ON world_facts(source,source_id) WHERE source_id IS NOT NULL;
    CREATE TRIGGER fact_no_replace BEFORE INSERT ON world_facts
      WHEN NEW.seq>0 AND EXISTS(SELECT 1 FROM world_facts WHERE seq=NEW.seq) BEGIN
      SELECT RAISE(ABORT,'World facts are append only');
    END;
    CREATE TRIGGER fact_no_update BEFORE UPDATE ON world_facts BEGIN
      SELECT RAISE(ABORT,'World facts are append only');
    END;
    CREATE TRIGGER fact_no_delete BEFORE DELETE ON world_facts BEGIN
      SELECT RAISE(ABORT,'World facts are append only');
    END;
    INSERT INTO world_facts(${ledgerColumns})
      SELECT 'ledger',created_at,restaurant_id,character_id,id,amount_cents,category,reference_type,reference_id
        FROM ledger_entries ORDER BY created_at,id;
    CREATE TRIGGER fact_ledger AFTER INSERT ON ledger_entries BEGIN
      INSERT INTO world_facts(${ledgerColumns}) VALUES
       ('ledger',NEW.created_at,NEW.restaurant_id,NEW.character_id,NEW.id,NEW.amount_cents,NEW.category,NEW.reference_type,NEW.reference_id);
    END;
    INSERT INTO world_facts(kind,at,venue,actor,ref,reason)
      SELECT 'shift',COALESCE(closed_at,opened_at),restaurant_id,opened_by_character_id,id,'baseline/'||state||'/'||service_mode||CASE WHEN door_locked THEN '/locked' ELSE '' END
      FROM service_shifts ORDER BY opened_at,id;
    CREATE TRIGGER fact_shift_open AFTER INSERT ON service_shifts BEGIN
      INSERT INTO world_facts(kind,at,venue,actor,ref,reason)
      VALUES ('shift',NEW.opened_at,NEW.restaurant_id,NEW.opened_by_character_id,NEW.id,NEW.state||'/'||NEW.service_mode||CASE WHEN NEW.door_locked THEN '/locked' ELSE '' END);
    END;
    CREATE TRIGGER fact_shift_state AFTER UPDATE OF state,service_mode,door_locked ON service_shifts
    WHEN NEW.state<>OLD.state OR NEW.service_mode<>OLD.service_mode OR NEW.door_locked<>OLD.door_locked BEGIN
      INSERT INTO world_facts(kind,at,venue,actor,ref,reason)
      VALUES ('shift',COALESCE(NEW.closed_at,CAST(unixepoch('subsec')*1000 AS INTEGER)),
        NEW.restaurant_id,NEW.opened_by_character_id,NEW.id,NEW.state||'/'||NEW.service_mode||CASE WHEN NEW.door_locked THEN '/locked' ELSE '' END);
    END;`);
    for(const [table,kind,key,cash] of balanceTriggers){
      const columns="kind,at,ref,delta,balance,reason";
      const time="CAST(unixepoch('subsec')*1000 AS INTEGER)";
      db.exec(`INSERT INTO world_facts(${columns})
        SELECT '${kind}',${time},${key},0,${cash},'baseline' FROM ${table} ORDER BY ${key};
        CREATE TRIGGER fact_${kind}_open AFTER INSERT ON ${table} BEGIN
          INSERT INTO world_facts(${columns}) VALUES ('${kind}',${time},NEW.${key},0,NEW.${cash},'opening');
        END;
        CREATE TRIGGER fact_${kind}_change AFTER UPDATE OF ${cash} ON ${table}
        WHEN NEW.${cash}<>OLD.${cash} BEGIN
          INSERT INTO world_facts(${columns}) VALUES ('${kind}',${time},NEW.${key},NEW.${cash}-OLD.${cash},NEW.${cash},'change');
        END;`);
    }
  },
  verify(db){
    db.prepare("SELECT seq,at,kind,venue,actor,ref,delta,balance,reason,source,source_id FROM world_facts LIMIT 0").all();
    const installed=new Set(db.prepare("SELECT name FROM sqlite_schema WHERE type='trigger' AND name GLOB 'fact_*'").all().map(r=>r.name));
    for(const name of required)if(!installed.has(name))throw new Error("Missing journal trigger "+name);
  }
};

// Staff recovery tools page by sequence, even if several commands share a millisecond.
export function historyFor(db:Database,kind:"wallet"|"treasury"|"shift"|"ledger",ref:string,after=0){
  return db.prepare("SELECT * FROM world_facts WHERE kind=? AND ref=? AND seq>? ORDER BY seq LIMIT 200")
    .all(kind,ref,after);
}
