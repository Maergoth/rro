import assert from "node:assert/strict";
import {homeModel} from "../../dist/server/housing.js";
import {furnitureById,homeFloors,homePlan,prepareHome,terraceFittings} from "../../dist/server/home-layout.js";
import {homeSnapshot} from "../../dist/server/home-snapshot.js";
import {modelFacade} from "../../dist/server/exterior.js";

// The site and approach are full size. Only the rooms use the half-metre
// editor grid. Give each piece a stable ID and pass both floors through
// the same validation as a buyer's edit before it goes into the survey.
export function residence(id,variant=0){
  const model=homeModel(id);
  const plan=homePlan(model);
  const inventory=[];
  for(const [floor,level] of homeFloors(plan).entries()){
    function put(definitionId,x,y,rotation=0){
      const piece={id:[id,variant,floor,level.objects.length].join("-"),definitionId};
      inventory.push(piece);
      level.objects.push({...piece,x,y,rotation});
    }
    if(id==="studio"){
      put("bed",0,0);put("nightstand",3,0);put("wardrobe",4,0);
      put("toilet",9,0);put("vanity",7,2,270);put("desk",0,6,180);
      put("chair",1,5);put("bookcase",6,0,90);put("rug",3,3);
      put("shower",7,0);
      put("mini-fridge",7,7,180);put("mini-sink",8,7,180);put("mini-range",9,7,180);
      // Face a one-metre breakfast counter down the aisle beside the desk.
      // Leave both the keyboard and the approach to the entry door clear.
      put("counter",3,6,270);
      continue;
    }
    if(id==="cottage"){
      put("bed",1,0);put("nightstand",4,0);put("wardrobe",5,0);put("dresser",0,5);
      put("toilet",3,7);put("shower",0,7);
      put("fridge",9,0);put("range",13,0);put("sink",11,0);
      put("table-two",11,5);put("chair",10,5,270);put("chair",13,6,90);
      put("sofa",14,9,90);put("coffee-table",12,10,90);put("tv",10,9,270);
      put("rug",11,9);put("plants",0,13);put("vanity",0,11,180);
      continue;
    }
    if(id==="townhouse"){
      terraceFittings(put,!!floor);
      continue;
    }
    function lounge(x,y){
      put("sofa",x+2,y+6,180);put("coffee-table",x+3,y+4);
      put("armchair",x,y+3,270);put("floor-lamp",x,y+6);
      put("tv",x+3,y);put("kilim",x+1,y+3);
    }
    function suite(x,y){
      put("bed",x+2,y);put("nightstand",x+1,y);put("nightstand",x+5,y);
      put("wardrobe",x+7,y);put("dresser",x+7,y+1);put("rug",x,y+4);
    }
    function library(x,y){
      for(let i=0;i<4;i++)put("bookcase",x+2*i,y);
      put("desk",x+2,y+4);put("chair",x+3,y+6,180);
      put("armchair",x+6,y+3,90);put("floor-lamp",x+7,y+2);
      put("runner",x+1,y+2);
    }
    // A shared service wall keeps the two bathrooms usable upstairs too.
    for(const x of [0,30]){
      put("shower",x,0);put("toilet",x+5,0);put("vanity",x+2,0);
    }
    put("runner",17,15);put("plants",14,9);
    if(!floor){
      put("fridge",6,0);put("range",8,0);put("counter-sink",6,3,270);
      put("island",8,5);put("counter",0,8,90);
      put("table-two",4,9);put("chair",3,9,270);put("chair",6,9,90);
      put("chair",5,8);put("chair",4,11,180);
      lounge(13,0);suite(25,7);
      const wings=[library,lounge,suite];
      wings[variant](1,15);wings[(variant+1)%3](25,15);
      put("floor-lamp",13,25);put("armchair",14,24);
      put("plants",25,0);put("runner",21,22);
    }else{
      library(14,0);suite(1,15);suite(25,15);
      put("washer",6,0);put("counter",8,0);put("counter-sink",10,0);
      put("wardrobe",1,8);put("dresser",3,8);
      lounge(24,5);put("desk",20,10);put("chair",21,12,180);
      put("rug",13,20);put("armchair",13,21,270);put("floor-lamp",13,23);
      put("bookcase",25,1);put("bookcase",27,1);
    }
  }
  const result=prepareHome(model,homePlan(model),inventory,false,plan);
  assert.equal(result.storage.length,0);
  assert.equal(result.cost,0);
  const snapshot=homeSnapshot(result.layout,true);
  const used=new Set(inventory.map(piece=>piece.definitionId));
  const furniture=Array.from(used,id=>furnitureById.get(id));
  return {snapshot,exterior:modelFacade(id)??{},layout:result.layout,stories:snapshot.levels.length,furniture};
}
