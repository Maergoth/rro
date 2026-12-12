# Opening a restaurant

## Play the first loop

Use Node 24+, Godot 4.4.1 and two terminals at the repository root. Run `npm ci` for a clean checkout. Run `npm run build`, then `npm run dev:server`. Start the client with `godot --headless --path apps/client-godot --import` followed by `godot --path apps/client-godot`. The development server defaults to loopback. Use an isolated database for playtests.

1. Create an account. Try Face 12, Undercut and two hair colors. Try both builds. In **Shop**, select Server, buy Balanced Service Pen and equip it. The $9 purchase leaves $34,991 from the initial $35,000. Role inventory purchases are immediate. Save the look, choose a region and log in again.
2. Take a server job and clock in. Use the movement keys, turn the camera with Q and E, and switch to the overhead grid. Compare the selected character with the creator. State and gear come from the active shift role. Changing the role filter in the shop only previews that kit.
3. Found a restaurant and return home. Choose **Restaurant supply & deliveries**. Buy a cargo bicycle and a chalkboard menu from the restaurant treasury. Each acquisition becomes active in its own slot. Choose another owned option with **Set active**.
4. Send a neighbourhood lunch. The server charges the trip cost and marks the fleet vehicle away. The base bicycle carries two bags and has three kilometres of range. The two kilometre trip takes twelve game minutes, or three real minutes at 4×. Collect once after the timer ends. A display vehicle stays parked while a delivery runs. Only a refrigerated truck can take the chilled route.
5. Try a string mop or scrub sponge. Select **Inspect selection** for the hand contact rehearsal. **Clean** costs $2 per pass, raises sanitation to a maximum of 100 and starts a shared recovery interval. The preview can play without committing a purchase.

![A live owner delivery](../artwork/review/dispatch.png)

## Coverage and decisions

| Inventory | Current use | Next check |
| --- | --- | --- |
| 607 base models and 3,668 game PNGs | 229 furniture definitions with paired designs, construction, inventory, staff, props, floor and UI assets. The 40 activity and skill symbols remain 2D. | Inspect packed exports, wall visibility and crowded movement on a second machine. |
| 61 wardrobe parts | Creator and live staff share one skeleton. Twenty numbered faces, 21 hair selections, four color channels and a fixed head ratio. | Character geometry is provisional. Preserve painted features, palette keys, silhouettes, role IDs and equipment contacts during replacement. |
| 252 supplier families | 18 departments, six options per family. All 1,512 models load in the studio. Each family has a Blender collection, contact sheet, nominal dimensions, prices and motion target. | Review the [opening list](../planning/OPENING_LIST.md) against a specific menu and premises. Ingredients are representative. Individual regional recipes, regulation-specific equipment and every brand or consumable size remain open. |
| 31 owner families | Seven delivery vehicles, three display cars, seven sign choices and fourteen cleaning tools. One active item per slot and restaurant. | Test multiple venues per owner and verify economic tuning before expanding capacity. |
| 221 review families | These appear in the book and supplier viewer. Their effect numbers are proposed. Each item uses a shared shape recipe with tier details. Some options differ mainly in trim, proportions and material. | Give each family an actual use event, resource cost and collision treatment before enabling purchase. |
| Seven staff previews | String mop, microfiber mop, push broom, upright vacuum, scrub sponge, scouring pad and cleaning cloth. | Verify full-body clearance. The actor previews are local. Cleaning currently applies through a server command. |
| Other action targets | Wheels, hinges, rotors and portable items use shared object motion. Placement and some action IDs are static or schematic. | Author staff contacts, ingredient state changes, delivery handoffs and seated transitions for the chosen replacement actor. |

The recipes and balance numbers are design choices for this branch. An owner can activate one fleet vehicle, display, sign and cleaning implement at once. The parking strip is visual space outside the playable grid. No player path crosses it. A displayed car contributes its curb appeal and a sign contributes its walk-in value as percentage points on the delivery fee at dispatch. The fleet's bag capacity, range, cold storage, trip fee and time affect routes. Durability, fuel-use scores, lot space and other secondary stats are proposals. There is no wear simulation yet. The four fixed delivery offers do not consume cooked dishes yet.

## Data and save contracts

