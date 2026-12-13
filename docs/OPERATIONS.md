# Crew, property and supplier handoff

Start with the [implementation guide](GAME_DESIGN_DOCUMENT.md). The [34 contracts](design/SERVICE.md) specify live and proposed rules. The [47 acceptance cases](design/DRILLS.md) cover 89 activity IDs. [The printable book](../output/pdf/RRO-Game-Design.pdf) is generated from both files. The client uses Godot, the simulation uses TypeScript and the server stores state in SQLite.

## Play the first loop

The repository has four distinct entry points. Use Node 24+ and Godot 4.4.1. Windows launchers use the local Godot binary if available, then the `GODOT` environment variable or `godot` on PATH. Start from an extracted, writable checkout. The launchers can install missing Node packages.

| Entry point | What to test | Lifetime |
| --- | --- | --- |
| [Play alpha](../Play%20alpha.cmd) | Dinner Rush, role selection, map, ready check, guests, timing, results and retry | One host process and a fresh in-memory world |
| [Join alpha](../Join%20alpha.cmd) | A second account for another worker or a visiting rival on the same PC | Open in the lobby. Closing the host ends the session |
| [Try ownership](../Try%20ownership.cmd) | Start with a $35,000 wallet, pick a property, build and open | Disposable |
| [Try restaurant](../Try%20restaurant.cmd) | A furnished house, a sports car, commercial vehicle, anchors and deliveries with extra practice money | Disposable |

For the persistent game, run `npm ci` and `npm run build` at the root, then `npm run dev:server`. In a second terminal run `godot --headless --path apps/client-godot --import` and `godot --path apps/client-godot`. Default host is loopback. Create a character, save appearance, choose a home region, then use Find Work or Become an owner. Job applications currently hire immediately. Employees clock back into the same restaurant. To challenge another house, join its live shift as a guest while employed in the region.

A full account shift currently runs four real hours. The long-term crew booking is a separate 60-minute design. Dinner Rush shares the actual server's task and review logic with a three-minute cutoff. The [rehearsal controller](../apps/server/src/rehearsal.ts) is injected only by [alpha.mjs](../tools/three/alpha.mjs) into its temporary local database. It sets jobs and grants a furnished house for the round. Never wire it into the persistent launcher. `run/alpha-port.txt` contains only a local port. Tokens stay in the child environment.

## World atlas

The shared MMO layer is the map of addresses and restaurant placements. The server can host many small shifts on that map. One shift has ten duty slots and two visiting seats. Joining one shift never increases the capacity of any other. The standalone alpha is local and disposable.

- Load `GET /v1/world`. Each playable region includes `capacity` and `sites` with cell, ID, public name, concept, rating, NPC flag and current service flag. The [district board](../apps/client-godot/scripts/district.gd) refreshes visible career data every eight seconds. A map viewer needs no duty slot. The land shader and hit test use the same enabled-country mask.
- Use the integer `site` in a property purchase. A1 is 0 and J7 is 69. An omitted address chooses the first vacant cell for older clients. A conflict returns 409. Reload the board, pick an available address and reconfirm. The address, restaurant, personal debit and loan commit together. Failed houses release their site.
- [Opponent selection](../apps/server/src/opponents.ts) takes the nearest three unbeaten NPCs, then fills spare positions with previously beaten NPCs. Distance is horizontal plus vertical steps, then lower cell index. Seed 130 NPCs across 650 addresses. Keep three NPC employers per region open in career and activate extra neighbors as owners open. Practice opens the current three and the crew.
- To change the rehearsal starting cell, the captain sends `{action: "site", region, site}` to `POST /v1/rehearsal` while `plan.canPlace` is true. Validate the active region, check vacancy and clear ready checks. Lock the restaurant's address when service opens. Career purchases use the separate property command.
- Read `plan.target` for the next rehearsal opponent and `challenge.record` for the latest committed attempt. The private crew endpoint also returns `challenge`. Require one review, three human completions in career or three per worker in practice, and 70 / 75 / 80 / 85 quality for opponents one through four. Later targets stay at 85. At three unique wins a career house may send and receive paid challenges. Check both parties before charging. Ordinary visits, NPC employers and invited rehearsal rivals retain their own rules.

The lobby, first home, job browser and report share [market_atlas.gd](../apps/client-godot/scripts/market_atlas.gd). In the lobby, changing the country is a local preview. Only the captain can commit a regional change. This resets everyone's ready state. In career mode, previewing a region changes the supply breakdown. Confirming either sets the first home or opens job listings. A career player's saved region stays put when browsing jobs.

