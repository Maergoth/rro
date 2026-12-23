// Unit fixtures for jobs before character setup. Integration tests also
// exercise the real invitation, housing and leave paths over HTTP.
import {manageCrew} from "../dist/server/crew.js";
export function meetCrew(db,reg,leaderId,visitor){
  const session=id=>db.prepare("SELECT id FROM sessions WHERE character_id=?").get(id).id;
  const meet=db.prepare(`INSERT INTO home_visitors(character_id,owner_id,session_id,visit_id,expires_at,x,y,yaw,display_name,appearance,map_width,map_height)
    SELECT id,?,?,id,?,1,1,0,name,'{}',18,16 FROM characters WHERE id=?`);
  for(const id of [leaderId,visitor])meet.run(leaderId,session(id),Date.now()+30_000,id);
  manageCrew(db,reg,leaderId,{action:"gather",open:true},session(leaderId));
  const group=manageCrew(db,reg,visitor,{action:"join",leaderId},session(visitor));
  db.prepare("DELETE FROM home_visitors WHERE owner_id=?").run(leaderId);
  return group;
}
