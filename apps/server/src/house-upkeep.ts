import type {Database} from "./types.js";
import type {ContentRegistry} from "./content.js";
import {monthBounds} from "./proration.js";
import {newId} from "./database.js";
import {property} from "./plots.js";
import {EGG_TIMER_ID} from "./work-gear.js";
import {restaurantMenu} from "./menu.js";
import {recordMenuUpkeep} from "./menu-upkeep.js";

// Changes to ownership start or end an interval. Moving a chair, putting a
// vehicle in storage or lending out a tool never starts another charge.
export function installHouseStock(db:Database){
  db.exec(`
    CREATE TABLE IF NOT EXISTS house_stock(
      id TEXT PRIMARY KEY, restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
      item_id TEXT NOT NULL, acquired_at INTEGER NOT NULL,
      shift_id TEXT REFERENCES service_shifts(id), borrower TEXT REFERENCES characters(id),
      UNIQUE(shift_id,borrower), CHECK((shift_id IS NULL)=(borrower IS NULL))
    );
    CREATE INDEX IF NOT EXISTS by_closet ON house_stock(restaurant_id,item_id);
    CREATE INDEX IF NOT EXISTS current_house_loans ON house_stock(borrower,shift_id) WHERE borrower IS NOT NULL;
    CREATE TABLE IF NOT EXISTS npc_closet(restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE);
    CREATE TRIGGER IF NOT EXISTS release_borrowed AFTER UPDATE OF left_at,role_id,kind ON shift_presences
      WHEN NEW.left_at IS NOT NULL OR OLD.kind IS NOT NEW.kind OR OLD.role_id IS NOT NEW.role_id
      BEGIN UPDATE house_stock SET borrower=NULL,shift_id=NULL WHERE borrower=OLD.character_id AND shift_id=OLD.service_shift_id; END;
    CREATE TRIGGER IF NOT EXISTS exit_borrowed AFTER DELETE ON shift_presences
      BEGIN UPDATE house_stock SET borrower=NULL,shift_id=NULL WHERE borrower=OLD.character_id AND shift_id=OLD.service_shift_id; END;
    CREATE TRIGGER IF NOT EXISTS return_at_close AFTER UPDATE OF state ON service_shifts WHEN NEW.state='closed'
      BEGIN UPDATE house_stock SET borrower=NULL,shift_id=NULL WHERE shift_id=NEW.id; END;
    CREATE TABLE IF NOT EXISTS house_assets(restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
      source TEXT NOT NULL, unit TEXT NOT NULL, sku TEXT NOT NULL, acquired_at INTEGER NOT NULL, released_at INTEGER);
    CREATE INDEX IF NOT EXISTS house_period ON house_assets(restaurant_id,released_at);
    CREATE UNIQUE INDEX IF NOT EXISTS current_assets ON house_assets(source,unit) WHERE released_at IS NULL;
  `);
  // Old timers may be checked out when this version opens a saved shift.
  db.prepare("UPDATE house_stock SET borrower=NULL,shift_id=NULL WHERE item_id=? AND borrower IS NOT NULL").run(EGG_TIMER_ID);
  // Launch billing at migration for existing boards. Older calendar months
  // may still be unsettled when a saved restaurant next opens.
  const now=Date.now();
  if(db.prepare("INSERT OR IGNORE INTO application_meta VALUES ('menu_upkeep_v1',?)").run(String(now)).changes){
    for(const r of db.prepare("SELECT id FROM restaurants WHERE is_npc=0 AND status='active'").all()){
      const id=String(r.id);
      recordMenuUpkeep(db,id,restaurantMenu(db,id),now);
    }
  }
  const first=db.prepare("INSERT OR IGNORE INTO application_meta VALUES ('house_assets_v1',?)").run(String(Date.now())).changes;
  for(const [table,unit,sku] of [
    ["house_stock","@id","@item_id"],["object_instances","@id","@definition_id"],
    ["restaurant_supplies","@restaurant_id||':'||@sku","@sku"],["lot_props","@id","@sku"],
    ["object_fittings","@object_id||':'||@slot","@sku"],
    ["parking_mounts","@restaurant_id||':'||@bay_index||':'||@slot","@sku"]
  ] as const) {
    const house=table==="object_fittings"?"(SELECT restaurant_id FROM object_instances WHERE id=@object_id)":"@restaurant_id";
    const row=(sql:string,alias:string)=>sql.replaceAll("@",alias+".");
    const end=`UPDATE house_assets SET released_at=ownership_time_ms() WHERE source='${table}'
      AND unit=${row(unit,"OLD")} AND released_at IS NULL;`;
    const begin=`INSERT INTO house_assets VALUES(${row(house,"NEW")},'${table}',${row(unit,"NEW")},${row(sku,"NEW")},ownership_time_ms(),NULL);`;
    // A replace can skip delete triggers in SQLite. End the previous unit
    // explicitly before recording the replacement.
    db.exec(`
      CREATE TRIGGER IF NOT EXISTS bought_${table} AFTER INSERT ON ${table} BEGIN
        ${end.replaceAll("OLD.","NEW.")} ${begin} END;
      CREATE TRIGGER IF NOT EXISTS sold_${table} AFTER DELETE ON ${table} BEGIN ${end} END;
      CREATE TRIGGER IF NOT EXISTS replaced_${table} AFTER UPDATE ON ${table}
        WHEN ${row(sku,"NEW")} != ${row(sku,"OLD")} BEGIN ${end} ${begin} END;
    `);
    if(first)db.exec(`INSERT INTO house_assets SELECT ${row(house,"s")},'${table}',${row(unit,"s")},${row(sku,"s")},ownership_time_ms(),NULL FROM ${table} s`);
  }
}

// Called within the same transaction as the owner's month-end solvency check.
export function settleHouseStock(db:Database,reg:ContentRegistry,id:string,period:number,now:number) {
  const {start,end}=monthBounds(period);
  const since=Number(db.prepare("SELECT value FROM application_meta WHERE key='house_assets_v1'").get()!.value);
  if(end<=since)return 0;
  const opened=Number(db.prepare("SELECT opened_at FROM restaurants WHERE id=?").get(id)!.opened_at);
  const duration=end-start;
  let accrued=property(db,id).upkeepCents*Math.max(0,end-Math.max(start,since,opened));
  const rates=new Map(reg.supplies.flatMap(f=>f.variants.map(v=>[v.key,v.stats.monthlyCents??v.stats.upkeepCents??0] as const)));
  for(const row of db.prepare(`SELECT source,sku,acquired_at,released_at FROM house_assets
    WHERE restaurant_id=? AND acquired_at<? AND (released_at IS NULL OR released_at>?)`).all(id,end,start)){
    const sku=String(row.sku);
    const price=row.source==="menu"?Number(sku)
      :row.source==="house_stock"?reg.roleEquipmentById.get(sku)?.monthlyCents
      :row.source==="object_instances"?reg.content.furniture.find(f=>f.id===sku)?.upkeepCents:rates.get(sku);
    const held=Math.min(end,Number(row.released_at??end))-Math.max(start,Number(row.acquired_at));
    accrued+=(price??0)*Math.max(0,held);
  }
  const charge=Math.round(accrued/duration);
  if(charge){
    db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=?").run(charge,id);
    db.prepare(`INSERT INTO ledger_entries(id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
      VALUES(?,?,'monthly-upkeep',?,'month',?,?)`).run(newId("ledger"),id,-charge,String(period),now);
  }
  return charge;
}
