import {lotProfile} from "./market-sites.js";
import {syncSites} from "./opponents.js";
import type {Database} from "./types.js";

// Half-metre cells. Reserve roughly 40 percent behind the service wall,
// including receiving, the dish room and the staff service corridor.
const sizes={
  district:{width:40,height:30,split:24,bays:8,covers:340,
    staff:{manager:1,server:4,dishwasher:2,chef:1,cook:3,"host-busser":3}},
  hall:{width:52,height:38,split:32,bays:12,covers:540,
    staff:{manager:1,server:6,dishwasher:2,chef:2,cook:4,"host-busser":4}},
  flagship:{width:68,height:46,split:41,bays:20,covers:850,
    staff:{manager:2,server:10,dishwasher:3,chef:2,cook:6,"host-busser":5}},
};

// Recipes stay in their production slots, from house / special / tasting
// through the two desserts. Every purchase, ticket and menu reads this board.
const offerings={
  pier:"salmon lobster-tail scallops wedges caesar-side risotto asparagus crab-cakes shrimp-cocktail sparkling peach-bellini ginger-spark melon-cooler citrus-sour lime-pie lemon-sorbet",
  gulf:"fish-sandwich shrimp scallops sweet-fries slaw grits corn chowder smoked-fish iced-tea half-and-half orange berry island beignets peaches",
  smoke:"salmon short-rib steak-sandwich onion-rings slaw mac green-beans wings smoked-fish root-beer cherry-cola orange berry ginger-mule pecan-pie vanilla-scoop",
  supper:"strip ribeye filet shoestring caesar-side gratin asparagus onion-soup pear-salad sparkling peach-bellini ginger-spark berry citrus-sour creme-brulee mousse",
  garden:"portobello chicken-skillet lamb-kebab wedges salad risotto brussels stuffed-mushrooms beet mint-tea peach-tea orange melon-cooler sunrise lemon-tart peaches",
  market:"green-chile fish-tacos chicken-fajitas plantains slaw rice black-beans nachos southwest lemonade pink-lemonade orange hibiscus sunrise churros vanilla-scoop",
  coast:"tuna shrimp veg-fajitas plantains cucumber coconut-rice corn peppers shrimp-cocktail lemonade pink-lemonade orange hibiscus island flan lemon-sorbet",
  pub:"smash mushroom-swiss steak-sandwich onion-rings slaw mash peas pretzel cobb amber-ale vanilla-cola orange berry ginger-mule apple-pie vanilla-scoop",
  griddle:"pancakes steak-eggs patty-melt wedges fruit hash-browns green-beans cheese-toast melon coffee hot-cocoa mocha latte sunrise waffle banana-split",
  pacific:"tuna salmon-bowl scallops shoestring cucumber rice noodles dumplings smoked-fish black-tea peach-tea ginger-spark melon-cooler citrus-sour rice-pudding lemon-sorbet",
};
const slots="house special tasting fries salad potatoes vegetables tomato garden soda lime orange berry sunset cake sundae".split(" ");
// Refit existing addresses. Keep small cafés, counters and tasting rooms
// intimate. Destination dining goes on the larger suburban or country sites.
const venues:Record<string,[keyof typeof sizes,keyof typeof offerings]>={
  "rr-harbor-light":["flagship","pier"],
  "rr-us-mid-atlantic-04":["district","supper"],
  "rr-us-mid-atlantic-08":["district","gulf"],
  "rr-cascade":["hall","supper"],
  "rr-us-pacific-northwest-03":["district","garden"],
  "rr-pelican":["hall","gulf"],
  "rr-us-gulf-coast-02":["district","smoke"],
  "rr-ca-great-lakes-01":["hall","supper"],
  "rr-junction":["district","pub"],
  "rr-ca-british-columbia-04":["hall","smoke"],
  "rr-tidepine":["district","pacific"],
  "rr-luciernaga":["hall","market"],
  "rr-mx-central-02":["district","griddle"],
  "rr-mx-yucatan-02":["hall","coast"],
  "rr-ceiba":["district","coast"],
  "rr-platform":["hall","pub"],
  "rr-gb-london-07":["district","pier"],
  "rr-loom":["hall","pub"],
  "rr-gb-northwest-02":["district","supper"],
  "rr-petit-service":["hall","supper"],
  "rr-quatre":["district","garden"],
  "rr-fr-provence-04":["hall","pier"],
  "rr-soleil":["district","garden"],
  "rr-jp-kanto-09":["hall","pacific"],
  "rr-jp-kanto-03":["district","pacific"],
  "rr-jp-kansai-02":["hall","pacific"],
  "rr-noren":["district","pacific"],
};
export function venueBar(cuisine:string){
  return ["pier","gulf","supper","pub","market","coast","smoke","pacific"].includes(cuisine);
}

