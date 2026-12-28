// Offline UI fixtures from an isolated, throwaway housing account.
// Run from the repo root after building the TypeScript server.
import {loadContent} from "../../dist/server/content.js";
import {createDatabase} from "../../dist/server/database.js";
import {signup} from "../../dist/server/auth.js";
import {housing,changeHousing,housingParcels} from "../../dist/server/housing.js";
import {encodeHomePlan} from "../../dist/server/home-layout.js";
import fs from "node:fs";
const reg=loadContent(),db=createDatabase(":memory:",reg);
const {account:{characterId:id}}=signup(db,reg,{username:"house_viewer",password:"TesterTest123!",email:"guest@example.invalid",displayName:"Marigold"});
const output=process.env.RRO_HOUSING_TEST_ROOT??"run/housing-test";
fs.mkdirSync(output,{recursive:true});
db.prepare("INSERT INTO style_profiles(character_id,role_id) VALUES(?,'cook')").run(id);
db.prepare("UPDATE characters SET cash_cents=25000000 WHERE id=?").run(id);
let d=housing(db,id);
function action(action,params={}){d=changeHousing(db,id,{regionId:d.regionId,version:d.version,action,...params});}
function out(name){fs.writeFileSync(output+"/"+name+".json",JSON.stringify(d));}
out("empty");
for(const {id:listingId} of d.listings){
  const rent=listingId==="loft";
  action(rent?"rent":"buy",{listingId});
  out(listingId);
  if(listingId==="townhouse"){
    // Extend a finished two-storey property with the same compact upper
    // floor array sent by the client. Preserve the furnished-ready level.
    const layout={...d.home.layout,upperFloors:Array.from({length:19},()=>({}))};
    action("save",{layout,expectedCents:-18*d.construction.stairsCents});
    out("tower");
    fs.writeFileSync(output+"/tower-packed.json",encodeHomePlan(d.home.layout));
  }
  if(listingId==="plot"){
    // Build a complete home through the same paid construction endpoint.
    const level=()=>{
      const draft=structuredClone(d.home.layout);
      const {width,height,walls}=draft;
      const panel=(x,y,edge,openingType="solid")=>walls.push({x,y,edge,openingType,wallStyleId:"painted-plaster"});
      for(let x=0;x<width;x++){
        panel(x,0,"north",x%6===2?"window":"solid");
        panel(x,height-1,"south");
      }
      for(let y=0;y<height;y++){
        panel(0,y,"west");
        panel(width-1,y,"east");
      }
      draft.switches=[{x:10,y:17,edge:"south"}];
      return draft;
    };
    const layout=level();
    layout.walls.find(w=>w.x===11&&w.edge==="south").openingType="door";
    layout.stairs={x:12,y:13,width:2,height:3};
    layout.upperFloors=[level()];
    action("save",{layout});
    out("constructed");
  }
  if(listingId==="cottage"){
    // Keep the bedroom drag path clear. The sitting area is on the east
    // side of the cottage, opposite the enclosed bathroom on the west.
    action("save",{layout:{...d.home.layout,objects:[
      {id:"new-1",definitionId:"bed",x:0,y:1,rotation:0},
      {id:"new-2",definitionId:"sofa",x:14,y:9,rotation:90}
    ]}});
    out("furnished");
    // Leave two pieces explicitly stored for the later inventory fixture.
    action("save",{layout:{...d.home.layout,objects:[]}});
  }
  action(rent?"move-out":"sell");
}
const area="country",shape="block";
const lots=housingParcels(db,d.regionId,area,shape);
const cottage=lots.listings.find(item=>item.id==="cottage");
action("buy",{listingId:cottage.id,area,parcel:{lot:lots.vacant[0],shape},expectedCents:-cottage.priceCents});
out("country-cottage");
action("sell");
const price=lots.listings.find(item=>item.id==="plot").priceCents;
action("buy",{listingId:"plot",area,parcel:{lot:lots.vacant[0],shape},expectedCents:-price});
out("country-block");
for(const piece of d.inventory)action("sell-item",{itemId:piece.id});
const layout=d.home.layout;
for(const tile of layout.cells.slice(0,51)){
  tile.surfaceId="oak-plank";
  delete tile.unfinished;
}
layout.upperFloors=Array.from({length:19},()=>structuredClone(layout));
layout.stairs={x:12,y:12,width:2,height:3};
for(const [floor,level] of [layout,...layout.upperFloors].entries()){
  level.objects=Array.from({length:50},(_,x)=>({id:`new-${floor}-${x}`,definitionId:"floor-lamp",x,y:0,rotation:0}));
}
action("save",{layout});
d.home.layout=JSON.parse(encodeHomePlan(d.home.layout));
out("furnished-tower");
db.close();
