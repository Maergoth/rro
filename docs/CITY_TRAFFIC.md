# City streets, parking and traffic

## Shared street

The same login reports its position and selected vehicle to `/v1/city`. The server checks the region, survey revision, time available for movement, water and the full vehicle footprint. The public view extends 160 metres. A position expires for other players and property interactions after eight seconds. A sign requires an on-foot report within 3.5 metres and close to ground level.

Street returns and car positions are independent of the smaller district coordinates. Reopening uses the last street visited unless a bed or live shift takes priority. A disconnect mid-drive returns the car to its previous legal stop. Another driver can take that stop while it is vacant. The recovering driver then gets a free space. Parking and the driver's exit update together. No marked bay is required outside the driving lanes.

A custom garage uses the saved grid centre and both mirrored half-metre axes. The door width, bay depth, car rotation and ownership determine clearance. The front is open to the owner, so a bumper can extend onto the driveway. A garage sold to another owner stops being a usable return point. The garage does not reserve the whole yard.

Active NPC dining parties take real spaces in the shared court or at the curb. The choice is stable while the party is present, subject to a free space. Automatic curb placement reserves crossings and public driveways. New arrivals leave room around each live driver and can reuse a bay that a driver just left. A test drive keeps the player’s own parked car in place. Guests who walk, parties that leave and human diners do not receive synthetic parked cars.

On an edited restaurant lot diners try the business’s marked spaces first. The car faces its wheel stop even on a rotated stripe. Moving or erasing a stripe and reserving a bay for the fleet invalidate affected allocations immediately. The same car bodies govern street parking and collisions.

## Riding with another player

Aim at a stopped personal car and interact to ask for a ride. The driver answers with Y or N. Both the request and the answer require nearby players on the same survey with active logins. One passenger can share the car. Their camera follows the existing street vehicle and they can look around. Their own vehicle stays parked. Driver and passenger use the same consent directory as the smaller district.

The server uses the driver’s verified position, damage and vehicle for the whole ride. A passenger can step out while stopped. Parking drops both people at separate clear door positions. A confirmed flood takes both people to Relay and only the driver’s car needs repairs. A lost driver connection returns the rider to pickup. The driver retains the usual legal parking recovery. A disconnected rider leaves the driver in control.

## Passing vehicles

`city_traffic.gd` pairs incoming and outgoing lanes by angle at each [surveyed intersection](CITY_STREETS.md). Short approaches use smaller bends. The inside lanes on divided roads shift toward their own centrelines to give oncoming cars clearance. Neighbouring junction points within 11 metres share a turn reservation to avoid two cars locking each other across a median. Vehicles keep left in the British and Japanese regions.

The client builds circuits as nearby streets come into view. Circuit distance weights the number of homes beside the route when estimating demand. The same route stays populated across dense blocks and open country. A shared timestamp, local time and region seed determine starting positions and vehicle choices. A circuit starts from its lowest lane ID so clients can approach from opposite directions and still place a car at the same point. Only nearby cars become active. The client decodes the production models on workers and applies the same tyre contact, paint, wheel and brake-light conventions as the player's car.

Drivers yield locally to pedestrians, other traffic and reported vehicles. A pedestrian checks for approaching cars before crossing. Nearby walkers and incoming traffic respect the footprint of another player's car as soon as its presence arrives, even while its mesh loads. A stopped vehicle uses its reported position and heading for clearance while the model eases into place. Moving vehicles use their visible interpolated pose. Parking and player poses remain server-controlled. Passing vehicles do not reserve spaces, move money or generate network updates.

## Local schedules

The active restaurant draws a walking crew from nearby houses and apartments. `city_residents.gd` assigns each a name, home, workplace, uniform and daily round trip. The same survey, home and restaurant produce the same person after reconnecting. A cook leaves in time for prep. A dishwasher heads home after cleanup. Larger dining rooms with more working tables draw more walkers at lunch and dinner. Other neighbours still make visits outside those hours.

The client reads local time from the server, including its daylight-saving adjustment, and uses the timestamp for seconds within the minute. The breakfast, lunch and dinner periods match `regional-time.ts`. The route runs from the porch to the host stand over surveyed sidewalks and marked crossings, then reverses after the shift. Looking at someone walking to work or home within four metres reveals their name and destination. For player restaurants the trips depend on the observed room serving guests.

When the venue supplies a roster, workers use those names, appearance seeds and uniforms. A person already serving in the observed shift is omitted from the commute. For longer trips the client searches the surveyed sidewalk route for two stops on the same directed circuit. Each stop must be on the rider’s side of the road, clear of crossings and junctions. The loop must save more than 18 seconds over walking even in the slower direction. Otherwise the entire trip stays on foot.

A carpool approaches the first stop, brakes, takes the worker along the real lane path, drops them at the second stop and continues in traffic. The worker walks the remaining distance to the door. The return follows the circuit forward from work to home. A queue delays the passenger’s appearance at the other end. Looking at the nearby car shows the worker’s name and destination. This represents a passenger pickup, with no reserved worker parking or permanent ownership of the passing car. Boarding and leaving are changes between the curb walker and occupied vehicle. There is no door or seat animation for these background passengers.