The [globe](../apps/client-godot/scripts/world_globe.gd) renders a Godot SphereMesh with an orthographic camera inside an isolated transparent SubViewport. It redraws on movement, resizing or selection. Longitude increases east and latitude increases north. The [Earth shader](../apps/client-godot/assets/atlas/earth.gdshader) and inverse mouse projection use the same longitude seam. The red, green and blue channels of the lossless boundary texture store land, border and pick ID. Keep its import settings and numeric sampling. A JPEG or lossy GPU compression corrupts picking.

The 13 pins are city anchors within broader gameplay regions. They represent Baltimore, Portland, New Orleans, Toronto, Vancouver, Mexico City, Cancún, London, Manchester, Paris, Marseille, Tokyo and Osaka. They do not define legal or economic boundaries. The server still owns region IDs, licenses, demand, prices and remaining guests. The old percentage coordinates in the world data are unused by this viewer.

- To add a market in an existing country, match its game ID in `HUBS` and set longitude, latitude and the two label directions. Add new countries to the end of both `ORDER` and the compiler's `markets` array, then update the view, flag and tab layout. Check the packed index range before extending beyond seven countries.
- The two 4096 × 2048 texture layers are checked in. Run `node tools/three/atlas.mjs` only to rebuild them. It downloads and verifies three pinned Natural Earth datasets into `run/atlas`. The game runs offline. Background Blender can rebuild the [editable reference](../artwork/source/RRO-Atlas.blend) with `blender --background --factory-startup --python-exit-code 1 --python tools/three/atlas_blender.py`. Save manual changes separately first. Its studio materials and 13 physical anchors use the same data. Godot handles live lighting, country highlights, pin visibility and label placement separately.
- After staging, compiling and importing the client, use `node tools/three/alpha.mjs --test --render --atlas` to send real mouse events through the viewport. It selects each market by label, checks the inverse transform and occlusion, drags, zooms, recenters and captures the career views. Use `--test --render` for the service and retry flow. Captures are in `run/models`.

## Crew and competition

