import {migrateOwnerRole} from "./ownership.js";
import {migrateFreshness} from "./freshness.js";
import {syncSites} from "./opponents.js";
import {installHouseStock} from "./house-upkeep.js";
import {migrateEditionIds,migratePersonalGear} from "./work-gear.js";
import {migrateStyles} from "./style-shop.js";
import {migrateVehicleTerms} from "./vehicle-terms.js";
import {RESTED_XP_LIMIT} from "./rested-xp.js";
import {worldDate} from "./calendar.js";
import { randomUUID } from "node:crypto";
import { mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { DatabaseSync } from "node:sqlite";
import type { ContentRegistry } from "./content.js";
import type { Database } from "./types.js";

export const STARTER_SKILL_POINTS = 1;
export const STARTER_STAT_POINTS = 5;

const CHARACTER_COLUMNS = `
  id TEXT PRIMARY KEY,
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  level INTEGER NOT NULL DEFAULT 1,
  xp INTEGER NOT NULL DEFAULT 0,
  cash_cents INTEGER NOT NULL DEFAULT 500000,
  reputation INTEGER NOT NULL DEFAULT 50,
  skill_points INTEGER NOT NULL DEFAULT ${STARTER_SKILL_POINTS},
  home_country_id TEXT NOT NULL DEFAULT 'us',
  home_region_id TEXT,
  active_role_id TEXT NOT NULL DEFAULT 'host-busser',
  outfit TEXT NOT NULL DEFAULT 'classic',
  primary_color TEXT NOT NULL DEFAULT '#2f684f',
  secondary_color TEXT NOT NULL DEFAULT '#d6a84b',
  skin_tone TEXT NOT NULL DEFAULT '#b9825c',
  hair_style TEXT NOT NULL DEFAULT 'short',
  hair_color TEXT NOT NULL DEFAULT '#30231d',
  created_at INTEGER NOT NULL,
  creator_json TEXT`;

const LOOT_SCHEMA=`
CREATE TABLE IF NOT EXISTS shift_loot (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  hour INTEGER NOT NULL DEFAULT 0 CHECK(hour>=0),
  offer_id TEXT UNIQUE,
  item_id TEXT,
  price_cents INTEGER,
  discount_percent INTEGER,
  details_json TEXT NOT NULL DEFAULT '{}',
  state TEXT NOT NULL DEFAULT 'earned' CHECK(state IN ('earned','open','bought','passed','expired')),
  PRIMARY KEY(shift_id,character_id,hour)
);
CREATE INDEX IF NOT EXISTS open_loot_by_worker ON shift_loot(character_id) WHERE state='open';`;

const RESTED_SCHEMA=`
CREATE TABLE IF NOT EXISTS rested_xp (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  remaining INTEGER NOT NULL CHECK(remaining BETWEEN 0 AND ${RESTED_XP_LIMIT})
);`;

const TIPS_SCHEMA=`
CREATE TABLE IF NOT EXISTS server_tips (
  party_id TEXT PRIMARY KEY REFERENCES parties(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  check_cents INTEGER NOT NULL CHECK(check_cents>=0),
  percent INTEGER NOT NULL CHECK(percent BETWEEN 0 AND 30),
  tip_cents INTEGER NOT NULL CHECK(tip_cents>=0),
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS server_tips_by_worker ON server_tips(shift_id,character_id);`;

const SCHEMA = `
PRAGMA foreign_keys = ON;
PRAGMA busy_timeout = 5000;

CREATE TABLE IF NOT EXISTS application_meta (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS accounts (
  id TEXT PRIMARY KEY,
  username TEXT NOT NULL UNIQUE COLLATE NOCASE,
  email TEXT NOT NULL UNIQUE COLLATE NOCASE,
  password_salt TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS sessions (
  id TEXT PRIMARY KEY,
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  character_id TEXT REFERENCES characters(id) ON DELETE CASCADE,
  token_hash TEXT NOT NULL UNIQUE,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  last_seen_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS characters (${CHARACTER_COLUMNS});

CREATE TABLE IF NOT EXISTS careers (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  period INTEGER NOT NULL,
  broke_months INTEGER NOT NULL DEFAULT 0,
  owner_defaults INTEGER NOT NULL DEFAULT 0,
  generation INTEGER NOT NULL DEFAULT 1,
  notice TEXT NOT NULL DEFAULT ''
);
CREATE TABLE IF NOT EXISTS action_progress (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  node TEXT NOT NULL, xp INTEGER NOT NULL DEFAULT 0, spent INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY(character_id,node)
);
CREATE TABLE IF NOT EXISTS action_perks (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  perk TEXT NOT NULL, ranks INTEGER NOT NULL,
  PRIMARY KEY(character_id,perk)
);
CREATE TABLE IF NOT EXISTS perk_uses (
  task_id TEXT PRIMARY KEY REFERENCES service_tasks(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id),
  character_id TEXT NOT NULL REFERENCES characters(id),
  perk TEXT NOT NULL,
  settled INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS ability_limits ON perk_uses(shift_id,character_id,perk);
CREATE TABLE IF NOT EXISTS drink_orders (
  party_id TEXT PRIMARY KEY REFERENCES parties(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id),
  character_id TEXT NOT NULL REFERENCES characters(id),
  perk TEXT NOT NULL, served INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS drink_limits ON drink_orders(shift_id,character_id,perk);
CREATE TABLE IF NOT EXISTS starting_builds (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS starting_car_offers (
  character_id TEXT PRIMARY KEY REFERENCES starting_builds(character_id) ON DELETE CASCADE,
  sku TEXT,
  price_cents INTEGER
);
CREATE TABLE IF NOT EXISTS starting_car_terms (
  character_id TEXT PRIMARY KEY REFERENCES starting_car_offers(character_id) ON DELETE CASCADE,
  seed TEXT NOT NULL,
  balance_cents INTEGER NOT NULL,
  monthly_cents INTEGER,
  age_years INTEGER
);
CREATE TABLE IF NOT EXISTS style_profiles (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  pending INTEGER NOT NULL DEFAULT 1
);
CREATE TABLE IF NOT EXISTS personal_statements (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  generation INTEGER NOT NULL,
  period INTEGER NOT NULL,
  billed_cents INTEGER NOT NULL,
  paid_cents INTEGER NOT NULL,
  closing_cents INTEGER NOT NULL,
  items_json TEXT NOT NULL,
  PRIMARY KEY(character_id,generation,period)
);
CREATE TABLE IF NOT EXISTS personal_ownership (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  source TEXT NOT NULL CHECK(source IN ('style','gear','vehicle')),
  item_id TEXT NOT NULL,
  occurred_at INTEGER NOT NULL,
  delta INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS owned_by_worker ON personal_ownership(character_id,source,item_id,occurred_at);
CREATE TABLE IF NOT EXISTS style_items (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  item_id TEXT NOT NULL,
  price_cents INTEGER NOT NULL,
  slot TEXT,
  x INTEGER,
  y INTEGER,
  PRIMARY KEY(character_id,item_id),
  UNIQUE(character_id,slot),
  CHECK ((slot IS NULL AND x IS NULL AND y IS NULL) OR (slot IS NOT NULL AND x IS NOT NULL AND y IS NOT NULL))
);
CREATE TABLE IF NOT EXISTS career_paths (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  choice TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS crews (
  leader_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  invite TEXT NOT NULL UNIQUE
);
CREATE TABLE IF NOT EXISTS crew_members (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  leader_id TEXT NOT NULL REFERENCES crews(leader_id) ON DELETE CASCADE,
  duty TEXT NOT NULL,
  ready_until INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS crew_roster ON crew_members(leader_id);
CREATE TABLE IF NOT EXISTS opening_weeks (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  days INTEGER NOT NULL CHECK(days BETWEEN 0 AND 127)
);
CREATE TABLE IF NOT EXISTS opening_exceptions (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  day INTEGER NOT NULL, is_open INTEGER NOT NULL CHECK(is_open IN (0,1)),
  PRIMARY KEY(restaurant_id,day)
);
CREATE TABLE IF NOT EXISTS operating_days (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  day INTEGER NOT NULL, source TEXT NOT NULL, covers INTEGER NOT NULL,
  revenue INTEGER NOT NULL, expenses INTEGER NOT NULL, passive INTEGER NOT NULL,
  PRIMARY KEY(restaurant_id,day)
);
CREATE TABLE IF NOT EXISTS career_statements (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  generation INTEGER NOT NULL,
  period INTEGER NOT NULL,
  house_id TEXT,
  closing_cents INTEGER NOT NULL,
  interest_cents INTEGER NOT NULL,
  broke_months INTEGER NOT NULL,
  PRIMARY KEY(character_id,generation,period)
);

CREATE TABLE IF NOT EXISTS character_attributes (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  attribute_id TEXT NOT NULL,
  value INTEGER NOT NULL,
  potential INTEGER NOT NULL DEFAULT 100,
  PRIMARY KEY(character_id, attribute_id)
);

CREATE TABLE IF NOT EXISTS role_progress (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  level INTEGER NOT NULL DEFAULT 1,
  xp INTEGER NOT NULL DEFAULT 0,
  tasks_completed INTEGER NOT NULL DEFAULT 0,
  failures_recovered INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY(character_id, role_id)
);

CREATE TABLE IF NOT EXISTS skill_unlocks (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  skill_id TEXT NOT NULL,
  unlocked_at INTEGER NOT NULL,
  ranks INTEGER NOT NULL DEFAULT 1 CHECK (ranks BETWEEN 1 AND 3),
  PRIMARY KEY(character_id, skill_id)
);

CREATE TABLE IF NOT EXISTS character_inventory (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  item_id TEXT NOT NULL,
  quantity INTEGER NOT NULL CHECK(quantity BETWEEN 1 AND 999),
  acquired_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY(character_id, item_id)
);

CREATE TABLE IF NOT EXISTS character_role_loadouts (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  slot_id TEXT NOT NULL,
  item_id TEXT NOT NULL,
  equipped_at INTEGER NOT NULL,
  PRIMARY KEY(character_id, role_id, slot_id),
  UNIQUE(character_id, role_id, item_id),
  FOREIGN KEY(character_id, item_id) REFERENCES character_inventory(character_id, item_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS queued_gear (
  id INTEGER PRIMARY KEY,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  item_id TEXT NOT NULL,
  quantity INTEGER NOT NULL CHECK(quantity > 0)
);
CREATE INDEX IF NOT EXISTS queued_gear_role_idx ON queued_gear(character_id, role_id, id);

CREATE TABLE IF NOT EXISTS character_inventory_events (
  id TEXT PRIMARY KEY,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  item_id TEXT NOT NULL,
  role_id TEXT NOT NULL,
  action TEXT NOT NULL,
  quantity_delta INTEGER NOT NULL,
  cash_delta_cents INTEGER NOT NULL DEFAULT 0,
  metadata_json TEXT NOT NULL DEFAULT '{}',
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS countries (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  code TEXT NOT NULL,
  flag TEXT NOT NULL,
  map_x REAL NOT NULL,
  map_y REAL NOT NULL
);

CREATE TABLE IF NOT EXISTS regions (
  id TEXT PRIMARY KEY,
  country_id TEXT NOT NULL REFERENCES countries(id),
  name TEXT NOT NULL,
  capacity INTEGER NOT NULL,
  demand INTEGER NOT NULL,
  cost_index INTEGER NOT NULL,
  resources_json TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS restaurants (
  id TEXT PRIMARY KEY,
  region_id TEXT NOT NULL REFERENCES regions(id),
  owner_character_id TEXT REFERENCES characters(id),
  name TEXT NOT NULL,
  concept TEXT NOT NULL,
  style TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'active',
  rating REAL NOT NULL DEFAULT 3.8,
  sanitation INTEGER NOT NULL DEFAULT 88,
  friend_bonus_bp INTEGER NOT NULL DEFAULT 0,
  inspection_warning_until INTEGER NOT NULL DEFAULT 0,
  treasury_cents INTEGER NOT NULL DEFAULT 1200000,
  build_width INTEGER NOT NULL DEFAULT 24,
  build_height INTEGER NOT NULL DEFAULT 16,
  generation INTEGER NOT NULL DEFAULT 1,
  is_npc INTEGER NOT NULL DEFAULT 1,
  npc_staff INTEGER NOT NULL DEFAULT 1 CHECK(npc_staff IN (0,1)),
  opened_at INTEGER NOT NULL,
  closed_at INTEGER
);

CREATE TABLE IF NOT EXISTS restaurant_supplies (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  sku TEXT NOT NULL,
  bay TEXT,
  PRIMARY KEY (restaurant_id, sku),
  UNIQUE (restaurant_id, bay)
);

CREATE TABLE IF NOT EXISTS supply_shipments (
  restaurant_id TEXT NOT NULL,
  sku TEXT NOT NULL,
  arrives_at INTEGER NOT NULL,
  PRIMARY KEY (restaurant_id,sku),
  FOREIGN KEY (restaurant_id,sku) REFERENCES restaurant_supplies(restaurant_id,sku) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS restaurant_plots (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  site_json TEXT NOT NULL,
  debt_cents INTEGER NOT NULL DEFAULT 0 CHECK(debt_cents>=0)
);
CREATE TABLE IF NOT EXISTS lot_props (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  sku TEXT NOT NULL,
  x REAL NOT NULL, z REAL NOT NULL, rotation INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS lot_props_by_site ON lot_props(restaurant_id);
CREATE TABLE IF NOT EXISTS parking_mounts (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  bay_index INTEGER NOT NULL CHECK(bay_index >= 0),
  slot TEXT NOT NULL CHECK(slot IN ('space','front','side')),
  sku TEXT NOT NULL,
  PRIMARY KEY(restaurant_id,bay_index,slot)
);

CREATE TABLE IF NOT EXISTS parking_reservations (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  bay_index INTEGER NOT NULL,
  occupant TEXT NOT NULL,
  PRIMARY KEY(restaurant_id,bay_index),
  UNIQUE(restaurant_id,occupant)
);
-- Migrate existing restaurant vehicles once, including those out on delivery.
INSERT OR IGNORE INTO parking_reservations
  SELECT restaurant_id, CASE bay WHEN 'fleet' THEN 0 ELSE 1 END, bay
  FROM restaurant_supplies WHERE bay IN ('display','fleet');

CREATE TABLE IF NOT EXISTS section_connections (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  x INTEGER NOT NULL, y INTEGER NOT NULL, edge TEXT NOT NULL CHECK(edge IN ('south','east')),
  nx INTEGER NOT NULL, ny INTEGER NOT NULL,
  PRIMARY KEY(restaurant_id,x,y,edge)
);

CREATE TABLE IF NOT EXISTS personal_vehicles (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  sku TEXT NOT NULL,
  selected INTEGER NOT NULL DEFAULT 0,
  parked_at TEXT REFERENCES restaurants(id) ON DELETE SET NULL,
  monthly_cents INTEGER CHECK(monthly_cents>=0),
  PRIMARY KEY(character_id,sku)
);
CREATE UNIQUE INDEX IF NOT EXISTS one_commuter ON personal_vehicles(character_id) WHERE selected=1;
CREATE TABLE IF NOT EXISTS personal_trips (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  vehicle TEXT NOT NULL, route TEXT NOT NULL, returns_at INTEGER NOT NULL,
  payout_cents INTEGER NOT NULL, merchant_cents INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS restaurant_dispatch (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  vehicle TEXT, route TEXT, returns_at INTEGER, payout_cents INTEGER,
  clean_after INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS floor_cells (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  grid_x INTEGER NOT NULL,
  grid_y INTEGER NOT NULL,
  surface_id TEXT NOT NULL,
  room_tag TEXT NOT NULL DEFAULT 'dining',
  walkable INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY(restaurant_id, grid_x, grid_y)
);

CREATE TABLE IF NOT EXISTS wall_edges (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  grid_x INTEGER NOT NULL,
  grid_y INTEGER NOT NULL,
  edge TEXT NOT NULL,
  wall_style_id TEXT NOT NULL,
  opening_type TEXT NOT NULL DEFAULT 'solid',
  rotation INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  UNIQUE(restaurant_id, grid_x, grid_y, edge)
);

CREATE TABLE IF NOT EXISTS object_instances (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  definition_id TEXT NOT NULL,
  grid_x INTEGER NOT NULL,
  grid_y INTEGER NOT NULL,
  rotation INTEGER NOT NULL DEFAULT 0,
  state TEXT NOT NULL DEFAULT 'operational',
  wear INTEGER NOT NULL DEFAULT 0,
  primary_color TEXT,
  secondary_color TEXT,
  placed_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS object_fittings (
  object_id TEXT NOT NULL REFERENCES object_instances(id) ON DELETE CASCADE,
  slot TEXT NOT NULL,
  sku TEXT NOT NULL,
  PRIMARY KEY(object_id,slot)
);

CREATE TABLE IF NOT EXISTS service_shifts (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  opened_by_character_id TEXT REFERENCES characters(id),
  state TEXT NOT NULL,
  service_mode TEXT NOT NULL DEFAULT 'open',
  seating_limit INTEGER NOT NULL DEFAULT 8 CHECK (seating_limit IN (0,3,8)),
  last_seating_minutes INTEGER NOT NULL DEFAULT 0 CHECK(last_seating_minutes IN (0,2,5)),
  manual_close INTEGER NOT NULL DEFAULT 0 CHECK(manual_close IN (0,1)),
  door_locked INTEGER NOT NULL DEFAULT 0 CHECK(door_locked IN (0,1)),
  opened_at INTEGER NOT NULL,
  closes_at INTEGER NOT NULL,
  closed_at INTEGER,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS restaurant_wages (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  cents INTEGER NOT NULL CHECK(cents BETWEEN 1000 AND 7500),
  PRIMARY KEY(restaurant_id,role_id)
);

CREATE TABLE IF NOT EXISTS egg_timers (
  shift_id TEXT PRIMARY KEY REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  grip TEXT NOT NULL,
  started_at INTEGER NOT NULL,
  due_at INTEGER
);

CREATE TABLE IF NOT EXISTS training_months (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  period INTEGER NOT NULL,
  shift_id TEXT NOT NULL UNIQUE,
  declared_by TEXT NOT NULL,
  declared_at INTEGER NOT NULL,
  PRIMARY KEY(restaurant_id,period)
);

CREATE TABLE IF NOT EXISTS shift_commutes (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  started_at INTEGER NOT NULL,
  percent INTEGER NOT NULL CHECK(percent BETWEEN 0 AND 20),
  remainder INTEGER NOT NULL DEFAULT 0 CHECK(remainder BETWEEN 0 AND 99),
  PRIMARY KEY(shift_id,character_id)
);

${LOOT_SCHEMA}
CREATE TABLE IF NOT EXISTS shift_work (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  worked_ms INTEGER NOT NULL DEFAULT 0,
  wage_cents INTEGER NOT NULL DEFAULT 0,
  regular_units INTEGER NOT NULL DEFAULT 0,
  closing_units INTEGER NOT NULL DEFAULT 0,
  pending_ms INTEGER NOT NULL DEFAULT 0,
  pending_tips INTEGER NOT NULL DEFAULT 0,
  last_pay_json TEXT,
  owner_ms INTEGER NOT NULL DEFAULT 0,
  step_count INTEGER NOT NULL DEFAULT 0,
  points INTEGER NOT NULL DEFAULT 0,
  server_steps INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY(shift_id,character_id)
);

${TIPS_SCHEMA}

CREATE TABLE IF NOT EXISTS world_shop_days (
  day INTEGER PRIMARY KEY,
  item_id TEXT NOT NULL,
  price_cents INTEGER NOT NULL CHECK(price_cents>0),
  stock_limit INTEGER NOT NULL CHECK(stock_limit>0)
);
CREATE TABLE IF NOT EXISTS world_shop_purchases (
  day INTEGER NOT NULL REFERENCES world_shop_days(day),
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  purchased_at INTEGER NOT NULL,
  PRIMARY KEY(day,account_id)
);

CREATE TABLE IF NOT EXISTS world_bids (
  day INTEGER NOT NULL REFERENCES world_shop_days(day),
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  generation INTEGER NOT NULL,
  bid INTEGER NOT NULL CHECK(bid>0),
  placed_at INTEGER NOT NULL,
  result TEXT NOT NULL DEFAULT 'pending' CHECK(result IN ('pending','won','outbid','unfunded','unavailable')),
  PRIMARY KEY(day,account_id)
);
CREATE INDEX IF NOT EXISTS world_bids_pending ON world_bids(day,bid DESC,placed_at) WHERE result='pending';
CREATE INDEX IF NOT EXISTS world_bids_history ON world_bids(account_id,day DESC);

CREATE TABLE IF NOT EXISTS station_soil (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  station TEXT NOT NULL,
  label TEXT NOT NULL,
  uses INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (restaurant_id,station)
);
CREATE TABLE IF NOT EXISTS sanitation_visits (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  hour INTEGER NOT NULL,
  due_at INTEGER,
  visited_at INTEGER,
  result_json TEXT,
  PRIMARY KEY (shift_id,hour)
);
CREATE TABLE IF NOT EXISTS shift_trash_cans (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  can TEXT NOT NULL CHECK(can IN ('sink','prep','pass')),
  count INTEGER NOT NULL CHECK(count>=0),
  PRIMARY KEY(shift_id,can)
);
CREATE TABLE IF NOT EXISTS shift_cleanup (
  shift_id TEXT PRIMARY KEY REFERENCES service_shifts(id) ON DELETE CASCADE,
  covers INTEGER NOT NULL DEFAULT 0,
  dishes INTEGER NOT NULL DEFAULT 0,
  pans INTEGER NOT NULL DEFAULT 0,
  trash INTEGER NOT NULL DEFAULT 0,
  spills INTEGER NOT NULL DEFAULT 0,
  maintenance INTEGER NOT NULL DEFAULT 0,
  labor_ms INTEGER NOT NULL DEFAULT 0,
  last_out INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS district_sites (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  region_id TEXT NOT NULL REFERENCES regions(id),
  cell INTEGER NOT NULL CHECK(cell>=0),
  UNIQUE(region_id,cell)
);
CREATE TRIGGER IF NOT EXISTS release_district_cell AFTER UPDATE OF status ON restaurants
WHEN NEW.status <> 'active' BEGIN DELETE FROM district_sites WHERE restaurant_id=NEW.id; END;
CREATE TABLE IF NOT EXISTS rival_attempts (
  shift_id TEXT PRIMARY KEY REFERENCES service_shifts(id) ON DELETE CASCADE,
  house_id TEXT NOT NULL REFERENCES restaurants(id),
  rival_id TEXT NOT NULL REFERENCES restaurants(id),
  threshold INTEGER NOT NULL,
  needed INTEGER NOT NULL,
  won INTEGER CHECK (won IN (0,1))
);
CREATE UNIQUE INDEX IF NOT EXISTS rival_first_win ON rival_attempts(house_id,rival_id) WHERE won=1;
CREATE INDEX IF NOT EXISTS rival_history ON rival_attempts(house_id);

CREATE TABLE IF NOT EXISTS employment_applications (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'pending',
  submitted_at INTEGER NOT NULL,
  decided_at INTEGER,
  UNIQUE(restaurant_id, character_id, role_id)
);

CREATE TABLE IF NOT EXISTS employments (
  id TEXT PRIMARY KEY,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  region_id TEXT NOT NULL,
  role_id TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'active',
  hired_at INTEGER NOT NULL,
  quit_at INTEGER,
  UNIQUE(character_id, restaurant_id)
);

CREATE TABLE IF NOT EXISTS npc_job_reviews (
  employment_id TEXT NOT NULL REFERENCES employments(id) ON DELETE CASCADE,
  task_id TEXT NOT NULL PRIMARY KEY,
  xp INTEGER NOT NULL,
  quality INTEGER NOT NULL,
  finished_at INTEGER NOT NULL,
  promoted INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS npc_job_recent ON npc_job_reviews(employment_id,finished_at DESC);

CREATE TABLE IF NOT EXISTS opening_line (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  id TEXT PRIMARY KEY,
  size INTEGER NOT NULL,
  arrived_at INTEGER NOT NULL,
  admit_at INTEGER NOT NULL,
  admitted_at INTEGER,
  UNIQUE (shift_id,arrived_at)
);

CREATE TABLE IF NOT EXISTS duty_slots (
  id TEXT PRIMARY KEY,
  service_shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  slot_index INTEGER NOT NULL,
  hourly_cents INTEGER NOT NULL DEFAULT 0,
  label TEXT NOT NULL,
  occupant_character_id TEXT REFERENCES characters(id),
  staffing TEXT NOT NULL DEFAULT 'npc',
  handoff_state TEXT NOT NULL DEFAULT 'steady',
  workload INTEGER NOT NULL DEFAULT 50,
  joined_at INTEGER,
  updated_at INTEGER NOT NULL,
  UNIQUE(service_shift_id, role_id, slot_index)
);

CREATE TABLE IF NOT EXISTS floor_tools (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  worker TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  tool TEXT NOT NULL CHECK(tool IN ('mop','vacuum','broom')),
  PRIMARY KEY(shift_id,tool), UNIQUE(shift_id,worker)
);
CREATE TABLE IF NOT EXISTS shift_vitals (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  worker TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  body REAL NOT NULL, focus REAL NOT NULL, changed INTEGER NOT NULL,
  body_at INTEGER,
  physical_cost REAL NOT NULL, mental_cost REAL NOT NULL,
  PRIMARY KEY(shift_id,worker)
);
-- An exhausted character still needs a break after changing jobs or shifts.
-- Only the running countdown belongs to the current shift.
CREATE TABLE IF NOT EXISTS worker_recovery (
  worker TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  body REAL NOT NULL, focus REAL NOT NULL, depleted_at INTEGER NOT NULL,
  shift_id TEXT, spot TEXT CHECK(spot IN ('walkIn','dumpster')), ready_at INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS shift_hygiene (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  worker TEXT NOT NULL,
  soil INTEGER NOT NULL DEFAULT 0 CHECK(soil BETWEEN 0 AND 100),
  clean_at INTEGER NOT NULL, reason TEXT NOT NULL DEFAULT '',
  washing_until INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY(shift_id,worker)
);
CREATE TABLE IF NOT EXISTS exposed_orders (
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  course TEXT NOT NULL,
  soil INTEGER NOT NULL DEFAULT 100,
  PRIMARY KEY(party_id,course)
);

CREATE TABLE IF NOT EXISTS shift_presences (
  service_shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,
  role_id TEXT,
  duty_slot_id TEXT REFERENCES duty_slots(id),
  position_x REAL NOT NULL DEFAULT 2.5,
  position_y REAL NOT NULL DEFAULT 2.5,
  direction_x REAL NOT NULL DEFAULT 0,
  direction_y REAL NOT NULL DEFAULT 1,
  joined_at INTEGER NOT NULL,
  last_seen_at INTEGER NOT NULL,
  left_at INTEGER,
  PRIMARY KEY(service_shift_id, character_id)
);
CREATE TRIGGER IF NOT EXISTS interrupt_recovery AFTER UPDATE OF
  position_x,position_y,kind,left_at,joined_at ON shift_presences
WHEN NEW.left_at IS NOT NULL OR NEW.kind<>'employee' OR NEW.joined_at<>OLD.joined_at
  OR NEW.position_x<>OLD.position_x OR NEW.position_y<>OLD.position_y
BEGIN
  UPDATE worker_recovery SET spot=NULL,ready_at=0,shift_id=NULL
    WHERE worker=OLD.character_id AND shift_id=OLD.service_shift_id;
END;

CREATE TABLE IF NOT EXISTS character_mutes (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  target_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  CHECK(character_id <> target_id),
  PRIMARY KEY(character_id,target_id)
);

-- Each participant has a separate, bounded inbox. Traffic with someone
-- else must not evict the recipient's copy or reveal a global sequence.
CREATE TABLE IF NOT EXISTS shift_inbox (
  sequence INTEGER PRIMARY KEY,
  shift_id TEXT NOT NULL,
  character_id TEXT NOT NULL,
  message_id TEXT NOT NULL,
  sender TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  recipient TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  body TEXT NOT NULL CHECK(length(body) BETWEEN 1 AND 240),
  sent_at INTEGER NOT NULL,
  CHECK(character_id IN (sender,recipient) AND sender <> recipient),
  FOREIGN KEY(shift_id,character_id) REFERENCES shift_presences(service_shift_id,character_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS shift_inbox_owner ON shift_inbox(shift_id,character_id,sequence);
CREATE TRIGGER IF NOT EXISTS clear_messages_at_close AFTER UPDATE OF state ON service_shifts
WHEN NEW.state = 'closed'
BEGIN
  DELETE FROM shift_inbox WHERE shift_id=NEW.id;
  DELETE FROM command_log WHERE service_shift_id=NEW.id AND command_type IN ('social.dm','social.mute');
END;

CREATE TABLE IF NOT EXISTS parties (
  id TEXT PRIMARY KEY,
  service_shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  guest_character_id TEXT REFERENCES characters(id),
  party_kind TEXT NOT NULL DEFAULT 'npc',
  special_guest TEXT NOT NULL DEFAULT 'regular' CHECK(special_guest IN ('regular','critic','friend')),
  size INTEGER NOT NULL,
  state TEXT NOT NULL,
  service_phase TEXT NOT NULL,
  unbussed_covers INTEGER NOT NULL DEFAULT 0,
  served_soil INTEGER NOT NULL DEFAULT 0,
  table_label TEXT,
  satisfaction INTEGER NOT NULL DEFAULT 70,
  patience INTEGER NOT NULL DEFAULT 100,
  occasion TEXT,
  traits_json TEXT NOT NULL DEFAULT '[]',
  created_at INTEGER NOT NULL,
  departed_at INTEGER
);

CREATE INDEX IF NOT EXISTS market_visits ON parties(party_kind,created_at,service_shift_id);
CREATE INDEX IF NOT EXISTS active_visit_deadlines ON parties(service_shift_id,created_at)
  WHERE departed_at IS NULL AND state<>'walked-out';

CREATE TABLE IF NOT EXISTS host_rotation (
  turn INTEGER PRIMARY KEY,
  party_id TEXT NOT NULL UNIQUE REFERENCES parties(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  server_id TEXT,
  greeter_id TEXT,
  greeter_name TEXT
);
CREATE INDEX IF NOT EXISTS host_turns ON host_rotation(shift_id,turn);

CREATE TABLE IF NOT EXISTS market_estimates (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  region_id TEXT NOT NULL REFERENCES regions(id),
  wave_start INTEGER NOT NULL,
  covers INTEGER NOT NULL CHECK(covers>0)
);
CREATE INDEX IF NOT EXISTS market_estimates_wave ON market_estimates(region_id,wave_start);

CREATE TABLE IF NOT EXISTS party_tables (
  party_id TEXT PRIMARY KEY REFERENCES parties(id) ON DELETE CASCADE,
  object_id TEXT NOT NULL REFERENCES object_instances(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS party_table_object ON party_tables(object_id);
-- Only outstanding pieces live here. The clock starts when the plate
-- leaves the kitchen, and travels with it through a table, tub and wash.
CREATE TABLE IF NOT EXISTS shift_dishware (
  id INTEGER PRIMARY KEY,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  party_id TEXT,
  plated_at INTEGER NOT NULL,
  residue TEXT NOT NULL,
  location TEXT NOT NULL CHECK(location IN ('table','tub','pit')),
  worker TEXT,
  ticket TEXT
);
CREATE INDEX IF NOT EXISTS dishware_location ON shift_dishware(shift_id,location,party_id,plated_at);
CREATE INDEX IF NOT EXISTS dishware_batch ON shift_dishware(shift_id,ticket);
CREATE TABLE IF NOT EXISTS shift_bus_tubs (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  covers INTEGER NOT NULL CHECK (covers>0),
  PRIMARY KEY(shift_id,character_id,party_id)
);
-- Joined tables keep the original primary reservation for navigation and
-- include it at ordinal zero so one ordering drives every seat number.
CREATE TABLE IF NOT EXISTS party_group_tables (
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  ordinal INTEGER NOT NULL,
  object_id TEXT NOT NULL REFERENCES object_instances(id) ON DELETE CASCADE,
  table_label TEXT NOT NULL,
  seats INTEGER NOT NULL,
  PRIMARY KEY(party_id,ordinal),
  UNIQUE(party_id,object_id)
);
CREATE INDEX IF NOT EXISTS party_group_object ON party_group_tables(object_id);
-- Original construction coordinates never change. A departure restores
-- them immediately, even on walkout, closing or a restart.
CREATE TABLE IF NOT EXISTS party_table_slides (
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  object_id TEXT NOT NULL REFERENCES object_instances(id) ON DELETE CASCADE,
  x INTEGER NOT NULL, y INTEGER NOT NULL,
  PRIMARY KEY(party_id,object_id)
);
CREATE VIEW IF NOT EXISTS active_table_slides AS
  SELECT a.object_id,a.x,a.y,s.restaurant_id FROM party_table_slides a
  JOIN parties p ON p.id=a.party_id JOIN service_shifts s ON s.id=p.service_shift_id
  WHERE p.departed_at IS NULL AND p.state<>'walked-out' AND s.state='open';
CREATE TABLE IF NOT EXISTS guest_restroom (
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  seat INTEGER NOT NULL,
  due_at INTEGER NOT NULL,
  started_at INTEGER,
  used_at INTEGER,
  PRIMARY KEY(party_id,seat)
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS guest_standards (
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  seat INTEGER NOT NULL,
  standards INTEGER NOT NULL CHECK(standards BETWEEN 0 AND 100),
  attention_roll INTEGER NOT NULL CHECK(attention_roll BETWEEN 0 AND 99),
  chair_noticed INTEGER CHECK(chair_noticed IN (0,1)),
  PRIMARY KEY(party_id,seat)
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS training_tables (
  id TEXT PRIMARY KEY,
  service_shift_id TEXT NOT NULL,
  character_id TEXT NOT NULL UNIQUE,
  object_id TEXT NOT NULL UNIQUE REFERENCES object_instances(id) ON DELETE CASCADE,
  table_label TEXT NOT NULL,
  next_step TEXT,
  UNIQUE(service_shift_id,table_label),
  FOREIGN KEY(service_shift_id,character_id) REFERENCES shift_presences(service_shift_id,character_id) ON DELETE CASCADE
);
CREATE TRIGGER IF NOT EXISTS end_training_on_clockout AFTER UPDATE OF left_at,kind ON shift_presences
WHEN NEW.left_at IS NOT NULL OR NEW.kind <> 'employee'
BEGIN
  DELETE FROM training_tables WHERE service_shift_id=NEW.service_shift_id AND character_id=NEW.character_id;
END;
CREATE TRIGGER IF NOT EXISTS end_training_at_close AFTER UPDATE OF state ON service_shifts
WHEN NEW.state <> 'open'
BEGIN
  DELETE FROM training_tables WHERE service_shift_id=NEW.id;
END;
CREATE TABLE IF NOT EXISTS service_tasks (
  id TEXT PRIMARY KEY,
  service_shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  party_id TEXT REFERENCES parties(id) ON DELETE CASCADE,
  incident_id TEXT,
  activity_id TEXT NOT NULL,
  owner_role_id TEXT NOT NULL,
  lane TEXT NOT NULL,
  priority INTEGER NOT NULL,
  state TEXT NOT NULL,
  phase_index INTEGER NOT NULL DEFAULT 0,
  claimed_by_character_id TEXT REFERENCES characters(id),
  score_total INTEGER NOT NULL DEFAULT 0,
  action_count INTEGER NOT NULL DEFAULT 0,
  context_json TEXT NOT NULL DEFAULT '{}',
  history_json TEXT NOT NULL DEFAULT '[]',
  created_at INTEGER NOT NULL,
  due_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  completed_at INTEGER
);

CREATE TABLE IF NOT EXISTS incidents (
  id TEXT PRIMARY KEY,
  service_shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  party_id TEXT REFERENCES parties(id),
  incident_type TEXT NOT NULL,
  state TEXT NOT NULL,
  severity INTEGER NOT NULL,
  position_x REAL NOT NULL,
  position_y REAL NOT NULL,
  cause_json TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  resolved_at INTEGER
);

CREATE TABLE IF NOT EXISTS review_evidence (
  id TEXT PRIMARY KEY,
  service_shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  dimension TEXT NOT NULL,
  delta INTEGER NOT NULL,
  fact TEXT NOT NULL,
  source_task_id TEXT,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS protein_orders (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id),
  request_id TEXT NOT NULL,
  items_json TEXT NOT NULL,
  shipping TEXT NOT NULL CHECK (shipping IN ('standard','express','rush')),
  shipping_cents INTEGER NOT NULL CHECK (shipping_cents >= 0),
  subtotal_cents INTEGER NOT NULL CHECK (subtotal_cents > 0),
  ordered_at INTEGER NOT NULL,
  due_at INTEGER NOT NULL,
  delivered_at INTEGER,
  UNIQUE(restaurant_id,request_id)
);
CREATE INDEX IF NOT EXISTS protein_orders_due ON protein_orders(restaurant_id,due_at)
  WHERE delivered_at IS NULL;

CREATE TABLE IF NOT EXISTS protein_lots (
  id INTEGER PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  order_id TEXT REFERENCES protein_orders(id) ON DELETE CASCADE,
  protein TEXT NOT NULL CHECK (protein IN ('patty','steak','medallion')),
  thickness INTEGER NOT NULL CHECK (thickness IN (-12,-6,0,6,12)),
  portions INTEGER NOT NULL CHECK (portions > 0),
  unit_cents INTEGER NOT NULL CHECK (unit_cents >= 0)
);
CREATE INDEX IF NOT EXISTS protein_drawer ON protein_lots(restaurant_id,protein,thickness);
CREATE TABLE IF NOT EXISTS protein_whole_lots (
  id INTEGER PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  order_id TEXT REFERENCES protein_orders(id) ON DELETE CASCADE,
  protein TEXT NOT NULL CHECK (protein IN ('patty','steak','medallion')),
  units INTEGER NOT NULL CHECK (units > 0),
  whole_cents INTEGER NOT NULL CHECK (whole_cents >= 0)
);
CREATE INDEX IF NOT EXISTS protein_whole_stock ON protein_whole_lots(restaurant_id,protein);
CREATE TABLE IF NOT EXISTS ingredient_lots (
  id INTEGER PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  order_id TEXT REFERENCES protein_orders(id) ON DELETE CASCADE,
  ingredient TEXT NOT NULL CHECK (ingredient IN ('tomato','basil','onion','cheese')),
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  expires_at INTEGER,
  unit_cents INTEGER NOT NULL CHECK (unit_cents >= 0)
);
CREATE INDEX IF NOT EXISTS ingredient_stock ON ingredient_lots(restaurant_id,ingredient,expires_at);
CREATE TABLE IF NOT EXISTS ingredient_prep_runs (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id),
  ingredient TEXT NOT NULL,
  result_json TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS prep_waste (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  item TEXT NOT NULL,
  portions INTEGER NOT NULL,
  cost_cents INTEGER NOT NULL,
  PRIMARY KEY (restaurant_id,item)
);
CREATE TABLE IF NOT EXISTS protein_prep_runs (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id),
  protein TEXT NOT NULL CHECK (protein IN ('patty','steak','medallion')),
  result_json TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS npc_protein_deliveries (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  day INTEGER NOT NULL,
  whole_seeded INTEGER NOT NULL DEFAULT 0,
  ingredients_seeded INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS restaurant_menus (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  mains_json TEXT NOT NULL,
  bulk INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS party_orders (
  party_id TEXT PRIMARY KEY REFERENCES parties(id) ON DELETE CASCADE,
  menu_id TEXT NOT NULL,
  order_cents INTEGER NOT NULL,
  quantity INTEGER NOT NULL,
  offered_json TEXT NOT NULL,
  bulk INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS dining_visits (
  party_id TEXT PRIMARY KEY REFERENCES parties(id) ON DELETE CASCADE,
  stage TEXT NOT NULL,
  menu_json TEXT NOT NULL,
  lines_json TEXT NOT NULL DEFAULT '[]',
  revision INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS service_recoveries (
  party_id TEXT PRIMARY KEY REFERENCES parties(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id),
  command_id TEXT NOT NULL,
  choice TEXT NOT NULL,
  cost_cents INTEGER NOT NULL,
  offset INTEGER NOT NULL,
  dimension TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  UNIQUE(character_id, command_id)
);

CREATE TABLE IF NOT EXISTS restaurant_reviews (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  party_id TEXT NOT NULL UNIQUE REFERENCES parties(id),
  verified INTEGER NOT NULL DEFAULT 1,
  rating REAL NOT NULL,
  dimensions_json TEXT NOT NULL,
  summary TEXT NOT NULL,
  friend_gain_bp INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS ledger_entries (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  character_id TEXT REFERENCES characters(id),
  category TEXT NOT NULL,
  amount_cents INTEGER NOT NULL,
  reference_type TEXT NOT NULL,
  reference_id TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

${RESTED_SCHEMA}
CREATE TABLE IF NOT EXISTS duty_xp (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  tenths INTEGER NOT NULL CHECK(tenths BETWEEN 0 AND 9)
);

CREATE TABLE IF NOT EXISTS training_rewards (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  PRIMARY KEY(character_id,shift_id)
);

CREATE TABLE IF NOT EXISTS practice_drills (
  example TEXT PRIMARY KEY,
  training_id TEXT REFERENCES training_tables(id) ON DELETE SET NULL,
  service_shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  request_id TEXT NOT NULL,
  request_json TEXT NOT NULL,
  role_id TEXT NOT NULL,
  sample_json TEXT NOT NULL,
  safety INTEGER NOT NULL,
  result_json TEXT,
  UNIQUE(service_shift_id,character_id,request_id)
);

-- A practice pan belongs to a trainee, never to a live burner or ticket.
-- Releasing the table ends every running clock and its recipe progress.
CREATE TABLE IF NOT EXISTS practice_pans (
  example TEXT PRIMARY KEY REFERENCES practice_drills(example) ON DELETE CASCADE,
  training_id TEXT NOT NULL REFERENCES training_tables(id) ON DELETE CASCADE,
  started_at INTEGER,
  qualified INTEGER NOT NULL,
  next_step TEXT
);
CREATE INDEX IF NOT EXISTS practice_pan_queue ON practice_pans(training_id,next_step);

CREATE TABLE IF NOT EXISTS command_log (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  service_shift_id TEXT,
  character_id TEXT,
  command_id TEXT NOT NULL,
  command_type TEXT NOT NULL,
  payload_json TEXT NOT NULL,
  result_json TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  UNIQUE(character_id, command_id)
);

CREATE INDEX IF NOT EXISTS sessions_token_idx ON sessions(token_hash);
CREATE INDEX IF NOT EXISTS recent_social_commands ON command_log(service_shift_id,character_id,command_type,created_at)
  WHERE command_type IN ('social.dm','social.mute');
CREATE INDEX IF NOT EXISTS character_inventory_item_idx ON character_inventory(item_id, character_id);
CREATE INDEX IF NOT EXISTS character_loadouts_role_idx ON character_role_loadouts(character_id, role_id);
CREATE INDEX IF NOT EXISTS character_inventory_events_idx ON character_inventory_events(character_id, created_at DESC);
CREATE INDEX IF NOT EXISTS restaurants_region_idx ON restaurants(region_id, status);
CREATE INDEX IF NOT EXISTS service_shifts_state_idx ON service_shifts(state, closes_at);
CREATE INDEX IF NOT EXISTS employment_restaurant_idx ON employment_applications(restaurant_id, status);
CREATE UNIQUE INDEX IF NOT EXISTS one_live_shift_per_restaurant ON service_shifts(restaurant_id) WHERE state IN ('crew-call', 'open', 'closing');
CREATE INDEX IF NOT EXISTS duty_slots_shift_idx ON duty_slots(service_shift_id, role_id);
CREATE INDEX IF NOT EXISTS idx_sales_by_house ON ledger_entries(restaurant_id,created_at)
  WHERE category IN ('shift-revenue','npc-sales');
CREATE INDEX IF NOT EXISTS presences_shift_idx ON shift_presences(service_shift_id, left_at);
CREATE INDEX IF NOT EXISTS tasks_shift_idx ON service_tasks(service_shift_id, state, owner_role_id, priority);
CREATE INDEX IF NOT EXISTS tasks_party_idx ON service_tasks(party_id,state,owner_role_id);
CREATE INDEX IF NOT EXISTS evidence_party_idx ON review_evidence(party_id, dimension);
`;

// SQLite requires a table rebuild to retire the legacy inline UNIQUE constraint.
// Only disable FK actions during the rebuild. Check all references before commit
// so a bad migration rolls back to the original roster and dependent tables.
function migrateRoster(db:Database) {
  const legacy=db.prepare(`SELECT 1 FROM pragma_index_list('characters') i
    WHERE i."unique"=1 AND i.origin='u' AND (SELECT group_concat(name) FROM pragma_index_info(i.name))='account_id'`).get();
  if(legacy)db.exec("PRAGMA foreign_keys=OFF");
  try {
    transaction(db,()=>{
      if(legacy) {
        db.exec(`CREATE TABLE roster_upgrade (${CHARACTER_COLUMNS})`);
        const names=db.prepare("SELECT name FROM pragma_table_info('characters')").all().map(r=>'"'+String(r.name).replaceAll('"','""')+'"').join(",");
        db.exec(`INSERT INTO roster_upgrade (${names}) SELECT ${names} FROM characters;
          DROP TABLE characters;
          ALTER TABLE roster_upgrade RENAME TO characters;`);
      }
      if(!db.prepare("SELECT 1 FROM pragma_table_info('sessions') WHERE name='character_id'").get())
        db.exec("ALTER TABLE sessions ADD COLUMN character_id TEXT REFERENCES characters(id) ON DELETE CASCADE");
      // Older saves have exactly one wallet per account. Keep the cents already
      // earned or spent. Existing pay and debit code can still target a worker
      // by id, while the guarded triggers mirror the one account balance.
      db.exec(`
        CREATE INDEX IF NOT EXISTS roster_account ON characters(account_id,created_at);
        UPDATE sessions SET character_id=(SELECT id FROM characters WHERE account_id=sessions.account_id
          ORDER BY created_at,rowid LIMIT 1) WHERE character_id IS NULL;
        CREATE TABLE IF NOT EXISTS account_wallets (
          account_id TEXT PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
          cash_cents INTEGER NOT NULL
        );
        INSERT OR IGNORE INTO account_wallets(account_id,cash_cents)
          SELECT account_id,cash_cents FROM characters ORDER BY created_at,rowid;
        CREATE TRIGGER IF NOT EXISTS roster_cash_changed AFTER UPDATE OF cash_cents ON characters
          WHEN NEW.cash_cents<>OLD.cash_cents BEGIN
          UPDATE account_wallets SET cash_cents=NEW.cash_cents
            WHERE account_id=NEW.account_id AND cash_cents<>NEW.cash_cents;
        END;
        CREATE TRIGGER IF NOT EXISTS wallet_cash_changed AFTER UPDATE OF cash_cents ON account_wallets
          WHEN NEW.cash_cents<>OLD.cash_cents BEGIN
          UPDATE characters SET cash_cents=NEW.cash_cents
            WHERE account_id=NEW.account_id AND cash_cents<>NEW.cash_cents;
        END;
        CREATE TRIGGER IF NOT EXISTS roster_wallet_required BEFORE INSERT ON characters
          WHEN NOT EXISTS(SELECT 1 FROM account_wallets WHERE account_id=NEW.account_id AND cash_cents=NEW.cash_cents)
          BEGIN SELECT RAISE(ABORT,'Expected existing account funds'); END;
      `);
      if(legacy && db.prepare("PRAGMA foreign_key_check").get())throw new Error("Character migration could not preserve all references.");
    });
  } finally {
    if(legacy)db.exec("PRAGMA foreign_keys=ON");
  }
}

// Merge only the points invested above each old stat's base. One character
// can have points in several old stats that now share a single destination.
function migrateAttributes(db:Database) {
  if (db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('compact_attributes','1')").run().changes) {
    // A legacy starter had two 75s and otherwise 50s. Random rolls could
    // include incidental 75s. Leave existing 5–10 allocations alone.
    db.exec(`UPDATE character_attributes AS a SET value=CASE WHEN a.value=75 AND saved.picked THEN 6 ELSE 5 END
      FROM (SELECT character_id, sum(value=75)=2 AND sum(value NOT IN (50,75))=0 AS picked
        FROM character_attributes GROUP BY character_id HAVING max(value)>10) AS saved
      WHERE a.character_id=saved.character_id`);
  }
  if (!db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('universal_attributes','1')").run().changes) return;
  const replacements = {
    coordination:"dexterity", mechanical:"dexterity",
    memory:"intellect", organization:"intellect", palate:"intellect",
    empathy:"charisma", composure:"luck"
  };
  const merge = db.prepare(`INSERT INTO character_attributes(character_id,attribute_id,value,potential)
    SELECT character_id,?,value,potential FROM character_attributes WHERE attribute_id=?
    ON CONFLICT(character_id,attribute_id) DO UPDATE SET
      value=character_attributes.value+excluded.value-5,
      potential=max(character_attributes.potential,excluded.potential)`);
  const remove = db.prepare("DELETE FROM character_attributes WHERE attribute_id=?");
  for (const [from,to] of Object.entries(replacements)) {
    merge.run(to,from);
    remove.run(from);
  }
  const fill = db.prepare("INSERT OR IGNORE INTO character_attributes(character_id,attribute_id,value) SELECT id,?,5 FROM characters");
  // Stamina already has its final ID. Keep any existing allocation intact.
  for (const stat of new Set(["stamina",...Object.values(replacements)])) fill.run(stat);
}

// Track changes in unit count in the transaction that acquires or releases
// the item. Equipping, moving, parking or selecting it never adds a unit.
function trackPersonalOwnership(db:Database) {
  db.function("ownership_time_ms",()=>Date.now());
  const first=db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('personal_ownership_v1','1')").run().changes;
  for(const [table,source,key] of [
    ["style_items","style","item_id"],["character_inventory","gear","item_id"],["personal_vehicles","vehicle","sku"]
  ] as const) {
    const stack=source==="gear";
    // Existing stacks have an acquisition date. Older style and garage
    // records have no purchase time, so carry them in as opening balances.
    if(first)db.exec(`INSERT INTO personal_ownership
      SELECT character_id,'${source}',${key},${stack?"acquired_at,quantity":"0,1"} FROM ${table}`);
    db.exec(`
      CREATE TEMP TRIGGER ${source}_acquired AFTER INSERT ON main.${table} BEGIN
        INSERT INTO personal_ownership VALUES(NEW.character_id,'${source}',NEW.${key},
          ${stack?"NEW.acquired_at,NEW.quantity":"ownership_time_ms(),1"});
      END;
      CREATE TEMP TRIGGER ${source}_released AFTER DELETE ON main.${table}
      WHEN EXISTS(SELECT 1 FROM personal_ownership WHERE character_id=OLD.character_id) BEGIN
        INSERT INTO personal_ownership VALUES(OLD.character_id,'${source}',OLD.${key},
          ownership_time_ms(),-${stack?"OLD.quantity":"1"});
      END;`);
  }
  db.exec(`CREATE TEMP TRIGGER gear_quantity AFTER UPDATE OF quantity ON main.character_inventory
    WHEN NEW.quantity<>OLD.quantity BEGIN
      INSERT INTO personal_ownership VALUES(NEW.character_id,'gear',NEW.item_id,
        NEW.updated_at,NEW.quantity-OLD.quantity);
    END;`);
}

export function createDatabase(path: string, registry: ContentRegistry): Database {
  if (path !== ":memory:") mkdirSync(dirname(path), { recursive: true });
  const db = new DatabaseSync(path);
  db.exec(SCHEMA);
  // Widen the former 20% ceiling for friends. Copy the paid receipts
  // directly so reopening a career cannot credit a wallet a second time.
  const tips=db.prepare("SELECT sql FROM sqlite_schema WHERE type='table' AND name='server_tips'").get()!;
  if(/\bpercent\s+BETWEEN\s+0\s+AND\s+20\b/i.test(String(tips.sql))){
    transaction(db,()=>db.exec(`
      DROP INDEX IF EXISTS server_tips_by_worker;
      ALTER TABLE server_tips RENAME TO previous_server_tips;
      ${TIPS_SCHEMA}
      INSERT INTO server_tips(party_id,shift_id,character_id,check_cents,percent,tip_cents,created_at)
        SELECT party_id,shift_id,character_id,check_cents,percent,tip_cents,created_at FROM previous_server_tips;
      DROP TABLE previous_server_tips;`));
  }
  // SQLite cannot widen a CHECK constraint in place. Carry over the exact
  // unused amount and retain prior refill receipts when opening older saves.
  const rested=db.prepare("SELECT sql FROM sqlite_schema WHERE type='table' AND name='rested_xp'").get()!;
  if(/\bBETWEEN\s+0\s+AND\s+100\b/i.test(String(rested.sql))){
    transaction(db,()=>db.exec(`
      ALTER TABLE rested_xp RENAME TO previous_rested_xp;
      ${RESTED_SCHEMA}
      INSERT INTO rested_xp(character_id,remaining) SELECT character_id,remaining FROM previous_rested_xp;
      DROP TABLE previous_rested_xp;`));
  }
  // Preserve earlier quotes and receipts in slot zero when upgrading a
  // single-offer career. New slots have independent buy/pass receipts.
  if(!db.prepare("SELECT 1 FROM pragma_table_info('shift_loot') WHERE name='hour'").get()){
    transaction(db,()=>db.exec(`
      DROP INDEX IF EXISTS one_open_loot_offer;
      DROP INDEX IF EXISTS open_loot_by_worker;
      ALTER TABLE shift_loot RENAME TO previous_loot;
      ${LOOT_SCHEMA}
      INSERT INTO shift_loot(shift_id,character_id,role_id,offer_id,item_id,price_cents,discount_percent,state)
        SELECT shift_id,character_id,role_id,offer_id,item_id,price_cents,discount_percent,state FROM previous_loot;
      DROP TABLE previous_loot;`));
  }
  if (!db.prepare("SELECT 1 FROM pragma_table_info('characters') WHERE name='creator_json'").get()) {
    db.exec("ALTER TABLE characters ADD COLUMN creator_json TEXT");
  }
  if (!db.prepare("SELECT 1 FROM pragma_table_info('training_tables') WHERE name='next_step'").get())
    db.exec("ALTER TABLE training_tables ADD COLUMN next_step TEXT");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_vitals') WHERE name='body_at'").get())
    db.exec("ALTER TABLE shift_vitals ADD COLUMN body_at INTEGER");
  // Existing saves already added their delivered plates at drop-off.
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurant_reviews') WHERE name='friend_gain_bp'").get())
    db.exec("ALTER TABLE restaurant_reviews ADD COLUMN friend_gain_bp INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurants') WHERE name='friend_bonus_bp'").get())
    db.exec("ALTER TABLE restaurants ADD COLUMN friend_bonus_bp INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurants') WHERE name='inspection_warning_until'").get())
    db.exec("ALTER TABLE restaurants ADD COLUMN inspection_warning_until INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurants') WHERE name='npc_staff'").get())
    db.exec("ALTER TABLE restaurants ADD COLUMN npc_staff INTEGER NOT NULL DEFAULT 1 CHECK(npc_staff IN (0,1))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('parties') WHERE name='special_guest'").get())
    db.exec("ALTER TABLE parties ADD COLUMN special_guest TEXT NOT NULL DEFAULT 'regular' CHECK(special_guest IN ('regular','critic','friend'))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('parties') WHERE name='unbussed_covers'").get())
    db.exec("ALTER TABLE parties ADD COLUMN unbussed_covers INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('parties') WHERE name='served_soil'").get())
    db.exec("ALTER TABLE parties ADD COLUMN served_soil INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('exposed_orders') WHERE name='soil'").get())
    db.exec("ALTER TABLE exposed_orders ADD COLUMN soil INTEGER NOT NULL DEFAULT 100");
  // NPC coworkers use a stable shift slot key and have no character row.
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_hygiene') WHERE name='soil'").get())
    transaction(db,()=>db.exec(`
      ALTER TABLE shift_hygiene RENAME TO previous_hygiene;
      CREATE TABLE shift_hygiene (
        shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
        worker TEXT NOT NULL, soil INTEGER NOT NULL DEFAULT 0 CHECK(soil BETWEEN 0 AND 100),
        clean_at INTEGER NOT NULL, reason TEXT NOT NULL DEFAULT '', washing_until INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY(shift_id,worker)
      );
      INSERT INTO shift_hygiene SELECT shift_id,worker,CASE WHEN reason='' THEN 0 ELSE 100 END,
        clean_at,reason,washing_until FROM previous_hygiene;
      DROP TABLE previous_hygiene;
    `));
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_cleanup') WHERE name='pans'").get())
    db.exec("ALTER TABLE shift_cleanup ADD COLUMN pans INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('practice_drills') WHERE name='training_id'").get())
    db.exec("ALTER TABLE practice_drills ADD COLUMN training_id TEXT REFERENCES training_tables(id) ON DELETE SET NULL");
  db.exec("CREATE INDEX IF NOT EXISTS practice_by_table ON practice_drills(training_id)");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('npc_protein_deliveries') WHERE name='whole_seeded'").get())
    db.exec("ALTER TABLE npc_protein_deliveries ADD COLUMN whole_seeded INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('npc_protein_deliveries') WHERE name='ingredients_seeded'").get())
    db.exec("ALTER TABLE npc_protein_deliveries ADD COLUMN ingredients_seeded INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='seating_limit'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN seating_limit INTEGER NOT NULL DEFAULT 8 CHECK (seating_limit IN (0,3,8))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='last_seating_minutes'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN last_seating_minutes INTEGER NOT NULL DEFAULT 0 CHECK(last_seating_minutes IN (0,2,5))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='manual_close'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN manual_close INTEGER NOT NULL DEFAULT 0 CHECK(manual_close IN (0,1))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='door_locked'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN door_locked INTEGER NOT NULL DEFAULT 0 CHECK(door_locked IN (0,1))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_work') WHERE name='owner_ms'").get())
    db.exec("ALTER TABLE shift_work ADD COLUMN owner_ms INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_work') WHERE name='wage_cents'").get())
    db.exec("ALTER TABLE shift_work ADD COLUMN wage_cents INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_work') WHERE name='regular_units'").get())
    transaction(db,()=>db.exec(`ALTER TABLE shift_work ADD COLUMN regular_units INTEGER NOT NULL DEFAULT 0;
      ALTER TABLE shift_work ADD COLUMN closing_units INTEGER NOT NULL DEFAULT 0;
      ALTER TABLE shift_work ADD COLUMN pending_ms INTEGER NOT NULL DEFAULT 0;
      ALTER TABLE shift_work ADD COLUMN pending_tips INTEGER NOT NULL DEFAULT 0;
      ALTER TABLE shift_work ADD COLUMN last_pay_json TEXT;
      UPDATE shift_work SET regular_units=wage_cents*3600000 WHERE wage_cents>0;`));
  // Existing task-paid sessions have already paid their workers. Their
  // last heartbeat is released at startup with no retroactive hourly pay.
  if (!db.prepare("SELECT 1 FROM pragma_table_info('duty_slots') WHERE name='hourly_cents'").get())
    db.exec("ALTER TABLE duty_slots ADD COLUMN hourly_cents INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('protein_lots') WHERE name='expires_at'").get())
    db.exec("ALTER TABLE protein_lots ADD COLUMN expires_at INTEGER");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('ingredient_lots') WHERE name='whole'").get())
    transaction(db,()=>migrateFreshness(db,Date.now()));
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurant_menus') WHERE name='pricing'").get())
    db.exec("ALTER TABLE restaurant_menus ADD COLUMN pricing TEXT NOT NULL DEFAULT 'standard'");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurant_menus') WHERE name='sides_json'").get())
    db.exec("ALTER TABLE restaurant_menus ADD COLUMN sides_json TEXT");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('duty_slots') WHERE name='cover_role'").get())
    db.exec("ALTER TABLE duty_slots ADD COLUMN cover_role TEXT");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurant_menus') WHERE name='board_json'").get())
    db.exec("ALTER TABLE restaurant_menus ADD COLUMN board_json TEXT");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurant_menus') WHERE name='starters_json'").get())
    db.exec("ALTER TABLE restaurant_menus ADD COLUMN starters_json TEXT");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurant_menus') WHERE name='desserts_json'").get())
    db.exec("ALTER TABLE restaurant_menus ADD COLUMN desserts_json TEXT");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('party_orders') WHERE name='guest_voice'").get())
    db.exec("ALTER TABLE party_orders ADD COLUMN guest_voice TEXT");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('party_orders') WHERE name='price_delta'").get())
    db.exec("ALTER TABLE party_orders ADD COLUMN price_delta INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('party_orders') WHERE name='budget_cents'").get())
    db.exec("ALTER TABLE party_orders ADD COLUMN budget_cents INTEGER");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('party_orders') WHERE name='bulk'").get()) {
    db.exec("ALTER TABLE party_orders ADD COLUMN bulk INTEGER NOT NULL DEFAULT 0");
  }
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurant_menus') WHERE name='drinks_json'").get()) {
    db.exec("ALTER TABLE restaurant_menus ADD COLUMN drinks_json TEXT");
  }
  if (!db.prepare("SELECT 1 FROM pragma_table_info('party_orders') WHERE name='drink_id'").get()) {
    db.exec("ALTER TABLE party_orders ADD COLUMN drink_id TEXT NOT NULL DEFAULT 'orange'");
  }
  if (!db.prepare("SELECT 1 FROM pragma_table_info('party_orders') WHERE name='offered_drinks_json'").get()) {
    db.exec(`ALTER TABLE party_orders ADD COLUMN offered_drinks_json TEXT NOT NULL DEFAULT '["orange","berry","lime"]'`);
  }
  try {
    db.exec("PRAGMA journal_mode = WAL;");
    db.exec("PRAGMA synchronous = NORMAL;");
  } catch {
    // In-memory test databases do not support every persistent pragma.
  }
  const current = db.prepare("SELECT value FROM application_meta WHERE key = 'schema_version'").get() as { value?: string } | undefined;
  if (current && current.value !== "1") throw new Error(`This server only supports the clean V1 database schema; found ${current.value}.`);
  migrateRoster(db);
  transaction(db,()=>migrateVehicleTerms(db,registry));
  transaction(db, () => {
    // Old unlocks were single ranks. Keep earned tree points and finished
    // builds intact, and shrink only the unused starting budget.
    if (!db.prepare("SELECT 1 FROM pragma_table_info('skill_unlocks') WHERE name='ranks'").get())
      db.exec("ALTER TABLE skill_unlocks ADD COLUMN ranks INTEGER NOT NULL DEFAULT 1 CHECK (ranks BETWEEN 1 AND 3)");
    if (db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('single_starter_skill','1')").run().changes) {
      db.prepare(`UPDATE characters SET skill_points=? WHERE xp=0 AND skill_points IN (2,5)
        AND NOT EXISTS (SELECT 1 FROM starting_builds WHERE character_id=characters.id)
        AND NOT EXISTS (SELECT 1 FROM skill_unlocks WHERE character_id=characters.id)
        AND NOT EXISTS (SELECT 1 FROM action_perks WHERE character_id=characters.id)`).run(STARTER_SKILL_POINTS);
    }
  });
  transaction(db,()=>migrateAttributes(db));
  db.prepare("INSERT OR IGNORE INTO application_meta (key, value) VALUES ('schema_version', '1')").run();
  db.prepare("INSERT OR REPLACE INTO application_meta (key, value) VALUES ('content_hash', ?)").run(registry.manifest.contentHash);
  // Existing saves start with the current month. No retroactive penalties.
  db.prepare("INSERT OR IGNORE INTO careers(character_id,period) SELECT id,? FROM characters").run(worldDate().period);
  db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('accounting_day',?)").run(String(worldDate().ordinal));
  // A pre-existing world can have unsettled career months before personal upkeep launched.
  db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('personal_upkeep_since',?)").run(String(worldDate().period));
  transaction(db,()=>migrateStyles(db));
  transaction(db,()=>migrateOwnerRole(db));
  transaction(db,()=>migrateEditionIds(db,registry,worldDate().ordinal));
  transaction(db,()=>trackPersonalOwnership(db));
  transaction(db,()=>{migratePersonalGear(db,registry);installHouseStock(db);});
  seedWorld(db, registry);
  return db;
}

