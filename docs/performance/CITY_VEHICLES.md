# City vehicle and Relay checks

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
node tools/three/check-city-client.mjs --package=$client --relay --rtx
node tools/three/check-city-client.mjs --package=$client --dealer --night --rtx
node tools/three/check-city-client.mjs --package=$client --clinic --night
node tools/three/check-city-client.mjs --package=$client --pier --night --rtx
$env:GODOT = (Resolve-Path "$client/godot.exe").Path
& $env:GODOT --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-car-range.gd
& $env:GODOT --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-car-cabin.gd
& $env:GODOT --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-public-parking.gd
node tools/three/check-city-walkers.mjs
node --test tests/city-crew-rides.test.mjs tests/city-services.test.mjs tests/vehicle-energy.test.mjs
```

## Visual review

For an explicitly approved rendered run, add `--capture=run/ride-review` to the paired command or `--capture-cabin` to a single stop. The tests use offscreen, unfocusable windows and simulated pointer capture. High at 1600×900 on a single RTX 5090 is a visual check. It does not measure performance or represent a second physical PC.

Captured 44.1 gas and EV panels, service ports and hoses from both processes. The close views show the two different connectors and units. The initial gas observer captured the hose before the driver model appeared. The first EV observer caught the driver still approaching, because the test crossed the forecourt in one frame. The revised test waits for the rig, walks at 3 m/s and checks the observer sees the driver within 1.25 m of the port while pumping. Both stops passed headlessly. The repeated rendered gas check showed the driver at the port with the nozzle. The initial gas render also hit a Windows shader-cache write error. Shortening the throwaway profile path allowed the subsequent NVIDIA run to cache shaders successfully.

The clinic, dealership and pier were reviewed at 21:30 in the unmodified 44.1 archive and again with development scripts. The dealer canopy previously used repeating 40 m coordinates, while live dealer lots inherited the general street material with the showroom lights disabled. The corrected material follows the entrance and level of the actual site. The directory post now stops below the Sales / Keys lettering. The clinic countertop and binders retain their texture under the task light. The tackle counter and plank deck pick up the existing sconces and rail lanterns, with their light rotated to match each bank. This uses the existing surface pass and adds no shadow lights. Revised captures are in `run/world-pass/playtest-52363936005-1/captures/{dealer-confirmed,clinic-new,pier-confirmed}`.

The first driver view hid the top of the speed number behind the steering wheel. The steering column now follows the trim's eye and cluster height. Six rays per trim check the speed label against the wheel and fixed cabin triangles with neutral steering. All 72 trims in 12 families passed, including 23 digital clusters. The cabin control test passed. The electric fastback's revised driver, headlight and passenger Maps views, and both open doors, were reviewed in `captures/dashboard`. The tow observer's before and after pictures are in `captures/tow/passenger`. The driver remained outside throughout.

The flood return also exposed a mirrored parking sign. The old parking strip pointed at a rounded 40 m street coordinate, which could put the open aisle beside the shop wall. Relay and clinic rows now face outward from the shop. Headless checks verify both sign faces on five pad centres for each service, including the two exact grid coincidences.

Two rendered NVIDIA flood recoveries logged a projection inversion error when the camera jumped 7.2 km from the flooded car to Relay. The pinned engine [constructs a transform between successive views](https://github.com/NVIDIA-RTX/godot/blob/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp#L1744-L1751) and [inverts it for DLSS](https://github.com/NVIDIA-RTX/godot/blob/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a/servers/rendering/renderer_rd/effects/dlss.cpp#L383-L387). For DLSS recoveries beyond 100 m the masked frame now uses a 16 m near plane, then restores the previous near plane before the street fades in. The same paired recovery completed without the engine error. The 35 mm cockpit setting returned and both players saw the same saved parking. The driver's view of the recovered car and the passenger on foot is in `captures/flood/driver/parking.png`.

Still open are separate-PC sign-in and ride timing, a sidewalk view of flood recovery and the installed street comparison in every region.
