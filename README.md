# Rush & Revenue Online

**Windows playtest** · [Client launcher](https://github.com/Maergoth/rro/releases/download/playtest-52886699490-1/RRO-Client.exe) · [Server control panel](https://github.com/Maergoth/rro/releases/download/playtest-52886699490-1/RRO-Server.exe) · [All releases](https://github.com/Maergoth/rro/releases)

Players can reopen their launcher to update and play. Hold **Shift** while opening it for settings and **Full file scan**. Both apps fetch the newest complete Windows release. Hosts control when to restart a running world through the server panel.

**[Start playing](docs/GAME_README.md)** · [Controls](#controls) · [Shift guide](docs/ACTIVITIES.md) · [Career, travel and property](docs/CAREER.md) · [Playing bartender](docs/design/BARTENDER.md)

**[Next update and restart checks](docs/NEXT_PATCH.md#december-31-restart-handoff)** · [Host guide](docs/SERVER_README.md) · [Windows updates](docs/WINDOWS_RELEASES.md) · [Linux x64 setup](docs/LINUX.md)

This page describes the source checkout. The Windows downloads follow published releases. Check [what changed after 46.1](docs/NEXT_PATCH.md) before looking for a new feature in an installed copy. Some screenshots show earlier controls.

**Alpha 2 (0.2)** has passed all 35 [acceptance checks](docs/ALPHA_BACKLOG.md) on `develop`. The [feature list](docs/ALPHA_FEATURES.md) covers multiplayer service, seven jobs, progression and housing. See the [roadmap](docs/ALPHA_ROADMAP.md) for test results and reproduction steps. `npm run check:alpha` also checks [two open installed-client reports](docs/POLISH.md#alpha-2-follow-up). The [release gate](docs/V1_RELEASE_GATE.md) identifies what has shipped. Read [world recovery](docs/WORLD_RECOVERY.md) before updating the host.

For project history, see the [December 20 playtest](docs/design/PLAYTEST-DEC20.md), [server measurements](docs/performance/DEC20-SOAK.md) and [earlier shift handoff](docs/design/SHIFT_HANDOFF.md). Current work is tracked in [the world handoff](docs/WORLD_PASS_HANDOFF.md) and [performance notes](docs/performance/README.md).

**[Alpha work plan and acceptance tests](docs/design/ALPHA-SERVICE.md)** · Follow one table from entry through delivery, clearing, washing and settlement. The plan includes checkpoints for every role and distinguishes proposed tests from verified features.

**[The regional campaign](docs/design/CAMPAIGN.md)** is the starting point for design work. Rush & Revenue plays like a team war game. Each restaurant is a base. Crews compete for a finite customer pool, visit rival bases and try to keep their own address through good and bad months. Read the worked allocation and paid challenge examples before adding another minigame.

**[Gameplay implementation guide](docs/GAME_DESIGN_DOCUMENT.md)** · [Archived design book](output/pdf/RRO-Game-Design.pdf) · [34 system contracts](docs/design/SERVICE.md) · [47 acceptance cases](docs/design/DRILLS.md) · [Run the builds](docs/OPERATIONS.md)

**[Restaurant flow study](docs/design/RESTAURANT_FLOW.md)** follows a full day from receiving to clock-out, with operational sources, decisions for each station and tests for the next build. Use [the activity guide](docs/ACTIVITIES.md) for the current inputs, scoring and release rules.

## Menu and guest voices

[Voice Studio](docs/voice/RRO-Voice-Studio.html) · [Actor script](docs/voice/RRO-Voice-Script.csv) · [Producer guide](tools/audio/ACTOR_IMPORT.md)

Send the actor the standalone HTML file. Download it and open it in desktop Chrome or Edge. Record only the guest’s bold green words. Read the gray context silently. **Test order → Just the cola** lets you record the short connecting word and hear the order with your other takes. Space starts and stops a take, P plays it back, and the arrows change lines. The script has 553 customer phrases plus 14 alternate reads. Allow about 76 minutes at eight seconds per read, plus breaks and retakes.

**Continuing a recording session?** Export a backup before switching versions. Reopen the same file in the same browser profile or choose **Resume ZIP**. Use **Unrecorded** to skip completed prompts. The previous script contributes up to 446 customer takes. The four retired greetings stay in the original backup and never enter a customer voice.

Use **Export ZIP** at breaks and at the end. The default **Compact** ZIP stores each original once as a lossless FLAC, plus the script and your noise reduction setting. The studio and game importer apply **Light** when selected. For separate cleaned and original WAVs, choose **Session → ZIP format → WAV** with Light on. **Resume ZIP** opens either format in a separate session. You can open an older WAV ZIP and export it again as Compact. No audio uploads automatically.

After changing the game script, run `node tools/audio/studio/build.mjs` and check the actor cues in the CSV before distributing the next version.

[Browse the menu](docs/menu/index.html) · [Plate examples](artwork/review/menu-customizations.png) · [Menu and speech handoff](packages/game-data/menu/IMPLEMENTATION.md)

Run `node tools/menu/serve.mjs` and open [the local menu book](http://127.0.0.1:4977/docs/menu/). Select a dish, change its toppings, choose a voice and press **Play order**. Adjust **Pause length** during playback or roll a new guest's pace. Use `node tools/menu/generate.mjs --portable` for a single offline file that includes all six voices.

## Choose a destination

After saving a new character, choose a vehicle at Motor Row, then choose family housing, rent, buy or build on a lot. You start with a Brick 5 phone. Look up listings in **Apps → Store → Homes** off duty and inspect the address at its sale sign. Returning characters resume from their saved location when it is accessible. Their parked vehicle has its own saved position.

Walk up to your vehicle and press **E**. Drive freely or press **M** to pick a destination. A built-in navigation display also supports **F** for Auto. Press **F** again, steer or brake to take over. Face another player’s stopped car and press **E** to ask for a ride. The driver answers with **Y** or **N**. On foot, use **Utilities → Tow** on your phone to send your car to the nearest Relay or to your home. The tow moves the car and leaves you where you are.

**On develop after 46.1** you can face a pedestrian and press **E** to wave. If you spot a cat or dog, step close, look down and press **E** when the pet prompt appears. Watch for crosswalks, signals and stop signs when driving. Hitting a pedestrian costs Mental Health.

The regional street shares player positions within 160 metres. Use an address and apartment number to meet a friend. A change to your home invitations or keys refreshes the map and destination list with the next successful street update. Choose a role and clock in at work. After a meal or shift, walk outside to the parked vehicle.

At home, click a furnishing to use it. With edit permission, **B** enters build mode, **V** switches between overhead and first person and **Save** returns to play. Home placement supports half-grid positions. Budget for walls and floor costs. Moving keeps items that do not fit in storage.

[Driving and parking](docs/CAREER.md#choose-a-destination) · [Finding a home](docs/CAREER.md#find-and-furnish-a-home) · [Invitations and keys](docs/CAREER.md#invite-friends) · [Finishes and landscaping](docs/CAREER.md#finishes-and-landscaping)

## Visit a restaurant

Visit the host stand. At a restaurant where you don’t work, choose **Be seated** to dine or **Work here** to apply. Two authenticated diners can share a table by invitation. Each controls their own order and payment. You can leave your chair to explore, watch or [play a game](docs/design/PARLOR.md) and come back within the one-hour visit.

Choose your course from the in-world menu when the server arrives. The server acknowledges the order. Click a delivered drink to sip or a dish to take a bite. Pace yourself with cold and hot drinks. You can request attention or order a refill. To finish at any time, choose **Pay & leave**, review your check and select **Leave restaurant**. Undelivered items are refunded when the check closes. A qualifying paid main at another restaurant can [boost personal XP](docs/design/PLAYTEST-DEC20.md#what-players-will-see).

For the implementation contract, pacing and verification steps, see [Dining visits](docs/design/ALPHA-SERVICE.md#dining-visits).

## Your first shift at an NPC restaurant

If unemployed, choose **Look for job** in your vehicle and route to a restaurant to see openings. Check listings through a newspaper, computer or phone. At an NPC employer, clock in for the job you accepted. Consistently good work unlocks other duties there. You can cover a teammate from day one. Player-owned restaurants allow flexible duties.

Check the local rush forecast and **Service Standards** before clocking in. The **Guide** button opens the same reference during service. Clocking in at an idle restaurant starts a full shift. Take the first **five minutes** to practice or borrow a tool while [diners line up outside](artwork/review/career-npc-prep.png). The first group can enter at 5:00 and the next at 5:10. Joining an existing crew keeps its original clock. [NPC coworkers](artwork/review/career-npc-service.png) cover vacant seats at NPC venues. Player owners can switch them off before service.

For the server handoff, start Career normally. Idle NPC competition uses [regional estimates](apps/server/src/market.ts) and writes one counter per rival. `ensureNpcShifts()` explicitly stages full restaurants for test scenarios. Only call it when a fixture needs populated rivals. [Opening and hiring tests](tests/npc-shift.test.mjs) cover the new-player path.

## Crew playtest

[Role decisions and replay instructions](docs/playtests/ROLE-AUDIT.md) · [Current activities](docs/ACTIVITIES.md#activity-directory) · [Kitchen](docs/playtests/KITCHEN-AUDIT.md) · [Front of house](docs/playtests/FRONT-OF-HOUSE-AUDIT.md) · [Leadership](docs/playtests/LEADERSHIP-AUDIT.md)

Build with `npm run build:server` and run the focused checks in the role report. Keep dish targets in [menu.ts](apps/server/src/menu.ts), visit order in [meal-sequence.ts](apps/server/src/meal-sequence.ts), heat and tolerance curves in [plate-timing.ts](apps/server/src/plate-timing.ts) and delivery decisions in [meal-delivery.ts](apps/server/src/meal-delivery.ts). The client can show plate age and quality. Keep diner standards private.

Check each course’s own order time and the [separate clock for cooling](docs/ACTIVITIES.md#the-table-and-the-plate). For a paired menu, use `firstCourse`, `secondCourse` and the ticket’s `tomato` flag. Reorders and paid challenges get the steak alone. Test the [grill](artwork/review/career-recipe-target-duo.png) with `tests/menu.test.mjs`, `tests/whole-cuts.test.mjs` and `tests/recook-flow.test.mjs`.

## Test a full shift

- **Working owner** | Choose Host / Busser, Server, Cook, Dishwasher, Chef, Manager or Bartender at a staffed bar. Your shift work earns the same XP as any other player's. You keep menu, purchasing and seating controls at the restaurant you own. See [the ownership and migration tests](tests/working-owner.test.mjs). The Manager can [request cover](artwork/review/career-manager-call.png) for 20 seconds. The recipient chooses whether to help.
- **Cook or Chef** | Check the [recipe target](artwork/review/career-recipe-target-menu.png), then watch [both plates](artwork/review/career-pass-progress.png). The first can lose quality while you finish the second. A diner can send their own plate back once. The original order clock keeps running.
- **Bartender** | Counter seats belong to the bartender. Use the printer for open drinks, stage up to eight at the well and pick up the glasses you need. A partial handoff keeps the ticket open until the last glass clears. See [bar service](docs/design/BARTENDER.md).
- **Host / Busser** | [Clear what remains](artwork/review/career-host-turnover.png) after the Server’s last visit. A late reset no longer cancels an already paid check.

- **Owner or Manager** | Open [Shift plan](artwork/review/career-stock-shift-plan.png). Check the projected closing cash. Hover over Service costs to see the furniture cleaning charge. Set the last seating two or five minutes before close, or leave admissions open. The [Owner report](docs/playtests/OWNER.md) compares each choice.
- **Server or Host** | Check **Sections** on the company computer or look up the assigned server at the host stand. Anyone can greet a party. The greeter earns the tip. Each $1 in tips earns one reward point in the first hour. Later hours use average tips per hour.
- **Dishwasher** | Clearing a table moves real dishes to the sink. [Quick rack](artwork/review/career-dish-rack.png) handles tableware. [Scrub](artwork/review/career-dish-pan.png) also clears cooked-on pans. Compare the cost of staying with hiring relief.
- **Any worker** | Look for a visible mark on a dirty surface. Approach it and preview a wipe. Bussing clears the tabletop. [Chairs](artwork/review/career-chairs.png) accumulate crumbs over multiple parties. A guest who notices can complain. An inspection failure halves appeal for 24 hours or until a clean inspection with guests present. Closing cleanup removes 80% of ordinary surface dirt. Restroom dirt and dispenser levels carry over to the next shift.
- **Special visitors** | [Friends wear a badge](artwork/review/career-visitors.png), tip 30% and leave no mess. Food critics dine anonymously. The crew learns which table they visited when the review posts. Open [Room check](artwork/review/career-guest-report.png) for recent reviews and your chance of a friend visit. Each extraordinarily happy diner raises it by 0.1 percentage points, starting at 1%.

[Five- and six-worker playtests](docs/playtests/CREW.md) · [Eight cleaning surfaces](artwork/review/career-sanitation-areas.png) · [Sanitation and private guest expectations](docs/CAREER.md#keep-the-room-clean)

## Play Career

For a local source checkout, open **[Play.cmd](Play.cmd)** on Windows with Node 24+ and Godot 4.4.1. The first run stages artwork and builds a local server. Its world is separate from the one reached by the [public Windows launcher](#player-installation-on-windows). See [Career](docs/CAREER.md) for the full player guide.

**Graphics on Windows.** Windows requires Vulkan. Play selects the NVIDIA build automatically when the runtime and hardware are available. Supported GPUs start with DLSS Quality and frame generation off. Graphics settings control image quality and frame rate directly. If Vulkan fails to start, update your graphics driver, restart Windows and try again.

Published Windows client packages include both the standard Godot runtime and the verified NVIDIA runtime. The optional runtime stays outside Git source control. The tested setup uses [NVIDIA’s Godot fork](https://github.com/NVIDIA-RTX/godot/tree/nvidia-pt-dlss) at `49a825dc5` ([Windows editor build](https://github.com/NVIDIA-RTX/godot/actions/runs/41390391716)) and the production x64 Vulkan libraries from [Streamline 2.10.0](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0). Put `godot.windows.editor.x86_64.exe` in `run/rtx-test/engine` with `sl.interposer.dll`, `sl.common.dll`, `sl.dlss.dll`, `nvngx_dlss.dll`, `sl.reflex.dll`, `sl.pcl.dll`, `NvLowLatencyVk.dll` and their license files. For frame generation also include `sl.dlss_g.dll` and `nvngx_dlssg.dll`. The release workflow restores the pinned runtime with `python tools/three/restore_rtx.py` and stages its isolated import cache under `run/rtx-test/client`. The package includes shared game assets, both Vulkan runtimes, their respective import caches and the NVIDIA production libraries and notices.

![Rush & Revenue Online title menu](artwork/review/career-title.png)

Account signup requires only a username, email and password. Passwords are salted and hashed with scrypt on the server. The client stores only its session token in its session configuration. On a fresh account **Play** opens the creator, where the player chooses their character name. On return, [Your characters](artwork/review/career-characters.png) lets you select a worker or create another. Each account starts with $5,000. The first character is free. Each additional character costs $1,000 at checkout. All your characters share one wallet. Every worker can spend its full balance, including money earned by your other characters. Skills, equipment, cars and jobs stay with the individual.

**Escape** backs out of an active panel first. During ordinary play, press **Esc** or **P** to bring up the phone. Open **Utilities → Options** to adjust settings or **Utilities → Support** for help. **Main menu** and **Desktop** ask you to confirm before leaving. The world clock keeps running. In the creator, **Back to title** asks before discarding a draft.

- **Display** controls window mode, resolution, frame cap, VSync, rendered FPS and supported upscaling and frame generation modes.
- [Quality](artwork/review/career-surfaces.png) offers Performance, Balanced, High and Ultra, plus Ultra RT on supported hardware. Use the first-person preview arrows to inspect the table, floor, coffee bar and brick wall. **Surface detail** changes the materials independently of render scale. Compare [Original](artwork/review/first-person-original.png) and [Parallax](artwork/review/first-person-parallax.png) at identical camera and light settings. See [preset settings and rendering limits](docs/CAREER.md#graphics-and-display).
- **Appearance** uses high contrast. Choose ink width and rim lighting independently of the quality preset. Each tab has its own reset.
- [Sound](artwork/review/career-sound.png) has separate music and effects levels. **F8** toggles game audio.

**Desktop diagnostics.** The source launcher writes to `run/logs/desktop.log` and keeps one previous file, each up to 2 MiB. For a failed action, match its request ID to the server entry. The client records the operation and status without the request body. Godot also keeps its normal logs under `%APPDATA%\Godot\app_userdata\Rush & Revenue Online\logs`. Set `RRO_DEBUG=1` to enable the optional F12 development console.

1. **Make your character.** Follow one appearance category at a time. Try a tile to see the change and a short reaction. Lock favorites before **Randomize**. **Undo** restores the previous look. Open any row on **Review** to change it. Hair is free. Use hex colors or the wheel to set both clothing colors. Shop after moving in.
2. **Choose a direction.** Pick a [role](artwork/review/career-direction.png) and [path](artwork/review/career-presets.png). Everyone starts with 5 each in Stamina, Intellect, Dexterity, Charisma and Luck. You get five stat points and one skill point to spend yourself. Dotted green outlines suggest two [stats](artwork/review/career-dish-stats.png) and one [skill](artwork/review/career-training.png). Use + and − to [adjust your build](artwork/review/career-dish-example.png). Reset refunds the points on that page. Switching paths clears both choices. Anyone can buy or finance a restaurant later. The character who pays for that address keeps control of its borrowing and building decisions on any duty.

   Your stats travel with you. Learn a skill and its linked stat helps more with matching tasks. For example, Dexterity helps a Cook time a pan. Learn Steady Pour as well and that same Dexterity helps with drinks when you cover for a Server. Each point invested in Luck and each safety rank for the current task’s duty adds 10 percentage points to your chance of halving a mistake penalty, up to 100%.

   **Each skill adds one level.** Start with one passive, then follow the connected skills in each job. One character can learn all **694 skills** across seven jobs. Every skill costs one point and can be learned once. Existing characters keep their progress, XP and banked points. Equipment can still require a specific role level.

   Earn 10 job XP for a house task or 20 for a guest ticket. Every 100 XP in a job or 1,000 personal XP earns a skill point. For example, if you started with Steady Pour, five Server drink orders can pay for its Practice step or the Bartender starting skill Measured Pour.

   Open **Skills** or press **C → Profession** during a shift. Choose a job to view its XP and four paths. The center plate tracks overall progress. Drag to pan, scroll to zoom, and select a skill on the tree or by name to trace its prerequisites. **My bonuses** totals the effects of shared passives. [How to read the tree](docs/CAREER.md#character-growth)
3. **Start at Motor Row.** After saving a new character, walk the lot, inspect cars and pick cash, financing or the free bicycle. Choose a home in the region where you intend to work. Shop through the newspaper outside, a computer or a phone.
4. **Meet at home.** Players on the same server can gather in one home. Press **G** and choose **Start a crew here**. Friends can join at the house. Crew members keep separate vehicles. Characters on the same account share its wallet.
5. **Choose a destination.** Travel together or separately. Open the district map with **M** and right-click to set a custom destination. Use **V** to pick another stop when stationary and **F** to toggle automatic travel on a route. At work, choose a duty and clock in. [Playing together](docs/CAREER.md#play-a-five-person-opening).
6. **Scout and work.** Select a building for its estimated buyout in dollars, reputation, competition, menu price and staff. A vacant lot shows its asking price and lot score. Clock in and use **Closet** to borrow a work tool. Check the host stand for table assignments. Menus going down are a clue that guests may be ready. Read table and seat numbers before lifting a tray at the pass. Carry it to the table and remember who ordered what.
7. **Close together.** Open **Shift** and lock the door to stop admissions. Let the last diners finish, then close the store. Watch the elapsed clock. Walk used settings back to the pit. Take the mop bucket from its dock, clean the actual spill and return it. While closing, budget $2/min for the building plus each remaining worker’s hourly wage. Leaving a batch unfinished costs $1.50 in relief.

[Direction](artwork/review/career-direction.png) · [Paths](artwork/review/career-presets.png) · [Stats](artwork/review/career-stat.png) · [Commute](artwork/review/career-car.png) · [Bag](artwork/review/career-bag.png) · [Work gear](artwork/review/career-item.png) · [Neighborhood](artwork/review/career-jobs.png)

[See how a Server earns points and learns skills across three jobs](docs/ALPHA_CAREER.md#char-03--one-skill-web).

**[Shift loot](artwork/review/career-recap.png).** Perform a scored step for a guaranteed shop discount. Each full hour worked earns another [purchase opportunity](artwork/review/career-loot.png). Servers compete for table tips. Other roles use the average action score. Each point over 85 adds 1% Epic and each point over 95 adds 1% Legendary. Every hourly miss gives a Rare item at 25% off. Buy, pass or leave each offer pending at home. [Odds and tip formula](docs/CAREER.md#shift-loot) · [Spare example](artwork/review/career-loot-spare.png) · [Equip an item](artwork/review/career-loot-gear.png).

**Shop off the clock.** Green and blue gear is for sale directly. Open the [World auction](docs/CAREER.md#shop-and-world-auction) from the dashboard or Shop. From level 2, bid separately on Epic work gear and four [furniture lots](docs/ALPHA_2_CHANGES.md#furniture-and-rewards) every eight hours. Each lot offers two copies. Winning bids come out of the shared wallet at settlement. Orange items come from shifts.

**Build for the work you want to cover.** Each of the seven [purple sets](artwork/review/career-gear-set-loot.png) has four pieces. Equip any two different pieces together to activate both effects once. Each of the seven orange items works on its own. A [Host wearing On the Line](artwork/review/career-gear-cover.png) earns +3 points for kitchen work and another +2 for prep and cooking. Tasting Flight helps with plates at the pass, on the floor and in the dish pit. The activity determines the bonus, regardless of class or clock-in job. [Check your slots](artwork/review/career-gear-slots.png) · [All effects](docs/CAREER.md#limited-editions).

**Recognize a crew.** [See all seven outfits](artwork/review/career-rare-lineup.png). A shirt with a pocket pen, shoes and an emblem belong to the player. The restaurant buys and lends the fourth piece through [Closet](artwork/review/career-social-closet.png). A borrowed High Tide Sprayer can complete a pair with your High Tide Clogs. Return the sprayer and the cuff disappears unless two other pieces still match. [View the models](artwork/review/career-rare-catalog.png) · [Edit the Blender source](artwork/source/RRO-Rare-Gear.blend).

**Find a teammate.** Right-click another player or choose **People**. [Examine](artwork/review/career-social-examine.png) their worn pieces and rotate an item, send a [private message](artwork/review/career-social-chat.png) or mute the character. Messages last through this shift. Mute carries over. An owned phone also lets you find players online, manage friends, send messages, play minigames and share photos with friends. Closing it returns you to your shift.

**Check your pay.** The clock-in screen shows each job’s hourly wage. Owners can use **My restaurant → Edit wages** between shifts. The default Server rate is $15/hour plus tips. Other jobs start at $30–$40/hour. **Clock out** to collect wages and confirmed tips. Covering a task keeps your current rate. See [hourly pay and NPC coverage](docs/ECONOMY.md#hourly-pay). A restaurant with a settled check can earn a daily bonus pool of **$100 per open hour, up to $1,000 per world day**, adjusted for regional standing. See [payout examples and the vacancy issue](docs/design/PLAYTEST-DEC20.md#daily-service-bonus).

**Plan the shift.** Open the [interactive shift budget](docs/economy.html) in a browser. Compare a quiet café, five friends and a dinner rush. Adjust staffing, guests, tips, debt and commute to see what the restaurant keeps and what one worker takes home. The [economy plan](docs/ECONOMY.md) separates live rules from experiments. During service, check **Shift plan** for payroll. Workers see their own pay and tips in the shift report.

**Play through the server tick.** Look with the mouse and walk with WASD. Hold Shift to move faster. For Physical Health, press **H** at first aid. Take a mental break in the walk-in or on the service pad. Health carries between shifts. See [recovery and crew coverage](docs/CAREER.md#prepare-for-service). The client already knows the walls, furniture and openings. Current clients use 50 ms action windows, a 150 ms allowance for transit and up to four movement settlements per second. The world clock still ticks once per second. The [action bar](artwork/review/career-network.png) shows pending work. You can play the next step while the server verifies your claim. Two players can split two tickets in one batch. The earliest valid click on each ticket wins. Exact ties use arrival order. Once settled, a result stands.

**Cover a coworker.** The work determines the effort. A host spends little energy seating guests and can step away to refill dispensers. Cleaning the restroom draws on both health pools and leaves your hands dirty. Stamina and Dexterity help. Wash before handling food. Talking to tables draws on mental health and a loaded tray takes physical effort. Slowing down in a crowded aisle helps keep the order intact.

**Learn an active ability.** Open **C → Profession → Server** and select **Drink Forgiveness** or **Floater**. Drink Forgiveness delays drinks until the mains without a penalty. Floater can add $4 per guest on eligible fountain rounds. Bar orders follow the normal ID and mixing rules. Activate before the first input. A rank buys one use per shift.

**Claim a site.** Choose among 13 regions in six countries, with 130 initial NPC rivals across 650 addresses. Each 12 × 9 km district uses real streets. Switch between **Traffic**, **Competition** and **Expenses** to compare streets. Nearby rivals compete for the same customers. Only listed sites are for sale. The selection rotates on Mondays at midnight New York time. Restaurants stay put. The three nearest unbeaten opponents ask for quality 70, 75 and 80. Each win needs three completed human tickets and one reviewed party. Later opponents require 85. Three wins unlock paid PvP challenges. All restaurants compete for a finite regional pool immediately.

**Read the local clock.** Breakfast runs 07:00–10:00, lunch 11:00–14:00 and dinner 17:00–20:00 in the restaurant’s time zone. Your location, concept and menu affect which rush is busiest. Rushes bring more guests and a sales premium. Hourly rates stay the same. In quiet hours reviews carry 1.5× as much weight. [Compare the shift rules](docs/CAREER.md#local-service-hours).

**Open on your terms.** An owner can click the opening status to edit weekdays and dates. An open, built day without a live shift receives one simulated NPC hour. Closed days cost only passive upkeep.

**Recover from bankruptcy.** [Weekly penalties](docs/ECONOMY.md#weeks-without-funds) begin after seven consecutive days with $0 in the shared wallet. Restaurant funds are separate. At week 12, the account enters **Bankruptcy**. You keep your characters, jobs and restaurants and can play indefinitely with the week 11 penalties. Earn even one cent with any character to clear them for everyone. Starting over is always a manual choice.

[Appearance](artwork/review/career-wheel.png) · [Starting skills](artwork/review/career-training.png) · [Crew options](artwork/review/career-path.png) · [Home region](artwork/review/career-start.png) · [Opening days](artwork/review/career-schedule.png) · [Live task](artwork/review/career-action.png)

**Save location.** The public client uses the host’s world. The Windows server launcher keeps its default database in `%LOCALAPPDATA%\RushRevenue\Server\world\rro-v1.sqlite` outside version folders. Stop the server before backing up the whole `world` folder. See [server operations](docs/SERVER_README.md) for other launch modes.

![Practice pouring a drink](artwork/review/activity-pour.png)

[Dish station](artwork/review/career-practice.png) · [Wash dishes](artwork/review/activity-scrub.png) · [Mop a spill](artwork/review/activity-spill.png) · [Repair the washer](artwork/review/activity-maintenance.png) · [Ticket preview](artwork/review/career-preview.png) · [Last call](artwork/review/career-closing.png) · [Ready to leave](artwork/review/career-washed.png)

### Set the menu and defend a review

Select [**Edit menu**](artwork/review/career-menu-full.png) as the owner before opening, or as a working owner, Chef or Manager. Keep at least one main, side and drink. Appetizers and desserts are optional. The forecast compares customer reach, average check and money left after ingredients. Your rating and neighborhood affect which meals guests can afford and how likely they are to choose a specialty. A guest priced out of your menu can go to a rival.

- **Value** takes $2 off each guest's base price and gives your restaurant 15% more weight in the regional draw.
- **Standard** uses the regional base price. Keep a burger and plain soda on the menu to welcome the widest range of budgets.
- **Premium** adds $3 per guest. [Try the steak and cooler alone](artwork/review/career-menu-editor.png) and compare the change in reach before saving.

Changes only affect new tables. Take the orders for all ready seats in the same course. Two matching orders can share a kitchen ticket. Two cooks can split the work. Check outstanding seats before leaving the pass.

**First dinner.** Save your menu, open Kitchen stock and choose **Fill cart for opening**. Adjust the suggested 25 portions and press **Place order**. The first delivery arrives instantly. Until you have a main available, new guests stay away. The owner or manager can [limit seating to three tables or pause arrivals](artwork/review/career-stock-pace.png) while the kitchen catches up. Watch the stock forecast and prep whole cuts before the drawer runs dry.

**Prep or close for training.** The first [five minutes](artwork/review/career-prep.png) of a new work shift are for the crew. Equip tools, review the menu and practice. Guests arrive automatically when prep ends. On a one-hour booking, the owner or an on-duty manager can choose [**Training only…**](artwork/review/career-prep-confirm.png) and confirm before the doors open. This keeps guests out for the entire hour. Each restaurant gets one such booking per New York calendar month, based on its start date. The restaurant pays operating costs and wages for players on duty. NPC staffing costs stop for closed training. There are no sales, tips or loot for that hour. An NPC employer keeps its regular service after prep.

**Learn on shift.** Sit at an available dining table to open **Training**. Sitting holds that table out of seating. Review the house menu, try a drill or switch stations. Grill practice uses real recipe times. Stand up to release the table. Clocking out or disconnecting also frees it.

**Earn rested XP.** [Pass a drill](artwork/review/career-training-reward.png) to refill your character’s reserve to 1,000 XP once per shift. Complete every stage in order for a menu exercise. The next 1,000 base character XP earned on live tickets count double. Unused XP carries over. Commute and rivalry bonuses add separately. Role and skill XP stay at their usual rates. See the [worked example](docs/CAREER.md#rested-xp).

**Greet within two minutes of seating.** Hover over the lines to see the guest smile or frown. Choose two different lines. When guests order, watch their words appear and fade, then select the item and any changes. When a joke lands, click **Laugh** or press **Space**.

**Serve in courses.** Collect ready orders together, including refills. Load the tray, carry it to the table and match each item to its seat. A rejected drink stays on the tray unless a guest passes it to the intended recipient. Partial delivery gives you one minute from the first handoff to bring the rest without a split penalty. For a spill or a poor result, choose **Recook** at the pass and select the table, seat and item. The replacement keeps the original charge.

**Cover a teammate.** When your queue is clear, [preview one waiting task](artwork/review/career-cover-offer.png) or open Cover for the full list. Only Start cover claims the ticket.

**Give guests time to eat.** [Seat the actual party](artwork/review/career-host-seating.png). Once the last course lands, run another table while they take their first bites. Return to [handle a request, box or clear dishes and split the bill](artwork/review/career-table-service.png). Guests can order more while eating.

**Coordinate visits.** Guests lose 1 satisfaction the first time each employee serves or checks on them at the table. Repeat visits are free, as is work at the stand, pass and bar. After the opening drink order, any teammate except the tip recipient can choose **Manager check-in** directly at the table. It restores 5 satisfaction once per party and helps the review.

**Check your work.** Review your own duties, guest comments and overall performance at the end of the shift. Individual actions affect the result without displaying a score after every step.

![Practice stations for a restaurant’s selected menu](artwork/review/career-menu-school.png)

**Refills.** Revisit Drinks after delivery, including during dinner. A refill returns you to the course you were on. A server can clear the table while the bartender is busy. The next choice opens when the drink arrives.

**Read the room.** Learn **Read the Table** to spot a table earlier. Each worker sees their own cues, and [anyone who notices can cover](artwork/review/career-sense.png). At the grill, compare the [browning food](artwork/review/career-pan-start.png) with the plated sample. **Pan Sense** and **Doneness Read** can alert you to each pan. **Ticket Watch** warns the Chef about approaching deadlines. See [how perception works](docs/ACTIVITIES.md#notice-a-table-and-take-a-repeat-order).

**Check in person.** Approach the working side of a table or station and press **E** or click. If you miss, a faint floor marker briefly shows where to stand. A wall blocks the interaction. Check a table to [catch a missed request](artwork/review/career-check.png) or check the grill for ticket times and burner assignments. Use **C** for your character, **I** for inventory and **Tab** for shift controls. Press **N** on duty outside text fields to record orders and seat splits for the [POS](docs/CAREER.md#notes-and-pos). Hover over the globes there to read their labels.

**Share the stove.** One cook can work a grill at a time. Each pan keeps cooking when you switch orders or step away. A teammate can take over an unattended pan. A [six-burner range](artwork/review/career-pan-shared.png) holds six pans. Another range adds capacity and [broken equipment](artwork/review/career-pan-disabled.png) takes it away.

**Stock the kitchen.** The owner or chef opens [Kitchen stock from Career](artwork/review/career-stock-home.png) or [Edit menu during a shift](artwork/review/career-stock-menu.png). The [first mixed order](artwork/review/career-stock-whole-first.png) arrives immediately. Under **Ready portions**, a patty costs $1.25, a steak $3.50 and a medallion $5.50. Five or more of one type cover all five thicknesses. Mix in [Whole cuts](artwork/review/career-stock-whole.png) to save 20% on the pieces your crew prepares. [Reorders](artwork/review/career-stock-order.png) take 24 hours with free shipping, four hours for $15 or one hour for $35. [Track arrivals](artwork/review/career-stock-whole-tracking.png) even when the crew has logged off. The restaurant pays at checkout. Closing costs credit prepaid ingredients.

**Portion meat.** A $14 strip loin yields five steaks that would cost $17.50 ready to grill. During prep or open service, any employee can select [**Prep ahead → Portion meat**](artwork/review/career-portion-shift.png) when the restaurant has whole cuts. Follow the [four highlighted guides](artwork/review/career-portion-board.png) from left to right. Swipe all the way across each one. The fourth valid swipe [puts five pieces in the drawer](artwork/review/career-portion-result.png) and earns 10 Mise en Place XP. Cut evenly for predictable timing or vary the widths to stagger flips. Hand-cut meat keeps for 90 minutes. Sealed cuts keep until used.

**Prep for the rush.** Order [tomato, basil, onion and cheese](artwork/review/career-stock-ingredients.png) by the portion or as whole packs. In **Prep ahead → Ingredients**, study the target cut before the guide fades. Your accuracy affects the yield. Make [five portions](artwork/review/career-portion-prepared.png) to save 20%, four to break even, or three if you trim too much. Every course takes the earliest expiring portions first. A fully stocked order goes straight to the grill. Missing ingredients get their own slicing step. Prepped basil lasts 20 real minutes, tomato 30, onion 45 and cheese 60. The clock continues offline. Unopened packs keep. [Prep and spoilage](docs/ACTIVITIES.md#prep-ingredients).

**Pick before heating.** Select a hand-cut or pre-sliced portion in the [protein drawer](artwork/review/career-protein-drawer.png), choose a free burner, then start grilling. Each pan takes one cut. A burned cut is gone. Practice uses its own supplies.

**Read the cut.** Focus a pan to see the target color, grill marks, internal temperature and sides. Use **Start side** when shown, early enough for the side to finish with the main. Thicker cuts cook more slowly. A medium steak with an 8:00 sear takes about 8:58 at +12% thickness.

**Use the timer if it helps.** A working Premium or Iconic range or griddle includes one. Otherwise an owner or manager on shift can [buy one in the supply closet](artwork/review/career-timer-supply.png) for $59 from the restaurant, with $1.18 monthly upkeep. Everyone on duty shares [one clock](artwork/review/career-menu-grill-active.png). Hold for a little over two seconds and [drag up or down](artwork/review/career-timer-wind.png) to choose one second to an hour. Release to start. It rings wherever you are on shift. It never sets itself, flips food or protects against burning. The setter, owner or manager can stop it. An active countdown ends with the shift.

**Work several tickets.** Press **F** or **Check Temp** every 10 seconds to read the internal temperature and check whether the food is ready to flip. Flip once when prompted. Each extra flip costs 10% quality. Only steaks with a crosshatch target need a quarter turn. Drag to a green dot or use the arrow keys. Choose **Finish** at the target temperature. [Switch pans](artwork/review/career-pan-focus.png) or use **Step away** to leave other pans cooking. Used pans go to dish. Hold the right mouse button to scour burnt food.

A $25 onion steak duo commits $20 in supplies. Serve it on time, average at least 70 and avoid a single missed step to earn its sale when the party leaves. Two successful plates add $10 after supplies. One lost sale on a double leaves a $15 loss. The [balance guide](docs/design/SERVICE_RECOVERY.md) separates research, tuning choices and test cases.

- **Guest.** Spend your own money on [the actual menu](artwork/review/career-dining-menu.png). The food, drinks and modifications change what the crew has to do. Every visit gets a performance-based review. The challenge panel remains available only to legacy simulations.
- **Crew.** Watch for demanding customers and expensive requests. Each full second overdue on a table costs two points before skill assistance. The house rating moves three times as far toward an equally distant lower review as it does toward a higher one.
- **Manager.** Use [Guest care](artwork/review/career-recovery.png) before the party leaves. Compare an apology, a $12 house credit or a $30 partial comp. Preview the effect before confirming. One recovery can restore at most half of one outstanding complaint. Wasted supplies stay on the bill.

### Implementation handoff

- [Menu demand](apps/server/src/menu-demand.ts) computes the editor forecast and live affordable meal combinations using the same budget distribution. [Menu tests](tests/menu-demand.test.mjs) check the rating effect, rival fallback, price locks and settlement. The existing [station validator](apps/server/src/visual-tasks.ts) sets the phase count for each recipe. Keep those counts in sync with paid drills, NPCs, handoffs and any new art.

- [Shift loot](apps/server/src/shift-loot.ts) is private to a character. Verify `node --test tests/loot-table.test.mjs tests/shift-loot.test.mjs tests/server-tips.test.mjs tests/world-shop.test.mjs`, then `node tools/three/career.mjs --test --loot --render` for a purchase or add `--pass` to decline. Keep `lootOnly` items out of normal sales, including draft checkout.
- Start with the [realtime contract](docs/ARCHITECTURE.md#realtime-contract). Keep one ordered stream across movement, claims and activity steps. Build the server and run `node --test tests/first-input.test.mjs tests/input-batches.test.mjs tests/burners.test.mjs`. With Godot staged, run `node tools/three/order-fixture.mjs --network --render` to check local play, collision and a lost contest.
- [Character drafts](apps/client-godot/scripts/character_draft.gd) submit one [server checkout](apps/server/src/character-checkout.ts). Use `node --test tests/account-roster.test.mjs tests/starting-car.test.mjs tests/commute-xp.test.mjs`, then `node tools/three/career.mjs --test --roster --accounts` to check three characters on one account.
- For [guest and inspection tuning](docs/CAREER.md#friends-and-food-critics), change `EXTRAORDINARY` in `apps/server/src/guest-standards.ts`. Keep the roll and private seat data on the server. Send `specialGuest: "regular"` for active critics, including on reconnect. Only a published review in `specialReviews` can identify their table. After `npm run build:server`, run `node --test tests/guest-standards.test.mjs tests/special-visits.test.mjs tests/inspection-appeal.test.mjs tests/sanitation.test.mjs tests/server-tips.test.mjs`. With GODOT set to the console executable, `node tools/three/sanitation-fixture.mjs --render` checks critic anonymity, the review reveal, the roaming inspector and interactive cleaning with a disposable account.
- [Replay the shared shifts](docs/playtests/CREW.md) after building the server. Run `node tools/playtest/crew.mjs --full --rush --adaptive` for an owner who adjusts to the stock forecast. Compare with `--paced` or omit both flags. Add `--two-servers --cover --visit` to test a second Server, owner cover and a fixed inspection. Add `--neglect` to skip surface wipes. Only this test process advances a virtual clock. [Server and Host](docs/playtests/SERVICE.md) · [Cook](docs/playtests/KITCHEN.md) · [Dishwasher](docs/playtests/DISH.md).
- Check `tests/seating.test.mjs`, `tests/social.test.mjs` and `tests/closet.test.mjs` for authority, private state and ownership. With GODOT set to the console executable, run `node tools/three/social-fixture.mjs --render` for two-player inspection, loans and messages, or `node tools/three/stock-fixture.mjs --render` for the opening basket and seating.
- For changes to prep, gear or clock-in XP, run `node --test tests/whole-cuts.test.mjs tests/duty-xp.test.mjs tests/gear-editions.test.mjs tests/world-shop.test.mjs` after building the server. Use `node tools/three/edition-fixture.mjs --render` for the equipment screens. [Pantry](apps/server/src/pantry.ts) controls yield and waste. [Gear](apps/server/src/gear-stats.ts) maps activity IDs to work tags. [Duty XP](apps/server/src/duty-xp.ts) carries tenths per character across shifts.
- [Kitchen stock](apps/server/src/protein-stock.ts) supplies the [drawer](apps/client-godot/scripts/protein_drawer.gd). Each live start takes one portion in the same transaction as the burner claim. After the opening order, new tables see only mains with uncommitted ready portions. Whole packages count after [portioning](apps/server/src/protein-prep.ts). Before the first purchase the crew can buy to the first tickets. Cooking always requires stock. To check the full handoff, run `node tools/three/portion-fixture.mjs --render`. Run `node --test tests/protein-orders.test.mjs tests/whole-cuts.test.mjs` and `node tools/three/stock-fixture.mjs --render` with and without `--chef`.
- [Cut timing](apps/server/src/portions.ts) combines the requested finish with the cook’s choice of thickness. [Pans](apps/server/src/pans.ts) judge heat against the server clock. Keep the [crew alarm](apps/server/src/egg-timer.ts) independent of every pan. After building, run `node --test tests/cut-doneness.test.mjs tests/egg-timer.test.mjs tests/burners.test.mjs`. With Godot staged, run `node tools/three/pan-fixture.mjs --render` and repeat with `--shared` for two cooks on a full stove.
- [Training](apps/server/src/practice.ts) uses the workplace menu. [Prep](apps/server/src/shift-prep.ts) keeps time and monthly eligibility on the server. Test reservations, [rested XP](apps/server/src/rested-xp.ts), gear loans and step scores with `node --test tests/shift-prep.test.mjs tests/rested-xp.test.mjs tests/practice.test.mjs tests/closet.test.mjs tests/work-assessment.test.mjs`. Run Godot with `--headless --path apps/client-godot --script ../../tools/three/check-diners.gd` for guest arrivals, mid-meal joins, dish-machine wear, reseating checks and exits. Run `node tools/three/menu-fixture.mjs --render`. For the [restaurant studio](artwork/review/career-studio-overview.png), run `node --test tests/studio.test.mjs`.
- The restaurant playlist and car radio draw from 100 tracks across ten genres. The [shift sound guide](tools/audio/SHIFT_SOUND.md) covers mixing, generation and checks. Nearby tables pause between exchanges. The mix quiets while an order is spoken. A local [guest recording](tools/audio/ACTOR_IMPORT.md) in `run/voice/local-guest.bank` is picked up on the next local host launch and stays out of shared builds.
- [Dining room](artwork/review/career-interior-dining.png) and [kitchen](artwork/review/career-interior-kitchen.png) show the first-person view. Match visual changes in `room_interiors.gd` to usable stations and keep the paths clear. The [table service data](apps/server/src/service-pass.ts) tracks which plates belong at the pass and which reached the diners.
- The [full wardrobe](artwork/review/career-tailored-collection.png) includes 16 shirts, eight pairs of pants and six pairs of shoes. Compare [both builds](artwork/review/career-tailored-wardrobe.png). [Denim detail](artwork/review/career-tailored-denim.png) shows the fitted mesh in Godot. Keep the list order in [tailoring.json](packages/game-data/core/tailoring.json) stable since saves use those indices. Append a design, update `tools/three/tailoring.py`, then run `blender --background --factory-startup --python-exit-code 1 --python tools/three/wardrobe.py -- --tailoring-only --icons` and `node tools/three/stage.mjs`. The Blender script also saves `release/RRO-Clothing-Studio.blend`.

- [Repeat orders](apps/server/src/reorders.ts) handle the seated menu and first response. [Perception](apps/server/src/perception.ts) gives each worker a separate view. Preserve the filter on join, subscription, broadcasts and snapshot requests. Run `node --test tests/reorders.test.mjs` after compiling the server. Test a handoff with a trained and an untrained character.
- For the local Windows ZIP, import `apps/client-godot` with Godot 4.4.1 after staging the art. Set `GODOT` to the Windows executable and run `python tools/three/pack-alpha.py` after the server build and PDF export. The packer checks the source and compiled hashes for every texture and font. Extract the result to a new writable folder and launch `Play.cmd` there. Keep saves, editor settings and local credentials out of the archive.

- [Career](docs/CAREER.md) documents the player flow, item ownership and calendar. [Activity directory](docs/ACTIVITIES.md) links the 88 live activity IDs to their 16 challenge types. Follow [visual-tasks.ts](apps/server/src/visual-tasks.ts) for server targets and judgments, [activity_round.gd](apps/client-godot/scripts/activity_round.gd) for station controls and [cleanup.ts](apps/server/src/cleanup.ts) for costs and kitchen pressure.
- For everyday changes, test the affected systems and their handoffs. Reserve the full Career playthrough and character creation checks for releases or changes that touch those flows. For a full release check, run `npm run verify` and `npm run smoke:server`. Stage the runtime with `node tools/three/stage.mjs`, import `apps/client-godot` in Godot 4.4.1, then point `GODOT` at that executable. Use `node tools/three/career.mjs --test` for a disposable full playthrough. Use `node tools/three/closing-fixture.mjs` for a server covering the last dishes. Check that costs still rise with an empty sink until Clock out. Keep automation headless and use existing captures unless a rendered test is requested.
- Build the server before running `python tools/design/book.py` with ReportLab and the Windows fonts. The design book reads the same gear modifiers as live play. Pages 59–69 separate current behavior from the next experiments. For the next pass, carry one pictured order across stations and test simultaneous claims before introducing another mechanic. Run the `order-fixture.mjs`, `recovery-fixture.mjs`, `sense-fixture.mjs` and `guest-fixture.mjs` scripts under `tools/three` with Node and the `--render` switch for isolated end-to-end checks. Add `--walk` to the sense fixture to force a missed cue, then run `node tools/three/pan-fixture.mjs --render` for the three-pan check. Run `node tools/three/pan-fixture.mjs --shared --render` to check a full stove, repairs and multiple appliances. Run `node tools/three/career.mjs --test --render --graphics` to verify the three settings tabs and creator exit. Add `--4k` to check the 4K creator and pointer mapping. From the staged Godot project, run `godot --resolution 1600x900 --script ../../tools/three/check-lighting.gd` to compare the same pose across nine lighting and camera configurations.

## Open and build a restaurant

- Choose a marked listing on your home district map. **Explore properties** compares City, Suburbs and Rural sites. Choose vacant land, a shell or a furnished property. Inspect the obstacles, personal deposit, upkeep, opening treasury and debt before opting in.
- As the owner, press **B** on your lot or open **My restaurant → Build & furnish**. Look around to find the public street and choose your entrance. Use **Floors** to lay separate buildings and patios on the same deed. Draw partitions with **Walls** and click an edge to place a door, window or arch.
- Use **Lot tools** for stairs and parking. Keep both landings clear. Place tables and equipment on any of the four connected levels and leave a path from the public entrance. See [shared construction tools](docs/CITY_PROPERTY.md#shared-construction-tools).
- Review the combined quote, then press **Ctrl+S**. The restaurant pays for the plan when the server accepts it. A rejected plan stays open for corrections. **Discard** asks before dropping changes. See [studio controls and checks](docs/CAREER.md#design-the-restaurant).
- Before the first shift the owner can buy signs, display pieces, fleet vehicles and cleaning equipment instantly in **My restaurant → Opening supplies**. From the first shift on, the clocked-in owner or Manager uses **Computer**. Items arrive in storage after an hour. Select **Set active** to use one. Upkeep starts at purchase. **Kitchen stock** handles ingredients and **Closet** lends job tools.

![Three generated properties in the Suburbs](artwork/review/career-market.png)

[Studio](artwork/review/career-studio-overview.png) · [Extension preview](artwork/review/career-studio-east.png) · [Floor brush](artwork/review/career-studio-floor.png) · [Parking](artwork/review/career-studio-parking.png)

Run `node tools/three/try-restaurant.mjs --test --design --render` after staging and importing Godot. It uses a disposable owner to test parking, wall expansion from two camera angles, blocked land, door connections, flooring, partitions, search and drag placement. Run `node --test tests/studio.test.mjs` after building the server to check charges and rollback.

### Compare designs

**[Browse the illustrated supply book](artwork/supplies.html)** from the extracted source. The book covers **264 families, 19 departments and 1,584 models**. Filter by personal cars, all vehicles, parking fittings, tabletop fittings, outdoor furniture or staff animation. **Active in game** includes 59 families. The remaining 205 are art previews with proposed effects. Use [the opening list](planning/OPENING_LIST.md) with [the earlier furniture and equipment directory](artwork/directory.html).

![Vesper designs, prices and ratings in the garage](artwork/review/garage.png)

Restaurant equipment uses **Form** and **Function** on a 0–10 scale. Fleet Function determines delivery eligibility and travel time. A van with Function 7 can take a wedding order. The restaurant receives the full quote. Personal cars in **Personal garage** give first-hour XP. Monthly **Upkeep** is prorated for every owned item, including stored spares.

- [Open the 3D garage](artwork/3d/Personal%20garage.cmd) or [open all suppliers](artwork/3d/Restaurant%20supply.cmd). Select a price and **Inspect selection**. Drag to orbit. Try O004 for vans, O144 for a candle, O177 for sponges, O184 for string mops, O190 for upright vacuums or O257 for the track car. Offline viewing never spends game funds.
- Inspect [cars](artwork/3d/Inspect%20garage%20in%20Blender.cmd) or [supplies](artwork/3d/Inspect%20suppliers%20in%20Blender.cmd) in Blender. Hover over the viewport. **Ctrl Shift F** finds a family. **Page Up** and **Page Down** change collections. The editable sources are [RRO-Garage.blend](artwork/source/RRO-Garage.blend) and [RRO-Operations.blend](artwork/source/RRO-Operations.blend). Save manual edits separately before regenerating.
- **Coding handoff** — Start with [data, save contracts and checks](docs/OPERATIONS.md#data-and-save-contracts). Follow [the gameplay checklist](docs/OPERATIONS.md#next-playable-work) for the next real order, interactions and packaging. Keep the three comparison fields visible. Give each class its own effect in the simulation.

## Character creator

Career opens [Build](artwork/review/career-creator.png) after **Play** for a fresh profile. The model can [salute](artwork/review/career-salute.png), wave, nod, turn or stand tall. [Face choices](artwork/review/career-faces.png) use the player's current look. Drag to turn. Choose colors with a swatch or the disk and brightness bar. [Review](artwork/review/career-review.png) lets you revisit any choice. After choosing your skills and commute, use **Shop & equipment** to update your kit.

The game uses [creator.gd](apps/client-godot/scripts/creator.gd), [static previews](apps/client-godot/scripts/creator_tile.gd) and [wardrobe.gd](artwork/3d/wardrobe.gd). Edit the source in `artwork/3d`, then run `node tools/three/stage.mjs` to refresh the client copy. Run `node tools/three/career.mjs --test --render` after import to exercise selection, locks, undo, color cancellation, review and save.

### Standalone fitting studio

**[Open the Fine contour character creator on Windows](artwork/3d/Create%20character.cmd)** from a local checkout, or run `godot --path artwork/3d res://fitting.tscn` with Godot 4.4.1. [Edit the shared rig in Blender](artwork/source/RRO-Fine-Contour.blend). This art review tool shares the in-game rig and has additional comparison controls.

![Full character and portrait in the Fine contour creator](artwork/review/creator.png)

1. Choose **Faces** to compare faces 01 through 20, then choose a build, one of 14 skin tones and optional facial hair. **Hair** displays 24 options. Set the two hair colors independently of the uniform. Head size stays at 150%.
2. **Clothes** changes shirts, aprons, trousers, shoes, accessories and outfit colors. The standalone studio has separate local practice funds and one saved appearance. Career purchases use the account’s shared wallet. Character creation charges your draft only when you confirm checkout.
3. Inspect **Both sides** and **Torso**. Pause **Walk** near the widest stride and switch aprons. Try **Reach** from the side, then **Game angle** beside F048. Drag to orbit, scroll to zoom, right-drag vertically to pan, Q or E to turn and Space for the turntable.
4. The [118 parts](artwork/3d/wardrobe/index.json) share one skeleton per character. Follow [the wardrobe handoff](docs/MODEL_HANDOFF.md#fine-contour-wardrobe) for the UV paint, garment boundaries, verification and next client steps.

[Walk cycle with and without a tray](artwork/review/walk.mp4) · [All faces](artwork/review/faces.png) · [Hair](artwork/review/hairstyles.png) · [Profile](artwork/review/profile-detail.png) · [Two hair colors](artwork/review/hair-color.png) · [Shop](artwork/review/career-item.png) · [Mop grip](artwork/review/mopping.png)

### Editable Blender sources

The [seven Blender projects](artwork/source) preserve the rebuilt model library, Fine contour rig and clothes, style studies, operations catalog, personal garage, land obstacles and [Earth model](artwork/source/RRO-Atlas.blend). The [source audit](tools/three/check-sources.py) opens each with auto-execution disabled and checks its dependencies. Procedural runtime poses and exports need the companion scripts. Keep manual edits in a separate file before rebuilding from recipes.

The [atlas handoff](docs/OPERATIONS.md#world-atlas) covers the Godot mesh, the [Natural Earth](https://www.naturalearthdata.com/) data, click targets and the Blender scene. The playable map appears in career onboarding and **World**. **Find work** opens the [home district](artwork/review/career-district-jobs.png).

### Compare furniture and test interactions

**[Open the Blender library](artwork/source/RRO-Model-Library.blend)** or **[launch the 3D model studio on Windows](artwork/3d/Play%20Model%20Studio.cmd)** from a local checkout. The studio uses Godot 4.4.1. You can also open [project.godot](artwork/3d/project.godot) and press F5. The [coding handoff](docs/MODEL_HANDOFF.md) covers the scene, tools, seating, equipment, tests and remaining multiplayer work.

![Paired furniture designs at a common scale](artwork/review/compare-tiers.png)

In **Blender**, press Space in scene 01 to see a guest bend, sit, move the chair and stand. Switch to scene 02 and press Home to see the library. In **Godot**, try F066 for a single chair, F003 for a booth and F215 for a desk. Click Replay, drag to orbit or press Q and E to inspect the four sides. Select I019 and change the uniform to see equipment follow the body.

Select **Compare tiers** or press C outside the search box. Compare A and B at one scale, show the original and event pieces with **Show all**, and try **Blind test** to judge visual progression before revealing prices. Left and right change families, Q and E rotate the group, B cycles the blind test and Escape returns. The [61 groups](artwork/3d/families.json) include 30 furniture families with six collections apiece.

Choose **Kitchen actions**, **Tongs** or a model under **Work stations**. Press A to cycle the selected station's actions. Try F133 for prep, plating and garnish, F027 for a pancake flip, F034 for washing, F024 for the till and F005 for the bell.

The [model catalog](artwork/3d/models/catalog.json) has **607 GLBs** covering 377 directory entries, 229 alternate furniture designs and one station prop, T001. The 377 entries include 229 furniture definitions, 47 construction pieces, 45 inventory items, 36 props and 20 rigged staff. The 40 activity and skill symbols and ten original 2D graphics stay in the image set. The creator has its own index.

### Prices, effects and 2D references

**[Browse the item directory](artwork/directory.html)** in a local checkout or extracted branch. Search by name, ID, role, stat, utility or activity. Select an item for artwork, prices, placement and effects. Try **F057** for both furniture designs, **I019** to equip a server, or **B010** for the proposed effects of kitchen rubber. Save favorites in your browser and compare up to three entries side by side.

The directory has 397 catalog entries across furniture, inventory, construction and props. It also includes 20 staff and outfit combinations and 10 original graphics. Shared items appear once. F and I numbers match the production list. B, P, C and V numbers are directory references only. Use the underlying IDs in game code.

**[Open the offline art preview](artwork/index.html)** from a full local checkout or an extracted source ZIP. On GitHub, download the branch ZIP first. Keep the folder structure intact. No server or account is required.

- **Crew** lets you swap equipment across seven roles, change staff, uniforms and colors, and inspect the result from the front or four isometric directions.
- **Room** compares six furniture collections in the same 10 × 8 layout. Try Essential on concrete, then Precision on patterned cement. Switch just the finish to see a second design at the same price. The room subtotal excludes walls.
- **Furniture** lets you search all 229 IDs, rotate the model, swap its design and view the current overhead image. **Construction** compares floors, openings and utilities. **Props** shows service, map and progression art.

![Isometric dining room in the offline art preview](artwork/review/dining-room.png)

[Compare price tiers](artwork/review/tiers.png) · [Dining and service](artwork/review/dining.png) · [Kitchen](artwork/review/kitchen.png) · [Utility and storage](artwork/review/utility.png)

[Wardrobe preview](artwork/review/wardrobe.png) · [Full production list](planning/SPRITE_LIST.md) · [Object and UI inventory](docs/ART_INVENTORY.md) · [Sprite specification](docs/SPRITE_SPEC.md) · [Detailed engineering plan](docs/IMPLEMENTATION_PLAN.md)

### What is delivered

This branch contains **3,668 validated game PNGs**. The count excludes reference materials, screenshots and the ten existing SVGs. The [August recovery audit](docs/PRODUCTION_AUDIT_AND_ROADMAP.md) describes the historical starting point. This pass keeps its 20 furniture sprites and supplies new work for the missing entries.

| Art set | PNGs | Coverage and manifest |
|---|---:|---|
| 229 overhead pieces and 45 inventory icons | 274 | [Client manifest](planning/sprite-manifest.json). Imported and resolved in Godot 4.4.1 with no fallback for known items. |
| 229 furniture IDs × two designs × four directions | 1,832 | [Isometric manifest](planning/isometric-manifest.json). Distinct rendered views and ground anchors. |
| 12 floors, 6 wall materials × 5 opening types × 4 directions, 5 utilities × 4 directions | 152 | [Construction manifest](planning/construction-manifest.json). Fixed 128 × 64 diamond grid. |
| 4 people × 5 uniforms × 6 palettes × 5 views | 600 | [Character manifest](planning/character-manifest.json). Standing bodies for the loadout and restaurant. |
| 31 equippable items | 734 | 3,100 person, uniform, item and view combinations. Shared images cover 2,616 visible combinations. The body fully hides the other 484. All 620 front combinations are visible. Each of the 14 consumables has an icon and a separate GLB. |
| Food, service, map, tasks and skills | 76 | [Prop manifest](planning/prop-manifest.json). The original set maps 12 symbols to 89 activity IDs and 28 badges to 196 passive skills. See the [88 live activities](docs/ACTIVITIES.md) for current duties. |

The overhead and inventory PNGs live in `apps/client-godot/assets/`. The isometric PNGs in `artwork/` remain useful for comparisons and thumbnails. Use the GLBs for the new restaurant view and the rigged wardrobe preview. Neither review tool connects to player accounts or saves.

## Coding agent handoff

Work from `develop` for active development. Promote changes to `test` for integration and validation, then to `master` for production. Temporary feature branches merge into `develop`. **Start with the [playtest status](docs/POLISH.md), [systems review](docs/design/SYSTEMS_REVIEW.md) and [Career handoff](docs/CAREER.md).** Check [the 3D handoff](docs/MODEL_HANDOFF.md) for visual contracts. It supersedes the earlier instructions for building the room from PNGs. Check [the implementation plan](docs/IMPLEMENTATION_PLAN.md) and [next-steps.json](planning/next-steps.json) for historical recovery IDs. Read the [operations handoff](docs/OPERATIONS.md) for the server contract, build order, technical limits and next playable features. The current character meshes can be replaced. Preserve the authored paint, colors, item IDs, measurements and worker contact tests.

1. **Reproduce the baseline.** Use Node 24+ and Godot 4.4.1. Run the following from the repository root. Use the absolute path of `tools/check-sprite-bindings.gd` if your launcher changes directories.

   ```sh
   npm ci
   npm run verify
   godot --headless --path artwork/3d --script res://validate.gd
   godot --headless --path artwork/3d --script res://validate_fit.gd
   godot --headless --path apps/client-godot --import
   godot --headless --path apps/client-godot --script ../../tools/check-sprite-bindings.gd
   godot --headless --path apps/client-godot --quit-after 10
   node tools/three/live-fixture.mjs
   godot --headless --path apps/client-godot --script ../../tools/three/check-live.gd
   godot --headless --path apps/client-godot --script ../../tools/three/check-supplier.gd
   node tools/three/owner-fixture.mjs
   node tools/three/career.mjs --test
   node tools/three/try-restaurant.mjs --test --market
   blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/three/check-sources.py
   ```

   For current suite results see the [release report](docs/design/PLAYTEST-DEC20.md). The art checks cover 229 furniture textures, 45 equipment icons, 916 overhead grid hit tests, 1,632 3D projection samples, 576 wardrobe swaps and 420 face and hair pairings. Run the [Blender intersection test](docs/MODEL_HANDOFF.md#checking-the-fit) for geometry changes. Investigate a failed digest before regenerating any manifest.

2. **RRO-501/502 · Import and projection.** Run `npm run stage:models` after catalog changes. The normal build already does this. Join a shift. Check the sign, reserved bays and snap points before and after dispatch. Try Q, E, middle-drag, scroll and Home. Verify the packaged resources on a machine without the checkout. Extend [iso_room.gd](apps/client-godot/scripts/iso_room.gd) for placement, ray picking and construction previews. Keep studio files outside the game.
3. **Test a room.** Start with F001, F065, F137, F229 and a door. Check the same placement in both designs through four turns, including corners and occlusion. Respect the server's 0.5 m cell and collision rules. Save a visual variant independently of the definition ID with the original design as the default for old layouts. Both designs must use the same prices and stats. Add thumbnails to `builder_palette.gd`.
4. **Test a person.** Start with [wardrobe.gd](artwork/3d/wardrobe.gd) and [appearance.gd](artwork/3d/appearance.gd). Use `outfit`, `equip`, `style` and `pose` in that order. Store ids and color choices. Keep the head, hair, clothes and accessories swappable. Retarget seating and station motions to the creator's proportions. The creator and restaurant floor use the active role gear. Extend the same preview to the separate role inventory panel. Try a tray and pad together, swap shoes, sit, change roles and relog. Verify appearance, claims and departures on a second client.
5. **Sign off visually.** Inspect 458 designs from four sides. Check seams, wall cutaways, chair clearance, feet, condition tints and wearable alignment. Test a crowded table and bench with an occupied aisle. Repeat resource tests in a real exported Windows client without loose files. Attach the revision, test logs, screenshots and export hash. Record missing proof in the handoff.
6. **Then advance the simulation.** Follow the [two-player and service milestones](docs/IMPLEMENTATION_PLAN.md#3-make-a-two-player-shift-reliable). The [shift tradeoffs](docs/SHIFT_TRADEOFFS.md) include numeric material, maintenance, equipment and staffing choices with worked tests. [Proposed tuning](planning/shift-tradeoffs.json) is disabled. Keep it outside active packs until the server tracks actual exposure and balance tests pass.

For example, a twelve-cell prep strip costs $144 in concrete and $432 in kitchen rubber. The proposal gives the same cook 54.29 or 37.44 fatigue points after an hour standing. Rubber slows traffic. An owner can also keep the concrete and pay for break coverage. The [design notes](docs/SHIFT_TRADEOFFS.md#decisions-worth-testing) detail those assumptions and other choices.

### Maintain the artwork

Run `node tools/three/supply-book.mjs` to produce `release/RRO-Supply-Book.html` with every new family embedded. The [operations guide](docs/OPERATIONS.md) covers regenerating the meshes and contact sheets.

Run `node tools/art/directory.mjs` after refreshing the gallery data. The local directory uses all 3,668 original PNGs and 10 SVGs. To make a self-contained copy, install the art tools with `npm ci --prefix tools/art`, then run `node tools/art/directory.mjs --pack`. Share `release/RRO-Item-Directory.html` on its own. It embeds compressed WebP previews up to 300 pixels on the longest side. Use the source artwork for production.

`npm run validate:art` checks paths, IDs, dimensions, pixel coverage, anchors, hashes, equipment visibility, prop mappings, balance fixtures and gallery data. `npm run generate:art` only rebuilds the [overhead status queue](planning/art-production.json). The [prompt record](planning/art-prompts.json) lists the built-in generation sheets and row-major assignments, including replacements for the value and iconic tiers.

The offline [model and render tools](tools/art/) have a separate dependency lock. Only install them to revise the source art. Run `npm ci --prefix tools/art`, then use `node tools/art/bake.mjs` for furniture, `node tools/art/construction.mjs` for the building set or `node tools/art/characters.mjs` for staff. Review new and superseded files by ID, including content-addressed gear overlays. Refresh the checklist with `node tools/art/plan.mjs` and offline index with `node tools/art/gallery.mjs`. Run verification again before publishing. The production PNGs, manifests and source models must travel together in the source archive.

The server, Windows controls, content packs, comprehensive design document and focused roadmap are part of Alpha 2 (0.2). A tagged native release still requires a real Godot Windows export.

## What is implemented

| Area | December 20 playtest |
|---|---|
| World | 3D globe, 13 real street maps, weekly listings, 650 addresses, 130 initial NPC restaurants, local dinner rush and distance-based competition |
| Persistence | New V1 SQLite schema; accounts, sessions, characters, attributes, role progress, personal inventory/loadouts/audits, restaurants, layouts, live shifts, tasks, incidents, reviews, and ledgers |
| Multiplayer | Authenticated WebSocket snapshots/commands, shared live shifts, shared dining by invitation, passenger requests, home keys, phone contacts and photos, NPC vacancy coverage, duty handoff, recorded command IDs |
| Roles | Seven duties, seated training and 694 single-purchase skills, including 12 active abilities with extra uses. |
| Work | 88 live activities across 16 challenge types, recipe-specific steps, elective cover and role assistance |
| Consequences | Late pressure, partial failure, spills, sanitation loss/recovery, party patience/satisfaction, evidence-based reviews, wages and XP |
| Guest competition | Five paid requests with three intensity budgets, real input deadlines, automatic scoring, limited recovery and personal defense payouts |
| Building | Generated plots, funded clearing, an editable shell bounded by the parcel, connected additions, object placement, floor painting, room tags, snapped walls/doors/arches, drag/move, four-way art rotation, collision, resale, wear and repair |
| Furniture economy | 253 loaded definitions, including the original 229 sprite references. Prices, upkeep, repair cost, comfort, appearance, cleanability, reliability, wear and breakage affect service. |
| Role inventory | 85 loaded equipment definitions. Personal items, shared restaurant supplies, sets and limited editions have different ownership and effect rules. |
| Art | All 229 overhead furniture PNGs and 45 icons bound in the native client. See the source sets and gallery above for isometric work. |
| Extensibility | Versioned packs, stable IDs, content hash, role inheritance hooks, seasonal events/modifiers, generated typed server content |
| Operations | Hidden Windows server start, health polling, graceful tokenized stop, exact-PID fallback, separate server/client/source artifacts |
| Verification | [Windows and Ubuntu CI](https://github.com/Maergoth/rro/actions/runs/50592022371), [Windows package checks](https://github.com/Maergoth/rro/actions/runs/50592022433) and [local test results](docs/design/PLAYTEST-DEC20.md) |

## Runtime architecture

```mermaid
flowchart TB
    C["Godot desktop client"] -->|"Bearer HTTP"| S["TypeScript authority :8788"]
    C -->|"Authenticated WebSocket"| S
    S --> D["SQLite V1 world"]
    S --> P["Versioned content packs"]
```

The client sends intent: movement vectors, task claims, phase choices, layout mutations, and guest requests. The server owns time, collision, task state, outcome scores, money, progression, parties, NPC coverage, incidents, reviews, and persistence.

There is no browser gameplay runtime, compatibility facade, V0 database migration, or client-submitted final score in the V1 release line.

## Player installation on Windows

For local play, use Play.cmd above. The following instructions apply to dedicated servers and separately exported clients.

For shareable Windows playtests, [download the native client and server apps from the newest release](https://github.com/Maergoth/rro/releases). Players use `RRO-Client.exe`, choose an installation folder and select Install & play. The application and startup code update automatically. The server operator opens `RRO-Server.exe` for the control panel, which starts the world automatically and provides Start, Stop, a cancellable 30–600 second Restart countdown, server-wide announcements, a visual Performance tab, live logs, connected players, searchable offline accounts, money and skill-point grants, return-home commands, kicks, permanent bans with reasons, and unbans. In Players & accounts, select a player and choose an action below the list, or right-click or double-click the player for the same actions. The window fits smaller and scaled laptop screens. Kicks revoke all current account sessions; bans survive world restarts. Notepad pages are private character data saved to the world database on closing the pad. Older local notes are imported on the first successful save. Administration requires the local server control token. Both original `.cmd` launchers remain available for compatibility; they run the server in a console window without the control panel. Each launcher checks published GitHub releases whenever opened, updates its own startup code from `RRO-Launcher.ps1`, and automatically selects the newest release containing both `RRO-Client-Windows.zip` and `RRO-Server-Windows.zip`. Prereleases are eligible. Startup code, client launcher updates and packages are checked against GitHub's SHA-256 digests. Cached startup code and the embedded fallback are available offline. The world database and configuration remain in the server's `world` directory under `%LOCALAPPDATA%\RushRevenue\Server`.

Game, content and build-tool pushes to `master` automatically run the **Publish Windows playtest** GitHub Actions workflow. It builds the server, imports both Godot client runtimes headlessly, smoke-tests the extracted archives, then publishes both ZIPs and the startup script together in a new prerelease. Existing self-updating launchers discover each completed pair and the newest startup code without requiring replacement. The workflow can also be dispatched manually from `master`. For a local package, build the server, stage and import the standard and NVIDIA Godot resources, restore the verified NVIDIA runtime, and run `python tools/three/share-windows.py <new-tag>`. The ZIP and startup script names must stay the same across releases.

### Public world connection

The public client checks `config/public-world.json` on GitHub every time it starts. `https://eqlwiki.com/rro-world.json` is an optional fallback if GitHub is unavailable. Players open the client and sign in or create their own R&R account. No IP address, VPN setup, or access code is needed by players. The server launcher installs Tailscale if absent, opens the initial sign-in and Funnel approval pages when necessary, and retries authorization in the same session. Subsequent launches reconnect Tailscale if stopped and enable the persistent HTTPS Funnel automatically. It prints the stable HTTPS address and listens on loopback in public mode. If the address needs registration, the launcher copies it to the clipboard and saves it to `world/public-address.txt`. Use Stop or Restart in the server app, or close the app to save and stop the world. In the legacy console, press Ctrl+X for graceful shutdown or close the window. Ctrl+C can be used for copying. The endpoint can move to a cloud host later without changing player launchers. For a larger audience, benchmark the tunnel's bandwidth and investigate a dedicated relay or host.

Before publishing the address, run `node tools/three/set-public-world.mjs https://your-public-hostname` from a machine outside the host's local network (or through the public DNS route). This verifies both `/health` and the secure WebSocket upgrade, then writes `config/public-world.json`. Commit that file to `master` to activate the address for every player. Optionally copy the same JSON to `rro-world.json` in the existing wiki's document root using cPanel File Manager or Terminal. The wiki does not carry login, game, or WebSocket traffic, and no DNS changes are needed. Keep both copies in sync if using both. A null URL explicitly marks the public world as unavailable. The `--local` argument on either launcher is reserved for local testing and skips public discovery or Funnel entirely. The launcher keeps the original server configuration and database intact. The Funnel remains registered between restarts, while stopping the game server stops the world.

### Persistent local server

These instructions and the **Native client** section apply to the separate versioned export kits. The Windows playtest uses the two self-updating apps above.

1. Extract `RRO-Standalone-Server-<version>-windows-x64.zip` to a normal writable folder.
2. Double-click **RRO Server Control.hta**.
3. Select **Start server**. The pinned runtime starts hidden; no command prompt remains open.
4. Use **Stop gracefully** before moving, replacing, or deleting the server folder.

World data lives in `data\rro-v1.sqlite`. Back up the whole `data` folder only while the server is stopped. The controller first uses the loopback-only graceful shutdown API; an exact-PID kill is only a fallback when that API is unreachable.

### Native client

1. Extract `RRO-Game-Client-<version>-windows-x64.zip` separately.
2. Keep the local server running.
3. Double-click **Rush and Revenue Launcher.hta**, then select **Play**.
4. Create an account or log in on the native client screen; it connects to `http://127.0.0.1:8788`.

If an archive is named `RRO-Godot-Client-Source-…`, it is intentionally a developer source package, not a disguised executable. Export it with Godot 4.4.1+ or download a tagged CI release containing the real game-client ZIP.

## Controls

| Context | Input |
|---|---|
| On foot | **WASD** to walk, mouse to look, **E** or click to interact. Aim at a nearby person, sign or object to see the action. |
| Phone and help | **P** or **Esc** during ordinary play. **Utilities → Support** opens help. **Esc** backs out of the current panel first. |
| Travel | **E** to board or get out safely. **M** opens the road map. In cars with navigation, select a destination and press **F** for Auto. Steer or brake to take over. |
| On shift | **Tab** for shift controls, **C** for character, **I** for inventory, **N** for private notes. Follow the station prompt while handling an item. |
| Clock out | Face the host stand and hold **F**. |
| Dining | **M** for the menu, **R** to call your server, **F** to stand or return to your seat. |
| Building | **B** on a property you can edit. Drag to paint, Shift-click to fill an enclosed room, **Ctrl+Z** to undo and **Ctrl+S** to save. |

See [the first-session guide](docs/GAME_README.md#first-session-path) for the route from character creation to your first shift.

## Developer quick start

Requirements:

- Node.js 24 or newer;
- npm;
- Godot 4.4.1 or newer for running/exporting the client;
- Windows export templates for a Windows game build.

```bash
npm ci
npm run verify
npm run dev:server
```

Open `apps/client-godot/project.godot` in Godot and run the main scene. The client defaults to `http://127.0.0.1:8788`.

Command-line startup is a developer workflow, not the player distribution. The standalone Windows server ZIP uses the control application; the exported game ZIP uses the native launcher.

Useful commands:

| Command | Purpose |
|---|---|
| `npm run generate:data` | Rebuild the source catalogs, including 99 activity rows, 11 of which describe historical Owner work. The playable registry has 88. |
| `npm run generate:art` | Rebuild the 229-furniture/45-item artwork queue with stable output paths, prompt briefs and live coverage status |
| `npm run generate:backlog` | Rebuild the feature and test lists from `planning/alpha-backlog.json` |
| `node tools/generate-alpha-backlog.mjs --check` | Verify that both generated lists match the source records |
| `npm run check:alpha` | Also require all records to be verified and all playtest boxes in `docs/POLISH.md` checked |
| `npm run validate:data` | Assert content references, timing, rotation, and exact 20% world seeding |
| `npm run validate:godot` | Parse/type-analyze every GDScript; enforce modular assets, core sprites, honest art coverage, and no baked backgrounds |
| `npm run typecheck` | Strict-check the TypeScript server |
| `npm test` | Build and run integration tests |
| `npm run verify` | Run every release gate available without a Godot runtime |
| `npm run smoke:server` | Start a temporary V1 world, verify health, request graceful shutdown, and prove marker cleanup |
| `npm run release` | Verify and emit separate server, source, planning, and native/source-client artifacts |

`npm run release` pins and verifies a Windows Node 24.14.0 runtime for the standalone server. It only emits `RRO-Game-Client-…` when `apps/client-godot/build/windows/Rush & Revenue Online.exe` is a real export. Otherwise it emits a clearly labeled client-source archive.

## Repository map

```text
apps/
  client-godot/       Native game client, modular SVG/PNG assets, export preset
  server/             Strict TypeScript API, simulation, persistence, realtime
artwork/              Isometric sprites, character layers, props and offline preview
packages/game-data/   Core and seasonal versioned content packs
config/               V1 server configuration
launchers/windows-v1/ Hidden start/stop, server controller, client launcher
tests/                 Content, builder, live-service, HTTP/WebSocket tests
tools/                 Data, backlog, validation, and release generators
planning/              Alpha 2 acceptance records and deterministic art queue
docs/                  GDD, architecture, runbooks, gates, roadmap, backlog
legacy/                Audit-only V0 recovery; excluded from every V1 artifact
```

Nothing under `legacy/` is imported, built, tested, packaged, or supported by V1. It exists only as an internal audit record in this workspace and is excluded from the GitHub source archive generated by the release tool.

## Adding content without hard-coding

Content begins at `packages/game-data/manifest.json`. Enabled packs can contribute furniture and seasonal events today. The role resolver also supports parent-role inheritance so subclass packs can add permissions, tags, attribute weights, skills, and activity ownership without editing a role switch.

For a new furniture pack:

1. create a pack directory and `pack.json`;
2. add `furniture.json` with stable IDs, footprints, price/upkeep/repair, tradeoff stats, role effects, asset IDs, utilities, and tags;
3. add the pack to the manifest;
4. run `npm run validate:data && npm test`.

For a subclass, define a role with `kind: "subclass"` and `parentRoleId`; contribute its skill/activity data through the same compiler path. Persistent records use stable content IDs, not array positions.

## Release truth and roadmap

- [Current checklist and exceptions](docs/POLISH.md#december-20-status)
- [December 20 playtest evidence](docs/design/PLAYTEST-DEC20.md)
- [Comprehensive game design document](docs/GAME_DESIGN_DOCUMENT.md)
- [V1 release gate](docs/V1_RELEASE_GATE.md)
- [Alpha 2 roadmap](docs/ALPHA_ROADMAP.md)
- [What players can do](docs/ALPHA_FEATURES.md)
- [Acceptance checks](docs/ALPHA_BACKLOG.md)
- [Original proposals and cuts](docs/design/ALPHA-SCOPE-REVIEW.md)
- [Machine-readable backlog](planning/alpha-backlog.json)
- [Furniture and role-item art queue](planning/art-production.json)
- [Architecture](docs/ARCHITECTURE.md)
- [Server operations](docs/SERVER_README.md)
- [Native client guide](docs/GAME_README.md)
- [Content packs](docs/CONTENT_PACKS.md)

The V1 gate separates “implemented in source,” “automatically verified,” “requires native runtime verification,” and “requires a staffed production organization.” That boundary is deliberate: a playable vertical slice can be built here; an AAA MMO also requires sustained art, design, security, platform, QA, moderation, SRE, support, and live-content teams.
