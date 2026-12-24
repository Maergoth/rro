# Rush & Revenue Online · Alpha 2 · Build 31.1

Released December 23, 2026 for the Windows client and server. [Download 31.1](https://github.com/Maergoth/rro/releases/tag/playtest-51396245158-1) · [Compare with the previous public build, 29.1](https://github.com/Maergoth/rro/compare/playtest-51247071039-1...playtest-51396245158-1)

**For returning players** — Routes now require a device, clothing purchases need wardrobe space, and sleeping in a friend's bed with a permanent key can change where you live. Existing homes keep their layouts. The keys below are the defaults.

## Controls and presentation

- **Options → Controls** lets you rebind 20 actions. Select a binding and press a key, confirm a swap if the key is occupied, press **Esc** to cancel, or restore defaults. Bindings stay on this device.
- Prompts follow your bindings across shifts, restaurant activities, dining, travel, homes, fishing and personal devices. Typing into a text field keeps ordinary keyboard input.
- Perspective outlines fade between 18 and 70 metres. Distant edges, rim lighting and silhouettes against the sky have less visual noise.
- Switched-on lamps illuminate their shades in both regular and ray-traced lighting.

## Character creation and devices

- After assigning starting stats, choose **Add phone or tablet** to preview a device and see how much money will remain. You can skip this step and buy one later.
- Device prices reflect your starting Charisma. The server confirms the price and processes the character, creation fee and device together. A failed checkout leaves the purchase unapplied.
- Open **Devices** in the newspaper or on a home computer to buy or replace your device. Changing models keeps contacts and photos. Existing original phones become the Slate One.
- All four models support directions, contacts, photos and games. The model you select appears in your hand and on the vehicle mount.

| Device | Style | Base price |
| --- | --- | ---: |
| Slate One | Graphite phone | $159 |
| Tide Mini | Compact phone | $199 |
| Ridge Pro | Rugged phone | $269 |
| Harbor Tab | Tablet | $369 |

- **P** opens your personal device. During a shift, close the current activity or panel first. Friends, Photos, Camera and Arcade remain available while the shift clock runs. Job hunting and shopping are available off duty.

## Navigation and street travel

- A phone, personal tablet, seating tablet or operations tablet unlocks GPS. **Where to?** opens on boarding with a qualifying device. Reopen it with **V** while stopped or choose **Directions** on your personal device.
- **M** opens the district map for everyone. With GPS you can select a destination or right-click to drop a pin. Only the driver can set a shared ride's route.
- Without GPS, boarding starts free driving or cycling immediately. **V** while stopped toggles **FOR SALE** signs. Walk up to a sign to inspect a property or to a restaurant door to see jobs and apply. The newspaper and home computer also list openings.
- Use the built-in navigation screen or mount your device in the cradle. The center control switches between °C and °F in free driving, and between manual and automatic driving on a route.
- A car parked in a garage stays there until you pull out or start automatic driving. **Get out at home** leaves you by the vehicle. Opening and closing the map or destination picker preserves parking.
- Roads at the district edge have room for a car to leave the pavement before the water recovery rule applies.

## Cars and repairs

- The driver sees the owned car's paint, hood details, stripes and trim. Cabins have revised pillars, seals, windshield edges, mirrors, side glass and roadster hoops. Hinged doors and roll-down panes move independently.
- Getting out now follows the physical door. The camera ducks through the opening, rises outside and returns control as the door closes.
- Point the cursor or faint driving reticle at another player's rear plate within 14 metres to see their short public character ID. Plates on unsold cars give no player ID. The lookup does not expose login details.
- Collision damage visibly dents the body. Parked cars, including employees' cars at restaurants, nearby players' vehicles and shared rides show saved paint and damage. Dealer display stock stays undamaged.
- Late collision updates are discarded after a tow, repair or vehicle change so an old hit cannot damage a newly repaired car or a different ride.
- **Drive-in repairs** are available at car shops. Follow the center aisle between rows A and B, stop between the yellow lines and press **E** when the sign says **Ready**. Review the repair price and resulting monthly cost, then pay or return to driving. Passengers can stay seated.
- Repairs restore the body and remove accident-related upkeep. Normal upkeep, loan payments and saved parking stay intact. Reconnecting during an inspection keeps the car in the bay. The server rechecks the driver, position, stopped vehicle and quote before charging. The pickup curb still offers **My garage** repairs.

## Neighborhoods and property listings

- At midnight UTC, roughly a quarter of eligible built homes appear for sale in the daily rotation. Some homes remain occupied by neighbors. Vacant residential land stays available. The server rechecks the current offer before payment.
- City studios (258 sq ft) and lofts (339 sq ft) have private street-level entrances beneath other apartments. Apartments, lofts and custom lots use curb parking.
- Street façades, trim, garage position and swinging doors follow the property layout more closely. The street prepares the nearest accessible ground floor as you walk up, or your own ground floor as you drive home.
- Entry reuses a current preview and checks access again. Looking at a house leaves a one-time invitation intact. Entering uses it. Upper floors load as needed.

## Building a home

- New custom sites start empty. City and suburban lots start at 22 × 18 tiles, with Wide (44 × 18), Deep (22 × 34), L-shaped and Full block (44 × 34 bounds) options. Country sites range from 36 × 28 to 56 × 44. Existing plans retain their dimensions.
- Custom-site furniture limits scale from 65 to 95 to 125 pieces. All floors share the property's allowance. The land quote depends on the survey and neighborhood. Construction is billed when you save.
- Use **Walls & doors** to enclose a new site and add a front entrance. Floors cost $1–$5 per tile. Doors add $65 and windows add $88 to the wall material cost. Owners can make structural changes. Renters can furnish and lay rugs.
- **B** opens one home editor. **G** switches between the floor plan and garden. Both use the same draft, total, undo and redo history, save and discard actions. A failed save rolls back both areas.
- Click or drag to move pieces. **Q/E** rotate the view or a held item. Middle drag pans. The wheel zooms or rotates the selection. **X** stores furniture or removes a yard decoration. Right-click cancels. **Ctrl+Z**, **Ctrl+Y** and **Ctrl+S** undo, redo and save.
- Renters can decorate outside for free and keep the garden when buying the home. Outdoor decorations grant no stat bonuses. Owners can swap a garage between the left and right sides. The driveway, garden and garaged vehicle follow it. Curb parking stays in place.
- **Build → Walls & doors → Stairs** lets owners add floors up to a total of **20**, at **$250 per flight**. Several flights can go into one draft. New floors start unfinished and inherit the footprint below. Renters can use existing floors.
- Move a spiral staircase for free. Flights, openings and landings move together. A red preview flags collisions with furniture, doors, switches or blocked paths on any floor.
- Use **Page Up/Down** or the floor buttons while building or touring. Carry furniture between floors and place it on finished tiles. While walking, face the stairs and click or press **F** or **E**. Aim up or down at an intermediate landing.
- Four mini appliances each fit on one half-metre tile. The fridge ($175) grants +0.15 Stamina. The single-burner range ($190), sink ($80) and washer ($145) grant +0.2, +0.1 and +0.15 Dexterity respectively. They retain full breakfast and laundry functions and share category limits with full-size appliances. Job ratings now retain these fractional bonuses.

## Roommates, beds and bonuses

- Give someone a permanent key and they can move in by sleeping in a bed. Each resident has a personal return point. Multiple people can use the same bed. Guests on one-time invitations can rest without changing residence.
- **Access** shows roommates. **Visits → Move out** clears your residence there and keeps your key. Moving in grants no ownership or building rights and leaves your own lease or property in place.
- Residents divide the home's furniture bonuses equally, including people currently offline. Each character benefits from one residence at a time. A visitor who just stops by does not dilute the bonuses.
- Active shifts and meals take priority when reconnecting. Bed returns use a safe nearby tile, even if the bed moved upstairs. Removing the bed, losing access or losing the home clears the linked return point. Your own home supplies bonuses again when the arrangement ends.

## Inventory, equipment and clothing

- Open **I → Items** or **C → Inventory**, including on shift. Compact item grids show counts and equipped marks. Hover for effects, space requirements, jobs and rating requirements. The shop uses the same item details.
- Select a job to equip, replace or remove work gear, or queue one consumable. Changes save immediately. A late reply from a closed panel cannot overwrite newer shopping or wardrobe changes. **C → Equipped** shows what the current job uses. Accessories with dedicated slots keep them.
- **Misc** is a 4 × 3 grid. Click a **+** to filter to items that fit there, pick an item, or choose **Show all** to clear the filter. Drag to place or rearrange, or use **Auto-fit** for the first opening. Right-click or drag off the grid to store an item and remove its bonus. Invalid placements leave the previous arrangement intact.
- Clothing can be inspected in inventory. Change outfits at a wardrobe. Each placed wardrobe gives **six private hangers per resident**. Worn and packed garments count toward capacity.
- Buying clothing sends it directly to your wardrobe without changing your outfit. **Wardrobe full** blocks payment. Existing garments stay yours if you move or lose access.
- At the wardrobe, scroll or use the arrows to browse, **Tab** to switch between rail and suitcase, **F** or click to use a garment, and **R** to pack it. Press **X** on an unworn item to review its resale offer. Confirm for half the actual price paid, rounded down to the cent, or cancel with **Esc**.

## Skills and progression

- **Skills** and **C → Profession** now open the same map. Seven color-coded jobs surround the overall level plate. The map shows 28 paths, 694 single-rank nodes and 666 prerequisite links.
- Select a job name to focus its sector and see activities, progress and XP. Select a skill to trace its requirements. You can inspect other professions without leaving the map.
- Search by job, skill, branch, stat or effect. **Available** highlights skills whose prerequisites are met. Choose a result to focus it and use **Esc** to return to your previous view.
- Drag to pan, scroll to zoom around the pointer, or use **Home** or **Fit all** to see the entire graph. Arrow keys move between skills and **Enter** zooms to the selection.

## Server and release notes

- The server saves residency, bed references, device models and item positions. It validates stale inventory changes, replacement targets, item counts and wardrobe capacity before committing. Large homes group repeated floor finishes together for storage and transfer. When the street already has a current ground floor, entry can request just the upper floors.
- Added regression checks for controls, devices, cabins, parking, repairs, storefronts, home entry, floor editing, roommate access, equipment, wardrobes and the shared skill map. The [career guide](CAREER.md) covers the new controls and server requests.
- Build 30.1 was a test installation and recovery rehearsal. The two changesets in 31.1 are [cd5678b](https://github.com/Maergoth/rro/commit/cd5678b) and [31ae6a0](https://github.com/Maergoth/rro/commit/31ae6a0), spanning 194 files. [CI results](https://github.com/Maergoth/rro/actions/runs/51391639324) · [Installation rehearsal](https://github.com/Maergoth/rro/actions/runs/51391692012) · [Published packages](https://github.com/Maergoth/rro/actions/runs/51396245158)
