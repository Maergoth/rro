import type { FurnitureDefinition, Snapshot } from "./types.js";
import { canHeat } from "./burners.js";

type Point = { x: number; y: number };
export interface CheckSpot extends Point {
  id: string;
  label: string;
  kind: "table" | "kitchen";
  markerX: number;
  markerY: number;
}

const directions = [[1, 0], [0, 1], [-1, 0], [0, -1]] as const;
const edges = ["east", "south", "west", "north"];
const openings = ["door", "service-door", "arch"];

function center(cell: number, width: number): Point {
  return { x: cell % width + 0.5, y: Math.floor(cell / width) + 0.5 };
}

// Return the waypoints after the current position. Keep the first and last
// partial tiles on the route so a manual stop between cell centers is safe.
export function walkPath(
  from: Point, to: Point, width: number, height: number,
  canTraverse: (fromX: number, fromY: number, toX: number, toY: number) => boolean,
): Point[] | null {
  const inside = (p: Point) => p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;
  if (!Number.isInteger(width) || !Number.isInteger(height) || !inside(from) || !inside(to)) return null;
  const start = Math.floor(from.y) * width + Math.floor(from.x);
  const goal = Math.floor(to.y) * width + Math.floor(to.x);
  const first = center(start, width), last = center(goal, width);
  if (!canTraverse(from.x, from.y, from.x, from.y)) return null;
  if (start === goal) {
    if (from.x === to.x && from.y === to.y) return [];
    return canTraverse(from.x, from.y, to.x, to.y) ? [{ x: to.x, y: to.y }] : null;
  }
  if (!canTraverse(from.x, from.y, first.x, first.y) || !canTraverse(last.x, last.y, to.x, to.y)) return null;

  // A* on cell centers. A cardinal edge crosses exactly one boundary; going
  // diagonally between cells could skip either wall bordering the corner.
  const count = width * height;
  const cost = new Float64Array(count).fill(Infinity);
  const estimate = new Float64Array(count);
  const via = new Int32Array(count);
  const open = new Set([start]);
  cost[start] = 0;
  while (open.size) {
    let current = -1;
    for (const cell of open) {
      if (current < 0 || estimate[cell]! < estimate[current]! ||
          (estimate[cell] === estimate[current] && cost[cell]! > cost[current]!)) current = cell;
    }
    if (current === goal) {
      const path: Point[] = [];
      if (last.x !== to.x || last.y !== to.y) path.push({ x: to.x, y: to.y });
      for (let cell = goal; cell !== start; cell = via[cell]!) path.push(center(cell, width));
      if (first.x !== from.x || first.y !== from.y) path.push(first);
      return path.reverse();
    }
    open.delete(current);
    const { x, y } = center(current, width);
    const steps = cost[current]! + 1;
    for (const [dx, dy] of directions) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= width || ny >= height) continue;
      const next = current + dx + dy * width;
      if (steps >= cost[next]! || !canTraverse(x, y, nx, ny)) continue;
      cost[next] = steps;
      estimate[next] = steps + Math.abs(nx - last.x) + Math.abs(ny - last.y);
      via[next] = current;
      open.add(next);
    }
  }
  return null;
}

type Layout = {
  width: number; height: number;
  cells: (Point & { walkable: number; roomTag: string })[];
  walls: (Point & { edge: string; openingType: string })[];
  objects: (Point & { definitionId: string; rotation: number; state?:string; wear?:number })[];
};
type Anchor = { markerX: number; markerY: number; approaches: number[] };

