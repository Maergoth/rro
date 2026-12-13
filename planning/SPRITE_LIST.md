# Sprite production list

Use the [offline gallery](../artwork/index.html) to review this work order. The [README](../README.md) records delivery status. The [art specification](../docs/SPRITE_SPEC.md) defines projection and anchors, and the [inventory](../docs/ART_INVENTORY.md) connects the artwork to game systems. Prices are in game currency. Shared items count once.

## Batch order

1. Inspect F001–020. Retain the existing 20 overhead PNGs and check four isometric views in each of two styles.
2. Complete F021–046. Check distinctive appliances, service counters and small fixtures.
3. Work through F047–226 in 30 six-piece families. Compare each family by price before moving to the next batch. Confirm that the cheapest and most expensive versions read differently at shop scale.
4. Finish F227–229, the Summer Street Fair set. Test the wide cart and tall canopy for clipping.
5. Produce I001–045 as individual transparent icons. Check shared items, each role and consumables at 66 px.
6. Review the floor, wall, opening and utility sets. Verify seams and anchors on a 0.5 m grid.
7. Check the four people in every uniform and palette, then the 31 equipment layers, including hidden rear faces. Review props and their activity and skill mappings.
8. Check anchors, dimensions, transparency, bindings and hashes in each manifest. Review contact sheets and run native import before the renderer handoff.

## Furniture · 229 overhead PNGs and 1,832 isometric views

Each key names an overhead file in `apps/client-godot/assets/objects/generated/<key>.png` and an isometric folder in `artwork/isometric/<key>/`. The standard images are `0.png`, `90.png`, `180.png`, `270.png`. The alternate images add the prefix `alt-` to each filename. Use the separate anchors in the [isometric manifest](isometric-manifest.json). The first size applies at 0° and 180°. The second applies at 90° and 270°. A dash means the definition does not set a seat count.

### Retained overhead art

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F001 | Walnut Two-Top | `table-two` | core | $360.00 | 2×2 / 2×2 | 2 | `table-two` |
| F002 | Oak Four-Top | `table-four` | core | $620.00 | 3×2 / 2×3 | 4 | `table-four` |
| F003 | Tomato Vinyl Booth | `booth` | core | $940.00 | 4×2 / 2×4 | 4 | `booth` |
| F004 | Deep Teal Banquette | `banquette` | core | $1260.00 | 5×2 / 2×5 | 6 | `banquette` |
| F005 | Host Stand | `host-stand` | core | $480.00 | 2×1 / 1×2 | – | `host-stand` |
| F006 | Service Station | `service-station` | core | $780.00 | 2×2 / 2×2 | – | `service-station` |
| F007 | Espresso Machine | `espresso` | core | $1650.00 | 2×1 / 1×2 | – | `espresso` |
| F008 | Six-Burner Range | `range` | core | $2400.00 | 3×2 / 2×3 | – | `range` |
| F009 | Cold Prep Table | `prep` | core | $1320.00 | 3×1 / 1×3 | – | `prep` |
| F010 | Heated Pass | `pass` | core | $1880.00 | 3×1 / 1×3 | – | `pass` |
| F011 | High-Temp Dish Machine | `dish-machine` | core | $2750.00 | 3×2 / 2×3 | – | `dish-machine` |
| F012 | Utility Sink | `mop-sink` | core | $540.00 | 2×2 / 2×2 | – | `mop-sink` |
| F013 | Sorting Station | `recycling` | core | $680.00 | 2×1 / 1×2 | – | `recycling` |
| F014 | Mustard Pendant Lights | `pendants` | core | $440.00 | 2×1 / 1×2 | – | `pendants` |
| F015 | Window Herb Wall | `plants` | core | $720.00 | 3×1 / 1×3 | – | `plants` |
| F016 | Local Print Set | `local-art` | core | $390.00 | 2×1 / 1×2 | – | `local-art` |
| F017 | Oak Two-Top | `oak-two-top` | premium | $780.00 | 2×2 / 2×2 | 2 | `furniture-oak-two-top` |
| F018 | Walnut Four-Top | `walnut-four-top` | premium | $1420.00 | 3×3 / 3×3 | 4 | `furniture-walnut-four-top` |
| F019 | Upholstered Banquette | `banquette-section` | iconic | $2650.00 | 4×2 / 2×4 | 4 | `furniture-banquette-section` |
| F020 | Commercial Dining Chair | `commercial-chair` | commercial | $240.00 | 1×1 / 1×1 | 1 | `furniture-commercial-chair` |

### Individual production designs

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F021 | Premium Dining Chair | `premium-chair` | premium | $520.00 | 1×1 / 1×1 | 1 | `furniture-premium-chair` |
| F022 | Reservation Host Stand | `host-stand-pro` | premium | $1880.00 | 2×2 / 2×2 | – | `furniture-host-stand-pro` |
| F023 | Integrated Server Station | `server-station-pro` | premium | $2360.00 | 3×2 / 2×3 | – | `furniture-server-station-pro` |
| F024 | Commercial POS Terminal | `pos-terminal` | commercial | $940.00 | 1×1 / 1×1 | – | `furniture-pos-terminal` |
| F025 | Heated Expo Pass | `expo-pass-heated` | premium | $4200.00 | 4×2 / 2×4 | – | `furniture-expo-pass-heated` |
| F026 | Six-Burner Range | `six-burner-range` | premium | $6850.00 | 4×3 / 3×4 | – | `furniture-six-burner-range` |
| F027 | Commercial Plancha | `plancha-commercial` | commercial | $3480.00 | 3×2 / 2×3 | – | `furniture-plancha-commercial` |
| F028 | Convection Oven | `convection-oven` | premium | $5750.00 | 3×3 / 3×3 | – | `furniture-convection-oven` |
| F029 | Refrigerated Prep Table | `prep-table-refrigerated` | premium | $3950.00 | 4×2 / 2×4 | – | `furniture-prep-table-refrigerated` |
| F030 | Walk-In Storage Rack | `walkin-rack` | commercial | $1120.00 | 3×1 / 1×3 | – | `furniture-walkin-rack` |
| F031 | Dry Storage Rack | `dry-storage-rack` | commercial | $760.00 | 3×1 / 1×3 | – | `furniture-dry-storage-rack` |
| F032 | Locked Chemical Cabinet | `chemical-cabinet` | commercial | $880.00 | 2×1 / 1×2 | – | `furniture-chemical-cabinet` |
| F033 | High-Temperature Dish Machine | `dish-machine-high-temp` | premium | $8200.00 | 4×3 / 3×4 | – | `furniture-dish-machine-high-temp` |
| F034 | Three-Compartment Sink | `three-comp-sink` | commercial | $2850.00 | 4×2 / 2×4 | – | `furniture-three-comp-sink` |
| F035 | Glass Rack System | `glass-rack-system` | premium | $1450.00 | 2×2 / 2×2 | – | `furniture-glass-rack-system` |
| F036 | Floor Drain | `floor-drain` | commercial | $960.00 | 1×1 / 1×1 | – | `furniture-floor-drain` |
| F037 | Oak Dining Partition | `oak-partition` | premium | $740.00 | 2×1 / 1×2 | – | `furniture-oak-partition` |
| F038 | Large Indoor Planter | `large-planter` | premium | $680.00 | 2×2 / 2×2 | – | `furniture-large-planter` |
| F039 | Local Artist Feature | `wall-art-local` | iconic | $2100.00 | 2×1 / 1×2 | – | `furniture-wall-art-local` |
| F040 | Decorative Acoustic Panel | `acoustic-panel` | premium | $850.00 | 2×1 / 1×2 | – | `furniture-acoustic-panel` |
| F041 | Dining Pendant Light | `pendant-light` | premium | $640.00 | 1×1 / 1×1 | – | `furniture-pendant-light` |
| F042 | Spill Response Station | `wet-floor-station` | commercial | $1280.00 | 2×1 / 1×2 | – | `furniture-wet-floor-station` |
| F043 | Linen and Reset Cabinet | `linen-storage` | commercial | $1080.00 | 2×1 / 1×2 | – | `furniture-linen-storage` |
| F044 | Filtered Water Station | `water-station` | premium | $1900.00 | 2×2 / 2×2 | – | `furniture-water-station` |
| F045 | Owner's Operations Desk | `office-desk` | commercial | $980.00 | 3×2 / 2×3 | – | `furniture-office-desk` |
| F046 | Live Operations Console | `manager-console` | premium | $2600.00 | 3×2 / 2×3 | – | `furniture-manager-console` |

