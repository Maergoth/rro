# Tokyo street and roof review

This review used a local Windows Desktop data pack exported from development after 44.1. The installed playtest and the server were left alone. Godot 4.4.1 used Vulkan Forward+ on the RTX 5090, High, 1920 × 1080. The data revision was `district-1-48be5cd719e91b2f`. The camera followed the street scene with the HUD and input off. Cars and pedestrians ran locally. No player login, live shift or server population was involved.

After building the server data and staging the client, set `GODOT` to the Vulkan binary. The regular check runs headless with `node tools/three/check-city-streets.mjs --pairs --activity jp-kanto`. For an approved rendered review, reproduce the matched views with the current exported pack.

```powershell
node tools/three/check-city-streets.mjs --render --pairs --activity --relay --preset=High --out=run/world-pass/review/pack-8 --pack=run/world-pass/tokyo/offline/tokyo.pck jp-kanto
```

The output directory holds the full-size PNGs, camera coordinates, actor counts and local clock in `jp-kanto.json`. Each pair asserts a fixed camera, fixed aim and opposite daylight states. Actors move between shots. Counts refer to loaded actors, including people outside the frame.

| View | What to inspect |
| --- | --- |
| street, 15:30 and 21:00 | Reflected sky, enamel panels, guide paving, shadow near the arcade and warm pools on the kerb |
| overhead, 215 m | Street walls, crossings, the edge of the lit district and gaps between roofs |
| roofs, 85 m | Screen walls, vents, lift rooms and the change to distant silhouettes |
| Takada and Haruno | Residential displays, sale boards, the stair mouth and lit address |
| crossing and upper | Road markings and the same junction from 14.4 m up |
| landing | Warm stair treads, handrail shadows and the view through the stair glazing |
| wet dusk, 18:18 | Glare across the street, rain 0.78 and cloud 0.85 |

## Findings

The `pack-8` and `rtx-1` checks used 26 corresponding views apiece on standard Vulkan 4.4.1 and NVIDIA Vulkan 4.8.dev (49a825dc5). Each engine loaded a separate export of the development client. The camera origins matched within a millimetre. The street, roofs, overhead, wet dusk, Relay canopy and pump views retained the signs, pavement lighting and lit rooms. This comparison used native High without DLSS. The two packs were built during the regional skyline work and are unsuitable for a pixel comparison of international facades.

The number of nearby walkers went from 11 to 20 in daylight and 10 to 17 at night between `pack-7` and `pack-8`. Within the camera frustum out to 60 m the counts went from 1 to 4 and 2 to 5 respectively. Some are occluded. The main avenue still reads as quiet. Deeper window reveals and curtains now shift behind the glass as the eye moves. Lit rooms no longer all draw their blinds. At the distant handoff they keep the same occupancy.

All 123 nearby properties within 185 m had geometry at the street check. After grouping the mailbox slots, the packaged tower check counted 44,133 shell boxes and 1,053 collision shapes across 117 Tokyo towers. The skyline test checked 64 envelopes and a 35-building infill batch of 1,081 instances. It also exercised 25 kerb lamps, 26 street trees, clearance around paving, retirement of light footprints and 32 roof combinations.

The first set of projecting nameplates put the same sign on adjacent towers. The street number now sets the sequence on each side, with a half-cycle offset across the road. The frontage test checks eight different names, both mount types, clearance at the stairs and five distinct signs at numbers 18, 22, 23, 24 and 25 on Haruno. Rebuild the shared sheet with `node tools/art/tokyo-blades.mjs`. Enamel, illuminated type and glass use the building material. Both faces read in the direction of travel. No per-sign text nodes or local lights are needed.

On the first walk, the crossing near the bend was missing. The survey had required space for two junctions on a segment with only one. Using the actual junction count shortened the public path from 164.3 m and 35 waypoints to 64.0 m and 13 waypoints. Both daylight and night runs finished in 361 movement steps. The harness checks the pedestrian graph and street collision, advances traffic by 50 ms per step and renders every third step. This is a traversal check. Use the dedicated frame trace to measure stalls.

The evening view now carries light across the intersection. The lamp posts share their block's mesh batch. The ground uses a worker-painted local field with soft edges instead of a shadow-casting light per pole. Japanese streets have a second pedestrian diffuser, guide ridges and dotted crossing approaches. Check the path near skewed junctions from both sides. The repeated window spacing and long quiet pavements are still visible at street level. The 215 m view shows where the occupied blocks give way to open land.

The separate `regional-1` source renders covered 151 Danneel Street in the Gulf Coast and urban, suburban and rural Provence. The surveyed cameras found 131 of 131 and 143 of 143 properties with geometry respectively. Verify steep approaches, detached garages, active pedestrians and the transition to the horizon separately. At Haruno the return trip in rain took 361 steps. Ascent and descent to landing five each travelled 53.7 m in 312 steps both day and night. Compare the windows and stair transition on the next installed client.

