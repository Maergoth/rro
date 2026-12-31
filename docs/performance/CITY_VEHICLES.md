# City vehicle and Relay checks

## Development checks after 46.1

Aiming at a driver for 0.18 seconds starts preparing the two outfits incrementally. Looking away for over 0.55 seconds or targeting another driver discards the preview. It sends no invitation and reserves no seat. The headless two-client `node tools/three/check-city-client.mjs --ride` run covered cancellation, consent, boarding and getting out. Compare a first invitation with a repeat ride on the installed update to check for a visible pause.

After `npm run build:server`, run `node tools/three/check-street-life.mjs`. The Kanto check runs three 90-second local traffic samples, including Wakaba Park and Fujimori. With 45, 59 and 41 cars respectively, the longest stops were 10.2, 14.7 and 12.0 seconds. The check advances the same signal clock used by the junctions. Watch for cars losing a whole green phase when a queue clears.

In two minutes of samples taken five seconds apart within 60 metres of 18 Haruno Crossing Way and 6 Takada Station Avenue, the minimum scheduled pedestrian count rose from three to four at Haruno and from two to four at Takada. Mean counts changed from 5.2 to 5.7 and 3.4 to 4.9 respectively. These route counts exclude animals. Visibility, frame pacing and crowding at the first turn still need a player check.

## Local evidence for 44.1

The Windows client was extracted from `playtest-52363936005-1`, version `0.3.0-alpha.3+build.44.1`. The archive matched SHA-256 `96863d6a29ae087ddd20609503e51db51f72462adb2ce42cacc76a727e69124b`. Checks used the packaged standard and NVIDIA engines, a development server bound to loopback, disposable accounts and a fresh in-memory career per scenario. The launcher and live player saves were outside the test.

| Scenario | Evidence |
| --- | --- |
| Gas wagon and electric fastback | Two independent clients board from opposite sides as soon as the driver appears. Driver and passenger eye points stay on their respective sides. The driver cycles low and high beams, uses the map, works the door, checks the energy label and parks. The passenger can zoom the built-in map. The passenger cannot control headlights or see the owner's private gauge. The wagon's phone mount belongs to the driver. |
| Parking and collisions | Both clients see the same driver parking position within 5 cm of the saved row. The passenger's own car stays put. Both clients see the collision and only the driver's car takes damage. |
| Dropped connections | Each process was terminated separately in a moving ride, without a leave message. A new process rejoined the original account. Passenger loss leaves the driver in control. Driver loss returns the passenger to pickup. Both cases end with consistent parking. |
| Relay | A second player observes a physical gas nozzle and EV plug, connection, trigger and return. The pump faces agree, the gauge increases, only the buyer pays and the database charge matches restored range. Two sample partial stops restored 697 m for $1.33 and 599 m for $0.70. Quantities vary with trigger time. The gas stop also exercised a counter snack purchase. |
| Roadside service | Canceling an on-foot Maps tow leaves the cash balance unchanged. Confirming charges $7.50, updates both views of the car and leaves both walkers in place. Flood recovery instead takes both occupants to dry ground near Relay, records 100 damage and preserves the driver's tow and repair notice. |
| Other stops | Maps routes to the clinic, dealership and pier. The clinic charges for treatment. The showroom and test drive use a separate car and energy meter. Returning restores the owned car before canceling and then confirming a purchase. A rod purchase, walk to the rail and cast cancellation complete at the pier. All three checks also passed at 21:30 regional time headlessly. |

The development script overlay separately passed flood recovery, driver loss, gas and EV stops. Development pedestrian tests covered 65 routes, 24 local visits, 67 crossings, 82 commutes and 24 mapped carpools across 13 regions. All 30 city service, crew ride and vehicle energy server tests passed.

## First frame after connecting

One rendered 44.1 run timed out after both clients connected, before the driver could take the wheel. A separate test deliberately held the driver's main thread after the first boarding request. The local server could not answer within three seconds on 44.1. With development scripts the server answered within 17 ms in each of the two runs, with the NVIDIA client driving the wagon and the electric fastback. Both rides continued through passenger pickup, camera movement, both doors opening and saved parking.

The first Maps tow query also timed out during a cold first draw. The city now transfers street entry, interaction, ride consent and vehicle energy requests on a worker, including the roadside service query. The main thread still validates the response and updates the scene. Regular presence traffic keeps its previous behavior. An immediate tow could also fail with a stale location while the driver was already standing outside. Confirming a tow now sends a fresh walking position and rechecks the open phone and driver state before making one paid request. The two-player rendered run confirmed the $7.50 debit and both parking updates. The controlled delay isolates a cause of stalled confirmation. It does not identify every possible timeout during launcher sign-in.

