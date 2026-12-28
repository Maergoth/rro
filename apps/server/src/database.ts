import {migrateOwnerRole} from "./ownership.js";
import {installBonuses} from "./service-bonus.js";
import {installPhone} from "./phone.js";
import {catalogSkills} from "./mastery.js";
import {skillRankLimit} from "./web-talents.js";
import {migrateFreshness,migrateProduceDays} from "./freshness.js";
import {cuts} from "./protein-cuts.js";
import {syncSites} from "./opponents.js";
import {replaceFlagship,seedVenues} from "./npc-venues.js";
import {openLocalKitchen} from "./regional-venues.js";
import {closeNpcJobs} from "./npc-jobs.js";
import {installHouseStock,installStationTimers} from "./house-upkeep.js";
import {migrateEditionIds,migratePersonalGear} from "./work-gear.js";
import {migrateStyles} from "./style-shop.js";
import {migrateVehicleTerms} from "./vehicle-terms.js";
import {apartmentUnit,ensureAddresses} from "./district-lots.js";
import {retainApartmentSites} from "./city-world.js";
import {inTravelLane,TOW_DELAY} from "./street-parking.js";
import {RESTED_XP_LIMIT} from "./rested-xp.js";
import {auctionWindow,worldDate} from "./calendar.js";
import { randomUUID } from "node:crypto";
import { mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { DatabaseSync } from "node:sqlite";
import {migrateWorld,preflightWorld,type Migration} from "./migrations.js";
import {installAccountExport} from "./account-export.js";
import {journalMigration} from "./world-journal.js";
import type { ContentRegistry } from "./content.js";
import type { Database } from "./types.js";

export const STARTER_SKILL_POINTS = 1;
export const SKILL_POINT_XP = 100;
export const STARTER_STAT_POINTS = 5;
export const AUCTION_COPIES = 2;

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
  creator_json TEXT,
  retired_period INTEGER`;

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

const CUT_STORAGE = `
CREATE TABLE IF NOT EXISTS protein_lots (
  id INTEGER PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  order_id TEXT REFERENCES protein_orders(id) ON DELETE CASCADE,
  protein TEXT NOT NULL CHECK (protein IN (${cuts.map(c=>"'"+c.protein+"'").join(",")})),
  thickness INTEGER NOT NULL CHECK (thickness IN (-12,-6,0,6,12)),
  portions INTEGER NOT NULL CHECK (portions > 0),
  unit_cents INTEGER NOT NULL CHECK (unit_cents >= 0),
  expires_at INTEGER,
  reserved INTEGER NOT NULL DEFAULT 0,
  hand_cut INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS protein_drawer ON protein_lots(restaurant_id,protein,thickness);
CREATE TABLE IF NOT EXISTS protein_whole_lots (
  id INTEGER PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  order_id TEXT REFERENCES protein_orders(id) ON DELETE CASCADE,
  protein TEXT NOT NULL CHECK (protein IN (${cuts.map(c=>"'"+c.protein+"'").join(",")})),
  units INTEGER NOT NULL CHECK (units > 0),
  whole_cents INTEGER NOT NULL CHECK (whole_cents >= 0),
  expires_at INTEGER
);
CREATE INDEX IF NOT EXISTS protein_whole_stock ON protein_whole_lots(restaurant_id,protein);
CREATE TABLE IF NOT EXISTS protein_prep_runs (
  id TEXT PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id),
  protein TEXT NOT NULL CHECK (protein IN (${cuts.map(c=>"'"+c.protein+"'").join(",")})),
  result_json TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
`;

const HOUSING_SCHEMA = `
-- One private residence per character. Only the due-date index is scanned
-- by the calendar. No running world entity is needed to maintain a home.
CREATE TABLE IF NOT EXISTS player_housing (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  version INTEGER NOT NULL DEFAULT 0,
  region_id TEXT REFERENCES regions(id),
  listing_id TEXT,
  tenure TEXT CHECK(tenure IN ('rent','own','family')),
  price_cents INTEGER NOT NULL DEFAULT 0,
  rent_cents INTEGER NOT NULL DEFAULT 0,
  due_day INTEGER,
  layout_json TEXT,
  storage_json TEXT NOT NULL DEFAULT '[]',
  bonuses_json TEXT NOT NULL DEFAULT '{}',
  notice TEXT NOT NULL DEFAULT '',
  CHECK ((tenure IS NULL) = (layout_json IS NULL)),
  CHECK ((tenure IS 'rent') = (due_day IS NOT NULL)),
  CHECK ((tenure IS 'family') = (listing_id IS 'family')),
  CHECK (tenure IS NOT 'family' OR (price_cents=0 AND rent_cents=0 AND bonuses_json='{}'))
);
CREATE INDEX IF NOT EXISTS housing_renewals ON player_housing(due_day) WHERE due_day IS NOT NULL;
-- GPS refreshes read every local address. Keep the floor count beside the
-- listing so SQLite never has to parse everyone's floor plans on a drive.
-- Keep street lookups independent of the size of the furnished floor plans.
CREATE INDEX IF NOT EXISTS housing_frontage ON player_housing(character_id,listing_id,
  json_array_length(layout_json,'$.upperFloors'),json_extract(layout_json,'$.buildSite','$.width','$.height','$.garage'));
CREATE TABLE IF NOT EXISTS home_loans (
  character_id TEXT PRIMARY KEY REFERENCES player_housing(character_id) ON DELETE CASCADE,
  principal INTEGER NOT NULL CHECK(principal>0),
  fee INTEGER NOT NULL CHECK(fee>=0),
  payment INTEGER NOT NULL CHECK(payment>0),
  remaining INTEGER NOT NULL CHECK(remaining>0 AND remaining<=principal+fee),
  anchor_day INTEGER NOT NULL,
  due_day INTEGER NOT NULL CHECK(due_day>anchor_day)
);
CREATE INDEX IF NOT EXISTS home_payment_dates ON home_loans(due_day,character_id);
CREATE TRIGGER IF NOT EXISTS release_home_loan AFTER UPDATE OF tenure ON player_housing
WHEN NEW.tenure IS NOT 'own' BEGIN DELETE FROM home_loans WHERE character_id=NEW.character_id; END;
CREATE TABLE IF NOT EXISTS households (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  revision INTEGER NOT NULL DEFAULT 0,
  phone INTEGER NOT NULL DEFAULT 0,
  provisions TEXT NOT NULL,
  breakfast_at INTEGER NOT NULL DEFAULT 0
);
CREATE TRIGGER IF NOT EXISTS release_home_address AFTER UPDATE OF tenure ON player_housing
WHEN NEW.tenure IS NULL BEGIN DELETE FROM residential_sites WHERE character_id=NEW.character_id; END;
CREATE TRIGGER IF NOT EXISTS clear_home_access AFTER UPDATE OF tenure ON player_housing
WHEN NEW.tenure IS NULL BEGIN DELETE FROM home_access WHERE owner_id=OLD.character_id; END;
`;

const SITE_SCHEMA=`
CREATE TABLE IF NOT EXISTS residential_sites (
  character_id TEXT PRIMARY KEY REFERENCES player_housing(character_id) ON DELETE CASCADE,
  region_id TEXT NOT NULL REFERENCES regions(id),
  area TEXT NOT NULL CHECK(area IN ('city','suburb','country')),
  lot INTEGER NOT NULL,
  site_id TEXT NOT NULL UNIQUE,
  address TEXT,
  unit_floor INTEGER NOT NULL DEFAULT 0 CHECK(unit_floor>=0),
  UNIQUE(region_id,lot,unit_floor)
);`;
const PARCEL_SCHEMA=`
CREATE TABLE IF NOT EXISTS residential_parcels (
  site_id TEXT PRIMARY KEY REFERENCES residential_sites(site_id) ON DELETE CASCADE,
  shape TEXT NOT NULL CHECK(shape IN ('wide','deep','corner','block'))
) WITHOUT ROWID;`;
const DEALER_SCHEMA=`
CREATE TABLE IF NOT EXISTS district_dealers (
  region_id TEXT NOT NULL REFERENCES regions(id) ON DELETE CASCADE,
  branch INTEGER NOT NULL DEFAULT 0 CHECK(branch BETWEEN 0 AND 4),
  first_lot INTEGER NOT NULL,
  PRIMARY KEY(region_id,branch),
  UNIQUE(region_id,first_lot)
) WITHOUT ROWID;`;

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

CREATE TABLE IF NOT EXISTS account_bans (
  account_id TEXT PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  banned_at INTEGER NOT NULL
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
CREATE TABLE IF NOT EXISTS character_notepads (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  revision INTEGER NOT NULL,
  content_json TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS careers (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  period INTEGER NOT NULL,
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
CREATE TABLE IF NOT EXISTS pending_character_fees (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE
);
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
  delta INTEGER NOT NULL,
  monthly_cents INTEGER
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
CREATE TABLE IF NOT EXISTS home_wardrobe_slots (
  character_id TEXT NOT NULL, item_id TEXT NOT NULL,
  wardrobe_id TEXT, hanger INTEGER,
  PRIMARY KEY(character_id,item_id),
  FOREIGN KEY(character_id,item_id) REFERENCES style_items(character_id,item_id) ON DELETE CASCADE,
  UNIQUE(character_id,wardrobe_id,hanger),
  CHECK ((wardrobe_id IS NULL AND hanger IS NULL) OR
         (wardrobe_id IS NOT NULL AND hanger IS NOT NULL AND hanger BETWEEN 0 AND 5))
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

${HOUSING_SCHEMA}
${SITE_SCHEMA}
-- Single addresses need no extra row. The sale/eviction cascade also
-- releases the garden plots without changing an old street or garage ID.
${PARCEL_SCHEMA}
CREATE TABLE IF NOT EXISTS street_chunks (
  region_id TEXT NOT NULL REFERENCES regions(id),
  x INTEGER NOT NULL, z INTEGER NOT NULL, buildings_json TEXT NOT NULL,
  PRIMARY KEY(region_id,x,z)
) WITHOUT ROWID;
${DEALER_SCHEMA}
CREATE TABLE IF NOT EXISTS district_fuel (
  region_id TEXT NOT NULL REFERENCES regions(id) ON DELETE CASCADE,
  branch INTEGER NOT NULL CHECK(branch BETWEEN 0 AND 4),
  first_lot INTEGER NOT NULL,
  PRIMARY KEY(region_id,branch),
  UNIQUE(region_id,first_lot)
);
CREATE TABLE IF NOT EXISTS district_clinics (
  region_id TEXT NOT NULL REFERENCES regions(id) ON DELETE CASCADE,
  branch INTEGER NOT NULL CHECK(branch BETWEEN 0 AND 2),
  first_lot INTEGER NOT NULL,
  PRIMARY KEY(region_id,branch),
  UNIQUE(region_id,first_lot)
);
CREATE TABLE IF NOT EXISTS district_quays (
  region_id TEXT NOT NULL REFERENCES regions(id) ON DELETE CASCADE,
  pier INTEGER NOT NULL CHECK(pier BETWEEN 0 AND 2),
  first_lot INTEGER NOT NULL,
  PRIMARY KEY(region_id,pier),
  UNIQUE(region_id,first_lot)
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS district_parking (
  region_id TEXT NOT NULL REFERENCES regions(id) ON DELETE CASCADE,
  place_id TEXT NOT NULL,
  lot INTEGER NOT NULL,
  PRIMARY KEY(region_id,place_id),
  UNIQUE(region_id,lot)
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS fishing_gear (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  version INTEGER NOT NULL, gear TEXT NOT NULL
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS buried_chests (
  id TEXT PRIMARY KEY, region_id TEXT NOT NULL REFERENCES regions(id) ON DELETE CASCADE,
  finder TEXT REFERENCES characters(id) ON DELETE SET NULL,
  pier INTEGER NOT NULL, x REAL NOT NULL, z REAL NOT NULL, expires INTEGER NOT NULL
) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS chest_location ON buried_chests(region_id,pier,expires);
CREATE INDEX IF NOT EXISTS chest_map ON buried_chests(finder,region_id,expires);
CREATE INDEX IF NOT EXISTS chest_expiry ON buried_chests(expires);
-- A return point is independent of a vehicle's last legal parking spot.
CREATE TABLE IF NOT EXISTS district_returns (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  kind TEXT NOT NULL, region_id TEXT NOT NULL REFERENCES regions(id),
  site_id TEXT NOT NULL DEFAULT '', vehicle TEXT NOT NULL DEFAULT '',
  x REAL, y REAL, z REAL, yaw REAL, floor INTEGER DEFAULT 0, version INTEGER
);
CREATE TABLE IF NOT EXISTS street_parking (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  sku TEXT NOT NULL,
  region_id TEXT NOT NULL REFERENCES regions(id),
  x REAL NOT NULL, z REAL NOT NULL, yaw REAL NOT NULL,
  garage_id TEXT REFERENCES residential_sites(site_id) ON DELETE CASCADE,
  lot_id TEXT, bay INTEGER, tow_at INTEGER, towed_at INTEGER,
  PRIMARY KEY(character_id,sku)
);
CREATE INDEX IF NOT EXISTS nearby_parked_vehicles ON street_parking(region_id,x,z);
CREATE TRIGGER IF NOT EXISTS release_bike_parking AFTER DELETE ON starting_car_offers
BEGIN DELETE FROM street_parking WHERE character_id=OLD.character_id AND sku='bike'; END;
CREATE TABLE IF NOT EXISTS housing_receipts (
  character_id TEXT NOT NULL REFERENCES player_housing(character_id) ON DELETE CASCADE,
  version INTEGER NOT NULL,
  occurred_at INTEGER NOT NULL,
  description TEXT NOT NULL,
  amount_cents INTEGER NOT NULL,
  PRIMARY KEY(character_id,version)
);

-- Friend codes identify a recipient. Possession of a code never grants entry.
CREATE TABLE IF NOT EXISTS home_codes (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  code TEXT NOT NULL UNIQUE
);
CREATE TABLE IF NOT EXISTS home_access (
  owner_id TEXT NOT NULL REFERENCES player_housing(character_id) ON DELETE CASCADE,
  visitor_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  -- NULL is a permanent key. Zero is a previous invitation or a consumed pass.
  invite_until INTEGER,
  can_move INTEGER NOT NULL CHECK(can_move IN (0,1)),
  PRIMARY KEY(owner_id,visitor_id),
  CHECK(owner_id<>visitor_id)
);
CREATE INDEX IF NOT EXISTS home_keyring ON home_access(visitor_id,invite_until);

-- One persistent sleep location per character, never a claim on a bed.
-- Releasing the deed also clears sleeping residents of this address.
CREATE TABLE IF NOT EXISTS home_sleep (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  owner_id TEXT NOT NULL REFERENCES residential_sites(character_id) ON DELETE CASCADE,
  bed_id TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS home_sleep_by_house ON home_sleep(owner_id);
CREATE TRIGGER IF NOT EXISTS forget_bed_return AFTER DELETE ON home_sleep
BEGIN
  DELETE FROM district_returns WHERE character_id=OLD.character_id AND kind='home'
    AND site_id=(SELECT site_id FROM residential_sites WHERE character_id=OLD.owner_id);
END;
CREATE TRIGGER IF NOT EXISTS home_key_returned AFTER DELETE ON home_access
BEGIN DELETE FROM home_sleep WHERE owner_id=OLD.owner_id AND character_id=OLD.visitor_id; END;
CREATE TRIGGER IF NOT EXISTS home_key_downgraded AFTER UPDATE OF invite_until ON home_access
WHEN NEW.invite_until IS NOT NULL
BEGIN DELETE FROM home_sleep WHERE owner_id=NEW.owner_id AND character_id=NEW.visitor_id; END;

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

CREATE TABLE IF NOT EXISTS property_exteriors (
  home_id TEXT UNIQUE REFERENCES residential_sites(site_id) ON DELETE CASCADE,
  restaurant_id TEXT UNIQUE REFERENCES restaurants(id) ON DELETE CASCADE,
  version INTEGER NOT NULL,
  design TEXT NOT NULL,
  CHECK((home_id IS NULL)<>(restaurant_id IS NULL))
);
CREATE TABLE IF NOT EXISTS restaurant_supplies (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  sku TEXT NOT NULL,
  bay TEXT,
  PRIMARY KEY (restaurant_id, sku),
  UNIQUE (restaurant_id, bay)
);

CREATE TABLE IF NOT EXISTS restaurant_advertising (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  owner_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  monthly_cents INTEGER NOT NULL CHECK(monthly_cents BETWEEN 0 AND 150000 AND monthly_cents%5000=0),
  active_cents INTEGER NOT NULL CHECK(active_cents BETWEEN 0 AND 150000 AND active_cents%5000=0),
  renew_at INTEGER NOT NULL, changed_at INTEGER NOT NULL, prior_lift_ms REAL NOT NULL,
  revision TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS advertising_renewals ON restaurant_advertising(renew_at)
  WHERE monthly_cents>0 OR active_cents>0;
CREATE TABLE IF NOT EXISTS restaurant_employees (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL, slot_index INTEGER NOT NULL CHECK(slot_index>=0),
  employee_id TEXT, profile TEXT, revision TEXT NOT NULL,
  held_shift TEXT, held_profile TEXT,
  PRIMARY KEY (restaurant_id,role_id,slot_index),
  UNIQUE (restaurant_id,employee_id),
  CHECK ((employee_id IS NULL)=(profile IS NULL))
);
CREATE TRIGGER IF NOT EXISTS reset_restaurant_employees AFTER UPDATE OF owner_character_id,is_npc ON restaurants
WHEN OLD.owner_character_id IS NOT NEW.owner_character_id OR OLD.is_npc<>NEW.is_npc
BEGIN
  DELETE FROM restaurant_employees WHERE restaurant_id=NEW.id;
END;
CREATE TABLE IF NOT EXISTS company_access (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  salt TEXT NOT NULL, password_hash TEXT NOT NULL, grants TEXT NOT NULL
);
CREATE TRIGGER IF NOT EXISTS reset_company_access AFTER UPDATE OF owner_character_id,is_npc ON restaurants
WHEN OLD.owner_character_id IS NOT NEW.owner_character_id OR OLD.is_npc<>NEW.is_npc
BEGIN
  DELETE FROM company_access WHERE restaurant_id=NEW.id;
END;
CREATE TABLE IF NOT EXISTS company_logins (
  restaurant_id TEXT NOT NULL REFERENCES company_access(restaurant_id) ON DELETE CASCADE,
  session_id TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL, character_id TEXT NOT NULL, expires_at INTEGER NOT NULL,
  FOREIGN KEY (shift_id,character_id) REFERENCES shift_presences(service_shift_id,character_id) ON DELETE CASCADE,
  PRIMARY KEY(restaurant_id,session_id)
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
-- Ground geometry remains in floor_cells and wall_edges. Upper geometry,
-- stairs and exterior placements share a revision. Fixtures on all storeys
-- use object_instances so a move keeps the same inventory and work records.
CREATE TABLE IF NOT EXISTS commercial_sites (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  revision TEXT NOT NULL,
  plan_json TEXT NOT NULL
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
  paint_seed INTEGER NOT NULL DEFAULT 0 CHECK(paint_seed BETWEEN 0 AND 65535),
  PRIMARY KEY(character_id,sku)
);
CREATE UNIQUE INDEX IF NOT EXISTS one_commuter ON personal_vehicles(character_id) WHERE selected=1;
CREATE TABLE IF NOT EXISTS vehicle_energy (
  character_id TEXT NOT NULL,
  sku TEXT NOT NULL,
  revision INTEGER NOT NULL DEFAULT 0 CHECK(revision>=0),
  meters INTEGER NOT NULL DEFAULT 0 CHECK(meters>=0),
  PRIMARY KEY(character_id,sku),
  FOREIGN KEY(character_id,sku) REFERENCES personal_vehicles(character_id,sku) ON DELETE CASCADE
);
CREATE TABLE IF NOT EXISTS station_snacks (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  snack_id TEXT NOT NULL,
  shift_id TEXT REFERENCES service_shifts(id) ON DELETE CASCADE
);
CREATE TABLE IF NOT EXISTS vehicle_contracts (
  character_id TEXT NOT NULL, sku TEXT NOT NULL,
  edition INTEGER NOT NULL DEFAULT 0 CHECK(edition BETWEEN 0 AND 3),
  price INTEGER NOT NULL CHECK(price>=0),
  damage INTEGER NOT NULL DEFAULT 0 CHECK(damage BETWEEN 0 AND 100),
  last_impact INTEGER NOT NULL DEFAULT 0,
  payment INTEGER NOT NULL DEFAULT 0 CHECK(payment>=0),
  balance INTEGER NOT NULL DEFAULT 0 CHECK(balance>=0),
  start_period INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY(character_id,sku),
  FOREIGN KEY(character_id,sku) REFERENCES personal_vehicles(character_id,sku) ON DELETE CASCADE
);
CREATE TRIGGER IF NOT EXISTS release_street_parking AFTER DELETE ON personal_vehicles
BEGIN DELETE FROM street_parking WHERE character_id=OLD.character_id AND sku=OLD.sku; END;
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
CREATE INDEX IF NOT EXISTS restroom_cells ON floor_cells(restaurant_id) WHERE room_tag='restroom';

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
-- Most room reads follow placement order. Bar availability is checked even
-- at houses with no well, so index only the small set of matching objects.
CREATE INDEX IF NOT EXISTS object_instances_layout ON object_instances(restaurant_id,placed_at);
CREATE INDEX IF NOT EXISTS object_instances_bar ON object_instances(restaurant_id) WHERE definition_id='bar-well';

CREATE TABLE IF NOT EXISTS equipment_purchases (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  rotation INTEGER NOT NULL,
  definition_id TEXT NOT NULL,
  PRIMARY KEY(restaurant_id,rotation,definition_id)
);
CREATE TABLE IF NOT EXISTS equipment_rewards (
  shift_id TEXT PRIMARY KEY REFERENCES service_shifts(id) ON DELETE CASCADE,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  definition_id TEXT,
  claimed_at INTEGER
);
CREATE INDEX IF NOT EXISTS outstanding_equipment ON equipment_rewards(restaurant_id,definition_id) WHERE claimed_at IS NULL AND definition_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS side_batches (
  id TEXT PRIMARY KEY,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  side_id TEXT NOT NULL,
  worker_id TEXT NOT NULL,
  amount INTEGER NOT NULL CHECK(amount BETWEEN 1 AND 26),
  remaining INTEGER NOT NULL CHECK(remaining BETWEEN 1 AND amount),
  started_at INTEGER NOT NULL,
  ready_at INTEGER NOT NULL,
  held_at INTEGER,
  quality REAL NOT NULL DEFAULT 100 CHECK(quality BETWEEN 0 AND 100),
  grill_id TEXT,
  position INTEGER,
  burner INTEGER,
  storage_id TEXT,
  CHECK(storage_id IS NOT NULL OR amount<=4),
  CHECK(held_at IS NOT NULL OR (grill_id IS NOT NULL AND burner>0 AND position>0))
);
CREATE INDEX IF NOT EXISTS side_shift ON side_batches(shift_id);
CREATE UNIQUE INDEX IF NOT EXISTS side_burner ON side_batches(shift_id,grill_id,position) WHERE held_at IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS side_well ON side_batches(shift_id,storage_id,side_id) WHERE storage_id IS NOT NULL;
CREATE TABLE IF NOT EXISTS side_handling (
  pan_id TEXT PRIMARY KEY REFERENCES side_batches(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  source_id TEXT NOT NULL,
  carrier TEXT,
  mixing_until INTEGER,
  well INTEGER CHECK(well BETWEEN 1 AND 4),
  prepaid INTEGER NOT NULL DEFAULT 0 CHECK(prepaid>=0),
  supplies TEXT NOT NULL DEFAULT ''
);
CREATE UNIQUE INDEX IF NOT EXISTS side_carrier ON side_handling(shift_id,carrier) WHERE carrier IS NOT NULL;
CREATE INDEX IF NOT EXISTS side_mixing ON side_handling(shift_id,source_id) WHERE mixing_until IS NOT NULL;

-- Handhelds supplement fixed terminals. A lapsed subscription must leave
-- a usable counter and never change the occupied floor mid-shift.
DROP TRIGGER IF EXISTS replace_included_terminals;
CREATE TABLE IF NOT EXISTS handheld_pos (
  restaurant_id TEXT PRIMARY KEY,
  sku TEXT NOT NULL DEFAULT 'service-tablets' CHECK(sku='service-tablets'),
  billing_day INTEGER NOT NULL CHECK(billing_day BETWEEN 1 AND 31),
  paid_until INTEGER NOT NULL,
  auto_renew INTEGER NOT NULL CHECK(auto_renew IN (0,1)),
  FOREIGN KEY(restaurant_id,sku) REFERENCES restaurant_supplies(restaurant_id,sku) ON DELETE CASCADE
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
  crew_handoff INTEGER NOT NULL DEFAULT 0 CHECK(crew_handoff IN (0,1)),
  door_locked INTEGER NOT NULL DEFAULT 0 CHECK(door_locked IN (0,1)),
  opened_at INTEGER NOT NULL,
  dining_since INTEGER,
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

CREATE TABLE IF NOT EXISTS restaurant_bar_pay (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  share_bp INTEGER NOT NULL CHECK(share_bp BETWEEN 0 AND 10000)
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
  pending_rates_json TEXT,
  last_pay_json TEXT,
  owner_ms INTEGER NOT NULL DEFAULT 0,
  step_count INTEGER NOT NULL DEFAULT 0,
  points INTEGER NOT NULL DEFAULT 0,
  server_steps INTEGER NOT NULL DEFAULT 0,
  hands_on INTEGER NOT NULL DEFAULT 0,
  prize_hours INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY(shift_id,character_id)
);

CREATE TABLE IF NOT EXISTS furniture_merit (
  character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
  hours INTEGER NOT NULL DEFAULT 0,
  delivered INTEGER NOT NULL DEFAULT 0,
  last_shift TEXT,
  last_count INTEGER NOT NULL DEFAULT 0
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
CREATE TABLE IF NOT EXISTS furniture_lots (
  round INTEGER NOT NULL,
  collection TEXT NOT NULL,
  item_id TEXT NOT NULL,
  reserve INTEGER NOT NULL CHECK(reserve>0),
  copies INTEGER NOT NULL CHECK(copies>0),
  PRIMARY KEY(round,collection)
);
CREATE TABLE IF NOT EXISTS furniture_bids (
  round INTEGER NOT NULL,
  collection TEXT NOT NULL,
  account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  generation INTEGER NOT NULL,
  bid INTEGER NOT NULL CHECK(bid>0),
  placed_at INTEGER NOT NULL,
  result TEXT NOT NULL DEFAULT 'pending' CHECK(result IN ('pending','won','outbid','unfunded','unavailable')),
  PRIMARY KEY(round,collection,account_id),
  FOREIGN KEY(round,collection) REFERENCES furniture_lots(round,collection)
);
CREATE INDEX IF NOT EXISTS furniture_pending ON furniture_bids(round,collection,bid DESC,placed_at) WHERE result='pending';
CREATE INDEX IF NOT EXISTS furniture_history ON furniture_bids(account_id,collection,round DESC);
CREATE INDEX IF NOT EXISTS furniture_owner ON furniture_bids(character_id);

CREATE TABLE IF NOT EXISTS station_soil (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  station TEXT NOT NULL,
  label TEXT NOT NULL,
  uses INTEGER NOT NULL DEFAULT 0,
  supplies_json TEXT,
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
CREATE TABLE IF NOT EXISTS hiring_scores (
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  role_id TEXT NOT NULL,
  scored_at INTEGER NOT NULL,
  points INTEGER NOT NULL,
  samples INTEGER NOT NULL,
  PRIMARY KEY(character_id,scored_at,role_id)
) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS pending_jobs_by_worker ON employment_applications(character_id) WHERE status='pending';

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
-- Legacy shift balances and break records are read once during the
-- migration to personal health. Original history remains available.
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
CREATE TRIGGER IF NOT EXISTS end_company_login AFTER UPDATE OF left_at,joined_at,kind ON shift_presences
WHEN NEW.left_at IS NOT NULL OR NEW.kind<>'employee' OR NEW.joined_at<>OLD.joined_at
BEGIN
  DELETE FROM company_logins WHERE shift_id=OLD.service_shift_id AND character_id=OLD.character_id;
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

CREATE TABLE IF NOT EXISTS host_welcome (
  party_id TEXT PRIMARY KEY REFERENCES parties(id) ON DELETE CASCADE,
  flags INTEGER NOT NULL,
  last_at INTEGER NOT NULL,
  door_at INTEGER
);

CREATE INDEX IF NOT EXISTS market_visits ON parties(party_kind,created_at,service_shift_id);
CREATE INDEX IF NOT EXISTS party_visitor ON parties(service_shift_id,guest_character_id) WHERE guest_character_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS active_visit_deadlines ON parties(service_shift_id,created_at)
  WHERE departed_at IS NULL AND state<>'walked-out';

CREATE TABLE IF NOT EXISTS host_rotation (
  turn INTEGER PRIMARY KEY,
  party_id TEXT NOT NULL UNIQUE REFERENCES parties(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  server_id TEXT,
  greeter_id TEXT,
  last_visit_at INTEGER,
  greeter_name TEXT
);
CREATE INDEX IF NOT EXISTS host_turns ON host_rotation(shift_id,turn);
CREATE TABLE IF NOT EXISTS shift_sections (
  shift_id TEXT PRIMARY KEY REFERENCES service_shifts(id) ON DELETE CASCADE,
  revision INTEGER NOT NULL,
  assignments_json TEXT
);
CREATE TABLE IF NOT EXISTS shift_table_blocks (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  object_id TEXT NOT NULL REFERENCES object_instances(id) ON DELETE CASCADE,
  PRIMARY KEY(shift_id,object_id)
);
CREATE TABLE IF NOT EXISTS shift_second_stool_blocks (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  object_id TEXT NOT NULL REFERENCES object_instances(id) ON DELETE CASCADE,
  PRIMARY KEY(shift_id,object_id)
);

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
  setting_id TEXT,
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
  second_stool INTEGER NOT NULL DEFAULT 0,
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
  stall_index INTEGER NOT NULL DEFAULT 0 CHECK(stall_index>=0),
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

CREATE TABLE IF NOT EXISTS bar_menu (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  item TEXT NOT NULL, price INTEGER NOT NULL, enabled INTEGER NOT NULL,
  PRIMARY KEY(restaurant_id,item)
);
CREATE TABLE IF NOT EXISTS bar_stock (
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  item TEXT NOT NULL,
  loaded INTEGER NOT NULL CHECK(loaded>=0),
  reserve INTEGER NOT NULL CHECK(reserve>=0),
  incoming INTEGER NOT NULL DEFAULT 0,
  arrives_at INTEGER,
  PRIMARY KEY(restaurant_id,item)
);
CREATE TABLE IF NOT EXISTS bar_ids (
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  seat INTEGER NOT NULL,
  age INTEGER NOT NULL,
  checked_by TEXT NOT NULL,
  PRIMARY KEY(party_id,seat)
);
CREATE TABLE IF NOT EXISTS bar_id_presentations (
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  seat INTEGER NOT NULL,
  number TEXT NOT NULL,
  day INTEGER NOT NULL,
  backup INTEGER NOT NULL,
  missed INTEGER NOT NULL,
  PRIMARY KEY(party_id,seat)
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS bar_ice (
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  well TEXT NOT NULL,
  remaining INTEGER NOT NULL CHECK(remaining BETWEEN 0 AND 36),
  cracked_at INTEGER NOT NULL,
  hot_left INTEGER NOT NULL CHECK(hot_left BETWEEN 0 AND 3),
  changed INTEGER NOT NULL,
  npc_pail TEXT,
  PRIMARY KEY(shift_id,well)
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS bar_glasses (
  id TEXT PRIMARY KEY,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  seat INTEGER NOT NULL,
  source TEXT REFERENCES service_tasks(id) ON DELETE CASCADE,
  tray TEXT REFERENCES service_tasks(id) ON DELETE SET NULL,
  recipe TEXT NOT NULL,
  price INTEGER NOT NULL,
  ordered_at INTEGER NOT NULL,
  due_at INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'waiting',
  server TEXT,
  well TEXT,
  slot INTEGER,
  mixer TEXT,
  bartender INTEGER NOT NULL DEFAULT 0,
  started INTEGER,
  mixed_at INTEGER,
  score INTEGER,
  served_at INTEGER,
  attempts INTEGER NOT NULL DEFAULT 0,
  UNIQUE(source,seat)
);
CREATE INDEX IF NOT EXISTS bar_active ON bar_glasses(shift_id,status,due_at);
CREATE INDEX IF NOT EXISTS bar_party ON bar_glasses(party_id,seat);
-- A measured drink may exist before a guest does. NULL slot means that
-- the bartender is still pouring and no bottle or ice has been debited.
CREATE TABLE IF NOT EXISTS bar_prepared (
  id TEXT PRIMARY KEY,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  well TEXT NOT NULL,
  mixer TEXT NOT NULL,
  recipe TEXT NOT NULL,
  started INTEGER NOT NULL,
  slot INTEGER CHECK(slot BETWEEN 1 AND 8),
  score INTEGER,
  bartender INTEGER NOT NULL DEFAULT 0,
  UNIQUE(shift_id,well,slot)
);
CREATE UNIQUE INDEX IF NOT EXISTS bar_open_well ON bar_prepared(well) WHERE slot IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS bar_open_worker ON bar_prepared(shift_id,mixer) WHERE slot IS NULL;
CREATE INDEX IF NOT EXISTS bar_staged ON bar_prepared(well,slot) WHERE slot IS NOT NULL;
CREATE TABLE IF NOT EXISTS bar_commissions (
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
  mixer TEXT NOT NULL,
  sales_cents INTEGER NOT NULL CHECK(sales_cents>0),
  share_bp INTEGER NOT NULL CHECK(share_bp BETWEEN 0 AND 10000),
  amount_cents INTEGER NOT NULL CHECK(amount_cents BETWEEN 0 AND sales_cents),
  paid_at INTEGER,
  PRIMARY KEY(party_id,mixer)
);
CREATE INDEX IF NOT EXISTS bar_pay_by_shift ON bar_commissions(shift_id,mixer,paid_at);
CREATE UNIQUE INDEX IF NOT EXISTS bar_rail ON bar_glasses(well,slot) WHERE status='ready';
CREATE UNIQUE INDEX IF NOT EXISTS bar_mixing ON bar_glasses(well) WHERE status='mixing';
CREATE UNIQUE INDEX IF NOT EXISTS bar_worker ON bar_glasses(shift_id,mixer) WHERE status='mixing';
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

${CUT_STORAGE}
CREATE TABLE IF NOT EXISTS ingredient_lots (
  id INTEGER PRIMARY KEY,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  order_id TEXT REFERENCES protein_orders(id) ON DELETE CASCADE,
  ingredient TEXT NOT NULL CHECK (ingredient IN ('tomato','basil','onion','cheese')),
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  expires_at INTEGER,
  prep_day INTEGER,
  whole INTEGER NOT NULL DEFAULT 0,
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
CREATE TABLE IF NOT EXISTS owner_shift_reports (
  shift_id TEXT PRIMARY KEY REFERENCES service_shifts(id) ON DELETE CASCADE,
  restaurant_id TEXT NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  opening_cents INTEGER NOT NULL,
  waste_portions INTEGER NOT NULL,
  waste_cents INTEGER NOT NULL,
  closed_at INTEGER,
  statement TEXT
);
CREATE INDEX IF NOT EXISTS owner_shift_recent ON owner_shift_reports(restaurant_id,closed_at DESC);
CREATE TABLE IF NOT EXISTS npc_protein_deliveries (
  restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE,
  day INTEGER NOT NULL,
  whole_seeded INTEGER NOT NULL DEFAULT 0,
  ingredients_seeded INTEGER NOT NULL DEFAULT 0,
  menu_seeded INTEGER NOT NULL DEFAULT 0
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

-- Solo parties, including existing bookings with simulated companions, need
-- no extra rows. Only an accepted invitation creates authenticated seats.
CREATE TABLE IF NOT EXISTS dining_seats (
  party_id TEXT NOT NULL REFERENCES dining_visits(party_id) ON DELETE CASCADE,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  seat INTEGER NOT NULL CHECK(seat>0),
  responded INTEGER NOT NULL DEFAULT 0,
  done INTEGER NOT NULL DEFAULT 0,
  left_at INTEGER,
  PRIMARY KEY(party_id,seat),
  UNIQUE(party_id,character_id)
);
CREATE INDEX IF NOT EXISTS dining_member ON dining_seats(character_id,party_id);
CREATE TABLE IF NOT EXISTS dining_invitations (
  id TEXT PRIMARY KEY,
  host_party TEXT NOT NULL UNIQUE REFERENCES dining_visits(party_id) ON DELETE CASCADE,
  guest_party TEXT NOT NULL UNIQUE REFERENCES dining_visits(party_id) ON DELETE CASCADE,
  expires_at INTEGER NOT NULL
);

-- A guest can refuse several items, but has only one vote on the visit.
CREATE TABLE IF NOT EXISTS order_refusals (
  party_id TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  task_id TEXT NOT NULL REFERENCES service_tasks(id) ON DELETE CASCADE,
  item_index INTEGER NOT NULL,
  seat INTEGER NOT NULL,
  label TEXT NOT NULL,
  ordered_at INTEGER NOT NULL,
  refused_at INTEGER NOT NULL,
  credit_cents INTEGER NOT NULL,
  PRIMARY KEY(party_id,task_id,item_index)
);
CREATE INDEX IF NOT EXISTS active_item_clocks ON service_tasks(
  COALESCE(json_extract(context_json,'$.originalOrderedAt'),json_extract(context_json,'$.drinkOrderedAt'),
           json_extract(context_json,'$.calledAt'),json_extract(context_json,'$.orderedAt'),created_at))
  WHERE party_id IS NOT NULL AND (state IN ('open','claimed','deferred') OR
    (state='completed' AND json_extract(context_json,'$.waitingForPair')=1));
CREATE TABLE IF NOT EXISTS pos_checks (
  party_id TEXT PRIMARY KEY REFERENCES parties(id) ON DELETE CASCADE,
  discount_cents INTEGER NOT NULL DEFAULT 0 CHECK(discount_cents>=0),
  percent INTEGER NOT NULL DEFAULT 0 CHECK(percent IN (0,5,10,20)),
  discounted_by TEXT,
  printed_at INTEGER,
  printed_cents INTEGER
);
-- Only corrections need rows. The kitchen ticket or glass remains the
-- sole source of quantity, price, delivery status and any later refusal.
CREATE TABLE IF NOT EXISTS pos_line_moves (
  line_id TEXT PRIMARY KEY,
  origin TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  billed TEXT NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
  seat INTEGER NOT NULL CHECK(seat>0),
  revision INTEGER NOT NULL DEFAULT 1,
  worker TEXT NOT NULL,
  moved_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS pos_origin ON pos_line_moves(origin);
CREATE INDEX IF NOT EXISTS pos_billed ON pos_line_moves(billed);
CREATE TABLE IF NOT EXISTS checkin_requests (
  party_id TEXT PRIMARY KEY REFERENCES parties(id) ON DELETE CASCADE,
  worker TEXT NOT NULL,
  delivery_id TEXT NOT NULL,
  seat INTEGER NOT NULL,
  dish TEXT NOT NULL,
  kind TEXT NOT NULL CHECK(kind IN ('remake','credit')),
  credit_cents INTEGER NOT NULL,
  resolved_at INTEGER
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
CREATE INDEX IF NOT EXISTS diner_payments ON ledger_entries(reference_id,character_id)
  WHERE category IN ('meal-order','meal-refund');
CREATE INDEX IF NOT EXISTS advertising_charges ON ledger_entries(restaurant_id,created_at)
  WHERE category='advertising';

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
CREATE INDEX IF NOT EXISTS dispenser_slots ON service_tasks(json_extract(context_json,'$.dispenserId'))
  WHERE state IN ('open','claimed') AND activity_id='server-delivery-seat-match'
  AND json_extract(context_json,'$.drinkCarried') IS NOT 1;
CREATE INDEX IF NOT EXISTS host_seatings ON service_tasks(service_shift_id,completed_at,party_id)
  WHERE activity_id='host-busser-arrival-dialogue';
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
      // Before pooling, a character's displayed cash included the same shared
      // amount on every row. Only the private portions are additive. Removing
      // the old column in this transaction makes the transfer a one-time upgrade.
      const reserves=db.prepare("SELECT 1 FROM pragma_table_info('characters') WHERE name='personal_cents'").get();
      db.exec(`
        CREATE TABLE IF NOT EXISTS account_wallets (
          account_id TEXT PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
          cash_cents INTEGER NOT NULL
        );
        INSERT OR IGNORE INTO account_wallets(account_id,cash_cents)
          SELECT account_id,${reserves?"cash_cents-personal_cents":"cash_cents"}
          FROM characters ORDER BY created_at,rowid;
      `);
      if(reserves)db.exec(`
        DROP TRIGGER IF EXISTS roster_reserve_guard;
        DROP TRIGGER IF EXISTS roster_reserve_created;
        DROP TRIGGER IF EXISTS roster_reserve_returned;
        DROP TRIGGER IF EXISTS roster_cash_changed;
        DROP TRIGGER IF EXISTS wallet_cash_changed;
        DROP TRIGGER IF EXISTS roster_wallet_required;
        UPDATE account_wallets SET cash_cents=cash_cents+COALESCE((
          SELECT SUM(personal_cents) FROM characters WHERE account_id=account_wallets.account_id),0);
        ALTER TABLE characters DROP COLUMN personal_cents;
        UPDATE characters SET cash_cents=(
          SELECT cash_cents FROM account_wallets WHERE account_id=characters.account_id);
      `);
      if(legacy) {
        db.exec(`CREATE TABLE roster_upgrade (${CHARACTER_COLUMNS})`);
        const names=db.prepare("SELECT name FROM pragma_table_info('characters')").all().map(r=>'"'+String(r.name).replaceAll('"','""')+'"').join(",");
        db.exec(`INSERT INTO roster_upgrade (${names}) SELECT ${names} FROM characters;
          DROP TABLE characters;
          ALTER TABLE roster_upgrade RENAME TO characters;`);
      }
      if(!db.prepare("SELECT 1 FROM pragma_table_info('characters') WHERE name='retired_period'").get())
        db.exec("ALTER TABLE characters ADD COLUMN retired_period INTEGER");
      if(!db.prepare("SELECT 1 FROM pragma_table_info('sessions') WHERE name='character_id'").get())
        db.exec("ALTER TABLE sessions ADD COLUMN character_id TEXT REFERENCES characters(id) ON DELETE CASCADE");
      // Pay and purchase paths can still target a character by id. Every
      // character mirrors exactly the same cash, including on the last cent.
      db.exec(`
        CREATE INDEX IF NOT EXISTS roster_account ON characters(account_id,created_at);
        UPDATE sessions SET character_id=(SELECT id FROM characters WHERE account_id=sessions.account_id AND retired_period IS NULL
          ORDER BY created_at,rowid LIMIT 1) WHERE character_id IS NULL;
        CREATE TRIGGER IF NOT EXISTS roster_cash_changed AFTER UPDATE OF cash_cents ON characters
          WHEN NEW.cash_cents<>OLD.cash_cents BEGIN
          UPDATE account_wallets SET cash_cents=NEW.cash_cents
            WHERE account_id=NEW.account_id AND cash_cents<>NEW.cash_cents;
        END;
        CREATE TRIGGER IF NOT EXISTS wallet_cash_valid BEFORE UPDATE OF cash_cents ON account_wallets
          WHEN NEW.cash_cents<0 OR typeof(NEW.cash_cents)<>'integer'
          BEGIN SELECT RAISE(ABORT,'Invalid shared balance'); END;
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
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_presences') WHERE name='elevation'").get())
    db.exec("ALTER TABLE shift_presences ADD COLUMN elevation REAL NOT NULL DEFAULT 0");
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
  const fill = db.prepare("INSERT OR IGNORE INTO character_attributes(character_id,attribute_id,value) SELECT id,?,5 FROM characters WHERE retired_period IS NULL");
  // Stamina already has its final ID. Keep any existing allocation intact.
  for (const stat of new Set(["stamina",...Object.values(replacements)])) fill.run(stat);
}

// Only learned ranks affect level. Personal XP, including duty, meals, rest
// and commute bonuses, earns flexible points without inflating class XP.
function trackCharacterLevels(db:Database,reg:ContentRegistry) {
  const catalog=catalogSkills(reg);
  db.exec(`CREATE TEMP TABLE rank_catalog(skill TEXT PRIMARY KEY,cap INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS level_milestones(
      character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE, awarded INTEGER NOT NULL);`);
  const add=db.prepare("INSERT INTO rank_catalog VALUES(?,?)");
  for(const skill of catalog)add.run(skill,skillRankLimit(skill));
  const sync=`UPDATE characters SET level=MAX(1,COALESCE((SELECT SUM(MIN(c.cap,owned.total)) FROM (
    SELECT skill,SUM(ranks) total FROM (
      SELECT skill_id skill,ranks FROM skill_unlocks WHERE character_id=characters.id
      UNION ALL SELECT perk,ranks FROM action_perks WHERE character_id=characters.id
    ) GROUP BY skill
  ) owned JOIN rank_catalog c ON c.skill=owned.skill),0))`;
  db.exec(`CREATE TEMP TRIGGER level_rewards AFTER UPDATE OF xp,level ON main.characters
    WHEN NEW.xp>=1000 AND (NEW.xp/1000<>OLD.xp/1000 OR NEW.xp=OLD.xp)
      AND NEW.xp/1000>COALESCE((SELECT awarded FROM level_milestones WHERE character_id=NEW.id),0)
      AND EXISTS(SELECT 1 FROM starting_builds WHERE character_id=NEW.id)
    BEGIN
      INSERT INTO level_milestones SELECT NEW.id,0 WHERE NOT EXISTS(SELECT 1 FROM level_milestones WHERE character_id=NEW.id);
      UPDATE characters SET skill_points=skill_points+MAX(0,NEW.xp/1000-
        (SELECT awarded FROM level_milestones WHERE character_id=NEW.id)) WHERE id=NEW.id;
      UPDATE level_milestones SET awarded=MAX(awarded,NEW.xp/1000) WHERE character_id=NEW.id;
    END;`);
  const revision="class-web-v1:"+reg.manifest.contentHash;
  if(db.prepare("INSERT INTO application_meta VALUES('skill_point_levels',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value WHERE value<>excluded.value").run(revision).changes)
    db.exec(sync);
  for(const [label,table] of [["action","action_perks"],["starter","skill_unlocks"]]){
    db.exec(`CREATE TEMP TRIGGER ${label}_level_insert AFTER INSERT ON main.${table} BEGIN
        ${sync} WHERE id=NEW.character_id;
      END;
      CREATE TEMP TRIGGER ${label}_level_update AFTER UPDATE ON main.${table} BEGIN
        ${sync} WHERE id IN (OLD.character_id,NEW.character_id);
      END;
      CREATE TEMP TRIGGER ${label}_level_delete AFTER DELETE ON main.${table} BEGIN
        ${sync} WHERE id=OLD.character_id;
      END;`);
  }
}

// Track changes in unit count in the transaction that acquires or releases
// the item. Equipping, moving, parking or selecting it never adds a unit.
function trackPersonalOwnership(db:Database) {
  db.function("ownership_time_ms",()=>Date.now());
  if(!db.prepare("SELECT 1 FROM pragma_table_info('personal_ownership') WHERE name='monthly_cents'").get())
    db.exec("ALTER TABLE personal_ownership ADD COLUMN monthly_cents INTEGER");
  const first=db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('personal_ownership_v1','1')").run().changes;
  for(const [table,source,key] of [
    ["style_items","style","item_id"],["character_inventory","gear","item_id"],["personal_vehicles","vehicle","sku"]
  ] as const) {
    const stack=source==="gear";
    // Existing stacks have an acquisition date. Older style and garage
    // records have no purchase time, so carry them in as opening balances.
    if(first)db.exec(`INSERT INTO personal_ownership
      SELECT character_id,'${source}',${key},${stack?"acquired_at,quantity":"0,1"},NULL FROM ${table}`);
    db.exec(`
      CREATE TEMP TRIGGER ${source}_acquired AFTER INSERT ON main.${table} BEGIN
        INSERT INTO personal_ownership VALUES(NEW.character_id,'${source}',NEW.${key},
          ${stack?"NEW.acquired_at,NEW.quantity":"ownership_time_ms(),1"},NULL);
      END;
      CREATE TEMP TRIGGER ${source}_released AFTER DELETE ON main.${table}
      WHEN EXISTS(SELECT 1 FROM personal_ownership WHERE character_id=OLD.character_id) BEGIN
        INSERT INTO personal_ownership VALUES(OLD.character_id,'${source}',OLD.${key},
          ownership_time_ms(),-${stack?"OLD.quantity":"1"},NULL);
      END;`);
  }
  db.exec(`CREATE TEMP TRIGGER gear_quantity AFTER UPDATE OF quantity ON main.character_inventory
    WHEN NEW.quantity<>OLD.quantity BEGIN
      INSERT INTO personal_ownership VALUES(NEW.character_id,'gear',NEW.item_id,
        NEW.updated_at,NEW.quantity-OLD.quantity,NULL);
    END;`);
}

function trackAccountWeeks(db:Database) {
  const today=worldDate().ordinal;
  transaction(db,()=>{
    db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('account_solvency_since',?)")
      .run(String(today));
    if(!db.prepare("SELECT 1 FROM pragma_table_info('account_wallets') WHERE name='empty_since'").get()){
      db.exec(`ALTER TABLE account_wallets ADD COLUMN empty_since INTEGER;
        ALTER TABLE account_wallets ADD COLUMN broke_weeks INTEGER NOT NULL DEFAULT 0;`);
      // A prior per-worker save was entirely broke only from the last
      // worker's zero crossing. Never import treasury or monthly strikes.
      if(db.prepare("SELECT 1 FROM pragma_table_info('careers') WHERE name='wallet_empty_since'").get()){
        db.exec(`UPDATE account_wallets SET empty_since=(
            SELECT MAX(a.wallet_empty_since) FROM characters c LEFT JOIN careers a ON a.character_id=c.id
            WHERE c.account_id=account_wallets.account_id HAVING COUNT(*)=COUNT(a.wallet_empty_since))
          WHERE cash_cents=0`);
      }
    }
    db.exec(`UPDATE account_wallets SET empty_since=NULL,broke_weeks=0
      WHERE cash_cents>0 AND (empty_since IS NOT NULL OR broke_weeks<>0)`);
    db.prepare("UPDATE account_wallets SET empty_since=? WHERE cash_cents=0 AND empty_since IS NULL").run(today);
  });
  db.exec(`CREATE TEMP TRIGGER account_funds_changed AFTER UPDATE OF cash_cents ON main.account_wallets
    WHEN (NEW.cash_cents=0)<>(OLD.cash_cents=0) BEGIN
      UPDATE account_wallets SET broke_weeks=0,empty_since=CASE WHEN NEW.cash_cents=0 THEN
        (SELECT MAX(CAST(value AS INTEGER)) FROM application_meta
          WHERE key IN ('accounting_day','account_solvency_since')) END
      WHERE account_id=NEW.account_id;
    END;`);
}

const revisions:Migration[]=[journalMigration,{
  revision:2,id:"self-service-account-history",install:installAccountExport,
  verify(db){
    db.prepare("SELECT account_id,action,occurred_at,public_reason FROM moderation_events LIMIT 0").all();
    db.prepare("SELECT account_id,session_id,started_at,cursor,section,after_row FROM account_exports LIMIT 0").all();
  }
}];
export function verifyCurrentWorld(db:Database){
  preflightWorld(db,revisions);
  if(db.prepare("PRAGMA user_version").get()?.user_version!==revisions.length)
    throw new Error("An older save needs an isolated upgrade before verification.");
}
export function createDatabase(path: string, registry: ContentRegistry): Database {
  if (path !== ":memory:") mkdirSync(dirname(path), { recursive: true });
  const db = new DatabaseSync(path);
  try{
    preflightWorld(db,revisions);
    return initializeDatabase(db,registry);
  }catch(error){
    db.close();
    throw error;
  }
}

function initializeDatabase(db:Database,registry:ContentRegistry):Database{
  db.exec(SCHEMA);
  // Street y is a height in metres, separate from the private indoor floor index.
  if(!db.prepare("SELECT 1 FROM pragma_table_info('district_returns') WHERE name='y'").get())
    db.exec("ALTER TABLE district_returns ADD COLUMN y REAL");
  if(!db.prepare("SELECT 1 FROM pragma_table_info('character_vitals')").get()){
    transaction(db,()=>db.exec(`
      DROP TRIGGER IF EXISTS interrupt_recovery;
      CREATE TABLE character_vitals (
        character_id TEXT PRIMARY KEY REFERENCES characters(id) ON DELETE CASCADE,
        body REAL NOT NULL CHECK(body>=0), focus REAL NOT NULL CHECK(focus>=0),
        changed INTEGER NOT NULL, recovery_at INTEGER NOT NULL, care_until INTEGER NOT NULL DEFAULT 0,
        physical_cost REAL NOT NULL DEFAULT 0, mental_cost REAL NOT NULL DEFAULT 0
      );
      INSERT INTO character_vitals(character_id,body,focus,changed,recovery_at)
        SELECT worker,body,focus,depleted_at,depleted_at+86400000 FROM worker_recovery;
      INSERT OR IGNORE INTO character_vitals(character_id,body,focus,changed,recovery_at,physical_cost,mental_cost)
        SELECT worker,body,focus,changed,changed+86400000,physical_cost,mental_cost
        FROM shift_vitals ORDER BY changed DESC,rowid DESC;
    `));
  }
  if(!db.prepare("SELECT 1 FROM pragma_table_info('street_parking') WHERE name='lot_id'").get()){
    transaction(db,()=>{
      db.exec(`ALTER TABLE street_parking ADD COLUMN lot_id TEXT;
        ALTER TABLE street_parking ADD COLUMN bay INTEGER;
        ALTER TABLE street_parking ADD COLUMN tow_at INTEGER;
        ALTER TABLE street_parking ADD COLUMN towed_at INTEGER;`);
      // Old saves have no stop time. Give existing unattended lane stops
      // a full grace period from upgrade, leaving legal parking untouched.
      const due=Date.now()+TOW_DELAY;
      const set=db.prepare("UPDATE street_parking SET tow_at=? WHERE character_id=? AND sku=?");
      for(const row of db.prepare(`SELECT * FROM street_parking WHERE garage_id IS NULL AND sku<>'bike'
        AND NOT EXISTS(SELECT 1 FROM district_returns r WHERE r.character_id=street_parking.character_id
          AND r.kind='street' AND r.vehicle=street_parking.sku)`).all()){
        if(inTravelLane({x:Number(row.x),z:Number(row.z),yaw:Number(row.yaw)}))set.run(due,row.character_id!,row.sku!);
      }
    });
  }
  db.exec(`CREATE UNIQUE INDEX IF NOT EXISTS public_parking_space ON street_parking(region_id,lot_id,bay) WHERE lot_id IS NOT NULL;
    CREATE INDEX IF NOT EXISTS due_street_tows ON street_parking(tow_at) WHERE tow_at IS NOT NULL;`);
  // Keep the original pickup block and all existing home/garage identities.
  if(!db.prepare("SELECT 1 FROM pragma_table_info('district_dealers') WHERE name='branch'").get()){
    transaction(db,()=>db.exec(`
      ALTER TABLE district_dealers RENAME TO previous_dealers;
      ${DEALER_SCHEMA}
      INSERT INTO district_dealers(region_id,first_lot) SELECT region_id,first_lot FROM previous_dealers;
      DROP TABLE previous_dealers;`));
  }
  const parcels=db.prepare("SELECT sql FROM sqlite_schema WHERE type='table' AND name='residential_parcels'").get()!;
  if(!String(parcels.sql).includes("'corner'")){
    transaction(db,()=>db.exec(`
      ALTER TABLE residential_parcels RENAME TO previous_parcels;
      ${PARCEL_SCHEMA}
      INSERT INTO residential_parcels(site_id,shape) SELECT site_id,shape FROM previous_parcels;
      DROP TABLE previous_parcels;`));
  }
  // Widen the tenure constraint in place. Preserve addresses, keys, receipts
  // and garages that would otherwise cascade on dropping the old parent.
  const homes=db.prepare("SELECT sql FROM sqlite_schema WHERE type='table' AND name='player_housing'").get()!;
  if(!String(homes.sql).includes("'family'")){
    db.exec("PRAGMA foreign_keys=OFF");
    try {
      transaction(db,()=>{
        db.exec(`
          CREATE TEMP TABLE preserved_homes AS SELECT * FROM player_housing;
          DROP TABLE player_housing;
          ${HOUSING_SCHEMA}
          INSERT INTO player_housing SELECT * FROM preserved_homes;
          DROP TABLE preserved_homes;`);
        if(db.prepare("PRAGMA foreign_key_check").get())throw new Error("Housing migration could not preserve all references.");
      });
    } finally { db.exec("PRAGMA foreign_keys=ON"); }
  }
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
  if (!db.prepare("SELECT 1 FROM pragma_table_info('residential_sites') WHERE name='address'").get())
    db.exec("ALTER TABLE residential_sites ADD COLUMN address TEXT");
  if(!db.prepare("SELECT 1 FROM pragma_table_info('residential_sites') WHERE name='unit_floor'").get()){
    // Replace the ground-only unique index without changing any site,
    // owner, key, visit or parking reference. Keep legacy enlarged homes
    // exclusive. Only current, single-storey flat footprints can stack.
    db.exec("PRAGMA foreign_keys=OFF");
    try{
      transaction(db,()=>{
        db.exec(`CREATE TEMP TABLE previous_sites AS SELECT * FROM residential_sites;
          DROP TABLE residential_sites;
          ${SITE_SCHEMA}
          INSERT INTO residential_sites(character_id,region_id,area,lot,site_id,address)
            SELECT character_id,region_id,area,lot,site_id,address FROM previous_sites;
          DROP TABLE previous_sites;`);
        const update=db.prepare("UPDATE residential_sites SET unit_floor=? WHERE site_id=?");
        for(const site of db.prepare(`SELECT s.*,h.listing_id FROM residential_sites s JOIN player_housing h USING(character_id)
          WHERE s.area='city' AND h.listing_id IN ('studio','loft')
          AND NOT EXISTS(SELECT 1 FROM residential_parcels p WHERE p.site_id=s.site_id)
          AND NOT EXISTS(SELECT 1 FROM property_exteriors f WHERE f.home_id=s.site_id)
          AND json_valid(h.layout_json) AND NOT coalesce(json_extract(h.layout_json,'$.buildSite'),0)
          AND coalesce(json_array_length(h.layout_json,'$.upperFloors'),0)=0
          AND json_extract(h.layout_json,'$.width')=CASE h.listing_id WHEN 'studio' THEN 12 ELSE 14 END
          AND json_extract(h.layout_json,'$.height')=CASE h.listing_id WHEN 'studio' THEN 8 ELSE 9 END`).all()){
          const unit=apartmentUnit(site.listing_id,site.area,String(site.region_id),Number(site.lot))!;
          update.run(unit.apartmentFloor,site.site_id!);
        }
        if(db.prepare("PRAGMA foreign_key_check").get())throw new Error("Apartment migration could not preserve all site references.");
      });
    }finally{db.exec("PRAGMA foreign_keys=ON");}
  }
  if (!db.prepare("SELECT 1 FROM pragma_table_info('host_rotation') WHERE name='last_visit_at'").get())
    db.exec("ALTER TABLE host_rotation ADD COLUMN last_visit_at INTEGER");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('training_tables') WHERE name='next_step'").get())
    db.exec("ALTER TABLE training_tables ADD COLUMN next_step TEXT");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_vitals') WHERE name='body_at'").get())
    db.exec("ALTER TABLE shift_vitals ADD COLUMN body_at INTEGER");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_dishware') WHERE name='setting_id'").get())
    db.exec("ALTER TABLE shift_dishware ADD COLUMN setting_id TEXT");
  // Existing saves already added their delivered plates at drop-off.
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurant_reviews') WHERE name='friend_gain_bp'").get())
    db.exec("ALTER TABLE restaurant_reviews ADD COLUMN friend_gain_bp INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurants') WHERE name='friend_bonus_bp'").get())
    db.exec("ALTER TABLE restaurants ADD COLUMN friend_bonus_bp INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurants') WHERE name='inspection_warning_until'").get())
    db.exec("ALTER TABLE restaurants ADD COLUMN inspection_warning_until INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurants') WHERE name='npc_staff'").get())
    db.exec("ALTER TABLE restaurants ADD COLUMN npc_staff INTEGER NOT NULL DEFAULT 1 CHECK(npc_staff IN (0,1))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurants') WHERE name='light_level'").get())
    db.exec("ALTER TABLE restaurants ADD COLUMN light_level INTEGER NOT NULL DEFAULT 2 CHECK(light_level IN (0,1,2))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('restaurants') WHERE name='playlist'").get())
    db.exec("ALTER TABLE restaurants ADD COLUMN playlist TEXT NOT NULL DEFAULT 'mix'");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('parties') WHERE name='special_guest'").get())
    db.exec("ALTER TABLE parties ADD COLUMN special_guest TEXT NOT NULL DEFAULT 'regular' CHECK(special_guest IN ('regular','critic','friend'))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('parties') WHERE name='unbussed_covers'").get())
    db.exec("ALTER TABLE parties ADD COLUMN unbussed_covers INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('parties') WHERE name='served_soil'").get())
    db.exec("ALTER TABLE parties ADD COLUMN served_soil INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('guest_restroom') WHERE name='stall_index'").get())
    db.exec("ALTER TABLE guest_restroom ADD COLUMN stall_index INTEGER NOT NULL DEFAULT 0 CHECK(stall_index>=0)");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('station_soil') WHERE name='supplies_json'").get())
    db.exec("ALTER TABLE station_soil ADD COLUMN supplies_json TEXT");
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
  if (!db.prepare("SELECT 1 FROM pragma_table_info('npc_protein_deliveries') WHERE name='menu_seeded'").get())
    db.exec("ALTER TABLE npc_protein_deliveries ADD COLUMN menu_seeded INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='seating_limit'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN seating_limit INTEGER NOT NULL DEFAULT 8 CHECK (seating_limit IN (0,3,8))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='last_seating_minutes'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN last_seating_minutes INTEGER NOT NULL DEFAULT 0 CHECK(last_seating_minutes IN (0,2,5))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='manual_close'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN manual_close INTEGER NOT NULL DEFAULT 0 CHECK(manual_close IN (0,1))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='crew_handoff'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN crew_handoff INTEGER NOT NULL DEFAULT 0 CHECK(crew_handoff IN (0,1))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='dining_since'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN dining_since INTEGER");
  if(!db.prepare("SELECT 1 FROM pragma_table_info('object_instances') WHERE name='equipment_rank'").get())
    db.exec("ALTER TABLE object_instances ADD COLUMN equipment_rank INTEGER NOT NULL DEFAULT 1 CHECK(equipment_rank BETWEEN 1 AND 10)");
  if(!db.prepare("SELECT 1 FROM pragma_table_info('object_instances') WHERE name='drawer_kind'").get())
    db.exec("ALTER TABLE object_instances ADD COLUMN drawer_kind TEXT CHECK(drawer_kind IN ('protein','produce'))");
  if(!db.prepare("SELECT 1 FROM pragma_table_info('object_instances') WHERE name='level'").get())
    db.exec("ALTER TABLE object_instances ADD COLUMN level INTEGER NOT NULL DEFAULT 0 CHECK(level BETWEEN 0 AND 3)");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('service_shifts') WHERE name='door_locked'").get())
    db.exec("ALTER TABLE service_shifts ADD COLUMN door_locked INTEGER NOT NULL DEFAULT 0 CHECK(door_locked IN (0,1))");
  if(!db.prepare("SELECT 1 FROM pragma_table_info('bar_glasses') WHERE name='bartender'").get())
    db.exec("ALTER TABLE bar_glasses ADD COLUMN bartender INTEGER NOT NULL DEFAULT 0");
  if(!db.prepare("SELECT 1 FROM pragma_table_info('party_group_tables') WHERE name='second_stool'").get())
    db.exec("ALTER TABLE party_group_tables ADD COLUMN second_stool INTEGER NOT NULL DEFAULT 0");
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
  if(!db.prepare("SELECT 1 FROM pragma_table_info('shift_work') WHERE name='pending_rates_json'").get())
    db.exec("ALTER TABLE shift_work ADD COLUMN pending_rates_json TEXT");
  if(!db.prepare("SELECT 1 FROM pragma_table_info('shift_work') WHERE name='hands_on'").get())
    transaction(db,()=>db.exec(`ALTER TABLE shift_work ADD COLUMN hands_on INTEGER NOT NULL DEFAULT 0;
      ALTER TABLE shift_work ADD COLUMN prize_hours INTEGER NOT NULL DEFAULT 0;`));
  // Existing task-paid sessions have already paid their workers. Their
  // last heartbeat is released at startup with no retroactive hourly pay.
  if (!db.prepare("SELECT 1 FROM pragma_table_info('duty_slots') WHERE name='hourly_cents'").get())
    db.exec("ALTER TABLE duty_slots ADD COLUMN hourly_cents INTEGER NOT NULL DEFAULT 0");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('protein_lots') WHERE name='expires_at'").get())
    db.exec("ALTER TABLE protein_lots ADD COLUMN expires_at INTEGER");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('ingredient_lots') WHERE name='whole'").get()
    || !db.prepare("SELECT 1 FROM pragma_table_info('protein_lots') WHERE name='hand_cut'").get()
    || !db.prepare("SELECT 1 FROM pragma_table_info('protein_whole_lots') WHERE name='expires_at'").get())
    transaction(db,()=>migrateFreshness(db,Date.now()));
  if(!db.prepare("SELECT 1 FROM pragma_table_info('ingredient_lots') WHERE name='prep_day'").get())
    transaction(db,()=>migrateProduceDays(db));
  const cutSchema=String(db.prepare("SELECT sql FROM sqlite_schema WHERE name='protein_lots'").get()!.sql);
  if(cuts.some(c=>!cutSchema.includes("'"+c.protein+"'"))){
    // Replace only the three narrow CHECK constraints. Keep lot IDs,
    // freshness, prep receipts, orders and any portions held for diners.
    transaction(db,()=>{
      const tables=["protein_lots","protein_whole_lots","protein_prep_runs"];
      for(const table of tables)db.exec(`ALTER TABLE ${table} RENAME TO old_${table}`);
      db.exec("DROP INDEX protein_drawer; DROP INDEX protein_whole_stock;");
      db.exec(CUT_STORAGE);
      for(const table of tables){
        const columns=db.prepare(`PRAGMA table_info(${table})`).all().map(c=>c.name).join(",");
        const valid=table==="protein_lots"?" WHERE thickness IN (-12,-6,0,6,12)":"";
        db.exec(`INSERT INTO ${table} SELECT ${columns} FROM old_${table}${valid}; DROP TABLE old_${table}`);
      }
    });
  }
  // Add location counts after the legacy cut-table rebuild. Portions never
  // change lot when they move between cold storage and the service line.
  for(const [table,total] of [["protein_lots","portions"],["ingredient_lots","quantity"]] as const)
    if(!db.prepare(`SELECT 1 FROM pragma_table_info('${table}') WHERE name='drawer_qty'`).get())
      db.exec(`ALTER TABLE ${table} ADD COLUMN drawer_qty INTEGER NOT NULL DEFAULT 0 CHECK(drawer_qty BETWEEN 0 AND ${total})`);
  db.exec(`
    CREATE TABLE IF NOT EXISTS kitchen_drawers (
      restaurant_id TEXT PRIMARY KEY REFERENCES restaurants(id) ON DELETE CASCADE
    );
    CREATE TABLE IF NOT EXISTS stock_carries (
      shift_id TEXT NOT NULL REFERENCES service_shifts(id) ON DELETE CASCADE,
      worker_id TEXT NOT NULL,
      protein_lot INTEGER REFERENCES protein_lots(id) ON DELETE CASCADE,
      produce_lot INTEGER REFERENCES ingredient_lots(id) ON DELETE CASCADE,
      count INTEGER NOT NULL CHECK(count > 0),
      CHECK((protein_lot IS NULL) <> (produce_lot IS NULL))
    );
    CREATE INDEX IF NOT EXISTS carry_worker ON stock_carries(shift_id,worker_id);
    CREATE INDEX IF NOT EXISTS carry_protein ON stock_carries(protein_lot);
    CREATE INDEX IF NOT EXISTS carry_produce ON stock_carries(produce_lot);
  `);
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
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_presences') WHERE name='away_from_table'").get()) {
    db.exec("ALTER TABLE shift_presences ADD COLUMN away_from_table INTEGER NOT NULL DEFAULT 0");
  }
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_presences') WHERE name='serving_tray'").get()) {
    db.exec("ALTER TABLE shift_presences ADD COLUMN serving_tray TEXT CHECK(serving_tray IN ('small','large'))");
  }
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_presences') WHERE name='ice_pail'").get())
    db.exec("ALTER TABLE shift_presences ADD COLUMN ice_pail TEXT CHECK(ice_pail IN ('hot','ice'))");
  if (!db.prepare("SELECT 1 FROM pragma_table_info('shift_presences') WHERE name='tray_at'").get()) {
    db.exec("ALTER TABLE shift_presences ADD COLUMN tray_at TEXT");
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
  migrateRoster(db);
  // Existing shift reports have a final duty, total and count. Import them
  // once. New work is timestamped at each action and keeps the actual role.
  transaction(db,()=>{
    if(!db.prepare("INSERT OR IGNORE INTO application_meta VALUES('hiring_scores_v1','1')").run().changes)return;
    const now=Date.now();
    db.prepare(`INSERT INTO hiring_scores(character_id,role_id,scored_at,points,samples)
      SELECT p.character_id,p.role_id,COALESCE(p.left_at,p.last_seen_at),SUM(w.points),SUM(w.step_count)
      FROM shift_work w JOIN shift_presences p ON p.character_id=w.character_id AND p.service_shift_id=w.shift_id
      JOIN service_shifts s ON s.id=w.shift_id JOIN characters c ON c.id=w.character_id
      WHERE w.step_count>0 AND p.kind='employee' AND p.role_id IS NOT NULL AND s.service_mode<>'training'
        AND c.retired_period IS NULL AND COALESCE(p.left_at,p.last_seen_at) BETWEEN ? AND ?
      GROUP BY 1,2,3`).run(now-30*86400000,now);
  });
  transaction(db,()=>migrateVehicleTerms(db,registry));
  transaction(db,()=>{
    if(!db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('vehicle_prices_dec2026','1')").run().changes)return;
    db.exec(`UPDATE personal_vehicles SET monthly_cents=ROUND(monthly_cents/10.0);
      UPDATE starting_car_terms SET monthly_cents=ROUND(monthly_cents/10.0);
      UPDATE starting_car_offers SET price_cents=ROUND(price_cents/10.0);
      UPDATE vehicle_contracts SET price=ROUND(price/10.0), payment=ROUND(payment/10.0), balance=ROUND(balance/10.0);`);
    if(db.prepare("SELECT 1 FROM pragma_table_info('personal_ownership') WHERE name='monthly_cents'").get())
      db.exec("UPDATE personal_ownership SET monthly_cents=ROUND(monthly_cents/10.0) WHERE source='vehicle'");
  });
  transaction(db,()=>{retainApartmentSites(db);ensureAddresses(db);});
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
  trackAccountWeeks(db);
  // A pre-existing world can have unsettled career months before personal upkeep launched.
  db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('personal_upkeep_since',?)").run(String(worldDate().period));
  transaction(db,()=>migrateStyles(db));
  transaction(db,()=>migrateOwnerRole(db));
  if(registry.roleById.has("bartender"))
    db.exec("INSERT OR IGNORE INTO role_progress(character_id,role_id) SELECT id,'bartender' FROM characters WHERE retired_period IS NULL");
  transaction(db,()=>{
    trackCharacterLevels(db,registry);
    installBonuses(db);
    installPhone(db);
    // Only finished characters qualify. Keep existing devices, groceries and meal timers intact.
    if(db.prepare("INSERT OR IGNORE INTO application_meta(key,value) VALUES('starter_phone','1')").run().changes){
      db.exec(`INSERT INTO households(character_id,phone,provisions)
        SELECT character_id,5,'{}' FROM starting_builds WHERE true
        ON CONFLICT(character_id) DO UPDATE SET phone=5,revision=revision+1 WHERE households.phone=0`);
    }
    db.exec(`CREATE TABLE IF NOT EXISTS commerce_orders(
      account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
      request TEXT NOT NULL, PRIMARY KEY(account_id,request)) WITHOUT ROWID;`);
  });
  transaction(db,()=>{
    const now=Date.now(),today=worldDate(now).ordinal;
    migrateEditionIds(db,registry,today);
    // The existing day keys now identify eight-hour rounds. Move only an
    // open daily sale, keeping its bids, tie order and direct-sale receipts.
    // Older days sort before the new rounds and retain their original terms.
    const {round}=auctionWindow(now);
    if(db.prepare(`INSERT INTO world_shop_days(day,item_id,price_cents,stock_limit)
      SELECT ?,item_id,price_cents,MIN(stock_limit,?) FROM world_shop_days WHERE day=?`)
      .run(round,AUCTION_COPIES,today).changes){
      db.prepare("UPDATE world_bids SET day=? WHERE day=?").run(round,today);
      db.prepare("UPDATE world_shop_purchases SET day=? WHERE day=?").run(round,today);
      db.prepare("DELETE FROM world_shop_days WHERE day=?").run(today);
    }
  });
  transaction(db,()=>trackPersonalOwnership(db));
  // Reopened saves have persistent asset triggers that require ownership_time_ms.
  db.exec("UPDATE object_instances SET drawer_kind='produce' WHERE definition_id='prep-table-refrigerated' AND drawer_kind IS NULL");
  transaction(db,()=>{migratePersonalGear(db,registry);installHouseStock(db);installStationTimers(db,registry);});
  transaction(db,()=>{
    if(!db.prepare("INSERT OR IGNORE INTO application_meta VALUES ('commercial_fixtures_v1','1')").run().changes)return;
    // Prior upper-storey artwork already has an open ownership period.
    // Keep the original acquired_at when the normal purchase trigger runs.
    const previous=db.prepare(`DELETE FROM house_assets WHERE restaurant_id=? AND source='object_instances'
      AND unit=? AND released_at IS NULL RETURNING acquired_at`);
    const restore=db.prepare(`UPDATE house_assets SET acquired_at=? WHERE source='object_instances'
      AND unit=? AND released_at IS NULL`);
    const insert=db.prepare(`INSERT INTO object_instances
      (id,restaurant_id,definition_id,grid_x,grid_y,rotation,placed_at,updated_at,level) VALUES (?,?,?,?,?,?,?,?,?)`);
    const update=db.prepare("UPDATE commercial_sites SET plan_json=?,revision=? WHERE restaurant_id=?");
    const now=Date.now();
    for(const row of db.prepare("SELECT restaurant_id,plan_json FROM commercial_sites").all()){
      const plan=JSON.parse(String(row.plan_json)) as import("./commercial-site-record.js").CommercialSite;
      if(!plan.upper.some(f=>f.objects.length))continue;
      for(const [i,floor] of plan.upper.entries()){
        for(const o of floor.objects){
          const old=previous.get(row.restaurant_id!,o.id);
          insert.run(o.id,row.restaurant_id!,o.definitionId,o.x,o.y,o.rotation,old?.acquired_at??now,now,i+1);
          if(old)restore.run(old.acquired_at!,o.id);
        }
        floor.objects=[];
      }
      update.run(JSON.stringify(plan),newId("plan"),row.restaurant_id!);
    }
  });
  seedWorld(db, registry);
  migrateWorld(db,revisions);
  // Live poses belong to this server connection. No simulation tick, persistent
  // motion writes or ghost players on restart. Clear departures atomically with
  // the corresponding session, shift or home transition (including rollbacks).
  db.exec(`
    CREATE TEMP TABLE home_visitors (
      character_id TEXT PRIMARY KEY, owner_id TEXT NOT NULL, session_id TEXT NOT NULL,
      visit_id TEXT NOT NULL, expires_at INTEGER NOT NULL,
      floor INTEGER NOT NULL DEFAULT 0, floor_count INTEGER NOT NULL DEFAULT 1,
      map_width INTEGER NOT NULL, map_height INTEGER NOT NULL,
      x REAL NOT NULL, y REAL NOT NULL, yaw REAL NOT NULL,
      display_name TEXT NOT NULL, appearance TEXT NOT NULL, activity TEXT,
      gathering INTEGER NOT NULL DEFAULT 0
    );
    CREATE INDEX temp.home_room ON home_visitors(owner_id);
    CREATE INDEX temp.home_expiry ON home_visitors(expires_at);
    -- City doors share the street's world coordinates and city_returns.
    -- A compact map marker here would steal the player's next arrival.
    CREATE TEMP TRIGGER remember_entry AFTER INSERT ON home_visitors WHEN NEW.visit_id NOT LIKE 'city-%' BEGIN
      DELETE FROM district_returns WHERE character_id=NEW.character_id;
      INSERT INTO district_returns(character_id,kind,region_id,site_id,x,z,yaw,floor,version)
        SELECT NEW.character_id,'home',s.region_id,s.site_id,NEW.x,NEW.y,NEW.yaw,NEW.floor,h.version
        FROM residential_sites s JOIN player_housing h ON h.character_id=s.character_id WHERE s.character_id=NEW.owner_id;
    END;
    CREATE TEMP TRIGGER remember_exit AFTER DELETE ON home_visitors WHEN OLD.visit_id NOT LIKE 'city-%' BEGIN
      UPDATE district_returns SET x=OLD.x,z=OLD.y,yaw=OLD.yaw,floor=OLD.floor
        WHERE character_id=OLD.character_id AND kind='home'
          AND site_id=(SELECT site_id FROM residential_sites WHERE character_id=OLD.owner_id);
    END;
    CREATE TEMP TRIGGER close_home AFTER DELETE ON main.player_housing BEGIN
      DELETE FROM home_visitors WHERE owner_id=OLD.character_id;
    END;
    CREATE TEMP TRIGGER release_home AFTER UPDATE OF tenure ON main.player_housing WHEN NEW.tenure IS NULL BEGIN
      DELETE FROM home_visitors WHERE owner_id=OLD.character_id;
    END;
    CREATE TEMP TRIGGER sign_out_home AFTER DELETE ON main.sessions BEGIN
      DELETE FROM home_visitors WHERE session_id=OLD.id;
    END;
    CREATE TEMP TRIGGER switch_home_character AFTER UPDATE OF character_id ON main.sessions BEGIN
      DELETE FROM home_visitors WHERE session_id=OLD.id;
    END;
    CREATE TEMP TRIGGER end_visit_on_reset AFTER UPDATE OF generation ON main.careers BEGIN
      DELETE FROM home_visitors WHERE character_id=OLD.character_id;
    END;
    CREATE TEMP TRIGGER visit_to_shift AFTER INSERT ON main.shift_presences WHEN NEW.left_at IS NULL BEGIN
      DELETE FROM home_visitors WHERE character_id=NEW.character_id;
      DELETE FROM district_returns WHERE character_id=NEW.character_id;
      INSERT INTO district_returns(character_id,kind,region_id,site_id)
        SELECT NEW.character_id,'restaurant',r.region_id,r.id FROM restaurants r
        JOIN service_shifts s ON s.restaurant_id=r.id WHERE s.id=NEW.service_shift_id;
    END;
    CREATE TEMP TRIGGER visit_to_previous_shift AFTER UPDATE OF left_at ON main.shift_presences WHEN NEW.left_at IS NULL BEGIN
      DELETE FROM home_visitors WHERE character_id=NEW.character_id;
      DELETE FROM district_returns WHERE character_id=NEW.character_id;
      INSERT INTO district_returns(character_id,kind,region_id,site_id)
        SELECT NEW.character_id,'restaurant',r.region_id,r.id FROM restaurants r
        JOIN service_shifts s ON s.restaurant_id=r.id WHERE s.id=NEW.service_shift_id;
    END;
  `);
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
          const inserted=insertRestaurant.run(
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
          if(inserted.changes)openLocalKitchen(db,restaurant.id,region.id,restaurant.concept);
        }
      }
    }
    syncSites(db);
    seedVenues(db);
    closeNpcJobs(db);
    replaceFlagship(db,now);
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
