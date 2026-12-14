import test from "node:test";
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {visualChallenge,phaseCount} from "../dist/server/visual-tasks.js";
import {sets} from "../tools/menu/guide.mjs";
const catalog=JSON.parse(readFileSync("packages/game-data/menu/catalog.json"));
const plates=JSON.parse(readFileSync("apps/client-godot/assets/menu/layouts.bank"));
const bank=readFileSync("apps/client-godot/assets/menu/illustrations.bank");
const sprites=JSON.parse(bank.subarray(4,4+bank.readUInt32LE()));
const burgers=catalog.items.filter(i=>i.family==="Burger");

test("Every menu choice has its own serving and every legal combination fits on the canvas",()=>{
  const art=new Set();
  for(const item of catalog.items){
    const files=[item.id];
    if(item.kind==="drink" && item.temperatureIds.length>1)files.push("cold-"+item.id);
    for(const file of files){
      for(const option of sets(item)){
        const layers=plates[file][option.sort().join(",")];
        assert.ok(layers?.length,file+" "+option);
        for(const [key,x,y,w,h] of layers){
          assert.ok(sprites[key] && w>0 && h>0 && x>=0 && y>=0 && x+w<=320 && y+h<=256,key);
        }
      }
    }
    art.add(JSON.stringify(plates[item.id][""]));
  }
  assert.equal(art.size,catalog.items.length);
});

test("Open burgers show the appropriate tomato on the patty or its own saucer, never on the flipped bun",()=>{
  assert.equal(burgers.length,9);
  for(const item of burgers){
    const variants=plates[item.id];
    for(const [mods,layers] of Object.entries(variants)){
      const names=layers.map(l=>l[0]);
      const bun=layers.find(l=>l[0].startsWith("+open-"));
      const base=layers.find(l=>l[0]==="+base-"+item.id);
      assert.ok(bun[1]-base[1]>100);
      assert.ok(names.indexOf("+burger-lettuce")>names.indexOf(base[0]));
      const extra=mods.includes("extra-sliced-tomato"),apart=mods.includes("side-sliced-tomato");
      const slice=layers.find(l=>l[0]==="+burger-tomato" || l[0]==="+fan-tomato");
      assert.equal(names.includes("+slice"),apart);
      if(apart || mods.includes("no-tomato"))assert.equal(slice,undefined);
      else{
        assert.equal(slice[0],extra?"+fan-tomato":"+burger-tomato");
        assert.ok(Math.abs((slice[1]+slice[3]/2)-(base[1]+base[3]/2))<4);
      }
    }
  }
});

test("The pass and tray use the accepted variant and omit the finishing step when appropriate",()=>{
  for(const item of burgers)for(const omit of [true,false]){
    const modifiers=omit?["side-sliced-tomato"]:["extra-sliced-tomato"];
    const context={menuId:item.base,board:{variations:{[item.base]:item.id},prices:{}},course:1,omitTomato:omit,
      servingDetails:{modifiers,side:"baked-potato",sideModifiers:["side-butter"]}};
    const task={id:"order",owner_role_id:"chef",activity_id:"chef-plate-inspection",phase_index:0};
    assert.equal(phaseCount(task,context),omit?2:3);
    for(const ticket of [task,{...task,owner_role_id:"server",activity_id:"server-delivery-seat-match"}]){
      const recipe=visualChallenge(ticket,context).recipe;
      assert.deepEqual(recipe.burger,{id:item.id,modifiers});
      assert.deepEqual(recipe.sideArt,{id:"baked-potato",modifiers:["side-butter"]});
      assert.equal(recipe.layout.finish,omit?"":"Tomato");
      assert.ok(recipe.layout.garnish[0]<recipe.layout.main[0]);
    }
  }
});
