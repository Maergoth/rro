# In-game asset quality audit

The headless probe measured **3097 models and finish variants** at high surface detail. It checked 72 separately packaged car variants against their original geometry and counted each once. 3097 assets bind at least one image map. See the coverage table for individual surfaces that use vertex color, procedural shading or flat pigment.

All measured solid models meet the garden rock’s triangle density. This check covers geometry relative to size. Silhouettes, moving parts and material response still require visual review.

## Reference objects and ground

| Asset | Width × height × depth (m) | Triangles | Triangles/m² | Rock density | Mapped surfaces |
| --- | --- | --- | --- | --- | --- |
| `garden/rock` | 0.93 × 0.57 × 0.86 | 319 | 87.7 | 100.0% | 2/2 |
| `garden/birdbath` | 0.95 × 1.01 × 0.97 | 2720 | 477.2 | 544.4% | 3/4 |
| `garden/bench` | 0.98 × 0.98 × 0.55 | 1272 | 311.7 | 355.6% | 4/4 |
| `garden/lamp` | 0.51 × 2.83 × 0.51 | 1580 | 250.3 | 285.5% | 11/11 |
| `garden/sign` | 0.85 × 1.15 × 0.65 | 1336 | 292.4 | 333.5% | 55/55 |
| `home/glacier-facet` Glacier octagon | 0.96 × 0.75 × 0.96 | 472 | 100.4 | 114.6% | 1/1 |
| `house/spiral` | 1.08 × 2.73 × 1.08 | 4092 | 289.7 | 330.5% | 1/1 |

The bowl in the yard is `garden/birdbath`. Its procedural water is counted separately from image detail. The ground uses metre-based projections shared by lots, sidewalks and street views.

| Surface | Map | Image size (px) | Effective texels/m | Review |
| --- | --- | --- | --- | --- |
| `ground/lawn` | `lawn` | 1024 × 1024 | 512 × 512 | Meets reference |
| `ground/paving` | `paving` | 1024 × 1024 | 512 × 512 | Meets reference |
| `ground/asphalt` | `asphalt` | 1024 × 1024 | 512 × 512 | Meets reference |
| `ground/gravel` | `gravel` | 1024 × 1024 | 683 × 683 | Meets reference |

### Construction sites

The editor shows one of two models per obstruction. Each variant shares the district material. The probe reads the surface tags in the mesh and checks that every finish has a bound map. Counts exclude the translucent contact shadows.

| Asset | Width × height × depth (m) | Triangles | Triangles/m² | Rock density | Mapped surfaces |
| --- | --- | --- | --- | --- | --- |
| `land-Debris/V0` | 1.16 × 0.60 × 1.16 | 1228 | 224.9 | 256.5% | 1/1 |
| `land-Debris/V1` | 1.09 × 0.60 × 1.16 | 1228 | 234.8 | 267.8% | 1/1 |
| `land-Rock/V0` | 1.45 × 0.79 × 1.20 | 992 | 129.4 | 147.6% | 1/1 |
| `land-Rock/V1` | 1.45 × 0.84 × 1.27 | 992 | 119.8 | 136.7% | 1/1 |
| `land-Tree/V0` | 1.56 × 2.88 × 1.54 | 2656 | 117.0 | 133.5% | 1/1 |
| `land-Tree/V1` | 1.45 × 2.88 × 1.57 | 3004 | 136.7 | 155.9% | 1/1 |

## Low resolution

The review threshold is the lawn’s coarser axis at **512 texels/m**. The table ranks base color and shared projected detail separately. A finish can have a high-resolution normal map over a lower-resolution color crop. In the detailed data a model is flagged if any bound, measured channel falls below this threshold.

