# V1 release gate

**[Alpha 3 playtest](ALPHA_3_CHANGES.md) · `0.3.0-alpha.3` · `rro.v1`**

The [46.1 release and pending verification](NEXT_PATCH.md) and [Windows operations guide](WINDOWS_RELEASES.md) separate a published package from the build the host is running. A green `test` revision has no automatic path to a live world.

The [December 20 Windows playtest](https://github.com/Maergoth/rro/releases/tag/playtest-50592022433-1) passed its [package checks](https://github.com/Maergoth/rro/actions/runs/50592022433). It bundles two Godot runtimes. The separately exported native client and full two-machine acceptance session below remain distinct gates for version 1.0. The latest [Linux check](LINUX.md) in this workflow was headless CI.

**Alpha 2 passed all 35 [acceptance checks](ALPHA_BACKLOG.md) on `develop`.** The [rehearsal notes](ALPHA_ROADMAP.md#verification-on-develop) describe the scenarios and test limits. Run `node tools/generate-alpha-backlog.mjs --check` for tracker consistency. The stricter `npm run check:alpha` includes [open manual reports](POLISH.md#alpha-2-follow-up). Integration goes through `test`. Only `master` publishes a new pair of Windows packages. The [published playtest results](design/PLAYTEST-DEC20.md) cover the earlier release.

## Current evidence

| Gate | Status | Evidence | Exit requirement |
|---|---|---|---|
| Clean V1 boundary | Pass | No V0 imports/routes/schema; release filter excludes `legacy/` | Keep compatibility tests explicitly negative |
| TypeScript server build | Pass | Strict `tsc`; declarations/source maps emitted | Keep Node 24 matrix green |
| Authentication | Pass (local alpha) | scrypt signup/login, digested tokens, expiry, logout, protected endpoints | Email verification, recovery, MFA, breach and security review for production |
| V1 database | Local pass | [Revision checks, journal and restore](WORLD_RECOVERY.md) with [fault tests](../tests/world-history.test.mjs) | Validate encrypted off-host backup and regional recovery before broader deployment |
| World seed | Pass | 6 countries, 13 regions, 650 addresses, 130 NPCs, tested 20% initial occupancy | Load-test regional subscriptions and contested placements before public launch |
| Seasonal content | Pass | Pack manifest, dated event, active demand/resource modifiers, temporary furniture | Live schedule/rollback/entitlement tooling |
| Shared shifts | Local pass | NPC coverage, recovery, shared dining by invitation and [mixed local rooms](performance/DEC20-SOAK.md) | Measure handoffs and busy rooms locally before raising limits. The Internet trial remains deferred. |
| Role workload | Catalog pass | Seven duties, 88 live activities, 16 challenge types. The 11 Owner rows serve design and compatibility purposes. | Rehearse across duties with real crews |
| Task authority | Pass | Server validates claim, owner role, phase action, timing, score, idempotency and reward | Exploit/automation detection and binary protocol |
| Failure and recovery | Local pass | Late or partial orders, returned drinks, recooks, sanitation, spills and guest feedback | Test service interruptions and human handoffs across machines |
| Guest rivalry | Pass (targeted slice) | Visiting local rivals spend earned cash to choose a live party task, one of five difficulty dimensions and three intensities; telegraphing, cooldown/caps, counterplay and upside are server-owned | Consent tiers, moderation, matchmaking, collusion controls and competition balance |
| Character creation | Local pass | Signup needs no character name. The creator assigns five stat points and one starter rank. The first vehicle, home and personal purchases follow in the world. | Check accessibility and interrupted setup on supported hardware |
| Skill web | Pass | [One character can reach 694](../tests/starter-ranks.test.mjs) by following the prerequisites for every single-purchase skill in all seven jobs. Reopening an upgraded save does not replay the milestone credit. | Recheck existing characters whenever the catalog changes |
| Role equipment | Catalog pass | 85 loaded entries across personal, shared and reward gear | Check attachment fit, permissions and role changes |
| Furniture economy | Catalog pass | 253 loaded furniture definitions, separate home construction charges and storage | Check turnover, financing and move-out with a staffed economy |
| Modular layout | Local pass | Restaurant layouts and multi-floor home building, doors, finishes, collision, costs, half-grid home placement and access controls | Rehearse concurrent edits on client machines |
| Modular art | Targeted pass | [Rendered outdoor materials](performance/MULTITHREADING.md#first-use-of-outdoor-materials) and selected 3D assets | Run visual acceptance across supported devices |
| Godot parse/type quality | Pass | Godot 4 engine-model GDScript analyzer reports 0 errors and 0 warnings | Keep as CI gate; CI also imports with a real editor |
| Godot execution | Pass within test scope | [Windows and Ubuntu CI](https://github.com/Maergoth/rro/actions/runs/50592022371) ran headless imports. Windows rendered checks included a 4K street run and targeted client captures. | Verify the full two-client scenario on target hardware |
| Windows playtest packages | Published baseline, local upgrade pass | Two published self-updating apps. [Additional retirement and rollback tests](../tests/update-retention-server.test.mjs) passed on develop | Check launcher UI across supported Windows versions |
| Versioned native export | Separate gate | [Export workflow](../.github/workflows/release.yml) and [Linux guide](LINUX.md) | Verify the exact exported files and complete the native acceptance session |
| Automated tests | Pass at `b825853` | 1,186 local passes and one optional skip. The installed voice bank was checked separately. | Repeat after fixes and retain the regression cases |
| Daily service bonus | Local pass | [Daily pool](design/PLAYTEST-DEC20.md#daily-service-bonus) and [coverage tests](../tests/service-bonus-staff.test.mjs) | Recheck at turnover with a full human crew |
| Responsiveness | Short local pass | [Mixed-room repeats](performance/DEC20-SOAK.md#repeatability-and-a-crowded-room) peaked at 33.65 and 31.93 ms. No ten-second interval reached 40 ms. | Watch fanout time. Remote player capacity remains unmeasured. |
| Accessibility | Production required | Non-color cues and data-driven input concept only | Requirements, remapping, screen reader, timing alternatives, disabled-player tests |
| Localization | Production required | Strings are not yet fully externalized | Localization architecture, fonts, RTL, terminology and functional QA |
| Security/trust | Production required | Local authority and rate/body limits exist | Threat model, MFA, signing, moderation, anti-cheat, pen test, privacy/compliance |
| Operations/SRE | Production required | Health and graceful local stop exist | Hosted SLOs, deployment, observability, on-call, DR, status and support tools |
| Gameplay coverage | Alpha 2 in progress | [Seven duties and guest play](ALPHA_ROADMAP.md#one-dinner-rush-seven-jobs) | Complete end-to-end service, including the bartender and diner |

## Automated command gate

Run the automated checks from a clean dependency install.

```bash
npm ci
npm run verify
```

The command checks the project in four stages.

1. [Validate the data files](../tools/validate-data.mjs), including 20% initial occupancy and the 4× clock. This step reads 234 furniture definitions from core, production and the summer pack. The [runtime catalog](ARCHITECTURE.md) loads 253 across all enabled packs.
2. Require zero GDScript errors and warnings. Check artwork, icons, 3D assets and the generated catalogs.
3. Generate data, art records and both Alpha 2 summaries, stage models and compile the server with strict TypeScript checks.
4. Run the Node tests for content, service, purchases, progression, housing, travel, identity, receipts, persistence and multiplayer.

For changes to the [offline economy planner](economy.html), run `node tools/playtest/economy.mjs --check` after the build. This separately checks that the page matches the server rules and exercises the forecast.

The [Windows playtest workflow](../.github/workflows/playtest-windows.yml) runs on matching changes to `master`. It imports and tests the packaged runtimes before publishing. The separate versioned export check uses the following commands.

```bash
npm run smoke:server
godot --headless --path apps/client-godot --editor --quit
godot --headless --path apps/client-godot --export-release "Windows Desktop" "build/windows/Rush & Revenue Online.exe"
npm run release
```

The release tool will not create a runtime-named client ZIP if the EXE is absent.

## Native acceptance session

Before promoting alpha to beta, record a complete session with two clients on separate machines. Use an isolated test world.

1. Start and stop the standalone server through the Windows control panel. Start it again.
2. Create two accounts, complete character creation and verify both can log back in.
3. Select a country and region. Compare restaurant statistics and resources.
4. Apply to a restaurant.
5. Join the same shift in two roles and watch NPC handoffs.
6. Move around equipment, check collisions, claim a task and complete all three phases.
7. Miss a service step, recover the item or request a recook. Verify the guest pays once.
8. Disconnect and rejoin. Check that claims and rewards appear only once.
9. Visit a local rival as a guest. Target a visible party task, choose a difficulty dimension and intensity, and verify the warning, response options, caps, rewards and review.
10. Buy, equip, unequip and use role items. Restart and confirm the saved loadout and quantities.
11. Found a restaurant. Paint zones, build walls and doors, and place different pieces of furniture. Check the effects on rating, workload and costs. Advance wear, repair, drag, rotate, sell and expand.
12. Restart both clients and the server. Check that accounts, world, layout and inventory persist.
13. Stop the server gracefully. Retain the test world and verify that the next update preserves the save and retires the inactive build.

## Promotion policy

- The **V1 source alpha** gate requires `npm run verify` and a recorded headless Godot import and launch.
- **V1 native alpha** adds a real exported client and the native acceptance session.
- **V1 beta** adds migrations, backups, reconnect, utility and inventory checks, accessibility review, a multi-client soak and restaurant tests with external players.
- **V1 production 1.0** requires signing and updates, security and privacy review, licenses and a software bill of materials, crash reporting, player support, monitoring, platform certification and resolution of launch blockers.
- **Alpha 2 (0.2)** uses the [active acceptance checks](ALPHA_BACKLOG.md). `npm run check:alpha` reports unfinished items. The [archived proposal](design/ALPHA-SCOPE-REVIEW.md) and production 1.0 criteria are outside this check.
