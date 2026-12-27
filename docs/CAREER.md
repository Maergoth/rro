# Career implementation and test guide

On `develop`, follow the [first shift and pay guide](ALPHA_CAREER.md) for training, stat effects and what each job can earn starting from zero. The [dinner checks](ALPHA_DINING.md) cover reconnecting during service and paying with other guests at the table. The [floor guide](ALPHA_FLOOR.md) explains how to resume a course order and who earns the tip when a coworker greets your table.

Career is the shared world. Restaurants compete for local guests and run separate live shifts. Staffing depends on the venue. The 256-seat flagship has 29 employee slots. A shift admits up to two human diners. They can book separate tables or sit together and each order and pay for their own seat. See [room capacity](performance/ROOM-CAPACITY.md). All players in a group must connect to the same server.

Use [the regional campaign](design/CAMPAIGN.md) to trace how a station task changes the next contested arrival. [Restaurant flow](design/RESTAURANT_FLOW.md) proposes how to connect the roles more closely. A visitor today joins an open restaurant in their region of employment. The travel timer in C04 is a design experiment.

For the December 20 Windows build, see [player setup](GAME_README.md), [playtest results and remaining limits](design/PLAYTEST-DEC20.md) and the [polish checklist](POLISH.md). The steps below use the shared world unless they explicitly mention the local kit.

## Account and save rules

Sign up with a username, email and password. Give your character a name in the creator. An account with no completed characters opens creation. Returning players see [Your characters](../artwork/review/career-characters.png). Switch from home through Settings after leaving any live shift. Each worker keeps their own appearance, equipment, vehicles, XP, job and property. Every worker can spend the account’s full $5,000 starting balance. Creating another worker adds no starting money. Restaurant funds belong to the business.

**Your first character is free.** Creating another worker costs $1,000 from the shared account. **Create & play** saves the name, appearance, starting build and any optional device purchase. Vehicles, housing and other personal shopping have separate confirmations in the world. Canceling a draft, editing a character and restarting a career incur no creation fee.

Name the character on **Review**. Edit the build before confirming. If a name or build fails validation, the draft stays editable. After creation, reconnecting resumes the unfinished step. Display and [sound](../artwork/review/career-sound.png) preferences save separately on the device. F8 mutes only the game.