These daily schedules are reconstructed locally around the active venue. The trip itself creates no duty slot, wages or server traffic ticks. Passing traffic responds to the region's local hour and restaurant rush periods. Changes in demand affect newly admitted cars. Crossings, queues and braking react to local obstacles and may differ across players.

## Checks

Use `node --test tests/city-crew-rides.test.mjs tests/city-guest-parking.test.mjs` after a server build. `node tools/three/check-city-client.mjs --ride` runs two headless clients against one temporary local server and checks consent, camera follow, parking and drop-off. `node tools/three/check-city-walkers.mjs` reconstructs crew trips in the 13 regional fixtures, including both directions of eligible carpools, lane geometry, pickup and drop-off points and crosswalk delays.

Run `npm run build:server`, then `node --test tests/city-presence.test.mjs`. Cases include two characters, save and reopen, late movement and exit messages from a previous trip, withdrawn parking rights, both garage directions, diner departure, road and water checks, property signs and a shift return. `node tools/three/build-city-world.mjs --check` compares the deployed atlas source with the local proposals.

After producing all surveys with `node tools/three/city-parcels.mjs`, run `node tools/three/check-city-route.mjs` with `GODOT` pointing to the project engine. The headless traffic check passed on 801,944 directed lanes in all 13 surveys. The Gulf Coast exercise checked worker-loaded models, matching clock positions when circuits load in a different order, right of way, pedestrian and vehicle collisions, restarting after braking, nearby traffic for one simulated minute and removal outside the active area.

The separate headless journey passed in all 13 regions. It walks from an upstairs apartment to a parked car and the host stand, then steers from the actual driveway to the street. The driver visits the manor, drives to the coast, walks to the water and returns to the same bay and apartment. The journey uses the vehicle controller and building collision geometry. Passing traffic is tested separately.

### December 29, 2026 · Staff travel and stopped drivers

`node tools/three/check-city-walkers.mjs` exercised 65 restaurant approaches, 46 local visits, 76 crossings and 82 daily commutes in 13 regions. The test opens a temporary service at each venue. It checks each commuter's name and role against its public shift roster, then checks the street for duplicates when that worker is on duty. Two copies of the street controllers compared 24 carpool queues and 51 pedestrian waits on mapped crossings. The remaining seven walking trips had no qualifying crossing. Before the fix, a bystander could see a person walk through the driver's car or a carpool spawn on top of it.

Three samples had no carpools. The eligibility check used all 96 nearby homes per restaurant at 1.42 m/s to distinguish the selected staff trips from the wider street network. A separate check tried every pairing of eligible stops along the sampled staff paths.

| Region | Walking trips | Other eligible routes out of 96 | Reason the crew walked |
| --- | ---: | ---: | --- |
| Northwest England | 6 | 17 | No pair of usable stops met the loop and minimum distance rules. |
| Gulf Coast | 6 | 34 | One trip had no qualifying pair. The other five saved at most 17.8 seconds in the slower direction, below the 18 second threshold. |
| Mid-Atlantic | 8 | 12 | No pair of usable stops met the loop and minimum distance rules. |

The schedule still chooses homes independently of transport. The diagnostic left pickup spacing, safety clearances, the 1,550 metre loop cap and the time requirement intact.

`node tools/three/check-city-commuters.mjs` runs two separate headless Godot clients against a temporary in-memory HTTP server. The driver and pedestrian sign in separately. Each reconstructs the Tokyo roster and commute from the survey and the same test clock. A stopped driver holds cook Inés Singh's carpool and a second car for 1.5 seconds. Both clients track the queue until the cook exits and walks from the curb to the host. In the initial single-car test, smoothing the reported stop on the observer produced a 0.505 metre difference and a 0.10 second delay. After the fix the two-car test agreed to within a millimetre through 674 samples at 50 ms intervals, including the same 3.70 second arrival delay on both clients. The test synchronizes receipt of street reports. Packet delay, different frame rates and late joins can still change locally simulated traffic.

Additional checks passed on 801,946 directed lanes, 6,336 comparisons against exhaustive traffic gaps, the regional passenger ride and 15 ride, guest parking and public room server tests.

`node tools/three/check-city-client.mjs --flood` drives through a mapped water edge on an isolated server. A confirmed flood returns the player and damaged vehicle to a free space at a nearby Relay. The server checks also retry the same incident after a lost response and verify a single charge.

Rendered observation on two installed clients remains open. Check dusk and rain, tyre contact on grades, curb clearance, an occupied crossing, the front door after shift change and the return drive after another player takes a bay.

### Wheel contact during motion

Each rolling tyre retains the four exact corner heights of its current terrain cell. Interpolation still follows the mesh diagonal. Crossing a cell boundary or changing the pad revision forces another lookup. A stationary car keeps its pose until the terrain changes or it moves. The traffic grid check compared 3,442 driving poses and 512 random samples to direct terrain queries, alongside the 6,336 braking comparisons. The cached and direct heights agreed. Traffic and vehicle poses remain local to each client.