### Family 1 · Cafe Two-Top

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F047 | Essential Cafe Two-Top | `essential-cafe-two-top` | value | $446.00 | 2×2 / 2×2 | 2 | `furniture-essential-cafe-two-top` |
| F048 | Craftsman Cafe Two-Top | `craftsman-cafe-two-top` | premium | $794.00 | 2×2 / 2×2 | 2 | `furniture-craftsman-cafe-two-top` |
| F049 | Endurance Cafe Two-Top | `endurance-cafe-two-top` | commercial | $694.00 | 2×2 / 2×2 | 2 | `furniture-endurance-cafe-two-top` |
| F050 | Hospitality Cafe Two-Top | `hospitality-cafe-two-top` | premium | $732.00 | 2×2 / 2×2 | 2 | `furniture-hospitality-cafe-two-top` |
| F051 | Precision Cafe Two-Top | `precision-cafe-two-top` | iconic | $899.00 | 2×2 / 2×2 | 3 | `furniture-precision-cafe-two-top` |
| F052 | Reclaimed Cafe Two-Top | `reclaimed-cafe-two-top` | artisan | $608.00 | 2×2 / 2×2 | 2 | `furniture-reclaimed-cafe-two-top` |

### Family 2 · Family Four-Top

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F053 | Essential Family Four-Top | `essential-family-four-top` | value | $778.00 | 3×2 / 2×3 | 4 | `furniture-essential-family-four-top` |
| F054 | Craftsman Family Four-Top | `craftsman-family-four-top` | premium | $1382.00 | 3×2 / 2×3 | 4 | `furniture-craftsman-family-four-top` |
| F055 | Endurance Family Four-Top | `endurance-family-four-top` | commercial | $1210.00 | 3×2 / 2×3 | 4 | `furniture-endurance-family-four-top` |
| F056 | Hospitality Family Four-Top | `hospitality-family-four-top` | premium | $1274.00 | 3×2 / 2×3 | 4 | `furniture-hospitality-family-four-top` |
| F057 | Precision Family Four-Top | `precision-family-four-top` | iconic | $1566.00 | 3×2 / 2×3 | 5 | `furniture-precision-family-four-top` |
| F058 | Reclaimed Family Four-Top | `reclaimed-family-four-top` | artisan | $1058.00 | 3×2 / 2×3 | 4 | `furniture-reclaimed-family-four-top` |

### Family 3 · Communal Table

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F059 | Essential Communal Table | `essential-communal-table` | value | $1426.00 | 5×2 / 2×5 | 7 | `furniture-essential-communal-table` |
| F060 | Craftsman Communal Table | `craftsman-communal-table` | premium | $2534.00 | 5×2 / 2×5 | 8 | `furniture-craftsman-communal-table` |
| F061 | Endurance Communal Table | `endurance-communal-table` | commercial | $2218.00 | 5×2 / 2×5 | 8 | `furniture-endurance-communal-table` |
| F062 | Hospitality Communal Table | `hospitality-communal-table` | premium | $2336.00 | 5×2 / 2×5 | 8 | `furniture-hospitality-communal-table` |
| F063 | Precision Communal Table | `precision-communal-table` | iconic | $2871.00 | 5×2 / 2×5 | 10 | `furniture-precision-communal-table` |
| F064 | Reclaimed Communal Table | `reclaimed-communal-table` | artisan | $1940.00 | 5×2 / 2×5 | 7 | `furniture-reclaimed-communal-table` |

### Family 4 · Dining Chair

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F065 | Essential Dining Chair | `essential-dining-chair` | value | $223.00 | 1×1 / 1×1 | 1 | `furniture-essential-dining-chair` |
| F066 | Craftsman Dining Chair | `craftsman-dining-chair` | premium | $397.00 | 1×1 / 1×1 | 1 | `furniture-craftsman-dining-chair` |
| F067 | Endurance Dining Chair | `endurance-dining-chair` | commercial | $347.00 | 1×1 / 1×1 | 1 | `furniture-endurance-dining-chair` |
| F068 | Hospitality Dining Chair | `hospitality-dining-chair` | premium | $366.00 | 1×1 / 1×1 | 1 | `furniture-hospitality-dining-chair` |
| F069 | Precision Dining Chair | `precision-dining-chair` | iconic | $450.00 | 1×1 / 1×1 | 1 | `furniture-precision-dining-chair` |
| F070 | Reclaimed Dining Chair | `reclaimed-dining-chair` | artisan | $304.00 | 1×1 / 1×1 | 1 | `furniture-reclaimed-dining-chair` |

### Family 5 · Dining Booth

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F071 | Essential Dining Booth | `essential-dining-booth` | value | $1109.00 | 4×2 / 2×4 | 4 | `furniture-essential-dining-booth` |
| F072 | Craftsman Dining Booth | `craftsman-dining-booth` | premium | $1971.00 | 4×2 / 2×4 | 4 | `furniture-craftsman-dining-booth` |
| F073 | Endurance Dining Booth | `endurance-dining-booth` | commercial | $1725.00 | 4×2 / 2×4 | 4 | `furniture-endurance-dining-booth` |
| F074 | Hospitality Dining Booth | `hospitality-dining-booth` | premium | $1817.00 | 4×2 / 2×4 | 4 | `furniture-hospitality-dining-booth` |
| F075 | Precision Dining Booth | `precision-dining-booth` | iconic | $2233.00 | 4×2 / 2×4 | 5 | `furniture-precision-dining-booth` |
| F076 | Reclaimed Dining Booth | `reclaimed-dining-booth` | artisan | $1509.00 | 4×2 / 2×4 | 4 | `furniture-reclaimed-dining-booth` |

### Family 6 · Host Podium

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F077 | Essential Host Podium | `essential-host-podium` | value | $662.00 | 2×1 / 1×2 | – | `furniture-essential-host-podium` |
| F078 | Craftsman Host Podium | `craftsman-host-podium` | premium | $1178.00 | 2×1 / 1×2 | – | `furniture-craftsman-host-podium` |
| F079 | Endurance Host Podium | `endurance-host-podium` | commercial | $1030.00 | 2×1 / 1×2 | – | `furniture-endurance-host-podium` |
| F080 | Hospitality Host Podium | `hospitality-host-podium` | premium | $1086.00 | 2×1 / 1×2 | – | `furniture-hospitality-host-podium` |
| F081 | Precision Host Podium | `precision-host-podium` | iconic | $1334.00 | 2×1 / 1×2 | – | `furniture-precision-host-podium` |
| F082 | Reclaimed Host Podium | `reclaimed-host-podium` | artisan | $902.00 | 2×1 / 1×2 | – | `furniture-reclaimed-host-podium` |

### Family 7 · Server Console

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F083 | Essential Server Console | `essential-server-console` | value | $1066.00 | 3×2 / 2×3 | – | `furniture-essential-server-console` |
| F084 | Craftsman Server Console | `craftsman-server-console` | premium | $1894.00 | 3×2 / 2×3 | – | `furniture-craftsman-server-console` |
| F085 | Endurance Server Console | `endurance-server-console` | commercial | $1658.00 | 3×2 / 2×3 | – | `furniture-endurance-server-console` |
| F086 | Hospitality Server Console | `hospitality-server-console` | premium | $1746.00 | 3×2 / 2×3 | – | `furniture-hospitality-server-console` |
| F087 | Precision Server Console | `precision-server-console` | iconic | $2146.00 | 3×2 / 2×3 | – | `furniture-precision-server-console` |
| F088 | Reclaimed Server Console | `reclaimed-server-console` | artisan | $1450.00 | 3×2 / 2×3 | – | `furniture-reclaimed-server-console` |

### Family 8 · Beverage Station

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F089 | Essential Beverage Station | `essential-beverage-station` | value | $1325.00 | 3×2 / 2×3 | – | `furniture-essential-beverage-station` |
| F090 | Craftsman Beverage Station | `craftsman-beverage-station` | premium | $2355.00 | 3×2 / 2×3 | – | `furniture-craftsman-beverage-station` |
| F091 | Endurance Beverage Station | `endurance-beverage-station` | commercial | $2061.00 | 3×2 / 2×3 | – | `furniture-endurance-beverage-station` |
| F092 | Hospitality Beverage Station | `hospitality-beverage-station` | premium | $2171.00 | 3×2 / 2×3 | – | `furniture-hospitality-beverage-station` |
| F093 | Precision Beverage Station | `precision-beverage-station` | iconic | $2668.00 | 3×2 / 2×3 | – | `furniture-precision-beverage-station` |
| F094 | Reclaimed Beverage Station | `reclaimed-beverage-station` | artisan | $1803.00 | 3×2 / 2×3 | – | `furniture-reclaimed-beverage-station` |

### Family 9 · POS Workstation

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F095 | Essential POS Workstation | `essential-pos-workstation` | value | $907.00 | 2×1 / 1×2 | – | `furniture-essential-pos-workstation` |
| F096 | Craftsman POS Workstation | `craftsman-pos-workstation` | premium | $1613.00 | 2×1 / 1×2 | – | `furniture-craftsman-pos-workstation` |
| F097 | Endurance POS Workstation | `endurance-pos-workstation` | commercial | $1411.00 | 2×1 / 1×2 | – | `furniture-endurance-pos-workstation` |
| F098 | Hospitality POS Workstation | `hospitality-pos-workstation` | premium | $1487.00 | 2×1 / 1×2 | – | `furniture-hospitality-pos-workstation` |
| F099 | Precision POS Workstation | `precision-pos-workstation` | iconic | $1827.00 | 2×1 / 1×2 | – | `furniture-precision-pos-workstation` |
| F100 | Reclaimed POS Workstation | `reclaimed-pos-workstation` | artisan | $1235.00 | 2×1 / 1×2 | – | `furniture-reclaimed-pos-workstation` |

