# Furnished homes

At 151 Danneel Street in the Gulf Coast region, the terrace plan put a range in a narrow recess by the bathroom, a fridge in front of it and the dining table in the bedroom. The revised plan opens the kitchen toward the table. The bedroom and bathroom have their own entrances from the hall. The terrace and family home share the same kitchen and study placement.

The shared catalogue also gives cottages a separate bathroom and kitchen, adds a shower and compact kitchenette to studios, and aligns manor floor finishes with the cooking and laundry areas. Desks and chairs face each other. The street footprint, entry and stairs stay in place.

## Existing homes

On database startup, a one-time transaction compares the full saved layout against the seven original furnished plans. It updates exact matches only, preserving existing furniture IDs, stored belongings and the links to wardrobes, cabinets and beds. Edited layouts and homes without enough remaining inventory capacity are skipped. Future interior updates do not change street survey IDs, parked cars or return positions.

## Verification

The isolated server build passed 75 tests across city housing, family housing, general housing, snapshots, switches and visits. The city housing tests compare all six catalogue designs with their generated plans, check reachable appliance fronts and chair orientation, and follow 151 Danneel Street from tour to purchase to the occupied street snapshot.

In a separate in-memory migration check, all seven original plans updated once. All seven edited copies stayed unchanged. Furniture IDs and storage contents survived a second migration call. These checks cover layout data and access. They do not establish the appearance of the installed game or the physical clearance of the client’s doors.

## Stair and floor continuity

A tower keeps its stair structure while the active band of furnished flats moves up and down. Empty floors have a structural floor. Furnished units supply their own finished surface. The lower ceiling sits below the next floor so two faces never compete at the hardwood. In a three-storey house the middle floor needs the flight below it and the flight above it. Building only one leaves an empty stair hole when walking through.

Use `node tools/three/check-city-lateral.mjs` with a compiled server and a headless Godot executable to test four orientations, short setbacks, staircase reversals and twenty-storey movement. The isolated High review also captured the same furnished flat near ground level and higher up, the first and last tower landings, a switchback, the return to ground, and both flights of a house during a reversal. The floor under the wardrobe and around the rug stayed clear. These views used a level test site. Recheck the installed city with two players, especially arriving at an upper door before its room finishes loading.

## Door and workstation regression

Generate fresh layouts with `node tools/three/home-fixtures.mjs` after the server build. The fixtures include a constructed plot for `check-home-joins.gd`. Run this through the headless client. Place a door on an existing horizontal or vertical wall near an intersection and repeat with each camera rotation. Check the opening on both sides, the intact T joint, the direction of the monitor and chair, and the result after undo and reload. A door should remove the obstruction over the full visible clear width without leaving a strip of invisible wall in the way.

## Repeating the visual review

The default lateral check is headless. For an explicitly requested rendered test, set `GODOT` to the headless test executable and `GODOT_VULKAN` to the Vulkan game executable. Run `node tools/three/check-city-lateral.mjs --capture-stairs`. Twelve game viewport captures go to `run/world-pass/city-lateral/stair-review`, including the bedroom, study, kitchen, bath entrance and both stair types. The final view uses movement through the walking solver and reverses direction. The test checks selected positions. The separate headless sprint traverses the whole tower.

The dense home test compares direct admission to the same plan prepared in the background. Both need a ceiling opening, matching light heights and an identical floor shadow mask. The room retains an unchanged neighbouring floor when furniture moves downstairs. A changed preview, a floor transition or leaving the stair area invalidates it.

The furnished studio now includes a compact fridge, sink and range. Under the existing equipment rules they add 0.15 stamina and 0.30 dexterity in total. The starter character and HUD checks include the resulting +1 physical capacity and +0.009 speed relative to the prior furnished studio.
