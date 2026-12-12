# Furniture and inventory art specification

The [production list](../planning/SPRITE_LIST.md) defines every deliverable by ID. Keep the existing top-down client usable while preparing the four-view isometric renderer. The two projections share gameplay definitions. They have separate image paths and different placement rules.

## Scope and sequence

| Set | Count | Purpose |
|---|---:|---|
| Overhead furniture | 229 | Current Godot layout and compatibility with existing saves. Preserve the first 20 images. |
| Isometric furniture | 916 | Four actual camera-relative views of each of the same 229 objects. Model once, render at quarter turns. |
| Inventory | 45 | One upright UI image per tool or consumable. Compare at 66 × 66 px. |

Complete the text list first. Work by family, compare the six variants and inspect front and back before signing off. Validate fresh files against the enabled packs. An item with missing directions is incomplete for isometric gameplay even if the overhead version loads. Animated people, effects, tiles, walls and food orders outside this catalog need their own specifications.

## How to recognize price and quality

The names are collections. Compare costs within a family. Never assume queue order is price order. Keep prices and gameplay stats exactly as defined. The starter finish stays visible after repairs. Worn and broken states still need runtime cues.

| Collection | Visual decisions |
|---|---|
| Essential · value | An unsteady thrift-store find. Crooked braces, a replacement foot, mismatched cushions, tape across a split, battered steel and particleboard. Keep its function recognizable. |
| Reclaimed · artisan | Rustic planks, exposed copper straps, salvaged frames, sage cushions. Handmade rather than worn out. |
| Endurance · commercial | Reinforced dark steel, solid wide bases, bolted rails and safety orange accents. |
| Hospitality · premium | Warm cream, red upholstery, curved trim, comfortable and easy to read. |
| Craftsman · premium | Dark joinery, bottle green, brass hardware and carefully framed panels. |
| Precision · iconic | The showpiece. Fluted or sculptural supports, opulent gold, veined marble, jewel greens and light strips. |

Each family should differ by silhouette, fittings and materials. Match distinctive named items and seasonal colors separately. Distinguish basic patched tools, clean professional hardware, purpose-built specialist tools and statement premium pieces. A player's choice should still be intelligible without a colored rarity border.

## Isometric geometry and placement

Use a fixed orthographic camera at 45° azimuth and 30° elevation. One cell projects to a **128 × 64 px diamond**. Horizontal world axes run down-right and down-left. Vertical edges stay vertical. One world unit is one tile, roughly 65 cm. One vertical unit projects to 78.3837 px. The origin for each model is the center of its footprint on the ground, including elevated and suspended pieces. All models use this scale. Never stretch a trimmed PNG to a cell rectangle.

For a grid point (x, y, z), use these screen coordinates before applying camera pan and uniform zoom.

```text
screenX = 64 * (x - y)
screenY = 32 * (x + y) - sqrt(6144) * z
```

The modeling library uses +Y toward the back. Game grid Y increases toward the front. Zero degrees faces grid +Y. A right-click or R increases object rotation by 90° clockwise. Apply any camera turn to the world and facing exactly once.

| File | Front faces on screen | Occupied width × depth |
|---|---|---|
| 0.png | down left | W × D |
| 90.png | up left | D × W |
| 180.png | up right | W × D |
| 270.png | down right | D × W |

Read the matching entry from [isometric-manifest.json](../planning/isometric-manifest.json). Project the **center of the occupied cells**. If a placement starts at the top-left corner (gx, gy) and its rotated dimensions are (rw, rd), that center is (gx + rw/2, gy + rd/2, 0). Subtract the view's `anchorPx` from the projected center before applying pan and zoom. The anchor is measured from the PNG's top-left corner. It can lie below the visible pixels for hanging fixtures. Alpha bounds do not define collision. Do not rotate, flip, scale to fit, or recenter the individual views. Draw a separate placement diamond for selection.

At zoom 1 a 4 × 1 pass at (2, 3) centers at (4, 3.5) → (32, 240). With the placement origin held constant at 90° it occupies 1 × 4 and centers at (2.5, 5) → (−160, 240). For a pointer measured relative to the grid origin after undoing zoom and pan, ground picking uses x = sx/128 + sy/64 and y = sy/64 − sx/128. Floor both results for the cell. Camera turns require undoing the same turn for picking.

Check adjacent counters for consistent work surface height, service sides for orientation, and objects at the map edge for clipping. Start depth ordering with the near footprint edges. Resolve overlapping large footprints by their occupied cell ranges, then use a stable instance ID for ties. Check characters walking in front and behind. Treat hanging fixtures separately so they can fade when they obscure a player.

## Overhead and inventory

Keep one centered, upright source PNG per canonical path specified in [art-production.json](../planning/art-production.json). The [overhead manifest](../planning/sprite-manifest.json) records measured dimensions, alpha bounds, pivots and SHA-256. For overhead previews preserve aspect ratio, rotate about the center and restore the draw transform. Keep the inventory artwork unrotated. The item filename replaces each period and slash in the icon ID with a hyphen. Use transparent gutters. Flat room backgrounds, shadow rectangles, direction badges, and item labels belong outside the image.

