import type { Database, RoleDefinition } from "./types.js";
import {residentCountSQL} from "./home-occupancy.js";
import {prepareOnce} from "./statements.js";
import {webEffects} from "./web-talents.js";

export const BASE_ATTRIBUTE = 5;
const SCORE_PER_POINT = 5;
const RATINGS_PER_SCORE = 5;
export const GEAR_PER_ATTRIBUTE=SCORE_PER_POINT*RATINGS_PER_SCORE;

type Attribute = { attributeId: string; value: number; potential: number; homeBonus?: number; webBonus?:number };

// Shop quotes are locked to permanent points (including furniture). Don't
// re-price a basket when an accessory in that basket is put on or removed.
export function discountPercent(db:Database,id:string){
  const web=webEffects(db,id);
  const charisma=characterAttributes(db,id,web).find(a=>a.attributeId==="charisma")?.value??BASE_ATTRIBUTE;
  return Math.min(20,Math.max(0,Math.floor((charisma-BASE_ATTRIBUTE)*2)))+web.discount;
}

export function retail(cents:number,discount:number){
  return Math.round(cents*(100-discount)/100);
}

// Read the small projection produced at placement time, never the floor plan.
const attributeRows=prepareOnce(`SELECT attribute_id AS attributeId,value,potential,
    json_extract(h.bonuses_json,'$.'||attribute_id)*1.0/${residentCountSQL} AS homeBonus FROM character_attributes a
    LEFT JOIN home_sleep b ON b.character_id=a.character_id
    LEFT JOIN player_housing h ON h.character_id=coalesce(b.owner_id,a.character_id)
    WHERE a.character_id=? ORDER BY attribute_id`);
export function characterAttributes(db: Database, characterId: string,web=webEffects(db,characterId)): Attribute[] {
  const rows=attributeRows(db).all(characterId);
  return rows.map(({attributeId,value,potential,homeBonus})=>{
    const stat=String(attributeId);
    const extra=stat==="stamina"||stat==="intellect"||stat==="charisma"||stat==="dexterity"?web[stat]:0;
    return {attributeId:stat,value:Math.round((Number(value)+Number(homeBonus)+extra)*100)/100,potential:Number(potential),
      ...(homeBonus?{homeBonus:Number(homeBonus)}:{}),...(extra?{webBonus:extra}:{})};
  });
}

// Compact appliances grant half-tenths. Keep those fractions through role
// weighting and round only the final score.
function weightedRating(role: RoleDefinition, attributes: Attribute[], gear: Record<string, number>) {
  let sum = 0, total = 0;
  for (const { attributeId, value } of attributes) {
    const weight = Math.round((role.attributeWeights[attributeId] ?? 0) * 100);
    const hundredths = Math.round((value - BASE_ATTRIBUTE)*100);
    const rating = hundredths * GEAR_PER_ATTRIBUTE/100 + (gear[attributeId] ?? 0);
    sum += weight * rating;
    total += weight;
  }
  return total ? sum / total : 0;
}

export function attributeBonus(role: RoleDefinition, attributes: Attribute[], gear: Record<string, number>) {
  return Math.round(weightedRating(role, attributes, gear) / RATINGS_PER_SCORE) || 0;
}

// Keep fractions for recommendations so close role fits stay distinct.
export function roleFit(role: RoleDefinition, attributes: Attribute[]) {
  return BASE_ATTRIBUTE + weightedRating(role, attributes, {}) / GEAR_PER_ATTRIBUTE;
}
