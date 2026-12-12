// Build a transient snapshot using the same service and SQLite schema as a real shift.
import fs from "node:fs";
import {randomUUID} from "node:crypto";
import {signup} from "../../dist/server/auth.js";
import {createDatabase} from "../../dist/server/database.js";
import {loadContent} from "../../dist/server/content.js";
import {LiveService} from "../../dist/server/live-service.js";
import {equipInventoryItem,purchaseInventoryItem} from "../../dist/server/inventory-service.js";
const content=loadContent();
const db=createDatabase(":memory:",content);
try {
  const live=new LiveService(db,content,10,5);
  live.ensureNpcShifts();
  const shift=live.listShifts()[0];
  const {account}=signup(db,content,{username:"service_art",displayName:"Lucia",email:"studio@test.invalid",password:randomUUID()+"A9!"});
  const r=db.prepare("SELECT id,region_id FROM restaurants WHERE id=(SELECT restaurant_id FROM service_shifts WHERE id=?)").get(shift.id);
  db.prepare("INSERT INTO employments(id,character_id,restaurant_id,region_id,role_id,hired_at) VALUES(?,?,?,?,?,?)").run(randomUUID(),account.characterId,r.id,r.region_id,"server",Date.now());
  const item={itemId:"server-click-pen",slotId:"server-order",roleId:"server"};
  purchaseInventoryItem(db,content,account,{...item,quantity:1});
  equipInventoryItem(db,content,account,item);
  const {snapshot}=live.join(account,shift.id,{kind:"employee",roleId:"server"});
  fs.mkdirSync("run/models",{recursive:true});
  fs.writeFileSync("run/models/live-fixture.json",JSON.stringify(snapshot));
  console.log("Test shift",snapshot.layout.width,snapshot.layout.height,snapshot.layout.objects.length,snapshot.presences.length);
}finally{db.close();}
