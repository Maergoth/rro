# Parlor games

The first player to use a cabinet hosts it. Other people nearby can open the same cabinet and watch. A restaurant guest must leave their chair first. At home, a visitor can play with ordinary visit access, even without permission to move furniture.

## Starting a match

* Choose **Pass & play** at the table or dartboard to share one device.
* On a second device, open the same game and choose **Ask to play**. The host sees the applicant's name and can choose **Start match** or **Decline**. Accepting replaces the current game with a fresh two-player match, hosted player first. A request lasts 20 seconds and can be canceled. A decline has an eight-second cooldown.
* Additional visitors stay spectators. Pinball supports solo play and spectators.
* In nine-ball, a legal pot keeps the turn. Misses switch players. After a foul, click the felt to place the cue ball. Three consecutive fouls by one player lose the rack.
* In 301, throw up to three darts and then click **Pass to player** or press Space. A bust restores the score at the start of the visit. Finish on a double or the bull.
* Both players must agree to a rematch. **End match** returns the host to solo play. **Leave** or Escape closes the game. When the host leaves, the cabinet becomes available to the next player.

## Session boundaries

The existing cabinet endpoint checks the session, visit or shift, floor, working fixture and distance. A seat request belongs to a specific observer at that cabinet. The host must accept that specific request while the applicant is still present. Every open issues a new lease. A delayed close cannot release a newer lease.

Each new match or return to solo increments an epoch. Each handoff advances a turn serial. Only the active participant can send a frame for that epoch and serial. The server checks the frame structure and handoff phase. It transfers control with the final positions or scores, never an interpolated pose. Client input locks on the local turn change, including the interval before the server replies.

A shot or dart resets a 90-second inactivity limit, with a warning during the last 15 seconds. A peer lease expires after 5.5 seconds of missing updates. If the second player leaves or disconnects, the host returns to solo. Reopening requires fresh approval. Incomplete games do not resume across a new lease or server restart.

Only the client taking the shot runs the solver. Cabinet traffic carries compact numeric frames at up to six updates per second plus explicit actions. Solo play without observers uses a one-second heartbeat. Game results have no stakes, rewards or durable record. The server checks turn ownership but does not independently replay client physics or verify a win.

## Headless verification

After compiling the server, run the following from the repository root. Set `GODOT` to the Godot 4.4 console executable if it is outside PATH. Each integration run uses an in-memory database and an ephemeral loopback port.

```
node --test tests/parlor.test.mjs
node tools/three/check-parlor.mjs
node tools/three/check-parlor.mjs --online
node tools/three/check-parlor.mjs --restaurant
```

The online fixture runs two independently authenticated clients in one headless scene tree. It exercises actual UI presses, a complete rack, rematch votes, darts handoffs, leaving and rejoining. The server tests separately cover out-of-turn submissions, stale leases, revoked access, expiry, competing observers and cabinet failure.
