# Homes and restaurants on the regional map

Each [region](CITY_GEOGRAPHY.md) uses one address from the Homes app through the street sign, sale, shared property record and return trip. A sign quote includes the region, survey revision, lot, address, dimensions and exact sign point.

## Player route

1. Start in the region. Homes compares the closest available addresses by property type and size. Filter for flats, houses or land and use Maps to follow directions to a sign. Viewing a listing never charges for the property. Owners returning to large properties can route to the nearest exterior door from the sign.
2. Walk through the property before buying. The public stairwell connects the lobby to three apartment landings. Each floor above the lobby has its own unit, lease and keys.
3. Return to the sign on foot to review rent or purchase terms. The server checks the session, position, survey revision, model, vacant floor, quote and current housing version. A tenant can convert the exact same lease through Homes without moving or losing their keys.
4. Walk onto the owned deed and press B to build. Apartments keep the shared stairs and exterior outside the private editor. Detached houses and manors can open their foundations for alterations. Empty land starts bare. The editor opens at the player’s position. Drag a floor across the grid or use Shift and click to fill an enclosed room. A custom garage needs four metres across and seven metres behind the opening.
5. Pack or rearrange the original furnishings as needed. They belong to the address and have no resale value. Personal pieces move with their owner. Releasing the home cancels access and frees the unit.
6. Walk indoors to host friends. Aim at a chair, armchair or sofa and use the interact key to sit. Look around with the mouse. Move, click, interact again or press Esc to stand. Aim at a bed to rest and set a wake-up point. Reconnecting puts you beside the bed.
7. Approach a wardrobe at your residence to hang, pack or wear clothing. Other visitors see the confirmed outfit and a fitting gesture.
8. Aim at a drawer, washer, tap, toilet, bedside light, floor lamp or TV and use the same interact key. A wash can pause, resume and finish with a clean stack of towels. Turn on the TV up close, then point at its screen and scroll to switch between local weather and the reef. A seated viewer can tune a visible TV within eight metres. These fittings run locally while the room is loaded. They reset when it unloads. Kitchen stock and cooking still need a connection to the household session.

## Dealership visits

Choose a dealership in Maps. At its directory, locate an offer, walk to the actual car and press E to inspect it. **Sit inside** opens a driver's view with the selected trim, gauges and mirrors. Look around with the mouse. Press E to step out, or W or S to start driving. **Test drive** goes straight to the regional driving camera. Return to the original lot and stop with room beside a door. Press E to hand back the keys. A purchase remains a separate, confirmed transaction.

The loaner leaves its display bay. Other drivers share that availability, including when the car travels beyond their view. A trial has its own meter and can start with an empty personal tank. The parked vehicle stays put. Returning the keys saves the pedestrian's exit point. Reconnecting mid-drive resumes on foot at the dealership and releases the display.

Run `node tools/three/check-city-client.mjs --dealer` with the headless Godot executable in `GODOT`. The connected check walks from the directory to the car, inspects the cabin, exits, drives the loaner, rejects a moving return, returns the keys, verifies the empty personal tank and buys a car. `node --test --test-name-pattern="dealer|regional display" tests/city-services.test.mjs` checks availability, repeated replies, session and delivery changes, parking and mileage rejection, reconnect, sale and lift behavior. The cabin finish, rear views and simultaneous player views still need a rendered check.

## Visitors and locks

A reusable key permits repeated entries. A single invitation gives a visitor 30 minutes to enter. Passing the sign, climbing the stairs and visiting another floor leave it unused. The first accepted position inside the invited room starts the visit. Leaving ends it. A full home keeps its eight guest places and leaves a waiting visitor's invitation available.

Revoking access while someone is inside leaves them a way out. The server stops sharing private changes, and the visitor's last view lasts until they clear the threshold. Returning after a lock change places them on the public landing or in the yard. A normal departure ends access immediately. A dropped connection expires after 20 seconds. The client sends a position when it crosses a guest threshold. Extremely short crossings between accepted positions still need a network interruption check.

Sitting, fitting and resting use the regular position reports. Nearby visitors on the same private floor see the avatar at the matching furnishing. The server checks the current room, layout version, furniture type and reach before sharing the activity and furniture ID. A visitor can sit. A resident can change clothes and a permanent key permits setting a bed. The player's walking position stays where they stood before sitting down.

The server reserves one place per chair, armchair or sofa when the player interacts. It confirms the seat before the camera moves. A repeated request from the sitter succeeds, while another player gets a message that the seat is taken. Standing, walking, losing access or leaving frees the seat. Eight seconds without a position report also frees it. A late heartbeat alone cannot take the seat again.

## Boundaries and prices

A single half-metre grid covers every private deed up to 500 × 500 m. The legal corners determine the coordinates. Walking around changes where the editor looks. It never moves existing construction. Place a house, a workshop and detached garage anywhere inside that boundary. Buildings share the deed and sale. The garage reserves seven metres of turning space ahead of the door, clipped at the deed edge. A drive can turn beyond that. The current plan still has one designated garage bay and one shared stair shaft.

The saved floor contains only finished tiles on large plots. From 1,024 paved tiles per floor, the editor, server and database group adjacent matching finishes into strips. Each strip stores its offset, length and material. Empty stretches have no furniture, floor texture or upstairs slab. To check paths, the editor collapses uninterrupted runs of empty rows and columns, preserving every wall, stair and object footprint. Each exposed edge can lead into the yard. The server validates those paths independently and charges for changed finishes. Only enclosed space counts as entering a home with an invitation.

Private deeds include the first 56 × 56 m in the base price. The current estimate adds 35,000 to the reference purchase price and 450 to monthly reference rent per additional equivalent square, prorated by area. Apartment tenants share the land and incur no extra area charge.

