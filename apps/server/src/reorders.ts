import { randomInt } from "node:crypto";
import { ApiError, type Database } from "./types.js";
import { mains } from "./menu.js";

export const CALL_WAIT_MS = 120_000;
const available = new Set(["server-beverage-discovery","server-menu-interview","server-seat-order",
  "cook-knife-prep","cook-heat-control","chef-plate-inspection","server-delivery-seat-match","server-two-bite-check","server-dessert-check-read"]);

export function pendingOrder(db:Database, partyId:string) {
  const task = db.prepare(`SELECT context_json FROM service_tasks WHERE party_id=? AND state IN ('open','claimed')
    AND json_extract(context_json,'$.reorderStage') IS NOT NULL LIMIT 1`).get(partyId);
  if (!task) return null;
  const {menuId, quantity, calledAt, respondBy, answeredAt, reorderStage} = JSON.parse(String(task.context_json));
  return {main:menuId, quantity, calledAt, respondBy, answeredAt, stage:reorderStage};
}

export function orderStatus(db:Database, party:any) {
  const reorder = pendingOrder(db, party.id);
  return {canReorder: !reorder && available.has(party.service_phase), reorder};
}

export function callDetails(db:Database, party:any, main:unknown, quantity:unknown) {
  const order = db.prepare("SELECT offered_json,bulk FROM party_orders WHERE party_id=?").get(party.id);
  const dish=mains.find(choice=>choice.id===main);
  if (!dish) throw new ApiError(400,"Choose a valid main.");
  if (!order || !JSON.parse(String(order.offered_json)).includes(main))
    throw new ApiError(409,"That dish was not offered when you arrived.");
  if (quantity !== 1 && quantity !== 2) throw new ApiError(400,"Choose a quantity of one or two.");
  if (quantity === 2 && !order.bulk) throw new ApiError(409,"Double orders are unavailable at this table.");
  if (!available.has(party.service_phase)) throw new ApiError(409,"Order more after the greeting and before payment.");
  if (pendingOrder(db, party.id)) throw new ApiError(409,"An additional order is already outstanding.");
  const lead = db.prepare(`SELECT claimed_by_character_id AS id FROM service_tasks
    WHERE party_id=? AND activity_id='server-contextual-greeting' AND state='completed' LIMIT 1`).get(party.id);
  const calledAt = Date.now();
  return {
    reorderStage:"call", menuId:dish.id, quantity, unitCents:Math.max(800,dish.cents),
    calledAt, respondBy:calledAt+CALL_WAIT_MS, answeredAt:0,
    assignedServerId:lead?.id ?? null, senseRoll:randomInt(1,101), senseSalt:randomInt(1,2**31),
  };
}

// Carry only the order details between stations, never a previous worker's skill,
// current minigame, plate price or response roll.
export function nextOrderStep(context:Record<string,unknown>, reorderStage:string) {
  const {menuId, quantity, unitCents, calledAt, respondBy, answeredAt, assignedServerId} = context;
  return {menuId, quantity, unitCents, calledAt, respondBy, answeredAt, assignedServerId, reorderStage};
}

export function answerCall(context:Record<string,unknown>, now:number, due:number) {
  if (context.reorderStage !== "call" || context.answeredAt) return due;
  context.answeredAt = now;
  // The ordinary intake timer starts once. Time for cooking is separate.
  return now + 75_000;
}
