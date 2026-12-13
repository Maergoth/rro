import { createHash, randomInt } from "node:crypto";
import { isRivalryMetadata, RIVALRY_INTENSITIES } from "./rivalry.js";
import { ApiError } from "./types.js";
import { mains, drinks, ingredients } from "./menu.js";

const games = {
  server: ["order", "tray", "pour"],
  dishwasher: ["scrub", "rack", "trash", "spill", "maintenance"],
  cook: ["prep", "sear"],
  chef: ["inspect", "prep"],
  "host-busser": ["reset", "seat"],
  manager: ["dispatch", "staff"],
  owner: ["budget", "invoice"],
} as const;
type Role = keyof typeof games;
type Kind = typeof games[Role][number];
const alternate: Record<Role, string[]> = {
  server: ["course-conductor", "tray-route", "delivery-seat-match", "attention-circuit"],
  dishwasher: ["intake-triage", "rack-geometry", "pit-priority", "clean-distribution"],
  cook: ["heat-control", "doneness-read", "pickup-sync"],
  chef: ["line-check", "ticket-rail", "call-acknowledgment", "pickup-orchestration", "refire-recovery", "yield-order-guide", "kitchen-coaching"],
  "host-busser": ["reservation-graph", "wait-forecast", "arrival-dialogue", "seating-graph", "escort-handoff", "table-combine", "room-scan"],
  manager: ["lineup-deployment", "operations-board", "labor-breaks", "guest-recovery", "coaching-intervention"],
  owner: ["vendor-negotiation", "purchase-authorization", "insurance-lease", "policy-desk", "maintenance-portfolio"],
};
const titles: Record<Role, string> = {
  server: "Server", dishwasher: "Dishwasher", cook: "Cook", chef: "Chef",
  "host-busser": "Host", manager: "Manager", owner: "Business",
};

type Ticket = { id: string; activity_id: string; owner_role_id: Role; phase_index: number };
export function challengeKind(task: Ticket): Kind {
  const role = task.owner_role_id;
  const activity = task.activity_id.slice(role.length + 1);
  if (role === "dishwasher") {
    if (activity === "scrape-waste") return "trash";
    if (activity === "breakage-containment") return "spill";
    if (activity === "preventative-maintenance") return "maintenance";
  }
  if (role === "server" && (activity === "beverage-discovery" || activity === "pour-setup")) return "pour";
  return games[role][alternate[role].includes(activity) ? 1 : 0];
}

export interface Challenge {
  kind: Kind;
  seed: number;
  variant: number;
  target: number;
  sequence: number[];
  tolerance: number;
  timeLimitMs: number;
  assist: string;
  senseRank?: number;
  senseRoll?: number;
  recipe?: NonNullable<ReturnType<typeof ticketRecipe>>;
}

// Claim, preview and practice all take the same subset of the ticket role's
// learned effects. The old global visualResist field is deliberately unused.
export function visualPerks(role?: { resist: number; pourMs: number; scrubMs: number }) {
  return {
    visualSafety: role?.resist ?? 0,
    visualPourMs: role?.pourMs ?? 0,
    visualScrubMs: role?.scrubMs ?? 0,
  };
}

function ticketRecipe(context: Record<string, unknown>, phase: number) {
  const dish=mains.find(d=>d.id===context.menuId);
  if (!dish) return;
  const drink=drinks.find(d=>d.id===context.drinkId)??drinks[0]!;
  return {
    id:dish.id, name:dish.label, side:dish.side, cut:dish.cut, crust:dish.crust, method:dish.method,
    garnish:dish.garnish.slice(), mainIndex:mains.indexOf(dish), drink:drink.label,
    drinkIndex:drinks.indexOf(drink), ml:drink.ml, note:drink.note, phase,
  };
}

