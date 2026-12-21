# Rush & Revenue Online · Alpha 2 (0.2)

## Neighborhoods and the phone arcade

- Choose a vacant address on the map at move-in. Juniper Ranch, Harbor Gallery and Linden Manor join the home listings. Four lot sizes reach 3.10 acres at regional map scale. Check floor-plan dimensions separately. Larger sites have room for expanded custom builds and an orchard, dining terrace, flower beds or lawn.
- Add exterior doors on the ground floor. Walk out to the matching spot on the street. Nearby windows show the same furniture designs as the rooms you can access. Private homes keep their contents hidden. Regular house shadows now work independently of ray-traced lighting.
- Play Kite Post, Glass Kiln, Pearl Tide or Salt Crypt on the phone. Collect upgrades for the current run and compete for the top seven scores in each game. The server checks submitted plays and keeps your best score. Use **Classics** for the original games.
- Keep walking as you aim the phone camera. Restaurant movement now recovers from a rejected step. NPCs continue service for an hour after the last employee clocks out. Staff can ask an NPC manager to check stock. Restaurant construction can reach the sidewalk once obstacles and bays are clear.

## Playing together

- Dinner service shares orders, station handoffs and settlement results. After a disconnect, the returning worker sees the current order and any handoff to relief. Retrying a completed pickup or payment leaves a single result. Managers can recover a disputed check without duplicating the credit.
- Busy rooms pace updates for slow connections. Each worker or guest gets their own view of orders, payments and messages. See the [multiplayer dinner checks](ALPHA_DINING.md) and [local server measurements](performance/DEC20-SOAK.md).
- Multiplayer Pool already supports eight-ball and nine-ball, named opponents, server-resolved shots, spectator replays and wager settlement. This update connects the new home tables and arcade designs to the same game sessions. A furniture change cannot bypass an active wager.

## Running a restaurant

- **Advertising** is a single monthly budget on the company computer. The owner can set it. A Manager on duty can read it after unlocking the computer and change it with Purchasing access. The slider previews the immediate treasury charge, the next renewal and the effect on customer draw.
- Spending starts at $0. Each $50 step increases reach, with smaller gains near the $1,500 cap. At $500, customer draw rises by 20%. At $1,500, it rises by 30%. Live walk-ins and unattended business compete for the same finite supply of diners. Service limits and inspection penalties still matter. See [billing and renewal](ECONOMY.md#monthly-advertising).
- The [daily service bonus](ECONOMY.md#daily-service-bonus) counts actual open time, up to $100 per hour and $1,000 per restaurant per world day. A settled check is required. Vacant posts take no shares.
- Workers can save a HUD layout for each duty. The order and kitchen displays explain what is still missing before a completed course can leave the pass. See [floor service](ALPHA_FLOOR.md) and [kitchen checks](ALPHA_REHEARSAL.md).

## Furniture and rewards

**229 designs across 29 categories, including 199 additions.** Toilets, showers, baths and stoves each have five Uncommon, five Rare, three Epic and one Legendary option. Every other category has at least five designs.

| Where to look | What to find |
| --- | --- |
| Builder → Sets | Harbor and Orchard in Uncommon, Metro, Foundry and Sakura in Rare |
| World auction | Royale, Glacier and Solstice in Epic, plus a fourth rotating household fixture |
| End of shift | A separate reward track for four Legendary designs |

Each matching set contains ten pieces. The [world auction](CAREER.md#shop-and-world-auction) runs every eight hours. Each of the four furniture lots and the gear lot offers two copies worldwide. The highest eligible sealed bids win. Drag to inspect a piece before bidding. Find delivered pieces in **Storage** and place them without a second purchase.

Earn one qualifying hour for each full hour worked with three personal task steps per hour and at least 80% average quality for the shift. Automated steps do not count. At clock-out, eligible hours accumulate across shifts. Collect the Coronet grand range at 3 hours, Solar rain shower at 6, Crown throne at 9 and Aurora sanctuary bath at 12. These rewards stay with the character. At the 200-piece limit, sell an ordinary piece to make room for a queued award.

## Light, movement and privacy

- Place switches on solid walls in **Build → Switches**. Every switch over the same floor finish on the same story toggles the matching ceiling lights, including across separate rooms. Rentals come with switches. Renters can place rugs and furniture while the permanent floors and walls stay fixed.
- Daylight, blinds and switched lights affect the room’s ambient illumination. Supported hardware ray tracing adds a diffuse bounce. Other settings use ambient fill.
- Home and restaurant studio cameras interpolate between movement updates while keeping mouse look immediate. Live restaurant walking softness and the occasional missing Vulkan + DLSS option remain [open for review](POLISH.md#alpha-2-follow-up).
- Fill, cancel, soak and drain a bath. Visitors see the seated pose and waterline. A featureless, skin-matched form replaces the towel and shirt during changes and showers. Privacy bars face each viewer and cover the leg join at close range. Leaving the activity restores the outfit.

## Careers and updates

Character level totals learned skill ranks. The seven jobs share a [skill web](CAREER.md#character-growth) with 278 skills and a maximum level of 694. Earn one point per 100 class XP or 1,000 personal XP and spend it in any job. Account history can be exported from the character list. See [career validation](ALPHA_CAREER.md).

Both Windows launchers check for the latest production package when opened. Restart the server launcher first, then reopen the client launcher. Updates preserve the world and server logs. A running process can temporarily keep a previous build locked. The launcher checks again after it exits.

## Verification

The [35 Alpha 2 checks](ALPHA_BACKLOG.md) cover the current scope. The [scope review](design/ALPHA-SCOPE-REVIEW.md) records the original 240 entries and their disposition.

- [Home interactions](../tools/three/check-home-interactions.gd), [wardrobe and visitor views](../tools/three/check-home-wardrobe.gd) and [builder checks](../tools/three/check-home-builder.gd) cover the catalog, interruptions, camera movement, switches and privacy. Rendered furniture review included all eight sets, the standalone designs, day and night lighting, wardrobe, shower and bath views.
- [Advertising permissions and billing](../tests/advertising.test.mjs), [customer demand](../tests/advertising-demand.test.mjs) and [the office UI](../tools/three/check-company-computer.gd) cover spending authority, late changes, walk-in timing, unattended service, renewal and failure recovery.
- [Auction checks](../tests/world-shop.test.mjs) and [shift reward checks](../tests/shift-loot.test.mjs) cover bids, insufficient funds, capacity, reconnects and repeat settlement.

The multi-hour Internet load test remains deferred. Local trial results are not an Internet capacity guarantee.
