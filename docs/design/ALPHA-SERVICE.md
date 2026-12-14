# Alpha work plan · follow one table through the restaurant

**Release test** — Five friends should be able to open a café, run through a rush, lose a customer through a mistake they understand, recover another one, and close the doors without consulting a task list. A solo player with NPC coworkers should be able to play the same shift. The test ends when everyone can describe where they lost time and what they would change next shift.

This is the implementation queue and acceptance standard. A row describes an intended outcome. Only mark it complete in a build report after exercising its failure case against the running game. The current [campaign](CAMPAIGN.md), [restaurant flow study](RESTAURANT_FLOW.md), [activity controls](../ACTIVITIES.md) and [menu catalog](../../packages/game-data/menu/IMPLEMENTATION.md) supply the detailed rules. When an older rule conflicts, prioritize the current player decisions below.

## Rules for every change

1. **Follow a thing.** Identify the guest, dish, glass, pan, spill, tool or money being changed. A new task must name the action that created it in server state. A clock alone can age food or trigger an appointment. It cannot invent dirty dishes, a broken stove or a surprise quiz.
2. **Charge actual time.** Walk to the object. Carry it. Make the decision there. Travel, kitchen capacity and handoffs create pressure. Don't add a wait screen where carrying a tray or tending a second burner would do the job. Nothing pauses another person's shift.
3. **Keep what happened.** Save completed units when they happen, atomically with inventory and receipts. Changing workers keeps original deadlines, seat assignment, temperature, ingredients, remaining pieces and score history. Abandoning a partial scrub only resets that scrub. Spilled food doesn't reappear. Returning a ticket never yields another payout.
4. **Show a cause and a consequence.** Put the cue where the problem is. Show sauce on the floor, a cooling steak, someone passing a plate, a cook waiting for a clean pan, or a disappointed expression. Never show hidden guest traits or the random roll. Display an instruction when the next action would otherwise be ambiguous.
5. **Protect the floor.** A persistent HUD element must change a decision in the next few seconds. Put skills, XP, gear, shopping and history on C. Put offers and results in the shift report. Keep a voluntary ticket index for accessibility, without revealing unsensed requests. If someone can play efficiently while staring at that list, revisit the scene.
6. **Use the existing five stats.** Skill changes the execution, available information or margin for error. The same work can be performed by anyone. Equipment, condition and experience can make it practical to handle more at once. Never require a class to rescue an unattended station.

## Build in this order

### 1 · Prove a complete café shift

Use an isolated restaurant, two customers, a simple menu, one owner working the floor and an NPC covering each unattended station. Start with a single drink, burger, fries and check. Trace the identical order through both first-person and isometric play. No PvP or rare gear is needed for this test.

| Event | What the player sees and does | Required consequence and failure test |
|---|---|---|
| Open | Five minutes for prep, stocking, choosing work and a monthly training decision. Guests wait outside. | Opening the menu or changing jobs cannot restart prep. A live session shows elapsed time. Only an explicit close or an abandoned session settles it. |
| Arrival | A real party crosses the door, waits, then follows the host to a clear, usable table. | A locked door stops admissions. Seated diners and outstanding tickets continue. Try locking with a queue and unlocking twice. No duplicate admission. |
| Greeting | The guest responds to tone. Speech is paced word by word. Write in N if needed. | Tone persists across courses. A missed order gets one audible and visible response from the right diner. The next sentence waits for the camera to return. |
| Drinks | Choose the ordered drink at the station, mix or pour, then carry to the correct seat. | A soda should be faster than a cocktail. A real overflow leaves a puddle at the worker. Forgetting drinks affects the table while food can still be in progress. |
| Order | Take a starter, main, sides, modifications, dessert and refills only as requested. | Snapshot the ordered recipe, prices and target. Editing the menu affects the next order. A server who remembers a correction should be able to enter it without guessing. |
| Cook | Select a prepared cut, check thickness, start it on an actual burner, leave, flip and finish it. | Another cook sees that burner in use. A forgotten steak continues cooking. Pausing to clean cannot reset the heat or its optional timer. |
| Pass | Plate from the reference photo. All waiting plates appear together at the pass. | One steak can cool while another finishes. A recook consumes ingredients. A replacement must never sell a second entrée. Hold this course against the 8 or 15 minute service target independently of heat. |
| Delivery | Load what is actually prepared, feel the weight change, walk the tray out, match diners from memory. | The tray leaves the pass once. Wrong seats cost real correction time. A collision can lose the delivery. Retrying cannot collect the same food twice. |
| Recovery | The manager notices a dissatisfied diner, talks to them and picks one remedy. | A comp changes the bill. A successful recovery softens the review. Replaying the command cannot stack credits. A critic remains anonymous until the review. |
| Clear | Pick up only finished place settings. Walk the tub to the dish pit. | No delivery means no dirty tableware. While carried, those pieces belong to neither table nor sink. A second worker cannot pick up the same place setting. A dropped connection cannot erase a tub. |
| Wash | Scrub each real piece. Tough spots fade. Sort the pieces that were washed. | Release after one clean dish, halfway through the next. Another player resumes that same load on the second dish. Test one piece, pans only, a mixed rack and two concurrent workers. |
| Reset | Wipe the table. Notice chair crumbs if present and decide whether to spend the time. | A table is usable once reset. A missed chair matters only if noticed or inspected. No recurring clean-table XP. |
| Close | Lock the door, finish the last guests, walk the room, decide whether to clean or leave work for relief, close once. | Labor follows attendance. One summary per player, one settlement per store. Verify the bank total against sales, cost of food, payroll, recovery, damage and cleanup. |

