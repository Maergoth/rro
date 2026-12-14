# Menu integration and playtest plan

[Menu matrix](MENU.md) · [Six sample orders per item](ORDERS.md) · [Interactive menu](../../../docs/menu/index.html)

## Open, listen and rebuild

Run `node tools/menu/serve.mjs` at repository root and open [the menu book](http://127.0.0.1:4977/docs/menu/). The local server exposes only the page and six bank files. You can also open the HTML directly and select **Load voices** to pick the six files under `apps/client-godot/assets/sound/guests/`. The browser keeps selections in memory. No game login or save is involved.

Select a dish to change the sample ticket. Click a course on the right to adjust it. A baked potato accepts up to three toppings. A double main duplicates its side. Select M1–M3 or F1–F3, then **Play order**. The directory reads the whole ticket for auditioning. In service, the guest speaks only about the current course.

| Task | Command from repository root |
| --- | --- |
| Rebuild the catalog, script, tables and web page | `node tools/menu/generate.mjs` |
| Verify generated files without writing | `node tools/menu/generate.mjs --check` |
| Verify the script and all six audio banks | `node tools/menu/generate.mjs --check --portable` |
| Build one offline page with all voices | `node tools/menu/generate.mjs --portable` creates `run/models/Menu-book.html` |

Edit `tools/menu/recipes.mjs` and `speech.mjs` as the authoring sources. The generator rejects duplicate or dangling IDs, mismatched boards, illegal temperatures, invalid pour recipes and broken modifier references. A changed spoken fragment requires rebuilding the voice banks before portable validation. Keep original IDs stable for saved menus and open tickets.

## Playable sequence and acceptance checks

The catalog covers the option space. The following integration plan separates directory examples from live shift mechanics. Test against an isolated restaurant after each step.

1. **Give the restaurant a short menu.** Each of 162 recipes points to one of the original 16 service slots through `base`. Keep the old selection arrays for enabled slots, with optional `variations[base]` selecting a compatible recipe and `prices[base]` overriding its default cents. Empty maps mean original recipes at suggested prices. A manager can swap a burger for another one-stage main without increasing concurrent grill capacity. The server rejects incompatible swaps, duplicate slots and empty main, drink or side lists. A disabled slot retains its draft edits for the next service.
2. **Offer a business decision before saving.** Show the current regional base and commercial plan, dish charges, ingredient cost, potential local buyers, labor, overhead and resulting estimate for a chosen number of guests. A main adds a supplement to the local base. A side is included. Drinks and optional courses use direct prices. The browser displays suggested charges above base. Labor and forecast profit come from the shift server. Compare a lower price with higher reach against a costly dish that pays only when enough guests order. Previews never reserve stock, change actual cash or generate work.
3. **Lock each guest’s choices.** Store the recipe ID, quantity, temperature, topping list, side, agreed price and relevant cooking or pour parameters when a course is ordered. Current tables retain their accepted terms after an edit or restart. Keep toppings unique and within the dish cap. Only offer doubles where both stock and restaurant policy permit. Reserve one side portion per main. Advance or release stock once on acceptance, cancellation or walkout. Test two simultaneous requests for the last portion.
4. **Let the kitchen read the ticket.** First-stage time uses the selected cut thickness and the recipe's doneness multiplier. Secondary stages retain their own durations. Serving temperature on a drink or dessert is a service request. Chicken and sides have no temperature question. Use the actual ingredients, ordered extras and portions on cooking, assembly and pass boards. A waiter should never see a substitution puzzle for a ticket with no substitution. The directory’s heat targets model nominal thickness in a game.
5. **Speak one course at a time.** Choose a stable voice per guest. Join only the current step’s item, quantity, modifier and bridge clips using that voice. A server hears the drink before a possible starter, then the main and side, with dessert or a refill only upon request. Lead-ins and hesitations should sound occasional. Never reveal dessert at greeting or repeat an answer after release and reclaim. Keep captions and speech synchronized. Skip missing audio cleanly while retaining captions. Test a muted client, reconnect during recall, and a shared table with multiple guests.
6. **Settle once.** Attribute ingredients, optional extras, voids and stock to actual prepared portions. Count only settled checks as receipts. Training and menu previews generate no sale. Compare estimated and actual results over a quiet service and a rush with the same menu. Distinguish affordability from expected traffic and keep payroll through cleanup. Do not award XP for editing a draft.

## Data and speech format

- `catalog.json` uses integer cents, seconds, milliliters and milliseconds per milliliter. Recipe IDs are globally unique. Each recipe references its allowed temperatures, quantities and toppings by ID. `defaultTemperatureId` is null for a fixed preparation. Every main references a default side.
- `speech.json` defines 250 reusable fragments plus six voice profiles. The offline checker validates 1,500 indexed clips. Each little-endian bank starts with a four-byte length followed by a UTF-8 JSON map. A fragment maps to `[text, offset, bytes, durationMs, pauseAfterMs]`. Offsets are relative to the end of that header and point to individual Ogg Vorbis streams.
- `tools/menu/order.mjs` validates a sample before joining its clips. The matrix covers 4,056 individual recipe variants before multiplying by independent side choices, other courses and voices. Topping order is cosmetic. Each set appears once. The voice examples show one legal rendering per item per voice.
