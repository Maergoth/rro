# Content packs, subclasses, seasons, and furniture

Rush & Revenue Online treats stable content IDs as part of the persistent world contract. The V1 compiler reads enabled packs from `packages/game-data/manifest.json`, resolves their definitions into one deterministic registry, and publishes a SHA-256 content hash to clients.

The current compiler covers repository-authored packs. The roadmap tracks the broader plugin SDK separately.

## Current capabilities

| Content type | V1 status |
|---|---|
| Base roles | [Content loading](../apps/server/src/content.ts) exposes seven playable jobs. Owner remains a property relationship. |
| Base-role progression | Each playable job has 28 three-rank passive skills in four activity groups. [Mastery](../apps/server/src/mastery.ts) adds 12 three-rank active abilities across the catalog. The [shared skill web](../apps/server/src/web-talents.ts) adds ten one-rank passives per job. The current 278 skills allow 694 learned ranks. |
| Activities/minigame phases | The 99 generated rows in `core/activities.json` use 12 design grammars. Removing 11 Owner rows leaves [88 live activities](ACTIVITIES.md#activity-directory) across 16 challenge types. |
| Furniture/decor | Additive pack definitions with persistent IDs and placement dimensions |
| Construction surfaces/walls | Core data in `core/construction.json` |
| Appearance | Core silhouettes/palettes in `core/appearance.json` |
| Seasonal events | Additive dated modifiers loaded from enabled packs |
| Subclass inheritance | Server resolver supports parent role permissions/tags/skills/activities |
| TypeScript and Godot bindings | Generated role and activity constants, labels and schema enums feed the roster, task titles and meal progression. |
| Activation | Rebuild compatible packages and restart. Hot activation and signed downloads remain future work. |
| Save compatibility | The compiler blocks removal of recorded IDs and furniture resizing. A developer must supply any necessary save migration. |

## Manifest

`packages/game-data/manifest.json` lists the available packs and controls activation.

```json
{
  "schemaVersion": 1,
  "packs": [
    { "id": "core-hospitality", "directory": "core", "enabled": true },
    { "id": "summer-street-fair", "directory": "seasonal/summer-street-fair", "enabled": true }
  ]
}
```

Each directory has a `pack.json` that identifies its version and dependencies.

```json
{
  "id": "summer-street-fair",
  "label": "Summer Street Fair",
  "version": "1.0.0",
  "type": "seasonal",
  "schemaVersion": 1,
  "priority": 20,
  "dependencies": ["core-hospitality"]
}
```

The [scanner](../apps/server/src/content-scan.ts) validates enabled packs before the server builds the registry. Each pack ID must match its activation record. Directories must stay inside the data root. Use a three-part numeric version. The resolver follows manifest order. Priority is descriptive and repeated IDs within the same family are errors.

The core pack must be enabled. Every pack can reference core definitions. Declare any other pack you reference in `dependencies`, using the providing pack's ID. A dependency must be enabled, even when it appears later in the manifest. List incompatible packs in `conflicts`. The scanner reports missing dependencies, conflicts, cycles and expired packs. Optional `expiresAt` applies to the entire pack. Use dated events inside a permanent pack for collectible items that must remain available to saved worlds.

## Schema and generated code

[content-v1.json](../packages/game-data/schemas/content-v1.json) defines the versioned record formats, accepted files and enumerations. The scanner checks required fields and rejects unknown fields on declared records. A trailing `?` on a field name makes it optional. A trailing `?` on a type permits null. `[]` denotes an array, `map:` a dictionary keyed by ID, `#role` a role ID declaration and `@role` a reference to a role. Numeric literals specify exact format versions. Opaque fields marked `object` receive a shape check only.

The [generator](../tools/content-bindings.mjs) emits [TypeScript](../apps/server/src/content-bindings.ts) and [GDScript](../apps/client-godot/scripts/content_bindings.gd). Both derive the same playable role and activity IDs, excluding the historical Owner job. The server uses the generated values in [meal sequencing](../apps/server/src/meal-sequence.ts). Godot uses them for [task titles](../apps/client-godot/scripts/activity_round.gd) and [character roles](../apps/client-godot/scripts/character_list.gd).

The build checks nonempty furniture previews, equipment icons, guest voice banks and construction floor and wall assets. The standalone server validates the data and the generated contract digest at startup without installing client art. The digest covers the schema, role labels, activity bindings and referenced asset paths. It is separate from the runtime registry hash returned to clients. The network protocol remains `rro.v1`.

## Stable-ID rules

1. Use lowercase kebab-case IDs with a clear namespace when a pack may be third-party.
2. Never use array position, filename order, display label, or translated text as identity.
3. Do not repurpose an existing ID for a mechanically different item.
4. Do not silently remove an ID that a character, layout, shift, or ledger can reference.
5. Keep dimensions and rotations compatible with existing saved placements unless a migration is supplied.
6. Treat permission, price, modifier, and event changes as balance changes requiring release notes and tests.
7. Treat a content hash change as an explicit client/server compatibility change even when the protocol remains `rro.v1`.

[The compatibility ledger](../packages/game-data/schemas/persistent-ids.v1.json) records authored IDs, furniture dimensions and prior seasonal links. Disabling a pack that supplies recorded IDs triggers the same check as deleting those definitions. Keep historical definitions available. When a migration is necessary, test it on a copy of an older world before changing the ledger. The scanner checks this ledger without opening player databases. It cannot detect repurposed IDs, inspect live saves or validate every object created by gameplay code.

## Furniture or decoration pack

Add an array of definitions to `furniture.json` in an enabled pack directory. One record might look like this.

```json
{
  "id": "pastry-display-marble",
  "name": "Marble Pastry Display",
  "category": "Decor",
  "style": "Heritage",
  "tier": "premium",
  "costCents": 185000,
  "width": 3,
  "height": 1,
  "symbol": "P",
  "assetId": "pastry-display",
  "upkeepCents": 740,
  "durability": 90,
  "utilities": ["power"],
  "stats": { "ambience": 8, "revenue": 4, "storage": 2 },
  "tags": ["pastry", "display", "guest-facing"],
  "contentPackId": "pastry-house"
}
```

Required runtime fields are `id`, `name`, `category`, `style`, `costCents`, `width`, `height`, `symbol`, and `stats`. Production definitions should also provide `assetId`, tier, upkeep, durability, utilities, tags, and pack provenance.

Price and power should generally rise together, but not as a single linear “best item” ladder. Premium equipment can buy throughput, precision, comfort, durability, energy efficiency, storage, safety, or ambience. It should also have an operational footprint, upkeep, utility, cleaning, or maintenance tradeoff. Decor is a first-class category and may influence ambience, acoustics, comfort, identity, traffic, or cleaning without pretending to cook food.

Supply a preview at `apps/client-godot/assets/objects/generated/<assetId>.png`. The scanner uses the furniture ID when `assetId` is omitted. Inspect the model, collision, sockets and interaction states separately. Checking the preview file cannot establish their visual quality or fit.

## Seasonal event pack

Each event definition has an explicit time window.

```json
{
  "id": "harvest-week-2027",
  "label": "Harvest Week",
  "description": "Regional demand rises while local produce supply improves.",
  "startsAt": "2027-09-20T00:00:00-04:00",
  "endsAt": "2027-09-28T23:59:59-04:00",
  "accent": "#d98945",
  "modifiers": {
    "demand": 6,
    "produce": 10,
    "labor": -2,
    "sanitation": -1
  },
  "tags": ["autumn", "market"],
  "contentPackId": "harvest-week"
}
```

The world projection applies active event modifiers to regional demand and resources. Use timestamps with explicit offsets or `Z`. The scanner requires `endsAt` to follow `startsAt` and rejects new furniture links to expired events. Previously recorded links remain valid after the event so saved items still resolve.

V1 does not yet include a live calendar service, cohort targeting, recurrence, rewards, quests, rollback, or hotfix signing. Avoid deleting event definitions immediately after the window, because saved furniture and historical evidence may retain their IDs.

## Subclass definition

The role compiler resolves parents first. A subclass can inherit permissions, tags, attribute weights, branch metadata, skills and activities. The following record adds a pastry specialty.

```json
{
  "id": "pastry-cook",
  "label": "Pastry Cook",
  "icon": "✦",
  "color": "#d99ab8",
  "fantasy": "Control fermentation, lamination, bake curves, finish, and dessert pickup.",
  "kind": "subclass",
  "parentRoleId": "cook",
  "employmentMode": "job",
  "permissions": ["use-pastry-station"],
  "tags": ["pastry", "baking"],
  "skills": [
    {
      "id": "pastry-fermentation-log",
      "branch": "pastry-production",
      "label": "Fermentation Log",
      "cost": 1,
      "requires": null,
      "description": "Read and correct proofing drift before it reaches service.",
      "effect": { "type": "process-window", "value": 6, "roleId": "pastry-cook" }
    }
  ]
}
```

Place subclass roles in a pack `roles.json`. Add subclass activities through the activity compiler/data path before enabling the pack. The resolver prevents cyclic inheritance and fails an unknown parent.

Activities and base progression still come from core files. Generating an ID for a subclass does not supply its animations, equipment coverage, job openings or role-selection flow. Test each before enabling the subclass for players.

## Activity definition

Each activity defines phases and their outcomes.

```json
{
  "id": "pastry-proofing-log",
  "roleId": "pastry-cook",
  "label": "Proofing and Rotation Log",
  "grammar": "evidence",
  "lane": "prevent",
  "priority": 62,
  "description": "Inspect lots, age, temperature, and proof state before choosing a correction.",
  "phases": [
    { "id": "inspect", "prompt": "Read the lot evidence.", "actions": ["verify-lots", "assume-oldest"] },
    { "id": "correct", "prompt": "Choose a safe correction.", "actions": ["adjust-and-label", "hide-drift"] },
    { "id": "handoff", "prompt": "Close the production loop.", "actions": ["log-and-brief", "leave-unspoken"] }
  ],
  "successActions": ["verify-lots", "adjust-and-label", "log-and-brief"],
  "riskActions": ["assume-oldest", "hide-drift", "leave-unspoken"],
  "tags": ["pastry", "paperwork", "rotation", "recoverable"]
}
```

`grammar` must be one of the supported presentations. Each phase must contain its matching success and risk actions. The server scores actions by ID. Test consequences, accessibility, localization and network behavior separately.

## Development workflow

1. Edit definitions under `packages/game-data/`. For generated core data, edit `tools/generate-production-data.mjs` and run `npm run generate:data`.
2. For new persistent IDs or event links, review the changes and run `node tools/content-bindings.mjs --record-additions`. This updates the ledger and both bindings. It still refuses unsafe removals and resizes.
3. Generate the bindings and run the read-only checks. The commands use Node 24 or newer.

```bash
npm run generate:bindings
npm run check:bindings
npm run validate:data
npm run build:server
node --test tests/content-bindings.test.mjs tests/content-v1.test.mjs
npm test
```

4. Review and commit both generated files with the data and any ledger changes. `npm run validate:data` includes the binding check. A stale file fails CI.
5. Verify the registry hash on a fresh test world and check a copy of an older world for orphaned references. Include source and license information for every art, audio, font and code asset.

## Possible work beyond Alpha 2

- Explicit overrides, dependency version ranges and automatic save migrations
- Signed bundles, licensing, localization, entitlements and moderation
- Authoring previews, certification and accessibility checks
- Staged activation, targeting, rollback, recurrence and live updates