- Each human takes one duty. Two slots each for Server, Cook and Host / Busser and one each for Dishwasher, Manager, Chef and Owner give ten working seats. Two visiting players can join each shift. Vacant roles use NPC service. A second open seat in a human-run role does not add another autonomous operator.
- The host seats a party. Server greeting, drinks, interview and seat order lead to cook heat control and chef inspection. Delivery, follow-up, dessert and split payment return to the server. A host reset closes the visit. Other role queues can add work alongside this chain. Do not advance it for an extra guest request.
- Use `GET /v1/restaurants/:id/crew` for the private team and public competitors. Only employees and the owner can see this roster. `GET /v1/regions/:id/restaurants` exposes aggregate market figures. [market.ts](../apps/server/src/market.ts) counts NPC party sizes across shifts by region and five-minute window. A departure frees capacity and leaves the arrival spent. A shift reopening cannot refill the pool. [S13 and S14](design/SERVICE.md#s13--convert-performance-into-demand--alpha--career) cover the arithmetic.
- `guest.challenge` accepts one of five requests, one of five dimensions, an intensity and an optional untouched task from that party. [rivalry.ts](../apps/server/src/rivalry.ts) owns the price rounded to 50 cents, 45-second cooldown, visit/party/shift caps and counterplay. Costs come from the guest's wallet. Only completed work contributes evidence. The same restaurant cannot purchase its own challenges.
- In the rehearsal the server computes a moving target from the task timestamp and phase. Controlled actions inside the band add eight points. Outside, the action loses at least 22 and at most 58. Risk starts at 43. Off-role assistance costs 18. Repeated or stale phase submissions fail. The twelve existing work presentations are a foundation for specialist games. The rehearsal uses one timed control for all seven roles.
- The crew needs three completed human tasks per working player in aggregate, rounded mean quality at least 70 and one reviewed party. Guests separately see whether pressure landed. Ending early scores actual work to that point. Rehearsal progress survives round changes while the host stays open. A new region has its own house and demand history.

## Form, Function and Upkeep

| Category | Form | Function | Cost unit |
| --- | --- | --- | --- |
| Plot | Relative customer draw | Access, arrival satisfaction and furniture wear | Land upkeep each settled shift |
| Indoor furnishing | Ambience, comfort and community | Cleanability, reliability and service strength | Authored rate or 0.4% of price each shift, plus separate cleaning and repair costs |
| Floor | Ambience projection | Sanitation projection | Distinct painted cells. Fatigue, wet traffic and local wear remain [proposals](SHIFT_TRADEOFFS.md) |
| Tabletop and outdoor items | Ambience | Service support | Per shift |
| Vehicles | Bonus on other offers while parked | Jobs and travel time | Delivery proceeds or per shift for display |
| Worn gear | Appearance is separate | Role-dependent modifiers | Replacement cost spread over completed tasks. Consumables spend units |

[ratings.ts](../apps/server/src/ratings.ts) is shared with the catalog tools. Keep the zero-to-ten comparison fields simple. Read underlying values at the appropriate gameplay event. The $9 click pen costs nine cents per task. Charge upkeep against that task's reward at most, write the inventory event and retain the item.

A personal driver keeps 70% of the quoted gross less vehicle upkeep. The venue keeps the rest of the gross split. Active signs and other cars add up to 35% at dispatch. The moving vehicle loses its bonus while away but holds its bay. A base Vesper has Form 7 and Function 2. A $27 lunch takes 114 seconds and clears $9.70 for the driver and $8.10 for the venue. The base catering van has Form 2 and Function 7. Function gates lunch, office, wedding and chilled trips at 1, 4, 7 and 10. Each point over one saves five percent of base duration. Only a qualifying refrigerated model meets the last gate. These are fixed jobs. Recipe stock, physical transfers and road simulation remain open.

## Data and save contracts

- [plots.ts](../apps/server/src/plots.ts) issues nine deterministic offers in `GET /v1/bootstrap`. Send `POST /v1/restaurants` with `name`, `regionId`, `site`, `concept`, `style`, `plotId`, `ownerOptIn: true` and optional `finance: true`. Recompute the offer using the authenticated character. Save a copy to `restaurant_plots`. Cash pays the full price or the deposit rounded up to 20%. The house starts with $8,000. Credit is interest-free up to $50,000. Closeout pays up to $250 of principal from available treasury. Employees cannot draw the loan, clear land or accept the debt.
- [layout-service.ts](../apps/server/src/layout-service.ts) owns indoor cells and connections. `POST /v1/restaurants/:id/layout/expand` takes initial `width,height` in half-metre cells on vacant land, then `addWidth,addHeight`. The minimum first room is 8 by 8. Charge $18 per cell. Reserve both sides of the new door. The first shell currently starts at the northwest corner. East and south strips are implemented.
- [parking.ts](../apps/server/src/parking.ts) validates `/layout/lot` actions `place`, `move`, `swap`, `remove`, `clear`, `borrow` and `repay`. Use metre coordinates `x,z` on a quarter-metre grid and rotations 0, 90, 180 or 270. `/layout/parking` takes a zero-based bay and `space`, `front` or `side`. The street occupies the south edge. Available bays cost land. Marking, front stop and one side accessory have independent slots. Include `replaceSku` for a replacement. `/layout/objects/:objectId/fitting` accepts a compatible tabletop on F002 or F018. Swaps charge the full replacement cost. Removing a fitting gives no refund.
- [supplier.ts](../apps/server/src/supplier.ts) handles `POST /v1/restaurant/supplier` with `restaurantId` and `action` set to `view`, `buy`, `select`, `store`, `send`, `collect` or `clean`. Send `sku` and `route` where appropriate. `POST /v1/character/garage` handles personal vehicles with `park` and `home` for commuting. Validate eligibility, ownership and money inside the transaction. One outstanding order per fleet and one per driver. The quoted payout and return time survive restarts. The current cleaning action costs $2 and has a common recovery interval.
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
node tools/three/alpha.mjs --test
node tools/three/alpha.mjs --test --full
node tools/three/try-restaurant.mjs --test --market
node tools/three/owner-fixture.mjs
node tools/three/live-fixture.mjs
godot --headless --path apps/client-godot --script ../../tools/three/check-live.gd
godot --headless --path apps/client-godot --script ../../tools/three/check-supplier.gd
```

Use `--render` on the single-client fixture to capture real views. The full rehearsal opens two headless clients and takes three real minutes. [Wardrobe checks](MODEL_HANDOFF.md#checking-the-fit) cover 576 swaps, 420 face and hair pairings and 175,126 compatible garment pairs across 98 poses. Supplier checks load 1,584 choices and sample 1,344 palm targets. They cannot certify every contact or cloth transition.

## Next playable work

Follow [the implementation sequence](GAME_DESIGN_DOCUMENT.md#5-next-playable-work) and S31. First implement Manager dispatch and test an overlapping human claim against the same ticket. Next bind one physical tray to a specific party and seat, block one route with a spill, and verify the rework and cleanup outcomes. Keep stable IDs across the workboard, table, kitchen and bill.

Then add reconnect leases, scheduled roster invitations and regional map subscriptions. Use a persistent test world for separate machines. Never expose the disposable rehearsal controller on the public network. Record map update latency and service tick time independently before setting player limits.

## Maintain the book

Edit [SERVICE.md](design/SERVICE.md) and [DRILLS.md](design/DRILLS.md). The generator takes the seven duty loadouts, branches, activity IDs, action choices and regional data directly from [the game packs](../packages/game-data/core). Run `python tools/design/book.py` with ReportLab, Calibri and Georgia installed. Set `RRO_BOOK_FONTS` to the font folder if needed. It checks activity alignment, counts and page overflow. Verify the contents links and review the rendered book before committing.
