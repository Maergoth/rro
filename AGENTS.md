# Rush & Revenue Online

## Standing direction from Ryan

Keep the **Game to-do** tab of the Google Doc **R&R Feedback** current. Read it at the start of game work and after a context reset. Add new requests and confirmed gaps, remove each item once implemented and verified, and keep any remaining playtest or deployment checks explicit. Preserve other tabs and contributor edits. Keep completed work and test evidence in the repository.

For world and supporting-system work, use the [Relay reference pair and world plan](docs/WORLD_VISUAL_PLAN.md). It records the target, player route and graphics preset tradeoffs. Consult the [implementation handoff](docs/WORLD_PASS_HANDOFF.md) for unfinished work and check current source before acting on a historical finding.

Build a continuous, shared restaurant world. Ryan’s Star Citizen comparison is about physical interaction, believable systems and consistent workmanship at every distance. Use original, polished stylized art. A player should recognize the same room, materials, light, people and equipment from the street, through the doorway and at arm’s length. Moving or changing roles should preserve the place and the activity in it.

Carry the [art direction through deployment](docs/ART_DIRECTION.md#design-through-deployment). Plan the surface materials, shader response, scale and lighting when designing the feature. Verify that the intended textures, normals, roughness, metal, occlusion, shadows and indirect light survive batching, distance changes and the packaged client where applicable. Check the actual player path, interruptions, performance and what nearby players see. Distinguish tested behavior from visual work still awaiting review.

Make gameplay physical wherever possible. Let players handle objects, move through spaces and operate equipment directly. Use the pump handle and vehicle's filler for refueling, for example. Keep essential menus on an in-world phone, tablet, POS or other appropriate device. Avoid pop-up action lists and shortcut buttons that replace physical actions.

For new or revised models, textures and maps, use the shared 100+ word [art brief](docs/ART_DIRECTION.md) and the project reference captures. Run `node tools/art/brief.mjs` with the asset type and subject to get the full prompt and reference paths. Supply the references alongside the prompt for visual generation.

Keep automated game checks headless. Do not launch windowed, offscreen or minimized Godot tests that can grab desktop focus or the mouse. Use existing captures for visual review unless Ryan specifically asks for a rendered test. This does not change a request to play or launch the game.

No placeholders. Build detailed, fully functional additions on the first pass. A visible control needs a real action and feedback. Connect the feature to the actual simulation, input, state and persistence where applicable. Keep the experience consistent across entry points. Exercise normal use, interruptions and edge cases, and inspect rendered results for visual changes. Call out remaining limitations explicitly. When scope is tight, finish a coherent working feature before adding more surface area.

Spend detail on the client and keep server work proportional to gameplay consequences. Locally derive visuals, instruments, motion, sound and other cosmetic behavior from the small amount of state already available. Nearby observers can reconstruct effects locally when shared state exists. Avoid network messages, persistence, and server ticks for presentation. Suspend or unload detail outside the player's active area. Keep shared outcomes such as purchases, permissions and saved parking authoritative. Check both client frame costs and server work when adding features.

Use the three long-lived branches `develop` for active development, `test` for integration and validation, and `master` for production. Promote changes from `develop` to `test`, then from `test` to `master` after validation. Feature branches are temporary and merge into `develop`. Verify the current branch before committing or publishing. Only `master` publishes player packages, with unique release tags. Preserve historical commits when retiring obsolete branches.
