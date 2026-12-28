import assert from "node:assert/strict";
import {streetDiningRoom} from "../../dist/server/layout-service.js";

// Use the same room and host positions as the playable server layout.
export function streetRoom(db,content,region,cell){
  const {id}=db.prepare("SELECT restaurant_id id FROM district_sites WHERE region_id=? AND cell=?").get(region,cell);
  const room=streetDiningRoom(db,content,id);
  assert.ok(room.layout.objects.some(o=>o.definitionId.startsWith("host-stand")));
  return room;
}
