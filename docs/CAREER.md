# Career implementation and test guide

Career is the only player flow. The shared world owns the addresses, competing restaurants and available guests. Each service is a separate live shift with ten working seats and two visiting seats. The game can run on one computer. A group on different computers needs one common server. An invite code only works in the world that issued it.

Use [the regional campaign](design/CAMPAIGN.md) to trace how a station task changes the next contested arrival. [Restaurant flow](design/RESTAURANT_FLOW.md) proposes how to connect the roles more closely. A visitor today joins an open restaurant in their region of employment. The travel timer in C04 is a design experiment.

## Account and save rules

A new account receives $5,000. **Play** opens creation on the first run and [Your characters](../artwork/review/career-characters.png) on return. Switch from home through Settings, after leaving any live shift. Each worker keeps their own appearance, equipment, vehicles, XP, job and property. Every personal purchase, monthly item bill and paycheck changes the account balance. A new character can spend prior earnings. Adding a worker never grants another starting balance. Restaurant funds belong to the business.

**Character creation costs $1,000 per new worker**, including the first. The creator shows your budget after that fee. Confirming **Create character** charges the fee, commute and purchases together. Canceling or failing checkout costs nothing. Editing an existing character or restarting that character’s career carries no creation fee.

Name the character on **Review**. Changes stay on the client through skills, commute and shopping. The amount shown while shopping is a projection. **Create character · Save & continue** submits all choices together. Later customization has its own Save. Rejecting any item, name, draft revision or final appearance rolls back the transaction. A rejected draft stays editable. Leaving without saving restores the prior server state. Display and [sound](../artwork/review/career-sound.png) preferences save separately on the device. F8 mutes only the game.

## Graphics and display

Open **Options** on the title screen, **Graphics** in the creator or **Settings → Graphics & display** from home. Rotate the preview to see whether a chair casts a shadow across the boards. In the creator the current outfit stays visible. Adjustments apply immediately and persist in `user://display.cfg` independently of the career database.

| Preset | Render scale | MSAA | Directional shadow map | Point lights | Screen-space rays | Ambient occlusion | Surface detail |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Performance | 75% | Off | Off | Off | Off | Off | Original |
| Balanced | 100% | 2× | 1024 | On | Off | Off | Fine detail |
| High (default) | 100% | 4× | 4096 | With shadows | 12 steps | Subtle | Normal maps |
| Ultra | 150% | 4× | 8192 | With shadows | 28 steps | Deep | Parallax |

- **Display** controls window mode, resolution, frame limit and VSync. Windowed offers sizes that fit the desktop. Fullscreen and Windowed fullscreen follow the desktop. Existing Borderless profiles load as Windowed fullscreen.
- **Quality** controls the seven settings above. Changing any one updates the preset label. At 4K, Ultra renders the creator at 5760 × 3240 before downsampling. Each view is capped at 20 megapixels and 8192 pixels per axis. Lower render scale first if the GPU struggles.
- **Appearance** controls ink outlines, cel shading and rim light. These settings survive every preset. Reset affects only the visible tab. Quality returns to High, Appearance to fine ink, classic shading and soft rim light, and Display to a window with VSync and no additional frame cap. **Done** and Esc close the panel.

Up to four point lights use pendant positions where available, with overhead lighting for rooms without pendants. Sun and lamp shadows use shadow maps. Contact rays and ambient occlusion sample visible depth, so a hidden object or one outside the frame cannot contribute to these effects. The occlusion pass estimates the local surface angle to keep flat boards from shading themselves. Hardware ray tracing is outside this build.

**First person** in the Quality preview cycles through four fixed views. Compare **Original** to **Fine detail** for grain, brushed steel and fabric. **Normal maps** makes those textures respond to light. **Parallax** adds a shallow angle-dependent shift to floors and walls near the camera. Furniture retains normal maps. Geometry, interaction positions and collision stay unchanged. Old presets adopt their matching material setting. Previously customized setups start on Original. Use **Room overview** to check the isometric view again.

For the art build, `node tools/art/relief.mjs` bakes 12 floor maps and six reusable finish maps with the art dependencies installed. `node tools/three/stage.mjs` copies those maps with the shaders. Run `tools/three/check-relief.gd` in headless Godot to verify live switching. The graphics fixture also supports `-- --preview-only --review` in a disposable profile under `run/` to compare identical lighting and camera positions.

## Play a five-person opening

