// Build a transient snapshot using the same service and SQLite schema as a real shift.
import fs from "node:fs";
import {randomUUID} from "node:crypto";
import {editParking,expandRestaurant} from "../../dist/server/layout-service.js";
import {supplier} from "../../dist/server/supplier.js";
import {buyStartingCar} from "../../dist/server/starting-car.js";
import {creatorPatch} from "../../dist/server/creator.js";
import {signup} from "../../dist/server/auth.js";
import {createDatabase} from "../../dist/server/database.js";
import {loadContent} from "../../dist/server/content.js";
import {LiveService} from "../../dist/server/live-service.js";
import {train} from "../../dist/server/training.js";
import {equipInventoryItem,purchaseInventoryItem} from "../../dist/server/inventory-service.js";
const content=loadContent();
const db=createDatabase(":memory:",content);
try {
  const live=new LiveService(db,content,10,5);
  live.ensureNpcShifts();
  const shift=live.listShifts()[0];
  const {account}=signup(db,content,{username:"service_art",displayName:"Lucia",email:"studio@test.invalid",password:randomUUID()+"A9!"});
  train(db,content,account.characterId,{
    starter:true,points:5,strengths:["memory","empathy"],
    skills:["server-fundamental-1","server-fundamental-2","server-timing-1","server-timing-2","server-sales-1"]
  });
  buyStartingCar(db,content,account.characterId,{sku:"riviera-open-speedster-00"});
  const r=db.prepare("SELECT id,region_id FROM restaurants WHERE id=(SELECT restaurant_id FROM service_shifts WHERE id=?)").get(shift.id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)").run(randomUUID(),account.characterId,r.id,r.region_id,"server",Date.now());
  const item={itemId:"server-click-pen",slotId:"server-order",roleId:"server"};
  purchaseInventoryItem(db,content,account,{...item,quantity:1});
  equipInventoryItem(db,content,account,item);
  const {account:owner}=signup(db,content,{username:"lot_owner",displayName:"Owner",email:"lot@test.invalid",password:randomUUID()});
  db.prepare("UPDATE restaurants SET owner_character_id=? WHERE id=?").run(owner.characterId,r.id);
  for(const sku of ["catering-van-10","display-roadster-00","open-sign-10"]){
    const available=db.prepare("SELECT treasury_cents FROM restaurants WHERE id=?").get(r.id);
    if(available.treasury_cents<1000000)db.prepare("UPDATE restaurants SET treasury_cents=1500000 WHERE id=?").run(r.id);
    supplier(db,content,owner,{action:"buy",restaurantId:r.id,sku});
  }
  db.prepare("UPDATE restaurants SET treasury_cents=1500000 WHERE id=?").run(r.id);
  expandRestaurant(db,content,owner,r.id,{addHeight:1});
  for (const [bay,slot,sku] of [[0,"front","wheel-stop-10"],[1,"side","bollard-11"],[2,"space","marked-parking-bay-10"],[2,"front","wheel-stop-20"],[2,"side","ev-charger-10"]])
    editParking(db,content,owner,r.id,{bay,slot,sku});
  const look=creatorPatch({head:11,hair:15,beard:1,tone:8,top:0,apron:0,legs:0,shoes:0,broad:true,earrings:false,towel:false,hair_primary:"281e1c",hair_secondary:"db9452",primary:"30534c",secondary:"ecd39d"});
  db.prepare("UPDATE characters SET creator_json=? WHERE id=?").run(look.record,account.characterId);
  const {snapshot}=live.join(account,shift.id,{kind:"employee",roleId:"server"});
  fs.mkdirSync("run/models",{recursive:true});
  fs.writeFileSync("run/models/live-fixture.json",JSON.stringify(snapshot));
  console.log("Test shift",snapshot.layout.width,snapshot.layout.height,snapshot.layout.objects.length,snapshot.presences.length);
}finally{db.close();}