**Delete a character** from the roster by confirming its name. Keep at least one character on the account. Resolve active visits, shifts, ownership, financing and outstanding wagers first. Deletion preserves shared funds and accrued costs. To restart an existing career instead, see [Start from scratch](#owner-calendar-and-scarce-plots).

### Export your account data

In the character list, select **My data → Choose folder & save**. Selecting the folder confirms the request for your whole signed-in account, regardless of which character is highlighted. Choose a private folder. The JSON contains your email and anyone with file access can read it. Use **Show file in folder** when the download finishes.

The export includes your shared balance, current characters and retained records for retired characters, progress, jobs, property, vehicle contracts, shop purchases, available receipts and moderation history. Moderation history starts at the upgrade and includes bans still active then. Older cleared bans and kicks are unavailable. The game excludes passwords, authentication material, server notes, messages and photos.

You can start one export per minute. Canceling before completion leaves no file. A failed save lets you choose a different folder without requesting your data again. A new request replaces any unfinished download. Each page must use the same login session and the download expires after 15 minutes.

For a [private API client](../apps/server/src/account-export.ts), send an authenticated `POST /v1/account/export` with `{"consent":true}`. In `rro.account.v1`, times ending in `At` use Unix milliseconds and amounts ending in `Cents` use cents. Append each page’s arrays by name under `records`. If the response has a nonempty `cursor`, include it with consent on the next request. Discard the cursor when saving the finished document. See the [HTTP tests](../tests/account-export.test.mjs) and [headless file checks](../tools/three/check-account-export.gd).

## Graphics and display

Open **Options** on the title screen, **Graphics** in the creator or **Settings → Graphics & display** from home. Use the Quality preview arrows to compare the same four first-person views. In the creator the current outfit stays visible. Adjustments apply immediately and persist in `user://display.cfg` independently of the career database.

| Preset | Render scale | MSAA | Lighting | Shadows | Surface detail | Reflections | Characters |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Performance | 75% | Off | Low | Off | Original | Off | Flat |
| Balanced | 100% | 2× | Medium | Low | Fine detail | Off | Soft |
| High (default) | 100% | 4× | High | High | Normal maps | Off | Detailed |
| Ultra | 150% | 4× | Ultra | Ultra | Parallax | Screen Space on both Vulkan builds | Detailed |
| Ultra RT | 150% | 4× | Hardware RT | Ultra | Parallax | Hardware RT | Detailed |

- **Display** controls window mode, resolution, frame limit, FPS counter, VSync and the desktop renderer. Fullscreen and Windowed fullscreen follow the desktop. After changing the renderer, choose **Apply** and then **Restart now** or **Later**. Restarting disconnects you from the shift. Later keeps the current renderer until the next launch. With frame generation enabled, the counter shows the frames the engine renders.
- **Quality** controls the seven settings above. At native rendering, Ultra and Ultra RT render at 150% before downsampling. Each view is capped at 20 megapixels and 8192 pixels per axis. To keep both traced effects at lower cost, set Render scale to 100% or use DLSS Quality under Display.
- **Appearance** controls ink outlines, cel shading and rim light. Perspective outlines fade gradually from 18 to 70 metres. These settings survive every preset. Reset affects only the visible tab. **Done** and Esc close the panel.
- **Controls** lets you rebind 20 movement, interaction and menu shortcuts. Select the current key and press a replacement. You can confirm a swap if another action uses the key, press **Esc** to cancel or choose **Restore defaults**. Changes save on this device. This guide uses the defaults.

**Lighting** follows the restaurant’s local clock and regional weather. Daylight reaches the room through exterior windows and open entrances. It softens under cloud cover and fades at dusk. After dark, look for lit windows across the street. The wall switch dims the restaurant lights independently of the daylight. On Dim, aisles and ceilings darken more than the tables and bar beneath the pendants.

Low keeps window light and soft reflected light. Medium adds individual pools of light beneath pendants, sconces, ceiling panels and range hoods. High and Ultra deepen shading in corners and under furniture. The roof blocks direct sun even with **Shadows** off. Low, High and Ultra set the builder’s sunlight shadow map to 1024, 2048 and 4096 pixels. Ultra and Ultra RT cache soft floor shadows from fixed furniture and dividers across the room as it loads. Up to fourteen nearby spotlights also cast moving shadows on floors, walls and worktops. A bulb shining in every direction takes the place of two spotlights. Shadows fade between nearby lights as you walk. The street also shows soft shadows under nearby lamp posts and in your car’s headlight beams. These shadows work without hardware ray tracing.

Drag the wall dimmer down to darken the space between fixtures. With **Lighting** at Medium or higher, pendants still pick out each table and the host's book. The bar keeps a warm strip of light beneath the counter. A pendant you put over the host stand replaces its automatic light.

Floor finishes mark dining, kitchen, bar, bathroom and outdoor space. Kitchen rubber and quarry tile keep fixtures directly above them at full power as the house dimmer moves. Your eyes adjust gradually as you cross the pass. Protected washrooms keep their bathroom designation.

**Ultra RT** appears with Vulkan ray queries. Lighting adds a bounce of indirect light from the room and its doors. Reflections pick up objects outside the camera view. Both can also be changed independently. Ultra RT uses the same fixture and contact shadows as Ultra. Older hardware shadow selections now use Ultra. Keep Lighting at Medium or above for fixture shadows.

**Reflections** starts at **Off**. On either Vulkan build, **Screen Space** reflects visible objects on brushed steel. **Room Grid** adds off-screen shapes using a simplified software grid. **Hardware RT** traces against room triangles, moving doors and simplified people at the internal render resolution. Nearby visible restroom mirrors use a separate camera to capture the detail of your face and outfit within 3.5 metres. The capture preserves the mirror bank’s proportions at a minimum of 1920 × 1080 and refreshes once per rendered frame. Frame generation adds no extra captures. OpenGL keeps reflections off.

Windows starts with Vulkan + DLSS Quality when the installed engine and GPU support it. Saved display choices take priority. **Upscaling** appears under Display on supported hardware. Vulkan offers AMD FSR 2.2 with adjustable sharpening. The NVIDIA runtime included in the Windows playtest also offers NVIDIA DLSS. Quality renders about two thirds of each dimension, Balanced 58%, Performance half and Ultra Performance one third. Native AA and DLAA keep the full resolution. Each method controls restaurant render scale and antialiasing while enabled. Switch it off to restore the Quality settings. Changing presets leaves Display choices intact.

**Frame generation** on compatible RTX systems requires DLSS or DLAA and Reflex. Choose **DLSS 2×** to insert one frame between rendered frames on the restaurant floor. The FPS counter measures rendered frames. The engine does not expose AMD frame generation. If repeated resets interrupt play, the client suspends frame generation for the session. You can re-enable it to retry. See the [rendered checks](design/PLAYTEST-DEC20.md#graphics-and-launch-checks).

**Characters** controls the appearance of players, staff and diners. Hover over this row to preview an outfit. **Flat** keeps solid colors and painted features. **Soft** blends shadows and gives skin a little warmth. **Detailed** adds skin pigment, hair strands and fabric weave up close. All three stay matte. Existing settings start at the equivalent surface tier and can be adjusted independently.

**Surface detail** changes the finish of furniture, floors and walls. Compare **Original** to **Fine detail** for grain, brushed steel and fabric. **Normal maps** makes those textures respond to light. **Parallax** adds a shallow angle-dependent shift to floors and walls near the camera. Furniture retains normal maps. Geometry, interaction positions and collision stay unchanged. Old presets adopt their matching material setting. Previously customized setups start on Original.

For the art build, `node tools/art/relief.mjs` bakes 12 floor maps and six reusable finish maps with the art dependencies installed. `node tools/three/stage.mjs` copies those maps with the shaders. Run `tools/three/check-relief.gd` in headless Godot to verify live switching. The graphics fixture also supports `-- --preview-only --review` in a disposable profile under `run/` to compare identical lighting and camera positions.

## Play a five-person opening

1. Have everyone launch **RRO-Client.exe** and sign in to the same world. Each participant needs a separate account. New players begin in the creator. Returning players choose a character or start another.
2. **Appearance** previews one category at a time on the live model at 150% head scale. Choose from two builds, 14 skin tones, 20 numbered faces and 24 free hair choices. Scroll through the faces. Hair and casual clothes each have primary and secondary colors. Enter a hex value or use the color wheel. Rotate and zoom the model while the picker is open. Lock fields to preserve them during randomization. Use **Undo** or edit a row in **Review**. Enter the name on Review. **Back to title** lets you discard unfinished changes or keep editing.
3. **Starting role** shows seven jobs, including [Bartender](design/BARTENDER.md). Choose a role and compare three ways to play it. A path suggests two primary stats and one skill with dotted green outlines. You start with five unspent stat points and one unspent skill point. Allocate both budgets before creating the character. See [starting builds](#draft-a-starting-build).
4. Choose **Add phone or tablet** for GPS or skip it to save cash. Confirm **Create & play** to enter Motor Row. Walk to a display, inspect the car and try the controls. Choose **Cash**, **Loan** or the free bike. Board the new ride to [find your first home](#find-and-furnish-a-home). Coordinate with friends when picking your region. Use the paper outside your front door for work and shopping.
5. Meet at a friend’s house. Press **G** to open **Group up**. One player chooses **Start a crew here** or **Open crew to this home**. Other players present choose **Join crew**. The leader can close recruitment. Go outside together. Approach a stopped car and click it to ask for a ride, or travel separately. Each player keeps their wallet, vehicle and equipment.
6. On **World**, choose a region and open **Explore** or **District map**. Select a building to compare its staff and guest draw. The leader can select a listed home address and use **Explore this site** to buy a property. A furnished rural site costs at most $3,194 down. A financed purchase takes 20% rounded up to a cent. Only the owner signs for the balance. Confirm the address, then check opening days. A vacant plot needs a room before service.
7. In **Group up**, review the restaurant and select a duty. The [crew roster](../apps/server/src/crew.ts) depends on the restaurant. A working bar adds a bartender slot at each accessible well. **Ready** holds one seat for ten minutes. A teammate taking a new job this way must live in the restaurant’s region. The owner starts the shift. Each ready friend presses **Clock in**. Completing tasks for the chosen job earns [10% more character XP](#clock-in-bonus). Use the [first five minutes](#prepare-for-service) to [stock the kitchen](#prepare-for-service), equip gear and practice before guests arrive. A missing person never blocks the start. A player may clock out and return on a different free duty. **Change duty** releases a reservation. Leaving a group and quitting a job are separate operations.
8. Try an owner cooking, a Server taking orders, a Host handling arrivals, a Chef plating a course and a Manager managing pressure. The owner uses a regular Cook seat. Borrowing, calendar and property controls stay with the titleholder when anyone changes jobs. The owner can enable NPC cover for vacancies. In a two-seat role with one human, the NPC partner waits 15 seconds before taking an unclaimed task.
9. Walk up to the table or station where you want to work. Aim at it and press **E** or click to choose a job, even if it belongs to another duty. **Esc** backs out. You can switch to another task while [your pan keeps cooking](#cook-several-orders-at-once).

**Local development kit.** Play.cmd uses a private loopback server and local profiles. The published Windows launchers use the configured public world. See [operations](OPERATIONS.md) for separate client and server setup.

## Scout a district

Open **World** from home. Choose a country and region, then **Explore** followed by the region name, or **District map**. Both open the same neighborhood. A green light marks an open restaurant. A teal flag marks a player property. Select the building at the address to inspect it. A home address marked for sale leads to a property quote for a player without a restaurant. Previewing never reserves it.

**Compare two sites.** Drag to pan the 12 × 9 km district. Zoom in and switch from **Streets** to **Traffic**, **Competition** or **Expenses**. Blue marks the low end and red the high end. Look for busy streets where competing restaurants leave room for new customers. Nearby, well-rated restaurants exert more influence. The map assumes all houses are trading. Live service uses the houses open for that wave.

**Listings.** Rank unoccupied addresses with a stable seed for the region and Monday’s date. Offer up to one fifth of total capacity, rounded up. A purchase frees the next candidate to appear. At midnight each Monday in New York, refresh the list. Recheck eligibility at preview and purchase. Keep all existing addresses fixed.

**Read the listing.** A vacant listing shows its asking price and a lot score out of 100 for street appeal, traffic, supplies and expenses. At a restaurant, **Est. buyout** compares the business in dollars. Land, buildings, equipment, furnishings, inventory, guest ratings and recent sales all count. This estimate is for comparison only. **Menu price** estimates one main and a drink before tips.

**Staff** lists jobs. A player house marks the owner alongside their profession and lists active hires. Each NPC house starts with a named Manager, Cook and Server. Its concept and floor area determine additional roles. A human hire replaces a generated employee in the matching role where possible. Quitting restores the original staff when no other hire fills that job. Clocking out or temporarily covering a different duty leaves the public job unchanged. Open **Group up** for reservations and use the shift itself to check live duty coverage.

**Find work** opens your home district directly. **Back** returns to the dashboard. You can accept a new job only in your home region. Select **Choose a job**, pick an open position and accept it. **World** lets you browse every district. Dining as a guest requires a job in the restaurant’s region. Joining a different employer first requires quitting the current one. A worker can **Clock in** at their own workplace. An owner opens **My restaurant**. **Visit as guest** requires a serving venue. Joining a visit and paying for pressure are separate actions. See [the visitor rules](design/SERVICE.md#s11--purchase-a-rival-challenge--career).

## Choose a destination

Once you have a home, your first day starts inside. When you sign back in, the game checks for an active shift or dinner, then your last home, street or driving position. A home you visited needs a permanent key and a free visitor spot to let you back in. If that access is gone, you return to your own home. Parking saves separately from where you last stood. The street outside your windows is the same block you walk onto. Go through the door, approach your parked car or bike and press **E** to board.

With a phone or tablet, **Where to?** opens when you board. Choose work, dining, home or a friend’s place. Your own seating or operations tablet also enables GPS. If you’re parked at home, **Get out at home** leaves you beside your vehicle. Without a device, boarding gives you the controls immediately. You can drive, cycle, shop for homes and apply for jobs.

Looking for work? Pick **Look for job** in **Where to?** for directions, or use **M** to find restaurants on the map. Walk to a restaurant’s front door to see openings and apply. The paper, personal device and home computer also list openings.

Choose a stop to see the travel options. **Manual** lets you steer in first person. **Automatic** drives on the right and parks for you, even when you switch to another application. Close **Where to?** without selecting a stop to drive or cycle freely. At work, choose a role and clock in after you arrive. At your house or a friend’s, you arrive on foot outside. Walk straight through an accessible door or face it and press **E**. The street prepares the nearest accessible ground floor as you approach on foot, or your own as you pull up. A one-time invitation is used only when you enter.

The mouse lets you look around independently while driving or cycling. Use the faint aiming dot or point the cursor at a nearby player’s rear license plate to see their public character ID. Look down to see your hands follow the wheel or handlebars. On a bike, two fingers cover each brake lever and squeeze as you brake. Nearby traffic and pedestrians vary by district and time of day. City streets are busiest around rush hour and quieter overnight. The game simulates street activity only around you.

| Outside | Controls |
| --- | --- |
| Walk or steer | **WASD** and mouse. Hold **Shift** to run, sprint on a bike or drive past 50 mph up to your model’s limit of 63–80 mph. |
| Use the handbrake | Hold **Space** in a manually driven car. Turn at speed and tap the handbrake to slide the rear wheels. Release it to regain grip. You can change this key under **Controls**. |
| Enter a building or board a vehicle | **E** or click while on foot. |
| Step out of a car | Stop clear of the crossing. Click the driver’s door or press **E**, then walk toward the open door. This saves the street position. |
| Park at a restaurant, dealership, pier, clinic or Relay station | Look for a blue **P**. Drive or reverse between the stripes, stop and get out. A red barrier marks a reserved space. The dealership, pier, clinic and Relay lots each add six spaces on a nearby corner. Automatic parking uses a free space or the curb when the lot is full. |
| Find fuel, a charger or snacks | Search for **Relay** in Maps. Get out by the red gas pump or green EV charger. Click the handle and then the round port by the rear wheel. Hold the left mouse button on the handle to fill. Release it to stop and pay. Press **E** to unplug, then click the holder to return the handle. For snacks, press **E** at the shop counter. |
| Visit a clinic | Choose **Clinics** in **Where to?** or search for **doctor** in Maps. Walk through the front entrance and press **E** at reception. |
| Avoid a tow | Park parallel beside the curb, in a marked bay or in your garage. Leaving a car in a travel lane starts a ten-minute countdown that continues while you’re away. After a tow, follow the car marker to a nearby lot or curb. |
| Park at home | Drive into your garage, stop and get out. The car stays there until you pull out or start an automatic drive. Homes without a garage use curb parking. |
| Explore or set a route | **M** opens the district map for everyone. With a phone or tablet, select a stop or right-click to drop a pin. While stopped, **V** reopens **Where to?** You can also press **P** and choose **Maps** on your phone. Only the driver can set the route on a shared ride. |
| Switch between automatic and manual | **F** with a destination selected in a car with a built-in tablet. You can use the phone while the car follows the route. |
| Shop on the street | Select **Shop Homes** in **Where to?** Follow **FOR SALE** signs on vacant lots and listed houses. Step out, face a sign and click or press **E** to review that address and its price. |
| Enter a house | On foot, face an accessible door and press **E**. |
| Use the header | **Tab** releases the cursor for the street controls. At the dealership, **Tab** opens the lot directory. Press **Esc** to resume. |
| Check your character or inventory | On foot, at home, at a restaurant or on shift, use **C** for Character and **I** for Inventory. Choose **Items** for personal and work gear, **Fishing** for tackle or **Catch** for your basket and records. |
| Fish, shop or dig | Equip fishing gear under **Inventory → Fishing** while walking outside. Press **E** by a pier rail, on a riverbank, at Tide & Timber or beside a buried chest. |
| Sit on a public bench | Face either seat from the front and press **E**. Press **E** again or start walking to stand up. |
| Return | **Esc** closes the map or goes back one choice. Closing **Where to?** keeps you seated and preserves an existing route. |

Walk through the front door to step outside. You can also face the door and click or press **F**. From a restaurant, hold **F** facing the entrance in first person to clock out and walk outside. You can also choose **Head outside** on the shift report. Regional drives are local to the destination district. You can see other players on your block and its eight neighbors. Use the street address to meet a friend outside their home. Keys and invitations update your available destinations while you travel.

**Alt+Tab** releases steering and throttle. A manually driven vehicle coasts to a stop and can still hit obstacles or enter water. Stop somewhere safe before switching away. Automatic trips and passenger rides continue, and the traffic, pedestrians and signals on the active street keep moving.

**Driving into water.** A full car length into open water puts the car at maximum damage and returns it to your home. With no home yet, recover it at Motor Row. Shallow approaches and bridge decks do not trigger recovery.

**Fuel and charging.** The meter shows the amount and price while you fill. You can stop early and squeeze again. The pump stops automatically when the car is full or you reach your wallet limit. Gas costs $0.95 per liter. Electricity costs $0.35 per kWh at a station or $0.16 per kWh at home. Park your electric car at your home to charge it from inside. When your car is empty, emergency service supplies 15% for $12. If you have less, it supplies 5% for your remaining cash. On foot, you can request a $7.50 tow from your phone. Your car goes home or to Motor Row if you have no home. Towing leaves its fuel and damage unchanged.

**Station snacks.** Walk into the shop for an oat bar ($1.25, 12 XP), citrus cup ($2.25, 25 XP) or trail mix ($3.50, 40 XP). You can buy one snack for your next shift, even if you ride a bike. Complete your first regular task on that shift to collect the extra personal XP.

**What you can see.** Distant buildings and trees extend the skyline to roughly a kilometer in clear weather. Detailed traffic and people still load near you. Rain and overcast skies reduce visibility. On foot, approach a restaurant and look through the windows to see its current layout. When you join the shift or sit down as a guest, the people and live service appear in that same room. The street stays behind the windows.

**At the front door.** The ground floor of a nearby home you can enter loads as you approach on foot. Walk through to keep the same block, street lighting, traffic and neighboring buildings. The door still checks your access. A closed private home keeps its interior private.

### Fish the district

Select **Tide & Timber** on the map, park and walk to the counter. Buy a Willow creek rod for up to $8. Stronger rods and lines both give you more room to reel before the tension gets too high. Rod upgrades also give you more time to set the hook. Optional bait shifts the catch toward larger species. Buying equips the item. A pack covers ten casts, including casts you abandon.

Walk within one metre of a pier rail at the store, Heron Quay or Lantern Basin, or stand on a bank at the water’s edge. Press **E** and choose **Cast line**. If you can still reach the shop, choose **Fishing** to cast. When the bobber plunges, click or press **Space** once to set the hook.

**Hold to reel** while the fish rests. **Release** when the fish runs and the rod bends. Watch the single tension marker. If it enters the red on the tight side, release. If it enters the red on the slack side, hold to reel. You have 1.25 seconds from the start of either red zone to correct it. The bobber draws closer as you tire the fish. **Esc** reels in and abandons the cast.

The catch card shows the species, size, rarity and sale value. Look under **Catch** for your eight species records and current basket. Sell the basket at the counter to keep the records and collect the money.

Larger fish and harder catches build a separate fishing skill. You see it on level-up. Higher ranks improve timing and the odds of a difficult catch.

Each landed fish has a 1 in 250 chance to reveal a treasure map when you have no active map in the district. Choose **Mark search area on map**. Search both banks around the X for the corner of a wooden chest in the dirt. The map lasts up to 48 hours. Anyone can dig first, including a player who never found the map. The first dig awards up to $1,000 plus tackle or work trinkets. You can wear one trinket at a time. The legendary Crown of Tides, Polaris chronometer and Blue Marlin brooch add 25 to your Charisma, Intellect and Dexterity work ratings respectively.

### At a restaurant as a guest

To share dinner, arrive at the same restaurant before either of you orders. Once seated at a table for two or more, choose **Invite before ordering**. Your friend has a minute to choose **Join table** or **Decline**. Either diner can order when the server asks. Everyone receives their own food and pays their own check. Joining keeps the earlier dining deadline. Reconnecting to an active visit restores your seat and receipt.

Press **Esc** or move the pointer to the top right and click **•••** for **People** and **Leave table**. Press **Esc** again to return to the table. To finish dinner with a check, use **Check** on the paper menu. **M** lowers or raises the menu while it’s available.

### Inside your car

Look at a control until the dot appears and click. Each front door has a silver handle and a window switch. Stop in manual mode to open a door. The instrument panel shows a red door light until both doors latch. You can still step out at a parking space. Close the doors before pulling away or starting an automatic trip.

To ride with a friend, approach their stopped car on foot, face the car and press **E** or click. The driver can accept with **Y** or decline with **N**. One passenger can ride up front. Passengers can open their phone with **P**, view the map with **M**, tune the radio, change the climate and operate their own window. To get out, wait for a stop, click your door handle and walk toward the opening. A stopped driver can end the ride with **N**.

Click the steering wheel hub to sound the horn. Cars with navigation have a map display. In other cars, click the cradle to mount your phone or tablet, or follow the written directions above the windshield. Speed and temperature start in local units. The center key changes between Celsius and Fahrenheit when driving freely. On a route it switches between automatic and manual driving in cars with a factory tablet. Mounting a phone for directions leaves you in manual control. The headlight switch cycles through low beams, high beams and off. Your lights start on in dim conditions. The radio cycles through 100 instrumental tracks. Its power, station and volume settings follow each character on this device. You share the station with your passenger, and each listener can adjust volume independently. When the track changes, its title scrolls briefly in the header or floats over the view.

All twelve models use their garage list prices to select equipment and materials. Discounts leave the factory trim intact. On the Volta’s digital dash, blue bars to the right show power demand and green bars to the left show regenerative braking. Sports cars listed at $6,500 or more have a digital rev strip. Other combustion cars use needle gauges. Engine speed, gear and motor load are estimated locally from your motion.

Sport models and combustion cars listed at $2,500 or above have an upshift light. In the Volta and cars listed at $3,000 or above, reversing switches the map to the rear camera. Check your sides too. The three mirrors share one view from behind the bumper.

### Shop for a car

Choose **Car shops** from your car or bicycle. Each district has five branches, listed nearest first. Pick one and drive manually or use automatic travel. You can also walk onto the lot and press **Tab** for the directory. Collect a purchase at the branch you chose. Bring your vehicle to that branch for repairs or a trade.

1. Compare twelve models. The lot carries one of six trims per model and refreshes every six hours. Rare, Epic and Legendary deliveries have a 12%, 3.2% and 0.8% chance per model. They add 1, 2 or 4 percentage points of commute XP and cut normal upkeep by 5%, 15% or 30%.
2. Pick **Find bay** and walk to the marked display. Facing into the lot, row A is on your left and row B is on your right. Click the car or press **E**. Drag to look around, scroll to zoom.
3. Use **Sit inside** to try the controls. Close any open door before pressing **T** to take a test drive. **Test drive** also goes straight to the road from the inspection screen. Drive manually with **WASD**. Press **E** or **Esc** to return to that bay. Trying a car is free and leaves your ride parked where you arrived.
4. Choose **Cash** or **Loan**. A loan takes 10% down and divides the rest plus an 8% finance charge into 24 monthly payments, rounded up to cents. Payments go on top of upkeep. At a return visit, bring the car you want to repair or trade. A like-new repair clears collision wear. The trade quote deducts repairs and remaining debt. Check the net amount before confirming. You can also keep your old car.

### Get a repair without parking

Drive down the center aisle between rows A and B at any car shop. Follow the arrows under **Repairs** and stop between the yellow lines. When the sign reads **Ready**, press **E** to review the price and the new monthly cost. Confirm to pay once, or choose **Back to driving** to decline. A passenger can stay in the car. Reverse down the aisle to leave.

Collisions can dent the bodywork. The repair restores the bodywork and clears damage and extra wear charges. Base upkeep, loan payments and your last saved parking spot stay the same. If you already parked near the pickup curb, **My garage** in the lot directory still offers the same repair.

## Find and furnish a home

**Your first home.** Board your first car or bike, then pick **Live with parents**, **Rent**, **Buy** or **Build**. The map shows regions with available addresses. Select a country, region and neighborhood to compare matching listings. Rental prices on the map are monthly equivalents of the weekly charge. The first address sets your career region.

**Live with parents** costs nothing up front. You contribute 2% of your own shift income. You can talk to your parents and use the furniture. They handle the decorating. Moving into another home ends the contribution.

**House hunting later.** Choose a region under **World** and select **Shop homes**, or choose **Manage → Homes** or **My home**. Pick **City**, **Suburbs** or **Country** and tour an empty listing for free. Use the top-left **Back** button to return to the selected region. Moving later leaves your career region and job unchanged.

**Choose your address.** Select a green square on the street map or use **Previous lot** and **Next lot**. That square is the front door. Check the street address, highlighted grounds, price and building dimensions before choosing **Use this lot**. Someone else can still take it until you finish the move. If that happens, pick another address. Your previous home and money stay intact.

Your lot includes the house, yard and any garage up to the marked boundary. The sidewalk stays public. One Standard square covers 0.77 acres on the regional map. Wide adds one square beside it and Deep adds one behind it, for 1.55 acres each. L-shaped includes both additional squares for 2.32 acres, leaving the opposite corner available to another household. Full block includes all four squares for 3.10 acres. The street compresses distances for travel. Use **Build** and **Floor plan** to see the rooms, yard and garage together. The family home uses a standard lot.

**Street listings.** Vacant residential land remains available. About a quarter of eligible built homes rotate onto the market each day at midnight UTC. Eligible homes on the same city block go on sale together, so you can buy the full block when all four lots are available. A sign shows the current offer. The server checks the address again before you pay. City apartments have a private ground-floor entrance beneath neighboring units. A studio has 258 sq ft and a loft has 339 sq ft. Apartments, other lofts and custom lots use curb parking.

**Custom lots.** Choose **Custom Build** for a larger floor plan. A larger lot also gives an existing house design more garden space. Existing layouts keep their original dimensions. Each indoor tile is half a meter wide. The largest country plan gives you 28 × 22 meters of building space per floor. All floors and storage share one allowance of 1,000 pieces.

| Custom Build | City or suburbs | Country |
| --- | ---: | ---: |
| Standard | 22 × 18 tiles | 36 × 28 tiles |
| Wide | 44 × 18 tiles | 56 × 28 tiles |
| Deep | 22 × 34 tiles | 36 × 44 tiles |
| L-shaped or Full block | 44 × 34 tiles | 56 × 44 tiles |

Use **Fit** to check the entire property. On a large lot, **Garden → Landscape grounds → Open lawn** lets you place items and paving across the extra land. Look for the reserved paths around doors and the garage.

Each character can rent or own one home and can also live with someone else. Purchases and rent use the shared account balance. Game prices start at one tenth of the design reference amounts. Each region adjusts for its local cost index. Within the region, city rates are 40% above suburban rates and country rates are 25% below, before rounding. The table shows standard lots in the Mid-Atlantic suburbs. Each extra square adds $3,500 to the purchase price or about $45 a month to rent there, rounded when billed weekly.

| Home | Floor area | Bonuses per type | Weekly rent | Buy |
| --- | ---: | ---: | ---: | ---: |
| Market Studio | 20 m² | 1 | $28 | $12,500 |
| Foundry Loft | 35 m² | 1 | $37 | $18,500 |
| Garden Cottage | 56 m² | 2 | $46 | $26,500 |
| Terrace House | 2 × 72 m² | 3 | $58 | $38,500 |
| Juniper Ranch | 126 m² | 3 | $67 | $45,000 |
| Hillcrest Estate | 2 × 120 m² | 5 | $96 | $74,000 |
| Harbor Gallery | 2 × 165 m² | 5 | $114 | $89,500 |
| Linden Manor | 2 × 252 m² | 6 | $159 | $128,000 |
| Custom Build | 99 m² of land to build on | 4 | Purchase only | $49,100 lot |

**At home.** As you approach your own home, the client prepares the ground floor in the street. Walk straight at a door or press **E** to open it. Permission is checked at the handle. A locked door stays shut and a successful opening carries you through in one step. Aim at a furnishing and click or press **F** to use it. Press **B** to start building if you have permission. Inside Build mode, **V** toggles between the floor plan and first person.

### Use your phone

Every character starts with a phone. The free **Brick 5** has the essentials, including Maps, shopping and communications. Paid devices add games and weather. Buy an upgrade from **Devices** on the home computer or in the newspaper by your front door. Replacing a device keeps your contacts and photos.

Press **Esc** or **P** in ordinary play. Close a ticket or other active panel first. Your shift clock keeps running. Drag or click the curved arrows at bottom right to switch between portrait and landscape. Back leaves the current app and the center bar returns home. Search looks through apps and the District Wiki. The home screen also has music controls, unread mail and messages, an alarm, Social, Maps and a forecast on supported phones.

- **Comms** groups Contacts, Call, Mail, Messages, Friends and Friend Finder. Listing yourself in Finder is optional. Accept a call to start voice chat. **F9** toggles mute and **F10** ends the call.
- **Food** shows nearby restaurants. Click the heart to pin a logo, hover to see its name and select the logo to navigate there.
- **Apps** includes Photos, Camera, Calculator, Notepad, Store and the District Wiki. **Utilities** includes Tow, Options, Support, Main menu and Desktop.

- **Friends** lists other online phone owners and your contacts. Send a request. Once accepted, either of you can send private messages up to 200 characters long. The latest 80 messages per conversation persist across shifts. Removing or blocking someone clears the conversation for both people and ends photo sharing. [Shift chat](#meet-the-crew) has its own history.
- **Camera** takes 1280 × 720 photos. Drag in the preview to aim, choose a zoom and take the picture. Saved photos start private. Share a picture or a message in **Social** with Friends or Everyone. The feed also shows limited-time store offers.
- **Games** offers four arcade games with a new layout each run. Choose a perk as you advance. Each run lasts up to four minutes of play. To save early, choose **Pause** and **Finish and save**. Closing the phone abandons an unfinished run. Open **Leaderboard** to see your best and the top seven characters on the server for that game. Earlier scores win ties. **Classics** keeps **Match pairs**, **Lights out** and **Quick serve** available for local play.

| Game | Goal | Controls |
| --- | --- | --- |
| Kite Post | Fly through 40 gates per level and collect gold. | Tap or press **Space** to climb. Hold **Shift** for double speed. |
| Glass Kiln | Only clears score. Match four or more tiles of one color along their edges. Three-tile pieces start at level three. | **Left/Right** move, **Up** turns and **Space** drops. |
| Pearl Tide | Clear every orange peg. Chain other hits for points. The board advances after the ball finishes. | Aim with the pointer or arrow keys, then click or press **Space**. |
| Salt Crypt | Explore rooms to raise the multiplier and difficulty. Find treasure, gear and upgrades. Defeat the Warden, break the seal and beat the Guardian at the stairs. | Click or press **1**, **2** or **3** to choose a class. Click or use **WASD** to move. Bolts fire automatically. **Space** casts your power. **I** opens your inventory. |

In **Salt Crypt**, choose a class before your first move. The **Lamplighter** has 28 HP and balanced reach. Use Burst to knock enemies into stone for stun and damage. **Bastion** has 38 HP and hits groups at close range. Bulwark gives you 1.2 seconds of protection while knocking nearby enemies back. The **Frostbinder** has 22 HP, moves fastest and fires long-range bolts that slow their targets. Whiteout freezes nearby foes for just over a second.

Your lantern fires at visible enemies inside its pale ring. Walk around columns to get a clear shot at the purple caster. Get out of red circles before their inner rings close. Ram beasts commit to marked lines. Sidestep so they hit stone, or lure them into a red keg. Your power can also detonate a nearby keg. The blast knocks enemies back. Watch for moths circling at range and eels cutting across your path.

Choose a neighboring tile after each fight. Each floor has 15 rooms. Every new room increases danger and adds 0.12× to your score multiplier. At a **spring**, restore up to 16 HP, bottle a tonic or spend 6 HP to learn a skill. A **forge** raises one item by a rank, or gives 6 gold if the item is already at rank 10. Each site works once. Cleared rooms are safe to retrace. A new floor restores up to 8 HP. Watch for paired blooms in the Glass Garden and rows of fire in the Ember Works.

Each chest or drop compares the item you wear with the one you found. Lanterns affect bolt and power damage, mantles change current and maximum health, and prisms change bolt range. Press **1** to replace the equipped item. To keep it, press **2** to salvage the new item for gold or **3** to distill it into a tonic that heals up to 12 HP. Press **I** to check your inventory and return to the same choice.

Spend gold at a trader to learn a skill or stock up on tonics. Skills can split bolts between enemies, damage nearby targets, slow attackers or shorten your cooldowns. Choices and inventory inspection pause combat. Your gear, skills and gold last for this run.

**Wardrobes.** Each placed wardrobe gives each resident six private hangers. A clothing purchase goes straight to a free hanger at your residence. Your outfit stays the same. If the shop says **Wardrobe full**, it leaves your balance untouched. Sell something you no longer wear or place another wardrobe. Packed clothing still counts toward the limit.

Scroll or use the arrow keys at a wardrobe to browse. **Tab** switches between the rail and the suitcase. Click or press **F** to hang, wear or take off a piece. Press **R** to pack it. To sell an unworn piece, press **X** and confirm the displayed offer with a click or **Enter**. The offer is half what you paid, rounded down to the cent. **Esc** cancels the sale. Walk away or press **Esc** again to leave.

**Breakfast.** Buy supplies from the directory. Scroll at the fridge to choose an omelet, French toast, fruit pancakes or breakfast hash. Pick herbs if available, cook at the range, carry the finished plate to a table and eat. Meals keep for two hours. Breakfast grants 50–125 rested XP before herbs, subject to the rested cap and an eight-hour cooldown. Groceries age by elapsed time even when the home is asleep.

**Upstairs.** In an owned home, open **Build → Walls & doors** and choose **Stairs to** the next floor. Each $250 flight unlocks one unfinished level, up to 20 floors. You can add several flights in one draft. Each new floor has the same footprint as the one below. Existing rooms and stairs stay in place. Renters can use the floors the home came with.

In Build mode or during a tour, use **Page Up**, **Page Down** or the floor buttons. Pick up furniture before changing floors to take it with you. Finish the tiles under it before placing it. Each property has one furniture allowance across all its floors. While walking, face the stairs and click or press **F** or **E**. At an intermediate landing, aim up to climb or down to descend. The street exit is on the ground floor.

Owners can drag the spiral staircase in the floor plan or choose **Build → Walls & doors → Move stairs**. All flights, openings and landings move together at no charge. A red preview identifies a conflict, including furniture, doors, switches or a blocked path on any floor. Right-click to cancel or use **Ctrl + Z** to undo the move.

**Renting.** Pay the first week up front. The next payment falls at New York midnight seven calendar days later. Renewals run even when you are away. If the account cannot cover the full amount, the lease ends, the account keeps its remaining balance and every piece goes to storage. Buy your current rental to keep its layout and end renewals. Rent already paid is nonrefundable.

**Financing.** Choose **Loan** on a home or building lot to review a 20% down payment and a one-time 8% fee on the amount borrowed. A $5,500 lot costs $1,100 down plus 24 payments of $198, or $5,852 total. The first payment falls at New York midnight next month on the day you bought the property. Shorter months use their last day. **Pay off** clears the remaining balance. The fee stays fixed. A missed payment sells the home, pays the balance, credits any proceeds and stores your furniture.

**Moving.** Pick another listing and review the move in one transaction. The game ends your lease or sells your home for 90% of the purchase price less any loan balance. It tries to return each furnishing to its old position in the new home. Pieces that cannot fit, plus everything you had already stored, stay in **Storage**. On a bare lot, finish floors before unpacking. You can also move out or sell separately. If a move fails, you keep the old home, furniture and keys. **Storage** lets you sell ordinary and auction furniture for half its list price. Legendary rewards stay with their recipient. **Activity** lists the last twelve transactions.

**Furniture.** Each character can own 1,000 pieces across the home and storage. At the limit you can still move, store and place existing furniture. Sell a piece to buy another. Residents split the active furniture bonuses equally, including residents who are offline. A second bed in a studio is decorative. In a cottage two beds add 0.8 Stamina in total, or 0.4 each for two residents. Storing a piece ends its contribution until you place it again. Furniture leaves starting points and learned skill investments unchanged.

**Building.** Renters can furnish, layer rugs and use the installed switches. Only owners can replace floors, change walls and openings or place switches. Custom Build starts as an empty site. Use **Walls & doors** to enclose it and frame the front entrance. The local land price depends on the survey and neighborhood. You pay for construction when you save. Each tile costs $1–$5 to finish or replace, including on existing lots. New or altered walls cost the selected material plus $65 for a door or $88 for a window. Check the construction and furniture total before **Save**. **Back** asks before discarding unsaved changes.

On the floor plan, hold **Ctrl** over furniture to see a red highlight and a **$+** cursor with the amount. Click an owned piece and choose **Sell** to receive half its catalog price when you save, or **Store instead** to keep it. **X** stores a piece directly. Legendary rewards can only be stored. Removing an unpaid purchase cancels its full charge. Undo a sale with **Ctrl + Z** before saving. The save total includes both purchases and sale proceeds.

**Exterior doors.** Keep the original front door. Add another door on a ground-floor outside wall and save. Walk through it to arrive beside that same door in the street. You can return through it with the same access you need at the front. Keep the approach clear of furniture and stairs. Upstairs exterior walls can have windows.

**Finishing a room.** Bare earth and shrubs mark unfinished ground. Upstairs, look for the bare slab. In the floor plan, drag from a grid intersection to draw a wall in either direction. Hold **Ctrl** to erase a partition, then release it to return to your brush. With a floor finish or solid wall selected, **Shift + click** inside a room to paint its floor or solid panels in one step. Doors and windows bound the room and keep their fittings. A shared partition has one finish on both sides. Use **Ctrl + Z** to undo the entire stroke.

**Placement.** Furniture snaps every half tile in both views. Browse room categories to combine matching countertops and sinks. Carpets can sit under furniture. Keep the stairs, front entrance and both sides of every doorway clear, with a walkable path between rooms.

**Mini appliances.** Each fits on a single half-metre square. The mini fridge ($175) gives +0.15 Stamina. The single-burner range ($190), sink ($80) and washer ($145) give +0.2, +0.1 and +0.15 Dexterity respectively. That's half the usual stat bonus. Mini and full-size appliances share the same limit for each kind. You can still cook every breakfast and run a full wash cycle.

**Lights.** Open **Build → Switches** and click a solid wall to install a switch for free. Click it again to remove it. Outside Build mode, use either switch to turn the matching ceiling lights on or off. All tiles of the same finish on that story share controls, even across doorways. A rug leaves the underlying circuit alone. Click a lamp separately to read at night. The shade lets light through and glows when the lamp is on.

**Collections.** Browse **Sets** to compare matching pieces and **Storage** to place winnings without paying again. [See all eight collections and shift rewards](ALPHA_2_CHANGES.md#furniture-and-rewards).

**Baths and changing.** Click the tap to fill a bath. Click during filling to cancel or once it fills to soak. Move or click to get out and drain it. You stay in first person while soaking. Other players see you seated in the tub. Changing, showering and soaking use a featureless model with privacy bars facing each viewer. Your usual outfit returns on exit.

| In both studios | Controls |
| --- | --- |
| Switch between plan and first person | **V** |
| Walk and aim | **WASD** and mouse |
| Open the catalog or return to mouse look | **Tab** or **B** |
| Pick up or place a piece | Left click. Green permits placement. Red shows an obstruction or limit. |
| Rotate or cancel | Use the **−90°** and **+90°** buttons, or the mouse wheel while aiming in first person. Right click cancels. |
| Home only | **X** to store, **Ctrl+Z** and **Ctrl+Y** for undo and redo, **Ctrl+S** to save |
| Garden and patio tools | **G** opens the Garden tab at home. Press it again to return to the previous tab. At a restaurant, **G** switches between indoors and the patio. Restaurant placements save immediately. |

### Invite friends

Use **Visit friends** or **Visits** to see invitations, keys and your character’s friend code. Residents can also press **Tab** and open **Access** inside their home. Choose a crew member or enter their friend code. **Invite** allows one entry within 30 minutes. **Give key** allows return visits until you revoke access, they return the key or you move. Up to eight other people can join the host at a time.

**Live together.** Give a friend a key. When they sleep in one of your beds, they become a roommate. Anyone with a key can use the same bed. An invitation lets a guest rest without moving in. **Access** identifies roommates, and **Visits → Move out** clears a shared spawn while keeping the key. A move changes where you wake up and which furniture benefits you receive. Your existing lease, payments, possessions and editing permissions stay with you.

Sleeping saves a spawn for your character. On your next login you wake on a clear spot beside that bed, even if someone moved it upstairs. An active shift or meal still takes priority. Walking in from the street uses the door you chose. Putting the bed in storage, selling it, losing access or losing the home clears the linked spawn. Until you move in elsewhere, your own home supplies your furniture bonuses.

Everyone starts with visit-only access. Enable **Move furniture** for an individual guest to let them rearrange placed pieces and save. You keep control of purchases, storage, construction and landscaping. **Revoke** also ends an active visit. If someone else saves first, review the updated plan before making further changes.

### Finishes and landscaping

The restaurant studio has 45 floor options and 38 wall finishes. Filter floors by room use. Wall finishes also apply to doors, windows and arches. Homes have 35 floors and 36 wall finishes. Use the overhead plan for surface changes. NPC restaurants use 16 combinations of floor and wall finishes based on their menu style, with a separate accent for private dining. These are cosmetic.

Press **B** at home or use the build button in home management. The floor plan shows the selected floor and the yard together. Click a chair or a planter to move it, or open **Garden** for landscaping tools. Choose **Overhead** for a straight-down view. **Fit** centers the property. You can change floors with **Page Up** and **Page Down** while the garden tools are open.

Indoor purchases and yard edits share one total, undo history and save button. Undo and redo keep your current tools open. Discarding drops changes to both areas. Outdoor changes are free, add no stats and appear on the street after saving. Renters can decorate the garden and keep it if they buy the home. Restaurants use **Exterior** in the restaurant studio.

* **Garden → Decor** has 22 types of trees, flowers, fences, benches, lights and other decorations. Every home lot square has a 14 × 14 outdoor grid. Use **Overhead** to see the border and place decorations around the house and garage. Keep doors and driveways clear. Each square adds room for 24 objects, up to 96 on a full block. Restaurant yards have a 12 × 5 grid and room for 24 objects. This allowance is separate from indoor furniture.
* **Ground** has eight surfaces. Click a tile, drag a rectangle or cover the entire yard.
* On larger lots, **Landscape grounds** previews an open lawn, orchard, dining terrace or flower beds for the extra land. Choose **Use design** and save. Choose **Open lawn** to edit the extra land tile by tile. Switching to a preset hides those edits until you return to Open lawn. The main yard keeps its individual decorations.
* **Building** shows the exterior while owners choose a gable, hip, flat, shed or mansard roof. Pick from 12 colors for roof, walls and accents. Choose **Decor** or another catalog tab to see the rooms again.
* Homeowners with garages can use **Move garage left** or **Move garage right** to swap sides as seen from the street. The house shifts within the lot to make room. The driveway and garden move with the garage. A vehicle parked in the garage follows it. Street parking stays put.
* At home, **Q/E** turn the camera or rotate a held piece. Middle drag pans. Click or drag a piece to move it. **X** removes a yard decoration or stores owned furniture. In the restaurant exterior tool, middle drag turns the view. Both tools offer **−90°** and **+90°** buttons. The wheel rotates a held object or zooms the camera. Right click cancels. Use **Ctrl+Z**, **Ctrl+Y** and **Ctrl+S** to undo, redo and save.

## Prepare for service

Walk through the restaurant’s front door to look around the dining room. You can watch the staff and diners or walk back outside. Press **E** inside to ask about a job, choose your duty or request a table, depending on your employment and whether the restaurant is serving. Cancelling the duty picker returns you to where you were standing.

A new employee shift starts with five minutes of crew prep. Clock in, equip gear and [sit at a table for training](#play-or-return-a-ticket) while the dining room is closed to guests. If you open at 6 PM, guests can enter at 6:05 PM. Joining an active shift keeps the existing clock. Visiting an idle NPC restaurant as a diner starts it mid-service. Live service continues until [closing](#clear-the-kitchen-and-clock-out).

**Watch the crew.** Before opening, coworkers walk between stations, check equipment and chat with nearby staff. At NPC restaurants, kitchen staff can restock drawers and prep missing ingredients while no player Cook or Chef is on duty. During service, idle staff stay closer to their stations to keep the aisles clear.

**Ask for a stock check.** While working at an NPC restaurant, walk up to the NPC manager, aim at them and press **E** or click. They check the bar, kitchen, reserve stock and incoming orders. The restaurant pays for missing supplies. The manager will tell you if funds are short. Bar deliveries arrive on the rack after one minute. Load the replacement at the well. The first kitchen order arrives immediately and subsequent rush orders take an hour.

**Listen for requests.** A coworker can walk up to tell you about a shortage, a late order or work waiting for your role. The speaker’s name and request appear briefly while you’re close enough to hear them. There’s no accept button. Use the usual station or table to help. If another worker already handled it, the request clears.

If you’re idle for ten seconds, a free NPC manager can ask you to run food from the pass, take a specific table’s refill order, clean or restock the restroom, or wash your hands. They follow the current ticket, your section and the work you can cover. Leave a request open and the manager can return after 25 seconds with instructions for the next step. Walking away, starting the job or having a teammate pick it up clears the reminder. Guests never see staff reminders.

**Watch the line.** The first two diners [wait outside](../artwork/review/career-opening-line.png). Three more arrive at minute three. The first group can [enter at minute five](../artwork/review/career-opening-admission.png). The second follows at least ten seconds later. Each needs a suitable table, available food and sufficient regional demand. Pausing entry delays admission. A group moves on a minute after its turn. Locking the door or declaring a training-only shift clears the line.

**Pace the room.** NPC hosts count guests seated in the last 15 minutes, including groups on their way to a table. Longer recipes, fewer cooks and broken burners lower the target. If orders stall in prep, on the line or at the pass, hosts wait for the kitchen to catch up. As Host you can still take the next party yourself. The crew counts those guests when planning the next seating.

**NPC employment.** Each [NPC shop](../artwork/review/career-district-details.png) posts one or two jobs from Server, Host / Busser, Cook and Dishwasher. Restaurants with bars also recruit Bartenders. Hiring takes the posting and quitting reopens it. Employees can cover any ticket. Earn 200 role XP on real matching tickets while clocked in to that job here and average at least 80% quality on the latest ten, or all if fewer. A promotion permanently unlocks other available employee duties here, including Chef and Manager. Quitting and returning keeps your record. Another NPC employer keeps its own. These restrictions never apply to a player-owned house.

**When your employer closes.** An NPC restaurant can go out of business between shifts if its rating falls below 2.1, sanitation falls below 18 or the treasury runs more than $2,500 short. Your work card shows the reason. You keep your earned progress and can go straight to **Find work**. A replacement operator hires separately and has its own promotion record.

**Hourly pay.** Check the rate beside a role before clocking in. The owner opens **My restaurant → Edit wages**, changes one or more rates and selects **Save wages**. Each must be $10–$75 per hour, in cents. Staff can view rates. Opening a shift locks the rates through closing.

| Role | Starting wage per hour |
| --- | ---: |
| Server | $15 plus tips |
| Host / Busser | $30 |
| Cook | $34 |
| Dishwasher | $34 |
| Manager | $38 |
| Chef | $40 |
| Bartender | $32 plus [bar commission](ECONOMY.md#hourly-pay) |

**Clock out to collect.** Your chosen duty sets your rate, including prep, practice and closing. The owner earns the same rate as anyone else on that duty. Helping with a different task keeps the current rate. Changing your duty starts a new interval. Twenty minutes as Server and thirty as Cook pay $22 plus confirmed tips. A tip that arrives after clock-out goes straight into the shared wallet on the Server’s account. A separate [daily service bonus](ECONOMY.md#daily-service-bonus) shares up to $100 per open hour and $1,000 per day per restaurant after a settled check. See [payroll and NPC coverage](ECONOMY.md#hourly-pay).

**Your share.** Time on duty with the doors open earns a share of the daily pool. Empty stations cost no shares. NPCs covering stations alongside you count toward the split. For six hours in first place, working alone with nine vacancies earns $600. Working those same hours with nine NPCs earns $60. A coworker joining, leaving or switching duties changes the split only for the time they work. The server pays after the world day ends.

**Staffing.** NPC restaurants fill vacant stations. A player owner can change the house policy at duty selection or during prep under Shift plan. Skills run from level 1 to 5. Higher skill shortens work, anticipates deadlines and improves quality up to 92%. Cooks watch one burner each, two at level 3 or above. An NPC restaurant's permanent line adds one per cook, subject to installed capacity. A cook can prep between turns and must return to the appliance as the next turn approaches. Replacing the worker preserves the pan, portion and heat clock.

**Floor coverage.** Coworkers walk to each job. A player sharing a station gets 15 seconds on new or released work. NPCs give the section server 60 seconds to greet. After the greeting, another NPC server or relief manager waits until the guests have gone five minutes without a visit and an available service task has gone unattended for 90 seconds. A returning employee resets the visit clock. If the greeter clocks out, the crew can cover immediately under the usual staffing rules. Anyone already carrying a tray finishes the delivery.

**Covering for another job.** Anyone can step in. Physical and Mental Health costs follow the task. Seating is light. A restroom scrub consumes both reserves and leaves your hands dirty. Stamina and Dexterity reduce the effort, including bonuses on your equipment. If you have a round of drinks to carry, a coworker who just finished seating can often afford the detour. Wash before returning to food service.

**Take a break.** While clocked in, press **H** at the first aid kit near the light switch for five Physical Health, or take a break in the walk-in or on the service pad by the dumpster for five Mental Health. Wait one minute between treatments. If either reaches zero, your unfinished tickets go back to the crew and your hot pans keep cooking. You can still walk to care.

**Between shifts.** Health carries over. Each day you regain 10% of your missing health, even while away. Visit a clinic on foot while off duty to restore both reserves to full for $25. Crashes can hurt both. Sprinting for an hour at work costs ten Physical Health.

**Handoffs.** A player can take over while a coworker is preparing a ticket. Once loaded, the tray stays with its carrier. Clocking in replaces an idle worker first. A blocked runner tries to reach the party for 40 seconds, then carries the tray back to the original counter. The order stays unserved and can be picked up again. Test these cases with `node --test tests/npc-delivery.test.mjs` after the server build.

**Leaving a shift open.** Your wages stop when you clock out. When the last human employee clocks out of an open restaurant, service continues for another real hour. Existing tables, the door lock and NPC staffing stay in effect. The restaurant still pays operating costs. To finish service early, [lock the doors and close](#clear-the-kitchen-and-clock-out) before leaving.

For example, clock out at 10:30 and the restaurant runs until 11:30. Clock back in at 11:00 and the same shift runs until at least noon. If you leave at 11:05, it runs until 12:05. Guests can keep dining without extending the shift. A lost connection still has a 90-second reconnect window. Training-only shifts keep their fixed end time.

**Opening supplies.** Before the first shift the owner can buy a sign, display, fleet vehicle or cleaning equipment instantly in **My restaurant → Opening supplies**. Once shifts begin, the clocked-in owner or on-duty Manager orders through **Computer**. The restaurant pays at purchase and upkeep starts then. After one hour, select **Set active** on the item in storage to replace the current one.

**Kitchen stock.** Food is a separate order from Career or the menu editor. The owner, a hired Chef even off duty or someone clocked in as Chef can mix **Ready portions**, **Whole cuts** and [ingredients](../artwork/review/career-stock-ingredients.png). Each raw pack or whole cut counts as five toward the 500-portion limit. Whole cuts save 20% and need prep. Reserve one cut per plate.

**Set the prep target.** Open **Daily sales** in the menu editor, enter the number of each dish you expect to sell and save the menu. The prep board combines dishes that share ingredients. If the plan calls for ten tomato portions, two have sold, three are ready and one ready portion is due today, the board shows **Prep 4 more**. A five-portion batch would leave one extra. Whole packs still need cutting.

**Open a stocked room.** **Fill cart for opening** suggests 25 ready portions in five packs of five. Each enabled main gets at least one pack. The forecast distributes the rest. Edit the quantities and select **Place order**. Watch the drawer during service. When every main is sold out, new parties stop entering. Existing tables keep their reserved cuts.

**Seat at the crew’s pace.** The owner or on-duty Manager can change [seating](../artwork/review/career-stock-pace.png) during prep or service. Open accepts up to eight parties where tables fit. Limit to 3 admits the next group when fewer than three tables are busy. Pause seating lets the team finish current guests. All three apply to regional customers and players. Expenses continue, and competing houses can take the next arrival.

**Choose the last seating.** In [Shift plan](../artwork/review/career-stock-shift-plan.png), the working owner or Manager can stop arrivals by locking the door. On scheduled shifts of an hour or longer, seating ends 30 minutes before closing. The team can stop two or five minutes earlier. Compare sales against estimated costs, service result before debt payment and closing cash. The estimate can lag up to five seconds. Business decisions affect the restaurant’s treasury. Only work at the six stations earns job XP.

**Watch the grill.** After three minutes of service and at least three grill tickets, compare available mains with the last ten minutes of grill orders or the shorter elapsed service time. Warn leads if projected supply runs out over three minutes before close. The estimate ignores future deliveries and unsliced cuts. With five or fewer unreserved mains, warn all employees. Check the next delivery, prep whole cuts or slow seating.

**Portion protein.** During prep or open service, any employee can select **Prep ahead → Portion protein**. Choose a whole package. Starting with the leftmost guide, swipe all the way across the piece at each highlight. Center the cuts for five equal portions. Cut just left of the first guide to make a thinner first piece and a thicker second one. The fourth valid swipe [stocks the drawer](ACTIVITIES.md#portion-meat) automatically and gives you 10 XP toward the Cook’s Mise en Place tree plus character XP based on quality. Ready meat loses 15% of its quality over seven days, then fades quickly over two more days. Whole packages age half as fast and carry their age into the drawer.

**Prep ingredients.** Use **Prep ahead → Ingredients** to turn one raw pack into three to five portions. Swipe each of the three guides from end to end. At 85 quality you get five portions and save 20% over prepped trays. Four portions at 65 quality break even. A lower passing score gives three. A rejected swipe leaves the pack intact. [Check the board and grading rules](ACTIVITIES.md#prep-ingredients).

| Ingredient | Pack | Ready portion | Quality window · discarded at |
| --- | ---: | ---: | ---: |
| Tomato | $1.00 | $0.25 | 5 days · day 6 |
| Basil | $0.60 | $0.15 | 3 days · day 4 |
| Onion | $1.20 | $0.30 | 7 days · day 9 |
| Cheese | $1.80 | $0.45 | 10 days · day 12 |

**Stock the produce drawer.** Open **Prep ahead → Produce drawer** to check the dated pans. Advance prep, ingredients sliced for a live ticket and ready portions delivered that day share one pan per ingredient. The date follows the restaurant’s local clock. Adding fresh slices keeps the earliest expiry in that pan. Whole packs age half as fast until cut. Stock ages from scheduled delivery, even offline. Older ingredients reduce the food score. These are game timings.

**Prep to order.** The kitchen takes ready portions from the first pan due to expire. A fully stocked course skips the prep board. If two plates need tomato and only one portion is ready, cut a pack for the missing portion. A five-portion batch sends one to the ticket and leaves four in the drawer. If a coworker stocked the pan in the meantime, the order uses those portions first. When no packs remain, regular kitchen supplies cover the shortfall without leaving extra portions.

**Make a cold side.** Choose **Cold sides** at a prep counter and select one to four portions. Hold each ingredient to add it, then drag around the bowl to toss. The weights and turns scale with batch size. Both too little and too much affect the whole batch. **Start over** empties the bowl. **Send to pass** makes the portions available for plating immediately. They lose freshness while they wait.

**Plan the next shift.** The first order arrives immediately with free shipping. Later, choose Standard for free in 24 hours, Express for $15 in four hours or Rush for $35 in one hour. The clock runs even when everyone logs out. Keep enough for the next rush. Only unexpired stock carries over and only NPC restaurants get a daily refill. [Check quantities, delivery and costs](ACTIVITIES.md#order-kitchen-stock).

**Practice at a free table.** Choose a station or learn the house menu. Servers can greet guests, replay a spoken order, enter the table number, check back and split a bill. **Make a drink** uses a private counter with the same pouring and brewing controls you use on shift. Hosts can seat parties and clear dishes. Dishwashers can scour pans. Chefs can practice plating from start to finish. Managers can practice staffing and try each station.

**Training-only shift.** Once per restaurant per calendar month, the titleholder working any duty or a clocked-in Manager can keep a one-hour booking closed for training. During prep choose **Training only…** and then **Confirm training** before the countdown ends. The month follows the shift’s scheduled start in New York time, even when the restaurant’s local date differs. A booking longer than one hour can use its regular prep but cannot become training-only.

**What the crew trades.** Equip gear and practice for the full booked hour. No NPC diners or player guests enter, so there are no live tickets, sales, tips or loot. Drills stay free and the first successful exercise can refill [rested XP](#rested-xp) for a later shift. The restaurant pays $77.50 in hourly overhead plus the wages of players on duty. NPC staffing costs stop for closed training. A short practice during prep or public service leaves the monthly training-only option available.

## Local service hours

Check the local forecast at clock-in. **Busy**, **Very busy** and **Busiest** rank the restaurant’s three meal periods. A residential breakfast spot, an office deli and a high-priced grill can peak at different times. Location, concept and menu prices all matter. **Service Standards** at clock-in and **Guide** on the floor show when to greet, serve, check back and clear. The clock keeps running while you read.

| Effect | Off hours | Breakfast, lunch or dinner rush |
| --- | --- | --- |
| Local arrival | Outside the three meal periods | 07:00–10:00, 11:00–14:00 or 17:00–20:00 |
| Regional draw | Every 12 seconds | Every 6 seconds, subject to venue capacity and spacing |
| Five-minute NPC pool | 24 plus 60% of demand rounded down | Regular pool × 1.35, rounded |
| Correct, on-time visual table step | +2 score up to 100 | Normal score |
| Base sales per served guest | Normal check | +5% |
| Reputation change | 5% of an improvement, 15% of a decline | 3⅓% of an improvement, 10% of a decline |

The entire district competes for one finite pool. Draws can fail when tables are full or a party is too large. Rating gains and losses carry 1.5 times as much weight outside the three rushes. A poor review still costs three times as much as an equally good review earns in either period.

A party seated at 16:59 keeps focused service through all courses, including orders added after 17:00. Guests arriving at 17:00 get dinner terms. The server records arrival time. At settlement, if 2 of 8 served guests arrived during dinner, $100 of base sales earns a $1.25 premium. Add-ons, tips and special bonuses do not receive that premium. No extra charges go to a visiting player. Extra orders keep their usual two-minute response allowance. Dish and spill cleaning remain untimed.

The server uses [each hub’s time zone](../apps/server/src/regional-time.ts), including daylight saving changes. A shift still lasts the real hours selected. Opening days, unattended coverage, weekly listings, month-end statements and the 12-week bankruptcy clock keep the shared New York calendar.

## Design the restaurant

Use **First person** in Restaurant studio for [placement at eye level](#find-and-furnish-a-home). The catalog shows independent indoor and patio limits. Each six indoor grid cells support one piece, with a minimum of 24 and a maximum of 300. Each 32 lot cells support one outdoor piece, with a minimum of 12 and a maximum of 96. Existing pieces can still be rearranged at the limit. The restaurant treasury pays for equipment.

**Furnished properties.** Concept and style choose one of [six small interiors](../apps/server/src/room-plans.ts). A breakfast counter puts drinks by the entrance. A bakery keeps its coffee bar at the back. A supper club separates two dining alcoves from the central aisle. The bistro, coastal dining room and lunch bar have their own seating and kitchen routes. These plans fit eight tables and 32 seats into 12 × 8 m, with space to combine tables for up to 16 guests. Larger NPC venues seat 102, 184 or 256.

**Choose tables.** The Dining catalog includes round and square sets for every party size from two through eight. Each has two finishes. Higher ranks add comfort and wear more slowly. Check the footprint before buying and leave space for servers between chairs. The host stand and POS floor plans show the shape and seats. Harbor Light has both kinds of eight-top as well as smaller tables and six-seat banquettes.

The district values each NPC restaurant’s actual furnishings and finishes before the first visit. An older NPC room with the original layout can update between shifts. The update preserves furniture wear and IDs. Player buildings and custom floors keep their layouts.

The owner opens **My restaurant**. A friend on Manager duty can handle service while the owner cooks. Construction rights and loan controls stay with the owner. Each successful edit affects the restaurant treasury. Dragging a preview costs nothing. Releasing a valid placement commits the edit. **Esc** or right-click cancels a preview.

1. On vacant land use **Build first room** to choose a size. The smallest is 4 × 4 m, or 64 half-metre cells at $18 each. Select a red obstacle to see the clearance price. Click the quoted option to pay.
2. Drag a mint edge or its arrow east or south to add up to 6 m in half-metre steps. You can build all the way to the sidewalk. Remove any marked bays, furniture or obstacles in the way first. Check added area and cost before releasing. Keep both approaches to the automatic connecting door clear.
3. **Focus restaurant** brings the interior closer. Use the wheel to zoom, middle-drag to pan, **Q / E** to rotate, and **Home** or **Fit** to reframe the property. **Anchors** toggles the attachment markers. Zoom out to see passing cars, city pedestrians or grazing cattle. The mint dashed boundary marks the buildable parcel. Scenery outside it is decorative.
4. Choose **Floors** and drag a rectangle. Choose **Walls** and draw along a grid line. An opening tool places one door, arch or window per click. Only changed tiles and wall segments count toward the price. Painting across a protected doorway fails as one transaction.
5. Search **Build & furnish** by name, category or tier. Click an item, use **Turn −90°** or **Turn +90°** to adjust its orientation and click a location. You can also drag a card onto the floor. The footprint turns red on a conflict. Click an installed piece for move, turn, repair when needed, or sale at the quoted refund. The kitchen count reflects working equipment. Choose **Patio** for outside items. Click for styles, or drag to place the base style.
6. Click a parking space and choose **Standard** for $48 or **Accessible** for $85. Changing the designation costs the new marking price. **Remove bay** frees the land without a refund and clears any older fittings together. Move the vehicle home first if the space is occupied.

**Acceptance check.** Start with a 24 × 16 building. Drag east by 1.5 m. The preview adds 48 cells, or 12 m², for $864. Release and check for the new connection. Drag south across a marked bay. Verify the blocked preview, unchanged treasury and original footprint. Run `node tools/three/try-restaurant.mjs --test --design --render` in a staged source checkout for this check and catalog placement.

## Play or return a ticket

**Looking around.** The camera follows your mouse immediately. Other players see your character turn their head first. The shoulders start to follow around 20° and the feet turn past 38° when standing. When you sit down, your hips stay aligned with the chair. Sharing glances in multiplayer requires an updated server and clients.

**Try a station on shift.** Finish or release your work and set down anything you’re carrying. Walk up to an empty dining table and press **E** to sit. This reserves the table immediately, even if you only want to rest. Press **T** to open **Training**. The first successful exercise each shift refills your [rested XP](#rested-xp) to 1,000. Close the drill and press **E** to stand and release the table. The shift clock keeps running throughout.

1. Walk with **WASD** and look around with the mouse. Aim at a table or station and approach its working side with a clear line of sight. When the **E** prompt appears, click or press **E** to open its menu. Use the **arrow keys** and **E** to choose. If you try **E** or click from out of reach, faint rings briefly mark the available standing spots on the floor. Aiming alone leaves the floor clear. A missed attempt shows no error text. **Esc** backs out or opens **Shift**, including **Settings**. Use **C** for your character and **N** for [notes](#notes-and-pos).
2. Select a job at the station to claim it. Starting another job can hand unfinished work back to the crew. Hot pans keep cooking and a loaded tray stays with its carrier. You can have as many pans going as there are working burners. Service continues while you work.
3. Follow the activity’s prompts. Most misses advance the ticket. Stubborn stains and mis-sorted loads need another try. The server scores the actions you actually take.
4. Work already waiting at the same station can start automatically, including another dish load, a conversation at that table or a matching prep, plating or pour job. When a final result appears, wait for any reaction or correction, then click **Continue** or press **E** or **Enter**. At the grill this returns you to any remaining orders.
5. **Return ticket** or **Esc** releases unfinished work. During a live sear, Esc steps away and leaves the pan cooking. The ticket keeps completed steps, scores, dishwashing progress and the original deadline. The next worker brings their own assistance and restarts the unfinished step’s clock. An NPC can finish available work. Only a human finisher earns the ticket’s XP.

**Room lighting.** Look for the **Light switch** on a wall, usually near the entrance. Any employee can choose **Dim**, **Soft** or **Bright** during prep or service. The setting stays with the restaurant. Ordinary NPC diners judge it once at seating, in local time. Bright is neutral throughout the day. Soft works best from 5 PM to 7 PM and Dim from 7 PM to 5 AM. Both lower satisfaction during the day.

**Restroom privacy.** The sliding doors open on approach when the room is empty. Once someone is inside, passing in the aisle leaves the doors closed. They open for someone crossing the threshold. To wash your hands, use the restroom sink or the dish pit and stay at the sink through the five-second wash animation. Walking away interrupts it.

The catalog has 88 activity IDs, including the bar. Several can use the same interaction. For example, Cook and Chef share **Prep the order**. Each live activity trains its own primary. See [the input and scoring contract](ACTIVITIES.md) for server fields and validation.

| Duty | Game | What to do |
| --- | --- | --- |
| Host / Busser | Welcome and see off guests | Face a nearby group. Press **Z** at each timed prompt to acknowledge at 15 feet, speak at 10 feet and hold the door at 5 feet. Smile at seated diners within 10 feet. Each interaction gives the first responding host 1 XP. Arrival and smile also add one point of satisfaction, up to 100. |
| Host / Busser | Guest questions and moves | Answer questions within 12 seconds. A guest can ask for a cleaner or quieter table. Choose an available alternative, lead the party there and set down menus. |
| Host / Busser | Find a table | Choose an available table that fits the party. For larger groups, check which nearby tables can be combined. |
| Host / Busser | Clear the table | Bus the dishes still on the table, wipe the settings and return the tub to the dish pit. |
| Host / Busser | Refill dispensers | A **Refill** sign means the reserve is in use. Match the soap, towels and paper at the sink. Anyone can cover a refill or clean the sink. Wash hands after cleaning. |
| Server | Take the order | Select **Greet** at the table. Most parties can order drinks immediately. If someone is still reading, come back when the menus go down. Use a service tablet as the guest speaks or [take notes](#notes-and-pos). |
| Server | Load the tray | Carry one item by hand. Take a small tray at the drinks station for four drinks or two plates, or a large tray at the kitchen pass for eight drinks or four plates. Each plate uses the space of two drinks. Add ready orders, drag items into balance and press **E** to carry. Set down a loaded tray at either shelf and pick it back up there. Return an empty tray at either station. |
| Server | Serve the table | Approach the party and click or press **E**. In the overhead view, drag each plate or glass from the tray to a guest or their place setting. **Save and leave** keeps your progress. |
| Server | Drinks station | Select **Pour Drinks**. Hold and release the right tap in the target band. Follow the hot preparation steps for coffee or tea. Aim at a finished glass or ticket and click or press **E**. **Shift + E** adds other orders that fit. |
| Bartender | [Work a well](design/BARTENDER.md) | Click the printer for orders. Hold left to drag a bottle, aim inside the rim and hold right to pour. Release right, return the bottle to its ring and hold steady before releasing left. Drop the glass and its ticket on the same numbered pad. You can also drag the glass straight to a counter guest or to the screen edge to walk it out. |
| Cook and Chef | Prep the order | Study the target cut before it fades. Swipe across each missing ingredient in recipe order. Accuracy determines the result. |
| Cook | Work the grill | Pick a cut and a burner. Check temperature with **F**, flip once if prompted and choose **Finish** at the target. Start hot sides early. |
| Chef | Plate the order | Match the reference picture. Place the prepared main, requested side and finish. Check the table before releasing the tray. |
| Dishwasher | Wash dishes | Hold left to sponge or right to scour. Move off dark spots and back for another pass. Release both buttons to rinse. Rewash any marks left behind. |
| Dishwasher | Wash a rack | Wash tableware one piece at a time. Carry the clean stack to the pass and drag each piece into its matching rack. |
| Bartender | Clear broken glass | Aim at the skull to see **Glass in Ice**. At the freestanding kitchen ice machine, get three buckets of hot water from the left tap to melt the ice. Bring three buckets of fresh ice from the right bin. See [the cleanup steps](design/BARTENDER.md#ice-and-bottle-care). |
| Dishwasher | Sort waste | Sort the items at the can. Pick up the tied bag and choose **Take out trash** at an exterior door. |
| Dishwasher | Mop a spill | Bring the mop bucket from the cleaning station, cover every wet patch and return the bucket. |
| Dishwasher | Service equipment | Fit the replacement part, drag the pointer into the green sector and release. Clean the washer filter when the warning appears. |
| Manager | Lineup drill | Match the radio request to the coworker who can handle it. Use Call for help on a live ticket to ask for cover. |
| Manager | Direct the rush | Select the three most urgent stations in order of time left. |

**Lineup drill** scores the Manager’s choice. Use **Call for help** on an actual ticket to request cover. Making a purchase or signing for a property uses the restaurant and financing controls directly.

**Review your work.** Live work contributes to your personal shift report. At clock-out check **Your task quality**, the number of scored steps and reviews from guests you helped. The report excludes idle time and other employees’ actions from your average. Practice gives immediate grades.

**Tray test.** Take a loaded tray with two or more items to the table. Press **E** and drag the first item to a guest. Click **Save and leave** to return to the floor with the remaining items. Approach the party again and verify that the first handoff is still recorded. Hand out the last item and check that it submits automatically. The final result has its own **Continue** button. Repeat a drink handoff to a wrong seat. Check whether the guest passes it on or rejects it. Verify a rejection leaves the glass on the tray.

## Draft a starting build

Each duty offers three paths. Dotted green outlines mark a path’s two recommended stats and one recommended skill. Every role uses [the same five stats](#how-the-five-stats-help), each starting at 5. All five stat points and the one skill point stay available until you spend them.

In each pair, the first stat is **linked** to the path. Learning a perk in that path makes your investment in the linked stat especially valuable on matching jobs. The second is another useful choice. Fundamentals has its own link for each role.

| Duty | Fundamentals stat | First path | Second path | Third path |
| --- | --- | --- | --- | --- |
| Host / Busser | Luck | **Doorcraft** · Charisma / Intellect<br>Welcome guests and find the right table for each group. | **Dining Room** · Stamina / Dexterity<br>Clear and reset tables so the next group can sit down sooner. | **Service Support** · Luck / Charisma<br>Help the floor team handle long waits and impatient guests. |
| Server | Luck | **Drinks** · Dexterity / Intellect<br>Keep track of drink orders and pour the right drink for each guest. | **Menu Fluency** · Intellect / Charisma<br>Know the menu and help guests find a meal they’ll enjoy. | **Service Recovery** · Charisma / Luck<br>Spot unhappy guests and smooth things over when an order goes wrong. |
| Cook | Intellect | **Station Timing** · Dexterity / Luck<br>Juggle several pans and pull each dish off the heat at the right time. | **Mise en Place** · Intellect / Dexterity<br>Get ingredients ready in the right order so the line can keep moving. | **Rush Tempo** · Stamina / Dexterity<br>Keep turning out good food when orders come in faster than usual. |
| Dishwasher | Luck | **Rack Flow** · Stamina / Dexterity<br>Keep clean plates coming when the dirty dishes pile up. | **Chemistry** · Dexterity / Intellect<br>Take care of stubborn messes, from stained plates to spills. | **Reliability** · Luck / Stamina<br>Keep the dish station running when equipment breaks or work backs up. |
| Chef | Intellect | **Cuisine** · Dexterity / Intellect<br>Keep dishes consistent from prep to the final check at the counter. | **Expo** · Intellect / Luck<br>Coordinate orders so the whole table gets its food together. | **Kitchen Leadership** · Charisma / Stamina<br>Guide the cooks through a rush and help the team recover from mistakes. |
| Manager | Intellect | **Flow Control** · Intellect / Charisma<br>Keep service moving by sending help to the busiest stations. | **People Ops** · Charisma / Stamina<br>Help teammates work together and take over when someone needs a break. | **Compliance** · Luck / Intellect<br>Stay calm during incidents and keep the crew on top of safety checks. |
| Bartender | Charisma | **Mixology** · Dexterity / Intellect<br>Measure each ingredient and finish the glass. | **Frozen Drinks** · Intellect / Dexterity<br>Balance ice and blend time. | **Bar Stock** · Stamina / Intellect<br>Replenish the well between rounds. |

The [training screen](../apps/client-godot/scripts/training.gd) keeps your manual choices if you select the same path again. Choosing a different path clears both allocations. You can work any duty later. Only the restaurant’s titleholder can borrow or build.

1. **Stats** explains each stat’s benefit and which other roles rely on it. Point to a stat or focus it with the keyboard. Use **+** to spend a point and **−** to take it back. A stat can reach 10. **Reset** refunds this page’s stat points and keeps your skill choice. See [a Dishwasher who chose Stamina and Dexterity](../artwork/review/career-dish-example.png).
2. **Skills** starts with no selection. Choose one of four rows to spend the point on a starting passive. Pick a different row to move the point. **Reset** refunds the skill point and keeps your stats. **Other roles** lets you browse other duties without spending anything. The skill you select determines your initial class. Your stat allocation stays intact.
3. Choose a phone or tablet. Use the free **Brick 5** if you want to keep your starting cash for a ride and a home. **Create & play** saves your build and charges once for the selected device. Your next stop is the walkable car lot.

### How the five stats help

All seven roles use the same stats. Your stats stay with you when you switch jobs. If you plan to cover another station, look for a stat both jobs rely on.

| Stat | What it helps with | Where it helps most |
| --- | --- | --- |
| Stamina | +5% maximum Physical Health per point above 5. Helps with physically demanding tasks. | Dishwasher, Cook and Host / Busser |
| Intellect | +5% maximum Mental Health per point above 5. Helps with numbers, timing and planning. | Chef, Manager and Server |
| Dexterity | +3% movement speed per point above 5, up to +30%. Helps with precision and finesse. | Cook and Dishwasher |
| Charisma | 2% off eligible personal purchases per point above 5, up to 20%. Helps with guests and coworkers. | Host / Busser, Manager and Server |
| Luck | A chance to halve the penalty for a minigame mistake | Every role, both on shift and in practice |

**Choose how you want to play.** On the dish station, try Rack Flow to keep clean plates moving, Chemistry to tackle stubborn messes, or Reliability to keep the station running through breakdowns. If you also want to cook, Dexterity helps at both stations. Choose Deep Scrub to clean a wider strip with each pass of the sponge, or Pan Sense under Cook if you'd prefer an early warning while food browns.

**Build on a skill.** Start with Steady Pour and complete five drink orders for 100 Server XP. Learn Steady Pour · Practice to increase your release tolerance from 40 to 80 ms. Earn another point in any job to unlock Steady Pour · Mastery or continue along the path.

## Choose a car and gear

**Take the used bike** to keep $5,000 of a fresh account’s balance for gear or a restaurant down payment. Cycling costs 15 Physical Health at the start of each shift. The bike has no upkeep or commute XP bonus. You can buy a car later at Motor Row.

**Compare six offers.** The [starter lineup](../apps/server/src/starting-car.ts) includes both budget cars, two midrange cars and two premium cars. Your offers survive a reload. Inspect the vehicle, then compare the cash remaining for housing with the monthly payment under each option. These are base prices before discounts.

| Car | Price | Age | Monthly upkeep | First-hour XP |
| --- | --- | --- | --- | --- |
| Canto - Pip | $400 | 25 yr | $43.75 | +3% |
| Bracken - Jetty | $500 | 19 yr | $28.15 | +6% |
| Bracken - Ridgeline | $640 | 14 yr | $17.90 | +8% |
| Fairweather - Stardust | $800 | 11 yr | $12.95 | +8% |
| Canto - Volta | $970 | 9 yr | $10.15 | +9% |
| Fairweather - Redline | $1,350 | 8 yr | $8.90 | +9% |
| Kiri - Nighthawk | $1,650 | 7 yr | $7.75 | +9% |
| Kiri - Switchback | $1,950 | 6 yr | $6.70 | +8% |
| Vela - Riviera | $2,300 | 5 yr | $5.75 | +9% |
| Vela - Meridian | $3,000 | 4 yr | $4.90 | +10% |
| Altair - Vesper | $6,500 | 2 yr | $3.50 | +10% |
| Altair - Zenith | $10,500 | New | $2.50 | +11% |

**Compare cash purchases at base prices.** The first character has $4,600 left with the Pip or $4,500 with the Jetty. An additional character needs $1,500 to cover the fee and Jetty. The wagon saves $15.60 a month. After seven full months, purchase plus upkeep comes to $706.25 for the city car and $697.05 for the wagon.

**Upkeep.** Age measures condition at purchase. A car aged *y* years costs `$2.50 + $0.40 × y + $0.05 × y²` each month. Use the quoted rate for the life of the purchase, including earlier purchases on their original terms. At month-end, prorate each car’s bill for time owned, including time parked. Collisions with traffic, pedestrians and fixed objects can increase upkeep until repaired. A loan has a separate payment even while the car is parked.

**Commute XP.** Your first clock-in locks in the selected car’s displayed percentage for one hour. It applies to ordinary personal ticket XP. The server carries fractions between tasks and adds the rested bonus separately. Reconnecting, switching duties or selecting a different car leaves this hour’s rate and end time unchanged.

**Fleet deliveries.** Dispatch the restaurant’s active fleet vehicle. Function determines eligible routes and travel time. The restaurant collects the full quote when the vehicle returns. Personal cars earn commute XP only.

### Personal equipment

**Work gear.** The [catalog](../packages/game-data/core/role-equipment.json) contains six regular personal items, 39 base restaurant supplies, 32 limited personal editions and eight Epic house tools. Check your [equipped slots](../artwork/review/career-gear-slots.png) for the duty you plan to work. Save a shirt, pen, shoes and emblem per duty. Ordinary notes share a slot with the shirt or pen where indicated. The house also lends one item. When covering a different job, you keep your outfit and the ticket’s [stat weights](#stat-weights-by-duty) determine how much it helps.

Gear bonuses stack in tenths. Green gear adds 0.3 to the named stat. Blue gear adds 0.4, 0.5 or 0.6. For example, the Balanced Service Pen raises Intellect from 6 to 6.3 while equipped. Borrowed tools apply only to the tasks listed on the item. A High Tide Sprayer helps you wash dishes even when clocked in as a Server. Putting clean dishes away gets no sprayer bonus.

### Shift loot

**Guaranteed discount.** Perform one scored step as an employee, including cover. A player’s missed attempt counts. An abandoned pan or automatic burn alone does not qualify. Practice, rehearsals, guests and idle clock-ins do not qualify. Each qualifying shift gives one [random shop discount](../artwork/review/career-recap.png) on an eligible item for the first duty worked. Green costs 35% less and blue costs 25% less. This offer is independent of the hourly rolls.

**Hourly opportunities.** Count the worker’s actual time on duty across visits to the same shift. Ignore breaks. Grant one additional [purchase option](../artwork/review/career-loot.png) per full hour. Allow one minute of leeway only at scheduled close so the crew can connect as the owner opens. A worker who leaves after 30 minutes and returns for 90 minutes gets three offers in all. A player who works only half an hour gets the guaranteed discount.

**Performance.** If at least half your steps were on Server duty, each full **$1 in tips** earns one point in the first hour, up to 100. After an hour, use average tips per hour, including partial hours. For example, $135 in 90 minutes scores 90. Other jobs use average step quality, rounded down and including misses. Clock-out or settlement locks the offer. Later tips still reach your wallet.

One whole point over 85 gives one percentage point of Epic probability. Each whole point over 95 also gives one percentage point of Legendary probability. A single 0–99 roll allocates orange, then purple, then blue. These outcomes are mutually exclusive. Each hourly blue is 25% off. Green never appears in an hourly slot.

**Target a collection.** Your first qualifying duty determines which personal Epic pieces and Legendary shoes can appear in [hourly offers](../artwork/review/career-gear-set-loot.png). Manager draws from two collections. Each other duty has one. If every item of that rarity for the duty is at the 999-copy limit, the offer can draw from another collection. You can wear the reward on any duty from level 1.

| Performance score | Blue · Rare | Purple · Epic | Orange · Legendary |
| ---: | ---: | ---: | ---: |
| 85 or less | 100% | 0% | 0% |
| 90 | 95% | 5% | 0% |
| 95 | 90% | 10% | 0% |
| 98 | 84% | 13% | 3% |
| 100 | 80% | 15% | 5% |

**Who gets the tip.** The first employee to finish the greeting keeps that party’s tip, even if another employee takes the order, runs the food or settles the check. Merely selecting **Greet** gives no credit. NPC greetings stay with the NPC. Walkouts and the guest’s own account pay no player gratuity. Joined tables share one receipt.

**Table visits.** Each different employee who serves or checks on the guests at their table costs 1 satisfaction and 1 point of service evidence on first contact. Their return trips cost nothing. Seating at the host stand, pouring at the bar and loading at the pass are free of that penalty. A handoff can still be worth it when guests are waiting.

**Manager check-in.** After the drink order, approach the table and choose **Manager check-in** directly. Anyone except the tip recipient can do it, including someone who already helped. Once per party, this adds 5 satisfaction up to 100 and 5 points of service evidence. An ordinary **Check** reads the table and can answer a request. It leaves the check-in available.

**Tip amount.** Use the actual delivered bill for a menu-book visit. For a standard NPC party, the check in cents is party size × (1,700 + 11 × regional demand + menu price adjustment) plus successfully sold extras. Challenge fees are excluded. The percentage is five times (0.75 × service stars + 0.25 × food stars − 1), rounded to a whole number and bounded to 0–20%. Friends tip 30%. For two guests at demand 86, no price adjustment, an $8 extra and four stars each for food and service, the $60.92 check pays a $9.14 tip. Collect confirmed tips with hourly wages at clock-out. Later tips go straight to the account.

**Buy, pass or wait.** Decide independently on each offer. Buying charges the shared wallet and grants one item to this character. Passing costs nothing. Close the window to return via [Shift loot at home](../artwork/review/career-loot-home.png) until the next qualifying shift replaces the set. [Duplicates](../artwork/review/career-loot-spare.png) cost monthly upkeep per copy, even in storage. Equipping a spare cannot stack bonuses. The regular shop still enforces its ordinary stock limits. The underlying inventory supports 999 copies per item.

**Persistence.** Key each quote by shift, character and hour, with zero for the guaranteed discount. A logout or clock-out reveals the offers. A dropped connection defers delivery until a later clock-out or settlement. Resetting a career clears open offers. Read `lootOffers` in bootstrap. Send `POST /v1/character/loot` with `{id,action}` of `buy` or `pass`. A repeated decision returns the latest inventory and pending offers without a second debit. A conflicting decision or another character’s offer fails. Insufficient cash leaves the offer open.

### Notes and POS

Press **N** while clocked in at a restaurant. Left-click the paper to type or right-drag to draw. Closing the pad saves text and drawings to that character on the server. If another device changed them, reopen the pad to reconcile the pages. While a text field has focus, **N** types a letter. Press **Esc** to finish editing a note, then **N** or **Esc** to close the pad. Service keeps running while you write. Taking notes leaves the order untouched.

**Answer at the stand.** Some arriving guests ask a question before choosing a table. Pick a reply in 12 seconds with the mouse, keys 1–3, or the arrow keys and **E**. A helpful answer adds 4 to your menu placement modifier. A wrong answer costs 3 and shows a better reply. Letting the timer expire is neutral. Reopening the same ticket keeps its original deadline.

**Find a table.** Match the table color to the server’s name on the floor plan. The host stand marks **Empty**, **Sat**, **Blocked** and **Wipe** separately from the section colors. A dashed line joins tables seating the same party. For **T4 + T7**, either **4** or **7** works as the table number. As Host, walk to a marked table to wipe its surface or chairs without a cover penalty. Claiming a wipe holds the table until you’re done.

**Move a party.** At the table, a particular guest may ask for clean seats or a spot farther from the door. Accept to lead the party to the suggested table, then hand out menus there. Accommodating the request adds 5 to the placement modifier. You can keep the original table. If another party takes the suggested spot, the original reservation stays yours.

If a coworker greets a party in your section, you get a private heads-up with their name and the table number. The greeter keeps the tip.

**Hold a table open.** Select a table on the map or in the list and choose **Block**. NPC hosts skip it until someone unblocks it or the shift ends. Players can still seat a party there. Blocking an occupied table leaves the current party and any escort already underway alone. The mark stays with that physical table after guests leave.

**Find an order.** A POS terminal is a freestanding kiosk occupying one floor cell. Look near the drinks station or host stand and face the screen from the front. The POS shows the same floor plan. Click a numbered table to see confirmed seats, items, changes and elapsed times. Clicking either table in a joined group shows the same orders. Check the table you selected if something appears to be missing. Only submitted items appear.

**Enter a course later.** Press **N** to write down the table, seats, items and changes yourself. Choose **Next guest** to hear the next request and **Finish listening** after the last one. The order is still unsent. At the kiosk or on an active handheld POS, select the table and **Enter order**. The POS uses your map selection. Fill in the seats from memory or your own notes, then choose **Send course**. The original deadline still applies. **Guest requests** opens pending decisions.

**Settle a tab.** At a fixed POS select the party and **Print check**. Take the current bill to the table or bar seat and choose **Present check**. With an active service tablet you can go straight to the guests. Listen to the diner, choose the number of checks or mark the last seat in each group except the final one, then hand over paper or send a digital receipt. You can step away and another server can present the same bill. If the amount or seats change, print the corrected check first.

The owner can unlock **Service tablets** in the company computer’s Orders page. The $1,200 purchase includes the first month. Keeping the handheld service active costs $24 per month. Fixed terminals remain available when the plan expires. Enter orders and settle checks at the table. Open **Shift → Service tablet** anywhere on the floor to consult the plan and guest checks. Pending guest requests are available from the tablet or at the table.

**Correct a check.** Review the seat subtotals, shared charges and table total. Drag a marked line to another seat heading, or drop it on another open table and choose the seat. This moves the charge once and leaves the kitchen order intact. Reprint any affected checks. Correct charges before credits, discounts or payment. Prepaid guest meals stay with the account that authorized them.

**Serve an extra round.** Open the check, choose a seat and check ID before sending an alcoholic drink. Watch for the glass at the pickup rail. Each additional drink follows the seat on a split check. A discount lowers the restaurant’s receipts. Print a new check if the total changes. See [bar service](design/BARTENDER.md) for the pour, blender and return path.

### Company computer

Staff need an accessible office desk or manager console. Owners can open **Computer** in the restaurant studio even before installing one. Overview shows the business balance, service, upkeep, repair needs and estimated buyout. Crew, Calendar and Orders control rates, opening days, menu, supplies and the handheld plan. Bar manages bottles and extra drinks. Equipment and Deliveries handle repairs, upgrades and dispatch. Under **Music**, a manager with access or an owner can select a genre, the full mix or silence. Everyone in the restaurant follows the same station clock. Personal volume and mute stay local.

Owners can design a restaurant mark under **Logo**. Add up to 12 shapes, drag them into place, then adjust the size, angle and color of each layer. Select a covered shape in **Layers** and use **Raise** or **Lower** to change the order. Check the small preview and choose **Save logo**. The new mark appears when players open or refresh **Food**, including on shortcuts they already saved.

Owners can set a separate shared staff password in **Access** and grant purchasing, equipment or delivery permissions. Share that password privately. Staff must be on duty at the computer. Access expires after 20 minutes. Lock the computer when leaving and rotate the password to revoke access. See the [page guide](design/SHIFT_HANDOFF.md#company-computer).

**Advertising.** On a player-owned restaurant’s computer, open **Advertising**, drag the monthly slider, and review the charge and renewal before saving. The owner can change the budget. An on-duty Manager can view it after unlocking the computer and can edit with **Purchasing** access. A $500 monthly budget improves customer draw by 20%. A full dining room still has to turn its tables. See [how advertising is billed](ECONOMY.md#monthly-advertising).

#### Hire NPC staff

Open **Computer → Hiring**, select a position and choose an applicant. Owners can use the studio. On-duty managers can browse at an unlocked workstation and need **Access → Purchasing** to sign or dismiss anyone. Applicants refresh at midnight Eastern. A bartender position needs a working well with both sides accessible.

Check the applicant's skills and signing fee. The numbers in parentheses compare base skills with the current hire. Confirm **Hire** or **Replace** to pay once from the restaurant treasury. Common hires cost $100, Uncommon $300, Rare $750, Epic $1,800 and Legendary $4,200. Regular wages still apply. Select the position again to review its contract or **Dismiss** the employee. Replacing or dismissing someone ends their contract without a refund.

Each hire keeps a particular job, such as Cook 2. Changes during service take effect next shift. Players have priority for positions. With **NPC staff** enabled under **Crew**, hired employees cover their vacant positions and relief workers fill the rest. Switching NPC staff off preserves contracts.

Base skills range from 1 to 10. Higher **stamina** means longer stretches between breaks. Staff finish their task before resting. **Dexterity** speeds up tasks, **charisma** reduces penalties for mistakes and **intelligence** makes it easier to cover another job.

Two purple **Epic** hires working together with the same symbol each gain +2 to a skill. Sun improves stamina, Wave improves dexterity and Star improves charisma. A player taking one position can break the pair. Bonuses can raise a skill above 10.

**Legendary** talents work on their own.

| Talent | Bonus | Effect |
| --- | --- | --- |
| Marathon | +4 stamina | Breaks last 8 seconds instead of 15. |
| Quick hands | +4 dexterity | Tasks run 6% faster, except fixed restocking and ice work. |
| Grace under pressure | +4 charisma | Mistakes cost one fewer penalty point. |
| Adaptability | +4 intelligence | Keeps full level in other roles and gets first choice of unattended work. |

### Shop and world auction

Shop off the clock through the paper outside your home, a home computer, phone or tablet. Browse by slot, stat or role. Pocket items are in Accessories. Choose **Buy** and **Save gear** to finish shopping. Click the balance for monthly **Upkeep**, including stored items.

Press **I → Items** or **C → Inventory** to manage what you own, including during a shift. Hover over a tile for its effects, size or job requirements. A check mark shows an item in use. Select it to choose a job, equip, replace or remove gear, or queue one consumable. These changes save immediately. Use **C → Equipped** to see what your current job uses. Casual clothing is available to inspect here. Change it at a [wardrobe](#find-and-furnish-a-home).

**World auction.** Open it from the dashboard or **Shop** while off the clock. Every eight hours there are five lots of two copies each. One offers Epic gear. The others rotate through Royale, Glacier, Solstice and individual household fixtures. Rounds end at 05:00, 13:00 and 21:00 UTC. From character level 2, enter one sealed whole-dollar bid per account per lot. Gear opens at ten times its catalog price. Furniture opens at its list price. Drag the preview or use the arrows to inspect a design. Leave room in storage and enough in the wallet for each bid. Gear settles first. The same character can raise it. The two highest eligible bids win one copy each. Earlier bids win ties. The wallet stays available until settlement. Winners pay their bids and unfunded bids are skipped. Orange gear comes only from shift offers.

Use `GET /v1/character/world-shop` for the quote and `POST /v1/character/world-shop` with `{id,bidCents}` to bid. Resubmitting the same bid leaves it unchanged. Check with `node --test tests/world-shop.test.mjs` and a disposable `node tools/three/menu-fixture.mjs --gear --render` run.

### Meet the crew

Right-click a player on the floor or open [People](../artwork/review/career-social-people.png) and select them. [Examine](../artwork/review/career-social-examine.png) shows what they are wearing and borrowing. Select a piece and drag to rotate the [3D view](../artwork/review/career-social-piece.png). Personal storage and wallet balances stay private.

Use [Message](../artwork/review/career-social-chat.png) while both characters are present. Messages are private to those participants. Each viewer retains their latest 30 messages across conversations for the current shift. Each message can contain up to 240 characters. Closing the shift clears its history. Mute blocks messages in both directions between the two characters and persists across shifts. It leaves work and equipment inspections available.

### Limited editions

**Equip for the work you intend to do.** The tables show which duty earns each offer. Both bonuses follow the [actual task, including cover](../artwork/review/career-gear-cover.png), regardless of where you spent skill points. A Server wearing Hot Streak Sneakers gets +3 points on kitchen prep and +7 at the grill when both bonuses apply. A plate handling bonus can help with plating, delivery, clearing and washing.

**Spot a set.** See the [lineup](../artwork/review/career-rare-lineup.png) and [catalog](../artwork/review/career-rare-catalog.png). A personal shirt carries its own decorative pocket pen. Shoes and an emblem complete the personal trio. The owner or on-duty Manager buys the matching house tool through the [supply closet](../artwork/review/career-social-closet.png). A loan counts toward the pair while checked out. Returning it can break the pair. Two matching pieces show one cuff and all four show two. Two different pairs show a cuff from each set. On older saves, limited notebooks convert to shirts and limited pens convert to emblems. Ordinary pens remain separate.

**Epic sets.** Each purple piece adds 0.9 to one stat. Equip any two different pieces from the same set in the same outfit to activate both effects. A third or fourth piece adds its own stat bonus. The pair bonus applies once. [Check the set card](../artwork/review/career-gear-set.png) or [hover over the members](../artwork/review/career-gear-hover.png) to see which are equipped, owned or missing. Spares and pieces in another duty’s outfit never count toward the pair.

| Shift duty | Epic set | +3 points on | +2 points on |
| --- | --- | --- | --- |
| Manager | Rush Hour | The same steps during rushes | Staffing, ticket calls and handoffs |
| Manager | Carbon Copy | Accounts and payments | Payments |
| Server | The Regular | Taking orders | Drink service |
| Bartender | Nightcap | Drink service during a rush | Drink orders, pours and refills |
| Dishwasher | High Tide | Cleaning | Dishwashing |
| Chef | Tasting Flight | Plate handling | Plating |
| Cook | On the Line | Kitchen work | Prep and cooking |
| Host / Busser | Gilt Welcome | Guest service | Seating |

**Epic list prices and stats**

| Set | Shirt with pen | Shoes | Emblem | Restaurant tool |
| --- | --- | --- | --- | --- |
| Rush Hour | Rush Hour Shirt · Intellect · $36 | Rush Hour Wingtips · Stamina · $73 | Rush Hour Token · Luck · $32 | Rush Hour Radio · Charisma · $155 |
| Carbon Copy | Carbon Copy Shirt · Intellect · $54 | Carbon Copy Brogues · Charisma · $87 | Carbon Copy Seal · Luck · $44 | Carbon Calculator · Intellect · $134 |
| The Regular | Regular’s Shirt · Charisma · $24 | Regular’s Low Tops · Dexterity · $48 | Regular’s First Tip · Luck · $18 | Regular’s Drink Pad · Intellect · $74 |
| Nightcap | Nightcap Shirt · Charisma · $24 | Nightcap Low Tops · Stamina · $48 | Nightcap Pin · Intellect · $18 | Nightcap Corkscrew · Dexterity · $74 |
| High Tide | High Tide Shirt · Dexterity · $29 | High Tide Clogs · Stamina · $54 | High Tide Shell · Luck · $14 | High Tide Sprayer · Dexterity · $126 |
| Tasting Flight | Sampler’s Jacket · Intellect · $57 | Sampler’s Oxfords · Stamina · $91 | Sampler’s Medal · Charisma · $63 | Sampler’s Tweezers · Dexterity · $115 |
| On the Line | Line Cook’s Shirt · Dexterity · $45 | Line Cook’s High Tops · Stamina · $65 | Line Cook’s Matchbook · Luck · $26 | Line Cook’s Turner · Dexterity · $86 |
| Gilt Welcome | Gilt Welcome Shirt · Charisma · $38 | Gilt Welcome Slippers · Stamina · $57 | Gilt Welcome Charm · Luck · $30 | Gilt Seating Tablet · Charisma · $429 |

**Legendary items.** Each [orange item](../artwork/review/career-gear-legendary.png) works alone. Equip it for +1.2 in its listed stat and the two effects below.

| Shift duty | Legendary shoes | Stat | +4 points or recovery | +3 points on |
| --- | --- | --- | --- | --- |
| Manager | Lucky Laces · $142 | Luck | Recover up to 4 points for mistakes on those steps | Staffing, ticket calls and handoffs |
| Manager | Founder's Oxfords · $185 | Intellect | Payments | Accounts and payments |
| Server | Orbit Shoes · $49 | Dexterity | Drink service | Guest service |
| Bartender | Aurora Shoes · $49 | Dexterity | Recover up to 4 points for mistakes in drink service | Drink orders, pours and refills |
| Dishwasher | Turbine Shoes · $123 | Dexterity | Cleaning | Plate handling |
| Chef | Lucky Penny Loafers · $164 | Luck | Plating | Plate handling |
| Cook | Hot Streak Sneakers · $27 | Luck | Grilling | Kitchen work |
| Host / Busser | Cloudstep Shoes · $65 | Stamina | Recover up to 4 points on late seating and table resets | Seating and table resets |

**Stacking.** Each effect checks its own condition. Two pairs can work together. The [server](../apps/server/src/gear-stats.ts) caps the combined score bonus at **+8 points per action**. Stat bonuses apply separately. Recovery can only restore the part of the loss that remains after skill effects. A late step or a miss still counts in the guest’s experience.

Use the exact `id` for ownership, models and thumbnails. The `artId` field names the fallback family. [Compile the catalog](../apps/server/src/work-gear.ts) before filtering it. Skip unowned `lootOnly` entries in normal shops and reject all direct purchase attempts there and in character drafts. The [inventory service](../apps/server/src/inventory-service.ts) charges the offered price once and keeps list-price upkeep. Read `edition.members` for the list and `edition.equippedByRole` for each outfit’s count. Use `edition.activeByRole` for activation. Read `edition` on a completed step for the actual score bonus.

**Supply closet.** Open **Closet** on shift. The owner or on-duty Manager buys each copy with restaurant funds. NPC houses initially stock ordinary loanable equipment. Epic tools require a house purchase. Player houses start empty. Choose a role, check stock and select **Equip** to borrow one item alongside your personal gear. Each copy has one holder. Borrowing another item returns the first. Return it manually or clock out. A borrowed consumable is spent on one matching action. The venue pays monthly prorated upkeep for stock, including borrowed tools. The worker pays none of it.

**Personal consumables.** Using a consumable moves the selected quantity from inventory into a queue for that duty. Each accepted matching action spends one use, oldest first. Wrong-duty actions, rejected inputs and repeated command IDs leave the queue unchanged.

**Worn items.** Clothing, belts, earrings, nose rings, bracelets, socks, cologne and hand care use dedicated slots. Equipping a new piece in the same slot replaces the old one. The basic outfit is free. Choose a $65 spill-resistant shirt for +0.3 Charisma and lower upkeep, or $78 cargo pants for +0.5 Stamina. Clothing colors are cosmetic.

**Misc.** Click any **+** on the 4 × 3 grid to see which pocket items fit over that square. Choose a tile to place it, or choose **Show all** to cancel. You can also drag a tile onto the grid, choose **Auto-fit** for the first opening or drag a carried item to rearrange it. Right-click or drag it off the grid to remove its bonus and return it to storage. If the whole item won't fit, it stays where it was. The [catalog](../apps/server/src/style-shop.ts) defines the bonuses.

| Item | Price | Width × height | Stat bonus while carried |
| --- | --- | --- | --- |
| Pocket crosswords | $22 | 1 × 2 | +0.4 Intellect |
| Service towel | $30 | 2 × 2 | +0.6 Dexterity |
| Pocket notebook | $42 | 2 × 2 | +0.6 Intellect |
| Lucky coin | $16 | 1 × 1 | +0.3 Luck |
| Pocket watch | $54 | 2 × 1 | +0.5 Intellect |

The towel and notebook fill two rows side by side. The watch fits on the last row, but the crosswords need two cells vertically. The pocket watch boosts Intellect. Set a shared alarm with the kitchen’s egg timer.

**Monthly bill.** At New York midnight on the first of each month, settle the previous month once. The wallet covers every personal item, including spares in storage. The monthly rate is 2% of list price for gear, clothes and accessories, 1% for the denim shirt and the agreed rate for each car. A $9 pen costs 18¢ for a full month or 9¢ for half a month. Use and storage cost the same.

**Proration.** For each item ID, add up the milliseconds each copy was owned during the month. Multiply this total by the monthly rate, divide by the actual month length in milliseconds and round once to cents. A consumed unit stops accruing when spent. An item acquired at midnight belongs to the new month. The [ownership tests](../tests/personal-proration.test.mjs) cover daylight saving changes and partial stacks. Earlier wardrobes and cars lacking a purchase time count as opening stock.

**Receipts.** Settle skipped months in order. Record the items, amount due, amount paid, shortfall and closing wallet. Collect only available cash and let the unpaid balance expire. Keep the restaurant treasury separate.

**Wallet test.** Start with $6,000 in the shared account. Create another character for $1,000. With base Charisma, buy the Pip for cash, a $9 Server pen, the $95 overshirt and the $30 towel at the start of the month. Expect $4,466 left and $46.43 in monthly charges. Unequip the towel and keep it stored through the first close. With no other transactions the wallet is $4,419.57. Restart twice that day. Both the receipt and balance must stay unchanged.

## Character growth

Open **Skills** or **C → Profession** to see all seven jobs on one map. Each colored sector has four paths. The center plate tracks your overall level. Select a job name to zoom to it and see its activities and XP. Drag to pan across jobs and scroll to zoom around the pointer. Click a skill to trace its prerequisites. Use **Fit all** or **Home** to see the whole map again.

Search by job, skill, branch, stat or effect. **Available** highlights skills whose prerequisites you have met. Choose a result to focus it. **Escape** closes search and restores your view. With the map focused, use the arrow keys to move between skills and **Enter** to zoom in.

Begin with a double-ringed starting skill on any path. Each line marks a required step. Small Practice nodes open the next technique and a side path to Mastery. A lightning bolt grants an ability and the plus signs give extra uses. Smaller stat bonuses can lead to powerful shared passives. For example, **Zen** prevents physical and mental damage and reduces movement speed by 10%. **My bonuses** totals the shared effects.

Select a skill to trace the path to it. For a locked skill, use **Go to** to select the first step you still need. Choose **Learn skill** to buy an available skill for one point. Each skill can be learned once. Your level increases when the server accepts the purchase, even if you close the panel before the receipt arrives.

Each rank from an older save counts as one learned skill. Your existing effects, saved XP and banked points carry over. If an older character has a skill whose path is incomplete, fill in the missing steps before buying a skill beyond it. Role level still controls equipment. [Progression tests](../tests/starter-ranks.test.mjs) cover save upgrades and a single character learning every skill.

| State | Rule |
| --- | --- |
| Class XP | [The action map](../apps/server/src/mastery.ts) groups activities by job. All four groups in a job contribute to one XP bar. For example, 80 Server XP from drink orders and 20 from a food order earn a point together. |
| Credit | Finish a human ticket at a table for 20 class XP. House work gives 10. Partial steps, NPC actions, duplicate requests and deferred tickets give zero. The completing player earns the XP. |
| Skill points | Every 100 class XP or 1,000 personal XP grants one point. Surplus XP carries forward. The starter point buys one starting passive and grants zero XP. |
| Specialize | Choose one of the four starting passives in a job. Every job remains available. The tree has 196 techniques with Practice and Mastery, 12 abilities with two extra uses each and 70 [shared passives](../apps/server/src/web-talents.ts). |
| Class label | The role with most skill points invested wins. A tie for the lead gives All-rounder. Within the winning role a unique leading specialization supplies the subtitle. Fundamentals have no subtitle. Changing duty never changes the label by itself. |
| Live XP | Each completed live ticket also gives ordinary XP of at least 8, normally rounded quality divided by four, plus defense bonuses. The task's role levels every 500 XP to 50. The [clock-in bonus](#clock-in-bonus) adds personal XP. |
| Character level | Every learned skill adds one level. The starter counts once. Banking points leaves your level unchanged. One character can learn all 694 skills. |
| Personal pay | Clocked time at the posted hourly rate plus confirmed tips and bar commission. Payments that settle after clock-out go directly to the shared wallet. [Daily service bonuses](ECONOMY.md#daily-service-bonus) settle separately. Item upkeep settles at month-end. |

### Clock-in bonus

Choose your [job at clock-in](../artwork/review/career-stock-duty.png). Finish its tasks for 10% extra character XP. Your current duty determines the bonus, even if your class or original hire was different. Cover another job to earn regular XP there. Fractional XP carries across shifts. Two matching tasks worth 18 and 12 base XP earn one bonus XP on the first and two on the second.

Both **Prep ahead** activities count as Cook work. Each accepted batch gives character XP equal to quality divided by ten, rounded, plus the matching bonus. A perfect batch pays 11 character XP to a Cook or 10 to a covering Server. Both earn 10 Mise en Place XP. Batches leave role XP, rested XP, commute earnings and pay unchanged.

### Rested XP

Pass one full exercise in **Training** to refill your character’s rested XP to 1,000. A role station drill is one exercise. For a multi-step menu drill, pass each step in order during one visit to Training. Retry a missed step as needed. A single pour of plain soda counts as a complete exercise. Practicing only the last pour of a cocktail does not.

The first success uses that character’s refill for the shift, even if the balance is already full. You can keep practicing. Unused rested XP carries into later shifts. If you start the next shift with 350 left, a successful exercise adds 650. Changing roles, reconnecting or repeating a drill cannot give another refill in the same shift.

**Live tickets.** Each base character XP you earn uses one rested XP and gives you one extra character XP, until the balance runs out. The [server](../apps/server/src/rested-xp.ts) matches `min(remaining, max(8, round(score / 4)))`. Add duty, defense, commute and dining bonuses separately. Rested XP leaves pay, role XP and class XP unchanged. All personal XP still counts toward skill points. Drills grant no immediate XP, money or loot.

**Example.** A matching ticket scored at 80 gives 20 base XP. A 10% commute and the 10% duty bonus add two each. With at least 20 rested XP you receive 44 character XP. With seven rested XP you receive 31 and empty the reserve. The next matching ticket at that score gives 24 while the commute bonus lasts.

### Dining XP

Order and pay for a main at another restaurant. Settling your meal grants 5% extra personal XP for an hour. At $25 of eligible spend the rate rises to 10%, and at $40 it reaches 15%. Only your own delivered, paid, unrefunded items count. The server excludes businesses owned by or employing any character on your account. Dining bonuses do not stack. A smaller bonus cannot extend a stronger one. See [the payout rules](../apps/server/src/dining-xp.ts).

### What the starting skills do

For implementation, match the three path columns to the [primary stats table](#draft-a-starting-build). Fundamentals is always an alternative to the highlighted skill. For the scoring formulas below, each learned step of a technique counts as one rank, up to three with Practice and Mastery. The effect applies to that duty’s tickets, including when a teammate covers them. A cue gives information while the player is busy elsewhere. It leaves the ticket deadline unchanged.

| Duty | Fundamentals | First path | Second path | Third path |
| --- | --- | --- | --- | --- |
| Host / Busser | Door Book · soften a miss | Warm Arrival · +2 on the first step | Table Graph · +2 on the final step | Room Scan · reduce the cover penalty by 3 |
| Server | Server Book · soften a miss | Steady Pour · ±40 ms more tolerance | Menu Map · +1 per correct step | Read the Table · spot calls up to 20 seconds sooner |
| Cook | Cook's Mise · +2 on the first step | Pan Sense · sense browning and get up to 6 seconds of ticket warning | Sharp Start · +1 per correct step | Call Back · +2 on the final step |
| Dishwasher | Pit Safety · soften a miss | Intake Order · +2 on the first step | Deep Scrub · +8 px sponge radius and +12 cleaning power | Safe Hands · +2 on the final step |
| Chef | Chef's Book · restore up to 2 on a miss | Spec Memory · +1 per correct step | Ticket Watch · up to 6 seconds of ticket warning | Line Check · reduce the cover penalty by 3 |
| Manager | Manager's Notebook · +2 on the first step | Preflight · +1 per correct step | Five-Minute Huddle · reduce the cover penalty by 3 | HACCP Eyes · soften a miss |
| Bartender | Bar Basics · 10% chance to halve a drink penalty | Measured Pour · ±40 ms pour tolerance | Smooth Blend · ±110 ms blend tolerance | Stock the Well · 10% less Physical cost for restocking |

**Soften a miss** restores up to two lost points and adds 10 percentage points per rank to the chance of halving the penalty. The worker still records a miss. See [scoring and earned skill points](#character-growth) for the order of operations.

### Stat weights by duty

Use the weights for the job you’re doing, even when you’re covering for a coworker.

| Duty | Stamina | Intellect | Dexterity | Charisma | Luck |
| --- | ---: | ---: | ---: | ---: | ---: |
| Host / Busser | 20% | 20% | 15% | 30% | 15% |
| Server | 10% | 25% | 20% | 25% | 20% |
| Cook | 20% | 20% | 30% | 10% | 20% |
| Dishwasher | 30% | 15% | 25% | 10% | 20% |
| Chef | 10% | 30% | 20% | 20% | 20% |
| Manager | 10% | 25% | 15% | 30% | 20% |
| Bartender | 20% | 25% | 35% | 10% | 10% |

**Stat bonus.** For each stat, add the bonuses from your outfit, clothing, accessories, bag, matching borrowed tool and next applicable consumable to your permanent value. Compute `round(5 × sum(weight × (total stat − 5)) / sum(weight))` using the ticket’s weights. Round once, with exact halves toward positive infinity. A Server who spends one point in Intellect and four in Stamina starts at Intellect 6 and Stamina 9. The bonus of 3.25 rounds to +3. Equipping the Balanced Service Pen raises Intellect to 6.3 and the bonus to 3.625, which rounds to +4. Unequipping it returns Intellect to 6.

**Activity bonus.** Match the ticket’s activity to its activity group, including Fundamentals. Once the worker has learned any perk in that group, add `max(0, linked stat − 5)` to each live step on that group. Use `branch.statId` or `role.fundamentalStatId`. Use the permanent value before gear. The secondary recommendation contributes through the duty weights above. Starter passives and active perks both qualify. Apply this bonus once, regardless of perk count or ranks. With Dexterity 8 and Steady Pour, a worker gets +3 on Drinks work. Learning Floater leaves the bonus at +3. A different tree has its own eligibility check.

**Mistake protection.** Each permanent point of Luck above 5 and each safety rank for the task’s duty adds 10 percentage points to the chance of halving a minigame mistake penalty, up to 100%. With Luck 8 and two Dishwasher safety ranks, you get a 50% chance on dishes and 30% on a Server task with no Server safety ranks. The server rolls once per miss in practice and on shift.

Standard service steps start at 87. A correct step adds 8 in games other than [sponge cleaning](ACTIVITIES.md#clean-plates-and-spills). For plates and spills, elapsed time affects quality without a cutoff or separate late penalty. A miss costs points according to the [game's scoring rules](../apps/server/src/visual-tasks.ts). Add one per capstone rank and one per speed rank. Each stress rank restores up to two points lost to lateness. A starting passive leaves late penalties unchanged. Safety and recovery each offset two points of a negative game result per rank. Mitigation stops at the size of the penalty.

Add the combined stat bonus, [limited edition effects](#limited-editions), qualifying tree bonus and furniture support. Subtract any kitchen backlog penalty and the cost of covering another duty, `max(0,18 - handoff ranks - 3 × cross-training ranks)`. Outside timed meal courses, a late party step loses two points per full second up to 30. A meal has one shared wait assessment at delivery. House work outside the sponge games loses three per full five seconds up to 28. Apply skill mitigation and clamp to 5–100. See [training](../apps/server/src/training.ts), [gear stats](../apps/server/src/gear-stats.ts) and [phase scoring](../apps/server/src/live-service.ts).

## Choose which order to save

**Set the menu.** Open **Group up → Edit menu** as the owner or **Edit menu** as the working owner, Chef or Manager. Keep at least one main, side and drink. Pick from [210 recipes](menu/index.html) across 16 slots, including optional appetizers and desserts. **Allow double orders** lets a group order a pair of plates. Select **Save menu**. Existing tables keep their original choices and prices. Only new tables use the saved menu.

| Main | Base weight | First plate | Second plate | Extra supplies for two |
| --- | --- | --- | --- | --- |
| House burger | 70 | Base check | +$8 | $6.40 |
| Butter-basted steak | 22 | +$8 | +$8 | $12.80 |
| Onion steak duo | 8 | +$25 | +$25 | $40 |

| Drink | Base weight | Extra | Pour in order, ml | Base tolerance |
| --- | --- | --- | --- | --- |
| Plain soda | 55 | Included | Soda 300 | ±320 ms |
| Lime soda | 20 | $2 | Lime 50 → soda 300 | ±260 ms |
| Orange fizz | 14 | $4 | Orange 120 → vanilla 40 → soda 160 | ±230 ms |
| Berry cooler | 8 | $6 | Berry 60 → cranberry 80 → iced tea 100 | ±230 ms |
| Sunset cocktail | 3 | $12 | Rum 45 → pineapple 90 → grenadine 15 | ±145 ms |

**Build your menu.** A new owner starts with three mains and five drinks. Choose up to 18 distinct entrées and set a price and daily sales target for each. Recipes that use the same cut draw from the same stock. NPC kitchens offer 7–16 entrées according to their size and cuisine.

**Stock the fountain and bar gun.** Open **Soft drinks** in the menu editor. Rank 1–4 drink stations and bar wells have four lines each. Install a rank 5 or higher unit for ten. All units share one list, so a four-button gun serves the first four flavors of a ten-nozzle fountain. Water, juices and other single-pour cold drinks each take one line. Hot drinks and mixed recipes use separate equipment. Choose **Use in draft**, set charges under **Recipes & prices** and save. Until your first save, the house offers four starter pours. If a larger unit breaks, repair it before saving to restore the full selection.

**Set prices.** Start with Standard pricing and paired orders off. Value cuts the base check by $2 per guest and raises your weight in the regional draw by 15%. The crowd is finite. A 15% weight bonus does not guarantee 15% more guests. Premium adds $3. Ingredients cost the same across price bands. Compare **reach** (out of 100 prospective budgets), mean check and margin after ingredients. The forecast models one guest before service bonuses, wages, fixed expenses and failed tickets. A higher margin per guest can still leave empty tables.

**Read demand.** Each NPC considers affordable main and drink pairs. Multiply the two base weights and adjust for rating, local demand and the combined supplement. Better reviews favor upgrades. Opening parties can afford at least one pairing. Later prospects who cannot afford a full meal can try a rival. With paired orders enabled, 20% of eligible multi-person NPC tables draw a second plate when their budget and stock allow. Solo diners receive one plate. A visiting player chooses one item at a time. Their companions order their own meals. Special and tasting challenges require those dishes on the seated menu.

**Choose a workload.** Keep a burger and plain soda to serve small budgets in a rush. Limiting the menu to steak and cocktails asks the crew to do more for fewer potential customers. At Premium a duo and Sunset need $40 above the regular single check. Their $37 of upgrades use $29.60 in extra supplies. The saved IDs are `house` for the burger, `special` for butter-basted steak and `tasting` for the onion steak duo.

**Train a new hire.** During prep, service or a training-only shift, pair a dish and drink from the current menu and try any role. [Sit down](#play-or-return-a-ticket) first. Keep the same table across attempts. A successful drill can refill [rested XP](#rested-xp) for live work. Hourly wages continue. Drills award no tips, immediate XP, loot or skill points. Standing up, clocking out, disconnecting or entering close frees that table. Guests and workers off the clock cannot start drills.

| Dish | Heat at standard thickness and medium finish | Default side | Prep |
| --- | --- | --- | --- |
| House burger | 8:00 grill | Fries | Tomato |
| Butter-basted steak | 8:00 grill + 1:00 baste | Roasted potatoes | Tomato and basil |
| Grilled tomato appetizer | 4:00 grill to golden | None | Tomato |
| Onion steak | 7:00 grill + 1:00 baste + 1:30 finish onions | Seasonal vegetables | Onion, cheese and basil |

**Greet the table.** Select **Greet** when the party sits. Hover over the lines to see which make the guest smile. Choose two different lines to finish the greeting. The final reaction changes satisfaction by up to four points and carries into later service. Most parties are ready to order drinks immediately. Guests who want to read first take one to two minutes. Return for **Take Drink Order** when they put the menus down.

**Take the order.** The camera turns to each speaker. Their seat number and words appear over their head. If the restaurant has active service tablets, move the pointer down toward the tablet to bring it into view. Tap the map, choose a seat and enter its items. Move back up toward the speaker to look up. Use **Next guest** as people order. You can edit any seat, including earlier seats, until you send. Entrées and sides go together. Two diners can ask for the same entrée with different sides. House coffee comes hot unless the guest asks for cold. Listen for hot or cold with black tea and mint tea. A soda needs no temperature call.

**Switch to paper.** Press **N** to take out the notepad. Move the pointer down toward the page to write. Left-click to type or right-drag to sketch. Look back up or press **Esc** to finish typing. Press **N** to put the pad away. Your tablet draft survives the switch. You can also keep the pad up through the next guest. In restaurants without service tablets, [enter the course later](#notes-and-pos) at the kiosk.

**Review course** shows what you entered. Choose **Send course** after the last guest and check the confirmation for the destination. The entire course goes through together, even if the kitchen needs several trays. A rejected submission leaves the draft editable. **Re-enter at POS** discards a tablet draft. Only what you write yourself goes into [your notepad](#notes-and-pos).

**After work.** At clock-out, **Your task quality** shows your average across the displayed number of scored steps, rounded down. Taking four orders at one table can contribute four steps. Other duties count too. Idle time, untouched tables and coworkers’ actions are excluded. Reviews cover the crew’s work for guests you helped. **Last shift** at home also includes reviews posted after you left once the home screen refreshes. Practice continues to show individual grades.

**Make eye contact.** Hover over the guest’s face or words as they speak. The pointer becomes an eye and the badge above the words shows your service bonus. Listening for half the line earns about 5%, up to 10% for the whole line. Looking down at the tablet or paper immediately pauses the bonus. Look up at the speaker to start earning it again. You keep what you earned if you enter the order at the POS later. Listening to a repeat adds nothing.

**Ask again.** After the guest finishes speaking, click their face or **Ask again** to repeat the request. Each repeat costs 2 satisfaction. Your selections stay in place. Reopening a heard request skips the speech. If a guest jokes, click **Laugh** or press **Space** when the punchline lands. A repeat gives you neither another joke cue nor more time.

**Pour and serve.** Aim at a fountain nozzle or a button on the bar soda gun. Hover to check the flavor, hold to fill the glass, then pick a free numbered spot. You can pour before the order arrives. Use **Empty** to start over. Specialty drinks have their own mixing or brewing steps. Pick up a round or combine staged rounds on a tray. The drinks station carries small trays for four glasses or two plates. The pass carries large trays for eight glasses or four plates. Balance the tray and visit the tables in either order. Only delivered drinks earn credit. See [bartending](design/BARTENDER.md) for mixed drinks and alcohol.

**Hand out a tray.** You can look down at a carried tray. It stays level as you move your head. At the table, drag each item to its guest. If a guest passes a glass to the correct seat, that seat gets credit once. If the guest refuses it, try again from your tray. You have a minute from the first handoff to finish a split round without a split-delivery penalty. The original order clock keeps running. On a tray with several items, **Continue** lets you step away after the first handoff and return with the rest. The last item submits automatically. For a food ticket with a mistyped table number, you can go straight to the correct party. Trying the wrong table costs 5 satisfaction and redirects the tray. The check stays with the original party.

**Run the courses.** Serve drinks first. Check for an appetizer such as garden salad or grilled tomato. If ordered, deliver it before taking the main and side. Look for another drink with dinner, then check back after the first bites. Some guests order cake or a sundae and may want one last drink. Others go straight to the check. Their budget and the enabled menu limit the options.

**Watch each glass.** Choose **Check on guests & refills** when a glass is half full or lower. Take one order for all eligible guests at the table who want a refill. You’ll get a single seat if only one qualifies. Diners away from the table and alcoholic drinks are excluded from this refill check.

**Help another server.** After the opening drink order, any teammate except the tip recipient can choose **Manager check-in** at the table. This adds 5 satisfaction and 5 service points once per party. A routine refill check leaves that option available.

**Coordinate the kitchen.** Prep only missing ingredients. A pair of mains needs two grill tickets before plating. Match the reference picture to the prepared food and requested side, then load the finished dishes. The grilled tomato is a starter. When offered with the onion steak it is included in the $25 upgrade. Individual reorders get the steak alone.

**Meal pacing.** Start each clock at that course’s order. Aim for **8 minutes** for appetizers, **15** for mains and **6** for desserts. Delivery grace is 10% or one minute, whichever is longer. Watch the [pass](ACTIVITIES.md#the-table-and-the-plate) independently. Hot food starts losing quality after 12 seconds under the lamp. A diner can send a plate back once. A remake uses fresh stock and keeps the original order time.

**Order a recook.** At the heated pass choose **Recook**, then select the table, seat and item needing a replacement. An NPC prepares the remake. Collect it when ready and deliver it to the original seat. The original order clock and bill stay in place.

**Service targets.** Greet a seated table within two minutes. Return two minutes after drinks to take the food order. Aim for eight minutes from the appetizer order and 15 from the main order. Check back two minutes after the main lands. Answer new calls within two minutes. Watch for finished plates before clearing. Guests stay up to an hour. These targets apply throughout the day.

**Dining out.** Choose **Dine out** in your vehicle or **Visit as guest** on the map. An idle NPC restaurant resumes mid-service, with other tables at different stages when demand allows. Once your server reaches the table and asks for your order, use **M** or click the lowered menu. Turn the pages with **Previous**, **Next**, the arrow keys or the wheel over the left page. Choose a dish on the left and customize it on the right. Your server reads back the order and the book stays closed during service. Drag to look around and press **Home** to reset the view.

**Ordering time.** You have 90 seconds from your server’s arrival. The menu shows the last 15 seconds. A valid selection goes through automatically as time runs out. Without one, the house picks the cheapest affordable available option for the course and avoids alcohol. Companions order and pay separately.

**Getting the check.** Choose **Check** and **Ask for the check** at any ordering opportunity. During dinner, press **M** to request the check or call for a refill. Staff come back to the table to clear and collect payment. Once the bill is settled, you’re outside the restaurant on foot. Walk to your vehicle to choose another stop. [Service and payment rules](design/ALPHA-SERVICE.md#dining-visits).

**Call your server.** Click **Call server** or press **R** while seated. Use the pointer or keys **1–3** to wave, say “Excuse me” or ask for urgent help. The server has to reach you to acknowledge the request. You can withdraw the call.

**Eating and drinking.** Click the delivered plate to take a bite. A ring shows the 2.8-second wait until the next bite and how many remain. Starters and desserts have four portions, mains eight. Click the drink to sip. Three cold sips in six seconds cause brain freeze. Two hot sips in four seconds can burn your mouth during the first five minutes after delivery. Both interrupt drinking for ten seconds.

**Get up.** Press **F** to stand, walk with **WASD** and drag to look. Come back to your table and press **F** to sit down again. The original one-hour dining limit and your remaining portions carry over.

**Play or watch.** Buy a pool table, dartboard or pinball machine in the home or restaurant builder. Walk up and select it to play or watch. Choose eight-ball or nine-ball at a pool table. Multiplayer Pool resolves shots on the server and replays them for your opponent and spectators. Check the rules and any wager before joining a match. Leaving a live wager can forfeit your stake. Escape also stops watching.

**Cover another station.** With an empty queue, [Preview cover](../artwork/review/career-cover-offer.png) suggests one visible job that has waited at least four seconds. Spills and kitchen backups take priority. Previewing leaves the job available to others. Choose **Start cover** to try to claim it. The full **Cover** list remains available without waiting.

**Find your section.** Open **Sections** on the company computer to see the whole floor, including empty tables. The computer divides seats among the servers on duty and groups nearby tables. A manager or owner can select a server, click tables to reassign them, then choose **Save changes**. **Reset to auto** rebuilds the plan. A substitute inherits the same slot. If the number of staffed slots changes, the floor rebalances. Each shift starts fresh.

**Work the table.** At the host stand, check **Your tables** or hover over a table for its assigned server. A joined party follows the primary table. Seating reserves one turn and greeting another server’s table moves that turn to you. The stand records the planned assignment separately from the greeter. You can still help another section.

**Take a call.** Learn Read the Table to notice glances before a table waves. Any worker who spots the table can start the activity or cover. Walk up to a table, aim at it and press **E** to check, even when no request is visible. Reaching the table for a check or claiming a spotted request stops the two-minute wait. A check leaves the ticket open for the team. The order has its own intake, cooking, inspection and delivery. The original order can continue in parallel. Payment waits for the extra delivery.

**Visitor spending.** A guest orders from the same menu the crew cooks. The server charges only confirmed orders. A disconnected guest can rejoin their table while the shift and seat remain available. Leaving ends the visit and refunds undelivered lines. Scoring is automatic. The separate paid challenge panel is retained for old simulation fixtures.

### Cook several orders at once

**Choose a cut.** Press **E** at the range. Pull an order, select a pre-sliced or hand-cut portion in the drawer and choose a free burner. A medium butter-basted steak sears in 8:00 at 0%, about 7:02 at −12% or 8:58 at +12%. Basting takes another minute.

**Share the drawer.** Both cooks see the same counts. A selection uses nothing until the pan starts. If a teammate takes the last piece at that thickness, pick another, prepare a spare whole cut or ask the Chef to restock. Each live meat ticket takes one piece, using the earliest expiry at your chosen thickness first. Switching pans, basting and cooking the tomato course use no extra pieces. Practice uses standard medium cuts and leaves kitchen stock alone.

**Try it in Training.** Start a pan on your private range, even if the entire kitchen is busy. Focus it to compare the color and grill marks with **Target finish**. The card shows the same 3D cut at the requested heat. Only crosshatched steaks need a quarter turn. Drag to a green dot or adjust with the arrow keys. Later stages call for three butter sweeps or a half turn to stir onions. [Practice burners](ACTIVITIES.md#practice-on-several-burners) keep cooking independently. Returning to the menu clears the practice pans.

**Check the kitchen.** Press **F** or click **Check Temp** at the pan for its internal temperature and flip readiness. Wait 10 seconds between readings. Flip once where requested. Extra flips reduce quality by 10% each. Use **Start side** on the reference card if the side needs cooking. Choose **Finish** near the requested temperature. A hot side must be ready before the final stage can leave the grill.

**Juggle pans.** One cook can use each grill at a time. Look for hot side batches on the holding rail behind the burners. Switch among the hot pans on that appliance even when all burners are full. **Step away** or Esc leaves pans cooking with their deadlines intact. Another worker can take over an unattended pan. A burn costs the step and can lose a paid sale. Used pans go to dish for hand scrubbing. Hold the right mouse button and scour back and forth across the dark patches. See [live searing](ACTIVITIES.md#read-kitchen-timing).

**Choose when to set a reminder.** Starting a pan leaves the timer alone. For a quick flip, watch the crust. If you plan to leave, budget for winding the timer and walking back. There is one dial for the crew, including during practice. Agree which dish needs it most.

**Wind the timer.** Hold **Egg timer** for about two seconds until the bar fills. Drag up to add time or down to shorten it. Release to start a countdown from one second to an hour. The crew sees the setter’s name and hears an alert when time is up. You still have to flip the food. The timer keeps running if you leave the grill or clock out. Only the setter, Manager or restaurant owner can press **Stop** while on duty. The countdown ends with the shift.

**Get a timer.** Working Premium and Iconic cooking surfaces include one. In other kitchens, the on-duty owner or Manager can buy the reusable [egg timer](ACTIVITIES.md#shared-egg-timer) in **Closet** for $59 from the restaurant account. Monthly upkeep is $1.18, prorated. It works for everyone without taking up an equipment slot. The $54 pocket watch in Misc only affects your score.

**Challenge deadline.** Plates and spills have no deadline, even on priced orders and visitor challenges. A priced order from $8 to under $18 is tier 1. At $18 and above it is tier 2. Use the base price to determine the tier. Other orders are tier 0. On tier 1–2 NPC orders start with 11 seconds per step. On a visitor challenge use 9, 7 or 5 for Light, Focused or Expert. Subtract 0.75 seconds per tier and allow at least 3.5 seconds. For a timed meat flip, add the standard time for that finish plus 12% to allow for the thickest possible cut. The deadline starts at claim. Price pressure never speeds up the meat. A late action counts as a miss. Each tier removes 15 browning units from the flip window or 15 ms from the pour window on each side. Precision challenges remove another 20 per intensity rank. Each Steady Pour rank restores 40 ms per side on pours.

**Example.** A visitor spends $19 on a Focused split. The Server has 6.25 seconds per step. Complete it with three correct, on-time steps averaging 76. The worker earns an extra $3.25 and 22 XP for defending. The house owes $9.60 in supplies and earns $12 on departure. Miss one step at that same mean and the house still owes $9.60, earns nothing extra and loses five points in the affected review dimension. The defense bonus and sale have separate conditions.

## Earn reviews and recover a table

For each completed party ticket, use its rounded mean score, number of failed visual steps and full seconds overdue at completion. Keep the largest of these losses.

| What happened | Evidence lost |
| --- | --- |
| Score below 70 | 2 per started five points short. Scores 65–69 lose 2, 60–64 lose 4. |
| Incorrect step | 3 per step marked unsuccessful. A softened miss still counts. |
| Late ticket outside meal service | 2 per full second overdue. Training can soften the action score penalty. The guest still waited. |

Multiply that loss by 1.5 for tier 1 or by 2 for tier 2. Round up and cap at 18 per ticket. On delivery use the worse of this result and the [course wait](design/SERVICE_RECOVERY.md#course-pacing) loss, which can reach 40. With no loss, 70–79 earns zero, 80–94 earns +1 and 95–100 earns +2. Ordinary praise stops at +4 per party in each dimension. Other bonuses and Manager remedies are separate. Neither payment nor a successful defense awards review points.

**Manager → Guest care.** Select a dissatisfied party during service before departure. The game identifies one affected dimension and shows what each offer would restore. Among dimensions with at least two net points lost, choose the largest gross loss, breaking ties by larger net loss and then alphabetically. A party can receive one remedy. **Apologize** restores up to 1 free, a **House credit** up to 3 for $12, or a **Partial comp** up to 6 for $30. Cap the recovery at half the net loss rounded down. Add the restored amount to satisfaction up to 100. Confirming charges the house once and reduces projected profit by the same amount. A changed preview or a cheaper option with the same benefit blocks the purchase.

**Worked table.** On a regular order at 64 with two failed steps and four seconds overdue, the three losses are 4, 6 and 8. Set the result to −8. If the table already had +3 in that dimension, its net loss is 5. Both paid remedies can restore only 2. The $12 credit leaves three points lost. The $30 comp is unavailable because the extra $18 would restore nothing more.

**Reset.** NPCs use the room's five starting values. For a player visit, average the completed ticket means for that party, divide by 20, clamp to 1–4.8 and round to hundredths. Use that value for all five starting dimensions. For each dimension with completed work, blend 70% of its mean action score divided by 20, clamped to 1–5, with 30% of the starting value. A visiting player never chooses a rating. Apply evidence to food, service, cleanliness, value and ambience at ten points per star. Bound each to 1–5 and round the mean to tenths. In focused service move the house rating 15% toward a lower review or 5% toward a higher one, rounded to hundredths. Each rush uses two thirds of that movement. From 4.00, a review of 3.0 yields 3.85. From the same start, 5.0 yields 4.05. See [the research, tuning and acceptance cases](design/SERVICE_RECOVERY.md).

## Working abilities

Choose an ability from the ticket preview before the first step. Each ability starts with one use per shift. Its two connected upgrades allow a second and third use. One ticket accepts one activation. The server rejects guest actions, another person's claim, mismatched activities, exhausted charges and challenged requests. Activating spends the charge and ordinarily reserves the work. Open the game explicitly to finish it. Drink Forgiveness defers the task instead. Leaving and rejoining never refills charges.

The six pairs below are active abilities. Bartender skills apply passively. Use the Server pair on a table’s regular drink ticket. Bar rounds must be finished at the well.

| Duty and primary | First path | Second path |
| --- | --- | --- |
| Server · Drinks | **Drink Forgiveness** moves an untouched drink order to the mains. Menu work can start now. The deferred task gives no false completion, XP or guest penalty. | **Floater** upgrades the table’s drinks. Finish the drinks and the visit for $4 extra per guest. |
| Host / Busser · Fundamentals | **Warm Welcome** adds 6 satisfaction on a completed arrival. | **Honest Wait** adds 25 patience, capped at 125. |
| Cook · Station Timing | **Steady Heat** removes up to 22 points from each miss on this ticket. | **Hot Pass** gives the next plate inspection 20 extra seconds. |
| Chef · Cuisine | **Final Touch** adds 5 satisfaction for the table. | **Signature Plate** adds $3 per guest once the party leaves. |
| Dishwasher · Rack Flow | **Deep Rinse** restores 5 sanitation, capped at 100. | **Water Saver** cuts shift costs by $20. |
| Manager · Flow Control | **Rally** adds 15 seconds to unclaimed house work. | **Read the Room** adds 3 satisfaction at each occupied table. |

## Keep the room clean

**Read the floor.** Click a dirty spot or press **Tab → Find cleanup jobs** to check for spills, dirty surfaces and broken equipment in view within 2.5 metres. Preview a job and start it when ready. The crew shares a single wipe per area. Every completed swipe removes only the marks under the sponge. Clear them all to restore the sanitation lost at that station. There is no timer. At close the cleaning bill removes 80% of the dirt still on each surface. The remainder carries over. Optional wipes never hold the crew in overtime. The restaurant's sanitation contributes to its share of the regional customer pool.

**Tables and chairs.** Clearing the meal removes the tableware and crumbs from the top. Resetting the table makes it available again. [Seats](../artwork/review/career-chairs.png) accumulate dirt separately by table. An occupied table is unavailable for wiping. A wipe in progress holds the table until completed or released. Choosing to seat another party first risks a complaint.

| Area | Activity that creates the next level of dirt |
| --- | --- |
| Prep counter | 28 batches of prep or portioning |
| Kitchen pass | 30 plating jobs |
| Drink station | 24 drink jobs |
| Grill | 24 cooked orders |
| Dish station | 14 loads |
| Host stand | 42 parties admitted |
| Dining floor | 76 guest visits or equivalent foot traffic. Every 32 grid cells walked adds one equivalent visit. |
| Chairs | 14 guests at that physical table across resets |

Each level costs two sanitation points, capped at six per area. The first level makes a wipe available. The second level can fail an inspection. No soil accumulates from merely waiting or from practice drills. The floor and shared workstations use aggregate wear. Chairs use the table's object ID, even if the table moves.

**Expectations.** Each ordinary diner and critic receives a private score from 0 to 100. A random draw accounts for 80 points and budget above the regional base meal contributes up to 20 more. The budget component reaches its cap at $48 of headroom. At seating, compare one saved attention roll to the rounded product of the chair penalty and `3 + 0.06 × score`. A diner with 50 standards has a 12%, 24% or 36% chance to notice crumbs at successive levels. One or more notices produce one complaint per table. Managers see it in Guest care. The group average adjusts remaining negative review evidence by up to 30% in either direction. Visitors playing against a rival keep performance-based reviews.

**Inspection.** Each booked hour of live service has a 65% chance of a visit. The server records the appointment or absence privately. The first draw excludes opening prep. The inspector records findings on arrival, then walks to as many as three areas over about 30 seconds. Problem areas take priority. Heavy surface soil counts immediately. Spills, equipment faults and waste tickets for overflowing bins of 24 units or more count after 30 seconds. Wiping during the visit helps the next guest but preserves the report.

**Cost.** The restaurant pays a furniture cleaning charge each shift. The base is $0.30 per cleaning workload point up to $150, independent of who wipes. Furniture footprint, wear and ease of cleaning affect the workload. Findings add 50%. A clean inspection with guests present cuts the charge by 25%. A clean, empty room keeps any prior adjustment. At settlement, a positive charge leaves each station with 20% of its previous dirt. For example, 28 prep uses leave 5.6. Restore only the sanitation points from thresholds cleared. Heavy buildup can survive the night. No relief, overtime or monthly upkeep is included. Hover over Service costs in Shift plan for the breakdown.

**Lost customers.** A failed inspection halves the restaurant's appeal for 24 real hours. Other venues can win a larger share of a finite pool. If every eligible restaurant is under warning, half the demand stays away on average. The warning survives the end of a shift. Another failure restarts the clock. Pass with customers present to clear it early. Live service checks the exact deadline. Unattended service samples the warning at the start of each local calendar day.

## Choosing a floor job as the owner

Buying a property makes you its owner. Keep your character’s profession and choose any open job under **Choose your duty**. The suggestion favors an uncovered station and considers your training. The title uses no extra seat and grants no skill tree, XP or settlement bonus. For example, an owner on Cook duty earns Cook XP for a grill ticket. A teammate on Manager duty can handle guest remedies. Only the titleholder can borrow against the restaurant, build or change its calendar.

**Returning players.** The [save upgrade](../apps/server/src/ownership.ts) transfers progress from the retired Owner job to Manager once. Fundamentals stay in Fundamentals. Hospitality becomes People Ops, Capital becomes Compliance and Expansion becomes Flow Control. Earned points from those trees become available to spend again. Check the suggested job before readying up. The restaurant, loan and titleholder stay the same.

## Friends and food critics

[Friends have a badge. Critics look like ordinary diners](../artwork/review/career-visitors.png). During live service the server rolls once per accepted NPC party. A critic has a fixed 2% chance. Friends start at 1% for each restaurant. Both eat a real meal and use stock and seats. Practice and visits by other players never draw either kind.

- **Food critic.** Keep the visit anonymous until the table leaves its review. The [Critic review notice](../artwork/review/career-guest-report.png) opens Room check with the original table number, stars, food score and rating change. Food counts for 60% of the review. Service, ambience, value and cleanliness each count for 10%. A review of at least 4.2 stars adds 0.20 to the better of current and ordinary post-review reputation, or 0.13 during a rush. The ceiling stays at five stars. A disappointing review follows the ordinary rules with the critic's food weighting.
- **Friend.** The party tips 30% and reviews at least 4.5 stars. Its service generates no spills, surface dirt, chair crumbs or dirty dishes. The team still needs to take the order, cook, serve and clear the table. Friends never raise their own odds.
- **Earning a friend.** Each extraordinarily happy regular or critic adds **0.1 percentage points** when the table leaves. A party of four with two qualifying diners moves a new restaurant from 1% to 1.2%. There is no second roll. The chance persists at that address and stops at 10%. Open Room check to see the latest increase and the last two special reviews.

**Tuning.** Compare the published review plus a private allowance of `max(0, 35 − standards) / 100` against `EXTRAORDINARY` in [guest-standards.ts](../apps/server/src/guest-standards.ts). At 4.7 stars everyone at an eligible table qualifies. At 4.6, 4.5 and 4.4 stars, only diners with standards up to 25, 15 and 5 respectively qualify. This allowance only affects friendship. Reviews and tips stay unchanged. Record the gain in whole basis points, once per unique completed review. Old visits without seat records grant no increase.

## Clear the kitchen and clock out

**Bring dishes to the pit.** Each ordinary place setting leaves two pieces at the table. Carry the bus tub to the machine and choose **Unload dirty dishes**. The standard machine holds 18 dirty pieces and six clean ones. Extra pieces wait in order.

**Wash one to three pieces.** Choose **Scrub dishes** for pans first or **Wash a rack** for tableware only. Scour baked-on food until only faint marks remain, then release both buttons to rinse. Each rinse wears the machine, especially if you leave heavy residue. There is no deadline. [See mouse and keyboard controls](ACTIVITIES.md#clean-plates-and-spills).

**Make room for the next load.** Choose **Pick up clean dishes** and carry the stack to the pass, or to Drinks if there is no pass. Choose **Store clean dishes** and sort the pieces to free those slots. If you washed a skillet, look for its handle and place it in **Pans**. A full clean rack blocks new washes. Dirty dishes, waste, spills and equipment faults can cost Cooks and Chefs up to 18 points per step. [Check capacities and penalties](ACTIVITIES.md#cleanup-and-operating-costs).

Lock the doors to stop admitting guests. Finish seated parties and close the store. Each minute of closing costs $2 for the facility plus the actual wages of workers still clocked in. Clock out when finished. Relief charges $1.50 per unfinished load at the final exit. Live walking shifts settle immediately. Timed simulations allow 36 seconds per load for up to three minutes.

**Closing test.** Have a Server at $15/hour stay for one minute after service. Finish cleanup and clock out. Expect $2 for the facility and $0.25 in wages. Repeat with one unfinished load and everyone leaving immediately. Expect $1.50 in relief. Verify one settlement on restart.

## Check the operating result

Compare the [shift budget](economy.html) with the [live payroll rules](ECONOMY.md). Use the [shared settlement formula](../apps/server/src/settlement.ts) for staffed and unattended service. Amounts below are cents. Use departed diners for covers. Let Q be the average of completed tickets' mean scores. An unattended hour uses Q = 80. Round revenue and operating cost separately.

| Component | Calculation |
| --- | --- |
| Menu and standard check | `menu = 1700 + 11 × event-adjusted demand`. The standard check B is `1.15 × menu`. |
| Sales | `round(covers × menu × (0.75 + Q / 200) × furnishing)`. Furnishing is 1 plus the room’s revenue percentage, bounded to 0.75–1.30. Add the live price adjustment locked at seating for each departed guest. The rush premium applies to their adjusted base check. Count upgrades and live bonuses separately. |
| Supplies and waste per cover | `0.41 × B + 2 × (cost index − 75) + (supply pressure − 35) + 5 × (80 − Q)`. Supply pressure is 100 less the mean of produce, labor and fuel, floored at zero. |
| Operating cost | `round(hourlyBase × hours + covers × per-cover cost + max(0, covers − 44 × hours) × 0.55 × B)`. Subtract live savings and prepaid regular cuts and ingredients for departed parties. Floor the result at zero. |
| Hourly base | Staffed live service and closed training use 7,750 per hour plus actual payroll. Live service without a player crew uses 31,000 including estimated staffing. The unattended calendar estimate starts at 62,000 and adjusts for the venue’s wage policy. |
| [Payroll](../apps/server/src/payroll.ts) | Each worker accrues the posted rate for every interval on duty. Keep fractional cents across role changes and rejoins. When NPC staffing is enabled, charge the same hourly rate for the uncovered portion of each position during regular service. Exclude NPC wages during closed training and cleanup. |
| [Priced requests](../apps/server/src/guest-experience.ts) | Book 80% of base as supplies for every completed priced ticket. Deduct prepaid cuts and prepared ingredients from the supply bill down to zero. Add its full base to sales only for a departed party with score 70+, zero visual misses and zero full seconds overdue on that ticket. Exclude visitor markup. A Manager's remedy never reopens a lost sale. |

**Unattended margin test.** Use 36 covers in one hour, demand 86, cost index 75, supply pressure 35, Q = 80 and neutral furniture. With no bonuses, sales are $1,095.44 and operating cost is $1,069.13. That leaves $26.31 before other charges. One $30 comp turns this into a $3.69 loss. The treasury already paid the comp at the table. Show it once in the day's expenses. Keep incidents, property, upkeep, cleaning, repairs, closing charges and loan repayment separate.

## Owner calendar and scarce plots

- Use the opening status button at home. Set weekly days and override individual dates through the next 365 days. The default is open daily. A date already covered by a shift must stay open. Week bit 0 is Monday. One server clock in America/New_York supplies civil dates, leap days and seasonal events. A month closes after its last actual day.
- Player-opened service starts with prep and runs until closing. Check the opening calendar before starting. Lock the door to stop admissions and finish the remaining tables. [Training-only shifts](#prepare-for-service) run for an hour and earn no sales. Reopening an active shift returns the existing one. Post settlement once at close and fixed costs once per covered date. A manual shift repays up to $250, prorated for less than one hour and limited by outstanding principal and available cash.
- On an open, built day without a shift, simulate one NPC hour. Start with twelve five-minute budgets and subtract live NPC covers at player venues. Divide the remainder by rating squared, sanitation, plot attraction, local demand, competition and menu reach. Value multiplies the draw weight by 1.15. Cap covers at `round(90 × reach / 100)`. Use quality 80, adjust the price per guest and allow one forecast order of extras per three covers. Include supply costs and cleaning. No live perk bonuses, human skill gains, rivalry clears or personal pay.
- A closed day or unbuilt site collects no sales, customers, shift payroll or active wear. Only passive land, display and furniture upkeep posts. At local startup, the server settles all elapsed dates in order. Offline expenses and NPC earnings apply even if no one connects. The displayed calendar summarizes the latest day. The database keeps all dates.
- Settle upkeep and interest monthly. Initial APR is zero. Interest capitalizes monthly at `round(principal cents × basis points / 120000)`. The account’s shared wallet receives every worker’s earnings and pays for all their purchases and bills.
- [Weekly penalties](ECONOMY.md#weeks-without-funds) apply to everyone on an account. Count one week for every seven consecutive days with $0 in the shared wallet. Restaurant treasuries are independent. A single cent in the shared wallet immediately clears the streak and penalties for every character.
- At week 12 the account enters **Bankruptcy**. The counter stays at 12 and the week 11 penalties remain in effect. You can keep playing indefinitely with all your characters, equipment, progress, jobs and restaurants.
- **Settings → Start from scratch** requires explicit confirmation and the current career generation. It clears personal progression, appearance, vehicle and equipment ownership and loan history, and releases an owned address. No reset during an active shift. The next run begins at appearance.
- Only an operator can add land. After a server build, `node tools/three/expand-region.mjs data/career.sqlite us-mid-atlantic 70 1` expects 70 plots and appends one row of ten. Substitute the real world database and current capacity. Repeating a stale request fails. Existing coordinates, assignments and rival wins survive.

## Extension and verification

| Operation | Contract |
| --- | --- |
| Characters | `GET /v1/characters` lists the account’s workers. `POST /v1/characters/select` changes the current session after ownership and shift checks. Read `GET /v1/bootstrap` for the selected character, draft revision, projected offers and current funds. |
| Start or edit | The creator sends `POST /v1/character/checkout` with `revision`, `changes`, `creator`, `training`, `name`, `enterWorld: true` and, when applicable, `newCharacter: true`. An optional `device` contains a `model` from `character.starterDevices` and the quoted `price` in cents. The server verifies the discounted price after applying starting stats and commits the purchase, creation fee and draft together. |
| Devices | The household response includes discounted `devices` and the selected `phoneModel`. Send `action: "phone"`, `model`, `price` and `revision` to `POST /v1/character/household`. Replacements also require `replace` with the current model. A commute with an explicit `destinationId` requires a personal device or an owned seating or operations tablet. |
| Commute | `POST /v1/character/starting-car` takes a SKU from `character.startingCar.choices` and `financing` of `cash` or `loan`, or `{bike:true}`. Reject a repeat purchase. Resume unfinished setup via `startingCar.pending` or `movingIn`. |
| Equipped items and Misc | `GET /v1/character/inventory?gear=1` returns private holdings, wardrobe capacity, appearance and a draft revision. Send `revision`, `action` and `itemId` to `POST /v1/character/inventory/manage`. Optional zero-based integer `x,y` sets a Misc item's top left. Omitting both auto-fits a new item in row order. Work gear uses `roleId`, `slotId` and, for swaps, `replaceId`. A single use checks `expectedQuantity`. |
| Clothes | Buying a garment reserves a hanger in the same transaction as payment. The home wardrobe handles changing, packing and confirmed resale. Inventory and appearance edits cannot change the outfit. |
| Work gear | `POST /v1/character/inventory/purchase` takes `roleId`, `itemId` and `quantity`. The `equip` and `unequip` endpoints use `slotId`. Send consumables to `use` and verify the effect on the next matching phase. An unrelated duty's stats stay unchanged. |
| Group up | `GET /v1/crew` returns the private party. In `POST /v1/crew`, use `gather` with `open` at a home, then `join` with the present leader’s `leaderId`. `ready` takes a restaurant and duty. `unready` releases the held place. `leave` departs the group. |
| Menu | `GET /v1/restaurants/:id/menu` returns the available choices and selected `mains`, `sides`, `drinks`, `starters`, `desserts`, `bulk`, `pricing` and `dailySales`. Send unique item IDs, a boolean `bulk` and `value`, `standard` or `premium`. Save planned portions by menu slot in `dailySales`. POST to `/v1/restaurants/:id/menu/preview` for [forecasts](../apps/server/src/menu-demand.ts) without saving. |
| Scout | `GET /v1/regions/:id/restaurants` joins the public venue, district cell, market, service status and staff. Each staff entry contains only `name`, `roleId` and `npc`. `POST /v1/restaurants/:id/apply` takes `roleId` and creates active employment. |
| Training-only shift | `POST /v1/shift/training` with `{shiftId}` returns `{closedTraining: true}`. Use `snapshot.canDeclareTraining` for the worker’s permission. Check the [prep and training rules](ACTIVITIES.md#prep-and-training-only-shifts) before enabling public visits. |
| Practice | `POST /v1/character/practice` requires a clocked-in employee and active `shiftId`. On the walkable floor, send `sit` with a nearby free dining table’s object ID first. List stations with `roleId`, then start a `kind` with a fresh `requestId`. Send `{shiftId, leave: true}` to stand and free the table. See [training requests](ACTIVITIES.md#train-during-open-service). |
| Play | Send `task.claim` with the chosen task ID and `visual: true`. Submit `task.action` with the same task ID, zero-based phase, listed action and inputs. `task.release` takes the task ID. Check the claimant and current phase before accepting input. |
| Floor and orders | Read `hostStand.floorTables` for physical table numbers and `hostStand.tables` for assignments. Employee snapshots include `posHistory` within reach of a terminal or with service tablets. Use `task.action` with `deferOrder: true` to advance speech or `repeatOrder: true` to ask again. These actions omit inputs. Submit the selected `tableNumber`, current `taskId` and `phase`, and one `courseLines` array of seat, inputs and optional modifier labels. Wait for `courseSent` before clearing the draft. |
| Produce | In `pantry[].batches`, `date` and `expiresOn` use the restaurant’s local date. Use `expiresAt` for exact remaining time. Compare `prepTargets.ingredients` with the portions shown in the drawer. |
| Earn and spend | A completed task returns growth for its class. The four groups of a class mirror a single balance. Count it once. `POST /v1/character/specialize` takes `node` (group key), `perk` (exact skill ID) and `level: 0`. The server checks the full `requires` path and refuses repeat purchases. The client spends a class point first, using the chosen job’s balance if possible. If no class has points, the client sends `useGeneral: true` to spend a personal XP point. The response includes the updated web, level, training, attributes and shared bonuses. Stale or mismatched purchases reject before spending. |
| Notes | `GET /v1/character/notepad` returns the character ID, revision, current page and pages. `PUT` saves those fields. An identical retry is safe. A conflicting edit needs an updated revision. |
| Activate | Send `task.perk` with shift ID, unique command ID, task ID and perk ID. Check the returned use count. Replaying a command returns its original receipt. |
| Guest care | Read `parties[].recovery`. The on-duty Manager sends `manager.recover` with `partyId` and `choice` of `apology`, `dish` or `comp`. Verify a single [recovery receipt](../apps/server/src/service-recovery.ts) after replay or restart. |
| Schedule | `PUT /v1/restaurants/:id/schedule` takes today, week and the complete date override map. Read the current day from the server. Only current and future dates are editable. |
| Extend | Add a mapping in `groups` and a paired entry in `abilities` in mastery.ts. Implement immediate checks in activate, completion in resolvePerk and financial changes in salesBonuses. Preserve identifiers and stored ranks. Update the UI hint and a test with both valid and rejected calls. |

Run `npm run build:server`, then `node --test tests/*.test.mjs`. The crew progression tests connect five clients over HTTP and WebSockets and test all six ability pairs. The starting car, style shop, inventory and personal upkeep tests cover payment, ownership, scoring and calendar boundaries. [Roster tests](../tests/region-roster.test.mjs) check stable names, hires and privacy. [Visual ticket tests](../tests/visual-tasks.test.mjs) check the shared visual tasks, handoffs, input limits and assistance.

**Rendered tests require explicit permission.** Use existing captures for visual review. Keep routine checks headless.

With `GODOT` pointing to the executable, run `node tools/three/host-floor-fixture.mjs --render` to compare the host stand and POS. The fixture clicks each table in a joined group and checks that both show the same items and elapsed times. The [floor tests](../tests/floor-access.test.mjs) cover terminal reach and tablets. The [stock tests](../tests/whole-cuts.test.mjs) cover partial orders, surplus, local midnight and older saves.

Run `node tools/three/career.mjs --test --render` with a staged and imported Godot project. It uses an isolated database and preferences. Review appearance, training, car, equipment, crew, district, schedule and ticket captures in `run/models`. Add `--graphics` to test live rendering and persistence or `--graphics --4k` to test 4K output and pointer alignment. For the six menu stations, run `node tools/three/menu-fixture.mjs --render` with `GODOT` pointing to the executable. This test edits the menu, checks the pictured items and exercises all six drills. Verify the reservation via `trainingTables`, unchanged balances and earned XP, one rested refill on success and table release on standing. See the [local server trials](performance/DEC20-SOAK.md) for measured reconnect and timing limits. The multi-hour Internet trial is deferred.