1. Open **Play.cmd** and select **Play** on the title screen. A fresh profile opens at character creation. A returning player selects a character or creates another. Repeat on this PC for another local profile in this world. Each active window has its own profile. The next window takes the first available slot. Closing the last window stops the process. The world and profiles persist in `data/career.sqlite`.
2. **Appearance** previews one category at a time on the live model at 150% head scale. Choose from two builds, 14 skin tones, 20 numbered faces and 24 free hair choices. Hair and casual clothes each have primary and secondary colors. Lock fields to preserve them during randomization. Use **Undo** or edit a row in **Review**. Enter the name on Review. Shopping follows skills. **Back to title** lets you discard unfinished changes or keep editing.
3. **Starting role** shows six jobs. Choose a role and compare three ways to play it. A path suggests two primary stats and one skill with dotted green outlines. You start with five unspent stat points and one unspent skill point. Allocate both budgets before choosing a commute. These edits stay in the draft until checkout. See [starting builds](#draft-a-starting-build).
4. **Choose your commute** compares six cars and a free used bike. In **Starting gear**, filter the [shop](#shop-and-daily-auction) by slot, stat or role. **Buy & equip** puts new gear on immediately. Review your outfit in **Inventory**, check **Upkeep** and confirm the draft with **Create character**.
5. One person selects **Create crew**, picks a home region, then clicks the invite code to copy it. The other four choose **Join crew** and enter it. Pick the same home region for local work and regular visits. A solo starter can use **Group up** at home later. Joining keeps each person's wallet, vehicle and gear separate.
6. On **World**, choose a region and open **Explore** or **District map**. Select a building to compare its staff and guest draw. The leader can select a listed home address and use **Explore this site** to buy a property. A furnished rural site costs at most $3,194 down. A financed purchase takes 20% rounded up to a cent. Only the owner signs for the balance. Confirm the address, then check opening days. A vacant plot needs a room before service.
7. In **Group up**, review the restaurant and select a duty. The [nine seats](../apps/server/src/crew.ts) include two each for Host / Busser, Server and Cook, plus one each for Chef, Dishwasher and Manager. **Ready** accepts a job for a teammate and holds one seat for ten minutes. The owner starts the shift. Each ready friend presses **Clock in**. Completing tasks for the chosen job earns [10% more character XP](#clock-in-bonus). Use the [first five minutes](#prepare-for-service) to [stock the kitchen](#prepare-for-service), equip gear and practice before guests arrive. A missing person never blocks the start. A player may clock out and return on a different free duty. **Change duty** releases a reservation. Leaving a group and quitting a job are separate operations.
8. Try an owner cooking, a Server taking orders, a Host handling arrivals, a Chef plating a course and a Manager managing pressure. The owner uses a regular Cook seat. Borrowing, calendar and property controls stay with the titleholder when anyone changes jobs. The owner can enable NPC cover for vacancies. In a two-seat role with one human, the NPC partner waits 15 seconds before taking an unclaimed task.
9. The queue shows your duty’s work, your claims and calls you spotted. **Cover** adds open jobs from other stations. Select a ticket, spill or dirty rack to preview it. **Start activity** or **Start cover** claims it. **Return ticket** or **Esc** hands work back. While grilling, **Esc** [leaves your pan cooking](#cook-several-orders-at-once).

The local kit uses a private loopback server. To play across computers, use the separate server described in [operations](OPERATIONS.md). Configure every client with the same server origin in a one-line `world.cfg` beside Play.cmd, for example `https://play.example.org`. The launcher uses regular accounts for that world. Removing the file restores the local profile launcher. Use an operator-provided origin with HTTPS and WebSocket support for remote use. No public service is provisioned by the kit.

## Scout a district

Open **World** from home. Choose a country and region, then **Explore** followed by the region name, or **District map**. Both open the same neighborhood. On the first home selection, **District map** permits scouting before **Settle in** commits the region. A green light marks an open restaurant. A teal flag marks a player property. Select the building at the address to inspect it. A home address marked for sale leads to a property quote for a player without a restaurant. Previewing never reserves it.

**Compare two sites.** Drag to pan the 12 × 9 km district. Zoom in and switch from **Streets** to **Traffic**, **Competition** or **Expenses**. Blue marks the low end and red the high end. Look for busy streets where competing restaurants leave room for new customers. Nearby, well-rated restaurants exert more influence. The map assumes all houses are trading. Live service uses the houses open for that wave.

**Listings.** Rank unoccupied addresses with a stable seed for the region and Monday’s date. Offer up to one fifth of total capacity, rounded up. A purchase frees the next candidate to appear. At midnight each Monday in New York, refresh the list. Recheck eligibility at preview and purchase. Keep all existing addresses fixed.

**Read the listing.** A vacant listing shows its asking price and a lot score out of 100 for street appeal, traffic, supplies and expenses. At a restaurant, **Est. buyout** compares the business in dollars. Land, buildings, equipment, furnishings, inventory, guest ratings and recent sales all count. This estimate is for comparison only. **Menu price** estimates one main and a drink before tips.

**Staff** lists jobs. A player house marks the owner alongside their profession and lists active hires. Each NPC house starts with a named Manager, Cook and Server. Its concept and floor area determine additional roles. A human hire replaces a generated employee in the matching role where possible. Quitting restores the original staff when no other hire fills that job. Clocking out or temporarily covering a different duty leaves the public job unchanged. Open **Group up** for reservations and use the shift itself to check live duty coverage.

An unemployed worker can select **Choose a job**, pick an open position and accept it immediately. Joining a different employer first requires quitting the current one. A worker can **Clock in** at their own workplace. An owner opens **My restaurant**. **Visit as guest** requires a serving venue. Joining a visit and paying for pressure are separate actions. See [the visitor rules](design/SERVICE.md#s11--purchase-a-rival-challenge--career).

## Prepare for service

Start a new shift with five minutes of crew prep. Clock in, equip gear and use **Training** while the dining room is closed to guests. If you open at 6 PM, guests can enter at 6:05 PM. Live service continues until [closing](#clear-the-kitchen-and-clock-out).

**Watch the line.** The first two diners [wait outside](../artwork/review/career-opening-line.png). Three more arrive at minute three. The first group can [enter at minute five](../artwork/review/career-opening-admission.png). The second follows at least ten seconds later. Each needs a suitable table, available food and sufficient regional demand. Pausing entry delays admission. A group moves on a minute after its turn. Locking the door or declaring a training-only shift clears the line.

**NPC employment.** Each [NPC shop](../artwork/review/career-district-details.png) posts one or two jobs from Server, Host / Busser, Cook and Dishwasher. Hiring takes the posting and quitting reopens it. Employees can cover any ticket. Earn 200 role XP on real matching tickets while clocked in to that job here and average at least 80% quality on the latest ten, or all if fewer. A promotion permanently unlocks other available employee duties here, including Chef and Manager. Quitting and returning keeps your record. Another NPC employer keeps its own. These restrictions never apply to a player-owned house.

**Hourly pay.** Check the rate beside a role before clocking in. The owner opens **My restaurant → Edit wages**, changes one or more rates and selects **Save wages**. Each must be $10–$75 per hour, in cents. Staff can view rates. Opening a shift locks the rates through closing.

| Role | Starting wage per hour |
| --- | ---: |
| Server | $15 plus tips |
| Host / Busser | $30 |
| Cook | $34 |
| Dishwasher | $34 |
| Manager | $38 |
| Chef | $40 |

**Clock out to collect.** Your chosen duty sets your rate, including prep, practice and closing. The owner earns the same rate as anyone else on that duty. Helping with a different task keeps the current rate. Changing your duty starts a new interval. Twenty minutes as Server and thirty as Cook pay $22 plus confirmed tips. A tip that arrives after clock-out goes straight to your shared wallet. See [payroll and NPC coverage](ECONOMY.md#hourly-pay).

**Staffing.** NPC restaurants fill vacant stations. A player owner can change the house policy at duty selection or during prep under Shift plan. Skills run from level 1 to 5. Higher skill shortens work, anticipates deadlines and improves quality up to 92%. Cooks watch one burner each, two at level 3 or above. An NPC restaurant's permanent line adds one per cook, subject to installed capacity. A cook can prep between turns and must return to the appliance as the next turn approaches. Replacing the worker preserves the pan, portion and heat clock.

**Floor coverage.** Workers walk to the relevant table, equipment or cleaning site before starting work. Ordinary tables and visiting players use the same recipe clocks. A human sharing a station gets 15 seconds on new and released work. The assigned server gets first chance to greet for 60 seconds. The person who actually greeted the table gets first chance at the next order. Hot pickups call for help sooner. An NPC manager can cover one delayed job at a time, one skill level below their usual level, without joining the server rotation or taking claimed work.

**Covering for another job.** Anyone can step in. Physical and Mental Health costs follow the task. Seating is light. A restroom scrub consumes both reserves and leaves your hands dirty. Stamina and Dexterity reduce the effort, including bonuses on your equipment. If you have a round of drinks to carry, a coworker who just finished seating can often afford the detour. Wash before returning to food service.

**Take a break.** Walk at normal speed or stand still to recover Physical Health. Mental Health starts recovering after five seconds without exertion. If either reaches zero, your unfinished tickets go back to the crew and your hot pans keep cooking. Stand still for five minutes in the walk-in or on the pad by the dumpster. You can look around. Moving or clocking out restarts the countdown. Both reserves refill when the break ends.

**Handoffs.** A player can take over while a coworker is preparing a ticket. Once loaded, the tray stays with its carrier. Clocking in replaces an idle worker first. A blocked runner tries to reach the party for 40 seconds, then carries the tray back to the original counter. The order stays unserved and can be picked up again. Test these cases with `node --test tests/npc-delivery.test.mjs` after the server build.

**Idle venues.** A restaurant begins its full booking on first clock-in. An employee joining a shift already in play shares its clock. Walk-in visits to an idle NPC shop begin seated service for the visitor. Deliberate final clock-out or departure returns an NPC venue to estimated traffic. A dropped connection has a 90-second grace period. Player restaurants keep their booked schedule.

**Opening supplies.** Before the first shift the owner can buy a sign, display, fleet vehicle or cleaning equipment instantly in **My restaurant → Opening supplies**. Once shifts begin, the clocked-in owner or on-duty Manager orders through **Computer**. The restaurant pays at purchase and upkeep starts then. After one hour, select **Set active** on the item in storage to replace the current one.

**Kitchen stock.** Food is a separate order from Career or the menu editor. The owner, a hired Chef even off duty or someone clocked in as Chef can mix **Ready portions**, **Whole cuts** and [ingredients](../artwork/review/career-stock-ingredients.png). Each raw pack or whole cut counts as five toward the 500-portion limit. Whole cuts save 20% and need prep. Reserve one cut per plate.

**Open a stocked room.** **Fill cart for opening** suggests 25 ready portions in five packs of five. Each enabled main gets at least one pack. The forecast distributes the rest. Edit the quantities and select **Place order**. Watch the drawer during service. When every main is sold out, new parties stop entering. Existing tables keep their reserved cuts.

**Seat at the crew’s pace.** The owner or on-duty Manager can change [seating](../artwork/review/career-stock-pace.png) during prep or service. Open accepts up to eight parties where tables fit. Limit to 3 admits the next group when fewer than three tables are busy. Pause seating lets the team finish current guests. All three apply to regional customers and players. Expenses continue, and competing houses can take the next arrival.

**Choose the last seating.** In [Shift plan](../artwork/review/career-stock-shift-plan.png), the working owner or Manager can stop arrivals by locking the door. On scheduled shifts of an hour or longer, seating ends 30 minutes before closing. The team can stop two or five minutes earlier. Compare sales against estimated costs, service result before debt payment and closing cash. The estimate can lag up to five seconds. Business decisions affect the restaurant’s treasury. Only work at the six stations earns job XP.

**Watch the grill.** After three minutes of service and at least three grill tickets, compare available mains with the last ten minutes of grill orders or the shorter elapsed service time. Warn leads if projected supply runs out over three minutes before close. The estimate ignores future deliveries and unsliced cuts. With five or fewer unreserved mains, warn all employees. Check the next delivery, prep whole cuts or slow seating.

**Portion meat.** During prep or open service, any employee can select **Prep ahead → Portion meat**. Choose a whole package. Starting with the leftmost guide, swipe all the way across the piece at each highlight. Center the cuts for five equal portions. Cut just left of the first guide to make a thinner first piece and a thicker second one. The fourth valid swipe [stocks the drawer](ACTIVITIES.md#portion-meat) automatically and gives you 10 XP toward the Cook’s Mise en Place tree plus character XP based on quality. Ready meat loses 15% of its quality over seven days, then fades quickly over two more days. Whole packages age half as fast and carry their age into the drawer.

**Prep ingredients.** Use **Prep ahead → Ingredients** to turn one raw pack into three to five portions. Swipe each of the three guides from end to end. At 85 quality you get five portions and save 20% over prepped trays. Four portions at 65 quality break even. A lower passing score gives three. A rejected swipe leaves the pack intact. [Check the board and grading rules](ACTIVITIES.md#prep-ingredients).

| Ingredient | Pack | Ready portion | Quality window · discarded at |
| --- | ---: | ---: | ---: |
| Tomato | $1.00 | $0.25 | 5 days · day 6 |
| Basil | $0.60 | $0.15 | 3 days · day 4 |
| Onion | $1.20 | $0.30 | 7 days · day 9 |
| Cheese | $1.80 | $0.45 | 10 days · day 12 |

**Time the prep.** These timings are game balance values. All stock ages from scheduled delivery, even offline. Whole packs age half as fast. Slice only what you expect to use. Older ingredients reduce the guest’s food score. The [stock screen](../artwork/review/career-stock-ingredients-tracking.png) shows the next quantity to expire and time remaining. The kitchen uses the earliest expiration first. Prep basil close to the rush. If one of two plates is missing basil, the kitchen asks for basil only. Missing ingredients use normal made-to-order supplies. A fully stocked course skips the prep board.

**Plan the next shift.** The first order arrives immediately with free shipping. Later, choose Standard for free in 24 hours, Express for $15 in four hours or Rush for $35 in one hour. The clock runs even when everyone logs out. Keep enough for the next rush. Only unexpired stock carries over and only NPC restaurants get a daily refill. [Check quantities, delivery and costs](ACTIVITIES.md#order-kitchen-stock).

**Training-only shift.** Once per restaurant per calendar month, the titleholder working any duty or a clocked-in Manager can keep a one-hour booking closed for training. During prep choose **Training only…** and then **Confirm training** before the countdown ends. The month follows the shift’s scheduled start in New York time, even when the restaurant’s local date differs. A booking longer than one hour can use its regular prep but cannot become training-only.

**What the crew trades.** Equip gear and practice for the full booked hour. No NPC diners or player guests enter, so there are no live tickets, sales, tips or loot. Drills stay free and the first successful exercise can refill [rested XP](#rested-xp) for a later shift. The restaurant pays $77.50 in hourly overhead plus the wages of players on duty. NPC staffing costs stop for closed training. A short practice during prep or public service leaves the monthly training-only option available.

## Local service hours

Check the local forecast at clock-in. **Busy**, **Very busy** and **Busiest** rank the restaurant’s three meal periods. A residential breakfast spot, an office deli and a high-priced grill can peak at different times. Location, concept and menu prices all matter. **Service Standards** at clock-in and **Guide** on the floor show when to greet, serve, check back and clear. The clock keeps running while you read.

| Effect | Off hours | Breakfast, lunch or dinner rush |
| --- | --- | --- |
| Local arrival | Outside the three meal periods | 07:00–10:00, 11:00–14:00 or 17:00–20:00 |
| Regional draw | Every 12 seconds | Every 6 seconds, subject to venue capacity and spacing |
| Five-minute NPC pool | 24 plus 60% of demand rounded down | Regular pool × 1.35, rounded |
| Correct, on-time visual table step | +2 score up to 100 | Normal score |
| Base sales per served guest | Normal check | +5% |
| Reputation change | 5% of an improvement, 15% of a decline | 3⅓% of an improvement, 10% of a decline |

The entire district competes for one finite pool. Draws can fail when tables are full or a party is too large. Rating gains and losses carry 1.5 times as much weight outside the three rushes. A poor review still costs three times as much as an equally good review earns in either period.

A party seated at 16:59 keeps focused service through all courses, including orders added after 17:00. Guests arriving at 17:00 get dinner terms. The server records arrival time. At settlement, if 2 of 8 served guests arrived during dinner, $100 of base sales earns a $1.25 premium. Add-ons, tips and special bonuses do not receive that premium. No extra charges go to a visiting player. Extra orders keep their usual two-minute response allowance. Dish and spill cleaning remain untimed.

The server uses [each hub’s time zone](../apps/server/src/regional-time.ts), including daylight saving changes. A shift still lasts the real hours selected. Opening days, unattended coverage, weekly listings, month-end statements and the 12-month failure rule keep the shared New York calendar.

## Design the restaurant

**Furnished properties.** Concept and style choose one of [six interiors](../apps/server/src/room-plans.ts). A breakfast counter puts drinks by the entrance. A bakery keeps its coffee bar at the back. A supper club separates two dining alcoves from the central aisle. The bistro, coastal dining room and lunch bar have their own seating and kitchen routes. Every plan fits eight tables and 32 seats into 12 × 8 m, with space to combine tables for up to 16 guests. The host stand, service doors, restroom and cleaning dock stay in familiar positions.

The district values each NPC restaurant’s actual furnishings and finishes before the first visit. An older NPC room with the original layout can update between shifts. The update preserves furniture wear and IDs. Player buildings and custom floors keep their layouts.

The owner opens **My restaurant**. A friend on Manager duty can handle service while the owner cooks. Construction rights and loan controls stay with the owner. Each successful edit affects the restaurant treasury. Dragging a preview costs nothing. Releasing a valid placement commits the edit. **Esc** or right-click cancels a preview.

1. On vacant land use **Build first room** to choose a size. The smallest is 4 × 4 m, or 64 half-metre cells at $18 each. Select a red obstacle to see the clearance price. Click the quoted option to pay.
2. Drag a mint edge or its arrow east or south to add up to 6 m in half-metre steps. Check added area and cost before releasing. A blocked preview names the obstacle, bay or property limit. Keep both approaches to the automatic connecting door clear.
3. **Focus restaurant** brings the interior closer. Use the wheel to zoom, middle-drag to pan, **Q / E** to rotate, and **Home** or **Fit** to reframe the property. **Anchors** toggles the attachment markers. During service, **Home** frames the restaurant itself. Zoom out to see passing cars, city pedestrians or grazing cattle. The mint dashed boundary marks the buildable parcel. Scenery outside it is decorative.
4. Choose **Floors** and drag a rectangle. Choose **Walls** and draw along a grid line. An opening tool places one door, arch or window per click. Only changed tiles and wall segments count toward the price. Painting across a protected doorway fails as one transaction.
5. Search **Build & furnish** by name, category or tier. Click an item and then a location, or drag the card onto the floor. **R** turns the preview. The footprint turns red on a conflict. Click an installed piece for move, turn, repair when needed, or sale at the quoted refund. The kitchen count reflects working equipment. Choose **Patio** for outside items. Click for styles, or drag to place the base style.
6. Click a parking space and choose **Standard** for $48 or **Accessible** for $85. Changing the designation costs the new marking price. **Remove bay** frees the land without a refund and clears any older fittings together. Move the vehicle home first if the space is occupied.

**Acceptance check.** Start with a 24 × 16 building. Drag east by 1.5 m. The preview adds 48 cells, or 12 m², for $864. Release and check for the new connection. Drag south across a marked bay. Verify the blocked preview, unchanged treasury and original footprint. Run `node tools/three/try-restaurant.mjs --test --design --render` in a staged source checkout for this check and catalog placement.

## Play or return a ticket

**Try a station on shift.** Clock in and open **Training**. Browsing takes no space. Complete or hand off claimed jobs and finish cooking any active pans first. Your first drill reserves the smallest available table and blocks live claims until you leave Training. If every table is busy, try again after a guest leaves. Training is free. Your first successful exercise each shift refills your [rested XP](#rested-xp) to 1,000. The shift keeps running, so leave Training when you finish to let the host seat guests.

1. Walk with **WASD** and look around with the mouse. Aim at a table or station. Press **E** to open its menu, use the **arrow keys** to move, then press **E** again to choose. You can also click. With one option, just tap **E** twice. **Esc** backs out or opens **Shift** with **Settings**. Closing the menu returns you to mouse look. Use **C** for your character and **N** for notes. You can wash hands at the dish pit or restroom sink during prep and service. Stay put for five seconds to finish.
2. Choose **Start activity** or **Start cover** to take the ticket. If you already hold the claim, choose **Resume**. You can work one activity while other pans cook, up to the number of working burners installed in the restaurant. An attended pan occupies both the activity and a burner. A coworker who wins the claim race gets the job. The shift continues while the game is open.
3. A ticket usually has one to three steps. **Controlled** is the default. **Risky** lowers the base score, can cause incidents and forfeits a paid defense. Most misses advance the ticket. Stubborn stains and mis-sorted loads need another try.
4. If work is already waiting, the next dish load, conversation at that table or matching prep, plating or pour job can start automatically. The final result waits for you. Click **Continue** or press **E** or **Enter** after any guest reaction or correction. At the grill this returns you to any remaining orders.
5. **Return ticket** or **Esc** releases unfinished work. During a live sear, Esc steps away and leaves the pan cooking. The ticket keeps completed steps, scores, dishwashing progress and the original deadline. The next worker brings their own assistance and restarts the unfinished step’s clock. An NPC can finish available work. Only a human finisher earns the ticket’s XP.

The 78 activities use 16 minigames. Cook and Chef share **Prep the order**. Each live activity still trains its own primary. See [the input and scoring contract](ACTIVITIES.md) for server fields and validation.

| Duty | Game | What to do |
| --- | --- | --- |
| Host / Busser | Find a table | Choose an available table that fits the party. For larger groups, check which nearby tables can be combined. |
| Host / Busser | Clear the table | Bus the dishes still on the table, wipe the settings and return the tub to the dish pit. |
| Host / Busser | Refill dispensers | Approach the restroom to open its doors. A **Refill** sign means the reserve is in use. Match the soap, towels and paper at the sink. Anyone can cover a refill or clean the sink. Wash hands after cleaning. |
| Server | Take the order | Greet guests as soon as they sit. They spend 1–2 minutes reading from the time they sit down. Come back for the drink order when menus go down. Remember each fading request and any changes. Click Laugh or press Space on a joke. |
| Server | Load the tray | Balance plates and any deferred drink around the center. Serve the matching seats. |
| Server | Bar · mix drinks | Hold the soda tap or the correct bottle. Release inside the green band. Each recipe takes one to three pours at different rates. |
| Cook and Chef | Prep the order | Swipe along the marked cut on each missing ingredient in recipe order. A clean cut crosses at least 80% of the guide. |
| Cook | Work the grill | Start once, drag around the cut to 90° and click **Flip now** at the requested finish. Check with **F**. Baste or finish onions as needed. |
| Chef | Plate the order | Match the reference picture. Place the prepared main, requested side and finish. Check the table before releasing the tray. |
| Dishwasher | Wash dishes | Hold left to sponge or right to scour. Move off dark spots and back for another pass. Release both buttons to rinse. Rewash any marks left behind. |
| Dishwasher | Wash a rack | Wash tableware one piece at a time. Carry the clean stack to the pass and drag each piece into its matching rack. |
| Dishwasher | Sort waste | Sort the items at the can. Pick up the tied bag and choose **Take out trash** at an exterior door. |
| Dishwasher | Mop a spill | Bring the mop bucket from the cleaning station, cover every wet patch and return the bucket. |
| Dishwasher | Service equipment | Fit the replacement part, drag the pointer into the green sector and release. Clean the washer filter when the warning appears. |
| Manager | Lineup drill | Match the radio request to the coworker who can handle it. Use Call for help on a live ticket to ask for cover. |
| Manager | Direct the rush | Select the three most urgent stations in order of time left. |

**Lineup drill** scores the Manager’s choice. Use **Call for help** on an actual ticket to request cover. Making a purchase or signing for a property uses the restaurant and financing controls directly.

**My scores.** Compare your latest match with your score after stats, skills, equipment and delays. Server and Host work groups your actions by guest visit. Cook sees a separate plate or ticket. Each Chef plate combines that plate’s cooking mean and the plating mean for this course, 50% each. Other work groups by ticket. The private panel keeps the latest 24 groups and the shift average. It shows completed actions only. A missed cue stays hidden.

**Handoff test.** Have a Server start **Load the tray** and finish the first step. Return the ticket. Have a Cook cover it before an NPC takes it. Verify that the Cook starts on step two with the original due time and first score. Reject the Server's late input. Finish the last two steps. Only the Cook receives the ticket reward and practices the Server skill. The board stays idle until a player chooses more work.

## Draft a starting build

Each duty offers three paths. Dotted green outlines mark a path’s two recommended stats and one recommended skill. Every role uses [the same five stats](#how-the-five-stats-help), each starting at 5. All five stat points and the one skill point stay available until you spend them.

In each pair, the first stat is **linked** to the path. Learning a perk in that path makes your investment in the linked stat especially valuable on matching jobs. The second is another useful choice. Fundamentals has its own link for each role.

| Duty | Fundamentals stat | First path | Second path | Third path |
| --- | --- | --- | --- | --- |
| Host / Busser | Luck | **Doorcraft** · Charisma / Intellect<br>Welcome guests and find the right table for each group. | **Dining Room** · Stamina / Dexterity<br>Clear and reset tables so the next group can sit down sooner. | **Service Support** · Luck / Charisma<br>Help the floor team handle long waits and impatient guests. |
| Server | Luck | **Drinks** · Dexterity / Intellect<br>Keep track of drink orders and pour the right drink for each guest. | **Menu Fluency** · Intellect / Charisma<br>Know the menu and help guests find a meal they’ll enjoy. | **Service Recovery** · Charisma / Luck<br>Spot unhappy guests and smooth things over when an order goes wrong. |
| Cook | Intellect | **Station Timing** · Dexterity / Luck<br>Juggle several pans and pull each dish off the heat at the right time. | **Mise en Place** · Intellect / Dexterity<br>Get ingredients ready in the right order so the line can keep moving. | **Rush Tempo** · Stamina / Dexterity<br>Keep turning out good food when orders come in faster than usual. |
| Dishwasher | Luck | **Rack Flow** · Stamina / Dexterity<br>Keep clean plates coming when the dirty dishes pile up. | **Chemistry** · Dexterity / Intellect<br>Take care of stubborn messes, from stained plates to spills. | **Reliability** · Luck / Stamina<br>Keep the dish station running when equipment breaks or work backs up. |
| Chef | Intellect | **Cuisine** · Dexterity / Intellect<br>Keep dishes consistent from prep to the final check at the counter. | **Expo** · Intellect / Luck<br>Coordinate orders so the whole table gets its food together. | **Kitchen Leadership** · Charisma / Stamina<br>Guide the cooks through a rush and help the team recover from mistakes. |
| Manager | Intellect | **Flow Control** · Intellect / Charisma<br>Keep service moving by sending help to the busiest stations. | **People Ops** · Charisma / Stamina<br>Help teammates work together and take over when someone needs a break. | **Compliance** · Luck / Intellect<br>Stay calm during incidents and keep the crew on top of safety checks. |

The [training screen](../apps/client-godot/scripts/training.gd) keeps your manual choices if you select the same path again. Choosing a different path clears both allocations. You can work any duty later. Only the restaurant’s titleholder can borrow or build.

1. **Stats** explains each stat’s benefit and which other roles rely on it. Point to a stat or focus it with the keyboard. Use **+** to spend a point and **−** to take it back. A stat can reach 10. **Reset** refunds this page’s stat points and keeps your skill choice. See [a Dishwasher who chose Stamina and Dexterity](../artwork/review/career-dish-example.png).
2. **Skills** starts with no selection. Choose one of four rows to spend the point on a rank-one passive. Pick a different row to move the point. **Reset** refunds the skill point and keeps your stats. **Other roles** lets you browse other duties without spending anything. The skill you select determines your initial class. The shop opens on **All**. Your stat allocation stays intact.
3. **Next → First car** keeps the five stat points and one skill choice in the local draft. You pay for the car and gear only when you confirm the character at checkout.

### How the five stats help

All six roles use the same stats. Your stats stay with you when you switch jobs. If you plan to cover another station, look for a stat both jobs rely on.

| Stat | What it helps with | Where it helps most |
| --- | --- | --- |
| Stamina | Carrying loads and keeping up with physically demanding work | Dishwasher, Cook and Host / Busser |
| Intellect | Remembering details, planning and solving problems | Chef, Manager and Server |
| Dexterity | Working quickly and accurately with your hands | Cook and Dishwasher |
| Charisma | Helping guests feel welcome and working with a team | Host / Busser, Manager and Server |
| Luck | A chance to halve the penalty for a minigame mistake | Every role, both on shift and in practice |

**Choose how you want to play.** On the dish station, try Rack Flow to keep clean plates moving, Chemistry to tackle stubborn messes, or Reliability to keep the station running through breakdowns. If you also want to cook, Dexterity helps at both stations. Choose Deep Scrub to clean a wider strip with each pass of the sponge, or Pan Sense under Cook if you'd prefer an early warning while food browns.

**Build on a skill.** A Server can choose Steady Pour to release a little early or late and still pour the right amount. Finish five table drink orders to earn 100 Drinks XP. Put the resulting point into Steady Pour for rank two or spend it on a linked perk. At 200 Drinks XP you can reach rank three if both earned points went into Steady Pour. Work on a different skill earns XP there.

## Choose a car and gear

**Take the used bike** to keep $4,000 of a fresh account’s balance for gear or a restaurant down payment. Cycling costs 15 Physical Health at the start of each shift. The bike has no upkeep or commute XP bonus. You can buy a car later in the garage.

**Compare six offers.** The [starter lineup](../apps/server/src/starting-car.ts) includes both budget cars, two of three midrange cars and two of seven premium cars. A new account can buy the city car or take the bike. A server seed keeps the choices stable across reloads. Recheck the offer and the shared balance at checkout.

| Car | Price | Age | Monthly upkeep | First-hour XP |
| --- | --- | --- | --- | --- |
| Puddlejumper city car | $4,000 | 25 yr | $437.50 | +3% |
| Boardwalk surf wagon | $5,000 | 19 yr | $281.50 | +6% |
| Highpass trail SUV | $6,400 | 14 yr | $179 | +8% |
| Stardust finned cruiser | $8,000 | 11 yr | $129.50 | +8% |
| Comet electric fastback | $9,700 | 9 yr | $101.50 | +9% |
| Redline muscle coupe | $13,500 | 8 yr | $89 | +9% |
| Nightshift street coupe | $16,500 | 7 yr | $77.50 | +9% |
| Switchback rally hatch | $19,500 | 6 yr | $67 | +8% |
| Riviera open speedster | $23,000 | 5 yr | $57.50 | +9% |
| Meridian grand tourer | $30,000 | 4 yr | $49 | +10% |
| Vesper wedge supercar | $65,000 | 2 yr | $35 | +10% |
| Zenith track special | $105,000 | New | $25 | +11% |

**Compare total cost.** A first character with the Puddlejumper starts with $0 left. A new character needs $6,000 in the shared account to cover the fee and Boardwalk. The wagon saves $156 a month. After seven full months, purchase plus upkeep comes to $7,062.50 for the city car and $6,970.50 for the wagon.

**Upkeep.** Age measures condition at purchase. A car aged *y* years costs `$25 + $4 × y + $0.50 × y²` each month. Use the quoted rate for the life of the purchase, including earlier purchases on their original terms. At month-end, prorate each car’s bill for time owned, including time parked.

**Commute XP.** Your first clock-in locks in the selected car’s displayed percentage for one hour. It applies to ordinary personal ticket XP. The server carries fractions between tasks and adds the rested bonus separately. Reconnecting, switching duties or selecting a different car leaves this hour’s rate and end time unchanged.

**Fleet deliveries.** Dispatch the restaurant’s active fleet vehicle. Function determines eligible routes and travel time. The restaurant collects the full quote when the vehicle returns. Personal cars earn commute XP only.

### Personal equipment

**Work gear.** The [catalog](../packages/game-data/core/role-equipment.json) contains six regular personal items, 39 base restaurant supplies, 28 limited personal editions and seven Epic house tools. Check your [equipped slots](../artwork/review/career-gear-slots.png) for the duty you plan to work. Save a shirt, pen, shoes and emblem per duty. Ordinary notes share a slot with the shirt or pen where indicated. The house also lends one item. When covering a different job, you keep your outfit and the ticket’s [stat weights](#stat-weights-by-duty) determine how much it helps.

Green gear adds 0.32 to the named stat. Blue gear adds 0.4, 0.52 or 0.64. For example, the Balanced Service Pen raises Intellect from 6 to 6.32 while equipped. Borrowed tools apply only to the tasks listed on the item. A High Tide Sprayer helps you wash dishes even when clocked in as a Server. Putting clean dishes away gets no sprayer bonus.

### Shift loot

**Guaranteed discount.** Perform one scored step as an employee, including cover. A player’s missed attempt counts. An abandoned pan or automatic burn alone does not qualify. Practice, rehearsals, guests and idle clock-ins do not qualify. Each qualifying shift gives one [random shop discount](../artwork/review/career-recap.png) on an eligible item for the first duty worked. Green costs 35% less and blue costs 25% less. This offer is independent of the hourly rolls.

**Hourly opportunities.** Count the worker’s actual time on duty across visits to the same shift. Ignore breaks. Grant one additional [purchase option](../artwork/review/career-loot.png) per full hour. Allow one minute of leeway only at scheduled close so the crew can connect as the owner opens. A worker who leaves after 30 minutes and returns for 90 minutes gets three offers in all. A player who works only half an hour gets the guaranteed discount.

**Performance.** If at least half your steps were on Server duty, each full **$1 in tips** earns one point in the first hour, up to 100. After an hour, use average tips per hour, including partial hours. For example, $135 in 90 minutes scores 90. Other jobs use average step quality, rounded down and including misses. Clock-out or settlement locks the offer. Later tips still reach your wallet.

One whole point over 85 gives one percentage point of Epic probability. Each whole point over 95 also gives one percentage point of Legendary probability. A single 0–99 roll allocates orange, then purple, then blue. These outcomes are mutually exclusive. Each hourly blue is 25% off. Green never appears in an hourly slot.

**Target a collection.** Your first qualifying duty determines which personal Epic pieces and Legendary shoes can appear in [hourly offers](../artwork/review/career-gear-set-loot.png). Manager draws from two collections. Each other duty has one. If every item of that rarity for the duty is at the 999-copy limit, the offer can draw from another collection. You can wear the reward on any duty from level 1.

| Performance score | Blue · Rare | Purple · Epic | Orange · Legendary |
| ---: | ---: | ---: | ---: |
| 85 or less | 100% | 0% | 0% |
| 90 | 95% | 5% | 0% |
| 95 | 90% | 10% | 0% |
| 98 | 84% | 13% | 3% |
| 100 | 80% | 15% | 5% |

**Who gets the tip.** The teammate who finishes taking the opening drink order owns the tip for the whole visit. A teammate can greet, mix drinks, carry food or run the payment without taking that credit. If an NPC took the drink order, no player inherits the tip. Walkouts and the guest’s own account pay no player gratuity. One party gets one receipt even at joined tables.

**Table visits.** Each different employee who serves or checks on the guests at their table costs 1 satisfaction and 1 point of service evidence on first contact. Their return trips cost nothing. Seating at the host stand, pouring at the bar and loading at the pass are free of that penalty. A handoff can still be worth it when guests are waiting.

**Manager check-in.** After the drink order, approach the table and choose **Manager check-in** directly. Anyone except the tip recipient can do it, including someone who already helped. Once per party, this adds 5 satisfaction up to 100 and 5 points of service evidence. An ordinary **Check** reads the table and can answer a request. It leaves the check-in available.

**Tip amount.** Use the actual delivered bill for a menu-book visit. For a standard NPC party, the check in cents is party size × (1,700 + 11 × regional demand + menu price adjustment) plus successfully sold extras. Challenge fees are excluded. The percentage is five times (0.75 × service stars + 0.25 × food stars − 1), rounded to a whole number and bounded to 0–20%. Friends tip 30%. For two guests at demand 86, no price adjustment, an $8 extra and four stars each for food and service, the $60.92 check pays a $9.14 tip. Collect confirmed tips with hourly wages at clock-out. Later tips go straight to the account.

**Buy, pass or wait.** Decide independently on each offer. Buying debits the shared account and grants one item to this character. Passing costs nothing. Close the window to return via [Shift loot at home](../artwork/review/career-loot-home.png) until the next qualifying shift replaces the set. [Duplicates](../artwork/review/career-loot-spare.png) cost monthly upkeep per copy, even in storage. Equipping a spare cannot stack bonuses. The regular shop still enforces its ordinary stock limits. The underlying inventory supports 999 copies per item.

**Persistence.** Key each quote by shift, character and hour, with zero for the guaranteed discount. A logout or clock-out reveals the offers. A dropped connection defers delivery until a later clock-out or settlement. Resetting a career clears open offers. Read `lootOffers` in bootstrap. Send `POST /v1/character/loot` with `{id,action}` of `buy` or `pass`. A repeated decision returns the latest inventory and pending offers without a second debit. A conflicting decision or another character’s offer fails. Insufficient cash leaves the offer open.

### Shop and daily auction

**Shop** starts on **All**. Browse Shirt, Pants, Belt, Shoes, Jewelry, Grooming or Accessories. Pocket items are in Accessories. Stat and role filters help you find useful bonuses. Every role can browse the same personal items. At creation, buying a wearable replaces what you had in that slot. The previous item stays in **Inventory**. Misc items fill the first free space that fits. Overflow and consumables stay stored. After creation, **Buy** adds to **Inventory**. Choose **Equip** or **Unequip** there, then **Save gear**. The preview lets you try an item without wearing it. Click your balance to see monthly **Upkeep**, including stored items.

**Daily auction.** Open **Shop** off the clock on a saved character. One purple item is featured worldwide each day. Enter a sealed whole-dollar bid of at least ten times its catalog price. Each account can raise its bid. At New York midnight the ten highest eligible bids win one copy each. Earlier bids win ties. Winners pay what they bid. Funds stay available until settlement, so an empty wallet can cost you the item. Orange gear comes only from shift offers.

Use `GET /v1/character/world-shop` for the quote and `POST /v1/character/world-shop` with `{id,bidCents}` to bid. Resubmitting the same bid leaves it unchanged. Check with `node --test tests/world-shop.test.mjs` and a disposable `node tools/three/menu-fixture.mjs --gear --render` run.

### Meet the crew

Right-click a player on the floor or open [People](../artwork/review/career-social-people.png) and select them. [Examine](../artwork/review/career-social-examine.png) shows what they are wearing and borrowing. Select a piece and drag to rotate the [3D view](../artwork/review/career-social-piece.png). Personal storage and wallet balances stay private.

Use [Message](../artwork/review/career-social-chat.png) while both characters are present. Messages are private to those participants. Each viewer retains their latest 30 messages across conversations for the current shift. Each message can contain up to 240 characters. Closing the shift clears its history. Mute blocks messages in both directions between the two characters and persists across shifts. It leaves work and equipment inspections available.

### Limited editions

**Equip for the work you intend to do.** The tables show which duty earns each offer. Both bonuses follow the [actual task, including cover](../artwork/review/career-gear-cover.png), regardless of where you spent skill points. A Server wearing Hot Streak Sneakers gets +3 points on kitchen prep and +7 at the grill when both bonuses apply. A plate handling bonus can help with plating, delivery, clearing and washing.

**Spot a set.** See the [lineup](../artwork/review/career-rare-lineup.png) and [catalog](../artwork/review/career-rare-catalog.png). A personal shirt carries its own decorative pocket pen. Shoes and an emblem complete the personal trio. The owner or on-duty Manager buys the matching house tool through the [supply closet](../artwork/review/career-social-closet.png). A loan counts toward the pair while checked out. Returning it can break the pair. Two matching pieces show one cuff and all four show two. Two different pairs show a cuff from each set. On older saves, limited notebooks convert to shirts and limited pens convert to emblems. Ordinary pens remain separate.

**Epic sets.** Each purple piece adds 0.88 to one stat. Equip any two different pieces from the same set in the same outfit to activate both effects. A third or fourth piece adds its own stat bonus. The pair bonus applies once. [Check the set card](../artwork/review/career-gear-set.png) or [hover over the members](../artwork/review/career-gear-hover.png) to see which are equipped, owned or missing. Spares and pieces in another duty’s outfit never count toward the pair.

| Shift duty | Epic set | +3 points on | +2 points on |
| --- | --- | --- | --- |
| Manager | Rush Hour | Teamwork during rushes | Teamwork |
| Manager | Carbon Copy | Accounts and payments | Payments |
| Server | The Regular | Taking orders | Drink service |
| Dishwasher | High Tide | Cleaning | Dishwashing |
| Chef | Tasting Flight | Plate handling | Plating |
| Cook | On the Line | Kitchen work | Prep and cooking |
| Host / Busser | Gilt Welcome | Guest service | Seating |

**Epic list prices and stats**

| Set | Shirt with pen | Shoes | Emblem | Restaurant tool |
| --- | --- | --- | --- | --- |
| Rush Hour | Rush Hour Shirt · Intellect · $36 | Rush Hour Wingtips · Stamina · $73 | Rush Hour Token · Luck · $32 | Rush Hour Radio · Charisma · $155 |
| Carbon Copy | Carbon Copy Shirt · Intellect · $54 | Carbon Copy Brogues · Charisma · $87 | Carbon Copy Seal · Luck · $44 | Carbon Calculator · Intellect · $134 |
| The Regular | Regular’s Shirt · Charisma · $24 | Regular’s Low Tops · Dexterity · $48 | Regular’s First Tip · Luck · $18 | Regular’s Drink Pad · Intellect · $74 |
| High Tide | High Tide Shirt · Dexterity · $29 | High Tide Clogs · Stamina · $54 | High Tide Shell · Luck · $14 | High Tide Sprayer · Dexterity · $126 |
| Tasting Flight | Sampler’s Jacket · Intellect · $57 | Sampler’s Oxfords · Stamina · $91 | Sampler’s Medal · Charisma · $63 | Sampler’s Tweezers · Dexterity · $115 |
| On the Line | Line Cook’s Shirt · Dexterity · $45 | Line Cook’s High Tops · Stamina · $65 | Line Cook’s Matchbook · Luck · $26 | Line Cook’s Turner · Dexterity · $86 |
| Gilt Welcome | Gilt Welcome Shirt · Charisma · $38 | Gilt Welcome Slippers · Stamina · $57 | Gilt Welcome Charm · Luck · $30 | Gilt Seating Tablet · Charisma · $429 |

**Legendary items.** Each [orange item](../artwork/review/career-gear-legendary.png) works alone. Equip it for +1.2 in its listed stat and the two effects below.

| Shift duty | Legendary shoes | Stat | +4 points or recovery | +3 points on |
| --- | --- | --- | --- | --- |
| Manager | Lucky Laces · $142 | Luck | Recover up to 4 points on missed teamwork actions | Teamwork |
| Manager | Founder's Oxfords · $185 | Intellect | Payments | Accounts and payments |
| Server | Orbit Shoes · $49 | Dexterity | Drink service | Guest service |
| Dishwasher | Turbine Shoes · $123 | Dexterity | Cleaning | Plate handling |
| Chef | Lucky Penny Loafers · $164 | Luck | Plating | Plate handling |
| Cook | Hot Streak Sneakers · $27 | Luck | Grilling | Kitchen work |
| Host / Busser | Cloudstep Shoes · $65 | Stamina | Recover up to 4 points on late seating and table resets | Seating and table resets |

**Stacking.** Each effect checks its own condition. Two pairs can work together. The [server](../apps/server/src/gear-stats.ts) caps the combined score bonus at **+8 points per action**. Stat bonuses apply separately. Recovery can only restore the part of the loss that remains after skill effects. A late step or a miss still counts in the guest’s experience.

Use the exact `id` for ownership, models and thumbnails. The `artId` field names the fallback family. [Compile the catalog](../apps/server/src/work-gear.ts) before filtering it. Skip unowned `lootOnly` entries in normal shops and reject all direct purchase attempts there and in character drafts. The [inventory service](../apps/server/src/inventory-service.ts) charges the offered price once and keeps list-price upkeep. Read `edition.members` for the list and `edition.equippedByRole` for each outfit’s count. Use `edition.activeByRole` for activation. Read `edition` on a completed step for the actual score bonus.

**Supply closet.** Open **Closet** on shift. The owner or on-duty Manager buys each copy with restaurant funds. NPC houses initially stock ordinary loanable equipment. Epic tools require a house purchase. Player houses start empty. Choose a role, check stock and select **Equip** to borrow one item alongside your personal gear. Each copy has one holder. Borrowing another item returns the first. Return it manually or clock out. A borrowed consumable is spent on one matching action. The venue pays monthly prorated upkeep for stock, including borrowed tools. The worker pays none of it.

**Personal consumables.** Using a consumable moves the selected quantity from inventory into a queue for that duty. Each accepted matching action spends one use, oldest first. Wrong-duty actions, rejected inputs and repeated command IDs leave the queue unchanged.

**Worn items.** Clothing, belts, earrings, nose rings, bracelets, socks, cologne and hand care use dedicated slots. Equipping a new piece in the same slot replaces the old one. The basic outfit is free. Choose a $65 spill-resistant shirt for +0.32 Charisma and lower upkeep, or $78 cargo pants for +0.48 Stamina. Clothing colors are cosmetic.

**Misc.** Choose **Equip** to use the first free area of the 4 × 3 grid. Drag to rearrange or choose a spot. **Unequip** returns an item to Inventory and removes its benefit. A rejected placement leaves the original item in place. The [catalog](../apps/server/src/style-shop.ts) defines the bonuses.

| Item | Price | Width × height | Stat bonus while carried |
| --- | --- | --- | --- |
| Pocket crosswords | $22 | 1 × 2 | +0.4 Intellect |
| Service towel | $30 | 2 × 2 | +0.56 Dexterity |
| Pocket notebook | $42 | 2 × 2 | +0.56 Intellect |
| Lucky coin | $16 | 1 × 1 | +0.28 Luck |
| Pocket watch | $54 | 2 × 1 | +0.52 Intellect |

The towel and notebook fill two rows side by side. The watch fits on the last row, but the crosswords need two cells vertically. The pocket watch boosts Intellect. Set a shared alarm with the kitchen’s egg timer.

**Monthly bill.** At New York midnight on the first of each month, settle the previous month once. The wallet covers every personal item, including spares in storage. The monthly rate is 2% of list price for gear, clothes and accessories, 1% for the denim shirt and the agreed rate for each car. A $9 pen costs 18¢ for a full month or 9¢ for half a month. Use and storage cost the same.

**Proration.** For each item ID, add up the milliseconds each copy was owned during the month. Multiply this total by the monthly rate, divide by the actual month length in milliseconds and round once to cents. A consumed unit stops accruing when spent. An item acquired at midnight belongs to the new month. The [ownership tests](../tests/personal-proration.test.mjs) cover daylight saving changes and partial stacks. Earlier wardrobes and cars lacking a purchase time count as opening stock.

**Receipts.** Settle skipped months in order. Record the items, amount due, amount paid, shortfall and closing wallet. Collect only available cash and let the unpaid balance expire. Keep the restaurant treasury separate.

**Wallet test.** Start with $6,000 in the shared account. Create another character for $1,000. Buy the Puddlejumper, a $9 Server pen, the $95 overshirt and the $30 towel at the start of the month. Expect $866 left and $440.18 in monthly charges. Unequip the towel and keep it stored through the first close. With no other transactions the wallet is $425.82. Restart twice that day. Both the receipt and balance must stay unchanged.

## Character growth

| State | Rule |
| --- | --- |
| Primary action | [The action map](../apps/server/src/mastery.ts) assigns each of 78 activity IDs to exactly one of 24 primaries. Six duties each have four primaries. The Skills screen lists the qualifying activities below the selected node. |
| Credit | Finish a human ticket at a table for 20 action XP. House work gives 10. Partial steps, NPC actions, duplicate requests and deferred tickets give zero. The completing player earns the rank. |
| Skill rank | Each 100 XP earned on that skill grants one rank and one skill point for that skill alone. Surplus XP carries. The starter point buys one passive rank and grants zero XP. Four table drink orders and two house pour setups earn 100 Drinks XP. Work on other skills leaves that total unchanged. |
| Specialize | Spend one earned skill point to raise the starting passive or buy a linked perk in the same skill. Each passive or active perk caps at three ranks, including the starting rank. A linked perk needs at least one rank in its prerequisite. The six jobs have 168 passive nodes and 12 active abilities in total. During creation, choose one of four starting passives from any duty. |
| Class label | The role with most skill points invested wins. A tie for the lead gives All-rounder. Within the winning role a unique leading specialization supplies the subtitle. Fundamentals have no subtitle. Changing duty never changes the label by itself. |
| Live XP | Each completed live ticket also gives ordinary XP of at least 8, normally rounded quality divided by four, plus defense bonuses. The task's role levels every 500 XP to 50. Character levels every 1,000 XP to 100. The [clock-in bonus](#clock-in-bonus) advances your character only. |
| Personal pay | Clocked time at the posted hourly rate plus tips. Pay once at clock-out. A successful paid rivalry defense can add a separate bonus. Item upkeep settles at month-end. |

### Clock-in bonus

Choose your [job at clock-in](../artwork/review/career-stock-duty.png). Finish its tasks for 10% extra character XP. Your current duty determines the bonus, even if your class or original hire was different. Cover another job to earn regular XP there. Fractional XP carries across shifts. Two matching tasks worth 18 and 12 base XP earn one bonus XP on the first and two on the second.

Both **Prep ahead** activities count as Cook work. Each accepted batch gives character XP equal to quality divided by ten, rounded, plus the matching bonus. A perfect batch pays 11 character XP to a Cook or 10 to a covering Server. Both earn 10 Mise en Place XP. Batches leave role XP, rested XP, commute earnings and pay unchanged.

### Rested XP

Pass one full exercise in **Training** to refill your character’s rested XP to 1,000, a full level’s worth of bonus XP. A role station drill is one exercise. For a multi-step menu drill, pass each step in order during one visit to Training. Retry a missed step as needed. A single pour of plain soda counts as a complete exercise. Practicing only the last pour of a cocktail does not.

The first success uses that character’s refill for the shift, even if the balance is already full. You can keep practicing. Unused rested XP carries into later shifts. If you start the next shift with 350 left, a successful exercise adds 650. Changing roles, reconnecting or repeating a drill cannot give another refill in the same shift.

**Live tickets.** Each base character XP you earn uses one rested XP and gives you one extra character XP, until the balance runs out. The [server](../apps/server/src/rested-xp.ts) matches `min(remaining, max(8, round(score / 4)))`. Add duty, defense and commute bonuses separately. Pay, role XP, action XP and skill points stay unchanged. Drills grant no immediate XP, money or loot.

**Example.** A matching ticket scored at 80 gives 20 base XP. A 10% commute and the 10% duty bonus add two each. With at least 20 rested XP you receive 44 character XP. With seven rested XP you receive 31 and empty the reserve. The next matching ticket at that score gives 24 while the commute bonus lasts.

### What the starting skills do

For implementation, match the three path columns to the [primary stats table](#draft-a-starting-build). Fundamentals is always an alternative to the highlighted skill. Values are per passive rank, up to three. The effect applies to that duty’s tickets, including when a teammate covers them. A cue gives information while the player is busy elsewhere. It leaves the ticket deadline unchanged.

| Duty | Fundamentals | First path | Second path | Third path |
| --- | --- | --- | --- | --- |
| Host / Busser | Door Book · soften a miss | Warm Arrival · +2 on the first step | Table Graph · +2 on the final step | Room Scan · reduce the cover penalty by 3 |
| Server | Server Book · soften a miss | Steady Pour · ±40 ms more tolerance | Menu Map · +1 per correct step | Read the Table · spot calls up to 20 seconds sooner |
| Cook | Cook's Mise · +2 on the first step | Pan Sense · sense browning and get up to 6 seconds of ticket warning | Sharp Start · +1 per correct step | Call Back · +2 on the final step |
| Dishwasher | Pit Safety · soften a miss | Intake Order · +2 on the first step | Deep Scrub · +8 px sponge radius and +12 cleaning power | Safe Hands · +2 on the final step |
| Chef | Chef's Book · restore up to 2 on a miss | Spec Memory · +1 per correct step | Ticket Watch · up to 6 seconds of ticket warning | Line Check · reduce the cover penalty by 3 |
| Manager | Manager's Notebook · +2 on the first step | Preflight · +1 per correct step | Five-Minute Huddle · reduce the cover penalty by 3 | HACCP Eyes · soften a miss |

**Soften a miss** restores up to two lost points and gives a 1% chance to halve the penalty per rank. The worker still records a miss. See [scoring and earned skill points](#character-growth) for the order of operations.

### Stat weights by duty

Use the weights for the job you’re doing, even when you’re covering for a coworker.

| Duty | Stamina | Intellect | Dexterity | Charisma | Luck |
| --- | ---: | ---: | ---: | ---: | ---: |
| Host / Busser | 20% | 20% | 15% | 30% | 15% |
| Server | 10% | 25% | 20% | 25% | 20% |
| Cook | 20% | 20% | 30% | 10% | 20% |
| Dishwasher | 30% | 15% | 25% | 10% | 20% |
| Chef | 10% | 30% | 20% | 20% | 20% |
| Manager | 10% | 25% | 15% | 30% | 20% |

**Stat bonus.** For each stat, add the bonuses from your outfit, clothing, accessories, bag, matching borrowed tool and next applicable consumable to your permanent value. Compute `round(5 × sum(weight × (total stat − 5)) / sum(weight))` using the ticket’s weights. Round once, with exact halves toward positive infinity. A Server who spends one point in Intellect and four in Stamina starts at Intellect 6 and Stamina 9. The bonus of 3.25 rounds to +3. Equipping the Balanced Service Pen raises Intellect to 6.32 and the bonus to 3.65, which rounds to +4. Unequipping it returns Intellect to 6.

**Tree bonus.** Match the ticket’s activity to its skill tree, including Fundamentals. Once the worker has learned any perk in that tree, add `max(0, linked stat − 5)` to each live step on that tree. Use `branch.statId` or `role.fundamentalStatId`. Use the permanent value before gear. The secondary recommendation contributes through the duty weights above. Starter passives and active perks both qualify. Apply this bonus once, regardless of perk count or ranks. With Dexterity 8 and Steady Pour, a worker gets +3 on Drinks work. Learning Floater leaves the bonus at +3. A different tree has its own eligibility check.

**Mistake protection.** Role levels unlock equipment. Each point of Luck above 5 adds one percentage point to the chance of halving a minigame mistake penalty, across every role in practice and on shift. Add one percentage point for each safety rank in the ticket’s duty. With Luck 8 and two Dishwasher safety ranks, a worker gets a 5% chance at dish and a 3% chance on a Server task with no Server safety ranks. The server rolls once per miss.

Start at 87 for Controlled or 42 for Risky. A correct step adds 8 in games other than [sponge cleaning](ACTIVITIES.md#clean-plates-and-spills). For plates and spills, elapsed time affects quality without a cutoff or separate late penalty. A miss costs points according to the [game's scoring rules](../apps/server/src/visual-tasks.ts). Add one per capstone rank. A controlled action gets one extra per speed rank. A risky action gets two per capacity rank. Each stress rank restores up to two points lost to lateness. A starting passive leaves late penalties unchanged. Safety and recovery each offset two points of a negative game result per rank. Mitigation stops at the size of the penalty.

Add the combined stat bonus, [limited edition effects](#limited-editions), qualifying tree bonus and furniture support. Subtract any kitchen backlog penalty and the cost of covering another duty, `max(0,18 - handoff ranks - 3 × cross-training ranks)`. Outside timed meal courses, a late party step loses two points per full second up to 30. A meal has one shared wait assessment at delivery. House work outside the sponge games loses three per full five seconds up to 28. Apply skill mitigation and clamp to 5–100. See [training](../apps/server/src/training.ts), [gear stats](../apps/server/src/gear-stats.ts) and [phase scoring](../apps/server/src/live-service.ts).

## Choose which order to save

**Set the menu.** Open **Group up → Edit menu** as the owner or **Edit menu** as the working owner, Chef or Manager. Keep at least one main, side and drink. Pick from [210 recipes](menu/index.html) across 16 slots, including optional appetizers and desserts. **Allow double orders** lets a group order a pair of plates. Select **Save menu**. Existing tables keep their original choices and prices. Only new tables use the saved menu.

| Main | Base weight | First plate | Second plate | Extra supplies for two |
| --- | --- | --- | --- | --- |
| House burger | 70 | Base check | +$8 | $6.40 |
| Butter-basted steak | 22 | +$8 | +$8 | $12.80 |
| Onion steak duo | 8 | +$25 | +$25 | $40 |

| Drink | Base weight | Extra | Pour in order, ml | Base tolerance |
| --- | --- | --- | --- | --- |
| Plain soda | 55 | Included | Soda 300 | ±320 ms |
| Lime soda | 20 | $2 | Lime 50 → soda 300 | ±260 ms |
| Orange fizz | 14 | $4 | Orange 120 → vanilla 40 → soda 160 | ±230 ms |
| Berry cooler | 8 | $6 | Berry 60 → cranberry 80 → iced tea 100 | ±230 ms |
| Sunset cocktail | 3 | $12 | Rum 45 → pineapple 90 → grenadine 15 | ±145 ms |

**Set prices.** Start with the three original mains, five original drinks, Standard pricing and paired orders off. Value cuts the base check by $2 per guest and raises your weight in the regional draw by 15%. The crowd is finite. A 15% weight bonus does not guarantee 15% more guests. Premium adds $3. Ingredients cost the same across price bands. Compare **reach** (out of 100 prospective budgets), mean check and margin after ingredients. The forecast models one guest before service bonuses, wages, fixed expenses and failed tickets. A higher margin per guest can still leave empty tables.

**Read demand.** Each NPC considers affordable main and drink pairs. Multiply the two base weights and adjust for rating, local demand and the combined supplement. Better reviews favor upgrades. Opening parties can afford at least one pairing. Later prospects who cannot afford a full meal can try a rival. With paired orders enabled, 20% of eligible multi-person NPC tables draw a second plate when their budget and stock allow. Solo diners receive one plate. A visiting player chooses one item at a time. Their companions order their own meals. Special and tasting challenges require those dishes on the seated menu.

**Choose a workload.** Keep a burger and plain soda to serve small budgets in a rush. Limiting the menu to steak and cocktails asks the crew to do more for fewer potential customers. At Premium a duo and Sunset need $40 above the regular single check. Their $37 of upgrades use $29.60 in extra supplies. The saved IDs are `house` for the burger, `special` for butter-basted steak and `tasting` for the onion steak duo.

**Train a new hire.** During prep, service or a training-only shift, pair a dish and drink from the current menu and try any role. Each trainee uses one table across all attempts. A successful drill can refill [rested XP](#rested-xp) for live work. Hourly wages continue. Drills award no tips, immediate XP, loot or skill points. Leaving Training, clocking out, disconnecting or entering close frees that table. Guests and workers off the clock cannot start drills.

| Dish | Heat at standard thickness and medium finish | Default side | Prep |
| --- | --- | --- | --- |
| House burger | 8:00 grill | Fries | Tomato |
| Butter-basted steak | 8:00 grill + 1:00 baste | Roasted potatoes | Tomato and basil |
| Grilled tomato appetizer | 4:00 grill to golden | None | Tomato |
| Onion steak | 7:00 grill + 1:00 baste + 1:30 finish onions | Seasonal vegetables | Onion, cheese and basil |

**Take the order.** Greet within two minutes of seating. Use the guest’s demeanor to pick Warm, Playful, Direct or Formal. That choice lasts all meal. The request flashes word by word and fades. Choose the illustrated item and remember the requested finish, toppings and side. House coffee comes hot unless the guest asks for cold. Listen for hot or cold with black tea and mint tea. A soda needs no temperature call. Guests can think aloud or change their minds. Remember the final request. When a guest cracks a joke, click **Laugh** or press **Space** as the punchline lands. They may still be talking when the prompt appears. Reopening a heard request skips the line.

**Run the courses.** Serve drinks first. Check for an appetizer such as garden salad or grilled tomato. If ordered, deliver it before taking the main and side. Look for another drink with dinner, then check back after the first bites. Some guests order cake or a sundae and may want one last drink. Others go straight to the check. Their budget and the enabled menu limit the options.

**Watch each glass.** Once a glass is half full or lower, choose **Check on guests & refills**. The lowest eligible glass gets priority. Take the order, pour the drink and deliver it to that seat. Check again for other diners once the first refill arrives.

**Help another server.** After the opening drink order, any teammate except the tip recipient can choose **Manager check-in** at the table. This adds 5 satisfaction and 5 service points once per party. A routine refill check leaves that option available.

**Coordinate the kitchen.** Prep only missing ingredients. A pair of mains needs two grill tickets before plating. Match the reference picture to the prepared food and requested side, then load the finished dishes. The grilled tomato is a starter. When offered with the onion steak it is included in the $25 upgrade. Individual reorders get the steak alone.

**Meal pacing.** Start each clock at that course’s order. Aim for **8 minutes** for appetizers, **15** for mains and **6** for desserts. Delivery grace is 10% or one minute, whichever is longer. Watch the [pass](ACTIVITIES.md#the-table-and-the-plate) independently. Hot food starts losing quality after 12 seconds under the lamp. A diner can send a plate back once. A remake uses fresh stock and keeps the original order time.

**Service targets.** Greet a seated table within two minutes. Return two minutes after drinks to take the food order. Aim for eight minutes from the appetizer order and 15 from the main order. Check back two minutes after the main lands. Answer new calls within two minutes. Watch for finished plates before clearing. Guests stay up to an hour. These targets apply throughout the day.

**Dining out.** Choose **Visit as guest** on the map. Browse [the menu](../artwork/review/career-dining-menu.png) while the host seats you. Pick a drink, starter, entrée with a side, then dessert or the check. Order another drink between courses or during dinner. Drag to look around from your seat and press **Home** to reset. Companions order their own mains. The menu shows your share. [Service and payment rules](design/ALPHA-SERVICE.md#dining-visits).

**Cover another station.** With an empty queue, [Preview cover](../artwork/review/career-cover-offer.png) suggests one visible job that has waited at least four seconds. Spills and kitchen backups take priority. Previewing leaves the job available to others. Choose **Start cover** to try to claim it. The full **Cover** list remains available without waiting.

**Work the table.** Check the host stand for each party’s assigned server and who greeted them. Seating reserves one turn in the active server rotation, including NPCs. If you greet another server’s table, the turn moves to you. The table stays assigned to them. The [Server](../artwork/review/career-table-service.png) responds to requests by seat, clears the meal or boxes leftovers and settles the real check. The payment board and tip use the same bill.

**Take a call.** Learn Read the Table to notice glances before a table waves. Any worker who spots the table can start the activity or cover. Walk up to a table, aim at it and press **E** to check, even when no request is visible. Reaching the table for a check or claiming a spotted request stops the two-minute wait. A check leaves the ticket open for the team. The order has its own intake, cooking, inspection and delivery. The original order can continue in parallel. Payment waits for the extra delivery.

**Visitor spending.** A guest orders from the same menu the crew cooks. The server charges only confirmed orders. A disconnected guest can rejoin their table while the shift and seat remain available. Leaving ends the visit and refunds undelivered lines. Scoring is automatic. The separate paid challenge panel is retained for old simulation fixtures.

### Cook several orders at once

**Choose a cut.** Press **E** at the range for an overhead view. **Grill orders** puts your hot pans on that range first. Claim a waiting order, choose a free burner and pick a stocked cut before **Start grilling**. A medium butter-basted steak sears in 8:00 at 0%, about 7:02 at −12% or 8:58 at +12%. Basting takes another minute. Watch the crust and juices to decide when to flip.

**Share the drawer.** Both cooks see the same counts. A selection uses nothing until the pan starts. If a teammate takes the last piece at that thickness, pick another, prepare a spare whole cut or ask the Chef to restock. Each live meat ticket takes one piece, using the earliest expiry at your chosen thickness first. Switching pans, basting and cooking the tomato course use no extra pieces. Practice uses standard medium cuts and leaves kitchen stock alone.

**Try it in Training.** Practice uses the full recipe times above and a standard medium cut. Click once to start. Drag around the center of the cut to turn it 90° for crossed marks. Use ← or → to adjust 10° at a time. Later stages call for three butter sweeps or a half turn to finish the onions. Switch between [practice burners](ACTIVITIES.md#practice-on-several-burners) while each keeps cooking. Going back to the menu clears the practice pans. Leave Training to give the table back.

**Check the kitchen.** Click Kitchen or use **Locations**. You get a seven-second snapshot of ticket times and all your pans. Use **F** at the stove to refresh it. Choose **Open grill** to resume the selected pan and adjust the angle. Choose **Turn now** to act immediately. Completed and burnt pans stay in place until the next check to prevent a double-click from turning a second dish.

**Juggle pans.** On a six-burner range, four pans for one cook leave two for the rest of the crew. Every cook and anyone covering the station draws from this pool. A second working range adds its own burners. See the [shared kitchen](../artwork/review/career-pan-shared.png) for open slots and names. Start each pan on a separate ticket. Select another hot cut on the grill or in **Grill orders**, even when every burner is taken. Each keeps its angle and heat. Selecting a new ticket lets you start it separately when a burner is free. The burner rate depends on the current step. Start basting and stirring separately. **Step away** or Esc keeps the same heat, ownership and deadline. A trained cook can sense specific pans while doing other work. Returning to the stove always works even if the skill check failed. A burn costs the step, scores 5/100 and can lose a paid sale. Clocking out abandons hot pans with the same penalty. The other pans keep their original timing. See [live searing](ACTIVITIES.md#read-kitchen-timing).

**Choose when to set a reminder.** Starting a pan leaves the timer alone. For a quick flip, watch the crust. If you plan to leave, budget for winding the timer and walking back. There is one dial for the crew, including during practice. Agree which dish needs it most.

**Wind the timer.** Hold **Egg timer** for about two seconds until the bar fills. Drag up to add time or down to shorten it. Release to start a countdown from one second to an hour. The crew sees the setter’s name and hears an alert when time is up. You still have to flip the food. The timer keeps running if you leave the grill or clock out. Only the setter, Manager or restaurant owner can press **Stop** while on duty. The countdown ends with the shift.

**Get a timer.** Working Premium and Iconic cooking surfaces include one. In other kitchens, the on-duty owner or Manager can buy the reusable [egg timer](ACTIVITIES.md#shared-egg-timer) in **Closet** for $59 from the restaurant account. Monthly upkeep is $1.18, prorated. It works for everyone without taking up an equipment slot. The $54 pocket watch in Misc only affects your score.

**Challenge deadline.** Plates and spills have no deadline, even on priced orders and visitor challenges. A priced order from $8 to under $18 is tier 1. At $18 and above it is tier 2. Use the base price to determine the tier. Other orders are tier 0. On tier 1–2 NPC orders start with 11 seconds per step. On a visitor challenge use 9, 7 or 5 for Light, Focused or Expert. Subtract 0.75 seconds per tier and allow at least 3.5 seconds. For a timed meat flip, add the standard time for that finish plus 12% to allow for the thickest possible cut. The deadline starts at claim. Price pressure never speeds up the meat. A late action counts as a miss. Each tier removes 15 browning units from the flip window or 15 ms from the pour window on each side. Precision challenges remove another 20 per intensity rank. Each Steady Pour rank restores 40 ms per side on pours.

**Example.** A visitor spends $19 on a Focused split. The Server has 6.25 seconds per step. Complete it with three controlled, correct, on-time steps averaging 76. The worker earns an extra $3.25 and 22 XP for defending. The house owes $9.60 in supplies and earns $12 on departure. Miss one step at that same mean and the house still owes $9.60, earns nothing extra and loses five points in the affected review dimension. The defense bonus and sale have separate conditions.

## Earn reviews and recover a table

For each completed party ticket, use its rounded mean score, number of failed visual steps and full seconds overdue at completion. Keep the largest of these losses.

| What happened | Evidence lost |
| --- | --- |
| Score below 70 | 2 per started five points short. Scores 65–69 lose 2, 60–64 lose 4. |
| Incorrect step | 3 per step marked unsuccessful. A softened miss still counts. |
| Late ticket outside meal service | 2 per full second overdue. Training can soften the action score penalty. The guest still waited. |

Multiply that loss by 1.5 for tier 1 or by 2 for tier 2. Round up and cap at 18 per ticket. On delivery use the worse of this result and the [course wait](design/SERVICE_RECOVERY.md#course-pacing) loss, which can reach 40. With no loss, 70–79 earns zero, 80–94 earns +1 and 95–100 earns +2. Ordinary praise stops at +4 per party in each dimension. Other bonuses and Manager remedies are separate. Neither payment nor a successful defense awards review points.

**Manager → Guest care.** Select a dissatisfied party during service before departure. The game identifies one affected dimension and shows what each offer would restore. Among dimensions with at least two net points lost, choose the largest gross loss, breaking ties by larger net loss and then alphabetically. A party can receive one remedy. **Apologize** restores up to 1 free, a **House credit** up to 3 for $12, or a **Partial comp** up to 6 for $30. Cap the recovery at half the net loss rounded down. Add the restored amount to satisfaction up to 100. Confirming charges the house once and reduces projected profit by the same amount. A changed preview or a cheaper option with the same benefit blocks the purchase.

**Worked table.** On a regular order at 64 with two failed steps and four seconds overdue, the three losses are 4, 6 and 8. Set the result to −8. If the table already had +3 in that dimension, its net loss is 5. Both paid remedies can restore only 2. The $12 credit leaves three points lost. The $30 comp is unavailable because the extra $18 would restore nothing more.

**Reset.** NPCs use the room's five starting values. For a player visit, average the completed ticket means for that party, divide by 20, clamp to 1–4.8 and round to hundredths. Use that value for all five starting dimensions. For each dimension with completed work, blend 70% of its mean action score divided by 20, clamped to 1–5, with 30% of the starting value. A visiting player never chooses a rating. Apply evidence to food, service, cleanliness, value and ambience at ten points per star. Bound each to 1–5 and round the mean to tenths. In focused service move the house rating 15% toward a lower review or 5% toward a higher one, rounded to hundredths. Each rush uses two thirds of that movement. From 4.00, a review of 3.0 yields 3.85. From the same start, 5.0 yields 4.05. See [the research, tuning and acceptance cases](design/SERVICE_RECOVERY.md).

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

## Keep the room clean

**Read the floor.** Click a dirty spot or open [Sanitation](../artwork/review/career-inspector.png) during live service. Preview a job and start it when ready. The crew shares a single wipe per area. Every completed swipe removes only the marks under the sponge. Clear them all to restore the sanitation lost at that station. There is no timer. At close the cleaning bill removes 80% of the dirt still on each surface. The remainder carries over. Optional wipes never hold the crew in overtime. The restaurant's sanitation contributes to its share of the regional customer pool.

**Tables and chairs.** Clearing the meal removes the tableware and crumbs from the top. Resetting the table makes it available again. [Seats](../artwork/review/career-chairs.png) accumulate dirt separately by table. An occupied table is unavailable for wiping. A wipe in progress holds the table until completed or released. Choosing to seat another party first risks a complaint.

| Area | Activity that creates the next level of dirt |
| --- | --- |
| Prep counter | 28 batches of prep or portioning |
| Kitchen pass | 30 plating jobs |
| Drink station | 24 drink jobs |
| Grill | 24 cooked orders |
| Dish station | 14 loads |
| Host stand | 42 parties admitted |
| Dining floor | 76 guest visits or equivalent foot traffic. Every 32 grid cells walked adds one equivalent visit. |
| Chairs | 14 guests at that physical table across resets |

Each level costs two sanitation points, capped at six per area. The first level makes a wipe available. The second level can fail an inspection. No soil accumulates from merely waiting or from practice drills. The floor and shared workstations use aggregate wear. Chairs use the table's object ID, even if the table moves.

**Expectations.** Each ordinary diner and critic receives a private score from 0 to 100. A random draw accounts for 80 points and budget above the regional base meal contributes up to 20 more. The budget component reaches its cap at $48 of headroom. At seating, compare one saved attention roll to the rounded product of the chair penalty and `3 + 0.06 × score`. A diner with 50 standards has a 12%, 24% or 36% chance to notice crumbs at successive levels. One or more notices produce one complaint per table. Managers see it in Guest care. The group average adjusts remaining negative review evidence by up to 30% in either direction. Visitors playing against a rival keep performance-based reviews.

**Inspection.** Each booked hour of live service has a 65% chance of a visit. The server records the appointment or absence privately. The first draw excludes opening prep. The inspector records findings on arrival, then walks to as many as three areas over about 30 seconds. Problem areas take priority. Heavy surface soil counts immediately. Spills, equipment faults and waste tickets for overflowing bins of 24 units or more count after 30 seconds. Wiping during the visit helps the next guest but preserves the report.

**Cost.** The restaurant pays a furniture cleaning charge each shift. The base is $0.30 per cleaning workload point up to $150, independent of who wipes. Furniture footprint, wear and ease of cleaning affect the workload. Findings add 50%. A clean inspection with guests present cuts the charge by 25%. A clean, empty room keeps any prior adjustment. At settlement, a positive charge leaves each station with 20% of its previous dirt. For example, 28 prep uses leave 5.6. Restore only the sanitation points from thresholds cleared. Heavy buildup can survive the night. No relief, overtime or monthly upkeep is included. Hover over Service costs in Shift plan for the breakdown.

**Lost customers.** A failed inspection halves the restaurant's appeal for 24 real hours. Other venues can win a larger share of a finite pool. If every eligible restaurant is under warning, half the demand stays away on average. The warning survives the end of a shift. Another failure restarts the clock. Pass with customers present to clear it early. Live service checks the exact deadline. Unattended service samples the warning at the start of each local calendar day.

## Choosing a floor job as the owner

Buying a property makes you its owner. Keep your character’s profession and choose any open job under **Choose your duty**. The suggestion favors an uncovered station and considers your training. The title uses no extra seat and grants no skill tree, XP or settlement bonus. For example, an owner on Cook duty earns Cook XP for a grill ticket. A teammate on Manager duty can handle guest remedies. Only the titleholder can borrow against the restaurant, build or change its calendar.

**Returning players.** The [save upgrade](../apps/server/src/ownership.ts) transfers progress from the retired Owner job to Manager once. Fundamentals stay in Fundamentals. Hospitality becomes People Ops, Capital becomes Compliance and Expansion becomes Flow Control. Earned points from those trees become available to spend again. Check the suggested job before readying up. The restaurant, loan and titleholder stay the same.

## Friends and food critics

[Friends have a badge. Critics look like ordinary diners](../artwork/review/career-visitors.png). During live service the server rolls once per accepted NPC party. A critic has a fixed 2% chance. Friends start at 1% for each restaurant. Both eat a real meal and use stock and seats. Practice and visits by other players never draw either kind.

- **Food critic.** Keep the visit anonymous until the table leaves its review. The [Critic review notice](../artwork/review/career-guest-report.png) opens Room check with the original table number, stars, food score and rating change. Food counts for 60% of the review. Service, ambience, value and cleanliness each count for 10%. A review of at least 4.2 stars adds 0.20 to the better of current and ordinary post-review reputation, or 0.13 during a rush. The ceiling stays at five stars. A disappointing review follows the ordinary rules with the critic's food weighting.
- **Friend.** The party tips 30% and reviews at least 4.5 stars. Its service generates no spills, surface dirt, chair crumbs or dirty dishes. The team still needs to take the order, cook, serve and clear the table. Friends never raise their own odds.
- **Earning a friend.** Each extraordinarily happy regular or critic adds **0.1 percentage points** when the table leaves. A party of four with two qualifying diners moves a new restaurant from 1% to 1.2%. There is no second roll. The chance persists at that address and stops at 10%. Open Room check to see the latest increase and the last two special reviews.

**Tuning.** Compare the published review plus a private allowance of `max(0, 35 − standards) / 100` against `EXTRAORDINARY` in [guest-standards.ts](../apps/server/src/guest-standards.ts). At 4.7 stars everyone at an eligible table qualifies. At 4.6, 4.5 and 4.4 stars, only diners with standards up to 25, 15 and 5 respectively qualify. This allowance only affects friendship. Reviews and tips stay unchanged. Record the gain in whole basis points, once per unique completed review. Old visits without seat records grant no increase.

## Clear the kitchen and clock out

**Bring dishes to the pit.** Each ordinary place setting leaves two pieces at the table. Carry the bus tub to the machine and choose **Unload dirty dishes**. The standard machine holds 18 dirty pieces and six clean ones. Extra pieces wait in order.

**Wash one to three pieces.** Choose **Scrub dishes** for pans first or **Wash a rack** for tableware only. Scour baked-on food until only faint marks remain, then release both buttons to rinse. Each rinse wears the machine, especially if you leave heavy residue. There is no deadline. [See mouse and keyboard controls](ACTIVITIES.md#clean-plates-and-spills).

**Make room for the next load.** Choose **Pick up clean dishes** and carry the stack to the pass, or to Drinks if there is no pass. Choose **Store clean dishes** and sort the pieces to free those slots. A full clean rack blocks new washes. Dirty dishes, waste, spills and equipment faults can cost Cooks and Chefs up to 18 points per step. [Check capacities and penalties](ACTIVITIES.md#cleanup-and-operating-costs).

Lock the doors to stop admitting guests. Finish seated parties and close the store. Each minute of closing costs $2 for the facility plus the actual wages of workers still clocked in. Clock out when finished. Relief charges $1.50 per unfinished load at the final exit. Live walking shifts settle immediately. Timed simulations allow 36 seconds per load for up to three minutes.

**Closing test.** Have a Server at $15/hour stay for one minute after service. Finish cleanup and clock out. Expect $2 for the facility and $0.25 in wages. Repeat with one unfinished load and everyone leaving immediately. Expect $1.50 in relief. Verify one settlement on restart.

## Check the operating result

Compare the [shift budget](economy.html) with the [live payroll rules](ECONOMY.md). Use the [shared settlement formula](../apps/server/src/settlement.ts) for staffed and unattended service. Amounts below are cents. Use departed diners for covers. Let Q be the average of completed tickets' mean scores. An unattended hour uses Q = 80. Round revenue and operating cost separately.

| Component | Calculation |
| --- | --- |
| Menu and standard check | `menu = 1700 + 11 × event-adjusted demand`. The standard check B is `1.15 × menu`. |
| Sales | `round(covers × menu × (0.75 + Q / 200) × furnishing)`. Furnishing is 1 plus the room’s revenue percentage, bounded to 0.75–1.30. Add the live price adjustment locked at seating for each departed guest. The rush premium applies to their adjusted base check. Count upgrades and live bonuses separately. |
| Supplies and waste per cover | `0.41 × B + 2 × (cost index − 75) + (supply pressure − 35) + 5 × (80 − Q)`. Supply pressure is 100 less the mean of produce, labor and fuel, floored at zero. |
| Operating cost | `round(hourlyBase × hours + covers × per-cover cost + max(0, covers − 44 × hours) × 0.55 × B)`. Subtract live savings and prepaid regular cuts and ingredients for departed parties. Floor the result at zero. |
| Hourly base | Staffed live service and closed training use 7,750 per hour plus actual payroll. Live service without a player crew uses 31,000 including estimated staffing. The unattended calendar estimate starts at 62,000 and adjusts for the venue’s wage policy. |
| [Payroll](../apps/server/src/payroll.ts) | Each worker accrues the posted rate for every interval on duty. Keep fractional cents across role changes and rejoins. When NPC staffing is enabled, charge the same hourly rate for the uncovered portion of each position during regular service. Exclude NPC wages during closed training and cleanup. |
| [Priced requests](../apps/server/src/guest-experience.ts) | Book 80% of base as supplies for every completed priced ticket. Deduct prepaid cuts and prepared ingredients from the supply bill down to zero. Add its full base to sales only for a departed party with score 70+, zero visual misses and zero full seconds overdue on that ticket. Exclude visitor markup. A Manager's remedy never reopens a lost sale. |

**Unattended margin test.** Use 36 covers in one hour, demand 86, cost index 75, supply pressure 35, Q = 80 and neutral furniture. With no bonuses, sales are $1,095.44 and operating cost is $1,069.13. That leaves $26.31 before other charges. One $30 comp turns this into a $3.69 loss. The treasury already paid the comp at the table. Show it once in the day's expenses. Keep incidents, property, upkeep, cleaning, repairs, closing charges and loan repayment separate.

## Owner calendar and scarce plots

- Use the opening status button at home. Set weekly days and override individual dates through the next 365 days. The default is open daily. A date already covered by a shift must stay open. Week bit 0 is Monday. One server clock in America/New_York supplies civil dates, leap days and seasonal events. A month closes after its last actual day.
- Player-opened service starts with prep and runs until closing. Check the opening calendar before starting. Lock the door to stop admissions and finish the remaining tables. [Training-only shifts](#prepare-for-service) run for an hour and earn no sales. Reopening an active shift returns the existing one. Post settlement once at close and fixed costs once per covered date. A manual shift repays up to $250, prorated for less than one hour and limited by outstanding principal and available cash.
- On an open, built day without a shift, simulate one NPC hour. Start with twelve five-minute budgets and subtract live NPC covers at player venues. Divide the remainder by rating squared, sanitation, plot attraction, local demand, competition and menu reach. Value multiplies the draw weight by 1.15. Cap covers at `round(90 × reach / 100)`. Use quality 80, adjust the price per guest and allow one forecast order of extras per three covers. Include supply costs and cleaning. No live perk bonuses, human skill gains, rivalry clears or personal pay.
- A closed day or unbuilt site collects no sales, customers, shift payroll or active wear. Only passive land, display and furniture upkeep posts. At local startup, the server settles all elapsed dates in order. Offline expenses and NPC earnings apply even if no one connects. The displayed calendar summarizes the latest day. The database keeps all dates.
- Settle personal upkeep first. An owner's treasury or a worker's wallet at or below zero at a real month-end adds one strike. A positive month-end clears the count. At twelve, a failed restaurant releases its address and ends employment there. Historical receipts stay. A sole character receives a fresh starting wallet. A multi-character account keeps its shared balance on failure or manual reset of one worker. Failure preserves the build and gear. Each business failure adds one percentage point of annual interest on future borrowing. Interest capitalizes monthly at `round(principal cents × basis points / 120000)`. Initial APR is zero.
- **Settings → Start from scratch** requires explicit confirmation and the current career generation. It clears personal progression, appearance, vehicle and equipment ownership and loan history, and releases an owned address. No reset during an active shift. The next run begins at appearance.
- Only an operator can add land. After a server build, `node tools/three/expand-region.mjs data/career.sqlite us-mid-atlantic 70 1` expects 70 plots and appends one row of ten. Substitute the real world database and current capacity. Repeating a stale request fails. Existing coordinates, assignments and rival wins survive.

## Extension and verification

| Operation | Contract |
| --- | --- |
| Characters | `GET /v1/characters` lists the account’s workers. `POST /v1/characters/select` changes the current session after ownership and shift checks. Read `GET /v1/bootstrap` for the selected character, draft revision, projected offers and current funds. |
| Start or edit | `POST /v1/character/checkout` takes `revision`, an ordered list of shopping `changes`, and applicable `creator`, `training`, `car`, `name`, `newCharacter` and `finishSetup` fields. Use the single checkout from the creator. Direct mutation endpoints below remain for older clients and individual transactions. |
| Commute | `POST /v1/character/starting-car` takes either the selected SKU from `character.startingCar.choices` or `{bike:true}`. Reject a repeat purchase. Resolve `startingCar.pending` before `styleShop.pending` and then `chooseTeam`. |
| Equipped items and Misc | `POST /v1/character/style-shop` accepts buy, equip, unequip or continue. Pass `itemId` for item actions. Optional zero-based integer `x,y` sets a Misc item's top left. Omitting both auto-fits a new item in row order. Only owned clothes can be saved as worn. |
| Work gear | `POST /v1/character/inventory/purchase` takes `roleId`, `itemId` and `quantity`. The `equip` and `unequip` endpoints use `slotId`. Send consumables to `use` and verify the effect on the next matching phase. An unrelated duty's stats stay unchanged. |
| Group up | `GET /v1/crew` returns the private party. `POST /v1/crew` supports create, join, solo, ready, unready and leave. Only the leader sees the invite. Pass the house ID and duty to ready. |
| Menu | `GET /v1/restaurants/:id/menu` returns the available choices and selected `mains`, `sides`, `drinks`, `starters`, `desserts`, `bulk` and `pricing`. Send unique item IDs, a boolean `bulk` and `value`, `standard` or `premium`. POST to `/v1/restaurants/:id/menu/preview` for [forecasts](../apps/server/src/menu-demand.ts) without saving. |
| Scout | `GET /v1/regions/:id/restaurants` joins the public venue, district cell, market, service status and staff. Each staff entry contains only `name`, `roleId` and `npc`. `POST /v1/restaurants/:id/apply` takes `roleId` and creates active employment. |
| Training-only shift | `POST /v1/shift/training` with `{shiftId}` returns `{closedTraining: true}`. Use `snapshot.canDeclareTraining` for the worker’s permission. Check the [prep and training rules](ACTIVITIES.md#prep-and-training-only-shifts) before enabling public visits. |
| Practice | `POST /v1/character/practice` requires a clocked-in employee and active `shiftId`. This includes prep and training-only hours. List stations with `roleId`. Start with `kind` and a new `requestId`. Read `tableLabel` and use `{shiftId, leave: true}` to free the table. See [training requests](ACTIVITIES.md#train-during-open-service). |
| Play | Send `task.claim` with the chosen task ID and `visual: true`. Submit `task.action` with the same task ID, zero-based phase, listed action and inputs. `task.release` takes the task ID. Check the claimant and current phase before accepting input. |
| Earn and spend | The final `task.action` acknowledgement returns growth. `POST /v1/character/specialize` takes node, perk and expected current level. Stale, mismatched and underspecified purchases reject before spending. |
| Activate | Send `task.perk` with shift ID, unique command ID, task ID and perk ID. Check the returned use count. Replaying a command returns its original receipt. |
| Guest care | Read `parties[].recovery`. The on-duty Manager sends `manager.recover` with `partyId` and `choice` of `apology`, `dish` or `comp`. Verify a single [recovery receipt](../apps/server/src/service-recovery.ts) after replay or restart. |
| Schedule | `PUT /v1/restaurants/:id/schedule` takes today, week and the complete date override map. Read the current day from the server. Only current and future dates are editable. |
| Extend | Add a mapping in `groups` and a paired entry in `abilities` in mastery.ts. Implement immediate checks in activate, completion in resolvePerk and financial changes in salesBonuses. Preserve identifiers and stored ranks. Update the UI hint and a test with both valid and rejected calls. |

Run `npm run build:server`, then `node --test tests/*.test.mjs`. The crew progression tests connect five clients over HTTP and WebSockets and test all six ability pairs. The starting car, style shop, inventory and personal upkeep tests cover payment, ownership, scoring and calendar boundaries. [Roster tests](../tests/region-roster.test.mjs) check stable names, hires and privacy. [Visual ticket tests](../tests/visual-tasks.test.mjs) check all 78 mappings, handoffs, input limits and assistance.

Run `node tools/three/career.mjs --test --render` with a staged and imported Godot project. It uses an isolated database and preferences. Review appearance, training, car, equipment, crew, district, schedule and ticket captures in `run/models`. Add `--graphics` to test live rendering and persistence or `--graphics --4k` to test 4K output and pointer alignment. For the six menu stations, run `node tools/three/menu-fixture.mjs --render` with `GODOT` pointing to the executable. This test edits the menu, checks the pictured items and exercises all six drills. Verify the reservation via `trainingTables`, unchanged balances and earned XP, one rested refill on success and table release on exit. The additional mechanics in [the drills](design/DRILLS.md), recurring invitations, automatic reconnection and large-scale hosting remain future work.
