import type {Database} from "./types.js";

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

// Old saves identified whole produce by a NULL expiry and assigned no
// arrival time to sealed stock. Give remaining supplies one fresh window.
export function migrateFreshness(db:Database,now:number){
  db.exec(`ALTER TABLE ingredient_lots ADD COLUMN whole INTEGER NOT NULL DEFAULT 0;
    UPDATE ingredient_lots SET whole=1 WHERE expires_at IS NULL;
    ALTER TABLE protein_whole_lots ADD COLUMN expires_at INTEGER;
    ALTER TABLE protein_lots ADD COLUMN reserved INTEGER NOT NULL DEFAULT 0;
    ALTER TABLE protein_lots ADD COLUMN hand_cut INTEGER NOT NULL DEFAULT 0;
    UPDATE protein_lots SET hand_cut=1 WHERE expires_at IS NOT NULL;`);
  db.prepare("UPDATE protein_lots SET expires_at=?").run(shelf("meat").discardAt(now));
  db.prepare("UPDATE protein_whole_lots SET expires_at=?").run(shelf("meat").discardAt(now,true));
  const update=db.prepare("UPDATE ingredient_lots SET expires_at=CASE WHEN whole THEN ? ELSE ? END WHERE ingredient=?");
  for(const name of Object.keys(curves)){
    const item=shelf(name);
    update.run(item.discardAt(now,true),item.discardAt(now),name);
  }
}
