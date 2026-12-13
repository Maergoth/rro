# Restaurant opening list

The additional supplier catalog covers 264 families and 1584 models. See [operations.json](../packages/game-data/operations.json) for exact prices in cents, stat values, motion IDs and capacities. The first price is the cheapest variant. Dimensions are nominal in metres. The earlier furniture, surfaces, staff equipment and station catalogs remain in [the production inventory](SPRITE_LIST.md).

Upkeep is billed at month-end, prorated for time owned. Personal cars have fixed monthly rates based on age. Form plus Function gives the percentage bonus to personal XP for the first hour of a shift. Function determines eligible deliveries and return time. Neighbourhood jobs require 1, offices 4, weddings 7 and chilled orders 10. Personal drivers keep 70% of the route fee and the restaurant keeps 30%. Fleet deliveries pay the full fee to the restaurant. Only signs and dedicated display pieces boost route fees. Display cars have Function 0.

The table lists base ratings. On most vehicles Arc favors Form and Line favors Function. The supplier shows all six choices side by side. Tabletop pieces use Form for ambience and Function for service. On tools, the second rating describes a burden. These values are game balance proposals except where the gameplay handoff specifies an active effect.

Code | Department | Item | Size | From | First rating | Second rating | Upkeep | Action | Active slot
---|---|---|---:|---:|---|---|---|---|---
O001 | Fleet | Cargo bicycle | 1.83 | $155 | Form 1 | Function 2 | $1.55/month | ride | fleet
O002 | Fleet | Insulated delivery scooter | 1.92 | $625 | Form 2 | Function 3 | $6.25/month | ride | fleet
O003 | Fleet | Courier hatchback | 3.8 | $1850 | Form 2 | Function 5 | $18.50/month | drive | fleet
O004 | Fleet | Catering van | 4.8 | $3400 | Form 2 | Function 7 | $34.00/month | drive | fleet
O005 | Fleet | Refrigerated truck | 5.6 | $4900 | Form 1 | Function 10 | $49.00/month | drive | fleet
O006 | Fleet | Market pickup | 4.6 | $2900 | Form 3 | Function 6 | $29.00/month | drive | fleet
O007 | Fleet | Mobile food truck | 6.2 | $6300 | Form 4 | Function 7 | $63.00/month | drive | fleet
O008 | Parking | Display roadster | 4.1 | $2750 | Form 6 | Function 0 | $27.50/month | park | display
O009 | Parking | Valet sedan | 4.6 | $2450 | Form 4 | Function 0 | $24.50/month | park | display
O010 | Parking | Vintage station wagon | 4.5 | $2200 | Form 5 | Function 0 | $22.00/month | park | display
O011 | Parking | Marked parking bay | 5 | $48 | curbAppeal | lotSpace | — | place | bay
O012 | Parking | Accessible parking bay | 5 | $85 | curbAppeal | lotSpace | — | place | bay
O013 | Parking | Wheel stop | 1.65 | $28 | curbAppeal | lotSpace | — | place | front
O014 | Parking | Bollard | 1.05 | $50 | curbAppeal | lotSpace | — | place | side
O015 | Parking | Parking barrier | 3.2 | $290 | curbAppeal | lotSpace | — | raise | Preview
O016 | Parking | Parking meter | 1.25 | $180 | curbAppeal | lotSpace | — | tap | side
O017 | Parking | EV charger | 1.55 | $590 | curbAppeal | lotSpace | — | plug | side
O018 | Parking | Bicycle rack | 1.8 | $95 | Form 1 | Function 4 | $0.18/month | place | Free placement
O019 | Parking | Parking lamp | 3.6 | $285 | Form 3 | Function 3 | $0.46/month | glow | Free placement
O020 | Parking | Pickup zone sign | 1.95 | $45 | curbAppeal | lotSpace | $0.45/month | place | sign
O021 | Street and entry | Chalkboard menu | 1.18 | $32 | walkIns | upkeep | $0.32/month | place | sign
O022 | Street and entry | Street marquee | 2.6 | $195 | walkIns | upkeep | $1.95/month | glow | sign
O023 | Street and entry | Projecting shop sign | 1.1 | $110 | walkIns | upkeep | $1.10/month | glow | sign
O024 | Street and entry | Open sign | 0.75 | $38 | walkIns | upkeep | $0.38/month | glow | sign
O025 | Street and entry | Direction sign | 1.86 | $46 | walkIns | upkeep | $0.46/month | place | sign
O026 | Street and entry | Sidewalk flag | 2.34 | $58 | walkIns | upkeep | $0.58/month | sway | sign
O027 | Street and entry | Window awning | 2.85 | $260 | walkIns | upkeep | — | extend | Preview
O028 | Street and entry | Queue stanchion | 1.6 | $60 | walkIns | upkeep | — | place | Preview
O029 | Street and entry | Waiting bench | 1.85 | $115 | Form 2 | Function 4 | $0.25/month | sit | Free placement
O030 | Street and entry | Opening hours clock | 0.47 | $23 | walkIns | upkeep | — | tick | Preview
O031 | Street and entry | Self check in kiosk | 1.42 | $450 | walkIns | upkeep | — | tap | Preview
O032 | Street and entry | Umbrella stand | 1.3 | $55 | walkIns | upkeep | — | place | Preview
O033 | Street and entry | Mailbox | 0.48 | $35 | walkIns | upkeep | — | open | Preview
O034 | Street and entry | Door chime | 0.18 | $12 | walkIns | upkeep | — | press | Preview
O035 | Patio | Patio umbrella | 2.5 | $145 | Form 4 | Function 2 | $0.34/month | sway | Free placement
O036 | Patio | Patio heater | 2.18 | $180 | Form 2 | Function 5 | $0.76/month | glow | Free placement
O037 | Patio | Misting fan | 0.65 | $60 | comfort | weatherWear | — | spin | Preview
O038 | Patio | Patio rail | 1.9 | $65 | comfort | weatherWear | — | place | Preview
O039 | Patio | Lantern | 0.4 | $34 | comfort | weatherWear | — | glow | Preview
O040 | Patio | Festoon lights | 3.1 | $46 | comfort | weatherWear | — | glow | Preview
O041 | Patio | Pet water bowl | 0.24 | $8 | comfort | weatherWear | — | pour | Preview
O042 | Patio | Outdoor ash bin | 0.9 | $48 | Form 1 | Function 4 | $0.22/month | empty | Free placement
O043 | Patio | Condiment trolley | 1.1 | $88 | comfort | weatherWear | — | roll | Preview
O044 | Receiving | Dock ramp | 1.6 | $170 | restockSpeed | storageSpace | — | place | Preview
O045 | Receiving | Hand truck | 1.22 | $68 | restockSpeed | storageSpace | — | roll | Preview
O046 | Receiving | Pallet jack | 1.65 | $210 | restockSpeed | storageSpace | — | roll | Preview
O047 | Receiving | Shipping pallet | 1.2 | $14 | restockSpeed | storageSpace | — | place | Preview
O048 | Receiving | Produce crate | 0.57 | $7 | restockSpeed | storageSpace | — | open | Preview
O049 | Receiving | Cold tote | 0.72 | $46 | restockSpeed | storageSpace | — | open | Preview
O050 | Receiving | Shipping carton | 0.5 | $3 | restockSpeed | storageSpace | — | open | Preview
O051 | Receiving | Receiving scale | 0.59 | $110 | restockSpeed | storageSpace | — | weigh | Preview
O052 | Receiving | Barcode scanner | 0.23 | $48 | restockSpeed | storageSpace | — | scan | Preview
O053 | Receiving | Label printer | 0.32 | $70 | restockSpeed | storageSpace | — | print | Preview
O054 | Receiving | Receiving checklist | 0.32 | $8 | restockSpeed | storageSpace | — | write | Preview
O055 | Cold chain | Reach in refrigerator | 2.05 | $710 | freshness | powerDraw | — | open | Preview
O056 | Cold chain | Upright freezer | 2.1 | $925 | freshness | powerDraw | — | open | Preview
O057 | Cold chain | Chest freezer | 1.28 | $330 | freshness | powerDraw | — | open | Preview
O058 | Cold chain | Deli display case | 1.7 | $550 | freshness | powerDraw | — | glow | Preview
O059 | Cold chain | Ice machine | 1.2 | $460 | freshness | powerDraw | — | drop | Preview
O060 | Cold chain | Wine refrigerator | 1.4 | $475 | freshness | powerDraw | — | open | Preview
O061 | Cold chain | Undercounter chiller | 0.89 | $278 | freshness | powerDraw | — | open | Preview
O062 | Cold chain | Blast chiller | 1.18 | $870 | freshness | powerDraw | — | open | Preview
O063 | Cold chain | Fridge thermometer | 0.18 | $17 | freshness | powerDraw | — | scan | Preview
O064 | Pantry | Ingredient hopper | 0.72 | $35 | stockLife | restockTime | — | open | Preview
O065 | Pantry | Sealable dry jar | 0.26 | $5 | stockLife | restockTime | — | open | Preview
O066 | Pantry | Cooking oil | 0.32 | $6 | stockLife | restockTime | — | pour | Preview
O067 | Pantry | Flour sack | 0.62 | $16 | stockLife | restockTime | — | lift | Preview
O068 | Pantry | Rice sack | 0.49 | $12 | stockLife | restockTime | — | lift | Preview
O069 | Pantry | Canned tomatoes | 0.17 | $3 | stockLife | restockTime | — | open | Preview
O070 | Pantry | Fruit crate | 0.52 | $15 | stockLife | restockTime | — | lift | Preview
O071 | Pantry | Leafy vegetables | 0.55 | $13 | stockLife | restockTime | — | lift | Preview
O072 | Pantry | Fresh fish box | 0.57 | $28 | stockLife | restockTime | — | lift | Preview
O073 | Pantry | Meat tray | 0.46 | $30 | stockLife | restockTime | — | lift | Preview
O074 | Pantry | Milk carton | 0.25 | $4 | stockLife | restockTime | — | pour | Preview
O075 | Pantry | Egg carton | 0.31 | $5 | stockLife | restockTime | — | open | Preview
O076 | Pantry | Bakery loaf | 0.42 | $4 | stockLife | restockTime | — | lift | Preview
O077 | Pantry | Vinegar | 0.22 | $5 | stockLife | restockTime | — | pour | Preview
O078 | Pantry | Spice shaker | 0.155 | $4 | stockLife | restockTime | — | open | Preview
O079 | Pantry | Food wrap roll | 0.38 | $6 | stockLife | restockTime | — | dispense | Preview
O080 | Prep | Cutting board | 0.53 | $13 | prepSpeed | noise | — | slice | Preview
O081 | Prep | Stand mixer | 0.72 | $145 | prepSpeed | noise | — | spin | Preview
O082 | Prep | Blender | 0.48 | $65 | prepSpeed | noise | — | spin | Preview
O083 | Prep | Food processor | 0.45 | $82 | prepSpeed | noise | — | spin | Preview
O084 | Prep | Portion scale | 0.26 | $26 | prepSpeed | noise | — | weigh | Preview
O085 | Prep | Vacuum sealer | 0.48 | $95 | prepSpeed | noise | — | press | Preview
O086 | Prep | Deli slicer | 0.62 | $250 | prepSpeed | noise | — | spin | Preview
O087 | Prep | Handwashing sink | 1.03 | $235 | prepSpeed | noise | — | wash | Preview
O088 | Prep | Pre rinse sprayer | 0.51 | $84 | prepSpeed | noise | — | pour | Preview
O089 | Prep | Citrus press | 0.35 | $28 | prepSpeed | noise | — | press | Preview
O090 | Prep | Rolling pin | 0.43 | $9 | prepSpeed | noise | — | roll | Preview
O091 | Prep | Box grater | 0.26 | $8 | prepSpeed | noise | — | scrub | Preview
O092 | Prep | Mixing bowl | 0.33 | $10 | prepSpeed | noise | — | stir | Preview
O093 | Prep | Colander | 0.34 | $11 | prepSpeed | noise | — | shake | Preview
O094 | Prep | Measuring cup | 0.18 | $6 | prepSpeed | noise | — | pour | Preview
O095 | Prep | Balloon whisk | 0.29 | $6 | prepSpeed | noise | — | stir | Preview
O096 | Prep | Pastry brush | 0.24 | $5 | prepSpeed | noise | — | wipe | Preview
O097 | Prep | Vegetable peeler | 0.17 | $4 | prepSpeed | noise | — | scrub | Preview
O098 | Prep | Portion scoop | 0.24 | $7 | prepSpeed | noise | — | lift | Preview
O099 | Prep | Prep timer | 0.12 | $12 | prepSpeed | noise | — | tick | Preview
O100 | Hot line | Charbroiler | 1.04 | $450 | cookSpeed | heat | — | glow | Preview
O101 | Hot line | Pizza oven | 1.33 | $575 | cookSpeed | heat | — | open | Preview
O102 | Hot line | Salamander broiler | 0.92 | $315 | cookSpeed | heat | — | open | Preview
O103 | Hot line | Microwave | 0.53 | $84 | cookSpeed | heat | — | open | Preview
O104 | Hot line | Induction burner | 0.36 | $67 | cookSpeed | heat | — | glow | Preview
O105 | Hot line | Sandwich grill | 0.48 | $79 | cookSpeed | heat | — | glow | Preview
O106 | Hot line | Toaster | 0.41 | $46 | cookSpeed | heat | — | drop | Preview
O107 | Hot line | Rice cooker | 0.43 | $55 | cookSpeed | heat | — | open | Preview
O108 | Hot line | Countertop steamer | 0.64 | $125 | cookSpeed | heat | — | open | Preview
O109 | Hot line | Hot holding bath | 0.82 | $125 | cookSpeed | heat | — | stir | Preview
O110 | Hot line | Heat lamp bridge | 0.86 | $75 | cookSpeed | heat | — | glow | Preview
O111 | Hot line | Exhaust hood | 2.16 | $540 | cookSpeed | heat | — | spin | Preview
O112 | Hot line | Stock pot | 0.45 | $35 | cookSpeed | heat | — | stir | Preview
O113 | Hot line | Saute pan | 0.53 | $18 | cookSpeed | heat | — | saute | Preview
O114 | Hot line | Wok | 0.58 | $32 | cookSpeed | heat | — | saute | Preview
O115 | Hot line | Sheet pan | 0.61 | $12 | cookSpeed | heat | — | lift | Preview
O116 | Hot line | Cooling rack | 0.56 | $14 | cookSpeed | heat | — | lift | Preview
O117 | Hot line | Fry basket | 0.52 | $22 | cookSpeed | heat | — | shake | Preview
O118 | Hot line | Ladle | 0.38 | $7 | cookSpeed | heat | — | stir | Preview
O119 | Hot line | Slotted spoon | 0.32 | $5 | cookSpeed | heat | — | stir | Preview
O120 | Hot line | Oven mitt | 0.27 | $8 | cookSpeed | heat | — | wipe | Preview
O121 | Hot line | Sauce bottle | 0.24 | $3 | cookSpeed | heat | — | pour | Preview
O122 | Coffee and bar | Coffee grinder | 0.51 | $99 | drinkSpeed | waterUse | — | spin | Preview
O123 | Coffee and bar | Batch coffee brewer | 0.62 | $125 | drinkSpeed | waterUse | — | pour | Preview
O124 | Coffee and bar | Kettle | 0.3 | $29 | drinkSpeed | waterUse | — | pour | Preview
O125 | Coffee and bar | Coffee press | 0.24 | $16 | drinkSpeed | waterUse | — | press | Preview
O126 | Coffee and bar | Soda fountain | 0.82 | $245 | drinkSpeed | waterUse | — | pour | Preview
O127 | Coffee and bar | Draft tower | 0.62 | $190 | drinkSpeed | waterUse | — | pour | Preview
O128 | Coffee and bar | Juice dispenser | 0.57 | $48 | drinkSpeed | waterUse | — | pour | Preview
O129 | Coffee and bar | Bar ice well | 0.61 | $75 | drinkSpeed | waterUse | — | open | Preview
O130 | Coffee and bar | Cocktail shaker | 0.245 | $12 | drinkSpeed | waterUse | — | shake | Preview
O131 | Coffee and bar | Wine bottle | 0.31 | $12 | drinkSpeed | waterUse | — | pour | Preview
O132 | Coffee and bar | Water pitcher | 0.265 | $9 | drinkSpeed | waterUse | — | pour | Preview
O133 | Coffee and bar | Coffee mug | 0.125 | $4 | drinkSpeed | waterUse | — | lift | Preview
O134 | Coffee and bar | Water glass | 0.16 | $3 | drinkSpeed | waterUse | — | lift | Preview
O135 | Coffee and bar | Stem glass | 0.22 | $6 | drinkSpeed | waterUse | — | lift | Preview
O136 | Coffee and bar | Sugar jar | 0.17 | $4 | drinkSpeed | waterUse | — | open | Preview
O137 | Coffee and bar | Tea caddy | 0.24 | $6 | drinkSpeed | waterUse | — | lift | Preview
O138 | Dining room | High chair | 0.94 | $42 | guestComfort | turnoverTime | — | sit | Preview
O139 | Dining room | Booster seat | 0.44 | $19 | guestComfort | turnoverTime | — | sit | Preview
O140 | Dining room | Coat tree | 1.77 | $49 | guestComfort | turnoverTime | — | place | Preview
O141 | Dining room | Table number stand | 0.92 | $25 | guestComfort | turnoverTime | — | place | Preview
O142 | Dining room | Menu folder | 0.34 | $6 | guestComfort | turnoverTime | — | read | Preview
O143 | Dining room | Linen napkin | 0.44 | $2 | guestComfort | turnoverTime | — | place | Preview
O144 | Dining room | Table candle | 0.2 | $5 | Form 4 | Function 1 | $0.45/month | glow | tabletop
O145 | Dining room | Bud vase | 0.27 | $10 | Form 5 | Function 1 | $0.70/month | place | tabletop
O146 | Dining room | Salt and pepper set | 0.17 | $6 | Form 1 | Function 4 | $0.12/month | shake | tabletop
O147 | Dining room | Sauce caddy | 0.26 | $11 | Form 2 | Function 5 | $0.36/month | lift | tabletop
O148 | Dining room | Dinner plate | 0.29 | $5 | guestComfort | turnoverTime | — | serve | Preview
O149 | Dining room | Side plate | 0.19 | $3 | guestComfort | turnoverTime | — | serve | Preview
O150 | Dining room | Soup bowl | 0.225 | $4 | guestComfort | turnoverTime | — | serve | Preview
O151 | Dining room | Dinner fork | 0.21 | $2 | guestComfort | turnoverTime | — | lift | Preview
O152 | Dining room | Dessert spoon | 0.19 | $2 | guestComfort | turnoverTime | — | lift | Preview
O153 | Dining room | Check presenter | 0.23 | $8 | guestComfort | turnoverTime | — | open | Preview
O154 | Dining room | Cream jug | 0.27 | $8 | guestComfort | turnoverTime | — | pour | Preview
O155 | Dining room | Celebration cake | 0.31 | $24 | guestComfort | turnoverTime | — | serve | Preview
O156 | Dining room | Plated entree | 0.31 | $16 | guestComfort | turnoverTime | — | serve | Preview
O157 | Dining room | Garden salad | 0.26 | $9 | guestComfort | turnoverTime | — | serve | Preview
O158 | Orders and dispatch | Kitchen display | 0.64 | $185 | orderAccuracy | supplyUse | — | tap | Preview
O159 | Orders and dispatch | Ticket printer | 0.31 | $86 | orderAccuracy | supplyUse | — | print | Preview
O160 | Orders and dispatch | Order rail | 1.05 | $25 | orderAccuracy | supplyUse | — | place | Preview
O161 | Orders and dispatch | Guest pager | 0.12 | $17 | orderAccuracy | supplyUse | — | glow | Preview
O162 | Orders and dispatch | Card reader | 0.205 | $61 | orderAccuracy | supplyUse | — | tap | Preview
O163 | Orders and dispatch | Cash drawer | 0.43 | $69 | orderAccuracy | supplyUse | — | open | Preview
O164 | Orders and dispatch | Pickup shelf | 1.62 | $148 | orderAccuracy | supplyUse | — | place | Preview
O165 | Orders and dispatch | Takeaway bag | 0.41 | $2 | orderAccuracy | supplyUse | — | lift | Preview
O166 | Orders and dispatch | Insulated carrier | 0.54 | $30 | orderAccuracy | supplyUse | — | open | Preview
O167 | Orders and dispatch | Pizza box | 0.36 | $2 | orderAccuracy | supplyUse | — | open | Preview
O168 | Orders and dispatch | Lidded drink cup | 0.17 | $1 | orderAccuracy | supplyUse | — | lift | Preview
O169 | Orders and dispatch | Clamshell container | 0.235 | $1 | orderAccuracy | supplyUse | — | open | Preview
O170 | Orders and dispatch | Receipt paper | 0.16 | $4 | orderAccuracy | supplyUse | — | dispense | Preview
O171 | Orders and dispatch | Loyalty stamp | 0.115 | $10 | orderAccuracy | supplyUse | — | press | Preview
O172 | Warewashing | Dish rack | 0.55 | $26 | washSpeed | waterUse | — | lift | Preview
O173 | Warewashing | Bus tub | 0.56 | $13 | washSpeed | waterUse | — | lift | Preview
O174 | Warewashing | Dish return cart | 1.26 | $82 | washSpeed | waterUse | — | roll | Preview
O175 | Warewashing | Plate scraper | 0.19 | $5 | washSpeed | waterUse | $0.05/month | scrub | clean
O176 | Warewashing | Dish brush | 0.31 | $5 | washSpeed | waterUse | $0.05/month | scrub | clean
O177 | Warewashing | Scrub sponge | 0.135 | $2 | washSpeed | waterUse | $0.02/month | scrub | clean
O178 | Warewashing | Scouring pad | 0.16 | $3 | washSpeed | waterUse | $0.03/month | scrub | clean
O179 | Warewashing | Dish soap | 0.34 | $8 | washSpeed | waterUse | — | dispense | Preview
O180 | Warewashing | Rinse aid | 0.37 | $19 | washSpeed | waterUse | — | pour | Preview
O181 | Warewashing | Soaking tub | 0.38 | $19 | washSpeed | waterUse | — | open | Preview
O182 | Warewashing | Test strip vial | 0.14 | $7 | washSpeed | waterUse | — | scan | Preview
O183 | Warewashing | Glass drying stand | 0.67 | $29 | washSpeed | waterUse | — | place | Preview
O184 | Cleaning | String mop | 1.5 | $11 | sanitation | fatigue | $0.11/month | mop | clean
O185 | Cleaning | Microfiber mop | 1.42 | $19 | sanitation | fatigue | $0.19/month | mop | clean
O186 | Cleaning | Wringer bucket | 0.84 | $32 | sanitation | fatigue | — | roll | Preview
O187 | Cleaning | Push broom | 1.52 | $9 | sanitation | fatigue | $0.09/month | sweep | clean
O188 | Cleaning | Dustpan | 0.47 | $6 | sanitation | fatigue | $0.06/month | sweep | clean
O189 | Cleaning | Window squeegee | 0.57 | $9 | sanitation | fatigue | $0.09/month | wipe | clean
O190 | Cleaning | Upright vacuum | 1.21 | $82 | sanitation | fatigue | $0.82/month | vacuum | clean
O191 | Cleaning | Wet dry vacuum | 0.94 | $125 | sanitation | fatigue | $1.25/month | vacuum | clean
O192 | Cleaning | Floor scrubber | 1.13 | $280 | sanitation | fatigue | $2.80/month | spin | clean
O193 | Cleaning | Cleaning cloth | 0.32 | $3 | sanitation | fatigue | $0.03/month | wipe | clean
O194 | Cleaning | Sanitizer spray | 0.29 | $4 | sanitation | fatigue | — | spray | Preview
O195 | Cleaning | Glass cleaner | 0.32 | $6 | sanitation | fatigue | — | spray | Preview
O196 | Cleaning | Degreaser | 0.38 | $12 | sanitation | fatigue | — | pour | Preview
O197 | Cleaning | Sanitizer pail | 0.33 | $7 | sanitation | fatigue | — | lift | Preview
O198 | Cleaning | Wet floor sign | 0.68 | $12 | sanitation | fatigue | — | place | Preview
O199 | Cleaning | Ceiling duster | 0.89 | $7 | sanitation | fatigue | $0.07/month | wipe | clean
O200 | Cleaning | Rubber gloves | 0.32 | $5 | sanitation | fatigue | — | lift | Preview
O201 | Waste and linen | Dumpster | 1.98 | $245 | wasteControl | handlingTime | — | open | Preview
O202 | Waste and linen | Recycling bin | 1.04 | $65 | wasteControl | handlingTime | — | roll | Preview
O203 | Waste and linen | Compost bin | 0.69 | $34 | wasteControl | handlingTime | — | open | Preview
O204 | Waste and linen | Used oil drum | 0.91 | $65 | wasteControl | handlingTime | — | open | Preview
O205 | Waste and linen | Refuse sack | 0.72 | $4 | wasteControl | handlingTime | — | lift | Preview
O206 | Waste and linen | Grease interceptor | 0.82 | $180 | wasteControl | handlingTime | — | open | Preview
O207 | Waste and linen | Washing machine | 0.99 | $325 | wasteControl | handlingTime | — | spin | Preview
O208 | Waste and linen | Tumble dryer | 1.08 | $358 | wasteControl | handlingTime | — | spin | Preview
O209 | Waste and linen | Laundry hamper | 0.94 | $43 | wasteControl | handlingTime | — | roll | Preview
O210 | Waste and linen | Folded linen bundle | 0.52 | $18 | wasteControl | handlingTime | — | lift | Preview
O211 | Waste and linen | Steam iron | 0.29 | $29 | wasteControl | handlingTime | — | wipe | Preview
O212 | Restrooms | Toilet | 0.82 | $125 | hygiene | refillCost | — | flush | Preview
O213 | Restrooms | Vanity basin | 0.68 | $115 | hygiene | refillCost | — | wash | Preview
O214 | Restrooms | Wall mirror | 0.86 | $38 | hygiene | refillCost | — | place | Preview
O215 | Restrooms | Hand soap pump | 0.26 | $12 | hygiene | refillCost | — | dispense | Preview
O216 | Restrooms | Towel dispenser | 0.37 | $28 | hygiene | refillCost | — | dispense | Preview
O217 | Restrooms | Hand dryer | 0.35 | $78 | hygiene | refillCost | — | spin | Preview
O218 | Restrooms | Toilet paper | 0.135 | $3 | hygiene | refillCost | — | dispense | Preview
O219 | Restrooms | Changing station | 0.89 | $110 | hygiene | refillCost | — | open | Preview
O220 | Restrooms | Toilet brush | 0.46 | $9 | hygiene | refillCost | — | scrub | Preview
O221 | Restrooms | Grab rail | 0.64 | $30 | hygiene | refillCost | — | place | Preview
O222 | Restrooms | Restroom sign | 0.42 | $16 | hygiene | refillCost | — | glow | Preview
O223 | Safety and upkeep | Exit sign | 0.44 | $24 | reliability | inspectionTime | — | glow | Preview
O224 | Safety and upkeep | First aid kit | 0.4 | $32 | reliability | inspectionTime | — | open | Preview
O225 | Safety and upkeep | Fire extinguisher | 0.59 | $58 | reliability | inspectionTime | — | place | Preview
O226 | Safety and upkeep | Smoke alarm | 0.18 | $29 | reliability | inspectionTime | — | glow | Preview
O227 | Safety and upkeep | Emergency light | 0.35 | $46 | reliability | inspectionTime | — | glow | Preview
O228 | Safety and upkeep | Breaker panel | 0.81 | $125 | reliability | inspectionTime | — | open | Preview
O229 | Safety and upkeep | Ventilation fan | 0.76 | $88 | reliability | inspectionTime | — | spin | Preview
O230 | Safety and upkeep | Air conditioner | 1.42 | $640 | reliability | inspectionTime | — | spin | Preview
O231 | Safety and upkeep | Water heater | 1.6 | $312 | reliability | inspectionTime | — | glow | Preview
O232 | Safety and upkeep | Water filter | 0.58 | $93 | reliability | inspectionTime | — | spin | Preview
O233 | Safety and upkeep | Repair toolbox | 0.56 | $39 | reliability | inspectionTime | — | open | Preview
O234 | Safety and upkeep | Step ladder | 1.93 | $65 | reliability | inspectionTime | — | place | Preview
O235 | Safety and upkeep | Pest monitor | 0.32 | $20 | reliability | inspectionTime | — | place | Preview
O236 | Safety and upkeep | Replacement lamp | 0.16 | $4 | reliability | inspectionTime | — | glow | Preview
O237 | Safety and upkeep | Drain cover | 0.26 | $25 | reliability | inspectionTime | — | place | Preview
O238 | Team and office | Staff locker | 1.88 | $125 | morale | overhead | — | open | Preview
O239 | Team and office | Time clock | 0.36 | $86 | morale | overhead | — | tap | Preview
O240 | Team and office | Deposit safe | 0.64 | $165 | morale | overhead | — | open | Preview
O241 | Team and office | Office computer | 0.66 | $325 | morale | overhead | — | tap | Preview
O242 | Team and office | Desk phone | 0.25 | $34 | morale | overhead | — | press | Preview
O243 | Team and office | Wireless router | 0.28 | $46 | morale | overhead | — | glow | Preview
O244 | Team and office | Office printer | 0.53 | $86 | morale | overhead | — | print | Preview
O245 | Team and office | Training binder | 0.345 | $12 | morale | overhead | — | read | Preview
O246 | Team and office | Displayed permits | 0.46 | $24 | morale | overhead | — | place | Preview
O247 | Team and office | Staff calendar | 0.74 | $18 | morale | overhead | — | write | Preview
O248 | Team and office | Music player | 0.36 | $45 | morale | overhead | — | glow | Preview
O249 | Team and office | Dining speaker | 0.42 | $52 | morale | overhead | — | glow | Preview
O250 | Team and office | Break room sofa | 1.94 | $159 | morale | overhead | — | sit | Preview
O251 | Team and office | Water cooler | 1.15 | $95 | morale | overhead | — | pour | Preview
O252 | Team and office | Lunch box | 0.33 | $9 | morale | overhead | — | open | Preview
O253 | Personal garage | Vesper wedge supercar | 4.45 | $65000 | Form 8 | Function 2 | $41.50/month | drive | personal
O254 | Personal garage | Meridian grand tourer | 4.62 | $34500 | Form 7 | Function 3 | $49.00/month | drive | personal
O255 | Personal garage | Riviera open speedster | 3.91 | $26500 | Form 7 | Function 2 | $57.50/month | drive | personal
O256 | Personal garage | Redline muscle coupe | 4.84 | $15500 | Form 6 | Function 3 | $89.00/month | drive | personal
O257 | Personal garage | Zenith track special | 4.69 | $108000 | Form 9 | Function 1 | $29.50/month | drive | personal
O258 | Personal garage | Switchback rally hatch | 4.08 | $22500 | Form 4 | Function 4 | $67.00/month | drive | personal
O259 | Personal garage | Nightshift street coupe | 4.37 | $19000 | Form 6 | Function 3 | $77.50/month | drive | personal
O260 | Personal garage | Comet electric fastback | 4.72 | $11500 | Form 5 | Function 4 | $101.50/month | drive | personal
O261 | Personal garage | Puddlejumper city car | 3.26 | $3250 | Form 1 | Function 2 | $437.50/month | drive | personal
O262 | Personal garage | Boardwalk surf wagon | 4.83 | $4950 | Form 2 | Function 4 | $281.50/month | drive | personal
O263 | Personal garage | Highpass trail SUV | 4.52 | $7500 | Form 3 | Function 5 | $179.00/month | drive | personal
O264 | Personal garage | Stardust finned cruiser | 5.19 | $9300 | Form 6 | Function 2 | $129.50/month | drive | personal

