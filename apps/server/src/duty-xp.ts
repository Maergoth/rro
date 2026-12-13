import type {Database} from "./types.js";

// Call once in the transaction for completed work. Each matching base XP
// earns one tenth of a character XP. Carry the fraction across shifts.
export function dutyBonus(db:Database,shiftId:string,characterId:string,taskRole:string,baseXp:number):number {
  if(!Number.isSafeInteger(baseXp) || baseXp<=0)return 0;
  const worker=db.prepare(`SELECT COALESCE(d.tenths,0) AS tenths
    FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
    LEFT JOIN duty_xp d ON d.character_id=p.character_id
    WHERE p.service_shift_id=? AND p.character_id=? AND p.role_id=?
      AND p.kind='employee' AND p.left_at IS NULL
      AND s.state IN ('open','closing') AND s.service_mode IN ('prep','open')`)
    .get(shiftId,characterId,taskRole);
  if(!worker)return 0;
  const total=Number(worker.tenths)+baseXp;
  db.prepare(`INSERT INTO duty_xp(character_id,tenths) VALUES(?,?)
    ON CONFLICT(character_id) DO UPDATE SET tenths=excluded.tenths`).run(characterId,total%10);
  return Math.floor(total/10);
}
