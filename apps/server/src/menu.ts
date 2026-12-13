import { ApiError, type Database } from "./types.js";

// Prices are supplements to the normal check, per dish. Weights are relative
// to the dishes still available, so an unavailable main is never rolled.
const mains = [
  { id: "house", label: "House plate", cents: 0, kind: "main", weight: 70 },
  { id: "special", label: "Chef’s special", cents: 800, kind: "main", weight: 22 },
  { id: "tasting", label: "Tasting menu", cents: 2500, kind: "main", weight: 8 },
];
const ids = mains.map(dish => dish.id);

export function restaurantMenu(db: Database, restaurantId: string) {
  const row = db.prepare(`SELECT m.mains_json, m.bulk
    FROM restaurants r LEFT JOIN restaurant_menus m ON m.restaurant_id = r.id
    WHERE r.id = ? AND r.status = 'active'`).get(restaurantId);
  if (!row) throw new ApiError(404, "Restaurant not found.");
  return {
    mains: row.mains_json ? JSON.parse(String(row.mains_json)) as string[] : [...ids],
    bulk: Boolean(row.bulk),
    choices: mains.map(({ id, label, cents, kind }) => ({ id, label, cents, kind })),
  };
}

export function setMenu(db: Database, restaurantId: string, characterId: string, body: Record<string, unknown>) {
  const restaurant = db.prepare("SELECT owner_character_id FROM restaurants WHERE id = ? AND status = 'active'").get(restaurantId);
  if (!restaurant) throw new ApiError(404, "Restaurant not found.");
  if (restaurant.owner_character_id !== characterId) {
    const chef = db.prepare(`SELECT 1 FROM shift_presences p JOIN service_shifts s ON s.id = p.service_shift_id
      WHERE s.restaurant_id = ? AND s.state IN ('crew-call','open','closing') AND p.character_id = ?
      AND p.kind = 'employee' AND p.role_id = 'chef' AND p.left_at IS NULL`).get(restaurantId, characterId);
    if (!chef) throw new ApiError(403, "Only the owner or the chef on duty can change this menu.");
  }
  const selected = body.mains;
  if (!Array.isArray(selected) || !selected.length || selected.length > ids.length ||
      new Set(selected).size !== selected.length || selected.some(id => !ids.includes(id))) {
    throw new ApiError(400, "Pick at least one available main and list each main only once.");
  }
  if (typeof body.bulk !== "boolean") throw new ApiError(400, "Choose whether to allow double orders.");
  const active = ids.filter(id => selected.includes(id));
  db.prepare(`INSERT INTO restaurant_menus (restaurant_id, mains_json, bulk) VALUES (?, ?, ?)
    ON CONFLICT(restaurant_id) DO UPDATE SET mains_json = excluded.mains_json, bulk = excluded.bulk`)
    .run(restaurantId, JSON.stringify(active), Number(body.bulk));
  return restaurantMenu(db, restaurantId);
}

export function drawOrder(db: Database, restaurantId: string) {
  const menu = restaurantMenu(db, restaurantId);
  const available = mains.filter(dish => menu.mains.includes(dish.id));
  let roll = Math.floor(Math.random() * available.reduce((sum, dish) => sum + dish.weight, 0));
  for (const dish of available) {
    if (roll < dish.weight) {
      const quantity = menu.bulk && Math.random() < 0.2 ? 2 : 1;
      return { menuId: dish.id, orderCents: dish.cents, quantity };
    }
    roll -= dish.weight;
  }
  throw new ApiError(500, "This menu has no available mains.");
}