### Family 10 · Bussing Station

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F101 | Essential Bussing Station | `essential-bussing-station` | value | $706.00 | 2×2 / 2×2 | – | `furniture-essential-bussing-station` |
| F102 | Craftsman Bussing Station | `craftsman-bussing-station` | premium | $1254.00 | 2×2 / 2×2 | – | `furniture-craftsman-bussing-station` |
| F103 | Endurance Bussing Station | `endurance-bussing-station` | commercial | $1098.00 | 2×2 / 2×2 | – | `furniture-endurance-bussing-station` |
| F104 | Hospitality Bussing Station | `hospitality-bussing-station` | premium | $1156.00 | 2×2 / 2×2 | – | `furniture-hospitality-bussing-station` |
| F105 | Precision Bussing Station | `precision-bussing-station` | iconic | $1421.00 | 2×2 / 2×2 | – | `furniture-precision-bussing-station` |
| F106 | Reclaimed Bussing Station | `reclaimed-bussing-station` | artisan | $960.00 | 2×2 / 2×2 | – | `furniture-reclaimed-bussing-station` |

### Family 11 · Restaurant Range

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F107 | Essential Restaurant Range | `essential-restaurant-range` | value | $3154.00 | 4×3 / 3×4 | – | `furniture-essential-restaurant-range` |
| F108 | Craftsman Restaurant Range | `craftsman-restaurant-range` | premium | $5606.00 | 4×3 / 3×4 | – | `furniture-craftsman-restaurant-range` |
| F109 | Endurance Restaurant Range | `endurance-restaurant-range` | commercial | $4906.00 | 4×3 / 3×4 | – | `furniture-endurance-restaurant-range` |
| F110 | Hospitality Restaurant Range | `hospitality-restaurant-range` | premium | $5168.00 | 4×3 / 3×4 | – | `furniture-hospitality-restaurant-range` |
| F111 | Precision Restaurant Range | `precision-restaurant-range` | iconic | $6351.00 | 4×3 / 3×4 | – | `furniture-precision-restaurant-range` |
| F112 | Reclaimed Restaurant Range | `reclaimed-restaurant-range` | artisan | $4292.00 | 4×3 / 3×4 | – | `furniture-reclaimed-restaurant-range` |

### Family 12 · Convection Oven

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F113 | Essential Convection Oven | `essential-convection-oven-line` | value | $2750.00 | 3×3 / 3×3 | – | `furniture-essential-convection-oven-line` |
| F114 | Craftsman Convection Oven | `craftsman-convection-oven-line` | premium | $4890.00 | 3×3 / 3×3 | – | `furniture-craftsman-convection-oven-line` |
| F115 | Endurance Convection Oven | `endurance-convection-oven-line` | commercial | $4278.00 | 3×3 / 3×3 | – | `furniture-endurance-convection-oven-line` |
| F116 | Hospitality Convection Oven | `hospitality-convection-oven-line` | premium | $4508.00 | 3×3 / 3×3 | – | `furniture-hospitality-convection-oven-line` |
| F117 | Precision Convection Oven | `precision-convection-oven-line` | iconic | $5539.00 | 3×3 / 3×3 | – | `furniture-precision-convection-oven-line` |
| F118 | Reclaimed Convection Oven | `reclaimed-convection-oven-line` | artisan | $3744.00 | 3×3 / 3×3 | – | `furniture-reclaimed-convection-oven-line` |

### Family 13 · Plancha Griddle

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F119 | Essential Plancha Griddle | `essential-plancha-griddle` | value | $2117.00 | 3×2 / 2×3 | – | `furniture-essential-plancha-griddle` |
| F120 | Craftsman Plancha Griddle | `craftsman-plancha-griddle` | premium | $3763.00 | 3×2 / 2×3 | – | `furniture-craftsman-plancha-griddle` |
| F121 | Endurance Plancha Griddle | `endurance-plancha-griddle` | commercial | $3293.00 | 3×2 / 2×3 | – | `furniture-endurance-plancha-griddle` |
| F122 | Hospitality Plancha Griddle | `hospitality-plancha-griddle` | premium | $3469.00 | 3×2 / 2×3 | – | `furniture-hospitality-plancha-griddle` |
| F123 | Precision Plancha Griddle | `precision-plancha-griddle` | iconic | $4263.00 | 3×2 / 2×3 | – | `furniture-precision-plancha-griddle` |
| F124 | Reclaimed Plancha Griddle | `reclaimed-plancha-griddle` | artisan | $2881.00 | 3×2 / 2×3 | – | `furniture-reclaimed-plancha-griddle` |

### Family 14 · Fry Station

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F125 | Essential Fry Station | `essential-fry-station` | value | $2362.00 | 3×2 / 2×3 | – | `furniture-essential-fry-station` |
| F126 | Craftsman Fry Station | `craftsman-fry-station` | premium | $4198.00 | 3×2 / 2×3 | – | `furniture-craftsman-fry-station` |
| F127 | Endurance Fry Station | `endurance-fry-station` | commercial | $3674.00 | 3×2 / 2×3 | – | `furniture-endurance-fry-station` |
| F128 | Hospitality Fry Station | `hospitality-fry-station` | premium | $3870.00 | 3×2 / 2×3 | – | `furniture-hospitality-fry-station` |
| F129 | Precision Fry Station | `precision-fry-station` | iconic | $4756.00 | 3×2 / 2×3 | – | `furniture-precision-fry-station` |
| F130 | Reclaimed Fry Station | `reclaimed-fry-station` | artisan | $3214.00 | 3×2 / 2×3 | – | `furniture-reclaimed-fry-station` |

### Family 15 · Prep Counter

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F131 | Essential Prep Counter | `essential-prep-counter` | value | $1613.00 | 4×2 / 2×4 | – | `furniture-essential-prep-counter` |
| F132 | Craftsman Prep Counter | `craftsman-prep-counter` | premium | $2867.00 | 4×2 / 2×4 | – | `furniture-craftsman-prep-counter` |
| F133 | Endurance Prep Counter | `endurance-prep-counter` | commercial | $2509.00 | 4×2 / 2×4 | – | `furniture-endurance-prep-counter` |
| F134 | Hospitality Prep Counter | `hospitality-prep-counter` | premium | $2643.00 | 4×2 / 2×4 | – | `furniture-hospitality-prep-counter` |
| F135 | Precision Prep Counter | `precision-prep-counter` | iconic | $3248.00 | 4×2 / 2×4 | – | `furniture-precision-prep-counter` |
| F136 | Reclaimed Prep Counter | `reclaimed-prep-counter` | artisan | $2195.00 | 4×2 / 2×4 | – | `furniture-reclaimed-prep-counter` |

### Family 16 · Expo Pass

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F137 | Essential Expo Pass | `essential-expo-pass` | value | $2059.00 | 4×1 / 1×4 | – | `furniture-essential-expo-pass` |
| F138 | Craftsman Expo Pass | `craftsman-expo-pass` | premium | $3661.00 | 4×1 / 1×4 | – | `furniture-craftsman-expo-pass` |
| F139 | Endurance Expo Pass | `endurance-expo-pass` | commercial | $3203.00 | 4×1 / 1×4 | – | `furniture-endurance-expo-pass` |
| F140 | Hospitality Expo Pass | `hospitality-expo-pass` | premium | $3375.00 | 4×1 / 1×4 | – | `furniture-hospitality-expo-pass` |
| F141 | Precision Expo Pass | `precision-expo-pass` | iconic | $4147.00 | 4×1 / 1×4 | – | `furniture-precision-expo-pass` |
| F142 | Reclaimed Expo Pass | `reclaimed-expo-pass` | artisan | $2803.00 | 4×1 / 1×4 | – | `furniture-reclaimed-expo-pass` |

### Family 17 · Combi Oven

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F143 | Essential Combi Oven | `essential-combi-oven` | value | $4406.00 | 3×3 / 3×3 | – | `furniture-essential-combi-oven` |
| F144 | Craftsman Combi Oven | `craftsman-combi-oven` | premium | $7834.00 | 3×3 / 3×3 | – | `furniture-craftsman-combi-oven` |
| F145 | Endurance Combi Oven | `endurance-combi-oven` | commercial | $6854.00 | 3×3 / 3×3 | – | `furniture-endurance-combi-oven` |
| F146 | Hospitality Combi Oven | `hospitality-combi-oven` | premium | $7222.00 | 3×3 / 3×3 | – | `furniture-hospitality-combi-oven` |
| F147 | Precision Combi Oven | `precision-combi-oven` | iconic | $8874.00 | 3×3 / 3×3 | – | `furniture-precision-combi-oven` |
| F148 | Reclaimed Combi Oven | `reclaimed-combi-oven` | artisan | $5998.00 | 3×3 / 3×3 | – | `furniture-reclaimed-combi-oven` |