// Work only from the public floor and occupied tables. Calls, deadlines and
// staff knowledge must never change which destinations appear on the map.
export function checkSpots(
  state: Snapshot,
  furnitureById: ReadonlyMap<string, FurnitureDefinition>,
  previous: readonly CheckSpot[] = [],
): CheckSpot[] {
  const { width, height, cells, walls, objects } = state.layout as Layout;
  if (!width || !height) return [];
  const index = (x: number, y: number) => x >= 0 && x < width && y >= 0 && y < height ? y * width + x : -1;
  const free = new Uint8Array(width * height);
  const room: string[] = [];
  for (const cell of cells) {
    const n = index(cell.x, cell.y);
    if (cell.walkable) free[n] = 1;
    room[n] = cell.roomTag;
  }
  const fixtures = objects.flatMap(obj => {
    const def = furnitureById.get(obj.definitionId);
    if (!def) return [];
    const turned = obj.rotation === 90 || obj.rotation === 270;
    const w = turned ? def.height : def.width, h = turned ? def.width : def.height;
    for (let y = obj.y; y < obj.y + h; y++) {
      for (let x = obj.x; x < obj.x + w; x++) free[index(x, y)] = 0;
    }
    return [{ x: obj.x, y: obj.y, w, h, def, working:canHeat(obj.state??"operational",obj.wear??0) }];
  });

  // Treat one-sided wall records as blocking both ways, like live movement.
  const blocked = new Uint8Array(width * height);
  let entrance = -1, priority = Infinity;
  for (const wall of walls) {
    const n = index(wall.x, wall.y);
    const opening = openings.indexOf(wall.openingType);
    if (opening >= 0) {
      if (free[n] && opening < priority) { entrance = n; priority = opening; }
      continue;
    }
    const side = edges.indexOf(wall.edge);
    const dir = directions[side];
    if (!dir) continue;
    blocked[n] = blocked[n]! | (1 << side);
    const neighbor = index(wall.x + dir[0], wall.y + dir[1]);
    if (neighbor >= 0) blocked[neighbor] = blocked[neighbor]! | (1 << ((side + 2) % 4));
  }
  const reached = new Uint8Array(width * height);
  function component(start: number) {
    const group = [start];
    reached[start] = 1;
    for (const n of group) {
      for (const [side, [dx, dy]] of directions.entries()) {
        if (blocked[n]! & (1 << side)) continue;
        const next = index(n % width + dx, Math.floor(n / width) + dy);
        if (free[next] && !reached[next]) { reached[next] = 1; group.push(next); }
      }
    }
    return group;
  }
  // A shell without a usable door may have an isolated corner. Use the
  // largest connected floor area instead of stacking all parties there.
  let reachable: number[] = [];
  if (entrance >= 0) reachable = component(entrance);
  else {
    for (let n = 0; n < free.length; n++) {
      if (!free[n] || reached[n]) continue;
      const group = component(n);
      if (group.length > reachable.length) reachable = group;
    }
    reached.fill(0);
    for (const n of reachable) reached[n] = 1;
  }
  if (!reachable.length) return [];

  // A worker stands at an open edge of a rotated footprint. Prefer the
  // middle of that edge and leave other sides free for adjacent tables.
  const tables: Anchor[] = [];
  const stations: (Anchor & { rank: number })[] = [];
  for (const { x, y, w, h, def, working } of fixtures) {
    const dining = def.category === "Dining" && !def.id.includes("chair");
    if (!dining && def.category !== "Kitchen") continue;
    const markerX = x + w / 2, markerY = y + h / 2;
    const approaches: number[] = [];
    function add(cx: number, cy: number, toward: number) {
      const n = index(cx, cy);
      if (reached[n] && !(blocked[n]! & (1 << toward))) approaches.push(n);
    }
    for (let i = 0; i < w; i++) { add(x + i, y + h, 3); add(x + i, y - 1, 1); }
    for (let j = 0; j < h; j++) { add(x + w, y + j, 2); add(x - 1, y + j, 0); }
    if (!approaches.length) continue;
    const distance = (n: number) => (n % width + 0.5 - markerX) ** 2 + (Math.floor(n / width) + 0.5 - markerY) ** 2;
    approaches.sort((a, b) => distance(a) - distance(b));
    if (dining) tables.push({ markerX, markerY, approaches });
    else if (working) stations.push({ markerX, markerY, approaches, rank: def.burners ? 0 : def.id.includes("prep") ? 1 : 2 });
  }
  stations.sort((a, b) => a.rank - b.rank);

  const tableAccess = new Set(tables.flatMap(table => table.approaches));
  const occupied = new Set<number>();
  const spots: CheckSpot[] = [];
  const assign = (id: string, label: string, kind: CheckSpot["kind"], n: number, marker?: Anchor) => {
    const { x, y } = center(n, width);
    occupied.add(n);
    spots.push({ id, label, kind, x, y, markerX: marker?.markerX ?? x, markerY: marker?.markerY ?? y });
  };
  // Overflow parties and empty shells still need distinct check points.
  // Spread markers by up to four cells before preferring the room's center.
  function fallback(kitchen: boolean) {
    let best = reachable[0]!, highest = -Infinity;
    for (const n of reachable) {
      const { x, y } = center(n, width);
      let space = 16;
      for (const spot of spots) space = Math.min(space, (spot.markerX - x) ** 2 + (spot.markerY - y) ** 2);
      const preferred = room[n] === (kitchen ? "kitchen" : "dining");
      const distance = ((x / width) - (kitchen ? .8 : .32)) ** 2 + (y / height - .45) ** 2;
      const reserve = kitchen && tableAccess.has(n) ? 25 : 0;
      const score = space + (preferred ? 4 : 0) - distance - reserve - (occupied.has(n) ? 100 : 0);
      if (score > highest) { best = n; highest = score; }
    }
    return best;
  }
  const kitchen = stations[0];
  const stationSide = kitchen?.approaches.find(n => !tableAccess.has(n)) ?? kitchen?.approaches[0];
  assign("kitchen", "Kitchen", "kitchen", stationSide ?? fallback(true), kitchen);

  // The service supplies its last assignment. A departure must not move
  // another worker's destination, even when the remaining party was overflow.
  const waiting = new Map(state.parties.map(p => [String(p.id), String(p.tableLabel)]));
  for (const old of previous) {
    const label = waiting.get(old.id);
    if (!label) continue;
    const n = index(Math.floor(old.x), Math.floor(old.y));
    if (!reached[n] || occupied.has(n)) continue;
    const i = tables.findIndex(t => t.markerX === old.markerX && t.markerY === old.markerY && t.approaches.includes(n));
    if (i < 0 && (old.x !== old.markerX || old.y !== old.markerY)) continue;
    assign(old.id, label, "table", n, i < 0 ? undefined : tables.splice(i, 1)[0]);
    waiting.delete(old.id);
  }
  for (const [id, label] of waiting) {
    let marker: Anchor | undefined, n: number | undefined;
    while (tables.length && n === undefined) {
      marker = tables.shift();
      n = marker?.approaches.find(cell => !occupied.has(cell));
    }
    if (n === undefined) assign(id, label, "table", fallback(false));
    else assign(id, label, "table", n, marker);
  }
  return spots;
}