| Surface | Map | Image size (px) | Effective texels/m | Review |
| --- | --- | --- | --- | --- |
| Outdoors | `paving` | 1024 × 1024 | 512 × 512 | Meets reference |
| Outdoors | `lawn` | 1024 × 1024 | 512 × 512 | Meets reference |
| Furniture | `timber` | 384 × 384 | 515 × 664 | Meets reference |
| Outdoors | `wood_map` | 384 × 384 | 515 × 672 | Meets reference |
| Outdoors | `metal_map` | 384 × 384 | 515 × 672 | Meets reference |
| Home and arcade | `glazed` | 384 × 384 | 538 × 538 | Meets reference |
| Walls and floors | `detail_tex` | 384 × 384 | 538 × 538 | Meets reference |
| Home and arcade | `timber` | 384 × 384 | 568 × 753 | Meets reference |
| Finish variants | `detail_map` | 384 × 384 | 614 × 614 | Meets reference |
| Supplier stock | `detail_map` | 384 × 384 | 614 × 614 | Meets reference |
| Tools, crew and props | `timber_detail_map` | 384 × 384 | 630 × 864 | Meets reference |
| `B003` White Hex Tile | `albedo_tex` | 364 × 364 | 806 × 701 | Meets reference |
| `B002` Quarry Tile | `albedo_tex` | 364 × 364 | 710 × 705 | Meets reference |
| Tools, crew and props | `clay_detail_map` | 384 × 384 | 710 × 710 | Meets reference |
| `B010` Kitchen Rubber Flooring | `albedo_tex` | 364 × 364 | 715 × 718 | Meets reference |
| `B001` Sealed Concrete | `albedo_tex` | 364 × 364 | 728 × 728 | Meets reference |
| `B007` Terrazzo | `albedo_tex` | 364 × 364 | 728 × 728 | Meets reference |
| `B008` Patterned Cement Tile | `albedo_tex` | 364 × 364 | 728 × 728 | Meets reference |
| `B009` Commercial Vinyl | `albedo_tex` | 364 × 364 | 728 × 728 | Meets reference |
| `B011` Entry Mat System | `albedo_tex` | 364 × 364 | 728 × 728 | Meets reference |
| `B012` Outdoor Paver | `albedo_tex` | 364 × 364 | 728 × 728 | Meets reference |
| Furniture | `glazed` | 384 × 384 | 768 × 768 | Meets reference |
| Tools, crew and props | `glazed_detail_map` | 384 × 384 | 768 × 768 | Meets reference |
| `B004` Slate Tile | `albedo_tex` | 1254 × 1254 | 800 × 800 | Meets reference |
| Home and arcade | `steel` | 384 × 384 | 806 × 1459 | Meets reference |
| `B005` Oak Plank | `albedo_tex` | 1024 × 1024 | 810 × 1152 | Meets reference |
| `B006` Walnut Plank | `albedo_tex` | 1024 × 1024 | 810 × 864 | Meets reference |
| Furniture | `steel` | 384 × 384 | 845 × 1498 | Meets reference |
| Vehicles | `coat_map` | 384 × 384 | 845 × 845 | Meets reference |
| Outdoors | `paving_fine` | 1024 × 1024 | 870 × 870 | Meets reference |
| Tools, crew and props | `steel_detail_map` | 384 × 384 | 922 × 1498 | Meets reference |
| Wardrobe | `tailor_map` | 512 × 512 | 963 × 1254 | Meets reference |
| Tools, crew and props | `plaster_detail_map` | 384 × 384 | 1075 × 1075 | Meets reference |
| Home and arcade | `woven` | 384 × 384 | 1452 × 1452 | Meets reference |
| Furniture | `woven` | 384 × 384 | 1843 × 1843 | Meets reference |
| Tools, crew and props | `woven_detail_map` | 384 × 384 | 1843 × 1843 | Meets reference |
| Food and drinks | `meal_map` | 512 × 512 | 2048 × 2048 | Meets reference |
| Wardrobe | `accessory_map` | 512 × 512 | 2048 × 2048 | Meets reference |
| Walls and floors | `detail_tex` | 384 × 384 | 2419 × 2419 | Meets reference |
| Wardrobe | `tailor_map` | 512 × 512 | 2759 × 2759 | Meets reference |

The 20 portrait maps range from 3863 to 3964 effective texels/m. The lowest is `wear-zoya`. Face density uses the square root of sampled UV pixel area divided by triangle area in world space. Degenerate UVs are omitted.

## Low polygon density

Density uses triangles divided by bounding box area, 2 × (width × height + width × depth + depth × height), in metres. The garden rock measures **87.7 triangles/m²**. Floors, wall finishes, rugs and shapes thinner than 12% of their second-smallest dimension are excluded. Buildings and distant street trees have open spans and a different viewing distance, so they have their own comparison. Each supply design shows its lowest-density variant.

### Home, garden and props

All measured solid pieces meet the reference.

### Fleet and supplies

All measured solid pieces meet the reference.

### Street-scale comparisons

| Asset | Width × height × depth (m) | Triangles | Triangles/m² | Rock density | Mapped surfaces |
| --- | --- | --- | --- | --- | --- |
| `building/WORKS` | 12.64 × 12.72 × 8.36 | 2508 | 3.4 | 3.8% | 209/209 |
| `building/LINER` | 13.09 × 11.03 × 8.84 | 2472 | 3.5 | 3.9% | 206/206 |
| `building/DECO` | 12.64 × 11.50 × 8.35 | 2568 | 3.7 | 4.2% | 214/214 |
| `building/COURT` | 13.96 × 11.45 × 8.31 | 2820 | 3.8 | 4.3% | 235/235 |
| `building/ARCADE` | 12.98 × 11.46 × 8.62 | 3372 | 4.7 | 5.4% | 209/209 |
| `tree/restaurant` | 3.40 × 4.31 × 2.66 | 348 | 5.0 | 5.7% | 5/5 |
| `building/ATELIER` | 12.64 × 10.92 × 8.62 | 4176 | 6.1 | 7.0% | 276/276 |
| `tree/street` | 3.63 × 5.19 × 3.90 | 924 | 8.7 | 9.9% | 17/17 |

## Texture and material coverage

A mapped surface has a bound color, pigment or relief texture. On furniture, arcade cabinets and stairs with shared home finishes, the probe reads the finish tags and counts only the texture pages in use. A gap can be intentional for glass, lights, cel paint, procedural effects or a flat decal. Surface counts are material surfaces across sampled parts, independent of screen area and draw-call batching.