## Passing another resident on the pavement

The local travel planner builds the distance table, walking speed, turning points and passing offsets on its worker. A straight run of ordinary 4.5 m pavement segments now has two travel lines 0.76 m apart. The offset tapers back to the mapped route before bends, intersections, doorways and narrow approaches. Only an active walk keeps its changing delay and current clock position. The server still owns job assignments and shift rosters.

The 13-region walker check sampled 905 two-way positions and 82 arrivals, including 24 carpool queues and 51 waits at crossings. The independent Tokyo clients in `check-city-commuters.mjs` also agreed at 674 samples and measured a 3.70 second delay on both sides. Neither exercise simulates variable network latency.

### Loading walkers on a turn

A pedestrian on the pavement ahead gets priority over a distant one behind the camera. People within 10 m still have priority from any direction. Every fourth choice takes the oldest waiting request. Drivers, passengers and special views keep distance ordering because mirrors and external viewpoints can see behind the player. Only workers get a street name label. Player labels use their existing visibility rules.

A second wardrobe can decode during the current fitting. Shared cuts wait for the first wardrobe to install them. If its wearer leaves early, the next import picks up the missing work. The queue carries no live actors. The main thread admits one resident at a time and checks a 450 µs allowance between decoded cuts. One costly cut can still exceed the allowance. The animation test removes the leading walker before their rig is ready, checks that a named worker with identical clothing still finishes loading, and verifies that the first actor leaves no label or partial rig behind.

For a delayed clearance, run `node tools/three/check-city-commuters.mjs --late`. The clients still send and receive the real presence reports over loopback, but the pedestrian holds the departure packet for six 50 ms ticks. Both clients kept the same six assignments and the same scheduled arrival, 22,742 seconds after midnight. The driver saw the worker reach the host 3.70 seconds late and the pedestrian saw 4.00 seconds. The maximum simultaneous difference between queue positions was 3.030 m. After accounting for the 300 ms hold, the trajectories agreed to within a millimetre over 674 and 680 samples. The test ensures the second car cannot leave while the driver's report still occupies its lane. It does not establish that two computers with jitter, loss or differing frame rates will agree.

With `--late --varied`, the driver advances at 60 Hz. The observer varies from 20 to 160 Hz. Both sample at common 50 ms boundaries. The two processes saw 676 and 682 samples. The actual delays were 3.80 and 4.10 seconds, including the 300 ms of delayed clearance on the observer. After allowing for that delay the largest position difference was 5.8 cm. Both walked Inés Singh to the host. This is loopback HTTP with a deliberate hold on the second client's packet.

## Joining a stopped queue and losing the clearance report

Run `node tools/three/check-city-commuters.mjs --join --missed --varied`. The observer opens a city session only after the driver's stopped pose reaches the API. The first run failed at admission. The moving-traffic exclusion circle suppressed the scheduled carpool behind a stationary car. A scheduled carpool can now join the same lane behind a stopped driver when the projected bumpers have at least 10 cm clearance. Normal traffic, moving drivers, pedestrians, crossing vehicles and a 5 cm gap still fail that admission check. No carpool positions or extra messages were added to the server.

Two 4.4.1 clients on loopback saw Inés Singh, six local commute assignments and 676 / 684 samples. The observer ignored the entire first clearance response and requested fresh presence eight 50 ms ticks later. The car behind the carpool stopped and followed again. Both observed the final walk to the host. Delay was 3.80 / 4.20 s. Peak position difference was 4.389 m during catch-up and 0.349 m after aligning the clearance ticks. Both simulations begin on the same roster clock. This does not reconstruct an arbitrary history of earlier roadblocks. Repeat on separate connections.

## Shared passing traffic models

The local traffic controller retains unpainted packed geometry, keyed by fleet model and trim. Instances own their transforms, wheels, paint and brake state. The packaged Tokyo run `run/world-pass/review/pack-12/jp-kanto.json` loaded 12 templates and reused them 140 times. It kept 42 visible car nodes at the daytime pavement stop and 35 at night. The cache is local to one active controller and stores no player vehicles.

Use `--during --varied --missed` to join 300 ms after the first blocked report. The initial implementation still failed that case because the scheduled centre had advanced into the driver's footprint. A carpool can now step back along its circuit to a 15 cm bumper gap only behind a same-direction stopped car. Never go back past pickup, and recheck every obstacle and the projected extents at the new heading. No change to the ordinary traffic spacing rule. The delayed join reproduced the 0.40 s clearance difference with a 0.349 m maximum aligned difference, including the following vehicle after it stopped. In all three runs both clients walked the scheduled worker to the same host.

The headless traffic sweep exercised 801,946 lanes in 13 surveys with no failures. It checks that traffic nodes disappear and leave the simulation immediately, that a full fleet spans multiple cleanup frames, and that the queue and its frame callback go away without further movement.
