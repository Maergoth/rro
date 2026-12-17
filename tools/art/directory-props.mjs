// Used by the offline directory generator. Keep the links in catalog order.
import manifest from "../../planning/prop-manifest.json" with { type: "json" };
import activities from "../../packages/game-data/core/activities.json" with { type: "json" };
import progression from "../../packages/game-data/core/role-progression.json" with { type: "json" };

const section = group => (name, note) => ({ name, group, note, links: [] });
const map = section("Map");
const occasion = section("Occasions");
const service = section("Food & service");
const resource = section("Resources");
const shift = section("Shift");
const task = section("Tasks");
const skill = section("Skills");

const directory = {
  "map-heritage": map("Heritage restaurant", "A brick corner restaurant has a steep roof and a green awning."),
  "map-modern": map("Modern restaurant", "Tall windows wrap around a white storefront with a flat roof."),
  "map-diner": map("Diner", "Chrome trim follows the curved corners of a red diner."),
  "map-natural": map("Natural restaurant", "Flowers and climbing plants frame a timber restaurant with a green roof."),
  "map-industrial": map("Industrial restaurant", "Exposed pipes and arched windows give this brick restaurant a factory look."),
  "street-fair-week": map("Street Fair Week", "A striped market stall with balloons marks the summer street fair."),
  "winter-lights": map("Winter Lights", "A red snowflake bauble marks the holiday dinner season."),
  "spring-garden": map("Garden Week", "A potted flower marks the reopening of garden terraces."),
  "autumn-harvest": map("Harvest Nights", "A golden pumpkin marks the autumn evening rush."),
  "map-license": map("Restaurant license", "A star on a red map pin represents a restaurant license."),
  "map-occupied": map("Occupied location", "A red velvet rope between brass posts marks a site already in use."),
  "map-found": map("Found a restaurant", "An open book of floor plans represents starting a restaurant."),
  "occasion-birthday": occasion("Birthday", "A bunch of balloons marks a birthday party."),
  "occasion-date": occasion("Date night", "A bouquet of red roses marks a couple’s night out."),
  "inspection": shift("Inspection", "A clipboard with checkboxes represents an inspection."),

  "course-drinks": service("Drinks", "A tray carries two cold drinks garnished with lemon and mint."),
  "course-appetizers": service("Appetizers", "Toasted bread topped with chopped tomatoes represents the first course."),
  "course-mains": service("Main course", "Grilled fish with broccoli and lemon represents the main course."),
  "course-dessert": service("Dessert", "A slice of chocolate layer cake comes topped with cream and berries."),
  "course-after-meal": service("After the meal", "Coffee and a biscuit mark the end of the meal."),
  "service-ticket": service("Order ticket", "A metal clip holds a paper ticket for the kitchen."),
  "service-dirty-dishes": service("Dirty dishes", "Food scraps and sauce cover a stack of plates awaiting washing."),
  "service-clean-dishes": service("Clean dishes", "A stack of spotless plates is ready for service."),
  "service-rack": service("Dish rack", "Blue dividers keep dishes apart in a washing rack."),
  "service-container": service("Food container", "A fitted lid covers a rectangular metal storage pan."),
  "service-work-pin": service("Work location", "A gold pin with a serving dome marks a place to work."),
  "incident-spill": shift("Spill", "A tipped glass has left a puddle on the floor."),

  "resource-produce": resource("Produce", "A wooden crate holds leafy greens, peppers and tomatoes."),
  "resource-seafood": resource("Seafood", "A crate of whole fish on ice represents the regional seafood supply."),
  "resource-labor": resource("Labor", "A folded apron and chef’s hat represent the local workforce."),
  "resource-fuel": resource("Fuel", "A red fuel can represents the regional fuel supply."),
  "resource-sanitation": resource("Sanitation", "A spray bottle, sponge and cloth represent cleaning supplies."),
  "map-supply-vehicle": map("Supply van", "A green delivery van represents supplies in transit."),
  "map-sanitation-infrastructure": map("Water treatment plant", "Circular treatment tanks represent regional sanitation infrastructure."),
  "service-bell": service("Service bell", "A brass counter bell signals a call for service."),
  "service-check": service("Guest check", "A leather folder holds the meal bill and a payment card."),
  "incident-cleanup": shift("Cleanup", "A mop and wheeled bucket mark a cleanup job."),
  "shift-clock": shift("Shift clock", "An ornate clock represents time on shift."),
  "shift-tips": shift("Tips", "Gold coins spilling from a purse represent tips."),

  "task-dialogue": task("Conversation", "Paired speech bubbles mark conversations that call for a response and a follow-up."),
  "task-orchestration": task("Work priorities", "A rail of tickets represents choosing what comes next and who takes over."),
  "task-allocation": task("Resource allocation", "Stacks of coins represent dividing resources while keeping a reserve."),
  "task-scheduling": task("Scheduling", "A marked calendar represents fitting work around existing commitments."),
  "task-evidence": task("Record checks", "A magnifying glass over a document represents checking records against what happened."),
  "task-diagnosis": task("Diagnosis", "Interlocking gears represent finding the cause of a problem and checking the fix."),
  "task-memory": task("Memory", "Face-down cards represent recalling details in the right order."),
  "task-precision": task("Precision", "An arrow in a target represents a carefully controlled action."),
  "task-packing": task("Packing", "Parcels in a crate represent arranging items for balance and easy access."),
  "task-route": task("Route planning", "A dotted path connects stops on a map."),
  "task-process": task("Process control", "An hourglass represents monitoring work and checking when it is complete."),
  "task-construction": task("Layout planning", "A blueprint and ruler represent checking space and clearance before placing items."),

  "skill-manager": skill("Manager fundamentals", "A notebook represents delegation, shared duties and shift handoffs."),
  "skill-flow": skill("Manager · Service flow", "Circling arrows represent pacing seating and clearing bottlenecks."),
  "skill-people": skill("Manager · People", "Speech bubbles represent staff meetings, coaching and trust."),
  "skill-compliance": skill("Manager · Compliance", "A checked shield represents safety records, incident response and inspections."),
  "skill-owner": skill("Owner fundamentals", "A key represents managing the ledger, house standards and succession."),
  "skill-hospitality": skill("Owner · Hospitality", "A heart on a tray represents welcoming guests and building relationships with regulars."),
  "skill-capital": skill("Owner · Capital", "Gold coins represent cash reserves, vendor terms and financing."),
  "skill-expansion": skill("Owner · Expansion", "A rising chart represents evaluating sites and running multiple restaurants."),
  "skill-server": skill("Server fundamentals", "A bow tie represents section communication, safe carrying and checkout."),
  "skill-timing": skill("Server · Timing", "A stopwatch represents reading the pace of a meal and planning trips between tables."),
  "skill-sales": skill("Server · Sales", "A serving tray and ticket represent menu knowledge, pairings and guest preferences."),
  "skill-recovery": skill("Server · Guest recovery", "A bandaged heart represents hearing a complaint and following through on a remedy."),
  "skill-dishwasher": skill("Dishwasher fundamentals", "A soapy sponge represents safe washing and separating clean dishes from dirty ones."),
  "skill-dish-flow": skill("Dishwasher · Dish flow", "A swirl of water represents loading racks and keeping wash cycles moving."),
  "skill-chemistry": skill("Dishwasher · Chemistry", "A bubbling beaker represents testing wash conditions and caring for different materials."),
  "skill-reliability": skill("Dishwasher · Reliability", "A checked gear represents preventing breakage and keeping equipment in working order."),
  "skill-chef": skill("Chef fundamentals", "A chef’s hat represents kitchen communication, food safety and handoffs."),
  "skill-cuisine": skill("Chef · Cuisine", "A sauté pan represents flavor, portions, recipe standards and menu costs."),
  "skill-expo": skill("Chef · Expediting", "A covered dish represents coordinating tickets and timing pickup at the pass."),
  "skill-leadership": skill("Chef · Leadership", "A laurel wreath represents coaching the kitchen team and setting standards."),
  "skill-cook": skill("Cook fundamentals", "An apron represents setup, kitchen calls, cleaning and station handoffs."),
  "skill-stations": skill("Cook · Stations", "A lit burner represents controlling heat and judging doneness."),
  "skill-mise": skill("Cook · Ingredient prep", "Herbs on a cutting board represent batch preparation and stock rotation."),
  "skill-tempo": skill("Cook · Tempo", "A metronome represents pacing several dishes for pickup during a rush."),
  "skill-host-busser": skill("Host/Busser fundamentals", "A counter bell represents greeting guests, clearing tables and closing the room."),
  "skill-door": skill("Host/Busser · Arrivals", "An open door represents greetings, reservations and wait estimates."),
  "skill-room": skill("Host/Busser · Dining room", "A table for two represents seating plans, clear routes and section balance."),
  "skill-support": skill("Host/Busser · Support", "Chain links represent clearing, resetting tables and responding to spills."),
  "skill-bartender": skill("Bartender fundamentals", "A stemmed glass represents a round ready for collection."),
  "skill-mixing": skill("Bartender · Mixology", "A cocktail shaker represents measuring and mixing a drink."),
  "skill-frozen": skill("Bartender · Frozen drinks", "A blender represents the balance of ice and blending time."),
  "skill-stock": skill("Bartender · Bar stock", "Two bottles represent keeping the bar stocked."),
};

// Resolve by ID, since two roles can use the same skill name.
for (const { id, label } of activities.activities) {
  directory[manifest.activities[id]].links.push(label);
}
for (const { fundamentals, branches } of progression.roles) {
  for (const { id, label } of [...fundamentals, ...Object.values(branches).flat()]) {
    directory[manifest.skills[id]].links.push(label);
  }
}

export default directory;