// Targets depend on the ticket and step, never on which worker opens it or
// when a snapshot is requested. Changing workers only changes the assistance.
export function visualChallenge(task: Ticket, context: Record<string, unknown>): Challenge {
  const kind = challengeKind(task);
  const phase = task.phase_index;
  const hash = createHash("sha256").update("activity-v1/" + task.id).digest();
  const seed = (hash.readUInt32LE(0) + phase * 7919) % 1_000_000;
  let variant = (hash[4]! + phase) % 3;
  const recipe = ticketRecipe(context,phase);
  const rival = isRivalryMetadata(context.rivalry) && context.rivalry.status === "active" ? context.rivalry : null;
  const rank = rival ? RIVALRY_INTENSITIES[rival.intensity].rank : 0;
  const price = Number(context.orderCents ?? 0);
  const tier = price >= 1800 ? 2 : price >= 800 ? 1 : 0;
  const timeLimitMs = rival || tier ? Math.max(3500, 11000 - 2000 * rank - 750 * tier) : 0;
  let target = (hash[5]! + phase) % 3;
  let sequence: number[] = [];
  let tolerance = 0;
  let assist = "Exact match";
  if (kind === "pour" || kind === "sear") {
    target = 950 + (hash.readUInt16LE(6) + phase * 397) % 1151;
    if (recipe) {
      variant=kind==="pour" ? recipe.drinkIndex : recipe.mainIndex;
      // Standard, short and tall pours. Grill variation stays inside the
      // learned crust band, including plates with a stricter time limit.
      target=kind==="pour" ? (recipe.ml+[0,-30,30][phase]!)*5
        : mains[recipe.mainIndex]!.sear+[0,-70,70][phase]!;
    }
    tolerance = 230 - (rival?.dimension === "precision" ? 20 * rank : 0) - 15 * tier;
    if (kind === "pour") tolerance += Number(context.visualPourMs ?? 0);
    assist = kind === "sear" ? "Watch the crust as it browns" : `Hold window ±${tolerance} ms`;
  } else if (["scrub", "spill", "tray", "prep", "reset", "dispatch"].includes(kind)) {
    const order = [0, 1, 2, 3, 4];
    for (let i = 4; i > 0; i--) {
      const j = hash[8 + i]! % (i + 1);
      [order[i], order[j]] = [order[j]!, order[i]!];
    }
    const length = kind === "scrub" || kind === "spill" || kind === "reset" ? 4 + (hash[13]! + phase) % 2 : 3;
    sequence = order.slice(phase).concat(order.slice(0, phase)).slice(0, length);
    if (recipe && kind==="prep") sequence=recipe.garnish.slice();
    // Each pick names a physical item. The tray always starts with the
    // heaviest cut and ends with the glass, even when the counter rotates.
    if (recipe && kind==="tray") {
      sequence=[recipe.mainIndex,3,4].map(index=>(index+phase+seed)%5);
    }
    target = sequence[0]!;
    if (kind === "scrub" || kind === "spill") {
      tolerance = 5600 + Number(context.visualScrubMs ?? 0);
      assist = `Scrub within ${(tolerance / 1000).toFixed(2)} s`;
    }
  }
  const chance = Number(context.visualSafety ?? 0);
  const timer = timeLimitMs ? ` · ${timeLimitMs / 1000}s per step` : "";
  assist = titles[task.owner_role_id] + timer + " · " + assist + (chance ? ` · ${chance}% chance to halve a miss` : "");
  const senses = kind === "sear" ? {senseRank:Number(context.visualSenseRank ?? 0), senseRoll:hash.readUInt32LE(16+4*phase) % 100} : {};
  return { kind, seed, variant, target, sequence, tolerance, timeLimitMs, assist, ...senses, ...(recipe ? {recipe} : {}) };
}

export function judgeStep(challenge: Challenge, inputs: unknown, elapsed: number, resist: number) {
  const { kind, target, tolerance, sequence } = challenge;
  const hold = kind === "pour" || kind === "sear";
  const length = sequence.length || 1;
  const limit = hold ? 5000 : sequence.length ? 4 : 2;
  if (!Array.isArray(inputs) || inputs.length !== length ||
      [...inputs].some(value => !Number.isInteger(value) || value < 0 || value > limit)) {
    throw new ApiError(400, `Send ${length} whole input value(s) from 0 to ${limit}.`);
  }
  let penalty = 0;
  let outcome = "Correct";
  if (hold && inputs[0] > elapsed + 250) throw new ApiError(400, "Hold duration exceeds elapsed time.");
  if (challenge.timeLimitMs > 0 && elapsed > challenge.timeLimitMs) {
    penalty = 40;
    outcome = "Time expired";
  } else if (hold) {
    const gap = Math.abs(inputs[0] - target);
    if (gap > tolerance) {
      penalty = Math.min(58, 22 + Math.floor((gap - tolerance) / 16));
      outcome = kind === "sear" ? (inputs[0] < target ? "Too pale" : "Overdone") : `${gap} ms ${inputs[0] < target ? "early" : "late"}`;
    } else outcome = "On target";
  } else if (sequence.length) {
    const errors = sequence.filter((index, i) => inputs[i] !== index).length;
    if (errors) {
      penalty = 24 + Math.round(30 * errors / length);
      outcome = `${length - errors} of ${length} in order`;
      if(challenge.recipe && (kind==="prep" || kind==="tray")) {
        const missed=sequence.findIndex((index,i)=>inputs[i]!==index);
        const wanted=kind==="prep" ? ingredients[sequence[missed]!] :
          [challenge.recipe.cut,challenge.recipe.side,challenge.recipe.drink][missed];
        outcome=`Pick ${missed+1} needed ${wanted}`;
      }
    } else if ((kind === "scrub" || kind === "spill") && elapsed > tolerance) {
      return { success: true, modifier: -10, softened: false, outcome: "Clean, but slow" };
    } else outcome = "Perfect order";
  } else if (inputs[0] !== target) {
    penalty = 40;
    outcome = "Wrong choice";
    const recipe=challenge.recipe;
    if(recipe && kind==="order")outcome="Guest wanted "+[recipe.name,recipe.side,recipe.drink][recipe.phase];
    if(recipe && kind==="inspect")outcome=`Check plate ${target+1} for the substitution`;
  }
  if (!penalty) return { success: true, modifier: 8, softened: false, outcome };
  const softened = resist > 0 && randomInt(100) < resist;
  if (softened) outcome += " · penalty halved";
  return { success: false, modifier: -(softened ? Math.ceil(penalty / 2) : penalty), softened, outcome };
}
