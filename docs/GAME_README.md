# Rush & Revenue Online — native game client

## Play the Windows build

1. Download [RRO-Client.exe](https://github.com/Maergoth/rro/releases/download/playtest-52886699490-1/RRO-Client.exe). Pick an installation folder and optionally select **Create desktop shortcut**. Choose **Install & play**. The launcher downloads the client and looks up the public world.
2. Create an account with a username, email and password, or log in. The character creator opens if you have no finished characters. Otherwise choose a character from your roster. Character names belong in the creator.
3. Reopen the same launcher to update and play. It checks for and installs launcher and game updates before the five-second countdown starts. Choose **Play** to start the prepared game immediately or **Cancel** to stay in the launcher this time. The host updates the world separately through [RRO-Server.exe](https://github.com/Maergoth/rro/releases/download/playtest-52886699490-1/RRO-Server.exe). A server restart disconnects players after its own countdown.

To open the launcher without starting the game, hold **Shift** while opening it or choose **Rush & Revenue Online Settings** in the Start menu. You can turn off **Launch automatically on open** or run **Full file scan** to repair missing or damaged files. The scan needs an internet connection and leaves you in the launcher.

Windows requires Vulkan. The launcher selects the regular or NVIDIA runtime automatically. If Vulkan fails to start, check the driver message and update your graphics driver. On supported systems DLSS starts at Quality unless a saved choice takes precedence. Open **Options** at the title or **Utilities → Options** on your phone in the game. See [graphics settings](CAREER.md#graphics-and-display), [Windows releases](WINDOWS_RELEASES.md) or [Linux setup](LINUX.md).

## Know which package you have

| File | Who needs it |
| --- | --- |
| `RRO-Client.exe` | The reusable player launcher. It installs and updates the game. |
| `RRO-Server.exe` | The host’s [control panel](SERVER_README.md). One host runs the shared world. |
| `RRO-Client-Windows.zip` and `RRO-Server-Windows.zip` | Packages the launchers download and verify automatically. |
| `RRO-Game-Client-<version>-windows-x64.zip` | Separate versioned V1 export. For this local setup only, start the matching standalone server with **RRO Server Control.hta**, extract the client separately and open **Rush and Revenue Launcher.hta**. |
| `RRO-Godot-Client-Source-<version>.zip` | Source project for developers. It requires Godot. |

## First-session path

1. **Create a character.** Choose an appearance and name. Compare seven jobs and their three specializations. Dotted outlines suggest two stats and a skill. Allocate five points above the starting stat values of five, then select one starting passive. **Create & play** saves your build. The first character is free. Each additional character costs $1,000 from the shared account. All characters share the original $5,000.
2. **Visit Motor Row.** Inspect six offers in person. Try the controls from inside, take a test drive or take the free used bike. Compare cash and loan payments before confirming. The Canto - Pip costs $400 up front and $43.75 per full month at the introductory cash price. The Bracken - Jetty costs $500 and $28.15 a month. The bike costs 15 Physical Health at clock-in. See [vehicle terms](CAREER.md#shop-for-a-car).
3. **Choose a home.** You can live with parents for 2% of shift income, rent, buy or build. Use **Shop homes** to find sale signs. Get out and press **E** at a sign to inspect that address. If **Tour home** is offered, walk inside and check the unit number before you decide. Touring leaves the listing open. Return to the sign to review the price and confirm. See [homes, financing and moving](CAREER.md#find-and-furnish-a-home).
4. **Get to work.** Board your parked vehicle and select **Look for job** to route to a restaurant. Walk to the host stand, press **E** and choose **Work here** to see openings and apply. Choose **Be seated** to dine instead. Once employed, choose work as your destination. Choose manual driving or automatic travel. Walk inside and press **E** to pick a duty and clock in.
5. **Learn a station.** During prep or service, walk up to an empty dining table with your hands free. Press **E** to sit and **T** for **Training**. Keep the table while trying more drills. Close the drill and press **E** to stand and free the table. The first successful exercise per shift refills your rested XP to 1,000.
6. **Work a shift.** Walk up to a table or station, aim at it and press **E** or click. The [activity guide](ACTIVITIES.md) explains each task. When finished, face the host stand and hold **F** to clock out and see your performance and reviews. Go outside on foot to find your parked vehicle.

Returning players resume an active shift or visit first. Otherwise the game checks the saved home, street or vehicle location. Losing access to a friend’s home may send you back to your own. Your parked vehicle has its own saved position.

## Controls

On the phone, open **Utilities → Options → Graphics → Edit UI** to scale the interface or move and resize individual panels. Select **Shift** to adjust the layout for your role. The [HUD guide](ACTIVITIES.md#customize-your-shift-hud) covers snapping, shortcuts and filters. Use **I → Fishing** in the shared Inventory to review your gear.

In the character list, **My data → Choose folder & save** exports [your account records](CAREER.md#export-your-account-data) to a private JSON file. It contains your email and purchase history. Keep it separate from files you share.

| Context | Input |
| --- | --- |
| Walk, steer and look | **WASD** and mouse. **Shift** runs, sprints on the bike or accelerates a car to its model limit. |
| Use a furnishing or exit your home | Face it and click or press **F**. |
| Board a vehicle | **E** or click on foot. To get out, stop clear of the travel lanes and crossings, leave room for the door and press **E**. |
| Navigate | **M** for the map. With a phone or tablet, right-click a street to set a destination. In a car with built-in navigation, **F** toggles Auto on a route. At a house, approach a door and press **E** to enter. |
| Request a ride | Aim at another driver’s stopped car and press **E** or click. The driver accepts with **Y** or declines with **N**. |
| Greet a passerby (after 46.1) | Face a pedestrian and press **E** to wave. To pet a cat or dog, step close and look down for the **E** prompt. Step away to stop. |
| Use a phone | **P** or **Esc** during ordinary play. Everyone starts with a Brick 5. |
| On duty | **E** or click to interact, **C** to see your character, **I** for inventory, **N** outside a text field for your private notepad, **Tab** for shift controls. |
| As a diner | **M** for the menu when available, **R** to call the server, **F** to stand or return to your seat. |
| Build at home | **B** enters Build mode with permission. **V** switches camera. Rotate furniture with **−90°**, **+90°** or the wheel. **Ctrl + click** reviews a sale, **X** stores a piece and **Save** returns to play. |
| Back out | **Esc** closes the active panel first. On the phone, open **Utilities** for Options, Main menu or Desktop. |

## Find help while playing

Open **Utilities → Support** for articles and **Copy support details**. The copy button puts your version, system, district and phone model on the clipboard. Paste them into a report with the address and what you did just before the problem. You can also browse articles in **Apps → District Wiki**.

In the update after 46.1, search for words in any order, such as **home tow**. Open an article and use **Back** to return to your results. For map sources, clear the search and select **Map credits** in Support.

## What the current V1 client supports

- [Travel and rides](CAREER.md#choose-a-destination) with nearby players, parked vehicles, passenger controls and live access changes.
- [Home visits](CAREER.md#invite-friends) with single visits, keys and optional permission to rearrange furniture. Group up in the same home and ride together or go separately.
- A phone with friend requests, private messages and photos you can keep private or share with Friends or Everyone. Upgraded phones add seven games. Kite Post, Glass Kiln, Pearl Tide and Salt Crypt have run-specific upgrades and serverwide leaderboards. The original three games are under **Classics**. The clock keeps running during a shift.
- [Dining out](CAREER.md#at-a-restaurant-as-a-guest) with up to two player diners per shift. Invite a second diner before ordering. Wait for the server’s arrival to order each course. Click served food and drinks to eat and sip. Each player pays for their own order. Select **Pay & leave** at any time to review your check, then **Leave restaurant**. Standing up alone leaves your table open.
- [Eight-ball, nine-ball, darts and pinball](design/PARLOR.md) with shared results and optional agreed wagers.
- Restaurant jobs, transferable skills, gear, home and business ownership, construction, payroll, supplies and NPC coverage. See the [latest playtest notes](NEXT_PATCH.md) for tested behavior and limits.

## Work and minigames

**Front of house.** On the host map, colors indicate server sections. Empty, Sat and Blocked show seating status. NPC hosts respect blocked tables. A player can override the mark. Complete a greeting to earn that party’s tip. Any server may greet. A coworker who greets in your section sends a heads-up.

**Orders.** With service tablets, select the table, enter each seat’s items and send the course together. Looking down at a tablet or pad breaks eye contact. Without a tablet, take your own notes and enter the order at a fixed POS. Closing the notepad saves it privately on the server. Sending an order is a separate action. See [notes and POS](CAREER.md#notes-and-pos).

**Drinks and food.** Carry one item by hand or take a small or large tray from the kitchen pass or drinks station. Aim at a glass or ticket to collect it. Drag items into balance and press **E**. At the table, drag food and drinks to guests in the overhead view. At the bar, drag a finished glass to the hand icon to carry it or match it to a ticket on a numbered pad. Drag a bad pour to the sink to start over. Verify ID before serving alcohol. Ring in a drink served ahead of the sale on that guest’s check. A glass a guest refuses stays on the tray. Finish a split round within one minute of the first handoff to avoid a split-delivery penalty. Use **Recook** at the heated pass for a replacement, then pick it up and deliver it to the original seat. See [bartending](design/BARTENDER.md) and [kitchen timing](CAREER.md#cook-several-orders-at-once).

**Service recovery.** Clear dishes, clean spills with the mop bucket and restock stations. Work goes on while you help another station. Claiming a new task can release unfinished work to the crew. Active pans keep cooking.

## Character and role progression

**Your level counts learned skills.** One character can learn all 694 skills across seven jobs. The free starting skill counts once. Unspent points leave your level unchanged. Existing saves retain skills, XP and banked points. A separate role level unlocks equipment.

- Each job has one class XP bar. Complete a guest ticket for 20 class XP or a house task for 10. Every 100 class XP or 1,000 personal XP earns a point you can use in any job.
- Open **Skills** or press **C → Profession** on shift. Select a job to see its XP and four paths around a plate tracking your overall progress. Drag to pan, scroll to zoom and pick a skill on the tree or from the list. Follow the highlighted route to an available skill and choose **Learn skill**.
- Each skill can be learned once. Practice and Mastery improve techniques. Extra uses extend an active ability. Follow smaller stat bonuses toward shared passives and check the tradeoffs before spending a point. **My bonuses** shows how these effects combine.
- Matching your clocked-in duty adds 10% personal XP. Travel, rested XP and a qualifying meal at another restaurant can also increase personal XP. See [character growth](CAREER.md#character-growth).
- Posted wages apply to time on duty. Tips follow the first greeting. Bartenders can earn commission on eligible sales. A separate daily bonus pool earns $100 per open hour up to $1,000 per restaurant, subject to a settled check, regional performance and time worked. See [pay and bonuses](ECONOMY.md).

## Restaurant design studio

Press **B** on your commercial lot or open the studio from **My restaurant**. Lay floor tiles anywhere inside the deed, including separate buildings. Draw walls and place openings. Use **Lot tools** to add parking and stairs. Tables and equipment can go on any of four levels with support and a clear route to the street. Keep both ends of each staircase clear.

Use **Ctrl+Z** to undo. Check the quote and press **Ctrl+S** to submit the plan. Wait for confirmation before leaving. A rejected plan stays open so you can move a blocked piece or reduce the cost. **Discard** drops the draft after confirmation. See [shared construction tools](CITY_PROPERTY.md#shared-construction-tools).

Choose furniture for seating, prep, service, comfort and reliability. Check the working equipment count and repair worn items. A working bar well creates a Bartender position. See [restaurant construction](CAREER.md#design-the-restaurant) for clearance and prices.

## Run or export from source

From a repository checkout, use [Play.cmd](../Play.cmd) for local play. For an explicit developer export, use Node 24, Godot 4.4.1 with the Windows Desktop export templates and a running local server at `http://127.0.0.1:8788`. Run the following from the repository root after installing dependencies.

```bash
npm run stage:models
godot --headless --path apps/client-godot --editor --quit
godot --headless --path apps/client-godot --export-release "Windows Desktop" "build/windows/Rush & Revenue Online.exe"
```

The source-client archive uses `client-source/project.godot`. The repository project is `apps/client-godot/project.godot`. The [Windows playtest workflow](../.github/workflows/playtest-windows.yml) packages both Windows runtimes separately from this manual export.

## Troubleshooting

- **Server unavailable.** Ask the host to check the server panel and public tunnel. A player only needs the client launcher.
- **Character name error at sign-up.** Ask the host to update the server and reopen the current client. Choose your name during creation.
- **Old build folder remains.** Close running copies and reopen the launcher. A successful startup lets the updater retire inactive packages. It keeps the previous version after failure and skips running builds, saves and unrecognized folders.
- **Furniture won’t place.** Check permissions, available funds, footprint, entrance clearance and the property limit.
- **Cannot claim work.** Finish or release the previous task, stand if you’re seated and check who owns the next task.