### Family 18 · Dish Machine

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F149 | Essential Dish Machine | `essential-dish-machine` | value | $3931.00 | 4×3 / 3×4 | – | `furniture-essential-dish-machine` |
| F150 | Craftsman Dish Machine | `craftsman-dish-machine` | premium | $6989.00 | 4×3 / 3×4 | – | `furniture-craftsman-dish-machine` |
| F151 | Endurance Dish Machine | `endurance-dish-machine` | commercial | $6115.00 | 4×3 / 3×4 | – | `furniture-endurance-dish-machine` |
| F152 | Hospitality Dish Machine | `hospitality-dish-machine` | premium | $6443.00 | 4×3 / 3×4 | – | `furniture-hospitality-dish-machine` |
| F153 | Precision Dish Machine | `precision-dish-machine` | iconic | $7917.00 | 4×3 / 3×4 | – | `furniture-precision-dish-machine` |
| F154 | Reclaimed Dish Machine | `reclaimed-dish-machine` | artisan | $5351.00 | 4×3 / 3×4 | – | `furniture-reclaimed-dish-machine` |

### Family 19 · Pot-Wash Sink

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F155 | Essential Pot-Wash Sink | `essential-pot-wash-sink` | value | $1570.00 | 4×2 / 2×4 | – | `furniture-essential-pot-wash-sink` |
| F156 | Craftsman Pot-Wash Sink | `craftsman-pot-wash-sink` | premium | $2790.00 | 4×2 / 2×4 | – | `furniture-craftsman-pot-wash-sink` |
| F157 | Endurance Pot-Wash Sink | `endurance-pot-wash-sink` | commercial | $2442.00 | 4×2 / 2×4 | – | `furniture-endurance-pot-wash-sink` |
| F158 | Hospitality Pot-Wash Sink | `hospitality-pot-wash-sink` | premium | $2572.00 | 4×2 / 2×4 | – | `furniture-hospitality-pot-wash-sink` |
| F159 | Precision Pot-Wash Sink | `precision-pot-wash-sink` | iconic | $3161.00 | 4×2 / 2×4 | – | `furniture-precision-pot-wash-sink` |
| F160 | Reclaimed Pot-Wash Sink | `reclaimed-pot-wash-sink` | artisan | $2136.00 | 4×2 / 2×4 | – | `furniture-reclaimed-pot-wash-sink` |

### Family 20 · Mop Basin

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F161 | Essential Mop Basin | `essential-mop-basin` | value | $547.00 | 2×2 / 2×2 | – | `furniture-essential-mop-basin` |
| F162 | Craftsman Mop Basin | `craftsman-mop-basin` | premium | $973.00 | 2×2 / 2×2 | – | `furniture-craftsman-mop-basin` |
| F163 | Endurance Mop Basin | `endurance-mop-basin` | commercial | $851.00 | 2×2 / 2×2 | – | `furniture-endurance-mop-basin` |
| F164 | Hospitality Mop Basin | `hospitality-mop-basin` | premium | $897.00 | 2×2 / 2×2 | – | `furniture-hospitality-mop-basin` |
| F165 | Precision Mop Basin | `precision-mop-basin` | iconic | $1102.00 | 2×2 / 2×2 | – | `furniture-precision-mop-basin` |
| F166 | Reclaimed Mop Basin | `reclaimed-mop-basin` | artisan | $745.00 | 2×2 / 2×2 | – | `furniture-reclaimed-mop-basin` |

### Family 21 · Waste Sorter

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F167 | Essential Waste Sorter | `essential-waste-sorter` | value | $806.00 | 3×2 / 2×3 | – | `furniture-essential-waste-sorter` |
| F168 | Craftsman Waste Sorter | `craftsman-waste-sorter` | premium | $1434.00 | 3×2 / 2×3 | – | `furniture-craftsman-waste-sorter` |
| F169 | Endurance Waste Sorter | `endurance-waste-sorter` | commercial | $1254.00 | 3×2 / 2×3 | – | `furniture-endurance-waste-sorter` |
| F170 | Hospitality Waste Sorter | `hospitality-waste-sorter` | premium | $1322.00 | 3×2 / 2×3 | – | `furniture-hospitality-waste-sorter` |
| F171 | Precision Waste Sorter | `precision-waste-sorter` | iconic | $1624.00 | 3×2 / 2×3 | – | `furniture-precision-waste-sorter` |
| F172 | Reclaimed Waste Sorter | `reclaimed-waste-sorter` | artisan | $1098.00 | 3×2 / 2×3 | – | `furniture-reclaimed-waste-sorter` |

### Family 22 · Spill Cart

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F173 | Essential Spill Cart | `essential-spill-cart` | value | $605.00 | 2×1 / 1×2 | – | `furniture-essential-spill-cart` |
| F174 | Craftsman Spill Cart | `craftsman-spill-cart` | premium | $1075.00 | 2×1 / 1×2 | – | `furniture-craftsman-spill-cart` |
| F175 | Endurance Spill Cart | `endurance-spill-cart` | commercial | $941.00 | 2×1 / 1×2 | – | `furniture-endurance-spill-cart` |
| F176 | Hospitality Spill Cart | `hospitality-spill-cart` | premium | $991.00 | 2×1 / 1×2 | – | `furniture-hospitality-spill-cart` |
| F177 | Precision Spill Cart | `precision-spill-cart` | iconic | $1218.00 | 2×1 / 1×2 | – | `furniture-precision-spill-cart` |
| F178 | Reclaimed Spill Cart | `reclaimed-spill-cart` | artisan | $823.00 | 2×1 / 1×2 | – | `furniture-reclaimed-spill-cart` |

### Family 23 · Dry Storage Rack

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F179 | Essential Dry Storage Rack | `essential-dry-rack-line` | value | $662.00 | 3×1 / 1×3 | – | `furniture-essential-dry-rack-line` |
| F180 | Craftsman Dry Storage Rack | `craftsman-dry-rack-line` | premium | $1178.00 | 3×1 / 1×3 | – | `furniture-craftsman-dry-rack-line` |
| F181 | Endurance Dry Storage Rack | `endurance-dry-rack-line` | commercial | $1030.00 | 3×1 / 1×3 | – | `furniture-endurance-dry-rack-line` |
| F182 | Hospitality Dry Storage Rack | `hospitality-dry-rack-line` | premium | $1086.00 | 3×1 / 1×3 | – | `furniture-hospitality-dry-rack-line` |
| F183 | Precision Dry Storage Rack | `precision-dry-rack-line` | iconic | $1334.00 | 3×1 / 1×3 | – | `furniture-precision-dry-rack-line` |
| F184 | Reclaimed Dry Storage Rack | `reclaimed-dry-rack-line` | artisan | $902.00 | 3×1 / 1×3 | – | `furniture-reclaimed-dry-rack-line` |

### Family 24 · Cold Storage Rack

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F185 | Essential Cold Storage Rack | `essential-cold-rack` | value | $1066.00 | 3×1 / 1×3 | – | `furniture-essential-cold-rack` |
| F186 | Craftsman Cold Storage Rack | `craftsman-cold-rack` | premium | $1894.00 | 3×1 / 1×3 | – | `furniture-craftsman-cold-rack` |
| F187 | Endurance Cold Storage Rack | `endurance-cold-rack` | commercial | $1658.00 | 3×1 / 1×3 | – | `furniture-endurance-cold-rack` |
| F188 | Hospitality Cold Storage Rack | `hospitality-cold-rack` | premium | $1746.00 | 3×1 / 1×3 | – | `furniture-hospitality-cold-rack` |
| F189 | Precision Cold Storage Rack | `precision-cold-rack` | iconic | $2146.00 | 3×1 / 1×3 | – | `furniture-precision-cold-rack` |
| F190 | Reclaimed Cold Storage Rack | `reclaimed-cold-rack` | artisan | $1450.00 | 3×1 / 1×3 | – | `furniture-reclaimed-cold-rack` |

### Family 25 · Linen Cabinet

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F191 | Essential Linen Cabinet | `essential-linen-cabinet` | value | $634.00 | 2×1 / 1×2 | – | `furniture-essential-linen-cabinet` |
| F192 | Craftsman Linen Cabinet | `craftsman-linen-cabinet` | premium | $1126.00 | 2×1 / 1×2 | – | `furniture-craftsman-linen-cabinet` |
| F193 | Endurance Linen Cabinet | `endurance-linen-cabinet` | commercial | $986.00 | 2×1 / 1×2 | – | `furniture-endurance-linen-cabinet` |
| F194 | Hospitality Linen Cabinet | `hospitality-linen-cabinet` | premium | $1038.00 | 2×1 / 1×2 | – | `furniture-hospitality-linen-cabinet` |
| F195 | Precision Linen Cabinet | `precision-linen-cabinet` | iconic | $1276.00 | 2×1 / 1×2 | – | `furniture-precision-linen-cabinet` |
| F196 | Reclaimed Linen Cabinet | `reclaimed-linen-cabinet` | artisan | $862.00 | 2×1 / 1×2 | – | `furniture-reclaimed-linen-cabinet` |

