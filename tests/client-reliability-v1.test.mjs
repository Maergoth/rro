import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

test("client bindings preserve each rendered item and movement sends an explicit stop", () => {
  const taskPanel = read("apps/client-godot/scripts/task_panel.gd");
  const builder = read("apps/client-godot/scripts/builder_palette.gd");
  const main = read("apps/client-godot/scripts/main.gd");
  const floor = read("apps/client-godot/scripts/restaurant_floor.gd");
  assert.match(taskPanel, /select_task\.bind\(task\.duplicate\(true\)\)/);
  assert.doesNotMatch(taskPanel, /pressed\.connect\(func\(\) -> void: select_task\(task\)\)/);
  assert.match(builder, /select_catalog\.bind\("object", item_id/);
  const career = read("apps/client-godot/scripts/career_view.gd");
  assert.match(career, /choose\.bind\(r\)/);
  assert.match(career, /globe\.region_selected\.connect\(choose\)/);
  assert.match(career, /if first_home:game\.set_home_region\(market\.id\)/);
  assert.match(career, /else:toggle\(\)/);
  assert.match(career, /district_explorer\.gd"\)\.new\(\)/);
  assert.match(career, /board\.setup\(self,market\)/);
  assert.match(main, /career_view\.setup\(self,"home_region" if first_home else "work"\)/);
  const district = read("apps/client-godot/scripts/district_explorer.gd");
  assert.match(district, /"\/v1\/regions\/%s\/restaurants"%region\.id/);
  assert.match(district, /places\[cell\]=house/);
  assert.match(district, /town\.picked\.connect\(select_site\)/);
  assert.match(district, /venue=places\.get\(current,/);
  assert.match(district, /for worker in venue\.staff/);
  assert.match(district, /elif venue\.serving and venue\.get\("liveShift"\):/);
  assert.match(district, /"\/v1\/restaurants\/%s\/visit"%venue\.id/);
  assert.match(district, /game\.join_shift\.bind\(venue\.liveShift\.id,"guest",""\)/);
  assert.match(district, /choose_role\.bind\(id\)/);
  assert.match(district, /"\/v1\/restaurants\/%s\/apply"%venue\.id,\{"roleId":role\}/);
  assert.match(district, /property_market\.choose_location\(region,current\)/);
  assert.match(main, /Become an owner/);
  assert.match(career, /game\.navigate_to\.bind\(game\.show_found_restaurant\)/);
  const market = read("apps/client-godot/scripts/property_market.gd");
  assert.match(market, /area\.bind\(AREAS\[i\]\)/);
  assert.match(market, /choose\.bind\(row\)/);
  assert.match(market, /buy\.disabled=not consent\.button_pressed/);
  assert.match(floor, /movement_input\.emit\(Vector2\.ZERO\)/);
  assert.match(floor, /direction != last_sent_direction/);
});

test("a live queue update cannot start an activity or replace the player's selected ticket", () => {
  const main = read("apps/client-godot/scripts/main.gd");
  const panel = read("apps/client-godot/scripts/task_panel.gd");
  const round = read("apps/client-godot/scripts/activity_round.gd");
  const refresh = panel.slice(panel.indexOf("func set_state("), panel.indexOf("func priority("));
  assert.match(refresh, /if not selected_task\.is_empty\(\):/);
  assert.doesNotMatch(refresh, /request_claim|activity_started|select_task\(tasks\[/);
  assert.match(panel, /begin\.pressed\.connect\(activity_started\.emit\.bind\(task\)\)/);
  assert.match(panel, /not visual and key==KEY_SPACE/);
  assert.match(main, /current_task_panel\.visual=true/);
  assert.match(main, /activity_started\.connect\(begin_activity\)/);
  assert.match(main, /if is_instance_valid\(activity_window\):activity_window\.snapshot/);
  assert.match(round, /if task\.id!=task_id:continue/);
  assert.match(round, /var request:=\{"taskId":task_id,"visual":true\}[\s\S]*"task\.claim",game\.current_shift_id,request/);
  assert.match(round, /"task\.action"[\s\S]*"taskId":task_id,"phase":phase,"inputs":inputs/);
  assert.match(round, /"task\.release".*"taskId":task_id/);
});

test("packaged local server remains loopback-only", () => {
  const config = JSON.parse(read("config/server.v1.json"));
  assert.equal(config.host, "127.0.0.1");
});