An independent nine-second pause after the driver got behind the wheel canceled a rider's invitation. The rider stayed next to the car but got "You’re no longer at the same stopped car" when the driver's street pose disappeared after eight seconds. The server now holds a pending invitation at its original pickup point for the remainder of the existing 20-second consent window. The driver must return with a fresh pose, meet the original distance and session checks and explicitly accept. Departure, cancellation, a rider walking away, expiry and active ride disconnects still take effect. With the same forced delay, the rider requested at 23.15 s, the driver received the invitation at 32.20 s, and both had their seats at 33.19 s. Both saved the same parking location and exited at separate doors.

## Reproduce

Run from the repository root. The example package is an extracted archive. Each run copies the selected project into temporary storage, preserving each engine's imports. The ride pair defaults to separate headless processes. Use `--swap` to exchange engines. Use `--local-ride` to overlay the development scripts and staged runtime scripts on the copied project. Use `--night` on a single-client stop to start the local test clock at 21:30 without affecting the PC clock.

```powershell
npm run build:server
$client = 'run/world-pass/playtest-52363936005-1/client'
node tools/three/check-city-ride-pair.mjs $client
node tools/three/check-city-ride-pair.mjs $client gas electric --swap
node tools/three/check-city-ride-pair.mjs $client flood driver-drop --swap --local-ride
node tools/three/check-city-ride-pair.mjs $client park dashboard --swap --cold-board --local-ride
node tools/three/check-city-ride-pair.mjs $client dashboard --swap --cold-board --cold-cabin --local-ride
node tools/three/check-city-ride-pair.mjs $client dashboard tow flood gas electric --swap --local-ride
node tools/three/check-city-ride-pair.mjs $client curb-flood
node tools/three/check-city-ride-pair.mjs $client curb-flood flood park driver-drop --swap --local-ride
node tools/three/check-city-client.mjs --package=$client --relay --rtx
node tools/three/check-city-client.mjs --package=$client --dealer --night --rtx
node tools/three/check-city-client.mjs --package=$client --clinic --night
node tools/three/check-city-client.mjs --package=$client --pier --night --rtx
$env:GODOT = (Resolve-Path "$client/godot.exe").Path
& $env:GODOT --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-car-range.gd
& $env:GODOT --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-car-cabin.gd
& $env:GODOT --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-public-parking.gd
& $env:GODOT --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-refuel-grip.gd
node tools/three/check-city-walkers.mjs
node --test tests/city-crew-rides.test.mjs tests/city-services.test.mjs tests/vehicle-energy.test.mjs
```

## Visual review

For an explicitly approved rendered run, add `--capture=run/ride-review` to the paired command or `--capture-cabin` to a single stop. The tests use offscreen, unfocusable windows and simulated pointer capture. High at 1600×900 on a single RTX 5090 is a visual check. It does not measure performance or represent a second physical PC.

Captured 44.1 gas and EV panels, service ports and hoses from both processes. The close views show the two different connectors and units. The initial gas observer captured the hose before the driver model appeared. The first EV observer caught the driver still approaching, because the test crossed the forecourt in one frame. The revised test waits for the rig, walks at 3 m/s and checks the observer sees the driver within 1.25 m of the port while pumping. Both stops passed headlessly. The repeated rendered gas check showed the driver at the port with the nozzle. The initial gas render also hit a Windows shader-cache write error. Shortening the throwaway profile path allowed the subsequent NVIDIA run to cache shaders successfully.

The clinic, dealership and pier were reviewed at 21:30 in the unmodified 44.1 archive and again with development scripts. The dealer canopy previously used repeating 40 m coordinates, while live dealer lots inherited the general street material with the showroom lights disabled. The corrected material follows the entrance and level of the actual site. The directory post now stops below the Sales / Keys lettering. The clinic countertop and binders retain their texture under the task light. The tackle counter and plank deck pick up the existing sconces and rail lanterns, with their light rotated to match each bank. This uses the existing surface pass and adds no shadow lights. Revised captures are in `run/world-pass/playtest-52363936005-1/captures/{dealer-confirmed,clinic-new,pier-confirmed}`.

