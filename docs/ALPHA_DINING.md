# Alpha 2 multiplayer dinner checks

Each test creates a disposable SQLite world, starts an HTTP and WebSocket host on an ephemeral loopback port and signs in a separate account for each role. The harness uses a controlled dinner clock, stocked kitchen, fixed incidents and positioning at actual work points. It advances supporting crew tasks or NPC work directly. Players under test use the authenticated command queue and their own snapshots. The host uses the same local control API as the Windows panel.

## What the checks cover

| Item | Scenario | Verified result |
| --- | --- | --- |
| NET-01 | Two employees race for one glass, then race for the same check while the diner remains online. Drop the winner’s connection after payment commits and before acknowledgment. | One claimant, one glass carried and delivered, one completed payment and one diner debit survive retry. |
| NET-03 | Disconnect on the drink line of a partially finished greeting. Return before relief claims it, disconnect again and return after relief takes over. | The first worker keeps the original duty slot, completed step and tip. Retrying the greeting leaves XP, cash, reputation and scored work unchanged. The substitute rings the order at the POS. |
| NET-05 | Send a private message in a room with three clients, retry, mute the sender and change shifts. Kick, ban, search offline, unban and reconnect from the host controls. | The third socket never receives the private text. A kick invalidates the session. A ban prevents login until removed. The mute persists until the recipient lifts it. |
| SHIFT-10 | Call a server, let the order deadline expire, leave the chair during service, return, sip hot coffee and a cold drink rapidly, then request the check before food. Separately let an unserved order reach an hour. | The employee sees the gesture and absence. One default order wins over late input. Hot and cold cooldowns block further sips. The two drinks cost $5.20. The missed visit closes and refunds its undelivered drink once. |
| SHIFT-11 | A manager loses the acknowledgment for a $12 house credit on an $18 tab. Retry after reconnect, attempt another intervention and check the manager’s personal report after clock-out. | The old print expires. A replacement shows $6, matching the diner’s wallet. The restaurant pays once and the manager’s report retains the original offer even without a scored task. A fully covered check can settle at $0. |
| SHIFT-12 | At an NPC restaurant, serve two sodas, a shared $5.51 salad, two burgers, cake and a third soda through the tablet. Settle two checks after a 10% discount and retry. Repeat a split with two independently signed-in diners. | The $74.44 dinner becomes $67.00 split into $31.11 and $35.89. The players’ separate $6.01 and $3.97 orders become $5.41 and $3.57. Both receipts, the payment terminal, wallet entries and one server gratuity per party reconcile to the cent. |

## Billing behavior

Player diners authorize spending through their own menus. Employee bar add-ons remain available for NPC tabs. A diner prepays the quoted amount and receives their share of a discount or manager credit at settlement. The net bill uses the same whole-cent allocation on the printed check and in each wallet. The house pays for a manager’s offer once, and the diner’s credit cannot exceed the value of served items. A second paid adjustment is blocked. An apology remains available after a discount. Expiration returns the full price of any undelivered item separately. Dining rewards use the amount actually paid. Gratuities remain simulation-funded and use the settled check as their basis.

## Checks after reopening a world

Four tests reopen SQLite copies of the settled world and repeat payment and closure. They verify that the recorded bills, wallet balances and personal shift histories survive without another credit. For two players, a $9.98 tab yields $8.98 in sales after the discount. For the manager case, the owner statement shows $18 in sales and one $12 recovery expense. The statements reconcile opening cash, sales, labor, expenses, debt payments and closing cash.

A player dining with an NPC companion sees only the delivered $32.46 of their order until the second plate arrives. The $58.92 table then settles at $53.03 after a 10% discount. The player receives $3.24 in their wallet, pays $29.22 and leaves the companion with a $23.81 share. The owner sees two covers and $53.03 in sales.

Another run simulates a wet-floor fall while an employee carries the companion’s plate and no replacement stock remains. A 10% discount on the delivered $32.46 yields $29.21. The POS, gratuity basis, wallet, sale ledger and one-cover owner statement all agree. Player visits use delivered menu prices for sales. Fully simulated tables retain regional demand, quality and rush pricing.

## Repeat locally

```powershell
npm.cmd run build:server
node --test tests/alpha-network.test.mjs tests/alpha-dining.test.mjs
$godot = ".\run\godot\Godot_v4.4.1-stable_win64_console.exe"
& $godot --headless --path apps/client-godot --script ../../tests/alpha-dining.gd
& $godot --headless --path apps/client-godot --script ../../tools/three/check-shift-report.gd
```

All eleven loopback cases passed as part of a 300-test server check covering dining, service, career, remakes, refusals and settlement. Both headless Godot checks passed, including the guest menu, receipt, locked offer and shift report controls. Godot logged a Windows root certificate store startup error in the sandbox. These checks use no external HTTPS endpoint.

The server tests use protocol clients and the panel API. Desktop rendering, Windows panel clicks, public Internet latency and sustained player capacity are outside these checks.