### Family 26 · Room Divider

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F197 | Essential Room Divider | `essential-room-divider` | value | $490.00 | 2×1 / 1×2 | – | `furniture-essential-room-divider` |
| F198 | Craftsman Room Divider | `craftsman-room-divider` | premium | $870.00 | 2×1 / 1×2 | – | `furniture-craftsman-room-divider` |
| F199 | Endurance Room Divider | `endurance-room-divider` | commercial | $762.00 | 2×1 / 1×2 | – | `furniture-endurance-room-divider` |
| F200 | Hospitality Room Divider | `hospitality-room-divider` | premium | $802.00 | 2×1 / 1×2 | – | `furniture-hospitality-room-divider` |
| F201 | Precision Room Divider | `precision-room-divider` | iconic | $986.00 | 2×1 / 1×2 | – | `furniture-precision-room-divider` |
| F202 | Reclaimed Room Divider | `reclaimed-room-divider` | artisan | $666.00 | 2×1 / 1×2 | – | `furniture-reclaimed-room-divider` |

### Family 27 · Planter Feature

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F203 | Essential Planter Feature | `essential-planter-feature` | value | $533.00 | 2×2 / 2×2 | – | `furniture-essential-planter-feature` |
| F204 | Craftsman Planter Feature | `craftsman-planter-feature` | premium | $947.00 | 2×2 / 2×2 | – | `furniture-craftsman-planter-feature` |
| F205 | Endurance Planter Feature | `endurance-planter-feature` | commercial | $829.00 | 2×2 / 2×2 | – | `furniture-endurance-planter-feature` |
| F206 | Hospitality Planter Feature | `hospitality-planter-feature` | premium | $873.00 | 2×2 / 2×2 | – | `furniture-hospitality-planter-feature` |
| F207 | Precision Planter Feature | `precision-planter-feature` | iconic | $1073.00 | 2×2 / 2×2 | – | `furniture-precision-planter-feature` |
| F208 | Reclaimed Planter Feature | `reclaimed-planter-feature` | artisan | $725.00 | 2×2 / 2×2 | – | `furniture-reclaimed-planter-feature` |

### Family 28 · Acoustic Light

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F209 | Essential Acoustic Light | `essential-acoustic-light` | value | $835.00 | 2×1 / 1×2 | – | `furniture-essential-acoustic-light` |
| F210 | Craftsman Acoustic Light | `craftsman-acoustic-light` | premium | $1485.00 | 2×1 / 1×2 | – | `furniture-craftsman-acoustic-light` |
| F211 | Endurance Acoustic Light | `endurance-acoustic-light` | commercial | $1299.00 | 2×1 / 1×2 | – | `furniture-endurance-acoustic-light` |
| F212 | Hospitality Acoustic Light | `hospitality-acoustic-light` | premium | $1369.00 | 2×1 / 1×2 | – | `furniture-hospitality-acoustic-light` |
| F213 | Precision Acoustic Light | `precision-acoustic-light` | iconic | $1682.00 | 2×1 / 1×2 | – | `furniture-precision-acoustic-light` |
| F214 | Reclaimed Acoustic Light | `reclaimed-acoustic-light` | artisan | $1137.00 | 2×1 / 1×2 | – | `furniture-reclaimed-acoustic-light` |

### Family 29 · Manager Desk

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F215 | Essential Manager Desk | `essential-manager-desk-line` | value | $893.00 | 3×2 / 2×3 | – | `furniture-essential-manager-desk-line` |
| F216 | Craftsman Manager Desk | `craftsman-manager-desk-line` | premium | $1587.00 | 3×2 / 2×3 | – | `furniture-craftsman-manager-desk-line` |
| F217 | Endurance Manager Desk | `endurance-manager-desk-line` | commercial | $1389.00 | 3×2 / 2×3 | – | `furniture-endurance-manager-desk-line` |
| F218 | Hospitality Manager Desk | `hospitality-manager-desk-line` | premium | $1463.00 | 3×2 / 2×3 | – | `furniture-hospitality-manager-desk-line` |
| F219 | Precision Manager Desk | `precision-manager-desk-line` | iconic | $1798.00 | 3×2 / 2×3 | – | `furniture-precision-manager-desk-line` |
| F220 | Reclaimed Manager Desk | `reclaimed-manager-desk-line` | artisan | $1215.00 | 3×2 / 2×3 | – | `furniture-reclaimed-manager-desk-line` |

### Family 30 · Scheduling Board

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F221 | Essential Scheduling Board | `essential-scheduling-board` | value | $619.00 | 2×1 / 1×2 | – | `furniture-essential-scheduling-board` |
| F222 | Craftsman Scheduling Board | `craftsman-scheduling-board` | premium | $1101.00 | 2×1 / 1×2 | – | `furniture-craftsman-scheduling-board` |
| F223 | Endurance Scheduling Board | `endurance-scheduling-board` | commercial | $963.00 | 2×1 / 1×2 | – | `furniture-endurance-scheduling-board` |
| F224 | Hospitality Scheduling Board | `hospitality-scheduling-board` | premium | $1015.00 | 2×1 / 1×2 | – | `furniture-hospitality-scheduling-board` |
| F225 | Precision Scheduling Board | `precision-scheduling-board` | iconic | $1247.00 | 2×1 / 1×2 | – | `furniture-precision-scheduling-board` |
| F226 | Reclaimed Scheduling Board | `reclaimed-scheduling-board` | artisan | $843.00 | 2×1 / 1×2 | – | `furniture-reclaimed-scheduling-board` |

### Summer Street Fair

| No. | Name | ID | Tier | Price | Tiles 0° / 90° | Seats | Asset key |
|---|---|---|---|---:|---|---:|---|
| F227 | Tomato Patio Two-Top | `summer-patio-two` | core | $520.00 | 2×2 / 2×2 | 2 | `summer-patio-two` |
| F228 | Street-Fair Drinks Cart | `summer-lemonade` | core | $880.00 | 2×1 / 1×2 | – | `summer-lemonade` |
| F229 | Mustard Market Canopy | `summer-canopy` | core | $690.00 | 3×2 / 2×3 | – | `summer-canopy` |

## Inventory · 45 icons

These live under `apps/client-godot/assets/items/`. Inventory icons stay upright in UI and do not need world rotations.

### Shared

| No. | Name | ID | Kind | Tier | Price | Filename |
|---|---|---|---|---|---:|---|
| I001 | Economy Nonslip Shoes | `economy-nonslip-shoes` | equipment | basic | $35.00 | `role-equipment-shared-economy-nonslip-shoes.png` |
| I002 | Compression Service Shoes | `compression-service-shoes` | equipment | premium | $128.00 | `role-equipment-shared-compression-service-shoes.png` |
| I003 | Magnetic Pocket Flashlight | `magnetic-pocket-flashlight` | equipment | professional | $32.00 | `role-equipment-shared-magnetic-pocket-flashlight.png` |

### manager

| No. | Name | ID | Kind | Tier | Price | Filename |
|---|---|---|---|---|---:|---|
| I004 | Service Grid Clipboard | `manager-service-clipboard` | equipment | basic | $18.00 | `role-equipment-manager-service-grid-clipboard.png` |
| I005 | Single-Ear Floor Radio | `manager-radio-headset` | equipment | professional | $89.00 | `role-equipment-manager-single-ear-floor-radio.png` |
| I006 | Floor Plan Folio | `manager-floor-plan-folio` | equipment | professional | $46.00 | `role-equipment-manager-floor-plan-folio.png` |
| I007 | Service Recovery Cards | `manager-recovery-cards` | equipment | specialist | $54.00 | `role-equipment-manager-service-recovery-cards.png` |
| I008 | Morale Candy Tin | `manager-morale-candy-tin` | consumable | basic | $6.50 | `role-equipment-manager-morale-candy-tin.png` |
| I009 | Incident Seal Kit | `manager-incident-seal-kit` | consumable | specialist | $14.50 | `role-equipment-manager-incident-seal-kit.png` |

### owner

