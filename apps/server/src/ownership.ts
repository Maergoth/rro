import type {Database,RoleEquipmentDefinition} from "./types.js";

// Keep item and icon IDs stable across the transition from a seventh duty
// to authority granted by restaurants.owner_character_id.
const slots:Record<string,string>={
  "owner-portfolio":"manager-reference", "owner-tech":"manager-operations",
  "owner-attire":"manager-attire", "owner-accessory":"manager-kit"
};
function jobTags(values:string[]){
  return [...new Set(values.map(id=>id==="owner"?"manager":id))];
}
export function mapLegacyGear(item:RoleEquipmentDefinition){
  item.allowedRoleIds=jobTags(item.allowedRoleIds);
  if(item.preferredRoleIds)item.preferredRoleIds=jobTags(item.preferredRoleIds);
  item.equipSlots=[...new Set(item.equipSlots.map(id=>slots[id]??id))];
  item.tags=jobTags(item.tags);
  if(item.edition?.roleId==="owner")item.edition.roleId="manager";
  if(item.roleStats?.owner){
    item.roleStats.manager??=item.roleStats.owner;
    delete item.roleStats.owner;
  }
}

// Called in the startup transaction. Never derive title from a job, change a
// restaurant, or touch its financing. Buying a property used to overwrite
// active_role_id even for a character who trained in a different profession.
export function migrateOwnerRole(db:Database){
  if(!db.prepare("INSERT OR IGNORE INTO application_meta VALUES('ownership_as_title','1')").run().changes)return;
  db.exec(`
    UPDATE characters SET active_role_id=COALESCE(
      (SELECT role_id FROM style_profiles WHERE character_id=characters.id AND role_id<>'owner'),
      (SELECT role_id FROM employments WHERE character_id=characters.id AND status='active' AND role_id<>'owner'),
      (SELECT role_id FROM role_progress WHERE character_id=characters.id AND role_id<>'owner' AND xp>0 ORDER BY xp DESC,role_id LIMIT 1),
      'manager') WHERE active_role_id='owner';
    UPDATE style_profiles SET role_id='manager' WHERE role_id='owner';
    INSERT INTO role_progress(character_id,role_id,xp,level,tasks_completed,failures_recovered)
      SELECT character_id,'manager',xp,level,tasks_completed,failures_recovered FROM role_progress WHERE role_id='owner'
      ON CONFLICT(character_id,role_id) DO UPDATE SET
        xp=xp+excluded.xp,level=MAX(level,excluded.level,MIN(50,1+CAST((xp+excluded.xp)/500 AS INTEGER))),
        tasks_completed=tasks_completed+excluded.tasks_completed,failures_recovered=failures_recovered+excluded.failures_recovered;
    DELETE FROM role_progress WHERE role_id='owner';
  `);
  // Preserve starting ranks. Return earned points to the analogous tree
  // unspent so the player can choose its new perks. Keep existing Manager ranks.
  for(const [old,branch] of Object.entries({fundamentals:"fundamentals",hospitality:"people",capital:"compliance",expansion:"flow"})){
    db.prepare(`INSERT INTO action_progress(character_id,node,xp,spent)
      SELECT character_id,?,xp,0 FROM action_progress WHERE node=?
      ON CONFLICT(character_id,node) DO UPDATE SET xp=xp+excluded.xp`).run("manager/"+branch,"owner/"+old);
    const was="owner-"+(old==="fundamentals"?"fundamental":old)+"-";
    const now="manager-"+(branch==="fundamentals"?"fundamental":branch)+"-";
    db.prepare(`INSERT INTO skill_unlocks(character_id,role_id,skill_id,unlocked_at,ranks)
      SELECT character_id,'manager',replace(skill_id,?,?),unlocked_at,ranks FROM skill_unlocks
      WHERE role_id='owner' AND skill_id LIKE ?
      ON CONFLICT(character_id,skill_id) DO UPDATE SET ranks=MIN(3,ranks+excluded.ranks)`).run(was,now,was+"%");
  }
  db.exec(`
    DELETE FROM skill_unlocks WHERE role_id='owner';
    DELETE FROM action_progress WHERE node LIKE 'owner/%';
    DELETE FROM action_perks WHERE perk LIKE 'owner-%' OR perk IN ('staff-fund','bulk-order');
    UPDATE crew_members SET duty='auto',ready_until=0 WHERE duty='owner';
    UPDATE employments SET role_id='manager' WHERE role_id='owner';
    UPDATE employment_applications SET status='declined' WHERE role_id='owner' AND status='pending';
    UPDATE shift_loot SET role_id='manager' WHERE role_id='owner' AND state IN ('earned','open');
    UPDATE queued_gear SET role_id='manager' WHERE role_id='owner';
    UPDATE shift_presences SET role_id=(SELECT active_role_id FROM characters WHERE id=character_id),
      duty_slot_id=NULL WHERE role_id='owner';
    UPDATE duty_slots SET cover_role=NULL WHERE cover_role='owner';
    DELETE FROM duty_slots WHERE role_id='owner';
    UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL
      WHERE owner_role_id='owner' AND state IN ('open','claimed');
  `);
  // A disputed slot leaves the old item in the character's inventory.
  for(const [old,slot] of Object.entries(slots))db.prepare(`UPDATE OR IGNORE character_role_loadouts
    SET role_id='manager',slot_id=? WHERE role_id='owner' AND slot_id=?`).run(slot,old);
  db.exec("DELETE FROM character_role_loadouts WHERE role_id='owner'");
}