- [creator.ts](../apps/server/src/creator.ts) validates the creator record for `PATCH /v1/character/appearance`. Send a `creator` object containing zero-based `head`, `hair`, `tone`, `beard`, `top`, `apron`, `legs` and `shoes`, booleans `broad`, `earrings` and `towel`, and six-digit RGB strings without a leading hash for `primary`, `secondary`, `hair_primary` and `hair_secondary`. The server rejects extra fields. Keep public appearance independent of balances and ownership. Online trays and tools come from equipped item IDs. The studio saves a separate practice wallet. The older local hair swatch is converted on load.
- [world-rules.json](../packages/game-data/core/world-rules.json) sets personal starting cash and walk speed. The new pace is two half-metre cells per second, down from 4.5 cells per second. The studio loops at 110 steps per minute. A live stride advances by distance travelled divided by 1.08 m. The loaded foot is stationary relative to the ground during flat stance. Keep the hand level while serving. Recheck task deadlines after movement changes.
- [supplier.ts](../apps/server/src/supplier.ts) accepts `POST /v1/restaurant/supplier` with `restaurantId` and one of `view`, `buy`, `select`, `send`, `collect` or `clean` as `action`. Include `sku` for item actions and `route` for dispatch. Resolve each SKU from [operations.json](../packages/game-data/operations.json) on the server. Route data, payout and availability come from the server. A restaurant can have one outstanding delivery. Repeated collects, duplicate purchases and insufficient funds roll back. The dispatch row persists across restarts. The active selections appear in `restaurant.frontage` in snapshots.
- Existing databases receive `creator_json` on characters and tables `restaurant_supplies` and `restaurant_dispatch` at startup. The original character color columns remain usable. The established role shop and inventory endpoints still own gear and cash. Current shoe purchases select one of two fitted footwear meshes and the serving tray uses the rigged tray. Check handheld, apron, headset and glove placement visually, especially in simultaneous loadouts.

## Rebuild the art and run checks

The art lives in editable Blender files and code. The generator emits Blender objects and GLB buffers from the same mesh arrays. Direct manual changes to a .blend file are not imported by the generator. Save manual variations separately. Run the following from a clean checkout after changing the recipes.

```sh
node tools/three/operations.mjs
blender --background --factory-startup --python-exit-code 1 --python tools/three/operations.py
godot --path artwork/3d --disable-vsync --script ../../tools/three/supply-sheets.gd
node tools/three/supply-book.mjs
node tools/three/shop.mjs
npm run verify
godot --headless --path apps/client-godot --import
godot --headless --path apps/client-godot --script ../../tools/three/check-supplier.gd
node tools/three/owner-fixture.mjs
node tools/three/live-fixture.mjs
godot --headless --path apps/client-godot --script ../../tools/three/check-live.gd
```

Set `GODOT` to the console executable if `godot` is missing from PATH. Add `--render` to the owner fixture for screenshots. The fixture uses an in-memory database and loopback. The [wardrobe checks](MODEL_HANDOFF.md#checking-the-fit) cover 576 swaps, 420 face and hair pairings and 175,126 compatible garment pairs across 98 poses. The supplier test loads every variant and samples 1,344 palm targets within 3 mm. Neither test proves that every tool misses every garment in every frame. The source alpha has no newly verified Windows export.

## Next playable work

1. **Fulfil an order from stock.** Connect one office lunch to a recipe, sealed container, shelf and courier. Reserve stock, recheck it on dispatch and release it on cancellation. Debit once. Test two clients competing for the same order, timeout and a restart before collection.
2. **Walk to the work.** Use the existing server collision rules and the RRO-101 layout cache plan. Define an approach cell and service direction on each enabled station. Keep a blocked path from consuming stock. Validate aisle occupancy and turning clearance on all four axes.
3. **Make contact matter.** Start with one spill. Claim a mop, play the handle stroke and fire the sanitation event at contact. Check the claim on the server. Recover cleanly if the tool is removed or a worker disconnects. Reuse this structure for the dish station and sponge.
4. **Expand purchases by department.** Receiving, cold storage and pantry come first, followed by prep, hot line, drinks and service. Require a measured cost, capability, failure state and effect for each new item. Compare demand, food waste, staff effort and margin for Patchwork, Service and Signature before promoting more preview stats.
5. **Verify the destination build.** Package GLBs as raw buffers, load the staged supply index in a clean export, repeat the owner and employee flows with two clients, then check server restart, camera turns, departures and failed purchases.