| No. | Name | ID | Kind | Tier | Price | Filename |
|---|---|---|---|---|---:|---|
| I010 | House Leather Ledger | `owner-leather-ledger` | equipment | basic | $39.00 | `role-equipment-owner-house-leather-ledger.png` |
| I011 | Operations Tablet | `owner-operations-tablet` | equipment | premium | $480.00 | `role-equipment-owner-operations-tablet.png` |
| I012 | Lease Scenario Calculator | `owner-lease-calculator` | equipment | professional | $74.00 | `role-equipment-owner-lease-scenario-calculator.png` |
| I013 | Pocket Notebook | `owner-tasting-notebook` | equipment | specialist | $62.00 | `role-equipment-owner-concept-tasting-notebook.png` |
| I014 | Letterpress Networking Cards | `owner-networking-cards` | consumable | professional | $9.00 | `role-equipment-owner-letterpress-networking-cards.png` |
| I015 | Local Market Scout Pass | `owner-market-scout-pass` | consumable | specialist | $42.00 | `role-equipment-owner-local-market-scout-pass.png` |

### server

| No. | Name | ID | Kind | Tier | Price | Filename |
|---|---|---|---|---|---:|---|
| I016 | Balanced Service Pen | `server-click-pen` | equipment | basic | $9.00 | `role-equipment-server-balanced-service-pen.png` |
| I017 | Waterproof Order Pad | `server-waterproof-order-pad` | equipment | professional | $38.00 | `role-equipment-server-waterproof-order-pad.png` |
| I018 | Double-Hinge Waiter's Corkscrew | `server-waiters-corkscrew` | equipment | professional | $44.00 | `role-equipment-server-double-hinge-corkscrew.png` |
| I019 | High-Grip Cork Tray | `server-cork-tray` | equipment | specialist | $68.00 | `role-equipment-server-high-grip-cork-tray.png` |
| I020 | Unscented Palate Mints | `server-palate-mints` | consumable | basic | $3.50 | `role-equipment-server-unscented-palate-mints.png` |
| I021 | Tablecloth Rescue Pen | `server-stain-rescue-pen` | consumable | specialist | $7.25 | `role-equipment-server-tablecloth-rescue-pen.png` |

### dishwasher

| No. | Name | ID | Kind | Tier | Price | Filename |
|---|---|---|---|---|---:|---|
| I022 | Focused Pre-Rinse Nozzle | `dish-high-pressure-nozzle` | equipment | professional | $76.00 | `role-equipment-dish-focused-pre-rinse-nozzle.png` |
| I023 | Silicone Rack Hook | `dish-silicone-rack-hook` | equipment | basic | $24.00 | `role-equipment-dish-silicone-rack-hook.png` |
| I024 | Digital Sanitizer Test Reader | `dish-digital-test-reader` | equipment | specialist | $156.00 | `role-equipment-dish-digital-sanitizer-test-reader.png` |
| I025 | Steam-Shell Gauntlets | `dish-steam-gauntlets` | equipment | premium | $112.00 | `role-equipment-dish-steam-shell-gauntlets.png` |
| I026 | Enzymatic Detergent Dose | `dish-enzymatic-detergent` | consumable | professional | $5.25 | `role-equipment-dish-enzymatic-detergent-dose.png` |
| I027 | Quick Deliming Pouch | `dish-deliming-pouch` | consumable | specialist | $18.50 | `role-equipment-dish-quick-deliming-pouch.png` |

### chef

| No. | Name | ID | Kind | Tier | Price | Filename |
|---|---|---|---|---|---:|---|
| I028 | Forged Eight-Inch Chef Knife | `chef-forged-knife` | equipment | professional | $185.00 | `role-equipment-chef-forged-eight-inch-knife.png` |
| I029 | Fast-Read Folding Thermometer | `chef-folding-thermometer` | equipment | professional | $92.00 | `role-equipment-chef-fast-read-folding-thermometer.png` |
| I030 | Offset Plating Tweezers | `chef-plating-tweezers` | equipment | specialist | $68.00 | `role-equipment-chef-offset-plating-tweezers.png` |
| I031 | Tasting Spoon Wallet | `chef-tasting-spoon-wallet` | equipment | premium | $124.00 | `role-equipment-chef-tasting-spoon-wallet.png` |
| I032 | Diamond Sharpening Strip | `chef-diamond-sharpening-strip` | consumable | professional | $11.00 | `role-equipment-chef-diamond-sharpening-strip.png` |
| I033 | Neutral Palate Rinse | `chef-palate-rinse` | consumable | specialist | $8.75 | `role-equipment-chef-neutral-palate-rinse.png` |

### cook

| No. | Name | ID | Kind | Tier | Price | Filename |
|---|---|---|---|---|---:|---|
| I034 | Flexible Fish Turner | `cook-fish-turner` | equipment | basic | $36.00 | `role-equipment-cook-flexible-fish-turner.png` |
| I035 | Four-Channel Station Timer | `cook-four-channel-timer` | equipment | professional | $59.00 | `role-equipment-cook-four-channel-station-timer.png` |
| I036 | Color-Coded Bottle Holster | `cook-bottle-holster` | equipment | professional | $47.00 | `role-equipment-cook-color-coded-bottle-holster.png` |
| I037 | Fine-Mesh Cut Glove | `cook-chainmail-cut-glove` | equipment | premium | $138.00 | `role-equipment-cook-fine-mesh-cut-glove.png` |
| I038 | Pan Seasoning Wipe | `cook-pan-seasoning-wipe` | consumable | professional | $6.25 | `role-equipment-cook-pan-seasoning-wipe.png` |
| I039 | Kitchen Burn Gel Sachet | `cook-burn-gel-sachet` | consumable | specialist | $9.50 | `role-equipment-cook-kitchen-burn-gel-sachet.png` |

### host-busser

| No. | Name | ID | Kind | Tier | Price | Filename |
|---|---|---|---|---|---:|---|
| I040 | Tabbed Reservation Book | `host-reservation-book` | equipment | basic | $26.00 | `role-equipment-host-tabbed-reservation-book.png` |
| I041 | Glare-Free Seating Tablet | `host-seating-tablet` | equipment | premium | $365.00 | `role-equipment-host-glare-free-seating-tablet.png` |
| I042 | Brass Crumb Scraper | `host-brass-crumb-scraper` | equipment | professional | $31.00 | `role-equipment-host-brass-crumb-scraper.png` |
| I043 | Balanced Bus-Tub Harness | `host-bus-tub-harness` | equipment | specialist | $84.00 | `role-equipment-host-balanced-bus-tub-harness.png` |
| I044 | Reset Caddy Refill | `host-sanitizer-caddy-refill` | consumable | basic | $4.75 | `role-equipment-host-reset-caddy-refill.png` |
| I045 | Little Guest Activity Pack | `host-guest-activity-pack` | consumable | specialist | $7.75 | `role-equipment-host-little-guest-activity-pack.png` |

## Construction · 152 PNGs

See the [construction manifest](construction-manifest.json) for actual images and anchors. Each floor uses one 128 × 64 diamond. Prices below come from the enabled pack. See the [shift tradeoff proposal](../docs/SHIFT_TRADEOFFS.md) for proposed service effects.

### Floor diamonds

| No. | Material | Price per cell | File under `artwork/construction/floors/` |
|---|---|---:|---|
| T001 | Sealed Concrete | $12.00 | `floor-sealed-concrete.png` |
| T002 | Quarry Tile | $22.00 | `floor-quarry-tile.png` |
| T003 | White Hex Tile | $31.00 | `floor-white-hex.png` |
| T004 | Slate Tile | $42.00 | `floor-slate-tile.png` |
| T005 | Oak Plank | $48.00 | `floor-oak-plank.png` |
| T006 | Walnut Plank | $66.00 | `floor-walnut-plank.png` |
| T007 | Terrazzo | $72.00 | `floor-terrazzo.png` |
| T008 | Patterned Cement Tile | $56.00 | `floor-pattern-cement.png` |
| T009 | Commercial Vinyl | $18.00 | `floor-commercial-vinyl.png` |
| T010 | Kitchen Rubber Flooring | $36.00 | `floor-rubber-kitchen.png` |
| T011 | Entry Mat System | $29.00 | `floor-entry-mat.png` |
| T012 | Outdoor Paver | $35.00 | `floor-outdoor-paver.png` |

### Walls and openings

One row represents four edge views. Use `artwork/construction/<key>/<rotation>.png`. Openings share their wall material's base cost.

