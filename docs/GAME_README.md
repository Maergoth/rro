# Rush & Revenue Online — native game client

Rush & Revenue Online is a native Godot 4 desktop client for the separate `rro.v1` world server. It is not a browser page, Electron wrapper, or pre-rendered restaurant. Mouse and keyboard input belongs to the game viewport: there is no browser context menu or whole-page drag behavior.

## Know which package you have

| Archive | Contains | Player-ready? |
|---|---|---|
| `RRO-Game-Client-<version>-windows-x64.zip` | A real Godot Windows export plus graphical launcher | Yes, after the separate server is started |
| `RRO-Godot-Client-Source-<version>.zip` | Godot project, GDScript, scenes, modular SVG/PNG assets, export preset | No; export it with Godot 4.4.1+ |

The release tool never renames source into a fake executable. Tagged GitHub release CI installs the pinned Godot export templates and creates the native game-client archive.

## Play the Windows build

1. Extract the standalone server ZIP and start it with **RRO Server Control.hta**.
2. Extract the game-client ZIP to a separate folder.
3. Double-click **Rush and Revenue Launcher.hta**.
4. Confirm that the local world indicator is online, then select **Play**.
5. Sign up to create a character or log into an existing local account.
6. Use **Leave shift** before changing restaurants or roles. Closing the client does not stop or erase the server world.

The launcher can start a co-located server package for development convenience, but the supported player release keeps game and server in separate extracted folders and starts the server explicitly.

## What the current V1 client supports

- signup, login, persisted session, logout, and expired-session recovery;
- a tactical globe with country selection, regions, finite licenses/resources, demand, and live shift counts;
- restaurant lists with concept, style, rating, sanitation, generation, public status, and applications;
- employee entry during prep and service, plus guest visits during public service;
- NPC duty coverage and visible handoff when a player takes a role;
- server-authoritative top-down movement and collision;
- role workboards that distinguish owned, coworker-owned, and off-role tasks;
- three-phase work interactions rendered through 12 minigame grammars;
- emergent incidents, visible spills, satisfaction/patience, sanitation, failure, and recovery;
- paid local-rival guest requests with manual live-task, difficulty-dimension and intensity selection, visible counterplay and server caps;
- five stat points, the same five stats for every duty and seven independent 28-node skill trees.
- six personal items and 39 shared restaurant supplies, seven four-piece Epic sets and seven Legendary items, casual clothing and a 4 × 3 bag for accessories,
- outfit silhouette plus primary and secondary color customization;
- restaurant founding and a persistent modular design studio;
- floor painting/zoning, snapped walls/doors/arches, object placement, drag/move, four rotations, sale, repair, and add-on area;
- a 229-item furniture economy whose condition and mixed stat portfolio affect rating, happiness, role work, cleanliness, revenue, upkeep and breakdown risk.

This is a source alpha/vertical-slice foundation. It is not yet a content-complete or operated AAA MMO. See `V1_RELEASE_GATE.md` for the exact boundary and `V2_AAA_ROADMAP.md` for the production program.

## Controls

| Context | Input |
|---|---|
| Restaurant movement | `WASD` or arrow keys |
| Zoom | Mouse wheel, centered around the pointer |
| Camera pan | Middle-button drag |
| Choose navigation/UI action | Left click |
| Paint floor | Choose a surface, then left-drag across cells |
| Draw wall/opening | Choose wall, door, or arch, then click a cell edge |
| Place furniture/decor | Choose an item, rotate if needed, then click/drag on the grid |
| Select/move object | Pointer tool, then drag a placed object |
| Rotate preview/selection | Right click or `R` |
| Sell selected object | **Sell selected** in the builder palette |
| Add area | **Add 4×4 area** in the builder palette |
| Leave service | **Leave shift**; NPC coverage resumes |
| Close client | **Quit** or the operating-system close control |

Right click is handled only inside the restaurant canvas. It does not open an unrelated context menu. Furniture placement and movement remain provisional until accepted by the server; rejected overlap, bounds, ownership, or funding does not mutate the saved layout.

## First-session path

