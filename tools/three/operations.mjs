// Opening checklist. Each line specifies a mesh recipe, largest dimension
// in metres, base price in game dollars, and the name used in the supplier UI.
import fs from "node:fs";
import assert from "node:assert/strict";
const items=[];
function group(zone, benefit, cost, rows) {
  for (const line of rows.trim().split("\n")) {
    const [shape,width,dollars,...words]=line.trim().split(" ");
    const name=words.join(" "), id=name.toLowerCase().replace(/[^a-z0-9]+/g,"-");
    const [recipe,motion]=shape.split("/");
    assert(id && +width>0 && +dollars>0 && motion && !items.some(i=>i.id===id),line);
    items.push({id,name,zone,recipe,metres:+width,base:+dollars,benefit,cost,motion});
  }
}
group("Fleet","deliveryCapacity","fuelUse",`
bike/ride 1.83 155 Cargo bicycle
scooter/ride 1.92 625 Insulated delivery scooter
hatch/drive 3.8 1850 Courier hatchback
van/drive 4.8 3400 Catering van
reefer/drive 5.6 4900 Refrigerated truck
pickup/drive 4.6 2900 Market pickup
truck/drive 6.2 6300 Mobile food truck
`);
group("Parking","curbAppeal","lotSpace",`
coupe/park 4.1 2750 Display roadster
sedan/park 4.6 2450 Valet sedan
wagon/park 4.5 2200 Vintage station wagon
stripe/place 5 48 Marked parking bay
access/place 5 85 Accessible parking bay
curb/place 1.65 28 Wheel stop
post/place 1.05 50 Bollard
gate/raise 3.2 290 Parking barrier
meter/tap 1.25 180 Parking meter
charger/plug 1.55 590 EV charger
rack/place 1.8 95 Bicycle rack
lamp/glow 3.6 285 Parking lamp
sign/place 1.95 45 Pickup zone sign
`);
group("Street and entry","walkIns","upkeep",`
board/place 1.18 32 Chalkboard menu
marquee/glow 2.6 195 Street marquee
blade/glow 1.1 110 Projecting shop sign
open/glow .75 38 Open sign
sign/place 1.86 46 Direction sign
banner/sway 2.34 58 Sidewalk flag
awning/extend 2.85 260 Window awning
barrier/place 1.6 60 Queue stanchion
bench/sit 1.85 115 Waiting bench
clock/tick .47 23 Opening hours clock
kiosk/tap 1.42 450 Self check in kiosk
rack/place 1.3 55 Umbrella stand
box/open .48 35 Mailbox
bell/press .18 12 Door chime
`);
group("Patio","comfort","weatherWear",`
parasol/sway 2.5 145 Patio umbrella
heater/glow 2.18 180 Patio heater
fan/spin .65 60 Misting fan
rail/place 1.9 65 Patio rail
lantern/glow .4 34 Lantern
lights/glow 3.1 46 Festoon lights
bowl/pour .24 8 Pet water bowl
ash/empty .9 48 Outdoor ash bin
cart/roll 1.1 88 Condiment trolley
`);
group("Receiving","restockSpeed","storageSpace",`
ramp/place 1.6 170 Dock ramp
trolley/roll 1.22 68 Hand truck
jack/roll 1.65 210 Pallet jack
pallet/place 1.2 14 Shipping pallet
case/open .57 7 Produce crate
cooler/open .72 46 Cold tote
box/open .5 3 Shipping carton
scale/weigh .59 110 Receiving scale
scanner/scan .23 48 Barcode scanner
printer/print .32 70 Label printer
clipboard/write .32 8 Receiving checklist
`);
group("Cold chain","freshness","powerDraw",`
fridge/open 2.05 710 Reach in refrigerator
freezer/open 2.1 925 Upright freezer
chest/open 1.28 330 Chest freezer
caseglass/glow 1.7 550 Deli display case
ice/drop 1.2 460 Ice machine
fridge/open 1.4 475 Wine refrigerator
fridge/open .89 278 Undercounter chiller
freezer/open 1.18 870 Blast chiller
thermo/scan .18 17 Fridge thermometer
`);
group("Pantry","stockLife","restockTime",`
bin/open .72 35 Ingredient hopper
jar/open .26 5 Sealable dry jar
bottle/pour .32 6 Cooking oil
sack/lift .62 16 Flour sack
sack/lift .49 12 Rice sack
can/open .17 3 Canned tomatoes
crate/lift .52 15 Fruit crate
greens/lift .55 13 Leafy vegetables
fish/lift .57 28 Fresh fish box
meat/lift .46 30 Meat tray
carton/pour .25 4 Milk carton
eggs/open .31 5 Egg carton
bread/lift .42 4 Bakery loaf
bottle/pour .22 5 Vinegar
jar/open .155 4 Spice shaker
wrap/dispense .38 6 Food wrap roll
`);
group("Prep","prepSpeed","noise",`
boardflat/slice .53 13 Cutting board
mix/spin .72 145 Stand mixer
blender/spin .48 65 Blender
processor/spin .45 82 Food processor
scale/weigh .26 26 Portion scale
sealer/press .48 95 Vacuum sealer
slice/spin .62 250 Deli slicer
sink/wash 1.03 235 Handwashing sink
tap/pour .51 84 Pre rinse sprayer
press/press .35 28 Citrus press
pin/roll .43 9 Rolling pin
grate/scrub .26 8 Box grater
bowl/stir .33 10 Mixing bowl
sieve/shake .34 11 Colander
cup/pour .18 6 Measuring cup
whisk/stir .29 6 Balloon whisk
brush/wipe .24 5 Pastry brush
peeler/scrub .17 4 Vegetable peeler
scoop/lift .24 7 Portion scoop
timer/tick .12 12 Prep timer
`);
group("Hot line","cookSpeed","heat",`
grill/glow 1.04 450 Charbroiler
oven/open 1.33 575 Pizza oven
oven/open .92 315 Salamander broiler
microwave/open .53 84 Microwave
hob/glow .36 67 Induction burner
grill/glow .48 79 Sandwich grill
toaster/drop .41 46 Toaster
cooker/open .43 55 Rice cooker
cooker/open .64 125 Countertop steamer
bath/stir .82 125 Hot holding bath
warm/glow .86 75 Heat lamp bridge
hood/spin 2.16 540 Exhaust hood
pot/stir .45 35 Stock pot
pan/saute .53 18 Saute pan
wok/saute .58 32 Wok
sheet/lift .61 12 Sheet pan
rackpan/lift .56 14 Cooling rack
basket/shake .52 22 Fry basket
ladle/stir .38 7 Ladle
spoon/stir .32 5 Slotted spoon
cloth/wipe .27 8 Oven mitt
bottle/pour .24 3 Sauce bottle
`);
group("Coffee and bar","drinkSpeed","waterUse",`
grinder/spin .51 99 Coffee grinder
brew/pour .62 125 Batch coffee brewer
kettle/pour .3 29 Kettle
presspot/press .24 16 Coffee press
fountain/pour .82 245 Soda fountain
draft/pour .62 190 Draft tower
dispenser/pour .57 48 Juice dispenser
icebox/open .61 75 Bar ice well
shaker/shake .245 12 Cocktail shaker
bottle/pour .31 12 Wine bottle
jug/pour .265 9 Water pitcher
mug/lift .125 4 Coffee mug
glass/lift .16 3 Water glass
stem/lift .22 6 Stem glass
jar/open .17 4 Sugar jar
basket/lift .24 6 Tea caddy
`);
group("Dining room","guestComfort","turnoverTime",`
highchair/sit .94 42 High chair
booster/sit .44 19 Booster seat
tree/place 1.77 49 Coat tree
stand/place .92 25 Table number stand
menu/read .34 6 Menu folder
cloth/place .44 2 Linen napkin
candle/glow .2 5 Table candle
vase/place .27 10 Bud vase
pair/shake .17 6 Salt and pepper set
caddy/lift .26 11 Sauce caddy
plate/serve .29 5 Dinner plate
plate/serve .19 3 Side plate
bowl/serve .225 4 Soup bowl
fork/lift .21 2 Dinner fork
spoon/lift .19 2 Dessert spoon
case/open .23 8 Check presenter
pitcher/pour .27 8 Cream jug
cake/serve .31 24 Celebration cake
dish/serve .31 16 Plated entree
salad/serve .26 9 Garden salad
`);
group("Orders and dispatch","orderAccuracy","supplyUse",`
screen/tap .64 185 Kitchen display
ticket/print .31 86 Ticket printer
rail/place 1.05 25 Order rail
pager/glow .12 17 Guest pager
card/tap .205 61 Card reader
drawer/open .43 69 Cash drawer
shelf/place 1.62 148 Pickup shelf
bag/lift .41 2 Takeaway bag
hotbag/open .54 30 Insulated carrier
box/open .36 2 Pizza box
cup/lift .17 1 Lidded drink cup
case/open .235 1 Clamshell container
roll/dispense .16 4 Receipt paper
stamp/press .115 10 Loyalty stamp
`);
group("Warewashing","washSpeed","waterUse",`
rackpan/lift .55 26 Dish rack
tub/lift .56 13 Bus tub
cart/roll 1.26 82 Dish return cart
scraper/scrub .19 5 Plate scraper
brush/scrub .31 5 Dish brush
sponge/scrub .135 2 Scrub sponge
pad/scrub .16 3 Scouring pad
soap/dispense .34 8 Dish soap
jug/pour .37 19 Rinse aid
bin/open .38 19 Soaking tub
strip/scan .14 7 Test strip vial
rack/place .67 29 Glass drying stand
`);
group("Cleaning","sanitation","fatigue",`
mop/mop 1.5 11 String mop
flatmop/mop 1.42 19 Microfiber mop
bucket/roll .84 32 Wringer bucket
broom/sweep 1.52 9 Push broom
panbrush/sweep .47 6 Dustpan
squeegee/wipe .57 9 Window squeegee
vacuum/vacuum 1.21 82 Upright vacuum
canister/vacuum .94 125 Wet dry vacuum
scrubber/spin 1.13 280 Floor scrubber
cloth/wipe .32 3 Cleaning cloth
spray/spray .29 4 Sanitizer spray
spray/spray .32 6 Glass cleaner
jug/pour .38 12 Degreaser
bucketplain/lift .33 7 Sanitizer pail
warning/place .68 12 Wet floor sign
duster/wipe .89 7 Ceiling duster
glove/lift .32 5 Rubber gloves
`);
group("Waste and linen","wasteControl","handlingTime",`
dumpster/open 1.98 245 Dumpster
wheelbin/roll 1.04 65 Recycling bin
bin/open .69 34 Compost bin
barrel/open .91 65 Used oil drum
bagbin/lift .72 4 Refuse sack
trap/open .82 180 Grease interceptor
washer/spin .99 325 Washing machine
dryer/spin 1.08 358 Tumble dryer
hamper/roll .94 43 Laundry hamper
stack/lift .52 18 Folded linen bundle
iron/wipe .29 29 Steam iron
`);
group("Restrooms","hygiene","refillCost",`
wc/flush .82 125 Toilet
sink/wash .68 115 Vanity basin
mirror/place .86 38 Wall mirror
soap/dispense .26 12 Hand soap pump
paper/dispense .37 28 Towel dispenser
handdryer/spin .35 78 Hand dryer
roll/dispense .135 3 Toilet paper
changer/open .89 110 Changing station
brush/scrub .46 9 Toilet brush
rail/place .64 30 Grab rail
exit/glow .42 16 Restroom sign
`);
group("Safety and upkeep","reliability","inspectionTime",`
exit/glow .44 24 Exit sign
kit/open .4 32 First aid kit
ext/place .59 58 Fire extinguisher
alarm/glow .18 29 Smoke alarm
lampwall/glow .35 46 Emergency light
panel/open .81 125 Breaker panel
vent/spin .76 88 Ventilation fan
unit/spin 1.42 640 Air conditioner
boiler/glow 1.6 312 Water heater
pump/spin .58 93 Water filter
toolbox/open .56 39 Repair toolbox
ladder/place 1.93 65 Step ladder
pest/place .32 20 Pest monitor
bulb/glow .16 4 Replacement lamp
drain/place .26 25 Drain cover
`);
group("Team and office","morale","overhead",`
locker/open 1.88 125 Staff locker
punch/tap .36 86 Time clock
safe/open .64 165 Deposit safe
computer/tap .66 325 Office computer
phone/press .25 34 Desk phone
router/glow .28 46 Wireless router
printer/print .53 86 Office printer
binder/read .345 12 Training binder
frame/place .46 24 Displayed permits
calendar/write .74 18 Staff calendar
radio/glow .36 45 Music player
speaker/glow .42 52 Dining speaker
sofa/sit 1.94 159 Break room sofa
water/pour 1.15 95 Water cooler
box/open .33 9 Lunch box
`);
group("Personal garage","xpPercent","monthlyCents",`
wedge/drive 4.45 65000 Vesper wedge supercar
gt/drive 4.62 34500 Meridian grand tourer
speedster/drive 3.91 26500 Riviera open speedster
muscle/drive 4.84 15500 Redline muscle coupe
hyper/drive 4.69 108000 Zenith track special
rally/drive 4.08 22500 Switchback rally hatch
tuner/drive 4.37 19000 Nightshift street coupe
comet/drive 4.72 11500 Comet electric fastback
mini/drive 3.26 4500 Puddlejumper city car
woody/drive 4.83 5500 Boardwalk surf wagon
trail/drive 4.52 7500 Highpass trail SUV
tailfin/drive 5.19 9300 Stardust finned cruiser
`);
// Base age and first-hour XP percentages, in tier order (Line then Arc).
// Keep the original bonuses of cars players already bought.
const cars={
  wedge:[3,[10,10,12,12,14,13]],gt:[4,[10,10,12,12,14,14]],speedster:[5,[9,9,11,11,13,13]],
  muscle:[8,[9,9,11,11,13,13]],hyper:[1,[10,11,12,11,13,12]],rally:[6,[8,8,10,10,12,12]],
  tuner:[7,[9,9,11,11,13,13]],comet:[9,[9,9,11,11,13,13]],mini:[25,[3,3,5,5,7,7]],
  woody:[19,[6,6,8,8,10,10]],trail:[14,[8,8,10,10,12,12]],tailfin:[11,[8,8,10,10,12,12]]
};
function maintenance(item,t,s,priceCents){
  if(item.bay!=="personal")return {monthlyCents:Math.max(1,Math.round(priceCents/100))};
  const [years,xp]=cars[item.recipe];
  const age=Math.max(0,Math.round(years*[1,.5,.15][t])-s);
  return {age,monthlyCents:2500+400*age+50*age*age,xpPercent:xp[t*2+s]};
}
// Free-placement lots use conservative X/Z extents in metres for all six styles.
const outdoor={"bicycle-rack":[1.9,.35,1,4,18],"parking-lamp":[1.35,1.35,3,3,46],
  "waiting-bench":[1.95,1.1,2,4,25],"patio-umbrella":[2.6,2.6,4,2,34],
  "patio-heater":[.85,.85,2,5,76],"outdoor-ash-bin":[.85,.85,1,4,22]};
