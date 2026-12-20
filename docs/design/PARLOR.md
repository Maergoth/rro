# Parlor games

The first player to use a cabinet hosts it. Other people nearby can open the same cabinet and watch. A restaurant guest must leave their chair first. At home, a visitor can play with ordinary visit access, even without permission to move furniture.

## Starting a match

* Choose **Pass & play** at the table or dartboard to share one device.
* On a second device, open the same cabinet, select the rules and choose **Ask to play** for a free game or **Offer** to propose a stake. The host sees the applicant's name, game and price per player. Accepting starts a fresh match with the host going first. A request lasts 20 seconds and can be canceled. A decline has an eight-second cooldown. Additional visitors can watch.
* In nine-ball, hit the lowest ball first. A legal pot keeps the turn. Three consecutive fouls by one player lose the rack. In eight-ball, the first legal pot after the break assigns solids and stripes. Clear your group before sinking the eight. An early eight loses, except on the break when the eight is spotted again. After a foul, click the felt to place the cue ball.
* In 301, throw up to three darts and then click **Pass to player** or press Space. A bust restores the score at the start of the visit. Finish on a double or the bull.
* In High Tide, each player gets one ball and up to 90 seconds. The higher score wins. A tie returns each player's stake.
* Both players must agree to a free rematch. Every paid match needs a new offer. **End match** returns the host to solo play. **Leave** or Escape closes the game.

## High Tide pinball

Solo play gives you three balls. Hold **Space**, **Down** or the **Launch** button to pull the spring. Release to shoot. The mint mark on the power gauge helps aim for the top lane. Pass down through its posts for 750 points once per launch. The first four seconds of a fresh ball are protected. If it drains during a save, you can relaunch that ball without spending another. The free relaunch starts without protection.

| Flipper | Mouse | Keyboard |
| --- | --- | --- |
| Left | Left click | Left Shift, A or Left arrow |
| Right | Right click | Right Shift, D or Right arrow |

During play, either mouse button works anywhere on the cabinet. You can hold both flippers independently. Let a flipper return to rest before pressing it again to move the lit BAY letters one position in that direction.

* **Light the bay.** Each buoy lights its letter and scores 300. Completing BAY scores 2,500 on that hit and raises the multiplier by one, up to 5×. The new multiplier applies to subsequent hits.
* **Start a beacon run.** Knock down targets 1, 2 and 3 in any order for 500 each. A hit on either rail drops the matching number on both sides. You then have 12 seconds of play to hit the glowing buoy. If time runs out, the targets rise again.
* **Collect the jackpot.** Aim for A first, then B, then Y, repeating that order. The jackpot adds 5,000 to the scoring hit and grows by 1,000 per win to a maximum of 8,000 before the multiplier. Each win also gives you at least three seconds of ball save.

The buoys kick at different angles. The lower slingshots score 75 and aim upfield. If the ball bounces between them three times in a row, the last sling feeds it back to the flippers.

## Wagers

Each player can put up $5, $25 or $100 in earned game cash. The world verifies both players' consent, funds and eligibility. Alternate characters on one wallet cannot bet against each other. The opening grant alone does not qualify. Each account can have one outstanding wager. Accepting debits both stakes in one transaction. Declining and unaffordable offers leave both balances alone.

The winner receives the entire pot. Leaving or timing out after play starts forfeits to a present opponent. If nobody played, both players disconnected, an unrelated owner removed access or the server restarted mid-game, the stakes go back to their owners. The world consumes each hold once during settlement or recovery. Finish a match or forfeit before editing the room or removing an opponent's access.

## Session boundaries

The existing cabinet endpoint checks the session, visit or shift, floor, working fixture and distance. A seat request belongs to a specific observer at that cabinet. The host must accept that specific request while the applicant is still present. Every open issues a new lease. A delayed close cannot release a newer lease.

Each new match or return to solo increments an epoch. Each handoff advances a turn serial. The world checks the active participant, epoch and serial before scoring an input. A pool stroke sends the cue position, angle and power. Observers can replay the stroke locally, including a late arrival who gets the opening positions and elapsed time. The final world positions reconcile any drift. Darts sends the aim and release power. Pinball sends compact runs of button states. The world bounds progress by elapsed time and verifies results.

A shot or dart resets a 90-second inactivity limit, with a warning during the last 15 seconds. A peer lease expires after 5.5 seconds of missing updates. If the second player leaves or disconnects, the host returns to solo. Reopening requires fresh approval. Incomplete games do not resume across a new lease or server restart.

Solo play without observers uses a one-second heartbeat. Only players who open the cabinet subscribe to it. Matches advance on demand. Legacy clients can exchange poses for free matches only.

## Headless verification

After compiling the server, run the following from the repository root. If Godot 4.4 is outside PATH, use the console executable's path in place of `godot` and set `GODOT` to that path for the Node integration checks. Each integration run uses an in-memory database and an ephemeral loopback port.

```
godot --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-parlor-pinball.gd
node --test tests/parlor.test.mjs tests/pinball.test.mjs
node tools/three/check-parlor.mjs
node tools/three/check-parlor.mjs --online
node tools/three/check-parlor.mjs --restaurant
```

The online fixture runs two independently authenticated clients in one headless scene tree. It exercises actual UI presses, a complete rack, rematch votes, darts handoffs, leaving and rejoining. The server tests separately cover out-of-turn submissions, stale leases, revoked access, expiry, competing observers and cabinet failure.

The pinball checks exercise all 182 launch strengths, the former repeating slingshot path, independent flippers, focus loss, spectator updates and timed jackpots. To compare client prediction against server results every 40 physics steps, set `RRO_PINBALL_TRACES` to the same absolute, writable JSON file for the Godot and Node checks. The Godot check writes the file and the Node test reads it.