| Group | Assets | Any map | All surfaces mapped | Bound surfaces | No map | Below texel target | Below rock density |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Base floors and walls | 42 | 42 | 36 | 71/77 | 0 | 0 | 0 |
| Buildings | 6 | 6 | 6 | 1349/1349 | 0 | 0 | 0 |
| Crew | 20 | 20 | 4 | 52/81 | 0 | 0 | 0 |
| Equipment | 46 | 46 | 40 | 99/105 | 0 | 0 | 0 |
| Finish variants | 198 | 198 | 166 | 295/327 | 0 | 0 | 0 |
| Fleet | 42 | 42 | 42 | 186/186 | 0 | 0 | 0 |
| Food and drinks | 210 | 210 | 210 | 210/210 | 0 | 0 | 0 |
| Garden | 22 | 22 | 20 | 194/196 | 0 | 0 | 0 |
| Ground | 4 | 4 | 4 | 4/4 | 0 | 0 | 0 |
| Home furniture | 229 | 229 | 208 | 259/280 | 0 | 0 | 0 |
| Landscape | 6 | 6 | 6 | 6/6 | 0 | 0 | 0 |
| Personal vehicles | 72 | 72 | 72 | 360/360 | 0 | 0 | 0 |
| Props | 36 | 36 | 34 | 72/74 | 0 | 0 | 0 |
| Restaurant furniture | 458 | 458 | 246 | 1596/1826 | 0 | 0 | 0 |
| Service and tables | 35 | 35 | 33 | 315/334 | 0 | 0 | 0 |
| Stairs | 1 | 1 | 1 | 1/1 | 0 | 0 | 0 |
| Street bicycles | 6 | 6 | 6 | 60/60 | 0 | 0 | 0 |
| Supplies | 1470 | 1470 | 1470 | 2004/2004 | 0 | 0 | 0 |
| Trees | 2 | 2 | 2 | 22/22 | 0 | 0 | 0 |
| Utilities | 5 | 5 | 4 | 10/11 | 0 | 0 | 0 |
| Wardrobe | 187 | 187 | 88 | 978/1216 | 0 | 0 | 0 |

### Supplier stock

The supplier shader projects `detail_map` at 1.6 repeats per local metre. It fades between four and thirteen metres. The four-wheel fleet shares the garage paint, glass and rubber shader. Those vehicles use `coat_map` at 2.2 repeats per metre and appear under Vehicles in the texture comparison. The table below groups the remaining stock by material.

| Material | Variants | Variants with detail | Bound surfaces | Effective texels/m |
| --- | --- | --- | --- | --- |
| coat | 12 | 12 | 36/36 | 614 × 614 |
| glazed | 168 | 168 | 168/168 | 614 × 614 |
| plaster | 174 | 174 | 198/198 | 614 × 614 |
| steel | 924 | 924 | 1308/1308 | 614 × 614 |
| timber | 84 | 84 | 114/114 | 614 × 614 |
| woven | 102 | 102 | 126/126 | 614 × 614 |

### Standalone images

These staged files are decoded separately. Interface artwork has no fixed scale in metres. Relief pages may also appear in the material measurements above.

| File class | Files | Image sizes (px) |
| --- | --- | --- |
| event | 4 | 256 × 256 |
| icon | 40 | 320 × 320 |
| relief | 25 | 1024 × 1024, 1254 × 1254, 364 × 364, 384 × 384, 512 × 512 |
| style | 30 | 384 × 384 |
| thumb | 16 | 1080 × 600 |

## Art review order

1. Check flagged furniture and street props from a player’s eye height. Add edge profiles, supports and silhouette detail where those features change the view. Preserve simplified geometry at distance.

2. Inspect the lowest density crops at grazing angles under indoor lighting and sunlight. Increase source detail or adjust the usable crop before increasing repeat frequency. Keep real material dimensions and continuous joints.

3. Compare material response to the [shared art brief](ART_DIRECTION.md) at room and street distances. Keep glowing displays, line art and skin free of distracting highlights. Check for shimmer as the camera moves.

## Reproduce the audit

Run `npm run build:server`, `npm run stage:models` and `node tools/three/audit-assets.mjs` from the repository root with `GODOT` set to the Godot console executable. Append `--check` to the last command to compare the report with the current assets without rewriting the document.

The [probe](../tools/three/measure-assets.gd) and [generator](../tools/three/audit-assets.mjs) write measurements to `run/repo-verify/art-audit/rankings.json`. That file includes every variant, texture dimensions and per-model flags. Outdoor and furniture densities use projected shader pitch, base floors use the smallest selected crop and world repeat, and face maps use the UV area. Projection constants must stay in sync when shader sampling changes.

Coverage includes the staged model and supply catalogs, wardrobe parts, household and garden catalogs, menu props, registered finishes, service counters and representative street assemblies. Runtime combinations, temporary effects, distant crowd meshes, screen output, frame cost and every possible building are outside this static sample.