const centerpieces={"table-candle":[4,1,45],"bud-vase":[5,1,70],"salt-and-pepper-set":[1,4,12],"sauce-caddy":[2,5,36]};
const tiers=["Patchwork","Service","Signature"];
const styles=["Line","Arc"];
const fleet={bike:[1,2],scooter:[2,3],hatch:[2,5],van:[2,7],reefer:[1,10],pickup:[3,6],truck:[4,7]};
const display={coupe:[6,0],sedan:[4,0],wagon:[5,0]};
const mounts={stripe:"Bay",access:"Bay",curb:"Front",post:"Side",charger:"Side",meter:"Side"};
// Names are for display. Catalog IDs are durable keys in saved garages.
const models={
  mini:["Canto - Pip",63],woody:["Bracken - Jetty",66],trail:["Bracken - Ridgeline",69],
  tailfin:["Fairweather - Stardust",72],comet:["Canto - Volta",74],muscle:["Fairweather - Redline",78],
  tuner:["Kiri - Nighthawk",77],rally:["Kiri - Switchback",75],speedster:["Vela - Riviera",77],
  gt:["Vela - Meridian",78],wedge:["Altair - Vesper",80],hyper:["Altair - Zenith",80]
};
for (const [i,item] of items.entries()) {
  if(models[item.recipe])item.name=models[item.recipe][0];
  item.code="O"+String(i+1).padStart(3,"0");
  item.bay=cars[item.recipe]?"personal":item.zone==="Fleet"?"fleet":item.motion==="park"?"display":
    ["chalkboard-menu","street-marquee","projecting-shop-sign","open-sign","direction-sign","pickup-zone-sign","sidewalk-flag"].includes(item.id)?"sign":
    ["Cleaning","Warewashing"].includes(item.zone)&&["wipe","mop","sweep","vacuum","scrub","spin"].includes(item.motion)?"clean":null;
  const ratings=item.bay==="fleet"?fleet[item.recipe]:item.bay==="display"?display[item.recipe]:null;
  const outside=outdoor[item.id];
  const top=outside?outside.slice(2):centerpieces[item.id];
  if(outside)item.ground=outside.slice(0,2);
  else if(top)item.socket="tabletop";
  if (ratings||top){item.benefit="form";item.cost="function";}
  if(item.zone==="Parking"&&mounts[item.recipe])item.socket=mounts[item.recipe].toLowerCase();
  item.contact=["string-mop","microfiber-mop","push-broom","upright-vacuum","scrub-sponge","scouring-pad","cleaning-cloth"].includes(item.id);
  item.variants=[];
  for(let t=0;t<3;t++)for(let s=0;s<2;s++) {
    const key=item.id+"-"+t+s;
    const stats=item.bay==="personal"?{}:top?{form:top[0]+2*t+s,function:top[1]+2*t,upkeepCents:Math.round(top[2]*([1,.85,1.15][t]+s*.12))}:ratings?{
      form:Math.min(10,ratings[0]+t+s),
      function:ratings[1]===0?0:ratings[1]===10?10:Math.max(1,Math.min(9,ratings[1]+t-s))
    }:{[item.benefit]:[1,4,8][t]+s,[item.cost]:[3,1,2][t]+s, durability:[35,72,96][t]-s*4};
    const mult=cars[item.recipe]?[1,1.85,3.8]:[1,2.55,6.7];
    const priceCents=Math.max(25,Math.round(item.base*mult[t]*(1+s*.14)*100));
    if(item.bay)Object.assign(stats,maintenance(item,t,s,priceCents));
    if(item.bay==="personal")stats.maxMph=Math.min(80,models[item.recipe][1]+t*3+s);
    item.variants.push({key,tier:tiers[t],style:styles[s],priceCents,stats});
  }
}
const actions={
  ride:"Saddle anchor, alternating pedal cycle, rolling wheels",drive:"Dock to address, wheel rotation and return",park:"Curbside display, lights and wheel stop",
  mop:"Both hands on handle, planted feet, alternating push and pull",sweep:"Wide handle arc, then gather",vacuum:"Handle push and return, rolling base",scrub:"Palm contact, short circular strokes",wipe:"Palm contact, alternating long passes",spray:"Aim at surface, pump trigger",
  open:"Approach front, pull handle, close and release",raise:"Lift gate about hinge",roll:"Roll along work lane",spin:"Motor, drum or agitator turns",glow:"Light pulses during operation",tick:"Indicator sweep",sway:"Wind response about base",extend:"Extend canopy on front edge",place:"Snap to surface and rotate in quarter turns",sit:"Seat and foot contacts, sit, pause and stand",
  lift:"Carry from grip to destination",pour:"Raise, tip toward vessel and return",stir:"Circular mixing stroke",press:"Downstroke and release",scan:"Sweep across label",dispense:"Dispense one portion and reset",print:"Advance paper",read:"Raise to eye line",write:"Short strokes over flat surface",tap:"Touch control and retract",shake:"Repeated wrist oscillation",saute:"Pan lift and return",slice:"Repeated board contact",serve:"Lift dish, extend and set down",wash:"Hands at basin",flush:"Press and release",drop:"Drop and return",plug:"Dock connector and release",empty:"Lift liner and reset",weigh:"Set down and read"
};
for(const item of items)assert(actions[item.motion],item.name);
const result={schema:1,tiers,styles,actions,items};
function costLabel(i) {
  const {monthlyCents,upkeepCents}=i.variants[0].stats;
  const rate=monthlyCents??upkeepCents;
  return rate?"$"+(rate/100).toFixed(2)+"/month":"—";
}
const rows=items.map(i=>[i.code,i.zone,i.name,i.metres,"$"+i.base,i.bay==="personal"?"+"+i.variants[0].stats.xpPercent+"% XP":i.benefit==="form"?"Form "+i.variants[0].stats.form:i.benefit,i.bay==="personal"?"First hour":i.benefit==="form"?"Function "+i.variants[0].stats.function:i.cost,costLabel(i),i.motion,i.socket??i.bay??(i.ground?"Free placement":"Preview")].join(" | "));
const pages=[["packages/game-data/operations.json",JSON.stringify(result)+"\n"],["planning/OPENING_LIST.md",`# Restaurant opening list

The additional supplier catalog covers ${items.length} families and ${items.length*6} models. See [operations.json](../packages/game-data/operations.json) for exact prices in cents, stat values, motion IDs and capacities. The first price is the cheapest variant. Dimensions are nominal in metres. The earlier furniture, surfaces, staff equipment and station catalogs remain in [the production inventory](SPRITE_LIST.md).

Upkeep is billed at month-end, prorated for time owned. Personal cars have fixed monthly rates based on age. The car selected at clock-in boosts your character's XP for your first hour of each shift. For restaurant fleets, Function determines eligible deliveries and return time. Neighbourhood jobs require 1, offices 4, weddings 7 and chilled orders 10. Fleet deliveries pay the full fee to the restaurant. Only signs and dedicated display pieces boost route fees. Display cars have Function 0.

The table lists base ratings. On fleet vehicles Arc favors Form and Line favors Function. The supplier shows all six choices side by side. Tabletop pieces use Form for ambience and Function for service. On tools, the second rating describes a burden. These values are game balance proposals except where the gameplay handoff specifies an active effect.

Code | Department | Item | Size | From | First rating | Second rating | Upkeep | Action | Active slot
---|---|---|---:|---:|---|---|---|---|---
${rows.join("\n")}

## Motion targets

${Object.entries(actions).map(([id,v])=>"- **"+id+"** — "+v).join("\n")}

Object motion in the viewer is a rehearsal. Each staff action also needs a reach pose, contact event, interruption recovery and validation with the equipped hands before live use. Placement-only objects stay still.
`]];
for(const [path,bytes] of pages) {
  if(process.argv.includes("--check"))assert.equal(fs.readFileSync(path,"utf8").replaceAll("\r",""),bytes,path);
  else fs.writeFileSync(path,bytes);
}
// A balance edit must not rebuild geometry or overwrite artist work.
if(process.argv.includes("--sync-prices")){
  const path="artwork/3d/operations/index.json";
  const index=JSON.parse(fs.readFileSync(path,"utf8"));
  for(const [n,asset] of index.items.entries()){
    const item=items[n];
    for(const key of ["code","recipe","id","metres","motion"])assert.equal(asset[key],item[key]);
    if(item.socket)asset.socket=item.socket;
    if(item.ground)asset.ground=item.ground;
    Object.assign(asset,{benefit:item.benefit,cost:item.cost,base:item.base});
    if(item.bay==="personal")asset.name=item.name;
    for(const [j,v] of asset.variants.entries()){
      assert.equal(v.key,item.variants[j].key);
      Object.assign(v,item.variants[j]);
    }
  }
  fs.writeFileSync(path,JSON.stringify(index)+"\n");
}
console.log(items.length,"families,",items.length*6,"styles and tiers,",new Set(items.map(i=>i.zone)).size,"departments");
