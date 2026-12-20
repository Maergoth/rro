import {carryMeal} from "./meal-delivery.js";
import { randomInt } from "node:crypto";
import { ApiError, type Database } from "./types.js";
import { mains } from "./menu.js";
import {menuPrice,recipeItem,type Board} from "./menu-board.js";

export const CALL_WAIT_MS = 120_000;
const available = new Set(["server-beverage-discovery","server-menu-interview","server-seat-order",
  "cook-knife-prep","cook-heat-control","chef-plate-inspection","server-delivery-seat-match","server-two-bite-check","server-dessert-check-read"]);

const pending=new WeakMap<Database,ReturnType<Database["prepare"]>>();
export function pendingOrder(db:Database, partyId:string) {
  let query=pending.get(db);
  if(!query){
    query=db.prepare(`SELECT context_json FROM service_tasks WHERE party_id=? AND state IN ('open','claimed')
      AND json_extract(context_json,'$.reorderStage') IS NOT NULL LIMIT 1`);
    pending.set(db,query);
  }
  const task=query.get(partyId);
  if (!task) return null;
  const {menuId, quantity, calledAt, respondBy, answeredAt, reorderStage} = JSON.parse(String(task.context_json));
  return {main:menuId, quantity, calledAt, respondBy, answeredAt, stage:reorderStage};
}

export function orderStatus(db:Database, party:any) {
  const reorder = pendingOrder(db, party.id);
  const status={canReorder: !reorder && available.has(party.service_phase), reorder};
  if(!party.guest_character_id || !party.offered_json)return status;
  const board:Board|undefined=party.guest_board?JSON.parse(party.guest_board):undefined;
  return {...status,mainChoices:(JSON.parse(party.offered_json) as string[]).map(id=>{
    const item=recipeItem(id,board)!;
    return {id,label:item.label,artId:item.id,cents:Math.max(800,menuPrice(id,board))};
  })};
}

export function callDetails(db:Database, party:any, main:unknown, quantity:unknown=1) {
  const order = db.prepare("SELECT offered_json,json_extract(guest_voice,'$.board') board FROM party_orders WHERE party_id=?").get(party.id);
  const dish=mains.find(choice=>choice.id===main);
  if (!dish) throw new ApiError(400,"Choose a valid main.");
  if (!order || !JSON.parse(String(order.offered_json)).includes(main))
    throw new ApiError(409,"That dish was not offered when you arrived.");
  if (quantity !== 1) throw new ApiError(400,"Choose one item per guest.");
  if (!available.has(party.service_phase)) throw new ApiError(409,"Order more after the greeting and before payment.");
  if (pendingOrder(db, party.id)) throw new ApiError(409,"An additional order is already outstanding.");
  const calledAt = Date.now();
  const board:Board|undefined=order.board?JSON.parse(String(order.board)):undefined;
  return {
    reorderStage:"call", menuId:dish.id, quantity, unitCents:Math.max(800,menuPrice(dish.id,board)),
    ...(board?{board}:{}),
    calledAt, respondBy:calledAt+CALL_WAIT_MS, answeredAt:0,
    senseRoll:randomInt(1,101), senseSalt:randomInt(1,2**31),
  };
}

// Carry only the order details between stations, never a previous worker's skill,
// current minigame, plate price or response roll.
export function nextOrderStep(context:Record<string,unknown>, reorderStage:string) {
  const {menuId, quantity, unitCents, calledAt, respondBy, answeredAt} = context;
  const {requestSeat,board,servingDetails,orderSide,omitTomato,course,orderedTemperature,servingRequest}=context;
  return {menuId, quantity, unitCents, calledAt, respondBy, answeredAt, reorderStage,...carryMeal(context),
    ...(board?{board}:{}),
    ...(requestSeat?{requestSeat,servingDetails,orderSide,omitTomato,course,orderedTemperature,servingRequest,
      ...(context.extra?{extra:context.extra,part:context.part}:{}),tomato:context.tomato??false}:{})};
}

export function answerCall(context:Record<string,unknown>, now:number, due:number) {
  if (context.reorderStage !== "call" || context.answeredAt) return due;
  context.answeredAt = now;
  // The ordinary intake timer starts once. Time for cooking is separate.
  return now + 75_000;
}