| No. | Finish | Opening | Price per edge | Key |
|---|---|---|---:|---|
| W001 | Painted Plaster | solid | $35.00 | `wall-painted-plaster-solid` |
| W002 | Painted Plaster | door | $35.00 | `wall-painted-plaster-door` |
| W003 | Painted Plaster | service-door | $35.00 | `wall-painted-plaster-service-door` |
| W004 | Painted Plaster | window | $35.00 | `wall-painted-plaster-window` |
| W005 | Painted Plaster | arch | $35.00 | `wall-painted-plaster-arch` |
| W006 | Subway Tile | solid | $65.00 | `wall-subway-tile-solid` |
| W007 | Subway Tile | door | $65.00 | `wall-subway-tile-door` |
| W008 | Subway Tile | service-door | $65.00 | `wall-subway-tile-service-door` |
| W009 | Subway Tile | window | $65.00 | `wall-subway-tile-window` |
| W010 | Subway Tile | arch | $65.00 | `wall-subway-tile-arch` |
| W011 | Exposed Brick | solid | $82.00 | `wall-exposed-brick-solid` |
| W012 | Exposed Brick | door | $82.00 | `wall-exposed-brick-door` |
| W013 | Exposed Brick | service-door | $82.00 | `wall-exposed-brick-service-door` |
| W014 | Exposed Brick | window | $82.00 | `wall-exposed-brick-window` |
| W015 | Exposed Brick | arch | $82.00 | `wall-exposed-brick-arch` |
| W016 | Oak Panel | solid | $115.00 | `wall-oak-panel-solid` |
| W017 | Oak Panel | door | $115.00 | `wall-oak-panel-door` |
| W018 | Oak Panel | service-door | $115.00 | `wall-oak-panel-service-door` |
| W019 | Oak Panel | window | $115.00 | `wall-oak-panel-window` |
| W020 | Oak Panel | arch | $115.00 | `wall-oak-panel-arch` |
| W021 | Glass Partition | solid | $145.00 | `wall-glass-partition-solid` |
| W022 | Glass Partition | door | $145.00 | `wall-glass-partition-door` |
| W023 | Glass Partition | service-door | $145.00 | `wall-glass-partition-service-door` |
| W024 | Glass Partition | window | $145.00 | `wall-glass-partition-window` |
| W025 | Glass Partition | arch | $145.00 | `wall-glass-partition-arch` |
| W026 | Stainless Kitchen Wall | solid | $125.00 | `wall-stainless-kitchen-solid` |
| W027 | Stainless Kitchen Wall | door | $125.00 | `wall-stainless-kitchen-door` |
| W028 | Stainless Kitchen Wall | service-door | $125.00 | `wall-stainless-kitchen-service-door` |
| W029 | Stainless Kitchen Wall | window | $125.00 | `wall-stainless-kitchen-window` |
| W030 | Stainless Kitchen Wall | arch | $125.00 | `wall-stainless-kitchen-arch` |

### Utilities

| No. | Utility | Key | Views |
|---|---|---|---:|
| U001 | power | `utility-power` | 4 |
| U002 | gas | `utility-gas` | 4 |
| U003 | water | `utility-water` | 4 |
| U004 | drain | `utility-drain` | 4 |
| U005 | ventilation | `utility-ventilation` | 4 |

## Paper doll · 600 body images

Each folder holds one person in one uniform across six palettes. For each palette check `front` and all four isometric views. Gear shares the same anchor origin. See the [character manifest](character-manifest.json) for each crop.

Palettes include `house-green`, `oxblood`, `navy`, `charcoal`, `cream`, `plum`.

| No. | Uniform | Person | Folder under `artwork/characters/` | Body images |
|---|---|---:|---|---:|
| C001 | classic | 0 | `classic-0` | 30 |
| C002 | classic | 1 | `classic-1` | 30 |
| C003 | classic | 2 | `classic-2` | 30 |
| C004 | classic | 3 | `classic-3` | 30 |
| C005 | apron | 0 | `apron-0` | 30 |
| C006 | apron | 1 | `apron-1` | 30 |
| C007 | apron | 2 | `apron-2` | 30 |
| C008 | apron | 3 | `apron-3` | 30 |
| C009 | chef-coat | 0 | `chef-coat-0` | 30 |
| C010 | chef-coat | 1 | `chef-coat-1` | 30 |
| C011 | chef-coat | 2 | `chef-coat-2` | 30 |
| C012 | chef-coat | 3 | `chef-coat-3` | 30 |
| C013 | manager-jacket | 0 | `manager-jacket-0` | 30 |
| C014 | manager-jacket | 1 | `manager-jacket-1` | 30 |
| C015 | manager-jacket | 2 | `manager-jacket-2` | 30 |
| C016 | manager-jacket | 3 | `manager-jacket-3` | 30 |
| C017 | utility | 0 | `utility-0` | 30 |
| C018 | utility | 1 | `utility-1` | 30 |
| C019 | utility | 2 | `utility-2` | 30 |
| C020 | utility | 3 | `utility-3` | 30 |

### Wearable layers · 31 items

Verify 3,100 lookups across people, outfits and views. Shared files and fully hidden views are expected. Each item must remain visible in the front portrait. The remaining 14 consumables keep their inventory icons.

| Ref. | Item | Equipment ID | Compatible slots |
|---|---|---|---|
| I001 | Economy Nonslip Shoes | `economy-nonslip-shoes` | `manager-attire`, `owner-attire`, `server-attire`, `dish-protective`, `chef-attire`, `cook-attire`, `host-attire` |
| I002 | Compression Service Shoes | `compression-service-shoes` | `manager-attire`, `owner-attire`, `server-attire`, `dish-protective`, `chef-attire`, `cook-attire`, `host-attire` |
| I003 | Magnetic Pocket Flashlight | `magnetic-pocket-flashlight` | `manager-kit`, `owner-accessory`, `server-utility`, `dish-utility`, `chef-reference`, `cook-utility`, `host-utility` |
| I004 | Service Grid Clipboard | `manager-service-clipboard` | `manager-operations` |
| I005 | Single-Ear Floor Radio | `manager-radio-headset` | `manager-operations` |
| I006 | Floor Plan Folio | `manager-floor-plan-folio` | `manager-reference` |
| I007 | Service Recovery Cards | `manager-recovery-cards` | `manager-reference` |
| I010 | House Leather Ledger | `owner-leather-ledger` | `owner-portfolio` |
| I011 | Operations Tablet | `owner-operations-tablet` | `owner-tech` |
| I012 | Lease Scenario Calculator | `owner-lease-calculator` | `owner-accessory` |
| I013 | Pocket Notebook | `owner-tasting-notebook` | `manager-reference`, `owner-portfolio`, `server-order`, `dish-utility`, `chef-reference`, `cook-utility`, `host-utility` |
| I016 | Balanced Service Pen | `server-click-pen` | `server-order` |
| I017 | Waterproof Order Pad | `server-waterproof-order-pad` | `server-order` |
| I018 | Double-Hinge Waiter's Corkscrew | `server-waiters-corkscrew` | `server-carry` |
| I019 | High-Grip Cork Tray | `server-cork-tray` | `server-carry` |
| I022 | Focused Pre-Rinse Nozzle | `dish-high-pressure-nozzle` | `dish-wash` |
| I023 | Silicone Rack Hook | `dish-silicone-rack-hook` | `dish-wash` |
| I024 | Digital Sanitizer Test Reader | `dish-digital-test-reader` | `dish-chemistry` |
| I025 | Steam-Shell Gauntlets | `dish-steam-gauntlets` | `dish-protective` |
| I028 | Forged Eight-Inch Chef Knife | `chef-forged-knife` | `chef-blade` |
| I029 | Fast-Read Folding Thermometer | `chef-folding-thermometer` | `chef-precision` |
| I030 | Offset Plating Tweezers | `chef-plating-tweezers` | `chef-precision` |
| I031 | Tasting Spoon Wallet | `chef-tasting-spoon-wallet` | `chef-reference` |
| I034 | Flexible Fish Turner | `cook-fish-turner` | `cook-station` |
| I035 | Four-Channel Station Timer | `cook-four-channel-timer` | `cook-precision` |
| I036 | Color-Coded Bottle Holster | `cook-bottle-holster` | `cook-utility` |
| I037 | Fine-Mesh Cut Glove | `cook-chainmail-cut-glove` | `cook-attire` |
| I040 | Tabbed Reservation Book | `host-reservation-book` | `host-desk` |
| I041 | Glare-Free Seating Tablet | `host-seating-tablet` | `host-desk` |
| I042 | Brass Crumb Scraper | `host-brass-crumb-scraper` | `host-reset` |
| I043 | Balanced Bus-Tub Harness | `host-bus-tub-harness` | `host-reset` |

## Props and symbols · 76 images

Use the [prop manifest](prop-manifest.json) to look up all 89 activity IDs and 196 skill IDs. Several IDs can use one picture. The last two columns count the bindings for each image.

### Locations, licenses and occasions

| No. | Prop ID | File | Activities | Skills |
|---|---|---|---:|---:|
| P001 | `map-heritage` | [map-heritage.png](../artwork/props/map-heritage.png) | 0 | 0 |
| P002 | `map-modern` | [map-modern.png](../artwork/props/map-modern.png) | 0 | 0 |
| P003 | `map-diner` | [map-diner.png](../artwork/props/map-diner.png) | 0 | 0 |
| P004 | `map-natural` | [map-natural.png](../artwork/props/map-natural.png) | 0 | 0 |
| P005 | `map-industrial` | [map-industrial.png](../artwork/props/map-industrial.png) | 0 | 0 |
| P006 | `street-fair-week` | [street-fair-week.png](../artwork/props/street-fair-week.png) | 0 | 0 |
| P007 | `map-license` | [map-license.png](../artwork/props/map-license.png) | 0 | 0 |
| P008 | `map-occupied` | [map-occupied.png](../artwork/props/map-occupied.png) | 0 | 0 |
| P009 | `map-found` | [map-found.png](../artwork/props/map-found.png) | 0 | 0 |
| P010 | `occasion-birthday` | [occasion-birthday.png](../artwork/props/occasion-birthday.png) | 0 | 0 |
| P011 | `occasion-date` | [occasion-date.png](../artwork/props/occasion-date.png) | 0 | 0 |
| P012 | `inspection` | [inspection.png](../artwork/props/inspection.png) | 0 | 0 |

