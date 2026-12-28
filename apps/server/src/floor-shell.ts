import type {ContentRegistry} from "./content.js";
import type {Database} from "./types.js";
import {prepareOnce} from "./statements.js";
import {commercialSite} from "./commercial-site-record.js";
import {recoveryLayout} from "./recovery-spots.js";

export function readShell(db:Database,id:string){
  return {
    cells:db.prepare("SELECT grid_x AS x, grid_y AS y, surface_id AS surfaceId, room_tag AS roomTag, walkable FROM floor_cells WHERE restaurant_id = ? ORDER BY grid_y, grid_x").all(id),
    walls:db.prepare("SELECT id, grid_x AS x, grid_y AS y, edge, wall_style_id AS wallStyleId, opening_type AS openingType, rotation FROM wall_edges WHERE restaurant_id = ? ORDER BY grid_y, grid_x").all(id),
  };
}

type Shell=ReturnType<typeof readShell> & {
  revision?:string;
  arrivals?:{x:number;y:number}[];
  physical?:{fixtures:string,registry:ContentRegistry,plan:ReturnType<typeof recoveryLayout>};
};
const rooms=new WeakMap<Database,Map<string,Shell>>();

// Pay for geometry changes on edits instead of serializing thousands of
// cells at every read. A random stamp is transactional, so rolling back
// and making a different edit cannot replay a cached revision number.
// SQLite's data_version also invalidates after another connection commits.
const currentRevision=prepareOnce(`SELECT data_version || '/' ||
  coalesce((SELECT stamp FROM temp.floor_revision WHERE house=?),'') revision
  FROM pragma_data_version`);
function watchGeometry(db:Database){
  for(const name of ["floor_revision","fixture_revision"])
    db.exec(`CREATE TEMP TABLE ${name}(house TEXT PRIMARY KEY,stamp TEXT NOT NULL) WITHOUT ROWID`);
  // A cleared parcel can have parking and patio edits without any tile
  // writes. Those placements change crew access and collision too.
  for(const table of ["floor_cells","wall_edges","object_instances","commercial_sites"]){
    // A worn appliance may change bin placement, but never re-tile the room.
    const revision=table==="object_instances"?"fixture_revision":"floor_revision";
    const invalidate=(row:string)=>`INSERT INTO ${revision} VALUES(${row}.restaurant_id,hex(randomblob(16)))
      ON CONFLICT(house) DO UPDATE SET stamp=excluded.stamp;`;
    db.exec(`
      CREATE TEMP TRIGGER ${table}_added AFTER INSERT ON main.${table} BEGIN ${invalidate("NEW")} END;
      CREATE TEMP TRIGGER ${table}_removed AFTER DELETE ON main.${table} BEGIN ${invalidate("OLD")} END;
      CREATE TEMP TRIGGER ${table}_edited AFTER UPDATE ON main.${table} BEGIN ${invalidate("NEW")} END;
      CREATE TEMP TRIGGER ${table}_moved AFTER UPDATE OF restaurant_id ON main.${table}
        WHEN OLD.restaurant_id<>NEW.restaurant_id BEGIN ${invalidate("OLD")} END;`);
  }
}

export function serviceShell(db:Database,id:string):Shell{
  let floors=rooms.get(db);
  if(!floors){
    // A first read inside a transaction can roll back creation of temp
    // triggers. Leave that read uncached and install on the first safe read.
    if(db.isTransaction)return readShell(db,id);
    watchGeometry(db);
    floors=new Map();
    rooms.set(db,floors);
  }
  const revision=String(currentRevision(db).get(id)!.revision);
  const prior=floors.get(id);
  if(prior?.revision===revision)return prior;
  const shell={...readShell(db,id),revision};
  // Exposed snapshot rows are read-only. Builder reads always get fresh rows.
  for(const c of shell.cells)Object.freeze(c);
  for(const w of shell.walls)Object.freeze(w);
  if(floors.size>=12)floors.delete(floors.keys().next().value!);
  floors.set(id,shell);
  return shell;
}

// Preserve nearest-opening order with ties in floor row order. The shell
// revision changes on edits to doors or walkability, including rollbacks.
export function entryCells(db:Database,id:string){
  const shell=serviceShell(db,id);
  if(shell.arrivals)return shell.arrivals;
  const primary=commercialSite(db,id)?.entrance;
  const doors=primary?[{x:Math.floor(primary.x),y:Math.floor(primary.y)}]:shell.walls.filter(w=>["door","service-door","arch"].includes(String(w.openingType)))
    .map(w=>({x:Number(w.x),y:Number(w.y)}));
  if(!doors.length)doors.push({x:0,y:0});
  const cells=[];
  for(const cell of shell.cells){
    if(!cell.walkable)continue;
    const x=Number(cell.x),y=Number(cell.y);
    let distance=Infinity;
    for(const door of doors)distance=Math.min(distance,Math.abs(x-door.x)+Math.abs(y-door.y));
    cells.push({x:x+.5,y:y+.5,distance});
  }
  shell.arrivals=cells.sort((a,b)=>a.distance-b.distance);
  return shell.arrivals;
}

// Collision and work stations must agree on the cold room and loading pad.
// Sliding tables and bins are applied separately from the permanent fixtures.
export function physicalPlan(shell:Shell,registry:ContentRegistry,layout:Record<string,unknown> & {objects:Record<string,unknown>[]}){
  const fixtures=JSON.stringify([layout.width,layout.height,layout.entrance,
    layout.objects.map(o=>[o.id,o.definitionId,o.x,o.y,o.level,o.rotation,o.rank])]);
  if(shell.physical?.fixtures!==fixtures || shell.physical.registry!==registry){
    const plan=recoveryLayout(layout,registry);
    for(const tile of plan.cells)Object.freeze(tile);
    for(const wall of plan.walls)Object.freeze(wall);
    Object.freeze(plan.cells);
    Object.freeze(plan.walls);
    shell.physical={fixtures,registry,plan};
  }
  return shell.physical.plan;
}