1. Create an account. Choose a look and a role. Compare how its three paths play.
2. Pick a path. Dotted green outlines recommend two stats and one skill. Nothing starts selected. Hover or focus a stat for examples of how it helps across duties. Every role uses Stamina, Intellect, Dexterity, Charisma and Luck. On **Stats**, use **+** and **−** to spend five points above a base of 5. On **Skills**, click a row to spend one point. Choosing another row moves it. **Reset** refunds only the points spent on the current page. A learned perk makes the tree’s linked stat more useful when you do that work. Luck can soften mistakes in practice and on shift. Switching paths clears both allocations. Reopening the same path keeps them.
3. The first character can spend the account’s full $5,000. Additional characters cost $1,000 each. The used bike is free. The $4,000 city car costs $437.50 per full month. The $5,000 wagon costs $281.50. Choose optional gear, save the character and pick a crew or continue solo. Open **World** to explore or visit other regions.
4. Open **Find work** to get hired at an NPC or player restaurant in your home region. Choose your job for a 10% character XP bonus on its tasks. [Gear effects](CAREER.md#shop-and-world-auction) apply to the work itself, including when you cover another station. At a player restaurant, prep takes the first five minutes of the booked time. Player kitchens start empty. Ask the owner or Chef to open [Kitchen stock](CAREER.md#prepare-for-service) and order the cuts on the menu. The first shipment arrives immediately. Ready portions go straight to the grill drawer. Whole cuts save 20%. Any employee can choose **Prep ahead → Portion meat** and follow four guides to stock five pieces before guests arrive. Under **Ingredients**, turn cheaper packs into three to five portions with three swipes. Stocked portions skip prep on real orders. Check [what expires first](ACTIVITIES.md#prep-ingredients) before you cut more.
5. Clock in and try a station for free in **Training**. Starting your first drill reserves an empty dining table. Leave Training to make it available to guests. Your first successful exercise each shift fills [rested XP](CAREER.md#rested-xp) to 1,000. It doubles your next 1,000 base character XP from live tickets. For a staff-only session, see [training-only shifts](CAREER.md#prepare-for-service).
6. When service opens, preview a ticket. Select **Start activity** or **Start cover**. Mix drinks after greeting and deliver the order by course. Read the internal temperature target. Pick an available thickness in the drawer before clicking **Start grilling**. A +12% cut gives you extra time to check another pan. A −12% cut finishes sooner. Use **Check Temp** for flip readiness. Only crosshatched steaks need a quarter turn. Choose **Finish** at the requested temperature. [Switch pans or wind the optional timer](CAREER.md#cook-several-orders-at-once) while the other food keeps cooking. Check **My scores** for each plate, table or job. The tip favors service over food by three to one.
7. Recover spills, late work, sanitation problems, or guest dissatisfaction before they cascade into review evidence.
8. Spend earned money on role tools/consumables, or visit another local restaurant and add a bounded visible modifier to one of your party's minigames.
9. Founding unlocks the design studio, where furniture mix, condition and layout affect ratings, workload, shift economics and movement rather than decorating a flat image.

## Work and minigames

Every role receives concurrent work across immediate, forecast, preventative, and paperwork lanes. Current task definitions cover 89 activities and use these visual/control grammars:

| Grammar | Main decision |
|---|---|
| Dialogue | Read context, choose phrasing, confirm the loop |
| Orchestration | Sequence interdependent service/kitchen actions |
| Allocation | Assign finite people, money, or product |
| Scheduling | Fit tasks, breaks, prep, or tables against time |
| Evidence | Inspect facts and document a defensible decision |
| Diagnosis | Identify a cause before applying a correction |
| Memory | Retain seat, modifier, order, or product state |
| Precision | Execute inside a controlled quality/safety window |
| Packing | Optimize racks, trays, storage, or containers |
| Route | Choose movement order around live constraints |
| Process | Maintain a multi-step standard without skipping controls |
| Construction | Place or connect spatial primitives under cost/flow rules |

The server supplies the phase, permitted actions, deadlines, context, ownership, and consequences. The client cannot award itself a score.

## Character and role progression

Finishing tickets earns XP on the corresponding path. Every 100 XP in a path earns one point for that path. Spend it on a matching perk or raise the starting passive up to rank three. Your character level totals all learned ranks, including the starter. Every 1,000 personal XP earns a flexible point for any tree. Unspent points leave your level unchanged. One character can learn all 624 ranks in the current catalog. Role levels unlock gear. Rested XP carries across shifts and caps at 1,000. It leaves skill XP, role XP, commute bonuses and pay unchanged. Personal duty slots hold shoes and writing gear. Open **Closet** on shift to borrow one shared item, which returns at clock-out.

The current data/runtime can resolve inherited subclass definitions. Production subclass animation, matchmaking, equipment, authoring, balance, and migration support are V2 tasks—not a claim that all subclasses already ship.

## Restaurant design studio

The starting shell is 24×16 cells and can expand to the configured limit. Floors, wall edges, openings, and furniture instances persist separately. The 229-item furniture catalog has a footprint, price, upkeep, repair cost, style/tier, comfort, appearance, cleanability, reliability, role/service modifiers, durability, breakage horizon, rotation, and stable one-to-one asset ID. Some expensive pieces have better total stats, but the catalog deliberately mixes strengths, drawbacks and niches; duplicate benefits taper while physical capacity remains additive.

Placed items immediately change effective restaurant rating, arriving-party happiness, visible role workload, maintenance-task volume, reliability risk, task support, review baselines and shift economics. Wear advances at settlement, transitions through worn and broken states, raises role-authentic maintenance pressure, and can be repaired by the owner with audited treasury spending.

The overhead client now has PNGs for all 229 furniture definitions and all 45 role items. The developer source includes an offline isometric art preview. Isometric floor rendering and visible equipment on characters still require client integration.

Current studio validation covers plot bounds, footprint overlap, owner authority, cost, four rotations, and sale. Utility routing, building-code clearance, undo/history, floor switching, collaborative blueprints, and flow heatmaps remain roadmap work.

## Run or export from source

Requirements:

- Godot 4.4.1 or newer;
- the Windows Desktop export templates for a Windows build;
- the separate V1 server running at `http://127.0.0.1:8788`.

Open `client-source/project.godot` from the source-client ZIP, or `apps/client-godot/project.godot` from the repository. Run the main scene for development.

To export from the repository:

```bash
godot --headless --path apps/client-godot --editor --quit
godot --headless --path apps/client-godot --export-release "Windows Desktop" "build/windows/Rush & Revenue Online.exe"
```

The export preset is source-controlled. The tagged GitHub workflow runs the same import/export gate before release packaging.

## Troubleshooting

- **Server unavailable:** start the separate control app and check `http://127.0.0.1:8788/health`.
- **Source package says export required:** this is expected; it contains no fabricated executable.
- **Login fails after deleting the world:** accounts live in the deleted V1 database; create a new local account or restore a stopped backup.
- **Furniture will not place:** check bounds, overlap, rotation, and restaurant treasury.
- **Furniture underperforms:** inspect its wear/broken state and the room's duplicated stat mix; owners can repair placed objects from the authoritative layout API.
- **Task cannot be claimed:** another coworker may own it, or the player is a guest.
- **Old folder cannot be deleted:** use the server package's **Stop gracefully**; the game client itself owns no background host process.
