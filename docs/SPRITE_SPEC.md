# Rush & Revenue Online sprite specification

> Use the [3D model handoff](MODEL_HANDOFF.md) for the playable restaurant and character preview. This document describes the existing overhead client, icons and offline raster reference sets. The new studio places meshes by transform and attaches equipment to bones.

Open the [offline gallery](../artwork/index.html) from an extracted checkout to inspect the art. Find each deliverable in the [production list](../planning/SPRITE_LIST.md) and its game context in the [art inventory](ART_INVENTORY.md). The [implementation plan](IMPLEMENTATION_PLAN.md) assigns the next Godot work. Keep the existing overhead client usable while integrating the isometric renderer. The two projections share gameplay definitions. They have separate image paths and placement rules.

## Scope and sequence

| Set | Count | Purpose |
|---|---:|---|
| Overhead furniture | 229 | Current Godot layout and compatibility with existing saves. Preserve the first 20 images. |
| Isometric furniture | 1,832 | Two visual styles for each of 229 objects. Each style has four rendered camera-relative views. |
| Inventory | 45 | One upright UI image per tool or consumable. Compare at 66 × 66 px. |
| Construction | 152 | Twelve floor diamonds, 120 wall and opening views, and 20 utility views. |
| Character bodies | 600 | Four people × five outfits × six palettes × five views. |
| Wearable equipment | 3,100 lookups | 31 durable items for each of 20 person/outfit pairs in five views. A lookup can reference shared art or mark a fully hidden item. |
| Props and symbols | 76 | Food and service, resources, locations, task types and skill groups. |

The counts above describe the art contract. See the [README](../README.md) for delivery and runtime evidence. Work from the list by furniture family. Compare the six collections in price order and inspect the front and back of each model. Validate files against the enabled packs. A missing direction is a defect even if the overhead version loads. The paper doll is a standing pose. Walking, seating, active cooking, and other animations require additional frames.

## How to recognize price and quality

The names are collections. Compare costs within a family. Never assume queue order is price order. Keep prices and gameplay stats exactly as defined. The starter finish stays visible after repairs. Worn and broken states still need runtime cues.

| Collection | Visual decisions |
|---|---|
| Essential · value | An unsteady thrift-store find. Crooked braces, a replacement foot, mismatched cushions, tape across a split, battered steel and particleboard. Keep its function recognizable. |
| Reclaimed · artisan | Rustic planks, exposed copper straps, salvaged frames and sage cushions. Emphasize hand-finished joinery. |
| Endurance · commercial | Reinforced dark steel, solid wide bases, bolted rails and safety orange accents. |
| Hospitality · premium | Warm cream, red upholstery, curved trim, comfortable and easy to read. |
| Craftsman · premium | Dark joinery, bottle green, brass hardware and carefully framed panels. |
| Precision · iconic | The showpiece. Fluted or sculptural supports, opulent gold, veined marble, jewel greens and light strips. |

Each family should differ by silhouette, fittings and materials. Match distinctive named items and seasonal colors separately. Distinguish basic patched tools, clean professional hardware, purpose-built specialist tools and statement premium pieces. A player's choice should still be intelligible without a colored rarity border.

The **alternate style** keeps the same ID and footprint and changes the finish and construction details. Look for cooler lacquer, dark stone, silver fittings and different forms such as bolstered booths, high chair backs and solid table end panels. Use the `views` array for the first style and `alternate` for the second. Render a whole scene with one style first. Compare the other style on the identical layout, with the same zoom and facing, to catch shifts in scale. Never charge twice or change the seat count when selecting a style.

## Isometric geometry and placement

Use a fixed orthographic camera at 45° azimuth and 30° elevation. One cell projects to a **128 × 64 px diamond**. Horizontal world axes run down-right and down-left. Vertical edges stay vertical. The [construction grid](../packages/game-data/core/construction.json) defines one cell as **0.5 m**. One vertical unit projects to 78.3837 px. The origin for each furniture model is the center of its footprint on the ground, including elevated and suspended pieces. All models use this scale. Never stretch a trimmed PNG to a cell rectangle.

For a grid point (x, y, z), use these screen coordinates before applying camera pan and uniform zoom.

```text
screenX = 64 * (x - y)
screenY = 32 * (x + y) - sqrt(6144) * z
```

The modeling library uses +Y toward the back. Game grid Y increases toward the front. Zero degrees faces grid +Y. A right-click or R increases object rotation by 90° clockwise. Apply any camera turn to the world and facing exactly once.