### Courses and table service

| No. | Prop ID | File | Activities | Skills |
|---|---|---|---:|---:|
| P013 | `course-drinks` | [course-drinks.png](../artwork/props/course-drinks.png) | 0 | 0 |
| P014 | `course-appetizers` | [course-appetizers.png](../artwork/props/course-appetizers.png) | 0 | 0 |
| P015 | `course-mains` | [course-mains.png](../artwork/props/course-mains.png) | 0 | 0 |
| P016 | `course-dessert` | [course-dessert.png](../artwork/props/course-dessert.png) | 0 | 0 |
| P017 | `course-after-meal` | [course-after-meal.png](../artwork/props/course-after-meal.png) | 0 | 0 |
| P018 | `service-ticket` | [service-ticket.png](../artwork/props/service-ticket.png) | 0 | 0 |
| P019 | `service-dirty-dishes` | [service-dirty-dishes.png](../artwork/props/service-dirty-dishes.png) | 0 | 0 |
| P020 | `service-clean-dishes` | [service-clean-dishes.png](../artwork/props/service-clean-dishes.png) | 0 | 0 |
| P021 | `service-rack` | [service-rack.png](../artwork/props/service-rack.png) | 0 | 0 |
| P022 | `service-container` | [service-container.png](../artwork/props/service-container.png) | 0 | 0 |
| P023 | `service-work-pin` | [service-work-pin.png](../artwork/props/service-work-pin.png) | 0 | 0 |
| P024 | `incident-spill` | [incident-spill.png](../artwork/props/incident-spill.png) | 0 | 0 |

### Resources and shift operations

| No. | Prop ID | File | Activities | Skills |
|---|---|---|---:|---:|
| P025 | `resource-produce` | [resource-produce.png](../artwork/props/resource-produce.png) | 0 | 0 |
| P026 | `resource-seafood` | [resource-seafood.png](../artwork/props/resource-seafood.png) | 0 | 0 |
| P027 | `resource-labor` | [resource-labor.png](../artwork/props/resource-labor.png) | 0 | 0 |
| P028 | `resource-fuel` | [resource-fuel.png](../artwork/props/resource-fuel.png) | 0 | 0 |
| P029 | `resource-sanitation` | [resource-sanitation.png](../artwork/props/resource-sanitation.png) | 0 | 0 |
| P030 | `map-supply-vehicle` | [map-supply-vehicle.png](../artwork/props/map-supply-vehicle.png) | 0 | 0 |
| P031 | `map-sanitation-infrastructure` | [map-sanitation-infrastructure.png](../artwork/props/map-sanitation-infrastructure.png) | 0 | 0 |
| P032 | `service-bell` | [service-bell.png](../artwork/props/service-bell.png) | 0 | 0 |
| P033 | `service-check` | [service-check.png](../artwork/props/service-check.png) | 0 | 0 |
| P034 | `incident-cleanup` | [incident-cleanup.png](../artwork/props/incident-cleanup.png) | 0 | 0 |
| P035 | `shift-clock` | [shift-clock.png](../artwork/props/shift-clock.png) | 0 | 0 |
| P036 | `shift-tips` | [shift-tips.png](../artwork/props/shift-tips.png) | 0 | 0 |

### Task interactions

| No. | Prop ID | File | Activities | Skills |
|---|---|---|---:|---:|
| P037 | `task-dialogue` | [task-dialogue.png](../artwork/props/task-dialogue.png) | 10 | 0 |
| P038 | `task-orchestration` | [task-orchestration.png](../artwork/props/task-orchestration.png) | 9 | 0 |
| P039 | `task-allocation` | [task-allocation.png](../artwork/props/task-allocation.png) | 7 | 0 |
| P040 | `task-scheduling` | [task-scheduling.png](../artwork/props/task-scheduling.png) | 2 | 0 |
| P041 | `task-evidence` | [task-evidence.png](../artwork/props/task-evidence.png) | 13 | 0 |
| P042 | `task-diagnosis` | [task-diagnosis.png](../artwork/props/task-diagnosis.png) | 16 | 0 |
| P043 | `task-memory` | [task-memory.png](../artwork/props/task-memory.png) | 5 | 0 |
| P044 | `task-precision` | [task-precision.png](../artwork/props/task-precision.png) | 4 | 0 |
| P045 | `task-packing` | [task-packing.png](../artwork/props/task-packing.png) | 3 | 0 |
| P046 | `task-route` | [task-route.png](../artwork/props/task-route.png) | 7 | 0 |
| P047 | `task-process` | [task-process.png](../artwork/props/task-process.png) | 9 | 0 |
| P048 | `task-construction` | [task-construction.png](../artwork/props/task-construction.png) | 4 | 0 |

### Skill groups · Manager, Owner, Server and Dishwasher

| No. | Prop ID | File | Activities | Skills |
|---|---|---|---:|---:|
| P049 | `skill-manager` | [skill-manager.png](../artwork/props/skill-manager.png) | 0 | 4 |
| P050 | `skill-flow` | [skill-flow.png](../artwork/props/skill-flow.png) | 0 | 8 |
| P051 | `skill-people` | [skill-people.png](../artwork/props/skill-people.png) | 0 | 8 |
| P052 | `skill-compliance` | [skill-compliance.png](../artwork/props/skill-compliance.png) | 0 | 8 |
| P053 | `skill-owner` | [skill-owner.png](../artwork/props/skill-owner.png) | 0 | 4 |
| P054 | `skill-hospitality` | [skill-hospitality.png](../artwork/props/skill-hospitality.png) | 0 | 8 |
| P055 | `skill-capital` | [skill-capital.png](../artwork/props/skill-capital.png) | 0 | 8 |
| P056 | `skill-expansion` | [skill-expansion.png](../artwork/props/skill-expansion.png) | 0 | 8 |
| P057 | `skill-server` | [skill-server.png](../artwork/props/skill-server.png) | 0 | 4 |
| P058 | `skill-timing` | [skill-timing.png](../artwork/props/skill-timing.png) | 0 | 8 |
| P059 | `skill-sales` | [skill-sales.png](../artwork/props/skill-sales.png) | 0 | 8 |
| P060 | `skill-recovery` | [skill-recovery.png](../artwork/props/skill-recovery.png) | 0 | 8 |
| P061 | `skill-dishwasher` | [skill-dishwasher.png](../artwork/props/skill-dishwasher.png) | 0 | 4 |
| P062 | `skill-dish-flow` | [skill-dish-flow.png](../artwork/props/skill-dish-flow.png) | 0 | 8 |
| P063 | `skill-chemistry` | [skill-chemistry.png](../artwork/props/skill-chemistry.png) | 0 | 8 |
| P064 | `skill-reliability` | [skill-reliability.png](../artwork/props/skill-reliability.png) | 0 | 8 |

### Skill groups · Chef, Cook and Host/Busser

| No. | Prop ID | File | Activities | Skills |
|---|---|---|---:|---:|
| P065 | `skill-chef` | [skill-chef.png](../artwork/props/skill-chef.png) | 0 | 4 |
| P066 | `skill-cuisine` | [skill-cuisine.png](../artwork/props/skill-cuisine.png) | 0 | 8 |
| P067 | `skill-expo` | [skill-expo.png](../artwork/props/skill-expo.png) | 0 | 8 |
| P068 | `skill-leadership` | [skill-leadership.png](../artwork/props/skill-leadership.png) | 0 | 8 |
| P069 | `skill-cook` | [skill-cook.png](../artwork/props/skill-cook.png) | 0 | 4 |
| P070 | `skill-stations` | [skill-stations.png](../artwork/props/skill-stations.png) | 0 | 8 |
| P071 | `skill-mise` | [skill-mise.png](../artwork/props/skill-mise.png) | 0 | 8 |
| P072 | `skill-tempo` | [skill-tempo.png](../artwork/props/skill-tempo.png) | 0 | 8 |
| P073 | `skill-host-busser` | [skill-host-busser.png](../artwork/props/skill-host-busser.png) | 0 | 4 |
| P074 | `skill-door` | [skill-door.png](../artwork/props/skill-door.png) | 0 | 8 |
| P075 | `skill-room` | [skill-room.png](../artwork/props/skill-room.png) | 0 | 8 |
| P076 | `skill-support` | [skill-support.png](../artwork/props/skill-support.png) | 0 | 8 |