## Distant houses

The green space in the upper left of the overhead shot included homes on Aoyagi. After 185 m their detailed walls retired without a distant replacement. Each compact roof and wall now uses the stock or owned home’s footprint, street rotation, elevation, finish and roof pitch. Custom foundations are excluded to avoid showing a stock building over a rebuilt yard. Pages share the same haze as towers, lose their last samples from 342 to 390 m and cast no distant shadows. This leaves genuine vacant deeds empty.

The export at `pack-6` had one representation of each of 289 Tokyo residences within 300 m, including 123 detailed residences, 81 distant houses and 85 distant towers. The matching headless Gulf Coast sample had 131, 169 and 26 respectively. Provence had 143, 164 and 34. The check rejects a missing or doubled address. This measures loaded geometry in all directions. It does not establish visibility behind other buildings.

## Pavement and visibility

The first residential visits paired the earliest IDs until a block reached its budget, leaving other streets quiet. The revised planner spreads origins across busy frontages, preferring nearby visits on the same street. A reversed input list must produce the same journeys. The Tokyo check covers four rows of sixteen homes with the same eight-visit budget. The street camera reports actors in its frustum within 60 m separately from all nearby actors. Some are behind walls. Direct review of `rain-1` still showed a quiet stretch on the main avenue.

The rainy pavement casts a reflected ray into the field of lamp positions and the local exhibit and entry planes. The surface normal and roughness maps break up the reflection. The lowest detail setting uses one lamp sample, with two extra samples on higher settings. No additional lights or cameras were added. The wet dusk shot uses the same eye and aim as the two dry street shots.

## Comparing the regions

`node tools/three/check-city-streets.mjs --render --pairs --activity --relay --resolution=1600x900 --all` recorded 224 High frames in `atlas-1` on Windows Vulkan. The 13 street samples had geometry for 1,730 of 1,730 active properties. Each region includes its own first surveyed Relay, with the same viewing directions at the sign, dispensers and shop at 15:30 and 21:00. The review also covers the rain at 18:18 and a view from 53 m above each station. Including the service addresses, dealers and piers from the server exposed a problem missing from a close view of a standalone station.

At several stops, including Kanto, the gap between pad and street was grass. Adding `--approaches` isolates the forecourt review. The second pass at 1280 × 720 (`atlas-2`) showed paved lanes reaching the street in all 13 views. At Great Lakes, the lanes entered directly into the middle of a junction. This needs a separate check of crossing placement and vehicle access. At 14 Hughes Meadow Drive and 122 Bayberry Street in Provence, the porch lights were visible but cast no light on the wall.

The third review (`atlas-3`) showed the revised entrances in all 13 regions. Measured curb clearance was 2.68 m at the Great Lakes crossing and 3.07 m in London. Across all 169 service stops the minimum clearance of 259 curb cuts was 1.02 m, and all 299 pedestrian links reached a sidewalk. See [vehicle access](CITY_VEHICLES.md) for the tests. Review the junction from the driver's seat on an installed update.

The two Provence passes (`porch-1` and `porch-2`) showed the same addresses after dark. The warm wall wash now follows the individual fixture position, including houses sharing one mesh. The check covered both frontages, the approach to the garage and the comparison house on Danneel. There is no additional light node per doorway.

## Regional apartment windows