| File | Front faces on screen | Occupied width × depth |
|---|---|---|
| `0.png` or `alt-0.png` | down left | W × D |
| `90.png` or `alt-90.png` | up left | D × W |
| `180.png` or `alt-180.png` | up right | W × D |
| `270.png` or `alt-270.png` | down right | D × W |

Read the matching entry from [isometric-manifest.json](../planning/isometric-manifest.json). Project the **center of the occupied cells**. If a placement starts at the top-left corner (gx, gy) and its rotated dimensions are (rw, rd), that center is (gx + rw/2, gy + rd/2, 0). Subtract the view's `anchorPx` from the projected center before applying pan and zoom. The anchor is measured from the PNG's top-left corner. It can lie below the visible pixels for hanging fixtures. Alpha bounds do not define collision. Do not rotate, flip, scale to fit, or recenter the individual views. Draw a separate placement diamond for selection.

At zoom 1 a 4 × 1 pass at (2, 3) centers at (4, 3.5) → (32, 240). With the placement origin held constant at 90° it occupies 1 × 4 and centers at (2.5, 5) → (−160, 240). For a pointer measured relative to the grid origin after undoing zoom and pan, ground picking uses x = sx/128 + sy/64 and y = sy/64 − sx/128. Floor both results for the cell. Camera turns require undoing the same turn for picking.

Check adjacent counters for consistent work surface height, service sides for orientation, and objects at the map edge for clipping. Start depth ordering with the near footprint edges. Resolve overlapping large footprints by their occupied cell ranges, then use a stable instance ID for ties. Check characters walking in front and behind. Treat hanging fixtures separately so they can fade when they obscure a player.

## Overhead and inventory

Keep one centered, upright source PNG per canonical path specified in [art-production.json](../planning/art-production.json). The [overhead manifest](../planning/sprite-manifest.json) records measured dimensions, alpha bounds, pivots and SHA-256. For overhead previews preserve aspect ratio, rotate about the center and restore the draw transform. Keep the inventory artwork unrotated. The item filename replaces each period and slash in the icon ID with a hyphen. Use transparent gutters. Flat room backgrounds, shadow rectangles, direction badges, and item labels belong outside the image.

## Floors, walls and utilities

Look up each [construction image](../planning/construction-manifest.json) by ID. A 128 × 64 floor uses a (64, 32) anchor and reaches the center of all four edges. At unit zoom adjacent tiles must meet without transparent lines. Check a full 3×3 area, including seams where one material meets another. Wall segments use the midpoint of a shared cell edge. Align north, east, south and west views before testing corners. Keep doors, service doors and arches traversable. Solid walls and windows block movement even if their art fades.

Use the existing floor and wall prices in the builder. The [shift tradeoff design](SHIFT_TRADEOFFS.md) and [disabled tuning proposal](../planning/shift-tradeoffs.json) describe later effects such as fatigue, cleaning burden, noise, wear and walking speed. Show them as design comparisons until the server implements and verifies them.

## Paper doll

Read [character-manifest.json](../planning/character-manifest.json). Select a `characters` entry by `person` and `outfit`. Choose the palette by ID from `uniforms`. Use `rotation: "front"` for the character editor and loadout. Use numeric rotations for the restaurant. Both views share a ground origin halfway between the feet. The straight-on portrait uses its own scale. Never mix portrait and floor layers.

For each occupied role slot select the matching `gear` entry by item ID on that same person and outfit. Match the same view and subtract each individual `anchorPx` from the shared screen origin. A cropped layer can have a negative anchor or an anchor outside its image. Color changes preserve the body shape. Reuse the same gear across palettes. An entry marked `occluded: true` means the body completely hides that piece at this angle. Missing entries still fail validation.

Draw the body, shoes, bus-tub harness, bottle holster, gloves, chest accessories and handhelds in that order. Check a Server carrying a tray and order pad, a Dishwasher wearing gauntlets and holding a nozzle, and a Host wearing the harness with a tablet. Test the front view and all four floor views. Verify the 14 consumables never occupy equipment slots. The [inventory and slot map](ART_INVENTORY.md#3-avatar-and-equipment-attachments) includes all 45 items.

## Props, activities and skills

Use [prop-manifest.json](../planning/prop-manifest.json) to resolve prop IDs. An activity ID looks up its interaction symbol through `activities`. A skill ID looks up its group symbol through `skills`. Match the resulting ID to `props[].id` and preserve the PNG's aspect ratio. Many activities and skills share a picture. Keep their labels, consequences, progress and availability in the UI. Do not infer a gameplay effect or ingredient cost from a prop.

