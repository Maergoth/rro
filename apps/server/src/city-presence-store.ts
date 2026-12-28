import {prepareOnce} from "./statements.js";
import type {Database} from "./types.js";

const initialized=new WeakSet<Database>();

// The same region IDs exist in the compact districts. Neither their
// coordinates nor their parking or return rows are valid at city scale.
export function ensureCityPresence(db:Database){
  if(initialized.has(db))return;
  db.exec(`
    CREATE TABLE IF NOT EXISTS city_returns (
      character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
      region_id TEXT NOT NULL REFERENCES regions(id) ON DELETE CASCADE,
      revision TEXT NOT NULL,
      x REAL NOT NULL, y REAL NOT NULL, z REAL NOT NULL, yaw REAL NOT NULL,
      PRIMARY KEY(character_id,region_id)
    );
    CREATE TABLE IF NOT EXISTS city_parking (
      character_id TEXT NOT NULL, sku TEXT NOT NULL,
      region_id TEXT NOT NULL REFERENCES regions(id) ON DELETE CASCADE,
      revision TEXT NOT NULL,
      x REAL NOT NULL, z REAL NOT NULL, yaw REAL NOT NULL,
      PRIMARY KEY(character_id,sku,region_id),
      FOREIGN KEY(character_id,sku) REFERENCES personal_vehicles(character_id,sku) ON DELETE CASCADE
    );
    CREATE INDEX IF NOT EXISTS city_parked_nearby ON city_parking(region_id,revision,x,z);
    CREATE TABLE IF NOT EXISTS city_current (
      character_id TEXT PRIMARY KEY,
      region_id TEXT NOT NULL,
      FOREIGN KEY(character_id,region_id) REFERENCES city_returns(character_id,region_id) ON DELETE CASCADE
    );
    -- Compact returns have no clock. The latest actual arrival wins in
    -- database write order. Starting a shift keeps its approach street.
    CREATE TRIGGER IF NOT EXISTS compact_arrival AFTER INSERT ON district_returns BEGIN
      DELETE FROM city_current WHERE character_id=NEW.character_id AND
        (NEW.kind<>'restaurant' OR NEW.region_id<>region_id);
    END;
    CREATE TRIGGER IF NOT EXISTS compact_change AFTER UPDATE OF kind,region_id ON district_returns BEGIN
      DELETE FROM city_current WHERE character_id=NEW.character_id AND
        (NEW.kind<>'restaurant' OR NEW.region_id<>region_id);
    END;
    CREATE TRIGGER IF NOT EXISTS reset_city_returns AFTER UPDATE OF generation ON careers
      WHEN NEW.generation<>OLD.generation BEGIN
      DELETE FROM city_returns WHERE character_id=OLD.character_id;
      DELETE FROM city_parking WHERE character_id=OLD.character_id;
    END;
  `);
  if(!db.isTransaction)initialized.add(db);
}

export const saveReturn=prepareOnce(`INSERT INTO city_returns(character_id,region_id,revision,x,y,z,yaw)
  VALUES(?,?,?,?,?,?,?) ON CONFLICT(character_id,region_id) DO UPDATE SET revision=excluded.revision,
  x=excluded.x,y=excluded.y,z=excluded.z,yaw=excluded.yaw`);
export const readReturn=prepareOnce(`SELECT x,y,z,yaw FROM city_returns
  WHERE character_id=? AND region_id=? AND revision=?`);
export const resumeCity=prepareOnce(`INSERT INTO city_current(character_id,region_id) VALUES(?,?)
  ON CONFLICT(character_id) DO UPDATE SET region_id=excluded.region_id`);
export function latestCity(db:Database,id:string,revision:string){
  ensureCityPresence(db);
  return db.prepare(`SELECT region_id FROM city_current JOIN city_returns USING(character_id,region_id)
    WHERE character_id=? AND revision=?`).get(id,revision)?.region_id;
}
export const saveCar=prepareOnce(`INSERT INTO city_parking(character_id,sku,region_id,revision,x,z,yaw)
  VALUES(?,?,?,?,?,?,?) ON CONFLICT(character_id,sku,region_id) DO UPDATE SET revision=excluded.revision,
  x=excluded.x,z=excluded.z,yaw=excluded.yaw`);
export const readCar=prepareOnce(`SELECT x,z,yaw FROM city_parking
  WHERE character_id=? AND sku=? AND region_id=? AND revision=?`);
export const nearbyCars=prepareOnce(`SELECT p.character_id AS id,p.sku AS vehicle,p.x,p.z,p.yaw,
    v.paint_seed AS paintSeed,COALESCE(c.damage,0) AS damage
  FROM city_parking p JOIN personal_vehicles v USING(character_id,sku)
  JOIN characters who ON who.id=p.character_id LEFT JOIN vehicle_contracts c USING(character_id,sku)
  WHERE p.region_id=? AND p.revision=? AND p.x BETWEEN ? AND ? AND p.z BETWEEN ? AND ?
    AND p.character_id<>? AND v.selected=1 AND who.retired_period IS NULL`);