**Stop adding content if this route breaks.** Record a reproduction with the shift, party, item, stage, worker, time and last accepted command. Fix lost items, double charges, soft locks, teleporting and leaked hidden information before tuning percentages.

### 2 · Make space and congestion matter

- Measure the furnished footprint after walls and storage. Aim for 600–800 ft² and 15–25 seats in an efficient small dining room, 750–1,600 ft² for an everyday café and roughly 5,000–6,000 ft² for a large operation. Treat 25–40% kitchen space as an initial design range. These are game targets, not building regulations.
- Compare two layouts with identical menu, guests and worker builds. Record steps between sink, pass, grill, tables, toilets, entrance and storage. A shorter route should compete with wider aisles and greater seating capacity. Verify every station has at least one unobstructed approach on the correct side of a wall.
- Give people space. Walking into a stationary coworker should stop or divert movement. Crossing blind corners at speed with a load should be the dangerous choice. Avoid trapping players at doors, chain-stunning a stationary person, or letting a malicious guest repeatedly knock down a worker. Track unique contacts and ignore continued pressure in the same collision.
- Use a shared, visible mop bucket, broom and vacuum. Walk to storage, pick one up, use it on appropriate dirt, return it. A second player can see it is gone. Wet spills, tracked dirt, grease and crumbs must retain distinct causes. Handwashing follows handling and elapsed work, with downstream complaints possible only through actual food contact.
- Verify client prediction at 60 Hz against one-second server batches. Two people should be able to send several inputs in a second. The earlier valid action wins. Replaying a packet must never duplicate a collision, ticket, payout or inventory movement.

### 3 · Tune the six jobs together

| Job | Main decision | Easy introduction | Advanced test |
|---|---|---|---|
| Host / busser | Seat now or protect kitchen capacity | Seat two, clear their settings, return the tub | Hold a 16-person party for adjacent tables, fit smaller parties around it, recover the floor afterward |
| Server | Balance memory, route and table count | Greet, bring soda, remember one order | Several courses, refills and split bills across sections, an expensive mistake, recovery without leaking a hidden critic |
| Cook | Start times and attention | One basic burger | Different cuts, temperatures and sides on six shared burners with a teammate, one late component and one refire |
| Chef | Match menu and quality to the market | Compare ingredient cost and margin on two plates | Change prices between orders, suppress an unprofitable option, avoid over-prep, coordinate a course through a crowded pass |
| Dishwasher | Decide which problem blocks service next | Clean a real returned dish and put it away | Prioritize pans, an actual spill and a reported clog. A helper takes over a partial load. Dirty tools cannot follow the player into food prep unnoticed. |
| Manager | Spend labor or money to protect the room | Cover a missing role and check a table | Reassign a bot, choose a remedy, inspect dirty spots, throttle admissions and close cleanly. No lineup quiz. |

**Test ownership separately.** The person who buys the site takes a regular seat. Reserve two seats each for Host / Busser, Server and Cook and one each for Chef, Dishwasher and Manager. Have the titleholder work as Cook while a friend manages the floor. Check that the owner keeps building and loan controls, the Manager can remedy a bad visit and each player earns XP from their own work. Compare profit and debt after the same crew runs a busy shift and a quieter one. The title grants no additional XP or station.

Run with two humans first. Then use five simultaneous clients and fill actual gaps with bots. Play one run with the ticket panel closed and no developer explanations. If the tester cannot spot the next action, fix the prop, animation or sound first. Never add a new permanent banner to explain a single exception.

### 4 · Tune consequences before expanding content

Run the same seeded covers twice, once at lunch or dinner rush and once between meal periods. Log delivery times by course, time spent walking and blocked, number of spilt items, replacement cost, food waste, guest waits, interventions, tips, net income, rating delta and lost tables. Keep this instrumentation out of the HUD.

