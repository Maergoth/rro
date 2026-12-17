import type {ConstructionContent} from "./types.js";

// One palette feeds the build rules and the rendered swatches. Regenerate the
// Godot constants with node tools/three/finish-catalog.mjs after a change.
type Floor = ConstructionContent["surfaces"][number];
type Wall = ConstructionContent["wallStyles"][number];
type Finish = {id:string;label:string;base:string;costCents:number;pattern:string;colors:string};
type FloorFinish = Finish & Pick<Floor,"spaceType">;
function floor(id:string,label:string,base:string,spaceType:Floor["spaceType"],price:number,pattern:string,colors:string):FloorFinish {
  return {id,label,base,spaceType,costCents:price*100,pattern,colors};
}
function wall(id:string,label:string,price:number,pattern:string,colors:string):Finish {
  return {id,label,base:"painted-plaster",costCents:price*100,pattern,colors};
}

// Price is per half-metre tile or edge. The donor floor supplies its
// sanitation and ambience. Its material is replaced, its dimensions stay put.
export const floorFinishes = [
  floor("ash-plank","White ash","oak-plank","dining",43,"plank","ddb788 f8e5c2 674328"),
  floor("honey-bamboo","Bamboo","oak-plank","dining",46,"plank","d99044 e9bc65 885326"),
  floor("fumed-chestnut","Chestnut","walnut-plank","dining",60,"plank","733628 a45739 351e1b"),
  floor("midnight-oak","Ebonized oak","walnut-plank","bar",68,"plank","302931 544044 140f18"),
  floor("maple-herringbone","Maple chevron","oak-plank","dining",63,"chevron","b86e38 e5b679 7b431b"),
  floor("smoked-chevron","Smoked chevron","walnut-plank","bar",72,"chevron","5e413a a87853 321d1b"),
  floor("pecan-parquet","Pecan parquet","walnut-plank","dining",71,"parquet","884a29 ca8c4e 542914"),
  floor("oat-parquet","Oat parquet","oak-plank","dining",57,"parquet","cda978 f4dba9 a47d4e"),
  floor("ink-checker","Ink checker","pattern-cement","dining",40,"checker","273141 f5e8cd 978675"),
  floor("mint-checker","Mint checker","white-hex","kitchen",34,"checker","569585 fcf0d2 908770"),
  floor("cherry-checker","Cherry checker","white-hex","kitchen",34,"checker","b73838 fef3d9 854a39"),
  floor("bistro-mosaic","Bistro mosaic","pattern-cement","dining",56,"star","f8dfac 1c6066 a64b2c"),
  floor("admiral-mosaic","Admiral mosaic","pattern-cement","bar",59,"star","173450 ffc25e 48b8a5"),
  floor("lilac-mosaic","Lilac mosaic","pattern-cement","bathroom",58,"star","f0dbe9 7c4f88 493961"),
  floor("surf-scallop","Surf scallop","pattern-cement","bathroom",54,"scallop","136478 55a694 e6e4b9"),
  floor("bronze-scallop","Bronze scallop","pattern-cement","bar",61,"scallop","432639 954949 f3ba68"),
  floor("lagoon-penny","Lagoon penny","white-hex","bathroom",38,"penny","19606c 43c3bb f3eecc"),
  floor("milk-penny","Milk penny","white-hex","bathroom",36,"penny","e1dfda f9f7ee 665f5d"),
  floor("carrara-marble","Carrara","terrazzo","dining",88,"marble","eeeae6 b1bebf 82939d"),
  floor("jade-marble","Jade marble","terrazzo","bar",94,"marble","133d3e 21655c d3c48e"),
  floor("midnight-marble","Nero marble","terrazzo","bar",96,"marble","151c28 34364b bfb2a4"),
  floor("peach-terrazzo","Peach chips","terrazzo","bathroom",68,"chip","e4ad93 fbdfc0 81493b"),
  floor("pepper-terrazzo","Pepper chips","terrazzo","kitchen",64,"chip","454453 b6b4a7 efbb70"),
  floor("ivory-grid","Ivory tile","quarry-tile","kitchen",23,"glaze","ebe8d8 f7f0e3 988c85"),
  floor("saffron-grid","Saffron tile","quarry-tile","kitchen",25,"glaze","b45311 e99829 f7d398"),
  floor("cobalt-grid","Cobalt tile","quarry-tile","kitchen",25,"glaze","28396a 486db0 d4deef"),
  floor("cranberry-carpet","Berry weave","entry-mat","dining",31,"weave","632436 964254 be7659"),
  floor("flax-carpet","Flax weave","entry-mat","dining",27,"weave","a98051 caab76 e7c793"),
  floor("storm-carpet","Storm weave","entry-mat","dining",28,"weave","283b51 52738a 74a1a7"),
  floor("brick-paver","Clay pavers","outdoor-paver","outdoor",35,"brick","a8432d d27a49 e2bea0"),
  floor("bluestone-paver","Bluestone","outdoor-paver","outdoor",42,"brick","485462 829197 3b4244"),
  floor("sandstone-paver","Sandstone","outdoor-paver","outdoor",41,"brick","b47d51 eec486 8a6848"),
  floor("cedar-deck","Cedar deck","outdoor-paver","outdoor",49,"plank","a45f33 d18d53 472c22"),
];
export const wallFinishes = [
  wall("linen-plaster","Linen",32,"plaster","efdec1 fce8cd a97c58"),
  wall("sage-plaster","Sage",33,"plaster","7c9e8b a2b79c 3c5e54"),
  wall("lemon-plaster","Lemon",33,"plaster","e2ae47 ffd679 a06b32"),
  wall("peony-plaster","Peony",33,"plaster","d99088 f0c3a7 814752"),
  wall("moss-plaster","Forest",34,"plaster","245340 3c7160 19313a"),
  wall("rhubarb-plaster","Rhubarb",34,"plaster","993539 b24a40 542536"),
  wall("ocean-plaster","Ocean",34,"plaster","284975 3c6a91 182c47"),
  wall("lilac-plaster","Lilac",34,"plaster","b0a2c4 c6b6d5 71607d"),
  wall("ink-plaster","Ink",36,"plaster","222331 363543 181421"),
  wall("lagoon-zellige","Lagoon",68,"glaze","08676b 49bfb3 e1ebcf"),
  wall("iris-zellige","Iris",68,"glaze","334282 5575c0 fbe6c9"),
  wall("saffron-zellige","Saffron",68,"glaze","c65a1f f3a14a fce4be"),
  wall("pearl-zellige","Pearl",65,"glaze","c0d0c7 fdfded 9b998b"),
  wall("milk-brick","Limewash",79,"brick","d9cbb3 fdefde b4a58f"),
  wall("kiln-brick","Kiln brick",81,"brick","8c3825 c06443 d5b993"),
  wall("basalt-brick","Basalt",84,"brick","353742 55505a 23202a"),
  wall("oak-flutes","Oak flutes",76,"flutes","be773e e7ab69 754025"),
  wall("walnut-flutes","Walnut",84,"flutes","56271b 92512e 32181a"),
  wall("bamboo-flutes","Bamboo",71,"flutes","c68f45 f8d281 834f1b"),
  wall("pistachio-bead","Pistachio",48,"bead","84b7a9 b3d5c0 487d7b"),
  wall("white-bead","Porcelain",45,"bead","eee5d4 fffff8 c9c0b0"),
  wall("coral-stripe","Coral stripe",44,"stripe","ee936e fbe7ce ca655b"),
  wall("denim-stripe","Denim stripe",44,"stripe","40568a b4c9ce e8eae2"),
  wall("palm-stripe","Palm stripe",44,"stripe","1f5356 378479 e1b967"),
  wall("ivy-trellis","Ivy trellis",56,"trellis","163d40 478478 e8b86a"),
  wall("berry-trellis","Berry trellis",56,"trellis","572449 923e61 f1c782"),
  wall("porcelain-trellis","Blue trellis",56,"trellis","e5edf2 b6d9db 325589"),
  wall("indigo-fan","Indigo fan",58,"scallop","20385e 375182 eab077"),
  wall("apricot-fan","Apricot fan",58,"scallop","e88565 fbb578 fce2b0"),
  wall("garden-fan","Garden fan",58,"scallop","104b43 278273 98d9b2"),
  wall("opal-marble","Opal",99,"marble","e3ddd9 fcf7ed ac8977"),
  wall("onyx-marble","Onyx",98,"marble","252435 4b4857 d1a359"),
];

