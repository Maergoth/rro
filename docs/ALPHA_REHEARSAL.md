# Alpha 2 kitchen, home and Windows checks

These are local checks for the [Alpha 2 acceptance list](ALPHA_BACKLOG.md). The [multiplayer dinner](ALPHA_DINING.md), [floor service](ALPHA_FLOOR.md) and [career and money](ALPHA_CAREER.md) reports cover the other new checks. No playtest accounts, public servers or production saves are involved.

## Kitchen

| Item | What happened |
| --- | --- |
| SHIFT-06 | A $17.50 supply order bought one ready steak and one whole cut. Reserving the last portion blocked the second party. Slicing produced three usable portions and two scraps. Retrying the purchase and cut changed neither the stock nor the charge. Both parties ate. After close, ready stock equaled four minus the number of steaks actually cooked. Each used steak offset $3.50 of prepaid ingredients on the supply bill. |
| SHIFT-08 | Two cooked mains waited for a salad. The pass showed **Waiting for sides** and identified the missing side. A premature attempt failed. The chef finished the pair, returned one serving for quality and inspected the replacement. The original plate and a repeated scoring attempt could not earn a second result. The physical board produced nine drag inputs across the pair and the single remake. Both loaded trays left the pass while their contents stayed visible to the carrier. |

The [stock test](../tests/whole-cuts.test.mjs) counts extra portions diners request. The [remake test](../tests/spilled-food.test.mjs) can save the actual task snapshots for the [Godot inspection board](../tools/three/check-alpha-pass.gd). The client derives the missing side and pickup state from data it already receives.

## Housing and travel

| Item | What happened |
| --- | --- |
| HOME-02 | A friend moved a chair upstairs. The owner revoked the key and built in first person downstairs and overhead upstairs. In each view the owner bought a $75 lamp, rotated it, moved it and submitted a stale price. Both rejections kept the draft. Retrying and reopening on a new client left the original chair and two lamps at the chosen coordinates, each rotated 90°. The total debit was $150. The builder and layout tests separately reject overlaps, obstructed routes and excess items. |
| HOME-03 | The 80-piece estate rejected an 81st lamp without charging. Five contributing lamps capped Dexterity at +0.5. Moving one preserved the bonus. Packing down to four reduced it to +0.4. Restoring the same item brought it back to +0.5 without a new purchase. Selling the home removed the bonus. The visit and household checks also exercise wardrobe limits and privacy. |
| HOME-05 | A client traveled to work, clocked in, clocked out and returned to the curb on foot. Space had no effect there. A fresh client resumed at the same doorway with the same vehicle and parking position. The player boarded, started a manual trip, opened the map and skipped home. The map released the cursor. The restaurant subscription and abandoned scene were gone. |

The [home visit](../tools/three/check-home-visits.mjs) and [commute](../tools/three/check-commute-live.mjs) checks start temporary loopback servers. The Godot clients use simulated input. The housing tests inspect the stored layout and wallet in addition to the rendered scene state.

## Player experience and installation

**CORE-03 · Muted shift.** The HUD test saved custom role layouts, attempted an invalid save, reloaded, canceled edits and reset one role without losing the other. The saved server profile showed a coworker's Table 12 handoff, recovery instructions and low **Physical 17/130** on the left and **Mental 22/110** on the right. Both low meters have text labels. The keyboard drill covered interaction, menu navigation and Escape. A muted 1280 × 720 and 3840 × 2160 replay on an RTX 5090 used the OpenGL compatibility renderer. Both images were inspected for clipping and overlap. The [street material trial](performance/MULTITHREADING.md) covers cold first use separately.

**CORE-01 · Windows player and host.** The [updater rehearsal](../tests/update-retention-server.test.mjs) installed the Windows ZIPs built with the project packager. Both desktop launchers ran their self-tests. A headless [installed client](../tools/three/check-installed-account.gd) used the login form to create an account without a character name. The creator saved River and one starting skill. The roster showed River, and the account export contained the expected character and skill without a password or session token.

A deliberately invalid host configuration prevented the next build from starting. The launcher retained the working pointer. After restoring the configuration, the player received a truncated update, fell back to the installed package and logged in again. On the next successful update both launchers kept one active build. The same character, exported file, world database and host log history survived.

The local test used an empty Windows installation directory and a fresh user profile on one PC. The [clean-machine rehearsal](WINDOWS_RELEASES.md#rehearse-a-clean-installation) runs the same test on a fresh GitHub Windows runner. Both supply local copies of the same packages under two release IDs and replace GitHub transfer and world discovery with local fixtures. Live distribution, NVIDIA runtime rendering and a two-machine Internet session are separate checks. Some sandboxed Godot starts reported a Windows root certificate store error. The loopback traffic used no external HTTPS service.

## Reproduce

Start from a prepared checkout with the client assets and Godot 4.4.1. Run these in PowerShell from the repository root. The temporary profile keeps session data separate.

```powershell
npm.cmd run build:server
$run = (New-Item -ItemType Directory -Force -Path 'run/alpha-checks').FullName
$env:GODOT = (Resolve-Path 'run/godot/Godot_v4.4.1-stable_win64_console.exe').Path
$env:APPDATA = $run
$env:LOCALAPPDATA = $run
$env:RRO_PASS_REPLAY = Join-Path $run 'pass.json'
node --test tests/whole-cuts.test.mjs tests/spilled-food.test.mjs
& $env:GODOT --headless --path apps/client-godot --audio-driver Dummy --script ../../tools/three/check-alpha-pass.gd -- $env:RRO_PASS_REPLAY
node --test tests/housing.test.mjs tests/household.test.mjs tests/home-visits.test.mjs tests/finishes.test.mjs tests/floor-access.test.mjs tests/commute.test.mjs tests/starting-car.test.mjs tests/street-presence.test.mjs
node tools/three/home-fixtures.mjs
& $env:GODOT --headless --path apps/client-godot --audio-driver Dummy --script ../../tools/three/check-home-builder.gd
node tools/three/check-home-visits.mjs
node tools/three/check-commute-live.mjs
node tools/three/coworker-fixture.mjs --hud
node tools/three/coworker-fixture.mjs --bar
```

For the full Windows rehearsal, point `RRO_TEST_WINDOWS_PACKAGES` at the output directory of [share-windows.py](../tools/three/share-windows.py) containing both ZIPs, launcher script and metadata. Allow room there for two extracted clients and the temporary downloads. Run `node --test tests/update-retention-server.test.mjs`. Without that variable the Windows test runs the smaller server fixture. The [Windows guide](WINDOWS_RELEASES.md) covers the different release paths.

The optional rendered HUD check uses `node tools/three/coworker-fixture.mjs --bar --render` only when desktop rendering is explicitly requested. Inspect `run/models/shift-rush-1280.png` and `run/models/shift-rush-3840.png`. Automated runs stay headless.
