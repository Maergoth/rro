import type {ContentRegistry} from "./content.js";
import type {Database} from "./types.js";
import {recoveryLayout} from "./recovery-spots.js";

export function readShell(db:Database,id:string){
  return {
    cells:db.prepare("SELECT grid_x AS x, grid_y AS y, surface_id AS surfaceId, room_tag AS roomTag, walkable FROM floor_cells WHERE restaurant_id = ? ORDER BY grid_y, grid_x").all(id),
    walls:db.prepare("SELECT id, grid_x AS x, grid_y AS y, edge, wall_style_id AS wallStyleId, opening_type AS openingType, rotation FROM wall_edges WHERE restaurant_id = ? ORDER BY grid_y, grid_x").all(id),
  };
}

type Shell=ReturnType<typeof readShell> & {
  cellKey?:string;
  wallKey?:string;
  physical?:{fixtures:string,registry:ContentRegistry,plan:ReturnType<typeof recoveryLayout>};
};
const rooms=new WeakMap<Database,Map<string,Shell>>();

// Transferring 3,128 individual SQLite rows per snapshot dominates large
// rooms. Compare the exact geometry in SQLite order, including same-tick
// edits and rollbacks. No timestamp invalidation or persistent cache tables.
export function serviceShell(db:Database,id:string):Shell{
  let floors=rooms.get(db);
  if(!floors){floors=new Map();rooms.set(db,floors);}
  const state=db.prepare(`SELECT
      (SELECT json_group_array(json_array(grid_x,grid_y,surface_id,room_tag,walkable))
        FROM floor_cells WHERE restaurant_id=?) cells,
      (SELECT json_group_array(json_array(id,grid_x,grid_y,edge,wall_style_id,opening_type,rotation))
        FROM wall_edges WHERE restaurant_id=?) walls`).get(id,id)!;
  const cellKey=String(state.cells),wallKey=String(state.walls);
  const prior=floors.get(id);
  if(prior?.cellKey===cellKey && prior.wallKey===wallKey)return prior;
  const shell={...readShell(db,id),cellKey,wallKey};
  // Exposed snapshot rows are read-only. Builder reads always get fresh rows.
  for(const c of shell.cells)Object.freeze(c);
  for(const w of shell.walls)Object.freeze(w);
  if(floors.size>=12)floors.delete(floors.keys().next().value!);
  floors.set(id,shell);
  return shell;
}

// Collision and work stations must agree on the cold room and loading pad.
// Sliding tables and bins are applied separately from the permanent fixtures.
export function physicalPlan(shell:Shell,registry:ContentRegistry,layout:Record<string,unknown> & {objects:Record<string,unknown>[]}){
  const fixtures=JSON.stringify([layout.width,layout.height,layout.entrance,
    layout.objects.map(o=>[o.id,o.definitionId,o.x,o.y,o.rotation,o.rank])]);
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