- A routine order should be achievable by a first-time player using the menu card. A better player should be able to handle *more simultaneous orders*. A simple soda stays simple even at a prestigious restaurant.
- A single mistake should produce a readable local setback. Repeated neglect should cost time, ingredients, wages and reputation through independent events. Test that a single delivery error is never punished twice by two generic score systems.
- Test ordinary, demanding and exceptionally demanding guests against the same plate. Wait grace is the larger of one minute or 10% of the course target. Ordinary guests should not return good food over a few seconds. Compare the inspection case with and without early corrective cleaning.
- Verification targets for the next balancing pass are a whole uninterrupted hour, an overrun, a lock and reopen, crossing midnight, a disconnect mid-order, an unstaffed NPC store and an owner leaving the manager in charge. Don't claim tests of a real hour from a simulated clock.

### 5 · Open the competitive layer last

Keep the shared map, finite customer pool and real-date finances. Challenge spending must buy harder work the visiting player can see and the team can counter. Never sell direct control of a rating. Compare repeat visits to NPC rivals with an equally placed player-run restaurant. Check that a well-run small café can survive by quality, an ambitious restaurant can profit from throughput, and a failing property can eventually return to market. Gate additional menu art, rare sets, interiors and voice combinations on complete order-to-review coverage.

## Dining visits

**Player story.** As a guest I can order the steak I saw on the menu, see it set down with my chosen side and watch my table’s bill grow. A slower kitchen costs me real time. A server who hears my order correctly gives their team a better chance of earning my automatic review.

| Event | What the guest can do | What the crew receives |
| --- | --- | --- |
| Admission | Pick 1–16 seats. Browse all courses. | Host receives an actual booking. The party holds tables, without reserving random cuts. |
| Seating | Choose one drink. Change the default if needed. | Greet, hear the order, make the drink and carry it. Compare plain coffee, cold coffee and hot or cold brewed tea. The guest specifies temperature only for a change or an ambiguous drink. Mixing the glass cannot unlock starters. |
| First drink arrives | Order an appetizer or skip to entrées. | Only the chosen item enters the kitchen. No appetizer means no prep, sale or dirty plate. |
| Entrée | Choose one dish, an available finish, one side and listed toppings. Omit the quantity control. | Reserve stock at confirmation. Preserve the chosen finish through the spoken order and heat ticket. Serve the guest on their own tray. Companions order separate mains within available stock. |
| Dinner | Revisit Drinks. Let the server check back. After six minutes of eating, signal that you’re finished if the crew is waiting for you. | The check-back and clearing still take place. A refill can cross a clearing visit without reopening a skipped course. |
| Dessert or check | Choose a dessert when the house offers one. Ask for the check when done. | Payment and table reset remain separate. Drinks and starters alone never create a dinner sale. Reviews use crew performance. |
| Walkout, lost connection, dropped plate | Rejoin a retained booking after a disconnect. Voluntary departure ends the meal. | The same receipt survives a reconnect. Replace a dropped drink or refire fallen food without a new sale. Refund unserved items once on a walkout or when a replacement is impossible. |

**Clock and money.** One real second advances one service second. A skilled NPC needs about 20 seconds for plain soda and 130 for a complex cocktail, before carrying it. Bartender level, queue and travel matter. A standard burger has eight minutes on heat. Food target, actual heat and lamp age are three separate clocks. Ordering through the menu debits the wallet immediately. Side and topping choices are included. The printed check shows your own purchases. Remakes preserve the original wait. Tables have a one-hour limit from admission. Camera changes have no effect on deadlines.

**Implementation.** Production uses `dining-visit.ts` for course decisions, `visit-menu.ts` for validated prices and modifiers, `live-service.ts` for the shared chain and `coworkers.ts` for NPC timing. `guest.course` needs the seated party ID and current revision. Never accept client prices, another diner’s seat, out-of-order submissions or direct changes to review scores. The original challenge form remains a legacy test path. Use `dining_menu.gd` and `guest_view.gd` for new work.

**Release checks.** After compiling the server, run `node --test tests/dining-visit.test.mjs tests/dining-shift.test.mjs tests/visit-menu.test.mjs` and `node tools/three/dining-fixture.mjs --render` with GODOT pointing at the console binary. The native fixture stages only other workers’ completions between guest clicks. The timed test advances the authoritative clock in three-second samples. Repeat with a live human host, bartender and server before signing off on multiplayer. Track time between ordering, pickup and table arrival. Look for a duplicated plate, a refire charged twice, a refill overwriting the next course, or a server reaching through a wall.

## Handoff for the next implementation pass

Use `apps/server/src/live-service.ts` for authoritative state transitions, `floor-work.ts` and `movement.ts` for physical access, `host-service.ts` and `cleanup.ts` for transfers, and `visual-tasks.ts` for verifiable player input. Keep the Godot projection in `floor_hud.gd`, `iso_room.gd`, `activity_round.gd` and the relevant station. Run `npm run build:server`, the affected Node tests and `node tools/validate-godot-project.mjs`, then a focused Godot fixture using a disposable save. Include a happy path and a failure or interrupted path for each change. Keep private guest preferences off the wire. Never modify a player's active save to stage a test.
