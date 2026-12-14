# Menu, plating and guest voice handoff

[Menu matrix](MENU.md) · [Sample orders](ORDERS.md) · [Interactive menu](../../../docs/menu/index.html) · [Serving examples](../../../artwork/review/menu-customizations.png) · [Chef preview](../../../artwork/review/open-burger.png)

## Try a table

From the repository root run `node tools/menu/serve.mjs`, then open [the local menu book](http://127.0.0.1:4977/docs/menu/). Select a dish, edit its modifiers and press **Play order**. The web preview reads the full sample. A guest on shift speaks one course at a time. Use **Pause length** to adjust the gaps while playing. **Random guest pace** draws a new guest. **Reset** restores the sample and 1,000 ms. The demo runs without a game account or a save.

1. Compare a standard house burger with no tomato, extra tomato and tomato on the side. The bottom bun holds the patty, lettuce and ordered toppings. The other bun sits cut side up with its house spread. Sauces on the flipped buns are recipe art. They currently have no separate customization or price. At the pass, inspect the plate before placing the tomato. A diner declining it skips that finishing step.
2. Try a steak with herb butter, a baked potato with three toppings, and a salad with extra bacon and ranch on the side. Each topping fills one slot. **Extra** doubles the ingredient and any posted charge. **On the side** moves one serving onto a saucer or into a ramekin. One dressing per salad. An ordinary side is just “fries” or “side salad.” A separately served dressing still says “ranch on the side.”
3. Listen to house coffee, cold coffee, soda and black tea. A standard drink goes by name. A temperature change or a choice of hot or cold tea goes into the spoken order. The bar still gets the preparation. Fixed preparations need no prompt. Dessert has no room-temperature choice.
4. The guest chooses one dish at a time. Other seats and reorders create additional plates. The kitchen can group matching plates. Keep counts on those tickets for the grill, the pass, tray weight, stock and receipts. Reject a player-supplied double at entry. Never discard a paired order already in progress.

## Service contract

The catalog has 210 recipes, including 20 dressing choices for compatible salads. [MENU.md](MENU.md) counts legal preparations before multiplying by possible sides, other courses or voices. Each menu entry maps to one of 16 production slots through `base`. An active restaurant can offer one recipe per enabled slot. Replacing a recipe does not add another kitchen station. Recipe art and timing can differ while the minigame and room mesh are shared.

The person who buys or finances a site holds its deed. They must select a regular profession and clock into a normal job. Menu edits are available to the owner and to the working Chef or Manager. Preserve active tables' frozen board, prices and requests. Keep recipe and ingredient IDs stable on updates. During recall, keep the answer private. After the order, pass the selected IDs through `servingDetails` and the cook's and expo's instructions through `servingRequest`.

**Menu costs.** Six active recipes and four enabled dressings are included. Each extra recipe costs $15 per month. Each extra dressing costs $5 per month while a dish offering dressings is on the menu. With eight recipes and ten applicable dressings the rate is $60 per month. The ledger prorates each active rate through the real month. The hourly forecast assumes one service hour per day. Closing a shift never charges the monthly rate a second time.

**Service tradeoff.** [menu-board.ts](../../../apps/server/src/menu-board.ts) increases the chance a guest requests a customization with each new option. It gives diminishing returns to variety. Correct, timely service can gain up to three satisfaction points. More choices create more variations for the team to remember and execute. These are initial tuning values.

## Produce and verify the assets

| Step | Command from repository root |
| --- | --- |
| Edit the recipe rows, speech fragments or layer placements | [recipes.mjs](../../../tools/menu/recipes.mjs), [speech.mjs](../../../tools/menu/speech.mjs), [art.mjs](../../../tools/menu/art.mjs) |
| Rebuild the catalog, tables and demo | `node tools/menu/generate.mjs` |
| Repack after changing speech text | `py -3.12 tools/audio/guest_voices.py` using the [local setup instructions](../../../tools/audio/guest_voices.py), then regenerate the menu |
| Build the offline demo with all voices | `node tools/menu/generate.mjs --portable` writes `run/models/Menu-book.html` |
| Check the page, artwork, scripts and recordings | `node tools/menu/generate.mjs --check --portable` and `py -3.12 tools/audio/guest_voices.py --verify` |
| Compile the server and replay the guest sample | `npm run build:server` then `node tools/playtest/guest-cadence.mjs` |
| Test menu rules, ownership, speech and plate layouts | `node --test tests/working-owner.test.mjs tests/visit-menu.test.mjs tests/menu-variety.test.mjs tests/menu-upkeep.test.mjs tests/guest-cadence.test.mjs tests/menu-presentation.test.mjs` |
| Verify burger textures and room meshes | `godot --headless --path apps/client-godot --script ../../tools/three/check-burgers.gd` |

The website and Godot share a 320 × 256 canvas. The editable WebP atlas is `apps/client-godot/assets/menu/illustrations.bank`. Its little-endian four-byte header length precedes a JSON map from sprite name to [byte offset, byte length, width, height]. Offsets start immediately after the JSON. The optional [atlas importer](../../../tools/art/menu-atlas.mjs) accepts a JSON array of paths to 20 transparent 4 × 4 sheets in the stated cell order. The game and normal rebuilds need only the packed atlas. The generator writes sorted modifier combinations and their sprite rectangles to `layouts.bank`. Include both banks when packaging.

## Voices and timing

[Guest voices](../../../THIRD_PARTY_NOTICES.md) use locally rendered Kokoro clips. Six banks each hold 553 customer phrases, with individual Ogg Vorbis streams indexed by text, byte offset, byte length, duration and default pause. Runtime playback needs no model or API. [guest-cadence.ts](../../../apps/server/src/guest-cadence.ts) and [guest_voice.gd](../../../apps/client-godot/scripts/guest_voice.gd) resolve the longest matching phrase. Captions reveal words as the voice plays.

[Guest orders](../../../apps/server/src/guest-order.ts) use the frozen dish and options. A correction mentions an alternative before the final order. A guest can hesitate, add a personal aside or tell a joke appropriate to the course. Only a joke opens the 1.2-second laugh window, beginning 100 ms after the recorded punchline ends. A closing “thanks” can play during that window. A repeat claim skips the speech and the cue. The table’s greeting is a player choice and needs no customer recording.

Add new guest phrases and silent context in [customer-lines.mjs](../../../tools/menu/customer-lines.mjs). Preserve the IDs and text of earlier recordings. Regenerate the menu, render new offline clips, regenerate the menu with measured durations and rebuild the studio. Verify [ZIP compatibility](../../../tools/audio/ACTOR_IMPORT.md) before distributing it. Run `node tools/playtest/guest-cadence.mjs --tables 15000` against the compiled server to check spoken requests against the installed voices.

The web demo and server use the same truncated bell curve, centered at 1,000 ms with a standard deviation parameter of 285 ms. The 10 ms choices span 500–2,000 ms. A hash of party and seat keeps the roll stable across orders, handoffs and reconnects. Use 60 ms on either side of a standalone “a”, “an”, “the” or “some” within a request. The server sums the actual clip lengths and inter-phrase gaps, then leaves 370 ms for reading. There is no silence added after the last clip. Missing audio falls back to captions.

### Optional OpenAI audition and budget

The [offline replay](../../../tools/playtest/guest-cadence.mjs) sampled 15,000 four-tops at 14 Mid-Atlantic venues. The game currently shares much of the table's order across diners. Its 60,976 spoken turns averaged 14.707 seconds of audio plus 8.527 seconds of local pauses per table. That is ordering dialogue only. Four separate full orders per table would cost roughly four times as much.

On December 14, 2026, the [Realtime Mini rate card](https://developers.openai.com/api/docs/models/gpt-realtime-2.1-mini/) listed $20 per million audio output tokens. [OpenAI's metering guide](https://developers.openai.com/api/docs/guides/voice-latency-cost?voice-api=realtime) budgets about 20 output tokens per second. At the measured durations, audio alone would cost about $5.88 per thousand tables with local silence, or $9.29 if the model generates the pauses too. Add text tokens, overhead and any retries. Actual OpenAI performances can run longer or shorter. The [speech guide](https://developers.openai.com/api/docs/guides/text-to-speech/) directs new integrations to the Realtime API.

Run `node tools/audio/openai-sample.mjs --dry-run` to inspect a sample request. Only `--generate --voice marin` makes a billable request and reads the local OPENAI_API_KEY. Keep keys off the game client. A future online option could prefetch an NPC's first confirmed request at seating and the next course as the meal progresses. Cache by model, voice, exact wording and delivery. Validate transcripts before playing. Discard stale requests on a changed order. Fall back to the local clips or captions without blocking a server tick.
