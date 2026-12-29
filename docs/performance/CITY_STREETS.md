# Tokyo street and roof review

This review used a local Windows Desktop data pack exported from development after 44.1. The installed playtest and the server were left alone. Godot 4.4.1 used Vulkan Forward+ on the RTX 5090, High, 1920 × 1080. The data revision was `district-1-48be5cd719e91b2f`. The camera followed the street scene with the HUD and input off. Cars and pedestrians ran locally. No player login, live shift or server population was involved.

After building the server data and staging the client, set `GODOT` to the Vulkan binary. The regular check runs headless with `node tools/three/check-city-streets.mjs --pairs --activity jp-kanto`. For an approved rendered review, reproduce the matched views with the current exported pack.

```powershell
node tools/three/check-city-streets.mjs --render --pairs --activity --preset=High --out=run/world-pass/review/pack-5 --pack=run/world-pass/tokyo/offline/tokyo.pck jp-kanto
```

The output directory holds the full-size PNGs, camera coordinates, actor counts and local clock in `jp-kanto.json`. Each pair asserts a fixed camera, fixed aim and opposite daylight states. Actors move between shots. Counts refer to loaded actors, including people outside the frame.

| View | What to inspect |
| --- | --- |
| street, 15:30 and 21:00 | Reflected sky, enamel panels, guide paving, shadow near the arcade and warm pools on the kerb |
| overhead, 215 m | Street walls, crossings, the edge of the lit district and gaps between roofs |
| roofs, 85 m | Screen walls, vents, lift rooms and the change to distant silhouettes |
| Takada and Haruno | Residential displays, sale boards, the stair mouth and lit address |
| crossing and upper | Road markings and the same junction from 14.4 m up |
| wet dusk, 18:18 | Glare across the street, rain 0.78 and cloud 0.85 |

## Findings

All 123 nearby properties within 185 m had geometry at the street check. The packaged tower check counted 45,723 shell boxes and 1,053 collision shapes across 117 Tokyo towers. The skyline test checked 64 envelopes and a 35-building infill batch of 1,081 instances. It also exercised 25 kerb lamps, clearance around paving, retirement of light footprints and 32 roof combinations.

The first set of projecting nameplates put the same sign on adjacent towers. The street number now sets the sequence on each side, with a half-cycle offset across the road. The frontage test checks eight different names, both mount types, clearance at the stairs and five distinct signs at numbers 18, 22, 23, 24 and 25 on Haruno. Rebuild the shared sheet with `node tools/art/tokyo-blades.mjs`. Enamel, illuminated type and glass use the building material. Both faces read in the direction of travel. No per-sign text nodes or local lights are needed.

On the first walk, the crossing near the bend was missing. The survey had required space for two junctions on a segment with only one. Using the actual junction count shortened the public path from 164.3 m and 35 waypoints to 64.0 m and 13 waypoints. Both daylight and night runs finished in 361 movement steps. The harness checks the pedestrian graph and street collision, advances traffic by 50 ms per step and renders every third step. This is a traversal check. Use the dedicated frame trace to measure stalls.

The evening view now carries light across the intersection. The lamp posts share their block's mesh batch. The ground uses a worker-painted local field with soft edges instead of a shadow-casting light per pole. Japanese streets have a second pedestrian diffuser, guide ridges and dotted crossing approaches. Check the path near skewed junctions from both sides. The repeated window spacing and long quiet pavements are still visible at street level. The 215 m view shows where the occupied blocks give way to open land.

The separate `regional-1` source renders covered 151 Danneel Street in the Gulf Coast and urban, suburban and rural Provence. The surveyed cameras found 131 of 131 and 143 of 143 properties with geometry respectively. Verify steep approaches, detached garages, active pedestrians and the transition to the horizon separately. Repeat the Tokyo walk in the opposite direction in rain, climb through the entrance and compare the same windows on the next installed client.

## Route regression checks

`node tools/three/check-city-route.mjs jp-kanto us-gulf-coast fr-provence` inspected 743,243 deeds, 733,051 walkways, 29,674 drives, 650 venues and 8,371 sampled streets with crossings across 13 regions. The suite checked 2,088 ordinary lots including 164 vacant groves and 468 walk-ups, 130 bay-to-host walks and 801,946 lanes with zero reported lane failures. The apartment, restaurant, manor and shore round trip passed in all three selected regions. These checks use the movement and vehicle solvers. They do not cover the installed client after an update or two people sharing a vehicle.
