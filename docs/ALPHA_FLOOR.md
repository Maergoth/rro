# Alpha 2 dinner service on the floor

## How it plays

Two servers can reach the same party. The first greeting earns the tip, and the assigned server gets a single handoff when someone else covers. Hover or use arrow keys to read the seated guest's reaction and choose two lines. A portrait handles practice and cases where the camera cannot see the guest.

Step away from a terminal or tablet to release the task. An unsent seat order can resume on that shift for the same character, party, course, seat list and menu. The draft lives in the open shift panel and disappears when that panel is destroyed. It contains the player's selections only. Re-entering at the POS deliberately clears the order. The restaurant computer can now put coffee, tea and soda on the same menu by replacing separate drink slots. Each recipe can appear only once. Default menus are unchanged.

## Verification

[The floor tests](../tests/alpha-floor.test.mjs) use a disposable Harbor Light career with a host, two servers, a bartender, a manager and NPCs. They run the service commands directly, control the clock, place staff within reach, and set up specific orders, stock and incidents. The [client replay](../tools/three/check-alpha-service.gd) passes the corresponding employee snapshots through Godot's floor, HUD, printer and tray code. The [interaction drill](../tools/three/check-alpha-floor.gd) exercises a seated party and both order interfaces in Godot. [The multiplayer checks](ALPHA_DINING.md) cover socket delivery and reconnects separately.

| Item | Result |
| --- | --- |
| SHIFT-02 | Mixed table sizes were balanced. During escort, a manual reassignment changed both open maps, preserved their selection and updated the section color key. The NPC skipped a blocked table. The player seated it with the flag intact. Every seat received one menu, even after a duplicate attempt. |
| SHIFT-03 | Two competing greetings produced one winner, one tip owner and one notification for the assigned server. A duplicate snapshot stayed quiet. Another employee helped without taking the tip. The actual diner smiled and frowned as choices changed. Finishing or releasing the task restored the face. |
| SHIFT-04 | On both devices the player entered seat 2, stepped away, resumed, entered seat 1, corrected seat 2 and retried a rejected send. Both devices produced the same corrected order. Changed parties, seats, courses or menus invalidated the draft. The kitchen received each entrée once, and the bar received each mixed drink once. Incomplete seats and repeated submissions could not create extra charges. |
| SHIFT-05 | One age refusal produced no charge. Espresso and soda went to the counter. Two peach teas went through the service well. The printer played its positional cue once. The slip stayed visible through preparation and cleared at pickup. A second handoff of a claimed glass failed. |
| SHIFT-09 | A failed handoff left the item on the tray. A wrong seat triggered a guest correction. Two trips incurred no penalty at 60,000 ms and one penalty at 60,001 ms. During snapshot replay, camera yaw and pitch from −1.35 to +1.23 radians kept the loaded tray level. Two visible glasses became one, then the empty tray cleared. |
| SHIFT-14 | A stack left behind prevented reset. Tests exercised both winners of a host versus NPC reset, one release, one review and unloading at the dish pit. The [mop contention test](../tests/npc-pit-carry.test.mjs) checked player priority, NPC interruption and return to the bay. Abandoned cooking stopped earning progress after closing. |

## Repeat locally

From the repository root, use a console Godot 4.4.1 binary and a separate scratch directory.

```powershell
npm.cmd run build:server
$env:RRO_FLOOR_CAPTURE = (New-Item -ItemType Directory -Force -Path 'run/alpha-floor/frames').FullName
$cases = Get-ChildItem tests -Filter '*.test.mjs' | Where-Object {
    $_.Name -match '^(alpha-floor|bar|blocked-seating|burners|cleanup|drink-pickup|floor-access|host-|menu|npc-pit-carry|server-tips|table-blocks|visit-menu)'
}
node --test --test-concurrency=2 --test-reporter=spec $cases.FullName
$env:GODOT = (Resolve-Path 'run/godot/Godot_v4.4.1-stable_win64_console.exe').Path
$env:APPDATA = (New-Item -ItemType Directory -Force -Path 'run/alpha-floor/client').FullName
$env:LOCALAPPDATA = $env:APPDATA
$env:HOME = $env:APPDATA
& $env:GODOT --headless --path apps/client-godot --audio-driver Dummy --script ../../tools/three/check-alpha-service.gd -- $env:RRO_FLOOR_CAPTURE
foreach ($name in 'alpha-floor','greeting-handoffs','order-pad','tableside','tray-carry','bar-printer','bar-work','bar-well','hot-drinks','dish-pit') {
    & $env:GODOT --headless --path apps/client-godot --audio-driver Dummy --script "../../tools/three/check-$name.gd"
}
node tools/three/drink-tray-fixture.mjs
```

The targeted server run passed 255 tests including eight floor cases, with no skips. Both new Godot checks and the nine supporting checks passed. The separate tray fixture delivered to parties of 1, 4 and 16 and refilled seat 16. The sandbox reported a Windows certificate store startup error. These offline checks do not use HTTPS.

Local test output lives under `run/alpha-floor/` in `server-tests.log`, `drink-tray.log`, `frames/{seating,drinks}.json` and each drill's `check.log`. A separate approved 1600 × 900 render on the RTX 5090 passed. The five captures in `run/repo-verify/floor-render/` show the two facial reactions, the selected line and the corrected tickets on the tablet and terminal. The choices left the guest's face clear. Seat 1 showed a burger and seat 2 a medium rare steak on both devices. The rendering check covered the greeting and order controls. Printer and tray verification used the headless scene and audio events. These checks do not measure Internet latency or sustained player capacity.
