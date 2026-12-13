# Career implementation and test guide

Career is the only player flow. The shared world owns the addresses, competing restaurants and available guests. Each service is a separate live shift with ten working seats and two visiting seats. The game can run on one computer. A group on different computers needs one common server. An invite code only works in the world that issued it.

Use [the regional campaign](design/CAMPAIGN.md) to trace how a station task changes the next contested arrival. [Restaurant flow](design/RESTAURANT_FLOW.md) proposes how to connect the roles more closely. A visitor today joins an open restaurant in their region of employment. The travel timer in C04 is a design experiment.

## Account and save rules

A new account receives $10,000. **Play** opens creation on the first run and [Your characters](../artwork/review/career-characters.png) on return. Switch from home through Settings, after leaving any live shift. Each worker keeps their own appearance, equipment, vehicles, XP, job and property. Every personal purchase, monthly item bill and paycheck changes the account balance. A new character can spend prior earnings. Adding a worker never grants another starting balance. Restaurant funds belong to the business.

Name the character on **Review**. Changes stay on the client through skills, commute and shopping. The amount shown while shopping is a projection. **Create character · Save & continue** submits all choices together. Later customization has its own Save. Rejecting any item, name, draft revision or final appearance rolls back the transaction. A rejected draft stays editable. Leaving without saving restores the prior server state. Display and [sound](../artwork/review/career-sound.png) preferences save separately on the device. F8 mutes only the game.

## Graphics and display

Open **Options** on the title screen, **Graphics** in the creator or **Settings → Graphics & display** from home. Rotate the preview to see whether a chair casts a shadow across the boards. In the creator the current outfit stays visible. Adjustments apply immediately and persist in `user://display.cfg` independently of the career database.

| Preset | Render scale | MSAA | Directional shadow map | Point lights | Screen-space rays | Ambient occlusion |
| --- | --- | --- | --- | --- | --- | --- |
| Performance | 75% | Off | Off | Off | Off | Off |
| Balanced | 100% | 2× | 1024 | On | Off | Off |
| High (default) | 100% | 4× | 4096 | With shadows | 12 steps | Subtle |
| Ultra | 150% | 4× | 8192 | With shadows | 28 steps | Deep |

- **Display** controls window mode, resolution, frame limit and VSync. Windowed offers sizes that fit the desktop. Fullscreen and Windowed fullscreen follow the desktop. Existing Borderless profiles load as Windowed fullscreen.
- **Quality** owns the six columns above. Changing any one of those values updates the preset label. At 4K, Ultra renders the creator at 5760 × 3240 before downsampling. Each view is capped at 20 megapixels and 8192 pixels per axis. Lower render scale first if the GPU struggles.
- **Appearance** controls ink outlines, cel shading and rim light. These settings survive every preset. Reset affects only the visible tab. Quality returns to High, Appearance to fine ink, classic shading and soft rim light, and Display to a window with VSync and no additional frame cap. **Done** and Esc close the panel.

Up to four point lights use pendant positions where available, with overhead lighting for rooms without pendants. Sun and lamp shadows use shadow maps. Contact rays and ambient occlusion sample visible depth, so a hidden object or one outside the frame cannot contribute to these effects. The occlusion pass estimates the local surface angle to keep flat boards from shading themselves. Hardware ray tracing is outside this build.

## Play a five-person opening