// The Baltimore hall can change operators. Its suffix identifies the business,
// so a new opening gets its own reviews, contracts, inventory and staff.
const tenants=[
  {name:"Chesapeake Supper Club",concept:"Supper Club",style:"Heritage",cuisine:"supper"},
  {name:"Canton Smokehouse",concept:"Modern American",style:"Industrial",cuisine:"smoke"},
  {name:"Fells Point Fish House",concept:"Seafood House",style:"Natural",cuisine:"pier"},
] as const;
function flagshipTenant(id:string){
  const serial=/^rr-harbor-light-([1-9]\d*)$/.exec(id)?.[1];
  if(serial && Number(serial)>=2)return tenants[(Number(serial)-2)%tenants.length];
}
export function venueFormat(id:string,width?:number){
  const tenant=flagshipTenant(id);
  const spec=tenant?["flagship",tenant.cuisine] as const:Object.hasOwn(venues,id)?venues[id]:undefined;
  if(!spec)return;
  const [scale,cuisine]=spec;
  const size=sizes[scale];
  if(width!==undefined && width!==size.width)return;
  const staff=venueBar(cuisine)?{...size.staff,bartender:1}:size.staff;
  return {...size,staff,scale,cuisine};
}
export type VenueFormat=NonNullable<ReturnType<typeof venueFormat>>;

// Before the first visit a seeded restaurant has a floor plan but no placed
// objects. After construction use the actual wells, including owner upgrades.
export const installedWells=`(SELECT COUNT(*) FROM object_instances o WHERE o.restaurant_id=r.id AND o.definition_id='bar-well'
  AND o.state IN ('operational','placed','worn') AND o.wear<100)`;
export function barSeats(db:Database,id:string){
  const row=db.prepare(`SELECT is_npc,build_width,
    EXISTS(SELECT 1 FROM floor_cells WHERE restaurant_id=r.id) built,${installedWells} wells
    FROM restaurants r WHERE id=?`).get(id);
  if(!row)return 0;
  if(row.built || !row.is_npc)return Number(row.wells);
  const format=venueFormat(id,Number(row.build_width));
  return Number(!!format && venueBar(format.cuisine));
}

