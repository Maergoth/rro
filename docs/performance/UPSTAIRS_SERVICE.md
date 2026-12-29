# Two-storey restaurant service

The development client now starts an upstairs employee at the server's elevation, including on the first snapshot after reconnect. A diner or colleague already partway along a stair edge can receive a new target on the landing. The playback path previously skipped the first turn or passed a stop halfway along an edge. Keeping those turns and ending at the reported position prevents the actor from cutting through the floor or hovering at the foot of the flight.

## Reproduce

Run from the repository root with an extracted Windows client containing both engines.

```powershell
npm run build:server
node tools/three/check-upstairs-service.mjs run/world-pass/alpha3-validated/local-client
```

For a fast check of a mid-flight reversal, landing turns and an isolated guest departure, run `tools/three/check-diner-stairs.gd` against `apps/client-godot` with the bundled Godot executable in headless mode. The related `check-diner-routes.gd` and `check-walk-playback.gd` checks cover ordinary routes.

## What the paired run covers

* The test commits a two-floor layout through the builder, stacks two tables at the same coordinates and blocks the lower one. The host stand, kitchen, pass and service station are downstairs. A server walks upstairs using movement commands. The manager is placed at the stand. The fixture stocks the pantry, advances prep and stops admissions after a single quiet pair arrives. Both guests order soda.
* Two isolated Godot processes use the current room and realtime client over loopback against an in-memory career server. The test advances the service clock by one second per tick and plays ten 100 ms actor steps per snapshot. Time advances in batches of eight ticks, waiting for both clients before the next batch.
* The NPC host leads both guests upstairs. The test checks their seats, glasses, plated food, a loaded tray crossing the stairs, split payment, table reset, both departures and the closed shift. It checks table separation, visible stair and rail meshes, active lights on each level and actor elevation in both rooms.
* At meal service a fresh upstairs process subscribes before the previous one disconnects. Its first snapshot must restore the employee on the upper floor and both diners seated, without replaying their arrival. A resume request after closing must fail.

## Result and remaining review

On development scripts with the standard and NVIDIA engines, the full run passed in 1,880 simulated seconds. Before the fix a guest missed the upper landing by about 8.5 cm and a colleague missed the lower landing by 12.2 cm. The largest observed vertical error after the fix was below 0.001 mm at the sampled positions, against a 1 mm threshold.

This is a same-machine headless check. The overlapping connection tests recovery while the session still exists. A full disconnect releases the station. Two installed clients still need a rendered walk through the shift to inspect light spill, rail clearance, clipping and lines of sight from both levels.
