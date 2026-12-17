# Dinner rush at the 256-seat restaurants

## What happened at Harbor Light

The archived Cook shift accounts for all 38 refund reviews in the 49-review history. It produced 48 reviews. Within ten minutes of opening, 50 parties with 126 guests arrived. Hosts seated the last of them about twelve minutes after the doors opened.

The regional draw accelerated arrivals up to sixfold for a big dining room. At the stand, parties of four or fewer skipped the kitchen check. Those groups represent 91.5% of normal walk-ins. Larger parties saw only the current heat queue and sides. Guests still waiting for greetings, drinks, ordering or prep were invisible to that check.

The room had 22 burners. With one player occupying a Cook slot, the five experienced NPC cooks could tend 15 mains at once. The heat queue peaked at 111 unfinished plates. Of 79 refusals, 75 happened at the grill, including 59 that had never fired. Two more happened at plating and two during delivery. Refund credits on paid checks totaled $2,238.96. The shift lost $1,482.19.

## How NPCs decide

1. Count working burners and how many pans the cooks on duty can tend. Use the smaller count. Each human Cook contributes one pan to the forecast. Actual play still uses the normal station limits.
2. Weight each enabled entrée's standard heat stages by planned daily sales. Divide 900 seconds of staffed pan time by that average cook time. Reserve one third for prep, sides, remakes and trips away from the line. Round down to a whole guest. Owner-run houses with two staffed pans can handle the opening five because small groups share plates there.
3. Spread ordinary arrivals according to how many diners just arrived. Check the last 15 minutes of actual seatings plus committed escorts and waiting groups. The same task records cover human seats, manager relief, multiple hosts and restarts. A large party can use an idle window and still faces the stand's two-round burner and side check.
4. Pause when the heat queue exceeds staffed pans by more than a quarter of the seating target, rounded up. Also pause if a dish spends a full cook cycle waiting for prep, a first firing or plating. Active heating counts toward capacity without triggering the wait check.
5. A group that can't enter can try a different eligible house before reserving a table, spending regional demand or starting its visit clock here. A human host can take one waiting group at a time above target. Player visits and ongoing escorts keep their normal rules. The 30-minute item deadline, credits, satisfaction and review scoring are unchanged.

## Repeatable comparison

Run from the repository root with Node 25. The replay uses an in-memory career, a seeded local 6 PM dinner, real crew movement and one idle human Server. It runs five minutes of prep before the reported service time. Each comparison uses seed 42. The draw sequence can diverge once a different party is admitted.

```powershell
npm.cmd run build:server
node --no-warnings tools/three/npc-throughput.mjs chesapeake 105 42 --settle
node --no-warnings tools/three/npc-throughput.mjs harbor 105 42 --settle
```

| Metric | Chesapeake before | Chesapeake after | Harbor Light before | Harbor Light after |
| --- | ---: | ---: | ---: | ---: |
| Most guests seated in any 15 minutes | 126 | 25 | 129 | 28 |
| Outstanding heat tickets at minute 30 | 109 | 7 | 112 | 16 |
| Refused items | 101 | 0 | 93 | 0 |
| Reviews with refunds | 19 / 38 | 0 / 41 | 16 / 33 | 0 / 46 |
| Mean stars | 2.61 | 3.89 | 2.80 | 3.73 |
| Successful timed food trays | 99 | 104 | 106 | 120 |
| 90th percentile food wait | 25m 55s | 15m 30s | 25m 42s | 15m 32s |
| Guests departed after paying by minute 105 | 85 | 86 | 78 | 99 |

The optional `--settle` flag clocks out the last employee at the cutoff. Guests still waiting to pay can affect the final ledger. The service counts above precede this step. Chesapeake closed at a loss of $821.84 before pacing and a profit of $144.09 afterward, including labor and closing expenses.

Two further runs used different seeds. `harbor 120 7 --settle --cook` put the idle player in a Cook slot. Harbor Light seated 161 guests with zero refused items across 49 reviews. `chesapeake 150 197 --settle` seated 207 guests and recorded 63 reviews with zero refusals. That shift earned $618.36. Individual results depend on demand, stock, staffing and the timing of closing.

For a regression check, compare the seat peak, remaining queue, refused items, paid guests and successful deliveries together. A lower refund count alone can also result from starving the dining room.
