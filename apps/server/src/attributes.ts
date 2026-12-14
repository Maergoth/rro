import type { Database, RoleDefinition } from "./types.js";

export const BASE_ATTRIBUTE = 5;
const SCORE_PER_POINT = 5;
const RATINGS_PER_SCORE = 5;
export const GEAR_PER_ATTRIBUTE=SCORE_PER_POINT*RATINGS_PER_SCORE;

type Attribute = { attributeId: string; value: number; potential: number };

export function characterAttributes(db: Database, characterId: string): Attribute[] {
  return db.prepare("SELECT attribute_id AS attributeId, value, potential FROM character_attributes WHERE character_id=? ORDER BY attribute_id")
    .all(characterId) as Attribute[];
}

// Work gear has its own rating scale. Accumulate in integer rating units
// and integer percentages so a half point stays exact until the last round.
function weightedRating(role: RoleDefinition, attributes: Attribute[], gear: Record<string, number>) {
  let sum = 0, total = 0;
  for (const { attributeId, value } of attributes) {
    const weight = Math.round((role.attributeWeights[attributeId] ?? 0) * 100);
    const rating = (value - BASE_ATTRIBUTE) * GEAR_PER_ATTRIBUTE + (gear[attributeId] ?? 0);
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