The first driver view hid the top of the speed number behind the steering wheel. The steering column now follows the trim's eye and cluster height. Six rays per trim check the speed label against the wheel and fixed cabin triangles with neutral steering. All 72 trims in 12 families passed, including 23 digital clusters. The cabin control test passed. The electric fastback's revised driver, headlight and passenger Maps views, and both open doors, were reviewed in `captures/dashboard`. The tow observer's before and after pictures are in `captures/tow/passenger`. The driver remained outside throughout.

The flood return also exposed a mirrored parking sign. The old parking strip pointed at a rounded 40 m street coordinate, which could put the open aisle beside the shop wall. Relay and clinic rows now face outward from the shop. Headless checks verify both sign faces on five pad centres for each service, including the two exact grid coincidences.

Two rendered NVIDIA flood recoveries logged a projection inversion error when the camera jumped 7.2 km from the flooded car to Relay. The pinned engine [constructs a transform between successive views](https://github.com/NVIDIA-RTX/godot/blob/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp#L1744-L1751) and [inverts it for DLSS](https://github.com/NVIDIA-RTX/godot/blob/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a/servers/rendering/renderer_rd/effects/dlss.cpp#L383-L387). Moving the near plane for the destination alone still produced an intermittent error. On a DLSS recovery beyond 100 m, the game now draws the last camera pose and the destination pose behind the mask with a shared 64 m near plane. The 35 mm cockpit setting returns before the fade. Both driver and passenger still receive the saved destination immediately. The change has no extra network traffic.

## Watching another driver use Relay

The observer originally saw a connected handle while the driver still had both hands at their sides. Nearby players now see the right fingers curl around the actual handle, the elbow follow it and the chest lean toward the rear quarter panel. The hand relaxes once the connector seats. Existing pump and walking state drive the motion. The solver adds no network traffic and does no work on pedestrians who have no handle.

The raised-pad rig test covers four approach angles, three inlet heights and interruption while carrying. It checks that the feet remain planted and the right hand returns to its original curl. The largest distance between palm centre and grip centre at full reach was 14.6 mm. The initial hose could pass within 2.3 cm of the driver's centreline when backing in. Routing its slack to the side leaves at least 37 cm across 24 standard stances, covering both lanes, both connector types, two car headings and three car lengths. This keeps all 18 hose links in the original batch.

The final paired Vulkan run with development scripts passed both stops. Each of the four palm checks during carry and insertion was within 0.5 mm. The second player saw the gas hose pass in front of the legs, the EV cable behind them and both arms return to idle. The driver's EV receipt was $1.90 for 5.42 kWh. Gas was $3.84 for 4.04 L. See `run/world-pass/playtest-52363936005-1/grip-final.log` and `captures/{electric,gas}/passenger/{carrying,inserting,observed}.png`. One earlier concurrent headless startup timed out on a request before the driver reached the pump. The repeated headless pair and both rendered pairs completed. That startup timeout remains unclassified.

Still open are separate-PC sign-in and ride timing and the installed street comparison in every region.

## Watching a flood from Shore Walk

The second client stayed on Shore Walk as the wagon drove toward the water. Both 1600 × 900 Vulkan reviews used fresh, isolated copies of the two Windows projects. The unchanged 44.1 client showed 23.40 m of the roughly 31.5 m approach before removing the wagon. The city reports signed speed and heading. The observer had been waiting for two velocity components sent by the commute system. Regional observers now reconstruct velocity, limit prediction to 680 ms and shorten that interval if the projected bumper would enter water. The server receives no new requests.

With the development scripts the witness saw 31.05 m before the car cleared. The witness remained on foot, kept their undamaged car in its original bay and saw no residual car or collision at the shore. The driver saw 26 mph, D3 and a full tank on approach. Water contact ended the cockpit, set damage to 100 and gave the driver the repair estimate and a saved berth at Relay. Recovery is an immediate relocation at the last dry position. There is no visible winch or underwater sequence.

The previous fade revealed low-detail buildings across the street while the façade queue was still working. A tow now prioritizes the first row of shells, waits for nearby street pages and fades in once they are ready. A 1.6 second limit lets the player continue if another update invalidates those requests. The camera and paving must still be ready. The first visible frame followed the server response by 590 ms with all seven requested shells complete and no pending foreground pages. This is one local observation. The driver and passenger shared-flood check, parking, disconnect and reconnect also passed headlessly. The standalone `check-city-car-observer.gd` covers forward, reverse, stopped and stale poses, shore clipping and explicit velocity.

In two subsequent paired runs the NVIDIA driver crossed 7,202.3 m with a witness on land and 7,196.0 m with the passenger seated. The test observed the two masked camera positions before drawing, checked the restored near plane and rejected any engine errors. Both passed. All seven façades were ready in each first visible frame after 476 and 572 ms respectively. The onshore witness saw the last 30.99 m of driving. The next installed update still needs confirmation on separate computers.

See `run/world-pass/playtest-52363936005-1/{wet-44-repeat,wet-view,reveal-regressions,cut1,cut2}.log` and `captures/cut1/curb-flood/{driver,passenger}`. An earlier 44.1 run lost the stationary driver's model while the observer was busy drawing its first frames. The probe now waits for both the cockpit and a fresh observer sample before driving. Cold-start visibility remains an open check.

## Cold passenger boarding

With the NVIDIA client in the passenger seat, the first draw held up a reply for 8.76 seconds. The server ejected the passenger because the public street pose expired after eight seconds, although both parties had already accepted the ride. An accepted passenger now keeps the seat until its existing ten-second timeout. The driver cannot refresh that lease, restore a public pose, accept a stale request or keep a disconnected rider. A silent driver still releases the passenger after the eight-second street limit. The same check protects parking and towing while the passenger is drawing the first cockpit frame.

Two new tests reproduced the loss and the wrong parking result before the fix. All ten tests in `tests/city-crew-rides.test.mjs` passed after rebuilding the server. The repeat rendered run (`cut4.log`) took 9.06 seconds from request to reply, seated the NVIDIA passenger on the right and observed both masked frames during a 7,195.9 m flood recovery. Both clients checked their saved parking. This used an isolated local server and two Windows clients on the same machine. A cold frame longer than the lease can still disconnect a rider.

## Connecting surveyed stops to the street

The ground pass paved homes and restaurants, but a Relay, clinic or showroom could end at grass. The same street atlas now draws each service apron and its walks and dropped curbs. Links follow the surveyed road, using the existing ground slope into the level 54 × 36 m pad. They stay visible at street distance. Once per survey the client looks for a safe entrance beside each lane. At a tight T junction both aisles can share a single driveway outside the crossings. The server leaves the service side of the curb open when assigning automatic parking.

Maps guides drivers to a pump lane, clinic parking aisle or service lift. On foot it leads to the shop counter, lobby or showroom kiosk. Leaving the car changes that last approach even if the map pin stays selected.

After `npm run build:server`, run `node tools/three/check-service-access.mjs` with `GODOT` pointing to the bundled engine. All 169 stops across 13 regions passed. The test samples the centre and both edges of each apron and link at half-metre intervals, checking the atlas across tile boundaries, water, neighbouring property, curbside parking, crossing clearance and the two Maps approaches. The 259 dropped curbs cleared marked crossings by at least 1.02 m. The 299 walks all reached a sidewalk. The separate directions test and 37 server tests for service, presence and parking passed.

The 1280 × 720 Vulkan review in `run/world-pass/review/atlas-3` covered the first Relay in each region. At 642 Dundas Street the shared entrance is 2.68 m clear of the crossing. At 30 Meadow Bay Road it clears by 3.07 m. At 26 Chuo Field Road the two lanes straddle the crossing, with 1.72 m on the tighter side. Reproduce with `node --no-warnings tools/three/check-city-streets.mjs --render --activity --pairs --relay --approaches --out=run/world-pass/review/atlas-3 --resolution=1280x720 --all`. These were overhead views with development scripts. Installed street-level review and driving each turn into service bays remain separate checks.

## Driving into 642 Dundas Street

The first runs exposed a fixed daylight value in the cabin and two patches of red paint coming through the dashboard. The hood now ends at a rubber windscreen seal in the existing dashboard batch. The driver's and passenger's trim and mirror housings follow the changing light. The bonnet reaches the canopy before the driver's seat. The two samples use the same canopy dimensions as the pavement shader. The cockpit dims under the roof in sunshine, then picks up the forecast and lamp light at dusk. This uses local car position and existing weather data, with no additional render pass or network traffic.

The Boardwalk wagon drove from a curb bay through live local traffic to the pump, using steering and brake input, then parked and exited. The left turn waits for oncoming traffic. Early square turns hit the planter and an unguarded turn met traffic. The test now follows turning circles through the shared drive and verifies zero damage and the saved stop against the pump location.

| Vulkan client | Approach | Weather and lights | Travel | Stop error | Capture folder |
| --- | --- | --- | ---: | ---: | --- |
| 4.4.1 | Right | Dry afternoon | 64.26 m | 0.52 m | `right-final` |
| 4.8.dev Streamline | Left | Rain at dusk, low beams | 75.38 m | 0.56 m | `left-final` |
| 4.4.1 | Left | Dry afternoon | 75.43 m | 0.49 m | `left-day` |
| 4.8.dev Streamline | Right | Rain at dusk, low beams | 64.44 m | 0.58 m | `right-rain` |

Review `crossing.png`, `curb.png`, `canopy.png`, `stopped.png` and `pump.png` under `run/world-pass/playtest-52363936005-1/captures/<folder>`. The final two runs used the narrower rubber seal. The trim light parameter changed from 0.935 to 0.588 by day and from 0.093 to 0.301 in rain. The headless cabin controls and all 72 trim checks passed, including three seal intersections per car and unobstructed instrument sightlines.

Run `node --no-warnings tools/three/check-city-client.mjs --approach=left` after a server build with the bundled Godot on PATH. Choose `right` for the other lane. For an authorized render add `--capture-cabin=<directory> --package=<extracted-client>`, optionally `--rtx` for Streamline and `--wet` for dusk. These 1600 × 900 captures used `--local-lane` to apply development scripts to disposable copies of 44.1. Installed release confirmation remains open.

## Separating street startup from passenger boarding

A follow-up to `cut4.log` isolated the wait at Shore Walk. It measured 9,557 ms between the render callbacks on the **fourth street draw**, while the passenger was standing beside the car. The seat first appeared on measured frame 116. Disabling DLSS only in a disposable control project reduced the request acknowledgement to 22 ms. DLSS on a fresh profile could still hold a draw after the first GPU timestamp. Submitting an empty camera early in startup failed to prevent that delay.

The existing loading notice now stays up through the first DLSS frames. It uses two passes through the device queue, or the room loading draw count with frame generation. Standard Vulkan, headless and resumed streets skip this work. Movement, capture and ride requests stay gated through those draws. An interrupted start cannot restore input to a different journey. There is no sleep, additional presence traffic or change to the passenger lease.

A passenger request now starts decoding only the two riders' clothing. A plain shirt or belt keeps its blend shapes and uses a single shared cut made from the importer arrays. Each wearer retains independent dyes. The client fits each piece off the street, then prepares the actual vehicle's bodywork, seats, doors, instruments, console and steering wheel one stage per frame. The camera stays with the player. Mirrors, headlights, audio and the final instrument update wait for acceptance. Early acceptance finishes the missing work immediately. The prepared seat is discarded if the car or driver changes, the driver leaves, the passenger walks away or the invitation ends.

Development scripts ran on disposable copies of 44.1 from `playtest-52363936005-1`. Both clients used Vulkan on the same RTX 5090 at 1600 × 900. The driver used Godot 4.4.1 and the rider used 4.8.dev with DLSS Quality. Each case created a new local server. Player profiles were separate. Repeated cases within a run shared each engine's own profile.

| Shore Walk passenger | Request to waiting | First seated frame before draw | Draw | After draw | New pipeline compilations |
| --- | ---: | ---: | ---: | ---: | ---: |
| Initial trace, fresh profile | 9,562 ms | 313.05 ms | 89.61 ms | 0.90 ms | 36 |
| Fitted actors, fresh profile | 21 ms | 62.43 ms | 130.21 ms | 0.72 ms | 20 |
| Fitted actors, same location and profile after restart | 21 ms | 43.42 ms | 3.42 ms | 0.59 ms | 20 |
| Eight prepared cabin stages, fresh profile | 21 ms | 29.33 ms | 66.32 ms | 0.83 ms | 14 |

In the repeated flood the 8,691 ms street draw occurred behind the loading notice on the first run and disappeared on restart. Time from process start to the right seat was 38.42 s and 15.47 s. The profile retained 325 shader-cache paths after each run. This comparison does not identify the exact driver or shader cache responsible. The diagnostic left system caches, launch defaults and player settings alone. The street delay remains a cold startup cost. The intervals measure wall time around Godot's render callbacks and include driver waits.

With the cabin stages enabled the first seated frame fell from 403.56 to 96.48 ms. The first on-foot DLSS wait still took 8.44 s under the loading notice. A separate on-foot frame during fitting took 115.51 ms inside the draw with four new pipeline compilations. Detaching the skeletons alone did not eliminate it. The driver's first solo cabin took 225.93 ms with 38 new pipeline compilations. These remain open. The profile's next launch at the parking court mounted all eight stages and measured 31.65 ms for the first passenger frame with 15 new pipeline compilations. The two dashboard views show the same bonnet and cabin, a right-hand passenger position, the driver's instruments and the working mirrors. The passenger could operate the allowed controls and both clients verified their saved parking.

Local diagnostics live in `run/world-pass/home-packing/` under `cabinFlight.log`, `cabinNative.log`, `cabinFit.log`, `cabinDetached.log`, `cabinStaged.log` and `cabinStaged-headless.log`. Use `node tools/three/check-city-ride-pair.mjs <extracted-client> flood flood driver-drop passenger-drop --local-ride` after building the server. Repeated case names get independent signal and capture directories. With all eight prepared stages mounted, headless checks passed a flood, normal parking, both disconnects, reconnects and saved parking. Run `tools/three/check-cabin-panels.gd` headless against the staged project to repeat the 12 clothing-module checks, four stripped meshes, interruption tests and detached cabin cancellation checks. For approved rendered review use `flood park --local-ride --capture=<directory>` with the same paired runner. Review Maps during boarding, focus changes, frame generation, and updated installs on separate PCs before closing the cold startup work.

### The first outfit and vehicle materials

The single loading draw used for food and home materials also submits a person in the street's actual character shader. The restaurant and street share the imported neutral template. Skeletons, dyes and player poses stay separate. The sample and its materials leave with the private viewport. A dashboard vent slider covers the cabin's opaque trim using the same colour channel and finish as the real part. Neither piece creates a mirror or enters the street camera.

The paired Shore Walk trace logs the outfit and cabin stage on frames that compiled pipelines or took more than 20 ms during the invitation. These single runs used the same two engines as above with a fresh pair of profiles per row. The driver entered alone before collecting the passenger.

| Loading draw | Driver's first seated frame | Passenger's longest draw while waiting | Passenger's first seated frame | Compilations on driver / passenger first seated frames |
| --- | ---: | ---: | ---: | ---: |
| Before the samples | 225.93 ms | 115.51 ms | 96.48 ms | 38 / 14 |
| With the person | 117.52 ms | 63.92 ms | 97.66 ms | 35 / 13 |
| With the person and trim | 96.27 ms | 46.21 ms | 103.27 ms | 24 / 12 |
| With fixed glass too | 22.58 ms plus 75.09 ms immediately beforehand | 4.87 ms | 100.70 ms | 18 plus 6 beforehand / 12 |

The trace in `cabinRig.log` and `cabinTrim.log` showed less work during fitting. The first frame after passenger acceptance still took around 100 ms. Two compilations accompanied the 46.21 ms draw on the cabin bodywork step, which includes the bonnet and fixed glass. The first DLSS wait was 8.63 seconds behind the loading notice. Both paired cases passed. The parking court restart measured 30.38 ms on right-seat entry. The two `cabinTrim/park` dashboard views show the bonnet, driver's hands and instruments, side mirrors and shared parking court from the two seat positions. Headless checks covered a reused template across two streets and disposal of the loading actors and trim.

The next trace in `cabinGlass.log` added one tinted pane using the production windscreen's material and vertex format. The same two compilations appeared on the bodywork step, but the draw only took 2.23 ms. The longest draw during the entire invitation took 4.87 ms. Driver boarding crossed a frame boundary. The preceding street frame spent 75.09 ms after its draw, so counting the next draw alone would understate the wait. The new passenger profile still spent 9.67 seconds in a loading draw. The two dashboard views in `cabinGlass/park` show the same pedestrian crossing ahead of the bonnet.

The horn, switches and door catches now generate their sample bytes on one worker while the district is built. The loading code joins that job before returning and the mixer creates the four playback resources on the main thread. Standalone drives retain synchronous generation. At a headless check the mixer took 9 microseconds to install the samples and 2 microseconds to reuse them on boarding. Direct first-time generation took 5.55 to 5.73 ms over 12 isolated runs. Both paths produced identical samples and the controls requested each sound in order. In `cabinAudio-headless.log` both local clients checked the samples before boarding, mounted the prepared cabin and saved their parking.

The paired repeat with prepared audio (`cabinDials.log`) verified the flood and parking cases. The driver first seated frame took 76.14 ms. The longest invitation draw took 4.89 ms. The passenger frame took 22.57 ms before drawing, 74.14 ms in the draw and 0.89 ms after, then 25.53 ms total on the parking court restart. The 8.31 second cold DLSS wait and the first seated draw still need work. An experimental dial preload skipped this car because its paint metadata was absent. That experiment was removed.
