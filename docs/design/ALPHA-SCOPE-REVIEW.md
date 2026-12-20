# Alpha 2 scope review

The [current list](../ALPHA_FEATURES.md) replaces the [original 240 entries](https://github.com/Maergoth/rro/blob/db79d0d81c2ff5b2ec83db2cfd8e9d5ae61bc231/docs/V2_TEAM_BACKLOG.md). This is a record of the review. Only the [active checks](../ALPHA_BACKLOG.md) count toward the milestone.

**87 entries were cut as requirements.** For each of the other 153, the right column identifies the narrower player outcome that carries forward the useful part. A link does not carry forward every clause of the old item. Existing code and saved progress stay intact.

Five outcomes have their own checks for needs the earlier list overlooked. CHAR-02 covers the five player stats, CHAR-03 counts all learned ranks, PAY-01 checks real wages and bonuses, HOME-01 covers getting a home and HOME-03 covers daily use and furnishing bonuses. SHIFT-05 also gives bartending an explicit role beyond the old general beverage request.

The [old generator](https://github.com/Maergoth/rro/blob/db79d0d81c2ff5b2ec83db2cfd8e9d5ae61bc231/tools/generate-v2-backlog.mjs) assigned priority by list position, repeated a size pattern and chained adjacent tasks. Those assumptions no longer drive scheduling.

## Reasons for cuts

- **org** — Staffing, external reviews or operating a full studio. No headcount or purchasing requirement for this playtest.
- **process** — Internal production process. Keep existing development checks without a separate player milestone.
- **scale** — Large-scale deployment, regional failover or long infrastructure trials. No regional fleet is needed to prove one shared world.
- **measure** — Revisit only if measured load, storage or compatibility limits justify a separate project.
- **platform** — Extra tooling, marketplaces, store infrastructure or authoring platforms beyond distributing this game.
- **paperwork** — Detailed business administration, regulatory paperwork or specialist procedures beyond running one shift.
- **chain** — Multi-venue corporate governance and succession. Focus on playing and running one venue at a time.
- **niche** — Specialty simulation with little effect on the normal shift.
- **construction** — Engineering, permit and construction scheduling simulation beyond playable layout and access checks.
- **market** — Detailed supply chains, labor markets or competitor strategy beyond believable prices, demand and operating costs.
- **social** — Guild administration, organized events, endorsements or spectator services beyond meeting and playing with friends.
- **competitive** — Competitive leagues, opt-in challenge ladders or dedicated PvP systems beyond normal guest requests.
- **locale** — A full international release program. Keep existing language support and basic text readability.
- **analytics** — Experimentation programs, research databases or business intelligence beyond gameplay feedback and diagnostics.

## Decision for each original entry

### Production & Direction

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| PROD-001 | V2 pillars and kill criteria | Ratify the AAA hospitality, shared-crew, persistent-world, and fair-guest-conflict pillars with measurable kill criteria. | Cut · org |
| PROD-002 | Vertical-slice budget | Cost the eight-player dinner-rush vertical slice by discipline, vendor, hardware, and contingency. | Cut · org |
| PROD-003 | Feature ownership map | Assign a directly responsible owner and backup for every runtime, content, and operational domain. | Cut · org |
| PROD-004 | Milestone exit reviews | Create evidence-based concept, pre-production, alpha, beta, launch, and live gates. | Cut · org |
| PROD-005 | Risk register cadence | Maintain weekly technical, staffing, content, licensing, and schedule risks with triggers and mitigations. | Cut · org |
| PROD-006 | External playtest council | Recruit restaurant veterans and MMO raid leaders for recurring compensated reviews. | Cut · org |
| PROD-007 | Vendor and outsourcing plan | Define briefs, source-control boundaries, review SLAs, and acceptance standards for external teams. | Cut · org |
| PROD-008 | Post-launch capacity model | Staff a 24/7 live game, moderation, SRE, support, content, and economy operation. | Cut · org |

### Architecture & Developer Platform

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| ARCH-001 | Service boundary ADRs | Split identity, world, shift, economy, social, content, and telemetry responsibilities with versioned contracts. | Cut · scale |
| ARCH-002 | Repository ownership rules | Add CODEOWNERS, package boundaries, dependency rules, and architectural linting. | Cut · process |
| ARCH-003 | Schema evolution framework | Replace clean-start schema creation with forward-only migrations, verification, rollback drills, and compatibility windows. | Part → CORE-02 |
| ARCH-004 | Content schema compiler | Generate typed server and Godot bindings from versioned content schemas with actionable diagnostics. | Part → CORE-02 |
| ARCH-005 | Deterministic simulation harness | Run recorded shift inputs against pinned seeds and compare state hashes across builds. | Part → CORE-02 |
| ARCH-006 | Feature flag service | Target flags by environment, cohort, region, restaurant, and account with audited changes. | Cut · scale |
| ARCH-007 | Plugin SDK | Publish sandboxed extension points for subclasses, furniture packs, events, minigames, and server rules. | Cut · platform |
| ARCH-008 | Developer world snapshots | Create scrubbed, shareable world snapshots and one-click scenario restores for team debugging. | Cut · scale |

### Networking & Scale

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| NET-001 | Gateway and session routing | Route authenticated clients to region and shift authorities while preserving reconnect state. | Cut · scale |
| NET-002 | Interest management | Replicate only relevant restaurant rooms, entities, cues, and work queues at bounded bandwidth. | Part → NET-02 |
| NET-003 | Input sequencing | Add server tick numbers, client sequence IDs, acknowledgement windows, and duplicate suppression. | Part → NET-01 |
| NET-004 | Prediction and reconciliation | Predict top-down locomotion locally and reconcile against authoritative collision without rubber-banding. | Part → NET-01 |
| NET-005 | Snapshot delta codec | Replace full JSON snapshots with measured binary deltas, baselines, and recovery snapshots. | Cut · measure |
| NET-006 | Reconnect and role handoff | Restore presence, duty ownership, minigame phase, and queued intent after transient disconnects. | Part → NET-03 |
| NET-007 | Shift process isolation | Host busy restaurants in isolated workers with health transfer and crash containment. | Cut · measure |
| NET-008 | Regional shard orchestration | Place countries and regions across capacity pools while keeping travel and economy identities stable. | Cut · scale |
| NET-009 | Load-shed policies | Protect active service by degrading noncritical social, analytics, and browsing traffic first. | Part → NET-04 |
| NET-010 | Mass concurrency soak | Sustain target concurrent users, shifts, guests, and NPC roles through a 24-hour automated soak. | Cut · scale |

### Persistence & Data Integrity

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| DATA-001 | Production datastore selection | Benchmark and select transactional, cache, queue, object-store, and search technologies against MMO workloads. | Cut · measure |
| DATA-002 | World event journal | Persist append-only economic and shift facts that can reconstruct disputed outcomes. | Part → CORE-02 |
| DATA-003 | Atomic cross-service ledger | Guarantee idempotent player and restaurant money movements across retries and partial failures. | Part → NET-01 |
| DATA-004 | Backup and point-in-time restore | Automate encrypted backups and prove region-level recovery within RPO and RTO targets. | Part → CORE-02 |
| DATA-005 | Data retention policy | Classify account, gameplay, chat, moderation, telemetry, and payment records with deletion workflows. | Part → CORE-01 |
| DATA-006 | Corruption detector | Continuously validate referential, ledger, inventory, layout, and progression invariants. | Part → CORE-02 |
| DATA-007 | Hot/cold world storage | Archive dormant restaurant histories without breaking visits, reviews, or reactivation. | Cut · measure |
| DATA-008 | Player data export | Deliver authenticated portable account, character, purchase, and moderation-history exports. | Part → CORE-01 |

### Restaurant Simulation

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| SIM-001 | Canonical service state machine | Model arrival through departure with branches for courses, bar service, takeout, recovery, and abandonment. | Part → SHIFT-10 |
| SIM-002 | Menu item dependency graph | Resolve recipes, prep, equipment, station capacity, allergens, garnishes, holds, and substitutions. | Part → SHIFT-06 |
| SIM-003 | Ticket rail authority | Simulate seat-numbered modifiers, all-day counts, firing, holding, refires, and pickup synchronization. | Part → SHIFT-04 |
| SIM-004 | Physical inventory lots | Track quantity, unit, lot, expiration, storage location, temperature, and ownership for every product. | Part → SHIFT-06 |
| SIM-005 | Food safety simulation | Model time-temperature control, cross-contact, handwashing, sanitizer, pests, and corrective actions. | Part → SHIFT-14 |
| SIM-006 | Wear and maintenance | Degrade equipment by use, soil, heat, misuse, and maintenance quality with causal failures. | Part → PAY-03 |
| SIM-007 | Guest perception model | Convert observable moments and expectations into patience, satisfaction, memory, review, and return behavior. | Part → SHIFT-11 |
| SIM-008 | Urgency director | Pace recoverable incidents so every staffed role has pressure without manufactured impossibility. | Part → SHIFT-01 |
| SIM-009 | Shift settlement | Reconcile covers, checks, tips, wages, comps, waste, purchasing, utilities, reviews, and cash variance. | Part → PAY-03 |
| SIM-010 | Four-timescale audit | Verify every recipe, turn, break, delivery, decay, and session rule against the 4× clock and one-hour target. | Part → SHIFT-01 |

### Manager Role

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| MGR-001 | Manager operations board | Turn staffing, queues, breaks, 86s, incidents, and guest risk into a spatial triage interface. | Part → SHIFT-11 |
| MGR-002 | Labor and break paperwork | Model availability, labor targets, break law, call-outs, approvals, and signed exceptions. | Cut · paperwork |
| MGR-003 | Comp and void audit | Require evidence, authority limits, reason codes, guest follow-up, and drawer reconciliation. | Part → SHIFT-11 |
| MGR-004 | Inspection walk | Build HACCP, restroom, ingress, temperature, chemical, and corrective-action rounds. | Part → SHIFT-14 |
| MGR-005 | Coaching conversations | Branch feedback by evidence, tone, timing, skill gap, stress, and follow-through. | Cut · paperwork |
| MGR-006 | Incident command | Coordinate containment, guest care, documentation, vendor calls, and reopening decisions. | Part → SHIFT-11 |
| MGR-007 | Manager specialization pass | Add flow, people, and compliance subclasses with active techniques and team synergies. | Part → CHAR-04 |

### Owner Role

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| OWN-001 | Owner financial statements | Create playable P&L, cash flow, balance sheet, prime cost, and variance review. | Part → PAY-03 |
| OWN-002 | Lease and insurance desk | Negotiate clauses, renewals, claims, deductibles, inspections, and coverage tradeoffs. | Cut · paperwork |
| OWN-003 | Capital portfolio | Compare equipment, decor, maintenance, debt, marketing, and expansion by risk-adjusted return. | Cut · paperwork |
| OWN-004 | Vendor negotiation | Use volume, terms, quality, reliability, seasonality, and relationship history in contracts. | Cut · paperwork |
| OWN-005 | Menu engineering | Balance contribution margin, popularity, station load, waste, identity, and guest expectations. | Part → PAY-03 |
| OWN-006 | Multi-unit governance | Delegate standards, budgets, leaders, transfers, and interventions across a restaurant group. | Cut · chain |
| OWN-007 | Ownership succession | Support partnerships, buyouts, inheritance, receivership, closure, and sale without deleting history. | Cut · chain |

### Server Role

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| SRV-001 | Contextual greeting matrix | Branch greeting dialogue by reservation, occasion, wait, regular status, accessibility, and table mood. | Part → SHIFT-03 |
| SRV-002 | Beverage discovery | Model preference questions, responsible alcohol service, pacing, pairings, and refill attention. | Part → SHIFT-05 |
| SRV-003 | Seat-number order entry | Test memory, modifiers, allergy confirmation, coursing, POS navigation, and verbal readback. | Part → SHIFT-04 |
| SRV-004 | Section attention model | Make gaze, menus, glass levels, course state, conversation, and check cues readable without icons alone. | Part → SHIFT-03 |
| SRV-005 | Tray and route mastery | Simulate weight, balance, hot/cold separation, seat delivery, hazards, and full-hands routing. | Part → SHIFT-09 |
| SRV-006 | Two-bite check and recovery | Time check-ins, diagnose the actual problem, offer bounded remedies, and verify satisfaction. | Part → SHIFT-11 |
| SRV-007 | Payment and checkout | Handle split methods, gift cards, cash, tips, fraud cues, receipts, side work, and declared cash. | Part → SHIFT-12 |
| SRV-008 | Server specialization pass | Add fine-dining captain, high-volume server, sommelier, and banquet subclasses. | Part → CHAR-04 |

### Dishwasher Role

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| DSH-001 | Pit intake topology | Prioritize ware by downstream shortage, soil, material, breakage risk, and landing-zone congestion. | Part → SHIFT-13 |
| DSH-002 | Rack geometry game | Pack compatible pieces for spray exposure, drainage, capacity, and safe unloading. | Part → SHIFT-13 |
| DSH-003 | Chemistry control | Test concentration, temperature, contact time, water condition, and corrective dosing. | Cut · paperwork |
| DSH-004 | Cycle cadence | Coordinate scrape, soak, load, machine state, inspection, drying, and distribution without idle gaps. | Part → SHIFT-13 |
| DSH-005 | Pot and specialty ware | Add carbonized cookware, knives, wood, glass, silver, allergen tools, and fragile finishes. | Part → SHIFT-13 |
| DSH-006 | Machine maintenance | Diagnose arms, strainers, booster heat, pumps, scale, leaks, and safe lockout. | Part → SHIFT-13 |
| DSH-007 | Dish specialization pass | Add pit lead, steward, sanitation technician, and utility subclasses. | Part → CHAR-04 |

### Chef Role

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| CHF-001 | Chef line check | Inspect pars, labels, taste baselines, tools, safety, 86 risk, and station readiness. | Part → SHIFT-01 |
| CHF-002 | All-day rail control | Call, acknowledge, pace, hold, sell, refire, and synchronize an entire kitchen rail. | Part → SHIFT-08 |
| CHF-003 | Plate inspection | Judge temperature, doneness, portion, seasoning, garnish, allergen marking, and table completeness. | Part → SHIFT-08 |
| CHF-004 | Taste calibration | Compare samples against recipe intent while accounting for palate fatigue and product variance. | Cut · niche |
| CHF-005 | Yield and ordering | Reconcile forecast, edible yield, trim, waste, on-hand lots, lead time, and safety stock. | Part → SHIFT-06 |
| CHF-006 | Kitchen coaching | Diagnose technique versus system failures and choose real-time or post-shift intervention. | Part → SHIFT-11 |
| CHF-007 | Chef specialization pass | Add executive chef, sous chef, pastry chef, and chef de cuisine subclasses. | Part → CHAR-04 |

### Cook Role

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| COK-001 | FIFO product rotation | Receive, date, rotate, consolidate, flag, discard, and document lots by real storage rules. | Part → SHIFT-06 |
| COK-002 | Mise dependency plan | Sequence prep by downstream recipes, equipment, chilling, proofing, yield, and station par. | Part → SHIFT-06 |
| COK-003 | Knife and prep craft | Score safety, uniformity, yield, speed, tool care, and ergonomics across ingredients. | Part → SHIFT-06 |
| COK-004 | Multi-pan heat control | Manage burners, pan recovery, carryover, basting, resting, and simultaneous pickups. | Part → SHIFT-07 |
| COK-005 | Doneness sensory read | Combine time, touch, sound, aroma, visual state, and thermometer evidence. | Part → SHIFT-07 |
| COK-006 | Modifier and allergy lane | Separate tools, product, surfaces, communication, and verification for exceptional tickets. | Part → SHIFT-04 |
| COK-007 | Clean-as-you-go | Make wiping, tool reset, waste, floor hazards, and sanitizer part of station tempo. | Part → SHIFT-14 |
| COK-008 | Cook specialization pass | Add grill, sauté, garde manger, baker, prep, and production-cook subclasses. | Part → CHAR-04 |

### Host & Busser Role

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| HST-001 | Reservation graph | Fit promises, durations, table combinations, accessibility, server load, and walk-in reserve. | Part → SHIFT-02 |
| HST-002 | Wait forecast | Quote honest ranges from turn state, party constraints, no-shows, congestion, and kitchen pace. | Part → SHIFT-02 |
| HST-003 | Arrival dialogue | Handle names, delays, special occasions, seating needs, frustration, and expectation resets. | Part → SHIFT-02 |
| HST-004 | Seating topology | Balance sections and route cost while honoring table fit, fairness, and guest preference. | Part → SHIFT-02 |
| HST-005 | Pre-bus circuit | Read course state, conversation, hand signals, stack risk, and server handoff while routing. | Part → SHIFT-14 |
| HST-006 | Reset sequence | Clear, sanitize, dry, inspect, set, align, and release tables with material-specific rules. | Part → SHIFT-14 |
| HST-007 | Host/busser specialization pass | Add maître d’, reservationist, dining-room attendant, and banquet support subclasses. | Part → CHAR-04 |

### Minigame Platform

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| MINI-001 | Grammar runtime | Turn dialogue, orchestration, allocation, scheduling, evidence, diagnosis, memory, precision, packing, route, process, and construction into reusable runtime modules. | Cut · platform |
| MINI-002 | Difficulty composition | Scale cue density, simultaneity, ambiguity, motor demand, consequence, and recovery independently. | Part → CHAR-04 |
| MINI-003 | Failure taxonomy | Standardize partial failure, unsafe failure, recoverable failure, cascading failure, and abort outcomes. | Part → SHIFT-11 |
| MINI-004 | World-context binding | Feed minigames actual guests, tickets, items, tools, layouts, paperwork, and causal history. | Part → SHIFT-04 |
| MINI-005 | Multiplayer handoff | Let coworkers observe, assist, take over, or receive the result without duplicating authority. | Part → NET-03 |
| MINI-006 | Accessibility transforms | Offer motor, timing, color, reading, audio, and cognitive alternatives without removing decisions. | Part → CORE-03 |
| MINI-007 | Authoring preview | Give designers hot reload, seeded scenarios, input recording, scoring traces, and consequence inspection. | Cut · platform |
| MINI-008 | Minigame telemetry | Measure choice, hesitation, retries, abandonment, accessibility mode, outcome, and downstream effect. | Part → CHAR-04 |
| MINI-009 | Anti-repetition director | Rotate equivalent activity variants while preserving role workload and operational truth. | Part → SHIFT-07 |
| MINI-010 | Certification suite | Require deterministic, network, save/load, accessibility, localization, and exploit tests for every new minigame. | Cut · process |

### Restaurant Construction

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| BUILD-001 | Room and lease parcels | Represent irregular shells, lease lines, exterior access, easements, columns, windows, and expansion parcels. | Part → HOME-02 |
| BUILD-002 | Utility network solver | Route power, gas, water, drain, ventilation, grease, data, and fire systems with capacity and code checks. | Cut · construction |
| BUILD-003 | Flow simulation heatmap | Preview staff routes, crossings, congestion, travel time, noise, sightlines, and guest exposure. | Cut · construction |
| BUILD-004 | Code and clearance validator | Enforce exits, aisle width, accessibility, hood, hand sink, chemical, restroom, and occupancy requirements. | Part → HOME-02 |
| BUILD-005 | Construction phases | Schedule demolition, rough-in, inspection, delivery, install, punch list, downtime, and cost overrun. | Cut · construction |
| BUILD-006 | Blueprint collaboration | Support co-owner cursors, proposals, comments, permissions, diff, vote, and rollback. | Part → HOME-04 |
| BUILD-007 | Furniture socket system | Snap chairs, table combinations, shelving, smallwares, decor, lighting, and service accessories. | Part → HOME-02 |
| BUILD-008 | Material wear and cleaning | Connect surfaces to slip, stain, noise, sanitation, maintenance, and replacement behavior. | Part → SHIFT-14 |
| BUILD-009 | Prefab and template library | Save, tag, share, validate, and version player-authored room modules and layouts. | Cut · platform |
| BUILD-010 | Builder controller parity | Deliver precise mouse, keyboard, controller, touchpad, undo, multiselect, copy, and accessibility workflows. | Part → HOME-02 |

### Economy, Markets & Logistics

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| ECON-001 | Regional supply pools | Clear finite produce, seafood, meat, dry goods, labor, fuel, sanitation, and contractor capacity by region. | Cut · market |
| ECON-002 | Supplier catalog | Model quality, consistency, minimums, lead times, substitutions, recalls, terms, and relationship reputation. | Part → SHIFT-06 |
| ECON-003 | Purchase order workflow | Forecast, draft, approve, transmit, receive, reconcile, dispute, and pay real orders. | Part → SHIFT-06 |
| ECON-004 | Delivery routing | Simulate docks, delivery windows, cold chain, missed drops, traffic, fuel, and receiving labor. | Cut · market |
| ECON-005 | Labor market | Price role skill, availability, scheduling preference, commute, reputation, benefits, and regional scarcity. | Part → PAY-03 |
| ECON-006 | Dynamic demand | Generate covers from concept, price, capacity, reviews, season, events, competition, weather, and loyalty. | Part → PAY-04 |
| ECON-007 | Inflation and sinks | Balance wages, ingredients, leases, utilities, maintenance, taxes, fees, decor, travel, and luxury visits. | Part → PAY-02 |
| ECON-008 | Market abuse controls | Detect collusion, wash trades, mule accounts, price manipulation, duplication, and refund fraud. | Part → NET-01 |
| ECON-009 | Economy simulation lab | Run millions of agent-days with cohort dashboards, inequality measures, and sink/source attribution. | Cut · scale |
| ECON-010 | Receivership and bankruptcy | Create fair warning, restructuring, sale, closure, creditor, employee, and historical-record outcomes. | Part → PAY-04 |

### NPCs & World Ecology

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| NPC-001 | NPC role agents | Give every role perception, work selection, skill, stress, handoff, failure, and learning behavior. | Part → SHIFT-01 |
| NPC-002 | Human handoff policy | Transfer NPC duty state to joining players without resets, duplicate work, or silent consequences. | Part → NET-03 |
| NPC-003 | Guest population | Generate grounded preferences, budgets, schedules, occasions, cultures, accessibility needs, and memory. | Part → SHIFT-10 |
| NPC-004 | Restaurant birth director | Seed new NPC concepts from regional gaps, available parcels, capital, trends, and founder traits. | Part → PAY-04 |
| NPC-005 | Restaurant failure ecology | Let weak NPC businesses restructure, close permanently, sell assets, and leave discoverable history. | Part → PAY-04 |
| NPC-006 | Competitor strategy | Allow NPC owners to alter menu, price, staffing, marketing, sourcing, hours, and expansion based on evidence. | Cut · market |
| NPC-007 | Crew relationships | Model trust, conflict, mentoring, regular shifts, turnover, references, and poaching across restaurants. | Cut · niche |
| NPC-008 | AI explainability | Expose why an NPC chose, failed, quit, reviewed, purchased, or closed through inspectable facts. | Part → SHIFT-11 |
| NPC-009 | Offline world budget | Simulate dormant regions at lower fidelity while preserving economically equivalent outcomes. | Part → NET-04 |

### Social & MMO Systems

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| SOC-001 | Friends and presence | Support privacy-aware friends, recent crew, blocks, rich presence, join permissions, and invitations. | Part → NET-05 |
| SOC-002 | Restaurant crews | Create persistent rosters, ranks, schedules, standards, shared goals, applications, and audit history. | Cut · social |
| SOC-003 | Voice and text chat | Add spatial, party, crew, region, and direct channels with moderation, transcription controls, and accessibility. | Part → NET-05 |
| SOC-004 | Shift finder | Match role, skill, time, language, style, mentorship, latency, and accessibility preferences. | Part → CHAR-01 |
| SOC-005 | Reputation references | Let verified coworkers and employers issue bounded, appealable endorsements grounded in shared shifts. | Cut · social |
| SOC-006 | Mentorship contracts | Reward structured teaching without boosting, coercion, or exploitative unpaid-role play. | Cut · social |
| SOC-007 | Regional associations | Enable restaurant groups to coordinate events, standards, purchasing, and competitions under antitrust limits. | Cut · social |
| SOC-008 | Player events calendar | Schedule tastings, openings, tournaments, training, and private services with capacity and reminders. | Cut · social |
| SOC-009 | Spectator and replay | Watch consented shifts with delayed data, role overlays, privacy controls, and teachable bookmarks. | Cut · social |
| SOC-010 | Community governance | Define report, vote, ownership dispute, inactive leader, name, and shared-asset procedures. | Part → NET-05 |

### Guest Influence & Competition

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| PVP-001 | Guest challenge budget | Price legitimate complexity by character economy, visit context, cooldown, and staff reward. | Cut · competitive |
| PVP-002 | Consent and matchmaking | Let restaurants opt into challenge tiers, events, and private practice without enabling harassment. | Cut · competitive |
| PVP-003 | Fair request catalog | Author allergies, celebrations, pacing, splits, pairings, accessibility, tasting, and recovery scenarios. | Part → SHIFT-04 |
| PVP-004 | Guest objective deck | Give visitors positive goals such as discovery, hospitality testing, collecting, socializing, and spending. | Part → SHIFT-10 |
| PVP-005 | Staff counterplay | Surface request intent, authority, timing, collaboration, recovery, and bounded refusal options. | Part → SHIFT-11 |
| PVP-006 | Review integrity | Prevent revenge reviews, brigading, self-review, undisclosed collusion, and unverifiable claims. | Part → SHIFT-11 |
| PVP-007 | Regional competitions | Score service leagues and restaurant cups on normalized demand, complexity, quality, safety, and profit. | Cut · competitive |
| PVP-008 | Abuse response | Detect repeated targeting, slurs, grief patterns, stalking, economic transfer, and coordinated disruption. | Part → NET-05 |

### Content & Live Operations

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| LIVE-001 | Season calendar service | Schedule, stage, validate, preview, launch, pause, extend, and retire events by region and cohort. | Cut · platform |
| LIVE-002 | Furniture pack pipeline | Ship themed modular sets with LODs, sockets, modifiers, prices, wear, localization, and licensing metadata. | Cut · platform |
| LIVE-003 | Subclass pack pipeline | Add roles through inherited permissions, activities, skills, animations, equipment, and matchmaking tags. | Cut · platform |
| LIVE-004 | Restaurant concept packs | Bundle menus, recipes, equipment, decor, guest expectations, supply needs, and tutorials. | Cut · platform |
| LIVE-005 | Live balance console | Adjust bounded data values with review, simulation forecast, audit log, rollback, and player-facing notes. | Cut · platform |
| LIVE-006 | Event authoring tools | Compose quests, modifiers, world props, vendors, rewards, dialogue, incidents, and success metrics. | Cut · platform |
| LIVE-007 | Content dependency scanner | Block missing assets, cyclic inheritance, expired references, schema drift, and unsafe removals. | Part → CORE-02 |
| LIVE-008 | Hotfix channel | Deliver signed data-only fixes separately from executable patches with version pinning and rollback. | Cut · platform |
| LIVE-009 | Archive and recurrence | Preserve event provenance and safely rerun past seasons with updated rewards and rules. | Cut · platform |

### Native Client & UX

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| CLI-001 | Production scene architecture | Replace the V1 dynamic UI shell with maintainable Godot scenes, presenters, navigation, and state stores. | Cut · process |
| CLI-002 | Input abstraction | Support remappable keyboard, mouse, controller, Steam Input, and accessibility devices in every screen. | Part → CORE-03 |
| CLI-003 | World map production pass | Build a performant 3D tactical globe with country selection, regional overlays, events, resources, and travel. | Part → HOME-05 |
| CLI-004 | Restaurant camera | Deliver occlusion, zoom, room focus, floor switching, follow, free camera, and readable urgency framing. | Part → HOME-02 |
| CLI-005 | World cue language | Communicate ownership, responsibility, risk, urgency, handoff, accessibility, and interaction range without clutter. | Part → CORE-03 |
| CLI-006 | HUD customization | Let players resize, move, filter, save, and role-swap panels while preserving critical safety cues. | Part → CORE-03 |
| CLI-007 | Reconnect UX | Explain network state, preserve input, show authority recovery, and avoid duplicate player actions. | Part → NET-03 |
| CLI-008 | Tutorial and certification | Teach restaurant truth and MMO collaboration through role-specific practice, assessment, and recertification. | Part → CHAR-04 |
| CLI-009 | Settings account portability | Sync graphics, audio, input, accessibility, social, and privacy settings with device overrides. | Cut · platform |
| CLI-010 | Low-spec scalability | Define CPU, GPU, memory, disk, and network tiers with measured visual and simulation degradation. | Part → NET-04 |

### Art, Animation & VFX

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| ART-001 | Visual target bible | Lock top-down proportions, materials, lighting, silhouette, readability, color, density, and cultural reference standards. | Part → CORE-03 |
| ART-002 | Modular character system | Build inclusive bodies, faces, hair, skin, mobility aids, outfits, accessories, color zones, and role PPE. | Part → CHAR-01 |
| ART-003 | Locomotion set | Animate eight-way walk, run, carry, push, pull, turn, stop, squeeze, slip, recover, and fatigue. | Part → CORE-03 |
| ART-004 | Role interaction library | Create tool- and station-aware cooking, serving, washing, cleaning, paperwork, hosting, and management actions. | Part → CORE-03 |
| ART-005 | Object modular kit | Produce grid-safe furniture, equipment, decor, walls, floors, doors, utilities, damage, soil, and upgrade states. | Part → HOME-02 |
| ART-006 | Food presentation pipeline | Represent ingredients, prep states, cooking transitions, plating layers, defects, steam, and spoilage. | Part → SHIFT-08 |
| ART-007 | Urgency VFX language | Show heat, spills, smoke, grease, water, breakage, pests, contamination, and safe containment without visual spam. | Part → SHIFT-14 |
| ART-008 | Lighting and ambience | Support time, weather, fixtures, windows, emergency states, mood, visibility, and performance budgets. | Part → CORE-03 |
| ART-009 | LOD and atlas pipeline | Automate import, pivots, sockets, atlases, variants, LODs, collision, thumbnails, and validation. | Cut · measure |
| ART-010 | Cultural art review | Review regional architecture, uniforms, food, signage, symbols, and decor with paid subject experts. | Cut · org |

### Audio

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| AUD-001 | Restaurant soundscape | Layer crowd, HVAC, kitchen, dish pit, street, music, weather, and room acoustics by live state. | Part → CORE-03 |
| AUD-002 | Role action audio | Create material-, tool-, speed-, quality-, and failure-aware sounds for every repeated interaction. | Part → CORE-03 |
| AUD-003 | Operational callouts | Make behind, corner, hot, sharp, hands, pickup, 86, heard, and emergency calls spatial and readable. | Part → CORE-03 |
| AUD-004 | Adaptive score | Move between prep, open, rush, recovery, close, success, and failure without masking operational cues. | Cut · niche |
| AUD-005 | Audio accessibility | Caption directional cues, visualize critical sound classes, and expose independent dynamic-range controls. | Part → CORE-03 |
| AUD-006 | Voice pipeline | Define casting, recording, localization, runtime assembly, consent, moderation, and AI-voice prohibitions. | Cut · org |

### Accessibility & Localization

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| ACC-001 | Accessibility requirements | Set WCAG-informed and game-specific motor, vision, hearing, cognitive, speech, and fatigue targets. | Part → CORE-03 |
| ACC-002 | Timing alternatives | Offer pause-safe practice, widened windows, rhythm alternatives, and decision-equivalent assist modes. | Part → CHAR-04 |
| ACC-003 | Color and contrast | Validate cues across color-vision profiles, HDR, low vision, glare, and customizable palettes. | Part → CORE-03 |
| ACC-004 | Screen reader semantics | Expose menus, work queues, paperwork, builder state, maps, chat, and results through accessible structure. | Part → CORE-03 |
| ACC-005 | Localization architecture | Externalize text, units, dates, currencies, names, layouts, fonts, plural rules, and content-pack strings. | Cut · locale |
| ACC-006 | Restaurant terminology review | Use region-appropriate job, ingredient, safety, and service terminology without flattening differences. | Cut · locale |
| ACC-007 | RTL and complex scripts | Support bidirectional layout, shaping, line breaking, input, search, and mixed operational notation. | Cut · locale |
| ACC-008 | Accessibility playtest lab | Run recurring paid tests with disabled players and publish issue ownership and closure evidence. | Cut · org |

### Platform, Launcher & Release

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| PLAT-001 | Signed native launcher | Replace HTA/VBS developer controls with a signed, accessible launcher and local-world service manager. | Part → CORE-01 |
| PLAT-002 | Differential patcher | Download signed chunk manifests, verify hashes, repair installs, resume, rollback, and limit bandwidth. | Part → CORE-01 |
| PLAT-003 | Client crash reporter | Capture consented dumps, logs, hardware, build, and session correlation with privacy scrubbing. | Part → CORE-03 |
| PLAT-004 | Server deployment artifact | Build minimal signed containers and local binaries with SBOM, provenance, health, and rollback metadata. | Part → CORE-01 |
| PLAT-005 | Code signing | Protect Windows executables, installer, updater, crash tools, and release manifests with rotated keys. | Cut · platform |
| PLAT-006 | Installer and uninstall | Install per-user safely, preserve or remove world data by explicit choice, and leave no background services. | Part → CORE-01 |
| PLAT-007 | Environment promotion | Promote immutable builds through dev, integration, staging, certification, canary, and production. | Cut · process |
| PLAT-008 | Store platform integration | Implement entitlements, invites, rich presence, achievements, overlay, cloud settings, and compliance per store. | Cut · platform |
| PLAT-009 | Release rollback drill | Prove executable, content, schema, server, and economy rollback paths on a production-like environment. | Part → CORE-01 |
| PLAT-010 | Open-source notice automation | Generate complete per-artifact licenses, SBOMs, source offers, and attribution screens. | Part → CORE-01 |

### Security, Trust & Safety

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| SEC-001 | Threat model | Model account, economy, authority, chat, modding, launcher, supply-chain, privacy, and insider threats. | Part → CORE-02 |
| SEC-002 | Authentication hardening | Add verified email, MFA, device sessions, breach checks, recovery, revocation, and suspicious-login response. | Part → CORE-01 |
| SEC-003 | Authorization policy | Centralize owner, manager, employee, guest, moderator, support, liveops, and service permissions. | Part → NET-01 |
| SEC-004 | Anti-cheat signals | Detect impossible movement, action timing, task authority, automation, memory tampering, and replay abuse server-side. | Part → NET-01 |
| SEC-005 | Secure content signing | Sign manifests, packs, scripts, schemas, and hotfixes; reject downgrade and substitution attacks. | Cut · platform |
| SEC-006 | Secrets and key management | Store, rotate, audit, and least-privilege database, signing, payment, moderation, and service credentials. | Part → CORE-01 |
| SEC-007 | Moderation case system | Unify reports, evidence, chat, replays, sanctions, appeals, privacy access, and moderator accountability. | Part → NET-05 |
| SEC-008 | Penetration and abuse testing | Commission recurring external tests across API, client, launcher, economy, social, and operations. | Cut · org |

### Quality, Performance & Certification

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| QA-001 | Test pyramid | Define unit, property, simulation, contract, integration, client, soak, compatibility, and exploratory ownership. | Cut · process |
| QA-002 | Restaurant scenario suite | Automate normal, rush, call-out, outage, allergy, spill, injury, inspection, closure, and recovery shifts. | Part → SHIFT-11 |
| QA-003 | Role expert acceptance | Require paid role veterans to score authenticity, workload, terminology, consequence, and fun. | Cut · org |
| QA-004 | Network chaos lab | Inject latency, loss, duplication, reordering, disconnect, region failover, and partial service failure. | Part → NET-03 |
| QA-005 | Economy exploit suite | Fuzz trades, refunds, retries, inventory, closures, transfers, events, and cross-service ledger edges. | Part → NET-01 |
| QA-006 | Performance budgets | Gate frame, simulation, server tick, query, replication, memory, load, patch, and startup targets. | Part → NET-04 |
| QA-007 | Hardware compatibility | Cover supported CPU, GPU, RAM, storage, display, controller, audio, network, and OS matrices. | Cut · measure |
| QA-008 | Save upgrade matrix | Upgrade representative worlds and accounts from every supported production schema/content combination. | Part → CORE-02 |
| QA-009 | Localization functional QA | Verify clipping, fonts, input, sorting, units, speech, screenshots, and culturally sensitive content. | Cut · locale |
| QA-010 | Launch certification war room | Track blockers, ownership, evidence, rollback, customer support, status, and executive go/no-go. | Cut · org |

### Analytics & Research

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| ANL-001 | Event taxonomy | Define privacy-reviewed account, world, shift, role, minigame, economy, social, content, and performance events. | Cut · analytics |
| ANL-002 | Experiment platform | Assign cohorts, guardrails, exposure, attribution, significance, stopping, and audit across live features. | Cut · analytics |
| ANL-003 | Role workload dashboard | Measure idle time, queue pressure, off-role work, failures, recovery, handoffs, stress, and retention. | Part → CHAR-04 |
| ANL-004 | Restaurant health model | Explain demand, margin, sanitation, reviews, staffing, logistics, capital, and closure risk without opaque punishment. | Part → PAY-03 |
| ANL-005 | Economy source/sink dashboard | Trace currency, item, labor, ingredient, and capacity creation, transfer, hoarding, and destruction. | Part → PAY-03 |
| ANL-006 | Accessibility outcomes | Measure adoption, completion, frustration, retention, and parity without inferring disability. | Cut · analytics |
| ANL-007 | Research repository | Index playtests, interviews, surveys, support, telemetry, decisions, and follow-up by feature and cohort. | Cut · analytics |

### Operations & SRE

| Original ID | Original title | Original request | Decision |
|---|---|---|---|
| OPS-001 | Service-level objectives | Set availability, latency, durability, tick, reconnect, matchmaking, chat, patch, and support SLOs. | Part → NET-04 |
| OPS-002 | Observability standard | Correlate client, gateway, service, shift, database, queue, economy, and deploy telemetry with bounded cost. | Part → NET-04 |
| OPS-003 | On-call and escalation | Create rotations, severity, ownership, paging, handoff, incident command, and executive communication. | Cut · org |
| OPS-004 | Runbook library | Document degraded regions, stuck shifts, ledger lag, auth outage, bad content, exploit, and rollback procedures. | Part → CORE-02 |
| OPS-005 | Capacity forecasting | Forecast concurrency, shifts, entities, bandwidth, storage, events, releases, and regional growth. | Part → NET-04 |
| OPS-006 | Disaster recovery exercise | Lose a region and prove traffic, state, ledger, backup, communication, and recovery objectives. | Cut · scale |
| OPS-007 | Game status service | Publish region, login, shift, social, store, patch, incident, and maintenance status independently. | Cut · scale |
| OPS-008 | Cost allocation | Attribute infrastructure and vendor cost by region, feature, environment, event, and cohort. | Cut · analytics |
| OPS-009 | Support tooling | Give least-privilege account, shift, purchase, restaurant, moderation, and recovery views with audit logs. | Part → NET-05 |
| OPS-010 | Live incident postmortems | Publish blameless timelines, contributing factors, player impact, corrective owners, and verification. | Cut · org |
