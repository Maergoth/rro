import { ApiError, type Database } from "./types.js";

// Prices are supplements to the normal check, per dish. Weights are relative
// to the dishes still available, so an unavailable main is never rolled.
// Ingredient numbers match the illustrated mise en place on the prep bench.
export const ingredients = ["Tomato", "Basil", "Onion", "Cheese", "Olives"];
export const mains = [
  { id: "house", label: "House plate", cents: 0, kind: "main", weight: 70,
    cut:"Steak", side:"Caprese", garnish:[0,3,1], sear:1480, crust:"Golden crust",
    method:"Start with the tomato, layer on cheese and finish with fresh basil." },
  { id: "special", label: "Chef’s special", cents: 800, kind: "main", weight: 22,
    cut:"Steak strips", side:"Red relish", garnish:[2,0,4], sear:1900, crust:"Deep sear",
    method:"Soften the onion, fold in tomato and scatter the olives on top." },
  { id: "tasting", label: "Tasting menu", cents: 2500, kind: "main", weight: 8,
    cut:"Steak trio", side:"Olive salad", garnish:[4,1,3], sear:1120, crust:"Light sear",
    method:"Start with olives, tear in basil and finish with a shaving of cheese." },
];
export const drinks = [
  { id:"orange", label:"Orange fizz", ml:320, note:"Leave room for a slice of orange." },
  { id:"berry", label:"Berry cooler", ml:240, note:"Serve the short pour over crushed ice." },
  { id:"lime", label:"Lime soda", ml:390, note:"Use the tall glass with a lime wheel." },
];
const ids = mains.map(dish => dish.id);
const drinkIds = drinks.map(drink => drink.id);

export function restaurantMenu(db: Database, restaurantId: string) {
  const row = db.prepare(`SELECT m.mains_json, m.drinks_json, m.bulk
    FROM restaurants r LEFT JOIN restaurant_menus m ON m.restaurant_id = r.id
    WHERE r.id = ? AND r.status = 'active'`).get(restaurantId);
  if (!row) throw new ApiError(404, "Restaurant not found.");
  return {
    mains: row.mains_json ? JSON.parse(String(row.mains_json)) as string[] : [...ids],
    bulk: Boolean(row.bulk),
    choices: mains.map(({id,label,cents,kind,cut,side,garnish,crust,method}) => ({id,label,cents,kind,cut,side,garnish,crust,method})),
    ingredients,
    drinks: row.drinks_json ? JSON.parse(String(row.drinks_json)) as string[] : [...drinkIds],
    drinkChoices: drinks,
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
  const beverages = body.drinks === undefined ? restaurantMenu(db,restaurantId).drinks : body.drinks;
  if (!Array.isArray(beverages) || !beverages.length || beverages.length > drinkIds.length ||
      new Set(beverages).size !== beverages.length || beverages.some(id => !drinkIds.includes(id))) {
    throw new ApiError(400, "Pick at least one drink and list each drink only once.");
  }
  db.prepare(`INSERT INTO restaurant_menus (restaurant_id, mains_json, drinks_json, bulk) VALUES (?, ?, ?, ?)
    ON CONFLICT(restaurant_id) DO UPDATE SET mains_json = excluded.mains_json, drinks_json = excluded.drinks_json, bulk = excluded.bulk`)
    .run(restaurantId, JSON.stringify(active), JSON.stringify(drinkIds.filter(id=>beverages.includes(id))), Number(body.bulk));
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