1. Open **Play.cmd** and select **Play** on the title screen. A fresh profile opens at character creation. A returning player selects a character or creates another. Repeat on this PC for another local profile in this world. Each active window has its own profile. The next window takes the first available slot. Closing the last window stops the process. The world and profiles persist in `data/career.sqlite`.
2. **Appearance** previews one category at a time on the live model at 150% head scale. Choose from two builds, 14 skin tones, 20 numbered faces and 24 free hair choices. Hair and casual clothes each have primary and secondary colors. Lock fields to preserve them during randomization. Use **Undo** or edit a row in **Review**. Enter the name on Review. Shopping follows skills. **Back to title** lets you discard unfinished changes or keep editing.
3. **Starting role** shows seven kinds of work. Choose a role and read its scoring example. A preset suggests two primary stats and one skill. On **Stats**, move the five stat points as you like. On **Skills**, keep the suggested skill or move the one skill point to a different choice. These edits stay in the draft until checkout. See [starting builds](#draft-a-starting-build).
4. **Choose your commute** compares six randomly selected cars. **Walk** keeps all your cash at any balance. After choosing a commute, **Starting gear** opens for the duty with the largest investment. Compare the effects and monthly costs of work gear, casual clothing and accessories. Confirm the draft here before choosing a crew, even if you buy nothing. See [personal equipment](#choose-a-car-and-gear).
5. One person selects **Create crew**, picks a home region, then clicks the invite code to copy it. The other four choose **Join crew** and enter it. Pick the same home region for local work and regular visits. A solo starter can use **Group up** at home later. Joining keeps each person's wallet, vehicle and gear separate.
6. On **World**, choose a region and open **Explore** or **District map**. Select a building to compare its staff and guest draw. The leader can select a vacant home address and use **Explore this site** to buy a property. A furnished rural site costs at most $3,194 down. A financed purchase takes 20% rounded up to a cent. Only the owner signs for the balance. Confirm the address, then check opening days. A vacant plot needs a room before service.
7. In **Group up**, review the restaurant and select a duty. **Ready** accepts a job for a teammate and holds one seat for ten minutes. The owner opens a whole-hour shift. Each ready friend presses **Clock in**. A missing person never blocks the start. A player may clock out and return on a different free duty. **Change duty** releases a reservation. Leaving a group and quitting a job are separate operations.
8. Try an owner cooking, a Server taking orders, a Host handling arrivals, a Chef inspecting plates and a Manager managing pressure. Any invited worker may take the Business seat. Title, borrowing, calendar and property permissions stay with the actual owner regardless of their station. Empty roles receive NPC help. In a two-seat role with one human, the NPC partner waits 15 seconds before taking an unclaimed task.
9. Pick a numbered table ticket to preview its job, deadline and XP. Choose **Start activity** for your own duty or **Start cover** for another. Play three steps or use **Return ticket** or **Esc** to hand off the remaining work. A completed table eventually produces a review. The next ticket is always your choice.

The local kit uses a private loopback server. To play across computers, use the separate server described in [operations](OPERATIONS.md). Configure every client with the same server origin in a one-line `world.cfg` beside Play.cmd, for example `https://play.example.org`. The launcher uses regular accounts for that world. Removing the file restores the local profile launcher. Use an operator-provided origin with HTTPS and WebSocket support for remote use. No public service is provisioned by the kit.

## Scout a district

Open **World** from home. Choose a country and region, then **Explore** followed by the region name, or **District map**. Both open the same neighborhood. On the first home selection, **District map** permits scouting before **Settle in** commits the region. A green light marks an open restaurant. A teal flag marks a player property. Select the building at the address to inspect it. A vacant home address leads to a property quote for a player without a restaurant. Previewing an address never reserves it.

Read the building's rating, sanitation and guest draw alongside the number of NPC diners admitted in the current five-minute window and the remaining regional budget. Draw is a target share. Capacity and the order of arrivals determine the actual count. Compare two open venues before deciding where to work or visit.

**Staff** lists jobs. A player house lists its owner and active hires. Each NPC house starts with a stable named owner, Cook and Server. Its concept and floor area determine additional roles. A human hire replaces a generated employee in the matching role where possible. Quitting restores the original staff when no other hire fills that job. Clocking out or temporarily covering a different duty leaves the public job unchanged. Open **Group up** for reservations and use the shift itself to check live duty coverage.

An unemployed worker can select **Choose a job**, pick one of six employee roles and accept it immediately. Joining a different employer first requires quitting the current one. A worker can **Clock in** at their own workplace. An owner opens **My restaurant**. **Visit as guest** requires a serving venue. Joining a visit and paying for pressure are separate actions. See [the visitor rules](design/SERVICE.md#s11--purchase-a-rival-challenge--career).

## Design the restaurant

The owner opens **My restaurant**. A friend covering Business can run service while the owner works another station. Construction rights and loan controls stay with the owner. Each successful edit affects the restaurant treasury. Dragging a preview costs nothing. Releasing a valid placement commits the edit. **Esc** or right-click cancels a preview.

1. On vacant land use **Build first room** to choose a size. The smallest is 4 × 4 m, or 64 half-metre cells at $18 each. Select a red obstacle to see the clearance price. Click the quoted option to pay.
2. Drag a mint edge or its arrow east or south to add up to 6 m in half-metre steps. Check added area and cost before releasing. A blocked preview names the obstacle, bay or property limit. Keep both approaches to the automatic connecting door clear.
3. **Focus restaurant** brings the interior closer. Use the wheel to zoom, middle-drag to pan, **Q / E** to rotate, and **Home** or **Fit** to reframe the property. **Anchors** toggles the attachment markers.
4. Choose **Floors** and drag a rectangle. Choose **Walls** and draw along a grid line. An opening tool places one door, arch or window per click. Only changed tiles and wall segments count toward the price. Painting across a protected doorway fails as one transaction.
5. Search **Build & furnish** by name, category or tier. Click an item and then a location, or drag the card onto the floor. **R** turns the preview. The footprint turns red on a conflict. Click an installed piece for move, turn, repair when needed, or sale at the quoted refund. The kitchen count reflects working equipment. Choose **Patio** for outside items. Click for styles, or drag to place the base style.
6. Click a parking space and choose **Standard** for $48 or **Accessible** for $85. Changing the designation costs the new marking price. **Remove bay** frees the land without a refund and clears any older fittings together. Move the vehicle home first if the space is occupied.

**Acceptance check.** Start with a 24 × 16 building. Drag east by 1.5 m. The preview adds 48 cells, or 12 m², for $864. Release and check for the new connection. Drag south across a marked bay. Verify the blocked preview, unchanged treasury and original footprint. Run `node tools/three/try-restaurant.mjs --test --design --render` in a staged source checkout for this check and catalog placement.

## Play or return a ticket

**Try a station first.** At home, open **Skills**, select a role and choose **Practice**. Select a station to play one step with your role's current assistance. Read the result and score modifier. **Try again** starts a fresh sample. **All stations** returns to the role's list. Use **Back to skills** to switch roles. Practice opens no live ticket, grants no XP or pay and has no consequences for a shift.

1. Enter the floor with no ticket selected. A queue refresh can change the offers. It never chooses work for you. Clicking a ticket previews its activity, table or house, deadline, relevant skill and any cost to cover it. Previewing alone leaves it available to others. Career has no Space shortcut to claim or play.
2. Choose **Start activity** or **Start cover** to take the ticket. If you already hold the claim, choose **Resume**. You can work one activity while other pans cook, up to the number of working burners installed in the restaurant. An attended pan occupies both the activity and a burner. A coworker who wins the claim race gets the job. The shift continues while the game is open.
3. Each ticket uses one visual game for three steps, with a new target each time. **Controlled** is the default for each step. **Risky** lowers the base score, can cause incidents and forfeits a paid defense. Either choice requires playing the step. Check the assistance shown below the game. The server scores the submitted input and advances even on a miss. A completed party ticket names the table and next station or confirms the review.
4. **Return ticket** or **Esc** releases unfinished work. During a live sear, Esc steps away and leaves the pan cooking. Partial taps in the current step are discarded. Completed steps, scores, the next target and the original deadline stay with the ticket. The next worker brings their own assistance and restarts the unfinished step's clock. An NPC can finish available work. Only a human finisher earns the ticket's XP. Completion and return both leave the board without a selection.

The 89 activities use 17 games. Cook and Chef share **Prep the order**. Each live activity still trains its own primary. See [the input and scoring contract](ACTIVITIES.md) for server fields and validation.

| Duty | Game | What to do |
| --- | --- | --- |
| Host / Busser | Find a table | Choose the smallest table that seats the whole party. |
| Host / Busser | Clear the table | Tap the four or five objects in the order on the bus tub. |
| Server | Take the order | Match the guest's request to one of three pictured dishes. |
| Server | Load the tray | Tap the three food and drink items from left to right on the ticket. |
| Server | Pour drinks | Hold to fill the glass. Release inside the green band. |
| Cook and Chef | Prep the order | Tap the three ingredients in recipe order. |
| Cook | Work the grill | Select **Start pan**. Tap the pan, press **F** or right-click for a reading. **Turn now** when the crust matches. **Step away** frees you to work on another ticket. Practice uses a short hold-and-release drill. |
| Chef | Check the plates | Compare each plate with the order. Select the plate with a substitution. |
| Dishwasher | Wash the dishes | Tap four or five numbered spots in order before time runs out. |
| Dishwasher | Sort the rack | Put the incoming item in the rack for cups, plates or cutlery. |
| Dishwasher | Sort the trash | Match the discarded item to the correct bin. |
| Dishwasher | Mop a spill | Wipe four or five numbered puddles in order before time runs out. |
| Dishwasher | Fix the washer | Select the part that matches the gap in the service panel. |
| Manager | Call for help | Match the radio request to the coworker who can handle it. |
| Manager | Direct the rush | Select the three most urgent stations in order of time left. |
| Business | Check the delivery | Multiply cases by price per case and select the right receipt. |
| Business | Plan an upgrade | Reserve payroll and choose the most seats the remaining funds can buy. |

These are scored choices. A Manager selecting a coworker earns a phase score. Actual NPC reassignment remains a proposed mechanic in S08. A Business upgrade choice leaves the building and treasury unchanged.

**Handoff test.** Have a Server start **Load the tray** and finish the first step. Return the ticket. Have a Cook cover it before an NPC takes it. Verify that the Cook starts on step two with the original due time and first score. Reject the Server's late input. Finish the last two steps. Only the Cook receives the ticket reward and practices the Server skill. The board stays idle until a player chooses more work.

## Draft a starting build

Each duty offers three presets. Every stat starts at 5. The two primary stats below are listed in the order the preset spends your five stat points. The first gets +3 and starts at **8**. The second gets +2 and starts at **7**. The preset also spends your one starting skill point on its matching passive.

| Duty | First preset | Second preset | Third preset |
| --- | --- | --- | --- |
| Host / Busser | **Doorcraft** · Empathy / Memory | **Dining Room** · Organization / Stamina | **Service Support** · Empathy / Composure |
| Server | **Drinks** · Memory / Empathy | **Menu Fluency** · Memory / Coordination | **Service Recovery** · Empathy / Composure |
| Cook | **Station Timing** · Coordination / Composure | **Mise en Place** · Organization / Palate | **Rush Tempo** · Stamina / Coordination |
| Dishwasher | **Rack Flow** · Stamina / Organization | **Chemistry** · Coordination / Mechanical Sense | **Reliability** · Composure / Stamina |
| Chef | **Cuisine** · Palate / Organization | **Expo** · Composure / Memory | **Kitchen Leadership** · Empathy / Organization |
| Manager | **Flow Control** · Organization / Composure | **People Ops** · Empathy / Memory | **Compliance** · Composure / Stamina |
| Business | **Hospitality** · Empathy / Organization | **Capital** · Memory / Composure | **Expansion** · Organization / Mechanical Sense |

The [training screen](../apps/client-godot/scripts/training.gd) keeps your draft if you select the same preset again. Selecting a different preset replaces your draft. You can work any duty later. Choosing Business leaves property ownership open.

1. **Stats** shows the duty’s five stats. Each point raises a stat by 1. Take points back with **−** and spend them with **+**. Spread them among the five stats or bring one to 10. Hover or focus a stat to preview the effect and see where else it applies. The Dishwasher’s Rack Flow preset gives Stamina 8 and Organization 7. The preview turns an 80 into an 87 on a Dishwasher step before gear and skills. On a Cook ticket the same stats give +4 before the separate cover penalty. Scrub time stays the same.
2. **Skills** shows four choices, Fundamentals and one passive for each named path. The matching path starts selected. Selecting another row moves your one point. You can choose Fundamentals or switch duties with **Other roles**. **Restore preset** puts the point back into the suggested skill. Your stat allocation stays intact. The duty receiving the point determines your initial class and opens first in the gear shop.
3. **Next → First car** keeps the five stat points and one skill choice in the local draft. The creator limits edits to the five stats of the chosen duty. At checkout, verify five points in valid stats and exactly one eligible starting passive. Reject invalid totals, later perks and stale drafts without charging the player.

**Try the difference.** Start with Drinks. Steady Pour gives 40 ms more tolerance on either side of the target. Finish five table drink tickets to earn 100 Drinks XP. Spend the resulting Drinks point on Steady Pour for rank two and 80 ms. At 200 Drinks XP, spend the second earned point for rank three and 120 ms. Spending either point on a linked perk leaves Steady Pour at its current rank. XP earned on other skills cannot buy a Drinks rank.

### What the starting skills do

The three preset columns follow the [primary stats table](#draft-a-starting-build) above. Fundamentals is always an alternative to the preset choice. Values are per passive rank, up to three. The effect applies to that duty’s tickets, including when a teammate covers them. A cue gives information while the player is busy. It leaves the ticket deadline unchanged.

| Duty | Fundamentals | First preset | Second preset | Third preset |
| --- | --- | --- | --- | --- |
| Host / Busser | Door Book · soften a miss | Warm Arrival · +2 on the first step | Table Graph · +2 on the final step | Room Scan · reduce the cover penalty by 3 |
| Server | Server Book · soften a miss | Steady Pour · ±40 ms more tolerance | Menu Map · +1 per correct step | Read the Table · spot calls up to 20 seconds sooner |
| Cook | Cook's Mise · +2 on the first step | Pan Sense · sense browning and get up to 6 seconds of ticket warning | Sharp Start · +1 per correct step | Call Back · +2 on the final step |
| Dishwasher | Pit Safety · soften a miss | Intake Order · +2 on the first step | Deep Scrub · 0.4 seconds longer per plate or spill | Safe Hands · +2 on the final step |
| Chef | Chef's Book · restore up to 2 on a miss | Spec Memory · +1 per correct step | Ticket Watch · up to 6 seconds of ticket warning | Line Check · reduce the cover penalty by 3 |
| Manager | Manager's Notebook · +2 on the first step | Preflight · +1 per correct step | Five-Minute Huddle · reduce the cover penalty by 3 | HACCP Eyes · soften a miss |
| Business | Owner's Ledger · +1 per correct step | House Welcome · +2 on the first step | Cash Position · +2 on the final step | Site Read · restore up to 2 on a miss |

**Soften a miss** restores up to two lost points and gives a 1% chance to halve the penalty per rank. The worker still records a miss. See [scoring and earned skill points](#character-growth) for the order of operations.

## Choose a car and gear

Each new character sees six [first car offers](../apps/server/src/starting-car.ts), sorted by price. A server seed keeps the offers stable across reloads. Draw two cars up to $4,500, three more up to $10,000 and one new car above $10,000. Prioritize two affordable picks if the account has spent some of its starting funds. With only $1,800 to $2,549.99 left, include the city car. An account with savings can fund the premium model. Validate the selected offer and the wallet again at final checkout.

| Car | Price | Age in years | Monthly maintenance | Form / Function | Per delivery |
| --- | --- | --- | --- | --- | --- |
| Puddlejumper city car | $1,800 | 15 | $175 | 2 / 2 | $1.90 |
| Boardwalk surf wagon | $2,550 | 13 | $153 | 4 / 5 | $4.80 |
| Nightshift street coupe | $3,200 | 11 | $131 | 5 / 2 | $5.25 |
| Redline muscle coupe | $3,900 | 9 | $109 | 5 / 3 | $8.20 |
| Switchback rally hatch | $4,500 | 6 | $76 | 4 / 4 | $4.45 |
| Highpass trail SUV | $5,000 | 5 | $65 | 3 / 6 | $6.45 |
| Riviera open speedster | $5,500 | 4 | $54 | 7 / 1 | $7.50 |
| Stardust finned cruiser | $6,750 | 3 | $43 | 6 / 2 | $7.60 |
| Comet electric fastback | $8,000 | 2 | $32 | 5 / 4 | $2.25 |
| Meridian grand tourer | $9,650 | 1 | $21 | 6 / 3 | $6.40 |
| Vesper wedge supercar | $12,800 | 0 | $10 | 8 / 1 | $10.30 |
| Zenith track special | $18,500 | 0 | $10 | 9 / 1 | $12.54 |

**Walk** is a free option at any balance. A walker can buy a personal car later in the garage. Until then they have no vehicle bill, personal deliveries or commute bonus. A purchased starter car costs $10 per month plus $11 for each year of age at purchase. Save this rate with the car. Existing builds keep their vehicles and rates.

At the first clock-in of each shift, record the selected personal car. Each Form and Function point adds 1% personal XP for work completed during that employee’s first hour. A Switchback adds 8%. Carry fractional rewards between tasks. Changing cars, switching roles or reconnecting keeps the original rate and deadline. A parked car contributes Form to other delivery offers. Dispatching it removes that display bonus until it returns. Function determines route access and travel time.

The gear step allows three independent choices.

**Work gear.** The [catalog](../packages/game-data/core/role-equipment.json) has 45 shop items and 14 limited editions. Each duty has four primary slots. Check ownership, eligible duty, required level and slot. Use `roleStats` for the duty that owns the ticket, including on cover. Gear rating contributes to the score while equipped and leaves the permanent stat unchanged. A shared tool can improve a different rating on another duty. Basic items are green (+8). Blue items are professional (+10), specialist (+13) or premium (+16).

### Shift loot

**Guaranteed discount.** Perform one scored step as an employee, including cover. A player’s missed attempt counts. An abandoned pan or automatic burn alone does not qualify. Practice, rehearsals, guests and idle clock-ins do not qualify. Each qualifying shift gives one [random shop discount](../artwork/review/career-recap.png) on an eligible item for the first duty worked. Green costs 35% less and blue costs 25% less. This offer is independent of the hourly rolls.

**Hourly opportunities.** Count the worker’s actual time on duty across visits to the same shift. Ignore breaks. Grant one additional [purchase option](../artwork/review/career-loot.png) per full hour. Allow one minute of leeway only at scheduled close so the crew can connect as the owner opens. A worker who leaves after 30 minutes and returns for 90 minutes gets three offers in all. A player who works only half an hour gets the guaranteed discount.

**Performance.** Average the worker’s individual step scores, including mistakes and automatic penalties. Round down. If at least half the steps were worked on Server duty, use total tips instead. Each full dollar gives one reward point up to 100. Money above $100 still reaches the account. Display the worker’s own current score and tips during service. Snapshot the score at clock-out or settlement. Later tips credit cash without rerolling an existing offer.

One whole point over 85 gives one percentage point of Epic probability. Each whole point over 95 also gives one percentage point of Legendary probability. A single 0–99 roll allocates orange, then purple, then blue. These outcomes are mutually exclusive. Each hourly blue is 25% off. Green never appears in an hourly slot.

| Score or whole dollars in tips | Blue · Rare | Purple · Epic | Orange · Legendary |
| ---: | ---: | ---: | ---: |
| 85 or less | 100% | 0% | 0% |
| 90 | 95% | 5% | 0% |
| 95 | 90% | 10% | 0% |
| 98 | 84% | 13% | 3% |
| 100 | 80% | 15% | 5% |

**Who gets the tip.** At departure, count employee steps on completed Server tickets for this party, including earlier steps on a handoff. Count only staff working as Servers. Most steps wins. Break ties by total score on those steps, then earliest service, then worker ID. No tips for walkouts, NPCs or the guest’s own account. Compute the check in cents as party size × (1,700 + 11 × regional demand) plus successfully sold extras, excluding challenge fees. Multiply it by the rounded gratuity percentage, bounded to 0–20, of five times (service stars − 1). Round to cents. One party has one receipt and one recipient. For two guests at demand 86, an $8 extra and four service stars, the $60.92 check pays a $9.14 tip. The payment goes to the account and leaves the house ledger unchanged.

**Buy, pass or wait.** Decide independently on each offer. Buying debits the shared account and grants one item to this character. Passing costs nothing. Close the window to return via [Shift loot at home](../artwork/review/career-loot-home.png) until the next qualifying shift replaces the set. [Duplicates](../artwork/review/career-loot-spare.png) cost monthly upkeep per copy, even in storage. Equipping a spare cannot stack bonuses. The regular shop still enforces its ordinary stock limits. The underlying inventory supports 999 copies per item.

**Persistence.** Key each quote by shift, character and hour, with zero for the guaranteed discount. A logout or clock-out reveals the offers. A dropped connection defers delivery until a later clock-out or settlement. Resetting a career clears open offers. Read `lootOffers` in bootstrap. Send `POST /v1/character/loot` with `{id,action}` of `buy` or `pass`. A repeated decision returns the latest inventory and pending offers without a second debit. A conflicting decision or another character’s offer fails. Insufficient cash leaves the offer open.

### Regular and world shops

Open **Shop** at home or the gear shop before taking a duty. After onboarding, the regular shop is available off the clock. It stocks green and blue gear. On duty, use owned equipment. [World shop](../artwork/review/career-world-shop.png) rotates one limited edition at New York midnight. All accounts in this world share 10 purple copies or 3 orange copies. Alternate grades and cycle through all fourteen items in fourteen dates. An account can buy once daily regardless of character count. The client refreshes while open. The server rechecks stock, date, duty status, account and balance before granting the item. This does not consume an earned shift offer.

Use `GET /v1/character/world-shop` for the live quote and `POST /v1/character/world-shop` with `{id}` for a purchase. Replaying a receipt cannot consume a second unit. Verify with `node --test tests/loot-table.test.mjs tests/shift-loot.test.mjs tests/server-tips.test.mjs tests/world-shop.test.mjs`. In a disposable world, `node tools/three/career.mjs --test --loot --render` advances attendance by an hour and verifies the two cards. Use `node tools/three/menu-fixture.mjs --gear --render` to check the shops.

**Limited editions.** Earn a purple or orange purchase opportunity through shift performance or buy a remaining copy in the timed world shop. Each role has one of each at level 1. Buying adds a single item to that worker's inventory. Equip it through the usual slot. Unequipping removes its gear rating but keeps ownership and monthly costs. Prices below are list prices.

| Duty | Purple (+22 rating) | Orange (+30 rating) |
| --- | --- | --- |
| Manager | Rush Board · Organization · $36 | Clear Channel Radio · Composure · $142 |
| Owner | Carbon Copy Ledger · Memory · $54 | Forecast Tablet · Organization · $185 |
| Server | Regular’s Lucky Pen · Memory · $18 | Orbit Tray · Coordination · $49 |
| Dishwasher | High Tide Rack Hook · Coordination · $29 | Turbine Nozzle · Mechanical Sense · $123 |
| Chef | Sampler’s Spoon Roll · Palate · $57 | Pinpoint Probe · Composure · $164 |
| Cook | Spring Steel Turner · Coordination · $45 | Pulse Timer · Composure · $27 |
| Host / Busser | Gilt Guest Book · Empathy · $38 | Counterweight Harness · Stamina · $65 |

Use `id` to track ownership, `artId` to render the corresponding shop model and `iconId` for its icon. [Compile the catalog](../apps/server/src/work-gear.ts) before filtering it. Skip unowned `lootOnly` entries in normal shops and reject all direct purchase attempts there and in character drafts. The [inventory service](../apps/server/src/inventory-service.ts) charges the offered price once and keeps list-price upkeep.

**Consumables.** Using a consumable moves the selected quantity from inventory into a queue for that duty. Each accepted matching action spends one use, oldest first. Wrong-duty actions, rejected inputs and repeated command IDs leave the queue unchanged.

**Casual clothes.** The basic outfit is free. Purchase unlocks an item. Wearing it activates its bonus across duties. Equip either a $95 casual overshirt for +1 per controlled action or a $65 denim shirt for +1 per risky action. Add $50 chinos for +1 per guest task phase and $75 court shoes for +1 per house task phase. A guest task has a party ID. A house task has none. Changing colors has no effect on scoring. Clothing uses no bag space. Legacy aprons and hair incur no charges.

**Accessories.** Buy into storage, then place the item in the 4 × 3 bag to activate it. Drag to move. Returning an item to storage removes its bonus immediately. The single earring and pair replace one another. Reject an overlap, overflow or failed replacement without moving the original item. The [catalog](../apps/server/src/style-shop.ts) defines each footprint and its scoring condition.

| Item | Price | Width × height | Bonus on each qualifying phase |
| --- | --- | --- | --- |
| Single earring | $18 | 1 × 1 | +1 guest |
| Earring pair | $38 | 2 × 1 | +2 guest |
| Nose ring | $24 | 1 × 1 | +1 controlled |
| Service towel | $30 | 2 × 2 | +3 house |
| Pocket notebook | $42 | 2 × 2 | +3 controlled guest |
| Lucky coin | $16 | 1 × 1 | +1 risky |
| Timer | $54 | 2 × 1 | +2 controlled house |

Pack the towel, notebook, pair, nose ring and coin. All 12 cells are occupied. Fitting the timer requires giving up another bonus and making two adjacent horizontal cells available. Storing the towel reduces every house action's score by three. Adding the timer restores two on controlled house actions alone.

**Monthly bill.** At the New York month boundary, bill the personal wallet once for every owned unit, including stored items. Charge 2% of the price of each garment, accessory and work item, plus the quoted monthly maintenance for each starter car. Charge 1% of list price for other personal vehicles. Round per unit to cents. The receipt records the line items, amount due, amount paid, shortfall and closing wallet. Limit payment to available cash. Unpaid amounts expire that month. Keep the restaurant treasury untouched. Settle skipped months in order. Existing saves begin billing with the upgrade month.

**Wallet test.** Start with $10,000. Buy the Switchback, a $9 Server pen, the overshirt and the towel. Expect $5,366 left and $78.68 in monthly charges. Keep the towel stored through the first close. With no other transactions the wallet is $5,287.32. Restart twice that day. Both the receipt and balance must stay unchanged.

## Character growth

| State | Rule |
| --- | --- |
| Primary action | [The action map](../apps/server/src/mastery.ts) assigns each of 89 activity IDs to exactly one of 28 primaries. Seven duties each have four primaries. The Skills screen lists the qualifying activities below the selected node. |
| Credit | Finish a human ticket at a table for 20 action XP. House work gives 10. Partial steps, NPC actions, duplicate requests and deferred tickets give zero. The completing player earns the rank. |
| Skill rank | Each 100 XP earned on that skill grants one rank and one skill point for that skill alone. Surplus XP carries. The starter point buys one passive rank and grants zero XP. Four table drink orders and two house pour setups earn 100 Drinks XP. Work on other skills leaves that total unchanged. |
| Specialize | Spend one earned skill point to raise the starting passive or buy a linked perk in the same skill. Each passive or active perk caps at three ranks, including the starting rank. A linked perk needs at least one rank in its prerequisite. The seven trees contain 196 passive nodes and 14 active examples. During creation, choose one of four starting passives from any duty. |
| Class label | The role with most skill points invested wins. A tie for the lead gives All-rounder. Within the winning role a unique leading specialization supplies the subtitle. Fundamentals have no subtitle. Changing duty never changes the label by itself. |
| Live XP | Each completed live ticket also gives ordinary XP of at least 8, normally rounded quality divided by four, plus defense bonuses. The task's role levels every 500 XP to 50. Character levels every 1,000 XP to 100. Ordinary XP does not buy unrelated perks. |
| Personal pay | Gross cents equal 150 plus three times rounded quality plus any defense bonus. Replacement upkeep on equipped items is deducted from pay. The company treasury is separate. |

### Stat weights by duty

| Duty | Five weighted stats, in percent |
| --- | --- |
| Host / Busser | Empathy 30, Organization 25, Memory 20, Composure 15, Stamina 10 |
| Server | Empathy 25, Memory 25, Coordination 20, Composure 20, Stamina 10 |
| Cook | Coordination 30, Composure 20, Stamina 20, Palate 20, Organization 10 |
| Dishwasher | Stamina 30, Organization 20, Coordination 20, Mechanical Sense 20, Composure 10 |
| Chef | Palate 25, Composure 25, Organization 20, Memory 15, Empathy 15 |
| Manager | Organization 30, Composure 25, Empathy 20, Memory 15, Stamina 10 |
| Business | Organization 30, Memory 20, Composure 20, Empathy 15, Mechanical Sense 15 |

**Stat bonus.** Use the ticket’s five weights. For each stat, combine its value with the gear rating from equipped items and the next queued use. Compute `round(sum(weight × (5 × (value − 5) + rating / 5)) / sum(weight))`. Round once, with exact halves toward positive infinity. A Server who spends one point in Memory and four in Stamina starts at Memory 6 and Stamina 9. The bonus of 3.25 rounds to +3. A pen worth +8 Memory rating raises it to 3.65 for +4. Unequipping it leaves Memory at 6.

**Practice and perks.** Role levels unlock equipment. Each safety rank gives a 1% chance to halve a miss penalty on that duty’s tickets. Two Dishwasher safety ranks give 2% on a rack step and no protection on a Server step. The server rolls once per miss.

Start at 87 for Controlled or 42 for Risky. A correct step adds 8, except that a correct but slow scrub or mop costs 10. A miss costs points according to the [game's scoring rules](../apps/server/src/visual-tasks.ts). Add one per capstone rank. A controlled action gets one extra per speed rank. A risky action gets two per capacity rank. Each stress rank restores up to two points lost to lateness. A starting passive leaves late penalties unchanged. Safety and recovery each offset two points of a negative game result per rank. Mitigation stops at the size of the penalty.

Add the attribute score, qualifying clothing and bag bonuses and furniture support. Subtract any kitchen backlog penalty and the cost of covering another duty, `max(0,18 - handoff ranks - 3 × cross-training ranks)`. For each step submitted after the ticket deadline, party work loses two points per full second up to 30. House work loses three per full five seconds up to 28. Apply skill mitigation and clamp to 5–100. See [training](../apps/server/src/training.ts), [gear stats](../apps/server/src/gear-stats.ts) and [phase scoring](../apps/server/src/live-service.ts).

## Choose which order to save

**Set the menu.** Before opening, the owner selects **Group up → Edit menu**. During service the owner or on-duty Chef can select **Edit menu**. Pick at least one main and one drink in the [menu editor](../artwork/review/career-menu-editor.png), choose whether to **Allow double orders** and press **Save menu**. New tables use the saved menu. Tables already in the restaurant keep the dishes offered on arrival, their order and its quantity. Cancel discards the draft.

| Main | NPC weight | First plate | Second plate | Supplies on a completed pair |
| --- | --- | --- | --- | --- |
| House plate | 70 | Base check | +$8 | $6.40 extra |
| Chef's special | 22 | +$8 | +$8 | $12.80 extra |
| Tasting menu | 8 | +$25 | +$25 | $40 extra |

The default has all three dishes, all three drinks and no doubles. Draw one drink uniformly from the enabled options when the party arrives. Store it with the order until departure. Draw a main once per NPC party in proportion to enabled weights. Remove House and a Tasting menu becomes 8 in 30 instead of 8 in 100. With doubles enabled, 20% of these orders receive two of the same main. Player visitors get a single House plate if offered. Otherwise use the same draw as NPCs. Visitors can request a special or tasting only if their table had that option on arrival.

**Train a new hire.** Open **Training** beside **Clock in** on the [career dashboard](../artwork/review/career-menu-home.png). Owners also have access on the business card when they work elsewhere. In [Menu training](../artwork/review/career-menu-school.png), pair an available main with a drink. Practice any of six stations off the clock. Each drill uses the live station and the character’s current skills. It creates no ticket and grants no pay or XP. Reopening the menu loads the current offerings.

| Main | Grill target | Side | [Prep sequence](../artwork/review/career-menu-prep.png) |
| --- | --- | --- | --- |
| House plate | Steak, golden crust | Caprese | Tomato → cheese → basil |
| Chef’s special | Steak strips, deep sear | Red relish | Onion → tomato → olives |
| Tasting menu | Steak trio, light sear | Olive salad | Olives → basil → cheese |

**Use the order.** Match the guest’s cut, side and drink. Follow the side’s recipe during prep. Grill to the pictured crust. At inspection find the plate with a substituted ingredient. Standard pours are 320 ml orange fizz, 240 ml berry cooler and 390 ml lime soda. Short and tall glasses adjust that target by −30 and +30 ml. [Load the tray](../artwork/review/career-menu-tray.png) with the heavy plate first, followed by the side and the glass. The same recipe drives related tickets, including repeat orders. Each station can be practiced separately.

**Coordinate the kitchen.** Doubles create two Cook tickets in parallel. Either can finish first. One completion leaves **Other plate pending**. The second opens exactly one Chef inspection. Score each Cook ticket separately. A second House plate adds $8 even if Chef's special is off the menu. During reset, wait for unfinished extra requests before posting the review.

**Ticket deadline.** A player visitor or quiet NPC allows 75 seconds per ticket. Patient NPCs allow 90 seconds, time-sensitive 45 and high-touch 60. Menu-curious diners allow 55 for Server tickets and 75 for the rest.

**Order more.** During a visit choose **Order more → dish → quantity → Call server**. After the greeting and before payment, you can order again once your previous delivery arrives. The wallet pays $8 per extra House plate or special and $25 per tasting. Doubles must be offered. A guest can order without qualifying for a challenge. One pair of dishes counts as one call. See [server checks and kitchen cues](ACTIVITIES.md#notice-a-table-and-take-a-repeat-order).

**Take a call.** Learn Read the Table to notice glances before a table waves. Any worker who spots the table can start the activity or cover. Click a table, or walk with WASD and press **F** nearby, even when no request is visible. Reaching the table for a check or claiming a spotted request stops the two-minute wait. A check leaves the ticket open for the team. The order has its own intake, cooking, inspection and delivery. The original order can continue in parallel. Payment waits for the extra delivery.

**Visitor spending.** A visitor can put pressure on an untouched ticket or order extra work under [S11–12](design/SERVICE.md#s11--purchase-a-rival-challenge--career). Base requests cost $5 for allergy protocol, $8 for the Chef’s special, $12 for a split, $18 for pacing and $25 for tasting. Light, Focused and Expert cost 1, 1.6 and 2.4 times base, rounded to the nearest $0.50. Only the visitor pays the markup. Timing pressure shortens the ticket by 8, 16 or 24 seconds respectively. Leave at least five seconds without extending an earlier deadline. The purchase itself changes neither score nor patience. Adding a request to an already priced plate combines their base amounts for the timer, sale and supply cost. The visitor pays for the added request at their selected intensity. A released visual ticket is already in progress and cannot take a modifier. Under **Challenge**, two new specials or two tastings can use both slots in one purchase when doubles are enabled. Both tickets have separate stakes. Two Expert tastings cost $120. Separate purchases need 45 seconds between them.

**Check the kitchen.** Click Kitchen or use **Locations**. You get a seven-second snapshot of ticket times and all your pans. Use **F** at the stove to refresh it. Select **Turn now** under the pan you want. Completed and burnt pans stay in place until the next check to prevent a double-click from turning a second dish.

**Juggle pans.** On a six-burner range, four pans for one cook leave two for the rest of the crew. Every cook and anyone covering the station draws from this pool. A second working range adds its own burners. See the [shared kitchen](../artwork/review/career-pan-shared.png) for open slots and names. Start each pan on a separate ticket. **Step away** or Esc keeps the same heat, ownership and deadline. A trained cook can sense specific pans while doing other work. Returning to the stove always works even if the skill check failed. A burn costs the step, scores 5/100 and can lose a paid sale. Clocking out abandons hot pans with the same penalty. The other pans keep their original timing. See [live searing](ACTIVITIES.md#read-kitchen-timing).

**Step timer.** A priced order from $8 to under $18 is tier 1. At $18 and above it is tier 2. Use the base price to determine the tier. Other orders are tier 0. On a special NPC order start with 11 seconds per step. On a visitor challenge use 9, 7 or 5 for Light, Focused or Expert. Subtract 0.75 seconds per tier and allow at least 3.5 seconds. Exceeding that limit counts as a miss. Holds lose 15 ms of tolerance per tier. Each Steady Pour rank adds 40 ms per side on pours. Precision challenges remove an additional 20 ms per intensity rank.

**Example.** A visitor spends $19 on a Focused split. The Server has 6.25 seconds per step. Complete it with three controlled, correct, on-time steps averaging 76. The worker earns an extra $3.25 and 22 XP for defending. The house owes $9.60 in supplies and earns $12 on departure. Miss one step at that same mean and the house still owes $9.60, earns nothing extra and loses five points in the affected review dimension. The defense bonus and sale have separate conditions.

## Earn reviews and recover a table

For each completed party ticket, use its rounded mean score, number of failed visual steps and full seconds overdue at completion. Keep the largest of these losses.

| What happened | Evidence lost |
| --- | --- |
| Score below 70 | 2 per started five points short. Scores 65–69 lose 2, 60–64 lose 4. |
| Incorrect step | 3 per step marked unsuccessful. A softened miss still counts. |
| Late ticket | 2 per full second overdue. Training can soften the action score penalty. The guest still waited. |

Multiply that loss by 1.5 for tier 1 or by 2 for tier 2. Round up and cap at 18 per ticket. With no loss, 70–79 earns zero, 80–94 earns +1 and 95–100 earns +2. Ordinary praise stops at +4 per party in each dimension. Other bonuses and Manager remedies are separate. Neither payment nor a successful defense awards review points.

**Manager → Guest care.** Select a dissatisfied party during service before departure. The game identifies one affected dimension and shows what each offer would restore. Among dimensions with at least two net points lost, choose the largest gross loss, breaking ties by larger net loss and then alphabetically. A party can receive one remedy. **Apologize** restores up to 1 free, a **Complimentary dish** up to 3 for $12, or a **Partial comp** up to 6 for $30. Cap the recovery at half the net loss rounded down. Add the restored amount to satisfaction up to 100. Charge the full listed price to the restaurant treasury immediately, even if the effect is capped.

**Worked table.** On a regular order at 64 with two failed steps and four seconds overdue, the three losses are 4, 6 and 8. Set the result to −8. If the table already had +3 in that dimension, its net loss is 5. Both paid remedies can restore only 2. The $12 dish leaves three points lost. The $30 comp would cost $18 more for the same result.

**Reset.** NPCs use the room's five starting values. For a player visit, average the completed ticket means for that party, divide by 20, clamp to 1–4.8 and round to hundredths. Use that value for all five starting dimensions. A visiting player never chooses a rating. Apply evidence to food, service, cleanliness, value and ambience at ten points per star. Bound each to 1–5 and round the mean to tenths. Move the house rating 15% toward a lower review or 5% toward a higher one, rounded to hundredths. From 4.00, a review of 3.0 yields 3.85. From the same start, 5.0 yields 4.05. See [the research, tuning and acceptance cases](design/SERVICE_RECOVERY.md).

## Working abilities

Choose an ability from the ticket preview before the first step. Each rank permits one use per person per shift. One ticket accepts one activation. The server rejects guest actions, another person's claim, mismatched activities, exhausted charges and challenged requests. Activating spends the charge and ordinarily reserves the work. Open the game explicitly to finish it. Drink Forgiveness defers the task instead. Leaving and rejoining never refills charges.

| Duty and primary | First path | Second path |
| --- | --- | --- |
| Server · Drinks | **Drink Forgiveness** moves an untouched drink order to the mains. Menu work can start now. The deferred task gives no false completion, XP or guest penalty. | **Floater** upgrades the table's drinks to alcohol. Finish the drinks and the visit for $4 extra per guest. |
| Host / Busser · Fundamentals | **Warm Welcome** adds 6 satisfaction on a completed arrival. | **Honest Wait** adds 25 patience, capped at 125. |
| Cook · Station Timing | **Steady Heat** removes up to 22 points from each miss on this ticket. | **Hot Pass** gives the next plate inspection 20 extra seconds. |
| Chef · Cuisine | **Final Touch** adds 5 satisfaction for the table. | **Signature Plate** adds $3 per guest once the party leaves. |
| Dishwasher · Rack Flow | **Deep Rinse** restores 5 sanitation, capped at 100. | **Water Saver** cuts shift costs by $20. |
| Manager · Flow Control | **Rally** adds 15 seconds to unclaimed house work. | **Read the Room** adds 3 satisfaction at each occupied table. |
| Business · Capital | **Bulk Order** cuts shift costs by $45. | **Staff Fund** grants 10 character XP to each on-duty worker. It grants no skill points. |

## Clear the kitchen and clock out

Guests and kitchen work produce cleanup tickets during service. Use **Show cleanup** to filter to dishes, trash, spills and maintenance. **Show all tickets** restores the full list. A backlog lowers Cook and Chef scores by up to 18 points. Look for the deduction on those tickets. Only completing a matching cleanup ticket reduces that queue. Quality determines the size of a dish or trash batch. Several players can tackle large dish loads together. See the [cleanup rules](../apps/server/src/cleanup.ts) and [worked examples](ACTIVITIES.md).

At the scheduled end, service stops. Unfinished parties leave without a paid cover. Only outstanding cleanup remains. Each minute past close costs the restaurant $2 for the facility plus $1 per employee still clocked in, prorated by time. The shift clock shows the rate and cost so far. Hover to see who is still on duty. Clock out when finished. With everyone gone, relief handles leftover work at 36 seconds per batch up to three minutes. That time incurs only the facility cost. An exit summary can precede the final settlement if others are still working or relief is needed.

**Closing test.** Leave one employee clocked in for one minute after service, finish all cleanup, then clock out. Expect $2 in facility cost and $1 in labor. If everyone leaves on time with one batch left, expect $1.20 in facility cost. Verify one settlement on restart.

## Check the operating result

Use the [shared settlement formula](../apps/server/src/settlement.ts) for staffed and unattended service. All amounts below are cents. Use departed diners for covers and scheduled service hours for payroll. Let Q be the average of completed tickets' mean scores. An unattended hour uses Q = 80. Only round once for revenue and once for operating cost.

| Component | Calculation |
| --- | --- |
| Menu and standard check | `menu = 1700 + 11 × event-adjusted demand`. The standard check B is `1.15 × menu`. |
| Sales | `round(covers × menu × (0.75 + Q / 200) × furnishing)`. Furnishing is 1 plus the room's revenue percentage, bounded to 0.75–1.30. Add live sales bonuses separately. |
| Supplies and waste per cover | `0.41 × B + 2 × (cost index − 75) + (supply pressure − 35) + 5 × (80 − Q)`. Supply pressure is 100 less the mean of produce, labor and fuel, floored at zero. |
| Operating cost | `round(62000 × hours + covers × per-cover cost + max(0, covers − 44 × hours) × 0.55 × B)`. Subtract live savings to a minimum cost of zero. |
| [Priced requests](../apps/server/src/guest-experience.ts) | Book 80% of base as supplies for every completed priced ticket. Add its full base to sales only for a departed party with score 70+, zero visual misses and zero full seconds overdue on that ticket. Exclude visitor markup. A Manager's remedy never reopens a lost sale. |

**Margin test.** Use 36 covers in one hour, demand 86, cost index 75, supply pressure 35, Q = 80 and neutral furniture. With no bonuses, sales are $1,095.44 and operating cost is $1,069.13. That leaves $26.31 before other charges. One $30 comp turns this into a $3.69 loss. The treasury already paid the comp at the table. Show it once in the day's expenses. Keep incidents, property, upkeep, cleaning, repairs, closing charges and loan repayment separate.

## Owner calendar and scarce plots

- Use the opening status button at home. Set weekly days and override individual dates through the next 365 days. The default is open daily. A date already covered by a shift must stay open. Week bit 0 is Monday. One server clock in America/New_York supplies civil dates, leap days and seasonal events. A month closes after its last actual day.
- A live shift lasts 1–24 real hours. Check every touched date before opening. Opening again returns the existing shift. Its operating base is $620 per hour plus cover costs, cleaning, repair reserve and unresolved incidents. Settle revenue and expenses at shift end. Fixed costs post once per covered date, even across midnight. Repay the lesser of $250, principal and remaining positive treasury funds per live close.
- On an open, built day without a shift, simulate one NPC hour. Use twelve five-minute budgets, subtract live NPC covers at player venues, then divide the remainder by rating squared, sanitation and plot attraction among eligible venues. Cap an unattended restaurant at 90 covers. Apply the operating formula at quality 80 plus cleaning and a repair reserve. No live perk bonuses, human skill gains, rivalry clears or personal pay.
- A closed day or unbuilt site collects no sales, customers, shift payroll or active wear. Only passive land, display and furniture upkeep posts. At local startup, the server settles all elapsed dates in order. Offline expenses and NPC earnings apply even if no one connects. The displayed calendar summarizes the latest day. The database keeps all dates.
- Settle personal upkeep first. An owner's treasury or a worker's wallet at or below zero at a real month-end adds one strike. A positive month-end clears the count. At twelve, a failed restaurant releases its address and ends employment there. Historical receipts stay. A sole character receives a fresh starting wallet. A multi-character account keeps its shared balance on failure or manual reset of one worker. Failure preserves the build and gear. Each business failure adds one percentage point of annual interest on future borrowing. Interest capitalizes monthly at `round(principal cents × basis points / 120000)`. Initial APR is zero.
- **Settings → Start from scratch** requires explicit confirmation and the current career generation. It clears personal progression, appearance, vehicle and equipment ownership and loan history, and releases an owned address. No reset during an active shift. The next run begins at appearance.
- Only an operator can add land. After a server build, `node tools/three/expand-region.mjs data/career.sqlite us-mid-atlantic 70 1` expects 70 plots and appends one row of ten. Substitute the real world database and current capacity. Repeating a stale request fails. Existing coordinates, assignments and rival wins survive.

## Extension and verification

| Operation | Contract |
| --- | --- |
| Characters | `GET /v1/characters` lists the account’s workers. `POST /v1/characters/select` changes the current session after ownership and shift checks. Read `GET /v1/bootstrap` for the selected character, draft revision, projected offers and current funds. |
| Start or edit | `POST /v1/character/checkout` takes `revision`, an ordered list of shopping `changes`, and applicable `creator`, `training`, `car`, `name`, `newCharacter` and `finishSetup` fields. Use the single checkout from the creator. Direct mutation endpoints below remain for older clients and individual transactions. |
| First car | `POST /v1/character/starting-car` takes either the selected SKU from `character.startingCar.choices` or `{walk:true}`. Reject a repeat purchase. Resolve `startingCar.pending` before `styleShop.pending` and then `chooseTeam`. |
| Clothing and bag | `POST /v1/character/style-shop` accepts buy, equip, unequip or continue. Pass `itemId` for item actions. Optional zero-based integer `x,y` sets a bag item's top left. Omitting both auto-fits a new item in row order. Only owned clothes can be saved as worn. |
| Work gear | `POST /v1/character/inventory/purchase` takes `roleId`, `itemId` and `quantity`. The `equip` and `unequip` endpoints use `slotId`. Send consumables to `use` and verify the effect on the next matching phase. An unrelated duty's stats stay unchanged. |
| Group up | `GET /v1/crew` returns the private party. `POST /v1/crew` supports create, join, solo, ready, unready and leave. Only the leader sees the invite. Pass the house ID and duty to ready. |
| Menu | `GET /v1/restaurants/:id/menu` returns the `choices`, `drinkChoices` and `ingredients` catalogs plus selected `mains`, `drinks` and `bulk`. POST the draft with unique enabled IDs in each list and a boolean `bulk`. Legacy requests that omit `drinks` preserve the current selection. Reject empty lists, unknown IDs and unauthorized editors without changing the saved menu. Check each party's `order` on the shift snapshot. See [menu rules](../apps/server/src/menu.ts). |
| Scout | `GET /v1/regions/:id/restaurants` joins the public venue, district cell, market, service status and staff. Each staff entry contains only `name`, `roleId` and `npc`. `POST /v1/restaurants/:id/apply` takes `roleId` and creates active employment. |
| Practice | `POST /v1/character/practice` takes `roleId` to list stations. Include `kind` to receive an example. For menu drills include `restaurantId`, `menuId`, `drinkId` and zero-based `phase`. Repeat the same fields with `example`, `started` and `inputs` to check the result without writing a live score. Reopen Training if the restaurant no longer serves that pairing. |
| Play | Send `task.claim` with the chosen task ID and `visual: true`. Submit `task.action` with the same task ID, zero-based phase, listed action and inputs. `task.release` takes the task ID. Check the claimant and current phase before accepting input. |
| Earn and spend | The final `task.action` acknowledgement returns growth. `POST /v1/character/specialize` takes node, perk and expected current level. Stale, mismatched and underspecified purchases reject before spending. |
| Activate | Send `task.perk` with shift ID, unique command ID, task ID and perk ID. Check the returned use count. Replaying a command returns its original receipt. |
| Guest care | Read `parties[].recovery`. The on-duty Manager sends `manager.recover` with `partyId` and `choice` of `apology`, `dish` or `comp`. Verify a single [recovery receipt](../apps/server/src/service-recovery.ts) after replay or restart. |
| Schedule | `PUT /v1/restaurants/:id/schedule` takes today, week and the complete date override map. Read the current day from the server. Only current and future dates are editable. |
| Extend | Add a mapping in `groups` and a paired entry in `abilities` in mastery.ts. Implement immediate checks in activate, completion in resolvePerk and financial changes in salesBonuses. Preserve identifiers and stored ranks. Update the UI hint and a test with both valid and rejected calls. |

Run `npm run build:server`, then `node --test tests/*.test.mjs`. The crew progression tests connect five clients over HTTP and WebSockets and test all seven perk pairs. The starting car, style shop, inventory and personal upkeep tests cover payment, ownership, scoring and calendar boundaries. [Roster tests](../tests/region-roster.test.mjs) check stable names, hires and privacy. [Visual ticket tests](../tests/visual-tasks.test.mjs) check all 89 mappings, handoffs, input limits and assistance.

Run `node tools/three/career.mjs --test --render` with a staged and imported Godot project. It uses an isolated database and preferences. Review appearance, training, car, equipment, crew, district, schedule and ticket captures in `run/models`. Add `--graphics` to test live rendering and persistence or `--graphics --4k` to test 4K output and pointer alignment. For the six menu stations, run `node tools/three/menu-fixture.mjs --render` with `GODOT` pointing to the executable. This test edits the restaurant menu, checks the pictured items, exercises all six drills and verifies that the worker received no pay or XP. The additional mechanics in [the drills](design/DRILLS.md), recurring invitations, automatic reconnection and large-scale hosting remain future work.