function seedWorld(db: Database, registry: ContentRegistry): void {
  const now = Date.now();
  const insertCountry = db.prepare("INSERT OR IGNORE INTO countries (id, name, code, flag, map_x, map_y) VALUES (?, ?, ?, ?, ?, ?)");
  const insertRegion = db.prepare("INSERT OR IGNORE INTO regions (id, country_id, name, capacity, demand, cost_index, resources_json) VALUES (?, ?, ?, ?, ?, ?, ?)");
  const insertRestaurant = db.prepare(`
    INSERT OR IGNORE INTO restaurants
    (id, region_id, name, concept, style, rating, sanitation, treasury_cents, build_width, build_height, generation, is_npc, opened_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 1, ?)
  `);
  db.exec("BEGIN IMMEDIATE");
  try {
    for (const countryValue of registry.content.world) {
      const country = countryValue as any;
      insertCountry.run(country.id, country.name, country.code, country.flag, country.x, country.y);
      for (const region of country.regions as any[]) {
        insertRegion.run(region.id, country.id, region.name, region.capacity, region.demand, region.costIndex, JSON.stringify(region.resources));
        db.prepare("UPDATE regions SET capacity=MAX(capacity,?) WHERE id=?").run(region.capacity,region.id);
        for (const restaurant of region.restaurants as any[]) {
          insertRestaurant.run(
            restaurant.id,
            region.id,
            restaurant.name,
            restaurant.concept,
            restaurant.style,
            restaurant.rating,
            restaurant.sanitation,
            1_200_000,
            registry.content.construction.grid.defaultWidth,
            registry.content.construction.grid.defaultHeight,
            now - Math.abs(String(restaurant.id).length * 86_400_000),
          );
        }
      }
    }
    syncSites(db);
    db.exec("COMMIT");
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }
}

export function transaction<T>(db: Database, work: () => T): T {
  // A character checkout composes the existing training, car and inventory
  // operations. SQLite resolves repeated savepoint names to the innermost one.
  const nested=db.isTransaction;
  db.exec(nested ? "SAVEPOINT nested_write" : "BEGIN IMMEDIATE");
  try {
    const result = work();
    db.exec(nested ? "RELEASE nested_write" : "COMMIT");
    return result;
  } catch (error) {
    db.exec(nested ? "ROLLBACK TO nested_write; RELEASE nested_write" : "ROLLBACK");
    throw error;
  }
}

export function newId(prefix: string): string {
  return `${prefix}_${randomUUID()}`;
}
