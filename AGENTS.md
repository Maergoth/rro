# Rush & Revenue Online

## Standing direction from Ryan

For new or revised models, textures and maps, use the shared 100+ word [art brief](docs/ART_DIRECTION.md) and the project reference captures. Run `node tools/art/brief.mjs` with the asset type and subject to get the full prompt and reference paths. Supply the references alongside the prompt for visual generation.

Keep automated game checks headless. Do not launch windowed, offscreen or minimized Godot tests that can grab desktop focus or the mouse. Use existing captures for visual review unless Ryan specifically asks for a rendered test. This does not change a request to play or launch the game.

No placeholders. Build detailed, fully functional additions on the first pass. A visible control needs a real action and feedback. Connect the feature to the actual simulation, input, state and persistence where applicable. Keep the experience consistent across entry points. Exercise normal use, interruptions and edge cases, and inspect rendered results for visual changes. Call out remaining limitations explicitly. When scope is tight, finish a coherent working feature before adding more surface area.

Spend detail on the client and keep server work proportional to gameplay consequences. Locally derive visuals, instruments, motion, sound and other cosmetic behavior from the small amount of state already available. Nearby observers can reconstruct effects locally when shared state exists. Avoid network messages, persistence, and server ticks for presentation. Suspend or unload detail outside the player's active area. Keep shared outcomes such as purchases, permissions and saved parking authoritative. Check both client frame costs and server work when adding features.

Use the three long-lived branches `develop` for active development, `test` for integration and validation, and `master` for production. Promote changes from `develop` to `test`, then from `test` to `master` after validation. Feature branches are temporary and merge into `develop`. Verify the current branch before committing or publishing. Only `master` publishes player packages, with unique release tags. Preserve historical commits when retiring obsolete branches.