The [Shore Walk recovery](CITY_VEHICLES.md#watching-a-flood-from-shore-walk) exposed generic square windows beyond the first row of homes. The two `curb-flood/driver/first.png` captures under `run/world-pass/playtest-52363936005-1/captures/{view,cut1}` show the same Relay car park before and after the change. Compare the tall block on the left and the parallel walls at the right. The distant sides now carry the long window band and narrow return of the actual room. Fronts keep the stair ribbon, grouped panes, contrasting sills and the solid rail where fitted.

The same cladding selection serves the detailed shell and the skyline. The street test with `--render --activity --pairs --resolution=1280x720` covered the Mid-Atlantic, Île-de-France, London, central Mexico and Kanto on standard Vulkan. The `skyline-1` and `skyline-2` captures show neutral stone, limestone, brick, painted render and Tokyo's separate design. The street views had 140, 134, 150, 129 and 123 detailed properties within 185 m respectively. The repeated window spacing is clearest on the two long London walls. These captures predate the final change to the night window pattern.

Non-Japanese towers retain one instance per building. The existing custom data holds the street orientation and stair offset along with the frame finish. The balcony pattern repeats every three seeds and the front and side frame colours every five and seven, so 105 sequences cover all three. No lights, nodes or server fields are added per window.

The `skyline-3` review found identical lit panes on every floor of several buildings. Each detailed strip had its own local floor zero. The near shader now uses the strip’s actual world position. The skyline reconstructs that position from the floor, wing, facing and bay order, including the small side window. In `skyline-4/us-mid-atlantic-street-night.png` the building straight across the crossing has different lit rooms at each level. Compare the distant side walls and the illuminated rooms near the junction in `skyline-4/gb-london-roofs-night.png`. The lower-detail buildings still omit the recessed shades and curtain detail.

The headless `check-city-skyline.gd` exercises 120 regional towers. On both Vulkan builds, the opt-in `check-skyline-precision.gd` probe sent all 105 finish combinations through the real skyline instance buffer and vertex shader at 18 storeys and again at 20. All 420 samples read back correctly on the RTX 5090. The probe requires a dedicated local test project, an offscreen window and `-- --readback` after the script path. See `run/world-pass/playtest-52363936005-1/precision-{standard,nvidia}.log`. Confirm the visual handoff on the installed update and on a second GPU.

## From Takada Station Avenue to Haruno Crossing Way

In the standard Vulkan development pack, compare `run/world-pass/review/pack-8` and `pack-9`. Both use High at 1920 × 1080 with the in-game street camera, local traffic and residents. The scripted clock sets 15:30 and 21:00 on identical sight lines, then 18:18 for rain. The latest 26 images include the fifth landing and the Relay stop. These use an exported resource pack on the playtest engine with an isolated profile.

The post-box cabinet now fits the actual number of flats. The screen beside it continues the building's vertical or horizontal divisions in cedar, ceramic or metal over a stone or brick base. Compare the vertical light at 6 Takada with the sheltered transom at 18 Haruno. The small diffusers use the batched street material. None adds a light node, collision shape or network field.

The frontage test checks the stair approach, tenant slots and limits of every new screen on 117 Kanto and 54 Kansai towers, plus 31 Gulf Coast controls. Kanto used 45,129 boxes and 1,053 solids in these fixtures. The street test found 123 detailed properties within 185 m and 166 more to 300 m, with no missing or doubled buildings. It walked the 64 m pavement route and the stairs under all three conditions. The clear afternoon had 37 cars and 20 resident positions. Only four resident positions were in the camera's field within 60 m. At night those counts were 44, 17 and five. Position counts alone cannot verify that the character has finished loading or is visible through the buildings.

## Route regression checks

`node tools/three/check-city-route.mjs jp-kanto us-gulf-coast fr-provence` inspected 743,243 deeds, 733,051 walkways, 29,674 drives, 650 venues and 8,371 sampled streets with crossings across 13 regions. The suite checked 2,088 ordinary lots including 164 vacant groves and 468 walk-ups, 130 bay-to-host walks and 801,946 lanes with zero reported lane failures. The apartment, restaurant, manor and shore round trip passed in all three selected regions. These checks use the movement and vehicle solvers. They do not cover the installed client after an update or two people sharing a vehicle.

## A turn compared with a walk

The street capture now starts walkers and cars from the same simulated server reply. The earlier harness changed walkers from time zero to the server clock at the first daylight change. Counts now use each person's interpolated position for both the camera check and the body check. The new pavement pair looks east from the actual last waypoint of the 64 m walk. The existing street pair still tests a sudden camera cut.

In `clock-1` (the previous resource pack) and `clock-2` (current source at the time of the test), the first spawn had 19 residents. Both nearby candidates in the view had their models ready in the second run, compared with neither in the first. Twenty ticks after the cut, the second run had 9 of 20 residents ready, including 2 of 4 in view within 60 m. The first run had 2 of 20 and 0 of 4. On the uninterrupted walk both runs reached 18 of 18 in daylight and 20 of 20 at night. Buildings can still hide a candidate. These captures check readiness on a repeatable route. The number of workers finishing in a particular frame can vary between runs.

The third run, `clock-3`, added a same-lane spacing check. Two people on the first route had closed to 4 cm at night. In the repeat no recorded pair was closer than 62 cm in any of the views. Only ordinary pedestrians yield to a slower person on their own line. Staff follow the shift schedule. Facing directions determine one common forward axis for a bend, so the follower gives way without blocking opposing traffic.

At spawn both candidates in the near camera cone had bodies. Twenty ticks after the cut three of four candidates were ready. On the walk, all 19 residents were ready by day and 20 at night. This running-source check had another scene loading concurrently for part of the test. Use it for appearance, spacing and readiness only.

The client now rechecks the camera when a slot opens after a turn of about 35 degrees or a move of more than 8 m. It preserves every fourth slot for the oldest request. It also fits the original private clothing instances directly to the actor. The interrupted-outfit test checks that the actual pieces, their surface overrides and the replacement rig survive a switch.

In the Windows export `pack-10` on the standard Vulkan engine at 1920 × 1080 High, both spawn candidates and all four street candidates had finished after the cut. At night all five street candidates were ready. On the pavement 19 of 19 and 20 of 20 were ready. No sampled pair closed within 62 cm. The capture used local street activity, a simulated clock and the 64 m walk in daylight, night and rain. The cut advances 20 ticks and is a stress case, not a zero-frame readiness guarantee.
