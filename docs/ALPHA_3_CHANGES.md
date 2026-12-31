# Alpha 3 playtest

Game version `0.3.0-alpha.3` uses the existing `rro.v1` network and save family. The two Windows launchers display the separate build and attempt number. Match the host and client before testing. The previous [Alpha 2 tracker](ALPHA_BACKLOG.md) remains the historical scope of its 35 checks.

For the [46.1 packages and subsequent changes](NEXT_PATCH.md), see the [restart checklist](NEXT_PATCH.md#december-31-restart-handoff). The tests below refer to 44.1. Its online status does not identify the build running today.

## Shared world verification · December 28, 2026

The [Windows release](https://github.com/Maergoth/rro/releases/tag/playtest-52363936005-1) and [production checks](https://github.com/Maergoth/rro/actions/runs/52363936018) passed for `58b7ea5`. The [packaging run](https://github.com/Maergoth/rro/actions/runs/52363936005) verified the client and server as `0.3.0-alpha.3+build.44.1`.

The operator's dashboard capture showed **Online**, **World 44.1** and **Launcher 44.1**. The live health check returned `ok` with protocol `rro.v1`, 123 seconds of uptime and the same content hash as the packaged server. The dashboard established the build numbers. The health check established reachability.

All 1,644 local tests passed. The Windows rehearsal retained the character and logs through a failed startup, fallback and successful update. The packaged two-player ride passed on one machine, including the driver, passenger and exit sequence. Joining from two separate installed clients remains open.

## Reproduce the 44.1 playtest routes

1. At **17 Shiro Way in Tokyo**, walk in from the pavement, run upstairs, reverse halfway and descend. The shared stairs should always be there. Only nearby private rooms need to load. Test a second player coming the other way and reconnect from an upstairs landing.
2. At **151 Danneel Street in New Orleans**, walk from the desk chair to the kitchen and bath. Look under the bed and rug for blue patches on the floor. Check that appliances face the room and the desk faces its seat. Fit a door near a corner and a T junction, undo it, then save, reload and walk through both ways. Check a previously edited home as well as the stock layouts. See [home plans](HOME_PLANS.md).
3. Drive through a busy street, turn a corner and stop beside a property. Check traffic gaps, wheel contact on slopes, pedestrians in mirrors and the transition to walking. A sudden turn toward a building must leave the wall solid.
4. In Tokyo, walk past an apartment entrance in daylight and after dark. Check the timber screen, bronze eave, sign and lit passage to the right. Look down a side street to compare the glazing on the towers and surrounding blocks. No added rim lighting.

## Work behind this build

- Traffic reuses exact terrain samples and a local index of nearby cars. [Frame analysis](CITY_FRAME_PLAN.md) separates preliminary measurements from the remaining slow frames. The 240 FPS goal includes consistent frame times.
- Driving gives expensive building parts and their final upload separate turns. A close approach takes priority over background work. A single upload or emergency completion can still exceed the target frame time.
- Local sidewalk walkers skip the apartment stair search. Distant walkers behind the on-foot camera advance their stride without writing every pose. Nearby people, shared players, restaurant steps and mirrors retain the full checks.
- Tower and infill glass now share shaded window reveals, inset blinds, attenuated transoms and a stylized reflected skyline in the existing street shader. The Japanese apartment base uses batched timber, coated metal and warm light under the eave. Upper floors share the same shell while rooms stream.

## Verification and limits

Run `npm run verify` first. With the headless Godot executable in `GODOT`, run `node tools/three/check-city-walkers.mjs` for routes, poses and reversals, and `node tools/three/check-city-lateral.mjs` for house orientation, staged construction, collisions and fast stair changes. Keep the [Windows package checks](V1_RELEASE_GATE.md) separate from source checks.

Packaged Vulkan review covered the furnished terrace at 151 Danneel Street, the stair tower at 17 Shiro Way and the surrounding streets in daylight and at dusk. The interior reviews isolated each building. Street captures excluded moving traffic and people. A complete in-world street review, two installed players and longer live service remain playtest work. Earlier local performance figures predate the final staging, pedestrian and glazing changes. This build makes no new claim about sustained frame rate.