// Called inside world seeding for an unopened site or between shifts for
// an exact match to a prior generated floor. Never replace an owner's plot.
export function expandVenue(db:Database,id:string,format:VenueFormat){
  const row=db.prepare(`SELECT r.name,r.region_id,d.cell,g.demand,g.cost_index,g.resources_json
    FROM restaurants r JOIN district_sites d ON d.restaurant_id=r.id JOIN regions g ON g.id=r.region_id
    WHERE r.id=? AND r.is_npc=1 AND r.owner_character_id IS NULL AND r.status='active'
    AND r.build_width=24 AND r.build_height=16
    AND NOT EXISTS(SELECT 1 FROM service_shifts WHERE restaurant_id=r.id AND state<>'closed')
    AND NOT EXISTS(SELECT 1 FROM restaurant_plots WHERE restaurant_id=r.id)`).get(id);
  if(!row)return false;
  const {featuredPlot}=lotProfile({id:String(row.region_id),demand:Number(row.demand),costIndex:Number(row.cost_index),
    resources:JSON.parse(String(row.resources_json))},Number(row.cell));
  const area=["City","Suburbs","Rural"][Math.floor(featuredPlot/3)];
  const {width,height,scale,bays,cuisine}=format;
  const marked=area==="City"?Math.ceil(bays*.65):bays;
  const parcel={id,area,name:row.name,width:Math.max(width+6,marked*8),height:height+24,form:scale==="flagship"?10:8,
    function:area==="City"?7:9,priceCents:0,upkeepCents:0,structure:"Furnished",building:[width,height],marked,obstacles:[]};
  db.prepare("INSERT INTO restaurant_plots(restaurant_id,site_json) VALUES(?,?)").run(id,JSON.stringify(parcel));
  db.prepare("UPDATE restaurants SET build_width=?,build_height=? WHERE id=?").run(width,height,id);
  const band=["pier","supper"].includes(cuisine)?"premium":cuisine==="griddle"?"value":"standard";
  db.prepare(`INSERT OR IGNORE INTO restaurant_menus(restaurant_id,mains_json,board_json,pricing)
    VALUES(?, '["house","special","tasting"]', ?, ?)`).run(id,venueBoard(format),band);
  // Restock the new menu once. Existing usable supplies keep their dates.
  db.prepare("DELETE FROM npc_protein_deliveries WHERE restaurant_id=?").run(id);
  return true;
}

// Recognize the original generated boards on existing saves. Chef edits
// are stored separately and must never gain dishes on the next read.
export function venueBoard(format:VenueFormat){
  const {cuisine}=format;
  const variations=Object.fromEntries(offerings[cuisine].split(" ").flatMap((v,i)=>slots[i]===v?[]:[[slots[i]!,v]]));
  const sale=(share:number)=>Math.round(format.covers*share);
  const dailySales={house:format.covers-sale(.22)-sale(.08),special:sale(.22),tasting:sale(.08),
    tomato:sale(.15),garden:sale(.15),cake:sale(.13),sundae:sale(.12),
    fries:sale(.35),salad:sale(.2),potatoes:sale(.25),vegetables:sale(.2),
    soda:sale(.52),lime:sale(.2),orange:sale(.14),berry:sale(.08),sunset:sale(.06)};
  return JSON.stringify({variations,prices:{house:0,soda:0},dailySales});
}

export function seedVenues(db:Database){
  const floor=db.prepare("SELECT 1 FROM floor_cells WHERE restaurant_id=? LIMIT 1");
  for(const id of Object.keys(venues))if(!floor.get(id))expandVenue(db,id,venueFormat(id)!);
}

// Run inside the world seed or closure transaction. An older save can already
// have a small replacement, so check the hall itself and the district limit.
export function replaceFlagship(db:Database,now:number){
  const previous=db.prepare(`SELECT r.region_id,g.capacity FROM restaurants r
    JOIN regions g ON g.id=r.region_id WHERE r.id='rr-harbor-light'
    AND r.is_npc=1 AND r.owner_character_id IS NULL AND r.status='failed'`).get();
  if(!previous)return;
  const regionId=String(previous.region_id);
  const rows=db.prepare("SELECT id,status,generation FROM restaurants WHERE region_id=?").all(regionId);
  if(rows.filter(r=>r.status==="active").length>=Number(previous.capacity))return;
  const prior=rows.filter(r=>flagshipTenant(String(r.id)));
  if(prior.some(r=>r.status!=="failed"))return;
  const restaurantId="rr-harbor-light-"+(prior.length+2);
  const tenant=flagshipTenant(restaurantId)!;
  const generation=Math.max(...rows.map(r=>Number(r.generation)))+1;
  db.prepare(`INSERT INTO restaurants
    (id,region_id,name,concept,style,rating,sanitation,treasury_cents,build_width,build_height,generation,is_npc,opened_at)
    VALUES(?,?,?,?,?,4.1,94,1200000,24,16,?,1,?)`)
    .run(restaurantId,regionId,tenant.name,tenant.concept,tenant.style,generation,now);
  syncSites(db);
  if(!expandVenue(db,restaurantId,venueFormat(restaurantId)!))throw new Error("Could not furnish the replacement flagship.");
  return {restaurantId,regionId,generation};
}
