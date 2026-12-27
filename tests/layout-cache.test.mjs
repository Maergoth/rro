import test from "node:test";
import assert from "node:assert/strict";
import {DatabaseSync} from "node:sqlite";
import {mkdtempSync,rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {createDatabase} from "../dist/server/database.js";
import {loadContent} from "../dist/server/content.js";
import {getFurnitureEffects,getLayout} from "../dist/server/layout-service.js";

const registry=loadContent();
const id="rr-harbor-light";
function fixture(t){
  const dir=mkdtempSync(join(tmpdir(),"rro-frames-"));
  const file=join(dir,"town.db");
  const db=createDatabase(file,registry),fresh=new DatabaseSync(file);
  fresh.function("ownership_time_ms",()=>Date.now());
  t.after(()=>{fresh.close();db.close();rmSync(dir,{recursive:true,force:true});});
  const read=()=>getLayout(db,registry,id,false);
  read(); // Resolve included legacy terminals before comparing full frames.
  // A separate connection always inside a transaction on first access
  // cannot install the temporary revision triggers, so every read is cold.
  function match(stage){
    const actual=read();
    fresh.exec("BEGIN");
    try{
      const expected=getLayout(fresh,registry,id,false);
      assert.deepEqual(actual,expected,stage);
      assert.ok(JSON.stringify(actual)===JSON.stringify(expected),stage+" wire order");
      assert.deepEqual(actual.furnitureEffects,getFurnitureEffects(db,registry,id));
    } finally {fresh.exec("ROLLBACK");}
    return actual;
  }
  return {db,fresh,read,match};
}

test("live fixtures stay isolated across repeats, edits, repairs and rolled-back revisions",t=>{
  const {db,fresh,read,match}=fixture(t);
  const first=match("original");
  const table=first.objects.find(o=>o.tabletop);
  const unit=plan=>plan.objects.find(o=>o.id===table.id);
  const x=table.x;
  table.x=-1;
  table.tabletop.sku="changed by a reader";
  first.objects.pop();
  first.furnitureEffects.serviceModifiers.seats=0;
  first.furnitureEffects.unknownDefinitionIds.push("test");
  first.restroom.sink.x=0;
  first.area.totalSqFt=0;
  const before=match("independent reader");
  assert.equal(unit(before).x,x);
  const move=db.prepare("UPDATE object_instances SET grid_x=?,rotation=90 WHERE id=?");
  db.exec("SAVEPOINT move");
  move.run(x+1,table.id);
  assert.equal(unit(read()).x,x+1);
  db.exec("ROLLBACK TO move");
  move.run(x+2,table.id);
  assert.equal(unit(read()).x,x+2);
  db.exec("ROLLBACK TO move; RELEASE move");
  assert.equal(unit(match("rolled back")).x,x);
  move.run(x+1,table.id);
  assert.equal(unit(match("moved")).x,x+1);
  const update=db.prepare("UPDATE object_instances SET wear=?,state=?,equipment_rank=? WHERE id=?");
  update.run(100,"broken",1,table.id);
  assert.equal(unit(match("broken")).wear,100);
  update.run(0,"operational",8,table.id);
  assert.equal(unit(match("repaired and upgraded")).rarity,"epic");
  assert.equal(unit(before).wear,0);
  assert.equal(unit(before).rank,1);
  const options=registry.supplies.find(item=>item.socket==="tabletop").variants;
  db.prepare("INSERT INTO object_fittings VALUES(?,'tabletop',?)").run(table.id,options[0].key);
  assert.equal(unit(match("new fitting")).tabletop.sku,options[0].key);
  db.prepare("UPDATE object_fittings SET sku=? WHERE object_id=?").run(options[1].key,table.id);
  assert.equal(unit(match("replaced fitting")).tabletop.sku,options[1].key);
  db.prepare("DELETE FROM object_fittings WHERE object_id=?").run(table.id);
  assert.equal(unit(match("removed fitting")).tabletop.sku,"");
  const outdoor=registry.supplies.find(item=>item.ground).variants[0].key;
  db.prepare("INSERT INTO lot_props VALUES('planter',?,?,1,1,0)").run(id,outdoor);
  match("outdoor ratings");
  db.prepare("DELETE FROM lot_props WHERE id='planter'").run();
  match("removed outdoor fixture");
  fresh.prepare("UPDATE object_instances SET wear=20 WHERE id=?").run(table.id);
  assert.equal(unit(match("external edit")).wear,20);
  db.prepare("UPDATE floor_cells SET room_tag='dining' WHERE restaurant_id=? AND room_tag='restroom'").run(id);
  assert.equal(match("floor tags").restroom,null);
  assert.ok(!("treasuryCents" in read()));
  assert.ok("treasuryCents" in getLayout(db,registry,id,true));
  db.prepare("UPDATE restaurants SET status='closed' WHERE id=?").run(id);
  assert.throws(read,/Restaurant not found/);
});

test("active slides, parking and departures remain live between fixture edits",t=>{
  const {db,match}=fixture(t);
  const original=match("before shift");
  const table=original.objects.find(o=>o.tabletop);
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES('shift',?,'open',1,2)").run(id);
  db.exec("INSERT INTO parties(id,service_shift_id,size,state,service_phase,created_at) VALUES('party','shift',4,'seated','drink',1)");
  db.prepare("INSERT INTO party_table_slides VALUES('party',?,?,?)").run(table.id,table.x+1,table.y);
  db.prepare("INSERT INTO parking_reservations VALUES(?,0,'driver:private-id')").run(id);
  const during=match("slide and reservation");
  assert.equal(during.tableSlides[0].x,table.x+1);
  assert.equal(during.parking[0].vehicle,"driver0");
  assert.equal(original.tableSlides.length,0);
  db.exec("UPDATE parties SET departed_at=2 WHERE id='party'; DELETE FROM parking_reservations");
  const after=match("departure");
  assert.equal(after.tableSlides.length,0);
  assert.equal(after.parking[0].vehicle,"");
  assert.equal(during.tableSlides.length,1);
});