The region's cost index and a local land factor apply to new quotes. The factor ranges from 0.75 on open ground to 1.40 among dense apartment blocks. It samples the surrounding 320 m in each direction and weights nearby streets most heavily. A detached house counts once, a walk-up counts its one to three households and vacant land counts zero. It uses the survey so a neighbour logging out or selling cannot change a pending quote. Check affordability against player earnings before release.

## Shared construction tools

Walk onto a property you own and press **B**. On a commercial lot, the studio opens over the current street. Closing it returns you to the same position and camera. The restaurant management screen uses the same studio.

Drag a rectangle to lay a floor, or Shift-click an enclosed room to fill it. Drag along an edge to build a partition. Shift-click with a wall finish to paint the room's solid walls. Openings separate rooms and keep their function. Release in the selected room to apply the stroke. Use **Ctrl+Z** to undo, **Ctrl+Y** or **Ctrl+Shift+Z** to redo and **Ctrl+S** to save. Both editors keep up to 64 undo steps.

The editors share the construction brushes, room boundaries, history and shortcuts. The server uses the same geometry for rotated furniture, wall edges, crossings and doorway cells. Each property type still has its own inventory and ownership rules.

The restaurant plan combines interior floors, walls, openings, placements, moves and sales into one quote. Cancelling a new purchase removes its cost. Selling existing equipment credits its current resale value where eligible. The restaurant pays from its treasury only when the server accepts the whole plan. A changed layout, insufficient funds, occupied equipment or an invalid arrangement can block a save. A rejected save keeps the draft open. **Discard** asks for confirmation, then reloads the saved plan. Back requires you to save or discard first.

Lay floor tiles anywhere within the deed. Leave undeveloped ground between buildings, connect entrances with paving, and place outdoor furniture and parking in the same plan. On the ground floor, bare land remains walkable. The entrance must have a clear route to the street. Customers and crew avoid marked parking, solid yard objects and stair openings. An entrance inside a sealed courtyard cannot serve as the public entrance.

The studio supports four levels. Upper tiles need support below, and adjacent levels connect with a north–south flight measuring three by eight tiles including its landings. Players, guests and staff use these stairs. Place dining tables and working equipment on any connected floor. Keep both landings clear and leave room on the working side of each station. The game checks routes from the street entrance before accepting the layout. A server standing one floor below a table cannot serve it through the ceiling.

## Construction checks

- Run `node --test tests/commercial-site.test.mjs tests/commercial-walk.test.mjs tests/city-guest-parking.test.mjs` after building the server. These check saving, reopening, cost and rollback, stair travel, approach routes, and changing a parked or reserved bay.
- Run `tools/three/check-commercial-studio.gd` and `tools/three/check-commercial-paths.gd` with headless Godot. The latter verifies every cell in a detached, irregular floor plan against the merged vehicle collision shapes.

- Run `node tools/three/check-city-client.mjs --studio` with the headless client. It enters from the street, attempts to leave with a dirty plan, saves a floor and verifies the server record, the rebuilt room and the original street view and position.
- Run `node --test tests/layout-draft.test.mjs` against the built server. The headless Godot checks `tools/three/check-restaurant-studio.gd` and `tools/three/check-restaurant-draft.gd` cover palette input, room boundaries, pricing, undo, redo, rejected saves and retries.

- Build the server and run `node --test tests/city-*.test.mjs`. These tests exercise competing claims, stale requests, price and availability changes, private layouts, keys, conversion and release, house extensions, manors, parking and a garage saved near the edge of a large plot. Reopening the database must restore that exact foundation. A public response must omit private furniture and inventory.
- Set `GODOT` to the Godot 4.4 console executable. Run `node tools/three/check-city-client.mjs us-mid-atlantic` and substitute each other region ID. All 13 completed the headless trip through Maps, a physical tour, purchase at the sign, editing, saving, reopening, finding the car and parking. These runs used a local server and temporary accounts.
- Run the same command with `--host` instead of the region ID to see the public shift, walk to the host, join as a guest and return to the sidewalk. With `--work`, selecting an existing job sets directions. Shift controls open at the stand. Cancelling returns to the same venue. With `--invite`, a second player grants a single visit. Walking across the threshold consumes it and walking out locks the apartment again.
- `node tools/three/check-city-access.mjs` exercises multiple households in one building, losing a key inside an apartment, reconnecting after a lock change, editing a 500 m deed, pricing and undoing floor strokes, moving between floors, walking all four sides of the lot and entering a detached garage. It checks the enclosed footprints of a 36 m workshop and a separate cottage at the opposite edge.
- After the access check, run `godot --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-city-devices.gd` against its saved fixture. This checks actual furniture targets in a mounted apartment, including reversing a drawer, interrupting laundry, changing channels from a seat, freeing an unseen TV feed, taps, flushing, lamps and losing access. The separate `check-home-interactions.gd` test covers the original home builder.
- Use `--first-family` and `--first-view` to verify onboarding. The `--furnish` scenario walks upstairs, sits in a chair, looks around, stands up, closes the wardrobe while a receipt is pending, reopens it, wears a shirt and returns to the bedside after reconnecting. It checks the visiting avatar's transforms for all three interactions. The housing server tests independently cover competing sitters, retries, disconnects and who sees those gestures across floors, keys and revocation. The `--clinic`, `--relay`, `--dealer` and `--pier` runs check the regional stops with real actions.
- A saved annex was exercised with a street observer, two employees and a live test shift. The observer tracked the worker's climb, landing and descent. See [regional release checks](WORLD_PASS_HANDOFF.md#regional-release-checks). Visual multiplayer review, garage driving and installed-client checks remain open.
