import type {Database} from "./types.js";
import {serviceDay} from "./regional-time.js";

// Game balance only. These are real elapsed days in the simulation, not
// storage recommendations. Whole packs age half as fast until cut.
const DAY=86_400_000;
const curves={
  meat:   {days:7,decline:15,tail:2},
  tomato: {days:5,decline:15,tail:1},
  basil:  {days:3,decline:20,tail:1},
  onion:  {days:7,decline:12,tail:2},
  cheese: {days:10,decline:10,tail:2},
};

export function shelf(ingredient:string){
  const {days,decline,tail}=curves[ingredient as keyof typeof curves]??curves.meat;
  return {
    days,lifeMinutes:(days+tail)*1440,
    discardAt:(arrival:number,whole=false)=>arrival+(days+tail)*DAY*(whole?2:1),
    quality:(expires:number|null,now:number,whole=false)=>{
      if(expires==null)return 100;
      const left=(expires-now)/DAY/(whole?2:1);
      const quality=left>=tail ? 100-decline*(1-(left-tail)/days) : (100-decline)*left/tail;
      return Math.max(0,Math.min(100,Math.round(quality)));
    },
  };
}

// Halving the time left preserves the pack's quality. Cutting old stock
// must never reset its age or make it worse at the instant of cutting.
export function afterSlicing(ingredient:string,expires:number|null,at:number){
  return expires==null?shelf(ingredient).discardAt(at):at+Math.ceil((expires-at)/2);
}

// Older saves have the exact prep time on the receipt. Supplier trays can
// recover their delivery day directly from the original discard time.
export function migrateProduceDays(db:Database){
  db.exec("ALTER TABLE ingredient_lots ADD COLUMN prep_day INTEGER");
  const assign=db.prepare("UPDATE ingredient_lots SET prep_day=? WHERE id=?");
  for(const row of db.prepare(`SELECT l.id,l.ingredient,l.expires_at,h.region_id,
    (SELECT MIN(r.created_at) FROM ingredient_prep_runs r
      WHERE r.restaurant_id=l.restaurant_id AND r.ingredient=l.ingredient
      AND json_extract(r.result_json,'$.expiresAt')=l.expires_at) AS prepared
    FROM ingredient_lots l JOIN restaurants h ON h.id=l.restaurant_id
    WHERE l.whole=0 AND l.expires_at IS NOT NULL`).all()){
    const arrival=Number(row.expires_at)-shelf(String(row.ingredient)).lifeMinutes*60_000;
    assign.run(serviceDay(String(row.region_id),Number(row.prepared??arrival)),row.id!);
  }
  // Keep the oldest date in each pan. Never rejuvenate food on upgrade.
  db.exec(`UPDATE ingredient_lots AS l SET expires_at=(
      SELECT MIN(p.expires_at) FROM ingredient_lots p
      WHERE p.restaurant_id=l.restaurant_id AND p.ingredient=l.ingredient AND p.prep_day=l.prep_day)
    WHERE l.whole=0 AND l.prep_day IS NOT NULL`);
}

// Old saves identified whole produce by a NULL expiry and assigned no
// arrival time to sealed stock. Give remaining supplies one fresh window.
export function migrateFreshness(db:Database,now:number){
  // Very old careers can predate one or both of the other stock tables.
  // Each table that was just created already has its current columns.
  if(!db.prepare("SELECT 1 FROM pragma_table_info('protein_lots') WHERE name='hand_cut'").get()){
    db.exec(`ALTER TABLE protein_lots ADD COLUMN reserved INTEGER NOT NULL DEFAULT 0;
      ALTER TABLE protein_lots ADD COLUMN hand_cut INTEGER NOT NULL DEFAULT 0;
      UPDATE protein_lots SET hand_cut=1 WHERE expires_at IS NOT NULL;`);
    db.prepare("UPDATE protein_lots SET expires_at=?").run(shelf("meat").discardAt(now));
  }
  if(!db.prepare("SELECT 1 FROM pragma_table_info('protein_whole_lots') WHERE name='expires_at'").get()){
    db.exec("ALTER TABLE protein_whole_lots ADD COLUMN expires_at INTEGER");
    db.prepare("UPDATE protein_whole_lots SET expires_at=?").run(shelf("meat").discardAt(now,true));
  }
  if(db.prepare("SELECT 1 FROM pragma_table_info('ingredient_lots') WHERE name='whole'").get())return;
  db.exec(`ALTER TABLE ingredient_lots ADD COLUMN whole INTEGER NOT NULL DEFAULT 0;
    UPDATE ingredient_lots SET whole=1 WHERE expires_at IS NULL;`);
  const update=db.prepare("UPDATE ingredient_lots SET expires_at=CASE WHEN whole THEN ? ELSE ? END WHERE ingredient=?");
  for(const name of Object.keys(curves)){
    const item=shelf(name);
    update.run(item.discardAt(now,true),item.discardAt(now),name);
  }
}