export const homeSurfaces:ReadonlySet<string> = new Set(["oak-plank","walnut-plank","white-hex","slate-tile","terrazzo","pattern-cement",
  ...floorFinishes.filter(f=>f.spaceType!=="outdoor").map(f=>f.id)]);
export const homeWallStyles:ReadonlySet<string> = new Set(["painted-plaster","exposed-brick","oak-panel","subway-tile",...wallFinishes.map(f=>f.id)]);

export function addFinishes(build:ConstructionContent) {
  const floors=new Map(build.surfaces.map(s=>[s.id,s]));
  const walls=new Map(build.wallStyles.map(w=>[w.id,w]));
  const ids=new Set([...floors.keys(),...walls.keys()]);
  for(const f of [...floorFinishes,...wallFinishes]){
    if(ids.has(f.id))throw new Error(`Duplicate finish ${f.id}`);
    ids.add(f.id);
  }
  for(const f of floorFinishes){
    const donor=floors.get(f.base);
    if(!donor)throw new Error(`Unknown floor ${f.base}`);
    build.surfaces.push({...donor,id:f.id,label:f.label,costCents:f.costCents,stats:{...donor.stats},spaceType:f.spaceType});
  }
  for(const f of wallFinishes){
    const donor:Wall|undefined=walls.get(f.base);
    if(!donor)throw new Error(`Unknown wall ${f.base}`);
    build.wallStyles.push({...donor,id:f.id,label:f.label,costCents:f.costCents});
  }
}
