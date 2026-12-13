import { createHash } from "node:crypto";
import type { Database } from "./types.js";

type Staff = { name: string; roleId: string; npc: boolean };
type Venue = { id: string; is_npc: number; concept: string; build_width: number; build_height: number };
const first = "Amara Ana Arturo Bea Camille Dani Eli Emi Farah Fiona Gabriel Haru Hana Hugo Inés Jia Jiro Kai Karim Lea Luca Mateo Maya Mina Noor Paolo Priya Ren Sam Sofia Theo Zuri".split(" ");
const last = "Aoki Banerjee Brooks Chen Clarke Costa Davis Dubois Evans Flores García Hill Ito Jones Khan Kim Lane Lee Martin Miller Moore Nakamura Nguyen Ortiz Patel Reed Rossi Silva Singh Taylor Wang Young".split(" ");

// The directory lists jobs, separate from whichever duties a crew covers on
// a particular shift. Do not publish character IDs or pending applications.
export function regionalEmployees(db: Database, region: string): Map<string, Staff[]> {
  const employees = new Map<string, Staff[]>();
  const rows = db.prepare(`
    SELECT r.id AS venue, c.name AS displayName, 'owner' AS roleId, 0 AS hired
      FROM restaurants r JOIN characters c ON c.id=r.owner_character_id
      WHERE r.status='active' AND r.region_id=?
    UNION ALL
    SELECT r.id, c.name, e.role_id, e.hired_at
      FROM restaurants r JOIN employments e ON e.restaurant_id=r.id JOIN characters c ON c.id=e.character_id
      WHERE r.status='active' AND r.region_id=? AND e.status='active' AND e.character_id IS NOT r.owner_character_id
    ORDER BY venue,hired,displayName,roleId
  `).all(region, region);
  for (const row of rows) {
    const id = String(row.venue);
    const team = employees.get(id) ?? [];
    team.push({ name: String(row.displayName), roleId: String(row.roleId), npc: false });
    employees.set(id, team);
  }
  return employees;
}

export function staffDirectory(venue: Venue, hires: Staff[] = []): Staff[] {
  if (!venue.is_npc) return hires;
  const seed = createHash("sha256").update("staff-v1/" + venue.id).digest();
  const area = venue.build_width * venue.build_height;
  const counter = /counter|caf[eé]|bakery|lunch bar|noodles?|shokudō|night market/i.test(venue.concept);
  const fineDining = /tasting|supper|seafood|small plates|kitchen|cocina/i.test(venue.concept);
  const positions = ["owner", "cook", "server"];
  if (area >= 240 || fineDining) positions.push("dishwasher");
  if (!counter) positions.push("host-busser", "chef");
  if (area >= 480 || fineDining || (!counter && seed[0]! % 2 === 0)) positions.push("manager");
  if (area >= 480 || (area >= 320 && fineDining)) positions.push("server");
  if (area >= 480 || (area >= 320 && seed[1]! % 2 === 0)) positions.push("cook");
  if (!counter && area >= 600) positions.push("host-busser");

  // Generate all names before replacing positions so hiring a cook never
  // rerolls the other names. These are public roster entries, not accounts.
  const used = new Set<number>();
  const crew: Staff[] = positions.map((roleId, i) => {
    let code = seed.readUInt16LE(2 + 2*i) % (first.length * last.length);
    while (used.has(code)) code = (code + 1) % (first.length * last.length);
    used.add(code);
    return { name: first[code % first.length] + " " + last[Math.floor(code / first.length)], roleId, npc: true };
  });
  for (const hire of hires) {
    const index = crew.findIndex(member => member.npc && member.roleId === hire.roleId);
    if (index < 0) crew.push(hire);
    else crew[index] = hire;
  }
  return crew;
}