## Motion targets

- **ride** — Saddle anchor, alternating pedal cycle, rolling wheels
- **drive** — Dock to address, wheel rotation and return
- **park** — Curbside display, lights and wheel stop
- **mop** — Both hands on handle, planted feet, alternating push and pull
- **sweep** — Wide handle arc, then gather
- **vacuum** — Handle push and return, rolling base
- **scrub** — Palm contact, short circular strokes
- **wipe** — Palm contact, alternating long passes
- **spray** — Aim at surface, pump trigger
- **open** — Approach front, pull handle, close and release
- **raise** — Lift gate about hinge
- **roll** — Roll along work lane
- **spin** — Motor, drum or agitator turns
- **glow** — Light pulses during operation
- **tick** — Indicator sweep
- **sway** — Wind response about base
- **extend** — Extend canopy on front edge
- **place** — Snap to surface and rotate in quarter turns
- **sit** — Seat and foot contacts, sit, pause and stand
- **lift** — Carry from grip to destination
- **pour** — Raise, tip toward vessel and return
- **stir** — Circular mixing stroke
- **press** — Downstroke and release
- **scan** — Sweep across label
- **dispense** — Dispense one portion and reset
- **print** — Advance paper
- **read** — Raise to eye line
- **write** — Short strokes over flat surface
- **tap** — Touch control and retract
- **shake** — Repeated wrist oscillation
- **saute** — Pan lift and return
- **slice** — Repeated board contact
- **serve** — Lift dish, extend and set down
- **wash** — Hands at basin
- **flush** — Press and release
- **drop** — Drop and return
- **plug** — Dock connector and release
- **empty** — Lift liner and reset
- **weigh** — Set down and read

Object motion in the viewer is a rehearsal. Each staff action also needs a reach pose, contact event, interruption recovery and validation with the equipped hands before live use. Placement-only objects stay still.
