# Crew, property and supplier handoff

**Shared Windows playtest** · [Install or update](WINDOWS_RELEASES.md) · [Run and back up the server](SERVER_README.md) · [Completed checks and open work](POLISH.md) · [December 20 results](design/PLAYTEST-DEC20.md)

The launcher connects players to the registered host. Before comparing results, check the installed package on both ends. Publishing a release leaves a running server on its old version until the host restarts. The instructions for `Play.cmd` below are for development. Keep automated checks headless. Commands that use `--capture`, `--render` or a display require an explicit request for a rendered test.

Start with the [implementation guide](GAME_DESIGN_DOCUMENT.md). The [system contracts](design/SERVICE.md) and [acceptance cases](design/DRILLS.md) span live and proposed rules. The [activity directory](ACTIVITIES.md#activity-directory) covers the seven current duties. The client uses Godot, the simulation uses TypeScript and the server stores state in SQLite.

## Check commute performance

Each region reserves a single Motor Row block in `district_dealers`. New addresses and generated scenery skip all four plots. `node tools/three/stage.mjs` splits the supplier turntables into individual trims. Near the lot, one client worker decodes the display cars nearest first. The game thread mounts at most one background result per frame. Check `show_car` in the street log for this cost. The street builds a working cabin when a player sits inside. The directory reuses garage data for 30 seconds. Checkout uses the normal garage transaction to check the price, charge once, select the vehicle and record its curb position.

Run `godot --headless --path apps/client-godot --script ../../tools/three/check-dealer.gd` to check the 72 displays, cycling to the shop, collision, pending checkout, rejected quotes, and returning after the dealership has unloaded. The live commute check below uses a temporary account to buy a car, pick it up and continue to work. The server cases in `tests/commute.test.mjs` cover address persistence and checkout.

Vehicle presentation stays on the client. The garage catalog provides trim and list price through `node tools/three/stage.mjs`. The client derives gauges from its motion, updates the GPS on movement and shares a rear viewport between mirrors and the reversing display. [Nearby players](../apps/server/src/street-presence.ts) appear in the same 40 m block and its eight neighbors. A [shared ride](../apps/server/src/shared-ride.ts) exchanges motion and cabin controls between occupants. The passenger can use their phone, map, audio, climate, door and window. The driver controls movement and parking. The host records the parked vehicle separately from the character's last location.

Use `node tools/three/check-shared-ride.mjs` for a crew trip and `node tools/three/check-shared-ride.mjs --directory` for the nearby driver request and phone. Both default to headless mode. For a disposable street rejoin and home arrival, run `node tools/three/check-commute-live.mjs --profile-street --neighbors`. Compare with the [4K rendering and passenger timing results](performance/MULTITHREADING.md#street-loading-on-december-20).

Entering a restaurant discards the commute scene. The client carries across a small record of the opposite frontage and the parked exterior when on the same stretch of road. A house keeps the nearest nine blocks and suspends the hidden street. Camera angles and solid walls gate the view through exterior openings. Through storefront windows, public building data drives the furnishing silhouettes. No live restaurant or home session is needed to draw them.

Run `godot --headless --path apps/client-godot --script ../../tools/three/check-car-range.gd` to check the 72 catalog variants. Use the same command with `check-car-cabin.gd` for switch operation and interlocks, `check-commute-grip.gd` for joint motion, and `check-street-sight.gd` for openings and dividers. For cabin previews, omit `--headless` and append `--` followed by an existing absolute output directory. The rendered range test captures each base model plus a top trim and produces a comparison sheet.

Run `node tools/three/hitch-report.mjs` after a trip. Use `--since` and `--until` with ISO timestamps to isolate it. The report pairs the local client’s `user://logs/frame-hitches.jsonl` with `run/logs/server-hitches.jsonl`. Both retain a rotated file. A shared timestamp alone does not establish a cause.

Street rows include blocks, queued blocks, cars and pedestrians. Compare `block_build`, `chunk_apply`, `walker_part`, `walker_load` and `traffic_load` with the ongoing update times. Stage times can overlap. The last chunk round trip measures an asynchronous request and can span many frames. GPU samples can also lag the frame in question.

After building the server and staging client art, set `GODOT` to the engine path. Use `node tools/three/check-commute-live.mjs` for a temporary in-memory district and the complete home, work and dining loop. Add `--capture` for rendered screenshots. For a fixed route without a server, run `godot --path apps/client-godot --resolution 800x450 --max-fps 60 --script ../../tools/three/check-commute-hitches.gd`. It separates initial setup, boarding and the first interval from the following 599 frames. Compare runs at the same resolution, frame limit and renderer.

To test a saved display profile, copy only `display.cfg` into an isolated Godot user directory, run the matching engine and pass `-- --settings` after the script. Set the test resolution explicitly. The street uses its own viewport. Its frame times do not measure restaurant rendering, frame generation or server simulation. Compare both cold and warm starts.

Run `godot --headless --path apps/client-godot --script ../../tools/three/check-commute-grip.gd` to check both hands through the steering range on two bike frames and a car. For previews, remove `--headless` and append `--` followed by an existing screenshot directory.

## Play the first loop

Use **[Play.cmd](../Play.cmd)**. Follow [the Career guide](CAREER.md) for appearance, starting stats, crew invites, duty swaps, progression and calendar rules. Use Node 24+ and Godot 4.4.1 for a source checkout. First use installs dependencies, stages the client and imports artwork.

- Follow [world upgrades and recovery](WORLD_RECOVERY.md) for the server revision check, backups, journal queries and restore rehearsal. `node tools/world-audit.mjs FILE` inspects a private upgraded copy after a server build.
- The local launcher runs one shared world in `data/career.sqlite`. Each window gets its own session. Back up the whole data directory after closing all windows.
- A separate source server uses `config/server.v1.json` and defaults to `data/rro-v1.sqlite` on loopback. Start with `npm run build:server` and `node dist/server/index.js`. For remote play put the single server origin in `world.cfg` next to `Play.cmd`. Use HTTPS for a shared host. This bypasses the embedded local world. The Windows playtest launcher obtains its origin from the [public directory](../config/public-world.json) automatically.
- `node tools/three/career.mjs --test --roster --accounts` checks signup, character creation and returning-player routing in an isolated world. Successful tests remove their own temporary profile after shutdown. Failed runs keep it under `run/check-<uuid>` for diagnosis. After building the server run `node --test tests/career.test.mjs tests/crew-mastery.test.mjs tests/starter-ranks.test.mjs tests/service-bonus.test.mjs` for career, all 624 ranks, upgrades and payouts. The legacy short round and property scripts are developer fixtures only. They are excluded from the player kit.
- Operator expansion adds a whole row at a time with an expected capacity. See [the calendar and plots contract](CAREER.md#owner-calendar-and-scarce-plots).

## World atlas

The shared map holds addresses and restaurant placements. The server can host many shifts on that map. Working positions depend on the venue and its accessible bar wells. Two authenticated guests can join each shift, at separate tables or together by invitation. Joining one shift never increases the capacity of any other.

- Load `GET /v1/world`. For each region read `market.hub`, `market.cells`, `market.refreshAt`, `service` and `sites`. A cell includes its stable ID, longitude, latitude, normalized `x,y` from the top left, demand, cost index, resources, competition and `forSale`. Each restaurant has its cell and `location`. The [district map](../apps/client-godot/scripts/district.gd) uses the 12 × 9 km street map centered on the globe’s corresponding hub. A map viewer uses no duty slot.
- Use the integer `site` in a property purchase. Only current listings qualify. Older clients that omit the address receive the first listed cell by ID. A conflict returns 409. Reload the board, pick an available address and reconfirm. The address, restaurant, shared wallet debit and loan commit together. A confirmed manual reset releases the owner’s site.
- [Opponent selection](../apps/server/src/opponents.ts) takes the nearest three unbeaten NPCs, then fills spare positions with previously beaten NPCs. Compare squared distance in kilometres, breaking ties by lower cell ID. Seed 130 NPCs across 650 addresses. Career estimates up to three nearest idle rivals per live venue. Shared neighbors count once. Keep only one five-minute counter per idle rival. A region with no players or active houses needs no ticket simulation. Practice opens the current three and the crew.
- On Mondays at midnight in New York, reseed the [listing order](../apps/server/src/market-sites.ts). Show at most ceil(capacity / 5) vacant sites. Validate again before purchase. Existing addresses stay fixed.
- Each nearby rival contributes `max(0.25, rating / 4) × exp(−2 × (kilometres / 2.5)²)` to overlap. Competition is `100 × overlap / (2 + overlap)` rounded to one decimal. Multiply arrival weight by `max(0.01, local demand / 100) × (1 − competition / 100)`. The map models every venue. Live service and NPC fallback use their own trading sets. Local costs and supply enter the operating result. Regional demand still caps arrivals.
- Use the three nearby opponents to introduce the first paid challenge. The target quality rises from 70 to 75, 80 and then 85. Wins are attached to the restaurant.

The [Career screen](../apps/client-godot/scripts/career_view.gd) hosts the globe, opening days, finances and character hub. [Team room](../apps/client-godot/scripts/team_room.gd) handles reservations. [Starting choices](../apps/client-godot/scripts/training.gd) handles the initial stats and skill and [Skills](../apps/client-godot/scripts/mastery.gd) handles earned ranks.

The [globe](../apps/client-godot/scripts/world_globe.gd) renders a Godot SphereMesh with an orthographic camera inside an isolated transparent SubViewport. It redraws on movement, resizing or selection. Longitude increases east and latitude increases north. The [Earth shader](../apps/client-godot/assets/atlas/earth.gdshader) and inverse mouse projection use the same longitude seam. The red, green and blue channels of the lossless boundary texture store land, border and pick ID. Keep its import settings and numeric sampling. A JPEG or lossy GPU compression corrupts picking.

The 13 pins are city anchors within broader gameplay regions. They represent Baltimore, Portland, New Orleans, Toronto, Vancouver, Mexico City, Cancún, London, Manchester, Paris, Marseille, Tokyo and Osaka. They do not define legal or economic boundaries. The server still owns region IDs, licenses, demand, prices and remaining guests. The old percentage coordinates in the world data are unused by this viewer.

- To add a market in an existing country, match its game ID in `HUBS` and set longitude, latitude and the two label directions. Add new countries to the end of both `ORDER` and the compiler's `markets` array, then update the view, flag and tab layout. Check the packed index range before extending beyond seven countries.
- The two 4096 × 2048 texture layers are checked in. Run `node tools/three/atlas.mjs` only to rebuild them. It downloads and verifies three pinned Natural Earth datasets into `run/atlas`. The game runs offline. Background Blender can rebuild the [editable reference](../artwork/source/RRO-Atlas.blend) with `blender --background --factory-startup --python-exit-code 1 --python tools/three/atlas_blender.py`. Save manual changes separately first. Its studio materials and 13 physical anchors use the same data. Godot handles live lighting, country highlights, pin visibility and label placement separately.
- After staging, compiling and importing the client, use `node tools/three/career.mjs --test --render --atlas` to send real mouse events through the viewport. It selects each market by label, checks the inverse transform and occlusion, drags, zooms, recenters and captures the career views. Use `--test --render` for the service and retry flow. Captures are in `run/models`.

## Crew and competition

- Each human takes one duty. A [player-run venue](../apps/server/src/crew.ts) starts with two slots each for Server, Cook and Host / Busser and one each for Dishwasher, Manager and Chef. The owner can work a duty. [NPC venues](../apps/server/src/npc-venues.ts) can staff larger crews. The live shift adds a Bartender position for each usable well. Check the actual slots, their NPC coverage and any crew reservations before offering a handoff.
- The host seats a party. Greeting and drinks lead to the meal order, prep, cooking, plating and delivery. The onion steak duo repeats from prep for grilled tomato. Follow-up, dessert and payment return to the server. A host reset closes the visit. Extra guest requests run separately.
- [Prep](ACTIVITIES.md#prep-and-training-only-shifts) uses the first five minutes of every newly started work booking. Keep the scheduled end time. A clocked-in titleholder or Manager can declare a one-hour shift training-only before public opening. Verify the restaurant’s New York start month, including prep across midnight. A new employee shift at an inactive NPC employer gets a full booking. Existing crews share their original clock. Walk-in guests can activate an idle NPC restaurant directly.
- [Practice](ACTIVITIES.md#train-during-open-service) is free. During live play, put down carried work, sit at an empty table and train from that seat. Check `trainingTables` before seating guests. Browsing, retries and scoring share the same reservation. Confirm that standing up, clocking out, disconnecting and closing each free the table. Practice creates no paid ticket, sale, supply expense or direct XP. Verify [rested XP](CAREER.md#rested-xp) refills to 1,000 on the first successful exercise per character per shift and is spent only on live tickets.
- Check [kitchen stock](ACTIVITIES.md#order-kitchen-stock) before public opening. Buy a mixed shipment for an empty player restaurant and replay it. Expect one treasury debit and one delivery. Restart the server with an order pending. Verify it arrives once at its due time and that leftovers persist. Race two cooks for the last piece. Only one start may spend it or occupy a burner. Confirm ingredient settlement credits the prepaid cut once.
- Buy one strip loin with no ready steaks. Verify that new guests cannot order steak. Have two employees [portion the last package](ACTIVITIES.md#portion-meat). Expect five steaks and one 10 XP Cook Mise award. A retry of the successful batch must leave both counts unchanged. Check that the first two cuts in the sample cook at different speeds.
- Check [live burner capacity](ACTIVITIES.md#read-kitchen-timing) against installed, usable ranges. Preview the guest’s finish and standard time. Select a thickness before heating. Compare a −12% cut and a +12% cut with the same finish and verify the thinner cut browns sooner. Starting a pan should leave the dial idle. Confirm switching pans preserves the cuts, angles and server start times. Leaving the grill keeps the burner occupied. [Practice pans](../apps/server/src/practice-grill.ts) share a training table but use no live burners or kitchen stock. Check that returning to the menu cancels the practice pans alone.
- Check [one egg timer per crew](ACTIVITIES.md#shared-egg-timer) with two employees. Verify a working Premium or Iconic range supplies it automatically. Without one, purchase it once through **Closet**. A second wind should lose to the earlier input. Verify a set alarm survives the setter clocking out and never reaches another shift. See [egg-timer.ts](../apps/server/src/egg-timer.ts) and [its tests](../tests/egg-timer.test.mjs).
- Use `GET /v1/restaurants/:id/crew` for the private team and public competitors. Only employees and the owner can see this roster. `GET /v1/regions/:id/restaurants` exposes aggregate market figures. [market.ts](../apps/server/src/market.ts) counts NPC party sizes across shifts by region and five-minute window. A departure frees capacity and leaves the arrival spent. A shift reopening cannot refill the pool. [S13 and S14](design/SERVICE.md#s13--convert-performance-into-demand--career) cover the arithmetic.
- `guest.challenge` accepts one of five requests, one of five dimensions, an intensity and an optional untouched task from that party. [rivalry.ts](../apps/server/src/rivalry.ts) owns the price rounded to 50 cents, 45-second cooldown, visit/party/shift caps and counterplay. Costs come from the guest's wallet. Only completed work contributes evidence. The same restaurant cannot purchase its own challenges.
- The server sets the moving target using the ticket timestamp and phase. Apply S10 scoring, then check [training modifiers](CAREER.md#character-growth). The common input still serves all roles.
- Rival credit requires three completed human tickets across the crew, one reviewed party and the current opponent's mean quality threshold.

## Form, Function and Upkeep

| Category | Form | Function | Cost unit |
| --- | --- | --- | --- |
| Plot | Relative customer draw | Access, arrival satisfaction and furniture wear | Land upkeep each settled shift |
| Indoor furnishing | Ambience, comfort and community | Cleanability, reliability and service strength | Authored rate or 0.4% of price each shift, plus separate cleaning and repair costs |
| Floor | Ambience projection | Sanitation projection | Distinct painted cells. Fatigue, wet traffic and local wear remain [proposals](SHIFT_TRADEOFFS.md) |
| Tabletop and outdoor items | Ambience | Service support | Per shift |
| Personal cars | First-hour XP | First-hour XP, route access and travel time | Monthly per car |
| House fleet | Appearance | Route access and travel time | 1% of list price monthly per vehicle |
| Signs and fixed displays | Delivery quote bonus | — | 1% of list price monthly per item |
| Personal gear and shared work tools | Appearance is separate | Stat ratings and bonuses on matching tasks | Monthly 2% of list price prorated by ownership, 1% for denim |

[ratings.ts](../apps/server/src/ratings.ts) is shared with the catalog tools. Keep the zero-to-ten comparison fields simple. Read underlying values at the appropriate gameplay event. A $9 click pen costs $0.18 for a full month or $0.09 for half a month, however many orders the worker takes. [Ownership changes](../apps/server/src/personal-upkeep.ts) determine the final bill.

**Verify limited editions.** Run `node --test tests/gear-editions.test.mjs tests/world-shop.test.mjs` after building. The World shop cycles through 28 personal editions in 28 New York dates. The restaurant buys the seven Epic tools in Closet. Every fourth offer is an orange item with three copies. The other offers each have ten purple copies. Check that two distinct purple pieces from one set activate both effects. A third or fourth piece adds its rating only. An orange item works on its own. Cover another station and check the task’s `edition` score against its activity tags. Spares incur upkeep and never add another effect.

For a personal delivery, split the quoted gross 70% to the driver and 30% to the venue. A $27 lunch pays $18.90 and $8.10 respectively. Choosing another eligible car for that trip leaves the split unchanged. [Personal vehicle upkeep](CAREER.md#choose-a-car-and-gear) is billed monthly. Signs and fixed displays can add up to 35% to the quote. Parked cars leave it unchanged. A dispatched vehicle keeps its bay. A house fleet delivery credits the venue with the entire quote. Bill each purchased fleet vehicle, sign, display and cleaning tool at 1% of list price per month, prorated for time owned.

Function gates neighborhood, office, wedding and chilled deliveries at 1, 4, 7 and 10. Each point above 1 saves 5% of the base duration. A neighborhood lunch takes 120 seconds at Function 1 and 90 seconds at Function 6. These are fixed jobs. Recipe stock, physical transfers and road simulation remain open.

## Data and save contracts

- [plots.ts](../apps/server/src/plots.ts) issues nine deterministic offers in `GET /v1/bootstrap`. Send `POST /v1/restaurants` with `name`, `regionId`, `site`, `concept`, `style`, `plotId`, `ownerOptIn: true` and optional `finance: true`. Recompute the offer using the authenticated character. Save a copy to `restaurant_plots`. Cash pays the full price or the deposit rounded up to 20%. The house starts with $8,000. Credit starts at zero APR with a $50,000 principal limit. Monthly capitalization may take the balance above that limit. Closeout pays up to $250 of principal from available treasury. [Account bankruptcy](ECONOMY.md#weeks-without-funds) leaves plot ownership, employment and loan terms unchanged. Employees cannot draw the loan, clear land or accept the debt.
- [layout-service.ts](../apps/server/src/layout-service.ts) owns indoor cells and connections. The owner uses `POST /v1/restaurants/:id/layout/expand` with initial `width,height` in half-metre cells on vacant land. Start at the northwest corner with at least 8 × 8 cells. An extension sends `fromWidth,fromHeight` and `addWidth,addHeight` on release. Reject stale dimensions. Charge $18 per new cell, add a door and protect both approaches. East and south strips grow up to 12 cells per drag.
- `PATCH /layout/floor` accepts `surfaceId` and `area` with `x,y,width,height`. `PUT /layout/walls` accepts `x,y,edge,wallStyleId,openingType,rotation,length`. The length defaults to one edge and runs toward increasing x on north or south edges and increasing y on east or west edges. Recalculate the charge for changed parts only. Apply a complete stroke or reject it. Test with `node --test tests/studio.test.mjs` after building the server.
- [parking.ts](../apps/server/src/parking.ts) validates `/layout/lot` actions `place`, `move`, `swap`, `remove`, `clear`, `borrow` and `repay`. Use metre coordinates `x,z` on a quarter-metre grid and rotations 0, 90, 180 or 270. The studio posts a zero-based `bay`, `slot: "space"`, `replaceSku` and `sku` to `/layout/parking` for standard or accessible markings. Older `front` and `side` records remain visible. The studio sends `remove: true, clearFittings: true` to retire an entire empty bay. A vehicle reservation blocks removal. `/layout/objects/:objectId/fitting` accepts a compatible tabletop on F002 or F018. Swaps charge full price and removal gives no refund.
- [supplier.ts](../apps/server/src/supplier.ts) handles `POST /v1/restaurant/supplier` with `restaurantId` and `action` set to `view`, `buy`, `select`, `store`, `send`, `collect` or `clean`. Send `sku` and `route` where appropriate. `POST /v1/character/garage` handles personal vehicles with `park` and `home` for commuting. Validate eligibility, ownership and money inside the transaction. One outstanding order per fleet and one per driver. The quoted payout and return time survive restarts. Cleaning shares a recovery interval across tools. The monthly bill includes cleaning equipment even when stored.
- [creator.ts](../apps/server/src/creator.ts) validates the creator record for `PATCH /v1/character/appearance`. Send a `creator` object containing zero-based `head`, `hair`, `tone`, `beard`, `top`, `apron`, `legs` and `shoes`, booleans `broad`, `earrings` and `towel`, and six-digit RGB strings without a leading hash for `primary`, `secondary`, `hair_primary` and `hair_secondary`. The server rejects extra fields. Keep public appearance independent of balances and ownership. Online trays and tools come from equipped item IDs. The studio saves a separate practice wallet. The older local hair swatch is converted on load.
- [world-rules.json](../packages/game-data/core/world-rules.json) sets personal starting cash and walk speed. The new pace is two half-metre cells per second, down from 4.5 cells per second. The studio loops at 110 steps per minute. A live stride advances by distance travelled divided by 1.08 m. The loaded foot is stationary relative to the ground during flat stance. Keep the hand level while serving. Recheck task deadlines after movement changes.

## Art coverage and rebuild

[Opening list](../planning/OPENING_LIST.md) and [illustrated catalog](../artwork/supplies.html) cover 264 supplier families in 19 departments. Each offers three grades and two styles. The 59 working families comprise seven fleet, three display, seven signs, fourteen cleaning, twelve personal vehicles, six parking fittings, four tabletop and six outdoor families. The other 205 use proposed effects. The shapes share recipes. Some variants differ mainly in trim or materials. Seven cleaning contacts are rehearsed. A motion ID alone does not mean a worker animation is integrated.

The six [editable Blender projects](../artwork/source) contain the rebuilt library, Fine contour, studies, 252 operations collections, 12 vehicle collections and six land obstacles. Blender 5.3.1 reopened them successfully. The audit checks missing dependencies and geometry fingerprints. The Godot walk and game gestures also need their scripts. Back up manual changes before running generators. Generated GLBs and native objects share input arrays. Regenerating does not import manual edits.

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/three/check-sources.py
node tools/three/operations.mjs
blender -b --factory-startup --python-exit-code 1 -P tools/three/operations.py
blender -b --factory-startup --python-exit-code 1 -P tools/three/operations.py -- --garage
blender -b --factory-startup --python-exit-code 1 -P tools/three/operations.py -- --land
godot --path artwork/3d --disable-vsync --script ../../tools/three/supply-sheets.gd
node tools/three/supply-book.mjs
node tools/three/shop.mjs
npm run verify
npm run smoke:server
godot --headless --path apps/client-godot --import
node tools/three/career.mjs --test
node tools/three/career.mjs --test --render
node tools/three/try-restaurant.mjs --test --market
node tools/three/owner-fixture.mjs
node tools/three/live-fixture.mjs
godot --headless --path apps/client-godot --script ../../tools/three/check-live.gd
godot --headless --path apps/client-godot --script ../../tools/three/check-supplier.gd
```

Use `--render` on the single-client fixture to capture real views. The five-profile test covers shared service and independent pay. [Wardrobe checks](MODEL_HANDOFF.md#checking-the-fit) cover 576 swaps, 420 face and hair pairings and 175,126 compatible garment pairs across 98 poses. Supplier checks load 1,584 choices and sample 1,344 palm targets. They cannot certify every contact or cloth transition.

## Next playable work

Use [the checklist](POLISH.md) for current status. Retest contested claims, tray pickup, seat-specific handoffs, refires and settlement after any service change. Check that a rejected drink stays on the tray and an accepted remake cannot bill a diner twice. See [shared-state regression coverage](design/PLAYTEST-DEC20.md#shared-state-review) and [the bar service replays](performance/SERVICE-CAPACITY.md).

The [mixed-room run](performance/DEC20-SOAK.md) still shows occasional stalls over 40 ms. Keep the diner limit in place. The sustained Internet trial was deferred. Use an isolated world when that work resumes and keep the rehearsal controller off the public network. Measure map updates, receipt latency and simulation cost separately.

## Maintain the book

The [printable book](../output/pdf/RRO-Game-Design.pdf) records an earlier design. Its [generator](../tools/design/book.py) still expects 89 activities. The December 20 runtime loads 88 working-duty activities, including Bartender, and assigns the owner a regular duty. Reconcile the activity mapping and counts before issuing a new edition. The generator reads [SERVICE.md](design/SERVICE.md), [DRILLS.md](design/DRILLS.md) and [the game packs](../packages/game-data/core). Run `python tools/design/book.py` with ReportLab, Calibri and Georgia installed. Set `RRO_BOOK_FONTS` to the font folder if needed. Verify the contents links and review the rendered book before committing.
