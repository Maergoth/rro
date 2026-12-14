import { FloorRounds } from "./floor-rounds.js";
import {tableContact,tableWork} from "./table-contact.js";
import {managerFloor} from "./manager-floor.js";
import {checkIn,labelCheckIns} from "./table-checkin.js";
import {condition,spend,toll,fatiguePenalty,requireFit} from "./vitals.js";
import {tableParty,type SeatPlan} from "./seat-service.js";
import {clockInHands,dirtyHands,handleFood,hands,hygieneStep,departureIllness,illnessComplaint,interruptWash,servedExposure,washHands} from "./hygiene.js";
import {menuPrice,menuVariety,supplementCost,type Board} from "./menu-board.js";
import {walkAreas} from "./sanitation.js";
import {privateInbox,socialCommand} from "./social.js";
import {createHash,randomInt} from "node:crypto";
import { Movement,collisionMap, type Body, type Impact } from "./movement.js";
import { CrewPaths } from "./crew-paths.js";
import {toolsOnFloor,handleTool,requireWorkPosition,workStop,burnersInReach} from "./floor-work.js";
import {carriedDishes,dropDishes} from "./host-service.js";
import {plateSettings,readyDishes,washLoad} from "./dishware.js";
import {addWaste,trashCans,trashCounts} from "./trash-cans.js";
import {exteriorDoors,nearExteriorDoor} from "./trash-bags.js";
import {dishMachineWear,dishPitCapacity,serviceDishMachine,wornDishMachine} from "./dish-machine.js";
import {availableMains,drawerStock,proteinFor,wholeStock,receive,prepForCourse,stockAlert} from "./protein-stock.js";
import {pantry,meatDates,prepIngredient} from "./pantry.js";
import {dutyBonus} from "./duty-xp.js";
import {portionWhole} from "./protein-prep.js";
import { takeCut, startPan, leavePan, panScale, panHeat, panFailure, panRotation, type PanFailure } from "./pans.js";
import { freeBurner, kitchenStatus } from "./burners.js";
import { districtOverview, marketTerms, regionalMarket, recordEstimate } from "./market.js";
import { checkPremium, regionalTime } from "./regional-time.js";
import { neighborhood } from "./market-sites.js";
import { addCovers, busTable, cleanupState, clockOut, finishWork, kitchenPenalty, parallelLoads, quickRackReady, queues, workload } from "./cleanup.js";
import { editionBonus, gearForAction, spendBoost } from "./gear-stats.js";
import {checkOpening,openings,promotion,jobReview} from "./npc-jobs.js";
import {Coworkers,coworkerQuality,visitWindow,needsRelief} from "./coworkers.js";
import {beginVisit,closeVisit,closeVisits,diningHandoff,orderCourse,visitFor} from "./dining-visit.js";
import {npcStaffEnabled} from "./npc-staff.js";
import { regionalEmployees, staffDirectory } from "./staff.js";
import { isTomato, restaurantMenu, drawOrder, drawDrink, drinkById } from "./menu.js";
import {audience,bands,chooseMeal} from "./menu-demand.js";
import { servicePass, servedCovers, servedDrinks, servedMeals, trayContents } from "./service-pass.js";
import {settleAuctions} from "./world-shop.js";
import {carryMeal,deliverMeal,mealDeadline,recordHeat,startMeal} from "./meal-delivery.js";
import { callDetails, pendingOrder, orderStatus, nextOrderStep, answerCall } from "./reorders.js";
import { tableCue, forObserver, kitchenRank, recipeForClient } from "./perception.js";
import {applyPreferences,chooseTone,dinnerTrays,newPreferences,planTopping,talk,tomatoSlices,saveTone,type ServingDetails} from "./table-conversation.js";
import {planVisit,nextCourse,TABLE_PAUSE_MS,VISIT_LIMIT_MS} from "./meal-sequence.js";
import {trayDirt} from "./tray.js";
import { ranks } from "./mastery.js";
import {operatingResult,supplyPressureFor} from "./settlement.js";
import {restaurantRates,shiftPayroll} from "./payroll.js";
import {ticketReaction,lateness,orderTotals} from "./guest-experience.js";
import {friendChanceBp,drawSpecialGuest,guestRating,reputationAfterVisit,growFriendNetwork,
  arriveGuests,seatGuests,guestReview,chairComplaint,tableComplaint} from "./guest-standards.js";
import {adjustTimer,kitchenTimer} from "./egg-timer.js";
import {PREP_MS,changeSeating,declareTraining,prepState,seatingNow,trainingLead,canCloseStore,storeDoor} from "./shift-prep.js";
import {suggestCover} from "./support.js";
import {applyPaidCleaning,inUse,inspectionDraw,inspectionCleaning,inspectionTick,reopenSurfaces,sanitationState,useStation,wipeStation} from "./sanitation.js";
import {restedClaimed,restedXp,useRestedXp} from "./rested-xp.js";
import {startCommute,commuteBonus} from "./commute-xp.js";
import {earnShiftLoot,rollShiftLoot,rewardProgress} from "./shift-loot.js";
import {checkCents,payServerTip,labelServerTickets} from "./server-tips.js";
import {hostStand,npcServerId,recordGreeting,registerSeating} from "./host-rotation.js";
import {assessAction,assessVisit,matchPercent,scorecard} from "./work-assessment.js";
import { recoverService, recoveryStatus } from "./service-recovery.js";
import { batchChallenge, challengeKind, isCleaning, judgeStep, phaseCount, visualChallenge, visualPerks } from "./visual-tasks.js";
import { styleRatings } from "./style-shop.js";
import {activeEvents as eventsAt,worldDate} from "./calendar.js";
import { catchUp,isOpen } from "./operations.js";
import {houseChallenge,opposition,placeHouse,protectedHouse,recordOpponent,settleOpponent} from "./opponents.js";
import { debt, impact, property } from "./plots.js";
import { frontage } from "./supplier.js";
import { EventEmitter } from "node:events";
import type { ContentRegistry } from "./content.js";
import { newId, transaction } from "./database.js";
import type { FurnitureEffectsSummary } from "./furniture-effects.js";
import { ensureLayout, getFurnitureEffects, getLayout } from "./layout-service.js";
import { freeTables,restroomAccessible } from "./floor-visits.js";
import {planRestroom,restroomTick,restroomTrip} from "./guest-restroom.js";
import {PREBUS,joinRows,finishedPlaces,partyTables,reserveGroup,tableGroups,tableLabel,turnTables,prebusOffer,refreshTables,seatParty,tableChoices,takeFinished,giveMenu,sitDown,type Escort,type Seating,type Turnover} from "./host-service.js";
import { practice } from "./practice.js";
import {
  RIVALRY_LIMITS,
  assessRivalryCaps,
  assessRivalryTarget,
  assessRivalryVisit,
  calculateRivalryActionEffect,
  isRivalryMetadata,
  resolveRivalryOutcome,
  selectRivalryChallenge,
  type RivalryMetadata,
} from "./rivalry.js";
import { ApiError, type AuthenticatedAccount, type CommandEnvelope, type Database, type Snapshot } from "./types.js";


const TASK_DUE_MS = 75_000;
export const GUEST_SEATS=2;
import {ROLE_SLOT_COUNTS,reserved} from "./crew.js";
export {ROLE_SLOT_COUNTS} from "./crew.js";
import {training} from "./training.js";
import {attributeBonus as scoreAttributes, characterAttributes} from "./attributes.js";
import {earn,activate,resolvePerk,uses,salesBonuses,actionNode,BEVERAGE} from "./mastery.js";

const PARTY_CHAIN = [
  "host-busser-arrival-dialogue",
  "server-contextual-greeting",
  "server-beverage-discovery",
  "server-seat-order",
  "cook-knife-prep",
  "cook-heat-control",
  "chef-plate-inspection",
  "server-delivery-seat-match",
  "server-two-bite-check",
  "server-dessert-check-read",
  "server-split-payment",
  "host-busser-reset-sequence",
];

function diningPause(activityId:string,context:Record<string,unknown>){
  if(typeof context.pauseMs==="number")return context.pauseMs;
  // NPCs browse over their drinks. Visiting players can order right away.
  if(activityId==="server-seat-order" && context.expectation)return TABLE_PAUSE_MS;
  if(activityId==="server-two-bite-check")return TABLE_PAUSE_MS;
  if(activityId==="server-dessert-check-read"){
    // Eating continues while the server is busy. A late check-back must
    // never restart an entire meal or penalize staff for the dining pause.
    const elapsed=Date.now()-Number(context.mainServedAt??Date.now());
    return Math.max(0,Number(context.mainEatingMs??18*60_000)-elapsed);
  }
  return 0;
}

function chainHandoff(task:any,context:Record<string,unknown>,timed:boolean) {
  if(context.part==="refill" && !context.practice && task.party_id){
    return {handoff:task.activity_id==="server-seat-order"?"Pour the refill":
      task.activity_id===BEVERAGE && context.deliverGlass?"Take the refill to the table":"Refill served"};
  }
  const index=Number(context.chainIndex);
  if(!task.party_id || context.guestChallenge || !Number.isInteger(index) || PARTY_CHAIN[index]!==task.activity_id)return {};
  if(context.part==="starter" && task.activity_id==="server-delivery-seat-match")return {handoff:"Take the main order"};
  if(context.part==="dessert" && task.activity_id==="server-delivery-seat-match")return {handoff:"Dessert served"};
  const next=task.activity_id==="server-delivery-seat-match" && Number(context.course)<Number(context.courses)?"cook-knife-prep":PARTY_CHAIN[index+1];
  if(!next)return {handoff:"Review posted"};
  if(timed && next==="server-seat-order" && context.expectation)return {handoff:"Browsing the menu"};
  if(timed && next==="server-two-bite-check")return {handoff:"Eating · Check back shortly"};
  if(timed && next==="server-dessert-check-read")return {handoff:diningPause(next,context)?"Eating · Clear later":"Ready to clear"};
  const role=next.split("-")[0]!;
  return {handoff:role[0]!.toUpperCase()+role.slice(1)+" next"};
}

const DIMENSION_BY_ROLE: Record<string, string> = {
  manager: "service",
  server: "service",
  dishwasher: "cleanliness",
  chef: "food",
  cook: "food",
  "host-busser": "ambience",
};

type MoveIntent = { shiftId: string; characterId: string; x: number; y: number; at: number };

function json<T>(value: string | null | undefined, fallback: T): T {
  if (!value) return fallback;
  try { return JSON.parse(value) as T; } catch { return fallback; }
}

function cleanNote(value: unknown): string {
  return String(value ?? "").replace(/[<>\u0000-\u001f]/g, "").replace(/\s+/g, " ").trim().slice(0, 300);
}

function clamp(value: number, minimum: number, maximum: number): number {
  return Math.max(minimum, Math.min(maximum, value));
}

function round(value: number, precision = 1): number {
  const factor = 10 ** precision;
  return Math.round(value * factor) / factor;
}

function effectiveRestaurantRating(reviewRating: number, furnitureRating: number): number {
  return round(clamp(reviewRating * 0.72 + furnitureRating * 0.28, 1, 5));
}

function furnitureTaskModifier(effects: FurnitureEffectsSummary, roleId: string): number {
  const roleSupport = effects.roleModifiers[roleId] ?? 0;
  let operationalSupport = effects.serviceModifiers.frontOfHouse;
  if (roleId === "cook" || roleId === "chef") {
    operationalSupport = effects.serviceModifiers.kitchenThroughput * 0.65 + effects.serviceModifiers.foodQuality * 0.35;
  } else if (roleId === "dishwasher") {
    operationalSupport = effects.serviceModifiers.sanitation * 0.7 + effects.dimensions.cleanability * 0.3;
  }
  return Math.round(clamp(roleSupport * 0.42 + operationalSupport * 0.24, -10, 10));
}

function furnitureWorkloadPressure(effects: FurnitureEffectsSummary, roleId: string): number {
  const reliabilityPressure = effects.reliabilityRisk * 0.2 + effects.inventory.brokenCount * 2.5;
  let pressure = reliabilityPressure;
  if (roleId === "dishwasher") {
    pressure += effects.cleaningWorkload * 0.22
      - effects.serviceModifiers.sanitation * 0.25
      - effects.dimensions.cleanability * 0.18;
  } else if (roleId === "host-busser") {
    pressure += effects.cleaningWorkload * 0.08
      - effects.serviceModifiers.turnover * 0.22
      - effects.serviceModifiers.frontOfHouse * 0.12;
  } else if (roleId === "cook" || roleId === "chef") {
    pressure -= effects.serviceModifiers.kitchenThroughput * 0.3
      + effects.serviceModifiers.foodQuality * 0.12;
  } else if (roleId === "server") {
    pressure -= effects.serviceModifiers.frontOfHouse * 0.28
      + effects.serviceModifiers.turnover * 0.18;
  } else if (roleId === "manager") {
    pressure += effects.inventory.brokenCount * 1.5;
  }
  return round(clamp(pressure, -20, 35));
}

function roleQueueTarget(effects: FurnitureEffectsSummary, roleId: string): number {
  const base = roleId === "server" || roleId === "host-busser" || roleId === "cook" ? 4 : 2;
  if (roleId === "dishwasher") {
    const cleaningTasks = Math.ceil(Math.max(0, effects.cleaningWorkload - 55) / 35);
    return Math.min(6, base + cleaningTasks + (effects.inventory.brokenCount > 0 ? 1 : 0));
  }
  if (roleId === "host-busser" && effects.cleaningWorkload >= 140) return Math.min(6, base + 1);
  if (roleId === "manager" && effects.inventory.brokenCount > 0) return Math.min(4, base + 1);
  return base;
}

function initialFurnitureHappiness(effects: FurnitureEffectsSummary): number {
  return Math.round(clamp(45 + effects.customerHappiness * 0.5, 45, 95));
}

function furnitureReviewBaselines(effects: FurnitureEffectsSummary): Record<string, number> {
  const baseline = (primary: number, secondary: number, primaryScale: number, secondaryScale: number): number => (
    round(clamp(3.55 + primary / primaryScale + secondary / secondaryScale, 2.7, 4.5), 2)
  );
  return {
    food: baseline(effects.serviceModifiers.foodQuality, effects.serviceModifiers.kitchenThroughput, 75, 150),
    service: baseline(effects.serviceModifiers.frontOfHouse, effects.dimensions.comfort, 70, 180),
    cleanliness: baseline(effects.dimensions.cleanability, effects.serviceModifiers.sanitation, 75, 100),
    value: baseline(effects.dimensions.comfort, effects.dimensions.reliability, 130, 180),
    ambience: baseline(effects.dimensions.appearance, effects.dimensions.comfort, 65, 180),
  };
}

function activeShift(db: Database, shiftId: string): any {
  const row = db.prepare("SELECT * FROM service_shifts WHERE id = ? AND state IN ('crew-call', 'open', 'closing')").get(shiftId);
  if (!row) throw new ApiError(404, "Live shift not found.");
  return row;
}

function presence(db: Database, shiftId: string, characterId: string): any {
  const row = db.prepare("SELECT * FROM shift_presences WHERE service_shift_id = ? AND character_id = ? AND left_at IS NULL").get(shiftId, characterId);
  if (!row) throw new ApiError(403, "Join this shift before sending live commands.");
  return row;
}

function publicRestaurantRow(row: any, furnitureEffects: FurnitureEffectsSummary): Record<string, unknown> {
  const reviewRating = Number(row.rating);
  const furnitureRating = furnitureEffects.restaurantRating;
  return {
    id: row.id,
    regionId: row.region_id,
    name: row.name,
    concept: row.concept,
    style: row.style,
    status: row.status,
    rating: effectiveRestaurantRating(reviewRating, furnitureRating),
    reviewRating,
    furnitureRating,
    furnitureEffects,
    sanitation: row.sanitation,
    inspectionWarningUntil: Number(row.inspection_warning_until??0),
    attraction: inspectionDraw(row.inspection_warning_until,Date.now()),
    friendChanceBp: friendChanceBp(Number(row.friend_bonus_bp??0)),
    treasuryCents: row.treasury_cents,
    buildWidth: row.build_width,
    buildHeight: row.build_height,
    generation: row.generation,
    isNpc: Boolean(row.is_npc),
    ownerCharacterId: row.owner_character_id,
  };
}

// The short rehearsal uses a server clock. No timing result comes from the client.
export function timingBand(task:{owner_role_id:string;phase_index:number;updated_at:number},rank:number) {
  const job=Object.keys(ROLE_SLOT_COUNTS).indexOf(task.owner_role_id);
  return {start:task.updated_at,period:2400+200*(job%3),center:[.31,.68,.47][(job+task.phase_index)%3]??.5,
    radius:.18-.025*rank};
}

export const INPUT_INTERVAL=1000;
export const INPUT_GRACE=150;
export {VISIT_LIMIT_MS};
export const nextInputTick=(now:number)=>now+INPUT_INTERVAL-((now-INPUT_GRACE)%INPUT_INTERVAL);
export type TimedPacket={
  account:AuthenticatedAccount;
  commands:(CommandEnvelope&{issuedAt:number;ageMs:number})[];
};
type Receipt={commandId:string;result?:Record<string,unknown>;error?:{status:number;message:string}};

export class LiveService extends EventEmitter {
  // Local and hosted careers have the same clocks, movement and dining rules.
  static career(db:Database,registry:ContentRegistry,tickRate=1,snapshotRate=1){
    return new LiveService(db,registry,tickRate,snapshotRate,false,true,true);
  }

  // A short-lived call for cover is a suggestion, never a reservation.
  private readonly managerCalls=new Map<string,{id:string;by:string;until:number}>();
  private readonly moveIntents = new Map<string, MoveIntent>();
  private readonly motion: Movement;
  private readonly paths=new CrewPaths();
  private readonly coworkers:Coworkers;
  // An attended flip keeps the cook at the grill until they move or start other work.
  private readonly atGrill=new Set<string>();
  private readonly bufferedCooks = new Set<string>();
  private batchShift = "";
  private readonly cookingShifts = new Set<string>();
  private readonly balances=new Map<string,{at:number,balance:NonNullable<Snapshot["balance"]>}>();
  private readonly rounds: FloorRounds;
  private timer: NodeJS.Timeout | null = null;
  private lastTick = Date.now();
  private simulationAccumulator = 0;
  private snapshotAccumulator = 0;
  private spawnAccumulator = 0;
  private arrivalPulse = Math.floor(Date.now()/6000);
  private ecologyAccumulator = 0;

  constructor(
    private readonly db: Database,
    private readonly registry: ContentRegistry,
    private readonly tickRate: number,
    private readonly snapshotRate: number,
    private readonly rehearsal = false,
    private readonly timedService = rehearsal,
    // The shipped service enables walking. Station-only simulations can
    // exercise tickets without running a client navigation loop.
    private readonly walkToWork = false,
  ) {
    super();
    this.coworkers=new Coworkers(db);
    this.motion=new Movement(db,registry);
    this.rounds=new FloorRounds(db,registry,this.canTraverse.bind(this),this.checkDrinks.bind(this));
  }

  private lastPeriod=-1;
  updateCalendar(now=Date.now()):void {
    const period=worldDate(now).ordinal;
    if(this.lastPeriod>=period || this.rehearsal)return;
    const closed=catchUp(this.db,this.registry,now,(start,end)=>{
      // Backfill in close-time order, even when an overnight shift crossed a statement boundary.
      const pending=this.db.prepare(`SELECT id FROM service_shifts WHERE state IN ('crew-call','open','closing')
        AND closes_at<=? ORDER BY closes_at,id`).all(end);
      for(const s of pending)this.advanceClosing(String(s.id),end);
    });
    settleAuctions(this.db,this.registry,now);
    this.lastPeriod=period;
    for(const id of closed)this.emit("shift-closed",id);
  }

  start(estimateNpcRivals = true): void {
    if (this.timer) return;
    // Recover departures before an abandoned pan can complete a ticket for
    // guests who already went home.
    this.expireVisits(Date.now());
    // A process restart invalidates the previous server's sockets. Release
    // their claims and charge through the last persisted heartbeat only.
    transaction(this.db,()=>{
      for(const p of this.db.prepare("SELECT * FROM shift_presences WHERE left_at IS NULL").all())
        this.releasePresence(p,Number(p.last_seen_at));
    });
    this.checkStores(Date.now(),true);
    this.updateCalendar();
    this.estimateRivals=estimateNpcRivals && !this.rehearsal;
    if(this.estimateRivals)this.retireEmptyNpcShifts(Date.now());
    this.lastTick = Date.now();
    if(this.tickRate===1)this.armTick();
    else {
      this.timer = setInterval(() => this.tick(), Math.round(1000 / this.tickRate));
      this.timer.unref?.();
    }
  }

  get clockedTicks() {return !!this.timer && this.tickRate===1;}

  private armTick() {
    const now=Date.now();
    const deadline=nextInputTick(now);
    const run=()=>{
      const remaining=deadline-Date.now();
      if(remaining>0) {
        this.timer=setTimeout(run,remaining);
        this.timer.unref();
        return;
      }
      this.tick();
      if(this.timer)this.armTick();
    };
    this.timer=setTimeout(run,deadline-now);
    this.timer.unref();
  }

  stop(): void {
    if (this.timer) clearInterval(this.timer);
    if(this.timer)transaction(this.db,()=>{
      this.expireVisits(Date.now());
      for(const p of this.db.prepare("SELECT * FROM shift_presences WHERE left_at IS NULL").all())
        this.releasePresence(p,Date.now());
    });
    if(this.timer)this.checkStores(Date.now(),true);
    this.timer = null;
  }

  private estimateRivals=false;
  private market(region:string){
    return regionalMarket(this.db,this.registry,region,Date.now(),this.estimateRivals);
  }

  // Explicit multi-house fixtures can still arrange real competing shifts.
  // Career starts only requested venues and estimates nearby competition.
  private fixtureRivals=false;
  ensureNpcShifts(): void {
    this.fixtureRivals=true;
    for (const region of this.db.prepare("SELECT id FROM regions").all()){
      const locals=this.db.prepare(`SELECT r.id FROM restaurants r JOIN district_sites d ON d.restaurant_id=r.id
        WHERE r.region_id=? AND r.status='active' AND r.is_npc=1 ORDER BY d.cell LIMIT 3`).all(region.id!);
      for(const npc of locals)this.openShift(String(npc.id),null);
    }
  }

  listWorld(): Record<string, unknown> {
    const countries = this.db.prepare("SELECT * FROM countries ORDER BY name").all() as any[];
    const now = Date.now();
    const activeEvents=eventsAt(this.registry,now);
    return {
      activeEvents,calendar:worldDate(now),
      countries: countries.map((country) => ({
        id: country.id,
        name: country.name,
        code: country.code,
        flag: country.flag,
        x: country.map_x,
        y: country.map_y,
        regions: (this.db.prepare(`
          SELECT rg.*,
            (SELECT COUNT(*) FROM restaurants rr WHERE rr.region_id = rg.id AND rr.status = 'active') AS restaurant_count,
            (SELECT COUNT(*) FROM service_shifts ss JOIN restaurants rr ON rr.id = ss.restaurant_id WHERE rr.region_id = rg.id AND ss.state IN ('crew-call','open','closing')) AS live_shifts
          FROM regions rg WHERE rg.country_id = ? ORDER BY rg.name
        `).all(country.id) as any[]).map((region) => {
          return {
            ...districtOverview(this.db,this.registry,region,activeEvents,now),
            name: region.name,
            restaurantCount: region.restaurant_count,
            liveShifts: region.live_shifts,
          };
        }),
      })),
    };
  }

  listRestaurants(regionId: string): Array<Record<string, unknown>> {
    const rows = this.db.prepare(`
      SELECT r.*, site.cell,
        s.id AS live_shift_id, s.state AS shift_state, s.opened_at AS shift_opened_at, s.closes_at AS shift_closes_at,
        (SELECT COUNT(*) FROM duty_slots d WHERE d.service_shift_id = s.id AND d.staffing = 'npc') AS open_duty_slots,
        (SELECT COUNT(*) FROM restaurant_reviews rv WHERE rv.restaurant_id = r.id) AS review_count
      FROM restaurants r
      JOIN district_sites site ON site.restaurant_id = r.id
      LEFT JOIN service_shifts s ON s.restaurant_id = r.id AND s.state IN ('crew-call','open','closing')
      WHERE r.region_id = ? AND r.status = 'active'
      ORDER BY s.id IS NOT NULL DESC, r.rating DESC, r.name
    `).all(regionId) as any[];
    const market=this.market(regionId);
    const employees = regionalEmployees(this.db, regionId);
    const region=this.db.prepare("SELECT * FROM regions WHERE id=?").get(regionId);
    const cells=region?districtOverview(this.db,this.registry,region,eventsAt(this.registry)).market.cells:[];
    return rows.map((row) => {
      const place=market.places.find(p=>p.id===row.id);
      const furnitureEffects = getFurnitureEffects(this.db, this.registry, row.id);
      const { ownerCharacterId, treasuryCents, ...summary } = publicRestaurantRow(row, furnitureEffects);
      return {
        ...summary,
        cell: row.cell,
        location: cells[row.cell],
        serving: Boolean(place?.shift),
        lastSeatingReached: place?.lastSeatingReached??false,
        staff: staffDirectory(row, employees.get(row.id)),
        jobOpenings:row.is_npc?openings(row.id,(employees.get(row.id)??[]).map(m=>m.roleId)):null,
        market:{budget:market.budget,remaining:market.remaining,resetsAt:market.resetsAt,share:place?.share??0,covers:(market.served.get(row.id)??0)-(market.estimated.get(row.id)??0),estimatedCovers:market.estimated.get(row.id)??0},
        reviewCount: row.review_count,
        liveShift: row.live_shift_id ? { id: row.live_shift_id, state: row.shift_state, openedAt: row.shift_opened_at, closesAt: row.shift_closes_at, openDutySlots: row.open_duty_slots } : null,
      };
    });
  }

  getRestaurant(restaurantId: string): Record<string, unknown> {
    const row = this.db.prepare(`
      SELECT r.*, rg.name AS region_name, c.name AS country_name,
        s.id AS live_shift_id, s.state AS shift_state, s.opened_at AS shift_opened_at, s.closes_at AS shift_closes_at
      FROM restaurants r JOIN regions rg ON rg.id = r.region_id JOIN countries c ON c.id = rg.country_id
      LEFT JOIN service_shifts s ON s.restaurant_id = r.id AND s.state IN ('crew-call','open','closing')
      WHERE r.id = ? AND r.status = 'active'
    `).get(restaurantId) as any;
    if (!row) throw new ApiError(404, "Restaurant not found.");
    const applications = this.db.prepare("SELECT role_id, status, COUNT(*) AS count FROM employment_applications WHERE restaurant_id = ? GROUP BY role_id, status").all(restaurantId);
    const reviews = this.db.prepare("SELECT id, rating, dimensions_json AS dimensions, summary, created_at AS createdAt FROM restaurant_reviews WHERE restaurant_id = ? ORDER BY created_at DESC LIMIT 10").all(restaurantId) as any[];
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, row.id);
    return {
      ...publicRestaurantRow(row, furnitureEffects),
      regionName: row.region_name,
      countryName: row.country_name,
      liveShift: row.live_shift_id ? { id: row.live_shift_id, state: row.shift_state, openedAt: row.shift_opened_at, closesAt: row.shift_closes_at } : null,
      applications,
      jobOpenings:row.is_npc?openings(row.id,this.db.prepare("SELECT role_id FROM employments WHERE restaurant_id=? AND status='active'").all(row.id).map(e=>String(e.role_id))):null,
      reviews: reviews.map((review) => ({ ...review, dimensions: json(review.dimensions, {}) })),
    };
  }

  apply(account: AuthenticatedAccount, restaurantId: string, body: Record<string, unknown>): Record<string, unknown> {
    const roleId = String(body.roleId ?? "");
    const role = this.registry.roleById.get(roleId);
    if (!role || role.employmentMode !== "job") throw new ApiError(400, "Choose an employable role.");
    if (!this.db.prepare("SELECT 1 FROM restaurants WHERE id = ? AND status = 'active'").get(restaurantId)) throw new ApiError(404, "Restaurant not found.");
    if(this.db.prepare("SELECT 1 FROM restaurants WHERE id=? AND is_npc=1").get(restaurantId))
      checkOpening(this.db,restaurantId,roleId,account.characterId);
    const id = newId("application");
    const now = Date.now();
    this.db.prepare(`INSERT INTO employment_applications (id, restaurant_id, character_id, role_id, note, status, submitted_at)
      VALUES (?, ?, ?, ?, ?, 'pending', ?)
      ON CONFLICT(restaurant_id, character_id, role_id) DO UPDATE SET note = excluded.note, status = 'pending', submitted_at = excluded.submitted_at, decided_at = NULL`)
      .run(id, restaurantId, account.characterId, roleId, cleanNote(body.note), now);
    return { id, restaurantId, roleId, status: "pending", submittedAt: now };
  }

  crewBoard(account:AuthenticatedAccount, restaurantId:string) {
    const house=this.db.prepare(`SELECT r.name,r.region_id,r.owner_character_id,c.name AS owner,c.active_role_id AS owner_role
      FROM restaurants r LEFT JOIN characters c ON c.id=r.owner_character_id
      WHERE r.id=? AND r.status='active'`).get(restaurantId);
    if(!house)throw new ApiError(404,"Restaurant not found.");
    const members=this.db.prepare(`SELECT e.character_id AS id,c.name,e.role_id AS role
      FROM employments e JOIN characters c ON e.character_id=c.id
      WHERE e.restaurant_id=? AND e.status='active' ORDER BY e.hired_at,c.name`).all(restaurantId);
    if(house.owner && !members.some(m=>m.id===house.owner_character_id))
      members.push({id:house.owner_character_id!,name:house.owner,role:house.owner_role!});
    if(!members.some(m=>m.id===account.characterId))
      throw new ApiError(403,"Only current team members can view the crew.");
    const region=String(house.region_id);
    const market=this.market(region);
    const here=market.places.find(place=>place.id===restaurantId && !place.estimated);
    const duty=here?this.db.prepare(`SELECT d.role_id AS role,c.name FROM duty_slots d
      JOIN characters c ON c.id=d.occupant_character_id WHERE d.service_shift_id=? ORDER BY d.slot_index`).all(here.shift):[];
    const roles=Object.entries(ROLE_SLOT_COUNTS).map(([role,capacity])=>({
      label:this.registry.roleById.get(role)?.label??role, capacity,
      team:members.filter(m=>{
        const job=this.registry.roleById.get(String(m.role));
        return (job?.parentRoleId??job?.id)===role;
      }).map(m=>m.name),
      working:duty.filter(person=>person.role===role).map(person=>person.name)
    }));
    const names=this.db.prepare("SELECT id,name FROM restaurants WHERE region_id=?").all(region);
    const rivals=market.places.map(p=>({name:names.find(r=>r.id===p.id)?.name,home:p.id===restaurantId,
      covers:p.covers,share:p.share,estimated:p.estimated,full:!p.eligible})).sort((a,b)=>b.share-a.share);
    return {name:house.name,open:!!here,roles,rivals,service:market.service,challenge:houseChallenge(this.db,restaurantId),budget:market.budget,remaining:market.remaining,
      seconds:Math.ceil((market.resetsAt-Date.now())/1000),covers:market.served.get(restaurantId)??0};
  }

  visitNpc(restaurantId:string,account:AuthenticatedAccount){
    const venue=this.db.prepare(`SELECT 1 FROM restaurants r JOIN employments e ON e.region_id=r.region_id
      WHERE r.id=? AND r.status='active' AND r.is_npc=1 AND e.status='active' AND e.character_id=?`)
      .get(restaurantId,account.characterId);
    if(!venue)throw new ApiError(403,"Visit an NPC restaurant in your employed region.");
    const shift=this.openShift(restaurantId,null);
    if(shift.prepUntil || shift.closedTraining || shift.state!=="open")
      throw new ApiError(409,"This restaurant isn’t seating guests yet.");
    if(shift.lastSeatingReached)throw new ApiError(409,"Last seating has passed. This restaurant is finishing its current tables.");
    return {id:shift.id};
  }

  // Production sessions use a rolling admission horizon for existing
  // station queries. Only an explicit close or the final worker's departure
  // turns it into the actual end of service. Unattended NPCs keep their timer.
  private checkStores(now:number,restart=false){
    if(!this.walkToWork || this.rehearsal)return;
    const stores=this.db.prepare(`SELECT s.id,s.state,s.opened_at,s.closes_at,
      MAX(COALESCE(p.left_at,p.last_seen_at)) last_active,
      MIN(CASE WHEN p.left_at IS NULL THEN p.last_seen_at END) oldest,
      COUNT(CASE WHEN p.character_id IS NOT NULL AND p.left_at IS NULL THEN 1 END) crew
      FROM service_shifts s LEFT JOIN shift_presences p ON p.service_shift_id=s.id AND p.kind='employee'
      WHERE s.state IN ('open','closing') AND s.manual_close=1 GROUP BY s.id`).all();
    for(const row of stores){
      const id=String(row.id);
      const last=Number(row.last_active??row.opened_at);
      let crew=Number(row.crew);
      // A dropped HTTP-only session may never signal leave(). Count the
      // reconnect grace once and stop charging at the last heartbeat.
      if(crew && Number(row.oldest)<=now-90_000) {
        const stale=this.db.prepare(`SELECT * FROM shift_presences WHERE service_shift_id=?
          AND kind='employee' AND left_at IS NULL AND last_seen_at<=?`).all(id,now-90_000);
        for(const p of stale)transaction(this.db,()=>this.releasePresence(p,Number(p.last_seen_at)));
        crew-=stale.length;
      }
      if(!crew && (restart || last+90_000<=now)){
        if(row.state==="open")this.endStore(id,last);
        else this.advanceClosing(id,now);
      }else if(row.state==="open" && Number(row.closes_at)<now+1_800_000){
        this.db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(now+3_600_000,id);
      }
    }
  }

  private endStore(id:string,at:number){
    this.db.prepare(`UPDATE service_shifts SET closes_at=MAX(opened_at,?),door_locked=1,
      version=version+1 WHERE id=? AND manual_close=1 AND state='open'`).run(at,id);
    this.balances.delete(id);
    return this.advanceClosing(id,at);
  }

  private retireEmptyNpcShifts(now:number){
    const empty=this.db.prepare(`SELECT s.id FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
      WHERE r.is_npc=1 AND s.state='open' AND s.manual_close=0 AND s.closes_at>? AND s.opened_at<=?
      AND NOT EXISTS(SELECT 1 FROM shift_presences p WHERE p.service_shift_id=s.id
        AND (p.left_at IS NULL OR p.left_at>?))`).all(now,now-90000,now-90000);
    for(const s of empty)this.closeShift(String(s.id),now);
  }

  openShift(restaurantId: string, account: AuthenticatedAccount | null, workers=1,hours:unknown=1): Record<string, unknown> {
    const restaurant = this.db.prepare("SELECT * FROM restaurants WHERE id = ? AND status = 'active'").get(restaurantId) as any;
    if (!restaurant) throw new ApiError(404, "Restaurant not found.");
    if(!restaurant.build_width)throw new ApiError(409,"Build the first room before starting service.");
    if (account && (restaurant.owner_character_id || restaurant.is_npc) && restaurant.owner_character_id !== account.characterId) {
      const emp = this.db.prepare("SELECT id FROM employments WHERE character_id = ? AND restaurant_id = ? AND status = 'active'").get(account.characterId, restaurantId) as any;
      if (!emp) throw new ApiError(403, "You must be the owner or employed here to open a shift.");
    }
    const existing=this.db.prepare(`SELECT id,state,opened_by_character_id FROM service_shifts
      WHERE restaurant_id=? AND state IN ('crew-call','open','closing')`).get(restaurantId) as any;
    if(existing){
      // A background simulation shouldn't consume a new hire's prep time.
      // Never replace a shift that any human has already joined, even on reconnect.
      const unattended=account && restaurant.is_npc && !this.rehearsal && !existing.opened_by_character_id &&
        existing.state==="open" && !this.db.prepare("SELECT 1 FROM shift_presences WHERE service_shift_id=?").get(existing.id);
      if(!unattended)return this.shiftSummary(existing.id);
    }
    ensureLayout(this.db, this.registry, restaurantId);
    const id = newId("shift");
    if(typeof hours!=="number" || !Number.isInteger(hours)||hours<1||hours>24)
      throw new ApiError(400,"Choose a whole number of hours from 1 to 24.");
    const manual=this.walkToWork && !this.rehearsal && !!account;
    const duration=this.rehearsal?180000:manual?3600000:hours*3600000;
    if(!restaurant.is_npc && !this.rehearsal){
      for(let day=worldDate().ordinal;day<=worldDate(Date.now()+(manual?0:duration-1)).ordinal;day++){
        if(!isOpen(this.db,restaurantId,day))throw new ApiError(409,"Closed on the owner’s calendar. Choose an open date or shorten the shift.");
      }
    }
    const prep=!this.rehearsal && (!restaurant.is_npc || !!account);
    if(existing)this.closeShift(existing.id);
    const now = Date.now();
    transaction(this.db, () => {
      this.db.prepare("INSERT INTO service_shifts (id, restaurant_id, opened_by_character_id, state, opened_at, closes_at, manual_close) VALUES (?, ?, ?, 'open', ?, ?, ?)")
        .run(id, restaurantId, account?.characterId ?? null, now, now + duration,Number(manual));
      if(!this.rehearsal)this.db.prepare("INSERT INTO shift_cleanup (shift_id) VALUES (?)").run(id);
      if(this.walkToWork && !this.rehearsal){
        const worn=wornDishMachine(this.db,id);
        if(worn)this.scheduleFilter(id,worn);
      }
      if(prep)this.db.prepare("UPDATE service_shifts SET service_mode='prep' WHERE id=?").run(id);
      if(prep && this.timedService){
        // A line is an intention to dine, not a reserved seat or regional sale.
        const wait=this.db.prepare("INSERT INTO opening_line(shift_id,id,size,arrived_at,admit_at) VALUES(?,?,?,?,?)");
        wait.run(id,newId("party"),2,now,now+PREP_MS);
        wait.run(id,newId("party"),3,now+180000,now+PREP_MS+10000);
      }
      const rates=restaurantRates(this.db,restaurantId);
      const insertSlot = this.db.prepare("INSERT INTO duty_slots (id, service_shift_id, role_id, slot_index, label, staffing, handoff_state, workload, updated_at, hourly_cents) VALUES (?, ?, ?, ?, ?, 'npc', 'steady', 50, ?, ?)");
      for (const role of this.registry.content.roles.filter((entry) => entry.kind === "base")) {
        const count = ROLE_SLOT_COUNTS[role.id] ?? 1;
        for (let index = 0; index < count; index += 1) insertSlot.run(newId("duty"), id, role.id, index, `${role.label} ${index + 1}`, now,this.rehearsal?0:rates[role.id]!);
      }
    });
    if(!prep)this.openDiningRoom(id,workers);
    return this.shiftSummary(id);
  }

  declareTraining(account:AuthenticatedAccount,body:Record<string,unknown>){
    const id=String(body.shiftId??"");
    requireFit(this.db,id,account.characterId);
    if(declareTraining(this.db,id,account.characterId))this.emitSnapshot(id);
    return {closedTraining:true};
  }

  // The persisted mode is the gate for every admission path, including
  // regional demand. Ticks and a join at the deadline can race safely.
  private advancePrep(now:number){
    const ready=this.db.prepare(`SELECT id FROM service_shifts WHERE state='open' AND service_mode='prep'
      AND opened_at<=? AND closes_at>?`).all(now-PREP_MS,now);
    for(const row of ready)this.openDiningRoom(String(row.id),1,true);
    const due=this.db.prepare(`SELECT q.*,r.region_id FROM opening_line q
      JOIN service_shifts s ON s.id=q.shift_id JOIN restaurants r ON r.id=s.restaurant_id
      WHERE q.admitted_at IS NULL AND s.state='open' AND s.service_mode='open' AND s.door_locked=0 AND s.closes_at>?
        AND q.admit_at<=? AND q.admit_at+60000>? ORDER BY q.admit_at`).all(now,now,now);
    for(const row of due)transaction(this.db,()=>{
      const shift=String(row.shift_id),size=Number(row.size);
      // Pausing at opening or resuming a late tick must not release a batch.
      if(this.db.prepare(`SELECT 1 FROM opening_line WHERE shift_id=? AND
        (admitted_at>? OR (admitted_at IS NULL AND admit_at<? AND admit_at+60000>?))`)
        .get(shift,now-10000,row.admit_at!,now))return;
      const market=this.market(String(row.region_id));
      const place=market.places.find(p=>p.shift===shift);
      if(!place?.eligible || market.remaining<size || place.covers+size>Math.ceil(market.budget*place.share/100))return;
      // Opening parties use the same appeal limit as immediate starts.
      // Keep each group intact. A failed inspection turns away the second
      // group, leaving its covers in the regional pool for another house.
      if(place.attraction<1 && Number(this.db.prepare(`SELECT COALESCE(SUM(size),0) n FROM opening_line
          WHERE shift_id=? AND admitted_at IS NOT NULL`).get(shift)?.n)+size>Math.floor(5*place.attraction)){
        this.db.prepare("DELETE FROM opening_line WHERE id=? AND admitted_at IS NULL").run(row.id!);
        this.bump(shift);
        return;
      }
      if(this.createParty(shift,"npc",null,size,undefined,String(row.id))){
        this.db.prepare("UPDATE opening_line SET admitted_at=? WHERE id=?").run(now,row.id!);
        this.bump(shift);
      }
    });
  }

  private openDiningRoom(id:string,workers:number,afterPrep=false){
    const nearby=transaction(this.db,()=>{
      if(afterPrep && !this.db.prepare(`UPDATE service_shifts SET service_mode='open',version=version+1
        WHERE id=? AND state='open' AND service_mode='prep'`).run(id).changes)return [];
      const restaurant=this.db.prepare(`SELECT r.* FROM restaurants r JOIN service_shifts s
        ON s.restaurant_id=r.id WHERE s.id=?`).get(id) as any;
      if(this.timedService && !this.rehearsal)
        reopenSurfaces(this.db,restaurant.id,this.offerWipe(id));
      const plan=restaurant.is_npc?null:opposition(this.db,restaurant.region_id,restaurant.id);
      if(plan)recordOpponent(this.db,id,restaurant.id,plan,3*(this.rehearsal?workers:1));
      // The first two tables are charged to the region just like later arrivals.
      const market=this.market(restaurant.region_id);
      const opening=market.places.find(p=>p.shift===id);
      if(opening && !opening.covers && !this.db.prepare("SELECT 1 FROM opening_line WHERE shift_id=?").get(id)){
        let available=Math.min(Math.floor(5*opening.attraction),market.remaining,Math.ceil(market.budget*opening.share/100));
        for(const requested of [2,3]){
          const n=Math.min(available,requested);
          if(n>0)this.createParty(id,"npc",null,n);
          available-=n;
        }
      }
      this.fillRoleQueues(id);
      return plan?.nearby??[];
    });
    if(this.fixtureRivals)for(const neighbor of nearby)this.openShift(String(neighbor.id),null);
  }

  listShifts(regionId?: string): Array<Record<string, unknown>> {
    const rows = (regionId ? this.db.prepare(`
      SELECT s.*, r.name AS restaurant_name, r.region_id, r.rating, r.sanitation,
        (SELECT COUNT(*) FROM duty_slots d WHERE d.service_shift_id = s.id AND d.staffing = 'npc') AS open_slots,
        (SELECT COUNT(*) FROM shift_presences p WHERE p.service_shift_id = s.id AND p.left_at IS NULL) AS players
      FROM service_shifts s JOIN restaurants r ON r.id = s.restaurant_id
      WHERE s.state IN ('crew-call','open','closing') AND r.region_id = ? ORDER BY s.opened_at DESC
    `).all(regionId) : this.db.prepare(`
      SELECT s.*, r.name AS restaurant_name, r.region_id, r.rating, r.sanitation,
        (SELECT COUNT(*) FROM duty_slots d WHERE d.service_shift_id = s.id AND d.staffing = 'npc') AS open_slots,
        (SELECT COUNT(*) FROM shift_presences p WHERE p.service_shift_id = s.id AND p.left_at IS NULL) AS players
      FROM service_shifts s JOIN restaurants r ON r.id = s.restaurant_id
      WHERE s.state IN ('crew-call','open','closing') ORDER BY s.opened_at DESC
    `).all()) as any[];
    return rows.map((row) => {
      const furnitureEffects = getFurnitureEffects(this.db, this.registry, row.restaurant_id);
      return {
        id: row.id,
        restaurantId: row.restaurant_id,
        restaurantName: row.restaurant_name,
        regionId: row.region_id,
        service:regionalTime(row.region_id),
        state: row.state,
        ...prepState(this.db,row),
        ...seatingNow(row),
        openedAt: row.opened_at,
        closesAt: row.closes_at,
        rating: effectiveRestaurantRating(Number(row.rating), furnitureEffects.restaurantRating),
        reviewRating: Number(row.rating),
        furnitureRating: furnitureEffects.restaurantRating,
        furnitureEffects,
        sanitation: row.sanitation,
        openSlots: row.open_slots,
        players: row.players,
      };
    });
  }

  shiftSummary(shiftId: string): Record<string, unknown> {
    const row = this.db.prepare("SELECT s.*, r.name AS restaurant_name, r.region_id FROM service_shifts s JOIN restaurants r ON r.id = s.restaurant_id WHERE s.id = ?").get(shiftId) as any;
    if (!row) throw new ApiError(404, "Shift not found.");
    return {
      id: row.id,
      restaurantId: row.restaurant_id,
      restaurantName: row.restaurant_name,
      regionId: row.region_id,
      service:regionalTime(row.region_id),
      state: row.state,
      ...prepState(this.db,row),
      ...seatingNow(row),
      openedAt: row.opened_at,
      closesAt: row.closes_at,
      version: row.version,
      dutySlots: this.liveDutySlots(shiftId),
    };
  }

  join(account: AuthenticatedAccount, shiftId: string, body: Record<string, unknown>): Record<string, unknown> {
    this.expireVisits(Date.now(),shiftId);
    this.advanceClosing(shiftId);
    this.advancePrep(Date.now());
    const shift = activeShift(this.db, shiftId);
    const kind = String(body.kind ?? "employee");
    if(kind==="guest" && shift.service_mode!=="open")
      throw new ApiError(409,shift.service_mode==="training"?"Closed for training.":"The crew is preparing to open.");
    if(kind==="guest" && shift.state==="closing")throw new ApiError(409,"Last call has passed. Only cleanup remains.");
    if (kind !== "employee" && kind !== "guest") throw new ApiError(400, "Join as employee or guest.");
    const restaurant = this.db.prepare("SELECT id, region_id, owner_character_id, is_npc FROM restaurants WHERE id = ?").get(shift.restaurant_id) as any;
    const isOwner = restaurant.owner_character_id === account.characterId;
    if (kind === "employee" && !isOwner) {
      const emp = this.db.prepare("SELECT id,role_id FROM employments WHERE character_id = ? AND restaurant_id = ? AND status = 'active'").get(account.characterId, shift.restaurant_id) as any;
      if (!emp) throw new ApiError(403, "You must be employed at this restaurant to work a shift.");
      if(restaurant.is_npc && !this.rehearsal){
        const base=(role:string)=>this.registry.roleById.get(role)?.parentRoleId??role;
        if(base(String(body.roleId))!==base(emp.role_id) && !promotion(this.db,emp.id).unlocked)
          throw new ApiError(403,"Clock in for your hired job. Earn a promotion here to choose another duty.");
      }
    }
    if (kind === "guest") {
      const emp = this.db.prepare("SELECT region_id FROM employments WHERE character_id = ? AND status = 'active'").get(account.characterId) as any;
      if (!emp || emp.region_id !== restaurant.region_id) throw new ApiError(403, "You can only visit restaurants in your employed region.");
      // Guest seats cannot tend the kitchen. Switching directly must not
      // strand hot food or hide it from the employee expiry pass.
      if (this.cookingShifts.has(shiftId)) this.expirePans(shiftId);
      if (this.db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state='claimed'
        AND claimed_by_character_id=? AND json_extract(context_json,'$.panAt') IS NOT NULL`)
        .get(shiftId,account.characterId)) throw new ApiError(409,"Turn your pans before taking a guest seat.");
    }
    const spawn = this.findSafeSpawn(shift.restaurant_id, account.characterId);
    const now = Date.now();
    let roleId: string | null = null;
    let dutySlotId: string | null = null;
    let partyId: string | null = null;
    let carXp: ReturnType<typeof startCommute> = null;
    transaction(this.db, () => {
      const prior = this.db.prepare("SELECT * FROM shift_presences WHERE service_shift_id = ? AND character_id = ?").get(shiftId, account.characterId) as any;
      if (prior?.duty_slot_id && prior.left_at===null) {
        this.db.prepare("DELETE FROM training_tables WHERE service_shift_id=? AND character_id=?")
          .run(shiftId,account.characterId);
        clockOut(this.db,prior,now,kind!=="employee");
        this.releaseDutySlot(prior.duty_slot_id);
      }
      if (kind === "employee") {
        if(this.db.prepare(`SELECT 1 FROM shift_presences p JOIN characters c ON c.id=p.character_id
          WHERE c.account_id=? AND p.left_at IS NULL AND p.kind='employee'
          AND (p.character_id<>? OR p.service_shift_id<>?)`).get(account.id,account.characterId,shiftId))
          throw new ApiError(409,"Clock out of your other shift first.");
        carXp=startCommute(this.db,this.registry,shiftId,account.characterId,now);
        const selected = this.registry.roleById.get(String(body.roleId ?? ""));
        if (!selected) throw new ApiError(400, "Choose a valid role.");
        roleId = selected.parentRoleId ?? selected.id;
        // Prefer an idle handover. In particular, don't send a loaded tray
        // back to the pass just because a second server clocked in.
        const unstaffed = this.db.prepare("SELECT * FROM duty_slots WHERE service_shift_id = ? AND role_id = ? AND staffing = 'npc' ORDER BY slot_index").all(shiftId,roleId);
        const vacant=unstaffed.filter(s=>!this.coworkers.leading(shiftId,String(s.id)));
        if(!vacant.length && unstaffed.length)throw new ApiError(409,"Your coworker is seating guests. Clock in once they finish.");
        const slot = (vacant.find(s=>!this.coworkers.working(shiftId,String(s.id)) && !this.coworkers.tending(shiftId,String(s.id)))
          ??vacant.find(s=>!this.coworkers.loaded(shiftId,String(s.id)) && !this.coworkers.tending(shiftId,String(s.id)))
          ??vacant.find(s=>!this.coworkers.loaded(shiftId,String(s.id)))??vacant[0]) as any;
        if(restaurant.owner_character_id){
          const free=Number(this.db.prepare("SELECT COUNT(*) n FROM duty_slots WHERE service_shift_id=? AND role_id=? AND staffing='npc'").get(shiftId,roleId)!.n);
          if(free && free<=reserved(this.db,restaurant.owner_character_id,account.characterId,roleId,shiftId))
            throw new ApiError(409,"That seat is reserved by a ready teammate.");
          this.db.prepare("UPDATE crew_members SET ready_until=0 WHERE character_id=? AND leader_id=?").run(account.characterId,restaurant.owner_character_id);
        }
        if (!slot) throw new ApiError(409, "Every slot for that role is currently player-staffed.");
        if(body.expectedHourlyCents!==undefined && !this.rehearsal && body.expectedHourlyCents!==slot.hourly_cents)
          throw new ApiError(409,"Hourly pay changed. Review the rate before clocking in.");
        dutySlotId = slot.id;
        this.db.prepare("UPDATE duty_slots SET occupant_character_id = ?, cover_role=NULL, staffing = 'player', handoff_state = 'joining', joined_at = ?, updated_at = ? WHERE id = ?")
          .run(account.characterId, now, now, slot.id);
        this.db.prepare("UPDATE characters SET active_role_id = ? WHERE id = ?").run(String(body.roleId), account.characterId);
      } else {
        const guests=this.db.prepare(`SELECT COUNT(*) AS n FROM shift_presences
          WHERE service_shift_id=? AND kind='guest' AND character_id<>? AND left_at IS NULL`).get(shiftId,account.characterId);
        if(Number(guests?.n)>=GUEST_SEATS)throw new ApiError(409,"Both visiting seats are taken. Try another shift.");
        const existingParty = this.db.prepare("SELECT id FROM parties WHERE service_shift_id = ? AND guest_character_id = ? AND departed_at IS NULL AND state<>'walked-out'").get(shiftId, account.characterId) as any;
        partyId = existingParty?.id ?? this.createParty(shiftId, "player", account.characterId, Math.max(1, Math.min(16, Number(body.partySize) || 2)));
        if(!existingParty && partyId && this.timedService && !this.rehearsal && (this.walkToWork || body.dineIn===true))
          beginVisit(this.db,this.registry,String(shift.restaurant_id),String(partyId));
      }
      this.db.prepare(`INSERT INTO shift_presences
        (service_shift_id, character_id, kind, role_id, duty_slot_id, position_x, position_y, joined_at, last_seen_at, left_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, NULL)
        ON CONFLICT(service_shift_id, character_id) DO UPDATE SET kind = excluded.kind, role_id = excluded.role_id, duty_slot_id = excluded.duty_slot_id, position_x = excluded.position_x, position_y = excluded.position_y, joined_at = excluded.joined_at, last_seen_at = excluded.last_seen_at, left_at = NULL`)
        .run(shiftId, account.characterId, kind, roleId, dutySlotId, spawn.x, spawn.y, now, now);
      if(this.timedService && !this.rehearsal && kind==="employee"){
        if(this.walkToWork && !shift.manual_close && shift.state==="open" && shift.service_mode!=="training")
          this.db.prepare("UPDATE service_shifts SET manual_close=1,closes_at=? WHERE id=?").run(now+3_600_000,shiftId);
        clockInHands(this.db,shiftId,account.characterId,shift.service_mode==="prep"?Math.max(now,shift.opened_at+PREP_MS):now);
        interruptWash(this.db,shiftId,account.characterId,now);
      }
      this.bump(shiftId);
    });
    this.emitSnapshot(shiftId);
    const guestRestriction=kind==="guest"?this.assessVisit(account,kind,restaurant).restriction:"";
    return { timedService:this.timedService,shiftId, carXp, uses:uses(this.db,account.characterId,shiftId), restaurantId: shift.restaurant_id, kind, roleId, dutySlotId, partyId, guestRestriction, snapshot: this.view(this.snapshot(shiftId),account.characterId) };
  }

  private releasePresence(current:any,now:number): void {
    const shiftId=current.service_shift_id;
    if(this.managerCalls.get(shiftId)?.by===current.character_id)this.managerCalls.delete(shiftId);
    this.motion.leave(shiftId,current.character_id);
    interruptWash(this.db,shiftId,current.character_id,now);
    if(carriedDishes(this.db,shiftId).some(t=>t.workerId===current.character_id)){
      dropDishes(this.db,shiftId,current.character_id);
      this.refillCleanup(shiftId);
    }
    this.db.prepare("DELETE FROM floor_tools WHERE shift_id=? AND worker=?").run(shiftId,current.character_id);
    this.bufferedCooks.delete(shiftId+":"+current.character_id);
    this.atGrill.delete(shiftId+":"+current.character_id);
    this.db.prepare("DELETE FROM egg_timers WHERE shift_id=? AND character_id=? AND due_at IS NULL").run(shiftId,current.character_id);
    // Leaving, disconnecting or restarting the host cannot reroll a hot pan.
    if (current.kind==="employee") this.expirePans(shiftId,Date.now(),current.character_id);
    this.rounds.cancel(shiftId,current.character_id,true);
    clockOut(this.db,current,now);
    if (current.duty_slot_id) this.releaseDutySlot(current.duty_slot_id);
    this.db.prepare("UPDATE shift_presences SET left_at = ?, last_seen_at = ? WHERE service_shift_id = ? AND character_id = ?")
      .run(now,now,shiftId,current.character_id);
    this.unclaim(shiftId,current.character_id);
    this.bump(shiftId);
  }

  heartbeat(account:AuthenticatedAccount,shiftId:string) {
    this.db.prepare(`UPDATE shift_presences SET last_seen_at=? WHERE service_shift_id=? AND character_id=?
      AND left_at IS NULL AND last_seen_at<?`).run(Date.now(),shiftId,account.characterId,Date.now()-1000);
  }

  practice(account:AuthenticatedAccount,body:Record<string,unknown>) {
    return practice(this.db,this.registry,account.characterId,body,shiftId=>{
      this.rounds.cancel(shiftId,account.characterId);
      this.emitSnapshot(shiftId);
    });
  }

  leave(account: AuthenticatedAccount, shiftId: string, clockingOut=true): void {
    this.expireVisits(Date.now(),shiftId);
    // A deliberate exit frees an unpaid table. A socket interruption keeps
    // it and the guest can reconnect without ordering or paying twice.
    if(clockingOut){
      const open=this.db.prepare(`SELECT p.id FROM parties p JOIN dining_visits v ON v.party_id=p.id
        WHERE p.service_shift_id=? AND p.guest_character_id=? AND p.departed_at IS NULL
        AND v.stage NOT IN ('paid','closed') AND EXISTS(SELECT 1 FROM shift_presences x
          WHERE x.service_shift_id=p.service_shift_id AND x.character_id=p.guest_character_id AND x.kind='guest' AND x.left_at IS NULL)`)
        .get(shiftId,account.characterId);
      if(open){
        this.expireVisits(Date.now(),shiftId,String(open.id));
        this.emitSnapshot(shiftId);
        if(this.estimateRivals && this.db.prepare(`SELECT 1 FROM service_shifts s JOIN restaurants r ON s.restaurant_id=r.id
          WHERE s.id=? AND r.is_npc=1 AND s.manual_close=0 AND NOT EXISTS(SELECT 1 FROM shift_presences
            WHERE service_shift_id=s.id AND left_at IS NULL)`).get(shiftId))this.closeShift(shiftId);
        return;
      }
    }
    // The guest can still dismiss the receipt after the server freed the seat.
    if(this.db.prepare(`SELECT 1 FROM shift_presences WHERE service_shift_id=? AND character_id=?
      AND kind='guest' AND left_at IS NOT NULL`).get(shiftId,account.characterId))return;
    const current = presence(this.db, shiftId, account.characterId);
    transaction(this.db, () => {
      this.releasePresence(current,Date.now());
      if(clockingOut)rollShiftLoot(this.db,this.registry,shiftId,account.characterId);
    });
    this.moveIntents.delete(`${shiftId}:${account.characterId}`);
    if(current.kind==="employee" && this.walkToWork && this.db.prepare(`SELECT 1 FROM service_shifts s
      WHERE s.id=? AND s.manual_close=1 AND s.state='open' AND NOT EXISTS(
        SELECT 1 FROM shift_presences p WHERE p.service_shift_id=s.id AND p.kind='employee' AND p.left_at IS NULL)`)
      .get(shiftId)){
      if(clockingOut){
        if(!this.endStore(shiftId,Date.now()))this.emitSnapshot(shiftId);
        return;
      }
      storeDoor(this.db,shiftId,true);
    }
    if(clockingOut && this.estimateRivals && this.db.prepare(`SELECT 1 FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
      WHERE s.id=? AND s.state='open' AND s.manual_close=0 AND r.is_npc=1 AND s.closes_at>?
      AND NOT EXISTS(SELECT 1 FROM shift_presences WHERE service_shift_id=s.id AND left_at IS NULL)`).get(shiftId,Date.now())){
      this.closeShift(shiftId);
      return;
    }
    if(!this.advanceClosing(shiftId))this.emitSnapshot(shiftId);
  }

  // A batch is ordered, not atomic. If a coworker wins a claim we must still
  // process later independent actions. Publish only the final state.
  handleBatch(account:AuthenticatedAccount,shiftId:string,commands:(CommandEnvelope&{ageMs:number})[]) {
    if (!Array.isArray(commands) || !commands.length || commands.length>32 || !shiftId)
      throw new ApiError(400,"Expected 1–32 shift inputs.");
    let previous=1000;
    for(const c of commands) {
      if(!c || typeof c.id!=="string" || typeof c.type!=="string" || c.shiftId!==shiftId ||
          !Number.isInteger(c.ageMs) || c.ageMs<0 || c.ageMs>previous || (c.type==="move" && !c.payload?.runs))
        throw new ApiError(400,"Invalid or unordered shift inputs.");
      previous=c.ageMs;
    }
    const arrival=Date.now();
    return this.resolveFrame(shiftId,[{account,commands:commands.map(c=>({...c,issuedAt:arrival-c.ageMs}))}])[0]!;
  }

  // Merge individual actions, not whole packets. The first valid input wins
  // each contested resource, even if different cooks win two tickets in the
  // same frame. Ties preserve receipt order and each sender's own click order.
  resolveFrame(shiftId:string,packets:TimedPacket[],publish=true) {
    const replies:Receipt[][]=packets.map(()=>[]);
    const timeline=packets.flatMap(({account,commands},packet)=>
      commands.map((command,index)=>({account,command,packet,index})));
    timeline.sort((a,b)=>a.command.issuedAt-b.command.issuedAt);
    this.batchShift=shiftId;
    try {
      for(const {account,command,packet,index} of timeline){
        try {
          const result=this.handleCommand(account,command,command.issuedAt);
          replies[packet]![index]={commandId:command.id,result};
        } catch (error) {
          const status=error instanceof ApiError ? error.status : 400;
          replies[packet]![index]={commandId:command.id,error:{status,message:error instanceof Error?error.message:"Invalid input."}};
        }
      }
      return replies;
    } finally {
      this.batchShift="";
      if(publish)this.emitSnapshot(shiftId);
    }
  }

  handleCommand(account: AuthenticatedAccount, command: CommandEnvelope, inputAt=Date.now()): Record<string, unknown> {
    // A click just before last call still belongs to service even if the
    // collection window ends after close. Never reopen an already closed shift.
    this.updateCalendar(inputAt);
    if (!command.id || command.id.length > 100) throw new ApiError(400, "Every command needs a bounded idempotency id.");
    const shiftId = String(command.shiftId ?? "");
    this.expireVisits(inputAt,shiftId);
    this.advanceClosing(shiftId,inputAt);
    const shift=activeShift(this.db, shiftId);
    const current = presence(this.db, shiftId, account.characterId);
    this.heartbeat(account,shiftId);
    const cached = this.db.prepare("SELECT result_json FROM command_log WHERE character_id = ? AND command_id = ?").get(account.characterId, command.id) as any;
    if (cached) return json(cached.result_json, {});
    // Players can coordinate during prep, closed training and cleanup.
    // A private message never advances service, claims work or moves anyone.
    if(command.type==="social.dm" || command.type==="social.mute"){
      const response=socialCommand(this.db,shiftId,account.characterId,command.id,command.type,command.payload??{});
      this.emitSnapshot(shiftId);
      return response;
    }
    if (this.cookingShifts.has(shiftId)) this.expirePans(shiftId,Date.now(),undefined,inputAt);
    const prepping=(command.type==="kitchen.portion" || command.type==="kitchen.prep") && shift.service_mode==="prep";
    const planning=["shift.seating","manager.assign","floor.tool","hygiene.wash","shift.door","shift.close"].includes(command.type) && shift.service_mode==="prep";
    if(shift.service_mode!=="open" && !prepping && !planning && command.type!=="move" && !command.type.startsWith("timer."))
      throw new ApiError(409,"Service is closed. Use Training or the supply closet.");
    if(shift.state==="closing" && command.type.startsWith("guest."))throw new ApiError(409,"Service has ended.");
    if(current.kind==="guest" && ["guest.challenge","guest.reorder"].includes(command.type) &&
      this.db.prepare("SELECT 1 FROM dining_visits v JOIN parties p ON p.id=v.party_id WHERE p.service_shift_id=? AND p.guest_character_id=?").get(shiftId,account.characterId))
      throw new ApiError(409,"Order from your table’s menu.");
    if((command.type.startsWith("task.") || command.type.startsWith("kitchen.") ||
      command.type.startsWith("manager.") || command.type.startsWith("floor.") || command.type==="table.checkin" || command.type==="hygiene.wash") &&
      this.db.prepare("SELECT 1 FROM training_tables WHERE character_id=?").get(account.characterId))
      throw new ApiError(409,"Leave training before returning to live work.");
    const payload = command.payload ?? {};
    let result: Record<string, unknown>;
    const cookKey=shiftId+":"+account.characterId;
    if(this.timedService && !this.rehearsal && current.kind==="employee" &&
      !["move","task.release","kitchen.leave","shift.door","shift.close"].includes(command.type) &&
      !(command.type==="floor.tool" && payload.operation==="return"))
      requireFit(this.db,shiftId,account.characterId,inputAt);
    if(this.motion.recent(shiftId,account.characterId,inputAt) &&
      ["task.action","task.claim","floor.check","floor.pickup","floor.unload","table.checkin"].includes(command.type))
      throw new ApiError(409,"Regain your footing first.");
    if(this.timedService && !this.rehearsal && current.kind==="employee" &&
      (command.type.startsWith("kitchen.") || command.type.startsWith("task.") ||
       command.type.startsWith("floor.") || command.type==="manager.visit" || command.type==="table.checkin") &&
      hands(this.db,shiftId,account.characterId,inputAt).washingUntil)
      throw new ApiError(409,"Finish washing or move to cancel.");
    if(["move","floor.check","task.claim","kitchen.leave"].includes(command.type))this.atGrill.delete(cookKey);
    // Starting heat, switching pans and quick turns are separate commands
    // from a claim. Validate the current position again, even with a live UI.
    let nearbyRanges:Set<string>|undefined;
    if(this.walkToWork && !this.rehearsal && current.kind==="employee" &&
      ["kitchen.start","kitchen.focus","kitchen.turn","kitchen.portion","kitchen.prep"].includes(command.type)){
      const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
      const prep=command.type==="kitchen.portion" || command.type==="kitchen.prep";
      if(!prep)nearbyRanges=burnersInReach(this.registry,current,layout);
      // Focus and turn follow the persisted pan, never client coordinates.
      const pan=command.type==="kitchen.focus" || command.type==="kitchen.turn" ?
        this.db.prepare(`SELECT json_extract(context_json,'$.burnerObjectId') AS burnerObjectId FROM service_tasks
          WHERE service_shift_id=? AND id=? AND claimed_by_character_id=? AND state='claimed'`)
          .get(shiftId,String(payload.taskId??""),account.characterId):undefined;
      requireWorkPosition(this.db,this.registry,current,layout,{},pan??{},prep?"prep":"sear",true,nearbyRanges);
    }
    switch (command.type) {
      case "hygiene.wash": {
        if(!this.timedService || this.rehearsal || shift.state!=="open")throw new ApiError(409,"Wash during live service.");
        if(carriedDishes(this.db,shiftId).some(t=>t.workerId===account.characterId))
          throw new ApiError(409,"Drop the bus tub at the dish pit first.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        result=washHands(this.db,this.registry,current,layout,Math.max(current.joined_at,inputAt));
        this.rounds.cancel(shiftId,account.characterId,true);
        this.moveIntents.delete(cookKey);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "floor.unload": {
        if(current.kind!=="employee")throw new ApiError(403,"Staff only.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        if(payload.bagTaskId){
          const exit={x:Number(payload.x),y:Number(payload.y)};
          if(!nearExteriorDoor(current,layout,exit))throw new ApiError(409,"Walk to an outside door with the bag.");
          const done=this.db.prepare(`UPDATE service_tasks SET state='completed',updated_at=?,completed_at=?
            WHERE id=? AND service_shift_id=? AND state='claimed' AND claimed_by_character_id=?
            AND activity_id='dishwasher-scrape-waste' AND json_extract(context_json,'$.bagCarried')=1`)
            .run(inputAt,inputAt,String(payload.bagTaskId),shiftId,account.characterId);
          if(!done.changes)throw new ApiError(409,"Pick up the tied bag first.");
          dirtyHands(this.db,shiftId,account.characterId,"Trash",inputAt);
          this.bump(shiftId);
          this.emitSnapshot(shiftId);
          result={bagRemoved:true};
          break;
        }
        requireWorkPosition(this.db,this.registry,current,layout,{},{},"scrub",true);
        const pieces=transaction(this.db,()=>{
          const count=dropDishes(this.db,shiftId,account.characterId);
          if(count && this.timedService && !this.rehearsal)dirtyHands(this.db,shiftId,account.characterId,"Dirty dishes",inputAt);
          this.refillCleanup(shiftId);
          return count;
        });
        result={pieces,message:"Dishes dropped off."};
        break;
      }
      case "floor.tool": {
        if(carriedDishes(this.db,shiftId).some(t=>t.workerId===account.characterId) && payload.operation==="take")
          throw new ApiError(409,"Drop the bus tub at the dish pit first.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        result=handleTool(this.db,current,layout,payload.tool,payload.operation);
        this.rounds.cancel(shiftId,account.characterId,true);
        break;
      }
      case "shift.door":
      case "shift.close": {
        if(!canCloseStore(this.db,shiftId,account.characterId))
          throw new ApiError(403,"Ask the working owner or manager to control the door.");
        if(command.type==="shift.door"){
          result=storeDoor(this.db,shiftId,payload.locked);
        }else{
          if(!shift.door_locked)throw new ApiError(409,"Lock the door before closing.");
          if(this.db.prepare(`SELECT 1 FROM parties WHERE service_shift_id=? AND departed_at IS NULL AND state<>'walked-out'`).get(shiftId))
            throw new ApiError(409,"Finish serving the remaining tables first.");
          const closed=this.endStore(shiftId,Math.max(current.joined_at,inputAt));
          result={doorLocked:true,state:closed?"closed":"closing"};
        }
        this.emitSnapshot(shiftId);
        break;
      }
      case "shift.seating": {
        if(current.kind!=="employee" || !trainingLead(this.db,shiftId,account.characterId))
          throw new ApiError(403,"Only the owner or the manager on duty can change seating.");
        if(shift.state!=="open" || inputAt>=shift.closes_at || !this.db.prepare(
          "SELECT 1 FROM restaurants WHERE id=? AND is_npc=0 AND status='active'").get(shift.restaurant_id))
          throw new ApiError(409,"Seating controls need an active player restaurant.");
        result=changeSeating(this.db,shift,payload,inputAt);
        this.emitSnapshot(shiftId);
        break;
      }
      case "kitchen.prep":
      case "kitchen.portion": {
        if(current.kind!=="employee")throw new ApiError(403,"Clock in to prepare ingredients.");
        if(shift.state!=="open" || inputAt<Number(shift.opened_at) || inputAt>=Number(shift.closes_at))
          throw new ApiError(409,"Prep is available before opening and during service.");
        const prepBonus=editionBonus(this.db,this.registry,account.characterId,current.role_id,"cook",{
          activityId:"cook-knife-prep",first:true,final:true,controlled:true,success:true,guest:false,
          rush:Boolean(regionalTime(String(this.db.prepare("SELECT region_id FROM restaurants WHERE id=?")
            .get(shift.restaurant_id)!.region_id),inputAt).rush),late:0,pressure:0,timing:0,
        },shiftId);
        if(command.type==="kitchen.prep"){
          receive(this.db,String(shift.restaurant_id),Date.now());
          result=prepIngredient(this.db,String(shift.restaurant_id),shiftId,account.characterId,payload,inputAt,prepBonus);
        }else result=portionWhole(this.db,String(shift.restaurant_id),shiftId,account.characterId,payload,inputAt,prepBonus);
        if(this.timedService && !this.rehearsal)
          useStation(this.db,String(shift.restaurant_id),"prep",this.offerWipe(shiftId));
        this.atGrill.delete(cookKey);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "timer.wind":
      case "timer.set":
      case "timer.clear":
        result=adjustTimer(this.db,this.registry,shiftId,account.characterId,command.type,payload,inputAt);
        this.emitSnapshot(shiftId);
        break;
      case "floor.check":
      case "kitchen.start":
      case "kitchen.leave":
      case "kitchen.focus":
      case "kitchen.turn": {
        if (current.kind!=="employee") throw new ApiError(403,"Only working crew can check a station.");
        if (shift.state==="closing") throw new ApiError(409,"Service has ended.");
        if (command.type==="floor.check") {
          this.moveIntents.delete(shiftId+":"+account.characterId);
          result=this.rounds.go(this.snapshot(shiftId),current,String(payload.spotId??""),payload.applianceId);
        } else if (command.type==="kitchen.focus") {
          // Editing focus is atomic. Both slots keep their original stove,
          // claim clock, heating rate and sensing roll, even across retries.
          result=transaction(this.db,()=>{
            const owned=this.db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=?
              AND owner_role_id='cook' AND state='claimed' AND claimed_by_character_id=?`);
            const source=owned.get(String(payload.from??""),shiftId,account.characterId);
            const target=owned.get(String(payload.taskId??""),shiftId,account.characterId);
            if(!target || target.phase_index!==payload.phase || source?.id===target.id ||
              (payload.from!==undefined && (!source || source.phase_index!==payload.fromPhase)))
              throw new ApiError(409,"Choose another cut you are cooking.");
            const ctx=JSON.parse(String(target.context_json));
            if(!ctx.visual||ctx.panAt==null||ctx.panAttended)
              throw new ApiError(409,"That grill position is no longer available.");
            if(source){
              const old=JSON.parse(String(source.context_json));
              if(!old.visual || challengeKind(source as any)!=="sear")
                throw new ApiError(409,"Return to the grill first.");
              if(old.panAt!=null){
                if(!old.panAttended)throw new ApiError(409,"Return to the grill first.");
                leavePan(this.db,shiftId,account.characterId,{taskId:source.id,phase:source.phase_index,rotation:payload.rotation});
              }else this.unclaim(shiftId,account.characterId,String(source.id));
            }else if(!this.rounds.atStove(this.snapshot(shiftId),current,this.atGrill.has(cookKey))){
              throw new ApiError(409,"Visit the kitchen to resume cooking.");
            }
            const challenge=visualChallenge(target as any,ctx);
            this.db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.panAttended',json('true'))
              WHERE id=?`).run(target.id!);
            return {taskId:target.id,focused:true,panActive:true,challenge:recipeForClient(challenge),
              applianceId:ctx.burnerObjectId,position:ctx.burnerPosition,
              ...(challenge.recipe?.portion?{portion:challenge.recipe.portion}:{}),
              panScale:panScale(challenge),panLabel:ctx.panLabel,rotation:ctx.panRotation??0,heatedMs:Math.max(0,Date.now()-ctx.panAt)};
          });
          this.bump(shiftId);
        } else if (command.type==="kitchen.start") {
          // Claiming a recipe does not reserve hardware. Check availability
          // and occupy the physical burner together on the actual start.
          result=transaction(this.db,()=>startPan(this.db,this.registry,shiftId,account.characterId,payload,inputAt,nearbyRanges));
          if (this.batchShift) this.bufferedCooks.add(shiftId+":"+account.characterId);
          this.cookingShifts.add(shiftId);
          this.bump(shiftId);
        } else if (command.type==="kitchen.leave") {
          result=leavePan(this.db,shiftId,account.characterId,payload);
          this.bump(shiftId);
        } else {
          result=this.actOnTask(account,current,shiftId,payload,true,undefined,inputAt);
          this.rounds.cancel(shiftId,account.characterId);
          break;
        }
        this.emitSnapshot(shiftId);
        break;
      }
      case "move": {
        if(current.kind==="guest" && this.db.prepare("SELECT 1 FROM dining_visits v JOIN parties p ON p.id=v.party_id WHERE p.service_shift_id=? AND p.guest_character_id=?").get(shiftId,account.characterId))
          throw new ApiError(409,"You’re at your table.");
        if (payload.runs) {
          const nearby=this.walkToWork?this.people(shiftId).filter(p=>p.id!==account.characterId).concat(this.paths.get(shiftId)):undefined;
          result=this.motion.apply(current,String(shift.restaurant_id),payload,inputAt,nearby);
          if(result.impact)this.onImpact(shiftId,account.characterId,result.impact as Impact,result);
          if(result.exhausted)this.leaveWorkForBreak(shiftId,account.characterId);
          this.moveIntents.delete(shiftId+":"+account.characterId);
          this.rounds.cancel(shiftId,account.characterId);
        } else {
          if(this.motion.seq(shiftId,account.characterId))throw new ApiError(409,"Continue using ordered movement.");
          result=this.move(current,shiftId,account.characterId,payload);
        }
        if(current.kind==="employee" && this.timedService && !this.rehearsal && result.x!==undefined &&
          (payload.runs ? current.position_x!==result.x || current.position_y!==result.y : result.x || result.y))
          interruptWash(this.db,shiftId,account.characterId,inputAt);
        break;
      }
      case "table.checkin": {
        if(current.kind!=="employee")throw new ApiError(403,"Staff only.");
        if(shift.state!=="open" || this.rehearsal)throw new ApiError(409,"Check in during live service.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        result=checkIn(this.db,this.registry,layout,current,String(payload.partyId??""),inputAt);
        this.rounds.cancel(shiftId,account.characterId,true);
        this.moveIntents.delete(cookKey);
        this.atGrill.delete(cookKey);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "manager.assign":
      case "manager.inspect":
      case "manager.visit": {
        if(current.kind!=="employee" || current.role_id!=="manager")
          throw new ApiError(403,"Clock in as Manager to run the floor.");
        const house=String(shift.restaurant_id);
        if(command.type==="manager.assign"){
          if(shift.state==="closing" || !npcStaffEnabled(this.db,house))
            throw new ApiError(409,"No NPC crew available for service.");
          result=this.coworkers.assign(shiftId,house,String(payload.slot),String(payload.roleId));
        }else if(command.type==="manager.visit"){
          if(shift.state!=="open")throw new ApiError(409,"Service has ended.");
          const snapshot=this.snapshot(shiftId);
          if(!snapshot.parties.some(p=>p.id===payload.partyId && p.tableObjectId))throw new ApiError(409,"The table has left.");
          this.moveIntents.delete(cookKey);
          this.atGrill.delete(cookKey);
          result=this.rounds.go(snapshot,current,String(payload.partyId));
        }else{
          const area=walkAreas(this.db,house,shiftId).find(a=>a.station===payload.station);
          if(!area || !area.uses || area.inUse || area.taskId)throw new ApiError(409,"This area is clean, occupied or already on the list.");
          this.offerWipe(shiftId)(area.station,area.label);
          result={station:area.station,message:"Cleanup requested for "+area.label};
        }
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "manager.call": {
        if(current.kind!=="employee" || current.role_id!=="manager")
          throw new ApiError(403,"Only the manager on duty can call for cover.");
        if(shift.state!=="open" || this.rehearsal)throw new ApiError(409,"Call for cover during live service.");
        const id=String(payload.taskId??""),by=account.characterId;
        const visible=this.view(this.snapshot(shiftId),by);
        if(!visible.tasks.some(t=>t.id===id && t.state==="open" && !t.claimedByCharacterId))
          throw new ApiError(409,"That ticket is no longer available.");
        if(payload.cancel===true){
          if(this.managerCalls.get(shiftId)?.id!==id)throw new ApiError(409,"That request has already ended.");
          this.managerCalls.delete(shiftId);
        }else{
          this.managerCalls.set(shiftId,{id,by,until:Date.now()+20000});
        }
        result={taskId:id,calling:payload.cancel!==true};
        this.emitSnapshot(shiftId);
        break;
      }
      case "manager.recover":
        result = recoverService(this.db, shiftId, account.characterId, payload, command.id);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      case "task.perk":
        if(current.kind!=="employee")throw new ApiError(403,"Only working crew can activate a perk.");
        result=activate(this.db,account.characterId,shiftId,payload,party=>this.advanceParty(party,BEVERAGE));
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      case "floor.pickup":
        result=this.claimTask(account,current,shiftId,{taskId:payload.taskId,visual:true},inputAt,true);
        break;
      case "task.claim": result = this.claimTask(account, current, shiftId, payload,inputAt); break;
      case "task.release": {
        if (current.kind !== "employee") throw new ApiError(403, "Guests cannot release a task.");
        const taskId = String(payload.taskId ?? "");
        if (!taskId) throw new ApiError(400, "Choose the task to release.");
        if (this.db.prepare(`SELECT 1 FROM service_tasks WHERE id=? AND service_shift_id=? AND claimed_by_character_id=?
          AND state='claimed' AND json_extract(context_json,'$.panAt') IS NOT NULL`).get(taskId,shiftId,account.characterId))
          throw new ApiError(409,"Turn your pan before returning the ticket.");
        if (!this.unclaim(shiftId, account.characterId, taskId)) throw new ApiError(409, "You are not working this task.");
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        result = { taskId, released: true };
        break;
      }
      case "task.action": result = this.actOnTask(account, current, shiftId, payload,false,undefined,inputAt); break;
      case "guest.course": {
        if(current.kind!=="guest")throw new ApiError(403,"Order from a guest seat.");
        result=transaction(this.db,()=>{
          const ordered=orderCourse(this.db,shiftId,account.characterId,payload,(activity,data)=>{
            const party=String(payload.partyId);
            this.db.prepare("UPDATE parties SET state='ordering',service_phase=? WHERE id=?").run(activity,party);
            return this.createTask(shiftId,activity,party,null,{chainIndex:PARTY_CHAIN.indexOf(activity),...data},105);
          });
          this.bump(shiftId);
          return ordered;
        });
        this.emitSnapshot(shiftId);
        break;
      }
      case "guest.reorder":
        if (current.kind!=="guest") throw new ApiError(403,"Only a seated guest can order more.");
        result = this.requestMore(account.characterId,shiftId,payload);
        break;
      case "guest.challenge": result = this.guestChallenge(account, current, shiftId, payload); break;
      default: throw new ApiError(400, `Unknown command type ${command.type}.`);
    }
    if (command.type !== "move") {
      this.db.prepare("INSERT INTO command_log (service_shift_id, character_id, command_id, command_type, payload_json, result_json, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)")
        .run(shiftId, account.characterId, command.id, command.type, JSON.stringify(payload), JSON.stringify(result), Date.now());
    }
    return result;
  }

  view(snapshot: Snapshot, characterId:string) {
    const state=this.rounds.view(forObserver(this.db,snapshot,characterId),characterId);
    const inTransit=(id:string)=>this.coworkers.carrying(String(state.shift.id),id);
    state.tasks=state.tasks.filter(t=>!inTransit(String(t.id)));
    if(state.presences.some(p=>p.characterId===characterId))
      state.social=privateInbox(this.db,String(state.shift.id),characterId);
    else delete state.social;
    // Prepare only visible ticket steps, after sensing and privacy filters.
    // Burners and timing checks remain exclusive to the actual cook.
    if(!state.presences.some(p=>p.characterId===characterId && p.kind==="employee")){
      const visit=visitFor(this.db,String(state.shift.id),characterId);
      if(visit)state.visit=visit;
      return state;
    }
    if(state.presences.some(p=>p.characterId===characterId && p.kind==="employee" && p.roleId==="manager"))
      state.managerFloor=managerFloor(this.db,this.coworkers,npcStaffEnabled(this.db,String(state.shift.restaurantId)),state);
    state.vitals=condition(this.db,String(state.shift.id),characterId,state.serverTime,state.serverTime,state.layout);
    if(state.shift.manualClose)
      state.shift={...state.shift,canClose:canCloseStore(this.db,String(state.shift.id),characterId)};
    if(this.timedService && !this.rehearsal && state.shift.state==="open" && (state.shift.serviceMode==="open" || state.shift.serviceMode==="prep"))
      state.hygiene=hands(this.db,String(state.shift.id),characterId,state.serverTime);
    const call=this.managerCalls.get(String(state.shift.id));
    if(call && state.shift.state==="open" && state.serverTime<call.until
      && state.presences.some(p=>p.characterId===call.by && p.roleId==="manager" && p.kind==="employee")
      && state.tasks.some(t=>t.id===call.id && t.state==="open" && !t.claimedByCharacterId))
      state.managerCallId=call.id;
    const suggestion=suggestCover(state,characterId);
    if(suggestion)state.support=suggestion;
    state.proteinDrawer=drawerStock(this.db,String(state.shift.restaurantId));
    state.wholeStock=wholeStock(this.db,String(state.shift.restaurantId));
    if(!this.rehearsal && !state.restaurant.isNpc && state.shift.state==="open" && !state.shift.closedTraining
      && trainingLead(this.db,String(state.shift.id),characterId)){
      const id=String(state.shift.id),at=Date.now(),cached=this.balances.get(id);
      if(cached && at-cached.at<5000 && cached.balance.cashCents===state.restaurant.treasuryCents)state.balance=cached.balance;
      else {
        const preview=this.settlementPreview(id,at);
        if(preview){
          state.balance=preview.balance;
          this.balances.set(id,{at,balance:preview.balance});
        }
      }
    }
    if(this.timedService && !this.rehearsal && !state.restaurant.isNpc && state.shift.state==="open" && !state.shift.closedTraining && !state.shift.lastSeatingReached)
      state.stockAlert=stockAlert(this.db,String(state.shift.restaurantId),String(state.shift.id),characterId,state.proteinDrawer,state.wholeStock);
    state.meatDates=meatDates(this.db,String(state.shift.restaurantId));
    state.pantry=pantry(this.db,String(state.shift.restaurantId)).map(row=>({...row,
      ...(row.whole?{board:batchChallenge(String(state.shift.id),row.label)}:{})}));
    if(state.kitchen.timerSource)state.eggTimer=kitchenTimer(this.db,String(state.shift.id),state.serverTime);
    state.restedXp=restedXp(this.db,characterId);
    state.restedClaimed=restedClaimed(this.db,characterId,String(state.shift.id));
    state.canDeclareTraining=Boolean(state.shift.trainingAvailable) && Date.now()<Number(state.shift.prepUntil)
      && trainingLead(this.db,String(state.shift.id),characterId);
    if(state.shift.prepUntil || state.shift.closedTraining)state.checkSpots=[];
    else state.rewardProgress=rewardProgress(this.db,String(state.shift.id),characterId);
    state.pass=servicePass(this.db,String(state.shift.id)).filter(t=>!inTransit(t.taskId));
    state.scorecard=scorecard(this.db,String(state.shift.id),characterId);
    if(!this.rehearsal){
      state.hostStand=hostStand(this.db,String(state.shift.id),state.dutySlots);
      labelServerTickets(this.db,snapshot,state);
      labelCheckIns(this.db,snapshot,state,characterId);
    }
    const roles=training(this.db,this.registry,characterId).roles;
    const power=this.spongePower(characterId);
    const held=(state.layout.tools as any[])?.find(r=>r.worker===characterId)?.tool;
    for(const t of state.tasks) {
      if(this.walkToWork){
        const p=state.parties.find(p=>p.id===(t.partyId??(t.context as any).prebus?.party));
        const burner=t.challengeKind==="sear"?state.kitchen.burners.find(b=>b.taskId===t.id):undefined;
        const target=burner?{...t.context as object,burnerObjectId:burner.applianceId}:t.context;
        t.stop=workStop(state.layout,this.registry,String(t.challengeKind),target,Number(t.phaseIndex),p?.tableObjectId as string|undefined);
      }
      if((t.context as any).conversation)continue;
      // Build seat challenges from the private plan, then strip the correct seats.
      // The snapshot itself contains only the diners, sides and public tray.
      if((t.context as any).seatPlan && t.claimedByCharacterId!==characterId)delete t.challenge;
      if((t.context as any).panActive || (t.claimedByCharacterId && t.claimedByCharacterId!==characterId))continue;
      const activity=this.registry.activityById.get(String(t.activityId));
      const context={spongePower:power,...(t.context as object),floorTool:held,...visualPerks(roles.find(r=>r.id===t.ownerRoleId))};
      // The mixing board needs drink quantities only. Compose its recipe
      // against a neutral base rather than revealing the next food order.
      if(t.activityId==="server-beverage-discovery" && (t.context as any).drinkId)Object.assign(context,{menuId:"house"});
      t.steps=activity && Array.from({length:Number(t.phaseCount)},(_,phase_index)=>{
        const phase=activity.phases[Math.min(phase_index,activity.phases.length-1)]!;
        if (t.challengeKind==="sear" && phase_index!==t.phaseIndex) return null;
        const task={id:t.id,party_id:t.partyId,activity_id:t.activityId,owner_role_id:t.ownerRoleId,phase_index} as Parameters<typeof visualChallenge>[0];
        return {actions:phase.actions,challenge:recipeForClient(visualChallenge(task,context))};
      });
      // Prepare the alternative along with the sponge, so starting either
      // method feels immediate even if the next input batch is a second away.
      if(t.activityId==="dishwasher-soil-treatment" && t.state==="open" && !t.actionCount && !t.rivalry
          && (t.context as any).cleanup==="dishes" && !(t.context as any).ability && !(t.context as any).washRemaining &&
          quickRackReady(this.db,String(state.shift.id))){
        const rack=this.registry.activityById.get("dishwasher-rack-geometry")!;
        const opts=t.context as Record<string,unknown>;
        const quick={...context,quickRack:true,washPieces:washLoad(this.db,String(state.shift.id),String(t.id),true,opts,Date.now())};
        t.rackSteps=Array.from({length:(opts.separateStorage?0:1)+Number(opts.rackPieces??2)},(_,phase_index)=>({
          actions:rack.phases[Math.min(phase_index,rack.phases.length-1)]!.actions,challenge:visualChallenge({id:String(t.id),activity_id:rack.id,
            owner_role_id:"dishwasher",party_id:null,phase_index},quick)
        }));
      }
    }
    return state;
  }

  private requestMore(characterId:string, shiftId:string, payload:Record<string,unknown>) {
    const party = this.db.prepare("SELECT * FROM parties WHERE service_shift_id=? AND guest_character_id=? AND departed_at IS NULL AND state<>'walked-out'")
      .get(shiftId, characterId);
    if (!party) throw new ApiError(409,"Your table has left.");
    const details = callDetails(this.db,party,payload.main,payload.quantity);
    const supply=availableMains(this.db,String(activeShift(this.db,shiftId).restaurant_id),shiftId,this.timedService && !this.rehearsal);
    if(supply && (supply.get(details.menuId)??0)<details.quantity)throw new ApiError(409,"Not enough portions left for that order.");
    const costCents = details.unitCents * details.quantity;
    const taskId = transaction(this.db, () => {
      const paid = this.db.prepare("UPDATE characters SET cash_cents=cash_cents-? WHERE id=? AND cash_cents>=?")
        .run(costCents,characterId,costCents);
      if (paid.changes!==1) throw new ApiError(409,"You cannot afford this order.");
      const taskId = this.createTask(shiftId,"server-seat-order",String(party.id),null,details,110);
      this.db.prepare(`INSERT INTO ledger_entries
        (id,restaurant_id,character_id,category,amount_cents,reference_type,reference_id,created_at)
        SELECT ?,restaurant_id,?,'guest-reorder',?,'service-task',?,? FROM service_shifts WHERE id=?`)
        .run(newId("ledger"), characterId, -costCents, taskId, details.calledAt, shiftId);
      this.bump(shiftId);
      return taskId;
    });
    this.emitSnapshot(shiftId);
    return {taskId, main:details.menuId, quantity:details.quantity, costCents};
  }

  private advanceReorder(task:any, context:Record<string,unknown>) {
    const {service_shift_id:shift,party_id:party} = task;
    switch (context.reorderStage) {
      case "call": {
        const batch=prepForCourse(this.db,shift,context.menuId,1,Number(context.quantity));
        const prep={...nextOrderStep(context,"prep"),...batch,
          ...(this.timedService && !this.rehearsal ? startMeal(context.menuId,1,Date.now()):{})};
        if(batch.prepNeeds.length)this.createTask(shift,"cook-knife-prep",party,null,prep,96);
        else this.advanceReorder(task,prep);
        break;
      }
      case "prep":
        for (let plate=1;plate<=Number(context.quantity);plate++) {
          this.createTask(shift,"cook-heat-control",party,null,{
            ...nextOrderStep(context,"cook"),plate,orderCents:context.recook?0:context.unitCents,
            ingredientCents:(context.ingredientCredits as number[]|undefined)?.[plate-1]??0,
            freshness:(context.ingredientQuality as number[]|undefined)?.[plate-1]??100,
            preparedUsed:context.preparedUsed,
          },96);
        }
        break;
      case "cook":
        if (!pendingOrder(this.db,party))
          this.createTask(shift,"chef-plate-inspection",party,null,nextOrderStep(context,"inspect"),96);
        break;
      case "inspect":
        this.createTask(shift,"server-delivery-seat-match",party,null,nextOrderStep(context,"deliver"),96);
        break;
      case "deliver":
        if (this.db.prepare("SELECT 1 FROM parties WHERE id=? AND service_phase='awaiting-delivery'").get(party))
          this.advanceParty(party,"server-dessert-check-read");
        break;
    }
  }

  private people(id:string):Body[]{
    return this.db.prepare("SELECT character_id AS id, position_x AS x, position_y AS y FROM shift_presences WHERE service_shift_id=? AND kind='employee' AND left_at IS NULL").all(id) as Body[];
  }

  private onImpact(shift:string,worker:string,hit:Impact,result:Record<string,unknown>){
    result.message=hit.wet?"Slipped on a wet floor.":hit.fall?"You fell.":"You stumbled.";
    const tray=this.db.prepare(`SELECT * FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=?
      AND state='claimed' AND activity_id='server-delivery-seat-match' AND
      (phase_index>0 OR json_extract(context_json,'$.drinkCarried')=1) LIMIT 1`).get(shift,worker);
    if(!tray || hit.force<.7)return;
    const ctx=json<Record<string,unknown>>(String(tray.context_json),{});
    const drink=Boolean(ctx.drinkOnly);
    transaction(this.db,()=>{
      this.maybeCreateIncident(shift,String(tray.party_id),String(tray.id),drink?"Spilled drink":"Dropped tray",35);
      this.db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-4) WHERE id=?").run(tray.party_id!);
      if(drink){
        // The spilled glass cannot be served again. Keep its original request.
        this.db.prepare("DELETE FROM exposed_orders WHERE party_id=? AND course='drink'").run(tray.party_id!);
        this.db.prepare("UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=? WHERE id=?").run(Date.now(),tray.id!);
        this.createTask(shift,BEVERAGE,String(tray.party_id),null,{drinkId:ctx.drinkId,part:ctx.part,after:ctx.after,
          mainServedAt:ctx.mainServedAt,earlyRefill:ctx.earlyRefill,refillSeat:ctx.refillSeat,
          deliverGlass:true,recook:true,orderCents:0,spilledFrom:tray.id},115);
      }else{
        // No guest touched this batch. Retire its pass entry, discard its
        // handling history and send only the fallen pieces to the pit.
        const party=String(tray.party_id);
        const quantity=Number(ctx.quantity??1);
        this.db.prepare(`UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=?,
          context_json=json_set(context_json,'$.spilled',1) WHERE id=?`).run(Date.now(),tray.id!);
        servedExposure(this.db,{party_id:party,service_shift_id:shift,activity_id:String(tray.activity_id)},ctx,true);
        this.db.prepare("UPDATE shift_cleanup SET dishes=dishes+?,trash=trash+? WHERE shift_id=?")
          .run(quantity+Number(!!ctx.includeDrink),quantity,shift);
        addWaste(this.db,shift,quantity);
        plateSettings(this.db,shift,party,ctx,quantity,Number(tray.created_at??Date.now()),true);
        this.refillCleanup(shift,party);
        if(ctx.extra){
          // Cold starters and desserts skip heat. Their price is recorded
          // only on the successful handoff, never on the expired tray.
          const next="chef-plate-inspection";
          this.db.prepare("UPDATE parties SET service_phase=? WHERE id=?").run(next,party);
          this.createTask(shift,next,party,null,{...carryMeal(ctx),menuId:ctx.menuId,extra:ctx.extra,
            part:ctx.part,quantity,course:ctx.course,tomato:false,stakesCents:ctx.stakesCents,
            chainIndex:PARTY_CHAIN.indexOf(next),recook:true,spilledFrom:tray.id},116);
        }else{
          // A second spill of a partial remake must keep the original guest
          // index. Never borrow a cut already held for another ticket.
          const places=(ctx.replacing as number[]|undefined)??Array.from({length:quantity},(_,i)=>i+1);
          const stock=proteinFor(ctx.menuId,ctx.course,ctx.tomato)
            ? availableMains(this.db,String(activeShift(this.db,shift).restaurant_id),shift,true):null;
          const replacing=places.slice(0,stock?.get(String(ctx.menuId))??(stock?0:places.length));
          if(replacing.length<quantity){
            this.db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-16) WHERE id=?").run(party);
            this.db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,source_task_id,created_at)
              VALUES (?,?,?,'food',-16,'Dropped food unavailable for remake',?,?)`)
              .run(newId("evidence"),shift,party,tray.id!,Date.now());
            result.unavailablePlates=quantity-replacing.length;
          }
          if(replacing.length)this.remake(tray,ctx,replacing,Number(ctx.priorWaitPenalty??0));
          else if(ctx.reorderStage)this.advanceReorder(tray,ctx);
          else this.advanceParty(party,String(tray.activity_id),{...ctx,droppedWithoutReplacement:true});
        }
      }
      this.bump(shift);
    });
    hit.dropped=drink?"drink":"tray";
    result.dropped=hit.dropped;
    result.message=drink?"Drink spilled. Mix a replacement.":"Tray dropped. Kitchen notified.";
  }

  snapshot(shiftId: string): Snapshot {
    const shift = this.db.prepare("SELECT * FROM service_shifts WHERE id = ?").get(shiftId) as any;
    if (!shift) throw new ApiError(404, "Shift not found.");
    const restaurant = this.db.prepare("SELECT * FROM restaurants WHERE id = ?").get(shift.restaurant_id) as any;
    const layout = getLayout(this.db, this.registry, shift.restaurant_id, false);
    // Old saves numbered parties before there was a physical table binding.
    if(this.db.prepare(`SELECT 1 FROM parties p LEFT JOIN party_tables pt ON pt.party_id=p.id
      WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out' AND pt.party_id IS NULL LIMIT 1`).get(shiftId))
      freeTables(this.db,shiftId,layout,this.registry.furnitureById);
    layout.collision=collisionMap(layout,this.registry);
    layout.tools=toolsOnFloor(this.db,shiftId);
    layout.walkToWork=this.walkToWork;
    if(this.walkToWork)layout.exits=exteriorDoors(layout);
    const cleanup=cleanupState(this.db,shift).snapshot;
    if(this.walkToWork && !this.rehearsal)cleanup.cans=trashCans(this.db,shiftId,layout,this.registry);
    else delete cleanup.pit;
    if(layout.restroom)layout.restroomTrip=restroomTrip(this.db,shiftId,Date.now());
    const furnitureEffects = layout.furnitureEffects as FurnitureEffectsSummary;
    const dutySlots=this.liveDutySlots(shiftId,furnitureEffects);
    const plated=servedMeals(this.db,shiftId);
    const glasses=servedDrinks(this.db,shiftId);
    if(this.walkToWork){
      const people=this.people(shiftId);
      layout.crewPositions=this.paths.update(shiftId,layout,dutySlots,people,Date.now());
      layout.impacts=people.flatMap(p=>{
        const hit=this.motion.audible(shiftId,p.id,Date.now());
        return hit?[hit]:[];
      });
    }
    // Only render the visible kit for the role the player is working this shift.
    const worn = new Map<string, string[]>();
    const slots = this.db.prepare(`SELECT p.character_id AS person, l.item_id AS item
      FROM shift_presences p JOIN character_role_loadouts l
        ON l.character_id = p.character_id AND l.role_id = p.role_id
      WHERE p.service_shift_id = ? AND p.left_at IS NULL AND p.kind = 'employee'
      UNION ALL SELECT borrower AS person,item_id AS item FROM house_stock WHERE shift_id=? AND borrower IS NOT NULL
      ORDER BY person,item`).all(shiftId,shiftId) as { person: string; item: string }[];
    for (const {person, item} of slots) {
      const list = worn.get(person) ?? [];
      // Keep the equipped edition on the wire. artId is the pricing / fallback family.
      list.push(item);
      worn.set(person, list);
    }
    return {
      protocol: "rro.v1",
      kitchen: kitchenStatus(this.db,this.registry,shiftId,shift.restaurant_id),
      cleanup,
      busTubs:carriedDishes(this.db,shiftId),
      ...(this.timedService && !this.rehearsal && shift.service_mode==="open"
        ? {sanitation:sanitationState(this.db,shift.restaurant_id,shiftId)}:{}),
      friendGrowth:this.db.prepare(`SELECT p.table_label AS label,v.friend_gain_bp AS gainBp,v.created_at AS at
        FROM parties p JOIN restaurant_reviews v ON v.party_id=p.id
        WHERE p.service_shift_id=? AND v.friend_gain_bp>0 ORDER BY v.created_at DESC,v.rowid DESC LIMIT 1`).get(shiftId)??null,
      specialReviews:this.db.prepare(`SELECT p.special_guest AS kind,p.table_label AS label,v.rating,v.summary,v.created_at AS at
        FROM parties p JOIN restaurant_reviews v ON v.party_id=p.id
        WHERE p.service_shift_id=? AND p.special_guest<>'regular' AND p.departed_at IS NOT NULL
        ORDER BY v.created_at DESC,v.rowid DESC LIMIT 2`).all(shiftId),
      visitorReviews:this.db.prepare(`SELECT v.party_id AS partyId,v.rating,v.summary FROM parties p
        JOIN restaurant_reviews v ON v.party_id=p.id JOIN shift_presences s
        ON s.service_shift_id=p.service_shift_id AND s.character_id=p.guest_character_id
        WHERE p.service_shift_id=? AND s.kind='guest' AND (s.left_at IS NULL OR s.left_at=p.departed_at)
        AND p.departed_at IS NOT NULL ORDER BY v.created_at DESC LIMIT 8`).all(shiftId),
      shift: { id: shift.id, restaurantId: shift.restaurant_id, state: shift.state, serviceMode: shift.service_mode, ...seatingNow(shift), openedAt: shift.opened_at, closesAt: shift.closes_at, version: shift.version,
        ...prepState(this.db,shift),service:regionalTime(restaurant.region_id) },
      restaurant: { ...publicRestaurantRow(restaurant, furnitureEffects), npcStaffEnabled:npcStaffEnabled(this.db,shift.restaurant_id), frontage: frontage(this.db,shift.restaurant_id) },
      layout,
      dutySlots,
      trainingTables: this.db.prepare(`SELECT t.table_label AS tableLabel,t.object_id AS tableObjectId,
        t.character_id AS characterId,c.name AS displayName FROM training_tables t
        JOIN characters c ON c.id=t.character_id WHERE t.service_shift_id=? ORDER BY t.table_label`)
        .all(shiftId) as Snapshot["trainingTables"],
      presences: (this.db.prepare(`SELECT p.character_id AS characterId, c.name, p.kind, p.role_id AS roleId, p.duty_slot_id AS dutySlotId,
        p.position_x AS x, p.position_y AS y, p.direction_x AS directionX, p.direction_y AS directionY,
        c.primary_color AS primaryColor, c.secondary_color AS secondaryColor, c.outfit, c.creator_json, c.skin_tone AS skinTone, c.hair_color AS hairColor, c.hair_style AS hairStyle,
        (SELECT json_group_array(i.item_id ORDER BY i.item_id) FROM style_items i WHERE i.character_id=c.id AND i.slot IS NOT NULL) AS carried
        FROM shift_presences p JOIN characters c ON c.id = p.character_id WHERE p.service_shift_id = ? AND p.left_at IS NULL`).all(shiftId) as any[])
        .map(({creator_json,carried,...row}) => ({ ...row,moveSeq:this.motion.seq(shiftId,row.characterId),
          movePath:this.motion.path(shiftId,row.characterId),creator: json(creator_json,null), accessories:json(carried,[]), equippedItemIds: worn.get(row.characterId) ?? [] })),
      // Only friends identify themselves during service. Critic status stays private
      // until the completed review appears in specialReviews, including on reconnect.
      parties: (this.db.prepare(`SELECT p.*,EXISTS(SELECT 1 FROM opening_line q WHERE q.id=p.id) AS from_queue,pt.object_id AS tableObjectId,o.offered_json,o.bulk,o.quantity,o.menu_id,
        d.perk AS drinks
        FROM parties p LEFT JOIN party_tables pt ON pt.party_id=p.id LEFT JOIN party_orders o ON o.party_id=p.id
        LEFT JOIN drink_orders d ON d.party_id=p.id
        WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
        ORDER BY p.created_at`).all(shiftId) as any[]).map((row) => ({ id: row.id, admittedAt:row.created_at, fromQueue:!!row.from_queue, order:{...orderStatus(this.db,row),bulk:Boolean(row.bulk),mains:json(row.offered_json,["house","special","tasting"]),main:row.menu_id??"house",quantity:row.quantity??1}, recovery: recoveryStatus(this.db,shiftId,row.id), drinks: row.drinks, drinksServed: glasses.has(row.id), ...(glasses.has(row.id)?{servedDrinkId:glasses.get(row.id)?.find(g=>g)?.id,servedDrinks:glasses.get(row.id)}:{}), platesOnTable: Number(row.unbussed_covers), ...(plated.has(row.id)?{servedMeals:plated.get(row.id)}:{}), guestCharacterId: row.guest_character_id, kind: row.party_kind, specialGuest: row.special_guest==="friend"?"friend":"regular", size: row.size, state: row.state, servicePhase: row.service_phase, tableLabel:row.tableObjectId?row.table_label:null, tableObjectId:row.tableObjectId, ...(String(row.table_label).includes("+")?{tables:partyTables(this.db,row.id)}:{}), satisfaction: row.satisfaction, patience: row.patience, occasion: row.occasion, traits: json(row.traits_json, []) })),
      tasks: (this.db.prepare("SELECT * FROM service_tasks WHERE service_shift_id = ? AND state IN ('open','claimed') ORDER BY priority DESC, due_at").all(shiftId) as any[]).filter(row=>
        row.activity_id!=="dishwasher-clean-inspection" || !inUse(this.db,shiftId,JSON.parse(row.context_json).surface)
      ).map((row) => this.publicTask(row)),
      incidents: (this.db.prepare("SELECT * FROM incidents WHERE service_shift_id = ? AND state <> 'resolved' ORDER BY severity DESC, created_at").all(shiftId) as any[]).map((row) => ({ id: row.id, partyId: row.party_id, type: row.incident_type, state: row.state, severity: row.severity, x: row.position_x, y: row.position_y, cause: json(row.cause_json, {}), createdAt: row.created_at })),
      serverTime: Date.now(),
      version: shift.version,
    };
  }

  // Solo diners, repeat orders and legacy tickets may have no dialogue plan.
  // They still need a runner. Never pay or put food down at the pass.
  private ensureDelivery(party:string,size:number,context:Record<string,unknown>){
    if(!this.walkToWork || this.rehearsal || context.seatPlan || context.guestChallenge || context.practice)return;
    const {diners,positions}=tableParty(createHash("sha256").update("table/"+party).digest(),size,["fries"],"fries");
    const first=context.drinkOnly?Number(context.refillSeat??positions.drink):positions.main;
    const targets=[first+1];
    if(!context.drinkOnly && context.quantity===2)targets.push(positions.second+1);
    if(!context.drinkOnly && context.includeDrink && context.course!==2 && !context.reorderStage)
      targets.push(positions.drink+1);
    context.seatPlan={seats:diners,targets,sides:[String(context.orderSide??""),String(context.secondSide??"")]} satisfies SeatPlan;
  }

  private ticketContext(row: any): Record<string, unknown> {
    const context = json<Record<string, unknown>>(row.context_json, {});
    if(this.walkToWork && row.party_id && row.activity_id==="server-delivery-seat-match" && !context.seatPlan){
      const party=this.db.prepare("SELECT size FROM parties WHERE id=?").get(row.party_id);
      if(party)this.ensureDelivery(row.party_id,Number(party.size),context);
    }
    // A pre-update save may already have a worker on the clock. Restore
    // their own perks without restarting the step or inheriting old bonuses.
    if (context.visualMastery !== undefined || context.visualResist !== undefined || context.visualScrubMs !== undefined) {
      delete context.visualMastery;
      delete context.visualResist;
      delete context.visualScrubMs;
      if (row.claimed_by_character_id && context.visual) {
        const roles=training(this.db,this.registry,row.claimed_by_character_id).roles;
        Object.assign(context,visualPerks(roles.find(r=>r.id===row.owner_role_id)));
      }
    }
    return context;
  }

  private publicTask(row: any): Record<string, unknown> {
    const activity = this.registry.activityById.get(row.activity_id);
    const stored = this.ticketContext(row);
    const { replacing, priorLateSeconds, priorWaitPenalty, visualSenseRank, visualStartedAt, visualSafety, visualPourMs, visualScrubRank, proteinCostCents, ingredientCredits, ingredientQuality, freshness, ingredientCents, thicknessPct, assignedServerId, ...context } = stored;
    if(stored.drinkReadyAt)context.drinkReady=Date.now()>=Number(stored.drinkReadyAt);
    if(row.activity_id==="server-delivery-seat-match")Object.assign(context,trayContents(stored));
    for(const key of ["guestVoice","voiceReplay","voicePhase","toneEffect","modifierCost","mainEatingMs","drinkReadyAt"])delete context[key];
    if(context.seatPlan){
      const plan=context.seatPlan as SeatPlan;
      if(row.phase_index===0 && !context.drinkOnly)context.loadSeats=plan.targets;
      context.seatPlan={...plan,targets:[]};
    }
    const kind=challengeKind(row);
    if(context.cleanup==="dishes" && !context.washPieces){
      context.washPieces=washLoad(this.db,row.service_shift_id,row.id,kind==="rack",context,Date.now());
    }
    const cleaning=isCleaning(kind);
    return {
      id: row.id,
      partyId: row.party_id,
      incidentId: row.incident_id,
      activityId: row.activity_id,
      primary:actionNode.get(row.activity_id),
      label: context.prebus?"Clear empty places · "+(context.turnover as Turnover).table:activity?.label ?? row.activity_id,
      grammar: activity?.grammar ?? "process",
      ownerRoleId: row.owner_role_id,
      lane: row.lane,
      priority: row.priority,
      state: row.state,
      phaseIndex: row.phase_index,
      challengeKind: kind,
      ...this.handoff(row,context),
      ...(row.state==="claimed" && context.visual ? {
        challenge:visualChallenge(row,stored),
        ...(cleaning ? {} : {elapsedMs:Math.max(0,Date.now()-Number(visualStartedAt))}),
      } : !cleaning && this.timedService && row.state==="claimed" ? {timing:timingBand(row,isRivalryMetadata(context.rivalry)?context.rivalry.intensityRank:0)}:{}),
      phase: activity?.phases[Math.min(row.phase_index,activity.phases.length-1)] ?? null,
      phaseCount: activity ? phaseCount(row,stored):0,
      claimedByCharacterId: context.npcPan ? "npc:"+row.id : row.claimed_by_character_id,
      scoreTotal: row.score_total,
      actionCount: row.action_count,
      context,
      rivalry: isRivalryMetadata(context.rivalry) ? context.rivalry : null,
      createdAt: row.created_at,
      ...(cleaning ? {} : {dueAt:row.due_at}),
    };
  }

  private releaseDutySlot(slotId: string): void {
    this.db.prepare("UPDATE duty_slots SET occupant_character_id = NULL, staffing = 'npc', handoff_state = 'leaving', joined_at = NULL, updated_at = ? WHERE id = ?")
      .run(Date.now(), slotId);
  }

  private move(_current: any, shiftId: string, characterId: string, payload: Record<string, unknown>): Record<string, unknown> {
    this.rounds.cancel(shiftId,characterId);
    let x = Number(payload.x ?? 0);
    let y = Number(payload.y ?? 0);
    if (!Number.isFinite(x) || !Number.isFinite(y)) throw new ApiError(400, "Movement input must be finite.");
    const magnitude = Math.hypot(x, y);
    if (magnitude > 1) { x /= magnitude; y /= magnitude; }
    if (magnitude <= 0.001) {
      this.moveIntents.delete(`${shiftId}:${characterId}`);
      this.db.prepare("UPDATE shift_presences SET direction_x = 0, direction_y = 0, last_seen_at = ? WHERE service_shift_id = ? AND character_id = ? AND left_at IS NULL")
        .run(Date.now(), shiftId, characterId);
      return { accepted: true, x: 0, y: 0 };
    }
    this.moveIntents.set(`${shiftId}:${characterId}`, { shiftId, characterId, x, y, at: Date.now() });
    return { accepted: true, x, y };
  }

  private guestResult(task:any,context:Record<string,unknown>){
    const e=this.db.prepare("SELECT dimension,delta FROM review_evidence WHERE party_id=? AND source_task_id=? LIMIT 1").get(task.party_id,task.id);
    return {dimension:e?.dimension,delta:Number(e?.delta??0),cents:Number(context.orderCents??0),served:Number(e?.delta??0)>=0};
  }

  private handoff(task:any,context:Record<string,unknown>){
    if(context.dinnerTray && task.activity_id==="server-seat-order" && Number(context.dinnerTray)<Number(context.dinnerTrays))
      return {handoff:"Sent to kitchen · Take the next order"};
    if(context.dinnerTray && task.activity_id==="server-delivery-seat-match" && this.dinnerPending(task.party_id))
      return {handoff:"Served · More dinners coming"};
    if(task.activity_id==="server-delivery-seat-match" && Number(context.course)<Number(context.courses))
      return {handoff:"Next course · Cook"};
    if (context.reorderStage) {
      const stage = String(context.reorderStage);
      const next = {call:"Cook next",prep:"Grill next",cook:"Chef next",inspect:"Server next",deliver:"Order delivered"};
      if (stage==="cook" && this.db.prepare(`SELECT 1 FROM service_tasks WHERE party_id=? AND id<>?
        AND state IN ('open','claimed') AND json_extract(context_json,'$.reorderStage')='cook'`).get(task.party_id,task.id))
        return {handoff:"Other plate pending"};
      return {handoff:next[stage as keyof typeof next]};
    }
    // The dessert preview must not reveal a call the player has yet to spot.
    if (task.activity_id==="server-dessert-check-read" && pendingOrder(this.db,task.party_id)?.answeredAt)
      return {handoff:"Waiting for delivery"};
    if(task.party_id && context.plate && Number(context.quantity)>1 && this.db.prepare(`SELECT 1 FROM service_tasks WHERE party_id=? AND id<>?
      AND activity_id='cook-heat-control' AND json_extract(context_json,'$.reorderStage') IS NULL AND state IN ('open','claimed')
      AND json_extract(context_json,'$.dinnerTray') IS ?`).get(task.party_id,task.id,Number(context.dinnerTray)||null))return {handoff:"Other plate pending"};
    if(task.party_id && task.activity_id==="host-busser-reset-sequence" && this.db.prepare(`SELECT 1 FROM service_tasks
      WHERE party_id=? AND state IN ('open','claimed') AND json_extract(context_json,'$.guestChallenge') IS NOT NULL`).get(task.party_id))
      return {handoff:"Guest request pending"};
    return chainHandoff(task,context,this.timedService && !this.rehearsal);
  }

  private leaveWorkForBreak(shift:string,worker:string){
    // Preserve the heat and original start time on every unattended pan.
    this.db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.panAttended',json('false'))
      WHERE service_shift_id=? AND claimed_by_character_id=? AND state='claimed'
      AND json_extract(context_json,'$.panAt') IS NOT NULL`).run(shift,worker);
    for(const task of this.db.prepare(`SELECT id FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=?
      AND state='claimed' AND json_extract(context_json,'$.panAt') IS NULL`).all(shift,worker))
      this.unclaim(shift,worker,String(task.id));
    this.rounds.cancel(shift,worker,true);
    this.atGrill.delete(shift+":"+worker);
  }

  private unclaim(shiftId: string, characterId: string, taskId: string | null = null): boolean {
    if(this.timedService && !this.rehearsal)this.db.prepare(`UPDATE parties SET satisfaction=MAX(0,satisfaction-4)
      WHERE departed_at IS NULL AND id IN (SELECT party_id FROM service_tasks
        WHERE service_shift_id=? AND claimed_by_character_id=? AND state='claimed' AND (? IS NULL OR id=?)
          AND (activity_id='server-seat-order' OR (activity_id='server-contextual-greeting' AND phase_index>0))
          AND json_extract(context_json,'$.conversation') IS NOT NULL
          AND NOT COALESCE(json_extract(context_json,'$.guestChallenge'),0)
          AND NOT COALESCE(json_extract(context_json,'$.practice'),0))`).run(shiftId,characterId,taskId,taskId);
    // Keep visual mode, earned scores, due time and phase. The next worker
    // brings their own training and starts a new clock for the unfinished step.
    return !!this.db.prepare(`UPDATE service_tasks SET claimed_by_character_id=NULL, state='open', updated_at=?,
      context_json=json_remove(context_json,'$.claimedRoleId','$.offRole','$.rolePenalty',
        '$.panAt','$.panAttended','$.panRotation','$.burner','$.burnerObjectId','$.burnerPosition','$.panLabel',
        '$.visualSenseRank','$.visualMastery','$.visualResist','$.visualStartedAt',
        '$.visualSafety','$.visualPourMs','$.visualScrubMs','$.visualScrubRank','$.spongePower','$.floorTool','$.drinkCarried','$.cleanCarried','$.bagCarried')
      WHERE service_shift_id=? AND claimed_by_character_id=? AND state='claimed' AND (? IS NULL OR id=?)`)
      .run(Date.now(),shiftId,characterId,taskId,taskId).changes;
  }

  private spongePower(id:string){
    const points=characterAttributes(this.db,id).filter(a=>a.attributeId==="stamina" || a.attributeId==="dexterity")
      .reduce((n,a)=>n+Math.max(0,a.value-5),0);
    return 100+Math.min(60,points*7);
  }
  private claimTask(account: AuthenticatedAccount, current: any, shiftId: string, payload: Record<string, unknown>, inputAt:number,pickup=false): Record<string, unknown> {
    if (current.kind !== "employee") throw new ApiError(403, "Guests cannot claim employee work.");
    const correcting=this.db.prepare(`SELECT json_extract(context_json,'$.passingUntil') AS until FROM service_tasks
      WHERE service_shift_id=? AND claimed_by_character_id=? AND activity_id='server-delivery-seat-match'
      AND completed_at>? AND json_extract(context_json,'$.passingUntil')>?`).get(shiftId,account.characterId,inputAt-18000,inputAt);
    if(correcting)throw new ApiError(409,"Guests are passing their orders around. Wait "+Math.ceil((Number(correcting.until)-inputAt)/1000)+"s.");
    if (payload.visual !== undefined && typeof payload.visual !== "boolean") throw new ApiError(400, "Visual mode must be a boolean.");
    const task = this.db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=? AND
      (state IN ('open','claimed') OR (state='dining' AND activity_id='server-contextual-greeting'))`)
      .get(String(payload.taskId ?? ""), shiftId) as any;
    if (!task) throw new ApiError(404, "Available task not found.");
    if(task.state==="dining")throw new ApiError(409,"They're still reading the menu.");
    if(this.coworkers.carrying(shiftId,task.id))throw new ApiError(409,task.activity_id===PARTY_CHAIN[0]?"A coworker is already leading this party.":"A coworker is already carrying that.");
    if (task.claimed_by_character_id && task.claimed_by_character_id !== account.characterId) throw new ApiError(409, "A coworker already owns this task.");
    const stored = this.ticketContext(task);
    if(stored.escortRequired && this.db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=?
      AND claimed_by_character_id=? AND state='claimed' AND id<>? AND json_extract(context_json,'$.escort') IS NOT NULL`)
      .get(shiftId,account.characterId,task.id))throw new ApiError(409,"Seat the party you're leading first.");
    const carryDrink=this.walkToWork && this.timedService && !this.rehearsal &&
      task.activity_id==="server-delivery-seat-match" && stored.drinkOnly && !stored.guestChallenge;
    const carryClean=Array.isArray(stored.cleanLoad);
    const carryBag=!!stored.trashBag;
    if(pickup && ((!carryDrink && !carryClean && !carryBag) || task.state!=="open"))
      throw new ApiError(409,"Choose a load waiting at the station.");
    if(!pickup && carryClean && !stored.cleanCarried)throw new ApiError(409,"Collect the clean dishes at the pit first.");
    if(!pickup && carryBag)throw new ApiError(409,"Take the bag to an open door.");
    if(!pickup && carryDrink && !stored.drinkCarried)
      throw new ApiError(409,"Pick up this order at the drinks station first.");
    let nearbyRanges:Set<string>|undefined;
    if(this.walkToWork && this.db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state='claimed'
        AND claimed_by_character_id=? AND id<>? AND
        ((activity_id='server-delivery-seat-match' AND (phase_index>0 OR json_extract(context_json,'$.drinkCarried')=1))
        OR json_extract(context_json,'$.cleanCarried')=1 OR json_extract(context_json,'$.bagCarried')=1)`).get(shiftId,account.characterId,task.id))
      throw new ApiError(409,"Set down what you're carrying first.");
    if(this.timedService && !this.rehearsal){
      const layout=getLayout(this.db,this.registry,String(activeShift(this.db,shiftId).restaurant_id),false);
      if(![PREBUS,"host-busser-reset-sequence"].includes(task.activity_id) &&
        carriedDishes(this.db,shiftId).some(t=>t.workerId===account.characterId))throw new ApiError(409,"Drop the bus tub at the dish pit first.");
      if(this.walkToWork && challengeKind(task)==="sear")nearbyRanges=burnersInReach(this.registry,current,layout);
      stored.floorTool=requireWorkPosition(this.db,this.registry,current,layout,task,stored,challengeKind(task),this.walkToWork,nearbyRanges);
    }
    if(inUse(this.db,shiftId,stored.surface))throw new ApiError(409,"Those seats are in use.");
    if(stored.drinkReadyAt && task.phase_index===1 && inputAt<Number(stored.drinkReadyAt))
      throw new ApiError(409,"They're still reading the menu.");
    if(stored.diningPause && inputAt<task.created_at)throw new ApiError(409,"That table was still eating.");
    if (stored.panAt!=null) throw new ApiError(409,"This pan is already cooking.");
    if (stored.reorderStage==="call" && !stored.answeredAt &&
        !tableCue(stored,account.characterId,ranks(this.db,account.characterId),inputAt))
      throw new ApiError(404,"Available task not found.");
    if ((stored.visual || stored.prebus || stored.surface || isCleaning(challengeKind(task)) || (this.timedService && !this.rehearsal && challengeKind(task)==="sear") || stored.reorderStage || (!this.rehearsal && (stored.rivalry || stored.orderCents))) && payload.visual !== true) throw new ApiError(409, "Start this activity in visual mode.");
    if (payload.visual === true && this.db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=?
      AND claimed_by_character_id=? AND state='claimed' AND id<>? AND json_extract(context_json,'$.visual')=1
      AND (json_extract(context_json,'$.panAt') IS NULL OR json_extract(context_json,'$.panAttended')=1)`)
      .get(shiftId,account.characterId,task.id)) throw new ApiError(409, "Finish or release your current activity first.");
    if (challengeKind(task)==="sear") freeBurner(this.db,this.registry,shiftId,{reachable:nearbyRanges});
    // A rack and a sponge are alternatives for the same small load. Change
    // the existing ticket only on a successful claim, never on preview.
    if(payload.dishMethod!==undefined){
      if(payload.dishMethod!=="rack" || payload.visual!==true || task.activity_id!=="dishwasher-soil-treatment"
          || stored.cleanup!=="dishes" || task.action_count || task.state!=="open" || stored.ability || stored.rivalry || stored.washRemaining
          || !quickRackReady(this.db,shiftId))
        throw new ApiError(409,"This load changed. Check the dish station for available racks.");
      task.activity_id="dishwasher-rack-geometry";
      stored.event="Wash a rack";
      stored.quickRack=true;
    }
    const offRole = current.role_id !== task.owner_role_id;
    const roles = training(this.db,this.registry,account.characterId).roles;
    const ability=roles.find(r=>r.id===task.owner_role_id);
    const rolePenalty=offRole?(ability?.cover??18):0;
    const context: Record<string, unknown> = { ...stored, offRole, claimedRoleId: current.role_id, rolePenalty };
    if(stored.seating && !stored.escort)context.seating=refreshTables(this.db,this.registry,shiftId,
      String(activeShift(this.db,shiftId).restaurant_id),stored.seating as Seating);
    if(pickup){
      // Reserve delivery rights without starting seat recall at the bar.
      // The same worker claims the visual step once they reach the table.
      if(carryClean)context.cleanCarried=true;
      else if(carryBag){
        context.bagCarried=true;
        dirtyHands(this.db,shiftId,account.characterId,"Trash",inputAt);
      }
      else context.drinkCarried=true;
      delete context.visual;
      delete context.visualStartedAt;
      if(carryDrink)handleFood(this.db,task,context,account.characterId,inputAt);
    }else if (payload.visual === true && typeof stored.visualStartedAt !== "number") {
      context.visual = true;
      if(context.conversation){
        context.voiceReplay=context.voicePhase===task.phase_index;
        context.voicePhase=task.phase_index;
      }
      if (task.owner_role_id==="cook" || task.owner_role_id==="chef")
        context.visualSenseRank = kitchenRank(ranks(this.db,account.characterId),task.owner_role_id);
      if(["scrub","rack"].includes(challengeKind(task)))context.spongePower=this.spongePower(account.characterId);
      if(context.cleanup==="dishes" && !context.washRemaining)
        context.washPieces=washLoad(this.db,shiftId,task.id,challengeKind(task)==="rack",context,inputAt,true);
      Object.assign(context,visualPerks(ability));
      context.visualStartedAt = Math.max(inputAt,task.created_at,current.joined_at);
    }
    this.rounds.cancel(shiftId,account.characterId,true);
    const dueAt = answerCall(context, Math.max(inputAt,task.created_at,current.joined_at), task.due_at);
    this.db.prepare("UPDATE service_tasks SET state = 'claimed', claimed_by_character_id = ?, context_json = ?, updated_at = ?, due_at = ?, activity_id = ? WHERE id = ?")
      .run(account.characterId, JSON.stringify(context), Date.now(), dueAt, task.activity_id, task.id);
    this.coworkers.takeOver(shiftId,task.id);
    if(this.managerCalls.get(shiftId)?.id===task.id)this.managerCalls.delete(shiftId);
    this.bump(shiftId);
    this.emitSnapshot(shiftId);
    if(pickup)return {taskId:task.id,...(carryClean?{cleanCarried:true}:carryBag?{bagCarried:true}:{drinkCarried:true})};
    return { taskId: task.id, claimed: true, offRole, rolePenalty,
      ...(context.seating ? {claimVersion:activeShift(this.db,shiftId).version} : {}),
      ...(context.visual ? { challenge: recipeForClient(visualChallenge(task, context)), phaseIndex: task.phase_index } : {}) };
  }

  // The shift set merely avoids polling empty kitchens. Heat, deadlines and
  // ownership come from the task row, including recovery after a host restart.
  private expirePans(shiftId:string, now=Date.now(), abandoning?:string, through=now) {
    const rows=this.db.prepare(`SELECT t.*,p.kind,p.role_id FROM service_tasks t
      JOIN service_shifts s ON s.id=t.service_shift_id
      JOIN shift_presences p ON p.character_id=t.claimed_by_character_id AND p.service_shift_id=t.service_shift_id
      WHERE t.service_shift_id=? AND t.state='claimed' AND t.owner_role_id='cook'
        AND json_extract(t.context_json,'$.panAt') IS NOT NULL AND s.state IN ('open','crew-call')
        AND p.left_at IS NULL AND p.kind='employee' AND s.closes_at>?`).all(shiftId,through) as any[];
    let cooking=false;
    for (const task of rows) {
      const context=JSON.parse(task.context_json);
      const characterId=task.claimed_by_character_id;
      // Wait one send interval for a turn already pressed on the client.
      // The actual turn is judged at the input time with no extra heat window.
      const grace=!abandoning && this.bufferedCooks.has(shiftId+":"+characterId) ? INPUT_INTERVAL+INPUT_GRACE : 0;
      const failure=panFailure(visualChallenge(task,context),context.panAt,context.visualStartedAt,Math.min(through,now-grace))
        ?? (characterId===abandoning ? "Abandoned" : null);
      if (!failure) {cooking=true; continue;}
      this.actOnTask({characterId},task,shiftId,{taskId:task.id,phase:task.phase_index},true,failure);
    }
    if (!cooking) this.cookingShifts.delete(shiftId);
  }

  // Greeting and ordering share a ticket and a tone, but the greeter can
  // leave while guests read. The next server hears the order exactly once.
  private pauseForMenus(task:any,context:Record<string,unknown>,now:number,total:number,history:unknown[]){
    const ready=Number(context.drinkReadyAt);
    for(const key of ["voicePhase","voiceReplay","claimedRoleId","offRole","rolePenalty","visual",
        "visualStartedAt","visualSenseRank","visualMastery","visualResist","visualSafety","visualPourMs","visualScrubMs","visualScrubRank"])
      delete context[key];
    this.db.prepare(`UPDATE service_tasks SET state='dining',phase_index=1,claimed_by_character_id=NULL,
      score_total=?,action_count=?,history_json=?,context_json=?,created_at=?,due_at=?,updated_at=? WHERE id=?`)
      .run(total,history.length,JSON.stringify(history),JSON.stringify(context),ready,ready+(task.due_at-task.created_at),now,task.id);
  }

  private actOnTask(account: Pick<AuthenticatedAccount,"characterId">, current: any, shiftId: string,
    payload: Record<string, unknown>, turnPan=false, failure?:PanFailure, inputAt=Date.now()): Record<string, unknown> {
    if (current.kind !== "employee") throw new ApiError(403, "Guests influence service through guest challenges, not employee task controls.");
    const task = this.db.prepare("SELECT * FROM service_tasks WHERE id = ? AND service_shift_id = ? AND state IN ('open','claimed')").get(String(payload.taskId ?? ""), shiftId) as any;
    if (!task) throw new ApiError(404, "Available task not found.");
    if (task.claimed_by_character_id && task.claimed_by_character_id !== account.characterId) throw new ApiError(409, "A coworker owns this task.");
    const context = this.ticketContext(task);
    const visual = context.visual === true;
    if(this.walkToWork && !this.rehearsal && context.drinkOnly && (!visual || !context.drinkCarried))
      throw new ApiError(409,"Carry the drinks to the table and start serving there.");
    if(context.trashBag || (context.cleanLoad && (!context.cleanCarried || !visual)))
      throw new ApiError(409,"Pick up the load and take it to its destination.");
    const cleaning = isCleaning(challengeKind(task)) || challengeKind(task)==="restock";
    if (cleaning && !visual) throw new ApiError(409, "Start cleaning before submitting a wipe.");
    if(!this.rehearsal && !turnPan && (this.walkToWork || context.cleanup==="spills")){
      const layout=getLayout(this.db,this.registry,String(activeShift(this.db,shiftId).restaurant_id),false);
      requireWorkPosition(this.db,this.registry,current,layout,task,context,challengeKind(task),this.walkToWork);
    }
    const now=Math.max(inputAt,Number(context.visualStartedAt??0),Number(context.panAt??0),Number(task.created_at));
    const attended=context.panAttended===true;
    const panLabel=String(context.panLabel??"Pan");
    if (turnPan !== (context.panAt!=null)) throw new ApiError(409,turnPan ? "That pan is no longer heating." : "Turn your pan in the kitchen.");
    if (!turnPan && !this.rehearsal && (visual || this.timedService) && challengeKind(task)==="sear")
      throw new ApiError(409,"Start the pan before turning it.");
    if (!turnPan && challengeKind(task)==="sear") freeBurner(this.db,this.registry,shiftId);
    if (turnPan) {
      if (task.claimed_by_character_id!==account.characterId || !visual)
        throw new ApiError(409,"This is not your pan.");
      if (!failure && !attended && !this.rounds.atStove(this.snapshot(shiftId),current))
        throw new ApiError(409,"Visit the kitchen to turn your pan.");
      const challenge=visualChallenge(task,context);
      const start=Number(context.panAt);
      failure ??= panFailure(challenge,start,Number(context.visualStartedAt),now) ?? undefined;
      // A premature pull can miss the finish, but a raw order cannot
      // skip an entire live stage and go straight to the pass.
      if(!failure && this.timedService && !this.rehearsal && challenge.recipe?.stageSeconds &&
          panHeat(challenge,start,now)<challenge.target*.70)
        throw new ApiError(409,"Still cooking. Leave it on the heat a little longer.");
      // Ignore any duration supplied by the player.
      payload={taskId:task.id,phase:payload.phase,action:payload.action,
        inputs:[panHeat(challenge,start,now),panRotation(payload.rotation===undefined?context.panRotation:payload.rotation)]};
      delete context.panAt;
      delete context.panRotation;
      delete context.panLabel;
      delete context.panAttended;
      delete context.burner;
      delete context.burnerObjectId;
      delete context.burnerPosition;
    }
    if ((context.conversation || context.reorderStage) && !visual) throw new ApiError(409,"Start this order in visual mode.");
    if(!this.rehearsal && !visual && (context.rivalry || context.orderCents))throw new ApiError(409,"Start this order in visual mode.");
    if ((!visual && (payload.inputs !== undefined || payload.visual === true)) || (visual && payload.visual === false))
      throw new ApiError(409, "Start the visual activity before sending inputs.");
    if((visual || this.timedService) && (task.claimed_by_character_id!==account.characterId || payload.phase!==task.phase_index))
      throw new ApiError(409,"Claim the task and wait for its current step.");
    const activity = this.registry.activityById.get(task.activity_id);
    if (!activity) throw new ApiError(409, "The task's activity content is unavailable.");
    const phase = activity.phases[Math.min(task.phase_index,activity.phases.length-1)];
    if (!phase) throw new ApiError(409, "The task phase is invalid.");
    const action = String(payload.action ?? (visual ? phase.actions[0] : ""));
    const actionIndex = phase.actions.indexOf(action);
    if (actionIndex < 0) throw new ApiError(400, "Choose one of the current phase actions.");
    const played=visual?visualChallenge(task,context):null;
    let placement:ReturnType<typeof giveMenu>;
    if(!failure && context.escortRequired && task.party_id){
      const plan=context.seating as Seating;
      if(!visual || !played?.seating)throw new ApiError(409,"Meet the guests at the host stand.");
      let escort=context.escort as Escort|undefined;
      const checkpoint=(data:Record<string,unknown>)=>{
        this.db.prepare("UPDATE service_tasks SET context_json=?,updated_at=? WHERE id=?")
          .run(JSON.stringify(context),now,task.id);
        this.bump(shiftId);
        return {taskId:task.id,...data};
      };
      if(!escort){
        if(payload.escort!=="lead")throw new ApiError(409,"Choose a table and walk the party there.");
        const seats=Array.from({length:plan.guests},(_,i)=>i);
        const result=transaction(this.db,()=>{
          seatParty(this.db,this.registry,shiftId,String(activeShift(this.db,shiftId).restaurant_id),task.party_id,
            plan,plan.choices?[payload.tableCode,...seats]:seats);
          context.escort={ledAt:now,table:plan.table,menus:[]};
          if(plan.table.includes("+"))joinRows(this.db,this.registry,task.party_id,shiftId);
          return checkpoint({leading:true,table:plan.table});
        });
        this.emitSnapshot(shiftId);
        return result;
      }
      if(!escort.sittingAt){
        if(payload.escort!=="seat")throw new ApiError(409,"Seat the party first.");
        escort.sittingAt=sitDown(plan.guests,now);
        const result=checkpoint({seatingNow:true,escort});
        this.emitSnapshot(shiftId);
        return result;
      }
      if(payload.escort!=="menu")throw new ApiError(409,"Place a menu.");
      placement=giveMenu(escort,payload.inputs,now);
      if(!placement){
        const result=checkpoint({menuPlaced:true});
        this.emitSnapshot(shiftId);
        return result;
      }
    }
    const step = placement ?? (failure ? {success:false,modifier:-88,softened:false,outcome:failure}
      : played ? judgeStep(played, payload.inputs,
      now - Number(context.visualStartedAt), Number(context.visualSafety ?? 0), turnPan) : null);
    // Releasing both pads commits one wash. A failed wash spends machine
    // life but cannot earn XP, advance the tray or mint another clean piece.
    const wash=step && "rewash" in step
      ?step as typeof step & {rewash:boolean;washRemaining:number[];machineHp:number}:undefined;
    if((context.cleanLoad || context.canId) && played && step?.success===false)
      return {taskId:task.id,phaseIndex:task.phase_index,retrySort:true,completed:false,success:false,
        outcome:"Wrong bin. Match the shapes.",challenge:played};
    if(wash?.rewash && played){
      context.washRemaining=wash.washRemaining;
      context.washPhase=task.phase_index;
      context.visualStartedAt=now;
      const retry=()=>{
        this.washWear(shiftId,wash.machineHp,played.sequence.length,now);
        if(this.timedService && !this.rehearsal)dirtyHands(this.db,shiftId,account.characterId,"Dirty dishes",now);
        this.db.prepare("UPDATE service_tasks SET context_json=?,updated_at=? WHERE id=?")
          .run(JSON.stringify(context),now,task.id);
        this.bump(shiftId);
      };
      if(this.db.isTransaction)retry();else transaction(this.db,retry);
      this.emitSnapshot(shiftId);
      return {taskId:task.id,phaseIndex:task.phase_index,rewash:true,completed:false,success:false,
        outcome:wash.outcome,challenge:visualChallenge(task,context)};
    }
    if(wash){
      delete context.washPhase;
      delete context.washRemaining;
    }
    const correction=(step && "servingCorrection" in step?step.servingCorrection:undefined) as
      {seconds:number,loss:number,seats:number[]}|undefined;
    if(correction){
      context.passingUntil=now+1000*correction.seconds;
      context.misplacedLoss=correction.loss;
    }
    const greeting=played?.conversation?.part==="tone";
    const waitingForDrinks=greeting && now<Number(context.drinkReadyAt);
    if(greeting)chooseTone(context,(payload.inputs as number[])[0]!);
    if(played?.conversation){
      context.voicePhase=task.phase_index+1;
      context.voiceReplay=false;
    }
    if (visual) context.visualStartedAt = now;
    const offRole = current.role_id !== task.owner_role_id;
    const attributeValues=characterAttributes(this.db,account.characterId);
    const ability=training(this.db,this.registry,account.characterId,attributeValues).roles.find(r=>r.id===task.owner_role_id);
    const rolePenalty=offRole?(ability?.cover??18):0;
    const energy=condition(this.db,shiftId,account.characterId,now);
    const gear = gearForAction(this.db, this.registry, account.characterId, task.owner_role_id,shiftId,current.role_id,task.activity_id,context);
    const taskRole = this.registry.roleById.get(task.owner_role_id);
    const attributeBonus = taskRole ? scoreAttributes(taskRole, attributeValues, gear.stats) : 0;
    for (const [stat,value] of Object.entries(styleRatings(this.db,account.characterId)))gear.stats[stat]=(gear.stats[stat]??0)+value;
    const strain=toll(challengeKind(task),!!failure || step?.success===false,
      !!(step && "traySpilled" in step && step.traySpilled),attributeValues,gear.stats,context);
    const fatigue=!this.timedService || this.rehearsal?0:fatiguePenalty(energy,strain);
    const exhausted=this.timedService && !this.rehearsal && !energy.exhausted &&
      (energy.physical-strain.physical<1e-8 || energy.mental-strain.mental<1e-8);
    // Preserve the receipt breakdown, but personal items add only their
    // primary stats. Round the combined stat total just once.
    const accessoryBonus=taskRole?scoreAttributes(taskRole,attributeValues,gear.stats)-attributeBonus:0;
    const taskShift = activeShift(this.db, shiftId);
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, taskShift.restaurant_id);
    const furnitureModifier = furnitureTaskModifier(furnitureEffects, task.owner_role_id);
    context.furnitureSupport = {
      scoreModifier: furnitureModifier,
      roleModifier: furnitureEffects.roleModifiers[task.owner_role_id] ?? 0,
      frontOfHouse: furnitureEffects.serviceModifiers.frontOfHouse,
      kitchenThroughput: furnitureEffects.serviceModifiers.kitchenThroughput,
      foodQuality: furnitureEffects.serviceModifiers.foodQuality,
      sanitation: furnitureEffects.serviceModifiers.sanitation,
    };
    // Food gets one wait assessment at delivery. A delayed table must not
    // turn a perfect cut, sear and tray into three additional mistakes.
    const mealDue=mealDeadline(context);
    const latePenalty = cleaning || context.prebus || mealDue!==undefined ? 0 : lateness(now-task.due_at,!!task.party_id);
    const activeRivalry = isRivalryMetadata(context.rivalry) && context.rivalry.status === "active" ? context.rivalry : null;
    const rivalryAction = activeRivalry
      ? calculateRivalryActionEffect(activeRivalry, { controlled: !failure && actionIndex === 0, offRole })
      : null;
    const band=timingBand(task,activeRivalry?.intensityRank??0);
    const marker=1-Math.abs(2*((now-band.start)%band.period)/band.period-1);
    const gap=Math.abs(marker-band.center);
    const timing=step?.modifier ?? (this.timedService && actionIndex===0 ? (gap<=band.radius?8:-Math.min(58,Math.round(22+(gap-band.radius)*86))) : 0);
    const finalPhase = task.phase_index + 1 >= phaseCount(task,context);
    const treeBonus=ability?.treeBonus[actionNode.get(task.activity_id)??""]??0;
    const proficiency=ability?ability.score+treeBonus+(actionIndex===0?ability.controlled:ability.risk)
      +(task.phase_index===0?ability.opener:0)+(finalPhase?ability.finish:0)+(step?.success?ability.correct:0)
      +Math.min(latePenalty,ability.late)+Math.min(Math.max(0,-timing),ability.miss+(context.ability==="steady-heat"?22:0)):0;
    const pressure=kitchenPenalty(this.db,shiftId,task.owner_role_id);
    const edition=failure?0:editionBonus(this.db,this.registry,account.characterId,current.role_id,task.owner_role_id,{
      activityId:task.activity_id,context,first:task.phase_index===0,final:finalPhase,controlled:actionIndex===0,success:!!step?.success,
      guest:!!task.party_id,rush:!!context.rush,late:latePenalty-(ability?.late??0),pressure,
      timing:timing+(ability?(ability.miss+(context.ability==="steady-heat"?22:0)):0),
    },shiftId);
    // The previous neutral stat adjustment of −1 is in the action base now.
    const focusBonus=context.rush===false && task.party_id && step?.success && actionIndex===0 && now<=(mealDue??task.due_at) ? 2 : 0;
    const score = failure ? 5 : Math.max(5, Math.min(100, (actionIndex === 0 ? 87 : 42) + timing + attributeBonus + furnitureModifier + accessoryBonus + focusBonus
      + proficiency + edition - latePenalty - rolePenalty - pressure - fatigue + (greeting?0:Number(context.toneEffect??0))));
    const history = json<any[]>(task.history_json, []);
    history.push({
      phaseId: phase.id,
      action,
      score,
      at: now,
      characterId: account.characterId,
      dutyRoleId:current.role_id,
      offRole,
      ...(step ? { visual: wash?{...wash,washRemaining:undefined}:step } : {}),
      attributeBonus, gearStats: gear.stats,
      furnitureModifier,
      proficiency,rolePenalty,accessoryBonus,pressure,focusBonus,edition,
      controlled: !failure && actionIndex === 0,
      rivalry: rivalryAction ? {
        challengeId: activeRivalry?.challengeId,
        dimension: activeRivalry?.dimension,
        intensity: activeRivalry?.intensity,
        pressure: rivalryAction.pressure,
        mitigation: rivalryAction.mitigation,
        scorePenalty: rivalryAction.scorePenalty,
        mitigated: rivalryAction.mitigated,
      } : null,
    });
    const match=failure?0:played&&step?matchPercent(played,payload.inputs,step):null;
    const assessment=assessAction(this.db,task,account.characterId,context,history,challengeKind(task),match);
    history[history.length-1].assessment=assessment;
    let growth:ReturnType<typeof earn>|undefined;
    let rewards:Record<string,number>={};
    if (finalPhase && activeRivalry) {
      const scores = history.map((entry) => Number(entry.score)).filter((score) => Number.isFinite(score));
      const controlledActions = history.filter((entry) => entry.controlled === true).length;
      const resolution = resolveRivalryOutcome(activeRivalry, { scores, controlledActions, totalActions: history.length });
      context.rivalry = {
        ...activeRivalry,
        status: resolution.overcome ? "overcome" : "pressure-landed",
        resolution: { ...resolution, resolvedAt: now },
      } satisfies RivalryMetadata;
    }
    const saveStep=() => {
      if(wash && played){
        this.washWear(shiftId,wash.machineHp,played.sequence.length,now);
        if(!finalPhase)context.washPieces=washLoad(this.db,shiftId,task.id,challengeKind(task)==="rack",context,now);
      }
      if(task.activity_id==="server-contextual-greeting" && task.phase_index===0 && task.party_id && !context.guestChallenge && !context.practice)
        recordGreeting(this.db,task.party_id,account.characterId);
      if(!context.escort && played?.seating && step?.success && task.party_id)
        seatParty(this.db,this.registry,shiftId,String(taskShift.restaurant_id),task.party_id,played.seating,payload.inputs);
      if(greeting)saveTone(this.db,task.party_id,context);
      if(this.timedService && !this.rehearsal)spend(this.db,shiftId,account.characterId,now,strain.physical,strain.mental);
      if(this.timedService && !this.rehearsal && !failure){
        tableWork(this.db,task,context,account.characterId,now,finalPhase);
        hygieneStep(this.db,task,context,account.characterId,now,finalPhase);
      }
      if(step && "traySpilled" in step && step.traySpilled)
        this.maybeCreateIncident(shiftId,task.party_id,task.id,"Unbalanced tray",Math.min(score,54));
      else if(played?.kind==="pour" && step?.success===false && Array.isArray(payload.inputs) &&
              Number(payload.inputs.at(-1))>played.target+played.tolerance)
        this.maybeCreateIncident(shiftId,task.party_id,task.id,"Overflowing drink",Math.min(score,54));
      if(!turnPan && task.phase_index===0 && challengeKind(task)==="sear")
        takeCut(this.db,String(taskShift.restaurant_id),context,undefined,
          this.timedService && !this.rehearsal?{shift:shiftId,worker:account.characterId,at:now}:undefined);
      if(!this.rehearsal)earnShiftLoot(this.db,shiftId,account.characterId,task.owner_role_id,current.role_id,score,!!failure);
      if (!failure && gear.boost) spendBoost(this.db, gear.boost);
      if (!failure && gear.consume)this.db.prepare("DELETE FROM house_stock WHERE id=? AND shift_id=? AND borrower=?")
        .run(gear.consume,shiftId,account.characterId);
      // A server who arrives just as the menus go down gets the same
      // ordering window as one who greeted, left and came back.
      const nextDue=greeting && context.drinkReadyAt
        ?Number(context.drinkReadyAt)+(task.due_at-task.created_at):task.due_at;
      if(waitingForDrinks)this.pauseForMenus(task,context,now,task.score_total+score,history);
      else this.db.prepare(`UPDATE service_tasks SET state = ?, phase_index = ?, claimed_by_character_id = ?, score_total = score_total + ?,
        action_count = action_count + 1, context_json = ?, history_json = ?, updated_at = ?, completed_at = ?, due_at = ? WHERE id = ?`)
        .run(finalPhase ? "completed" : "claimed", finalPhase ? task.phase_index : task.phase_index + 1, account.characterId, score, JSON.stringify({ ...context, offRole, rolePenalty }), JSON.stringify(history), now, finalPhase ? now : null, nextDue, task.id);
      if (turnPan && !finalPhase && (failure || !attended)) this.unclaim(shiftId,account.characterId,task.id);
      if (finalPhase) rewards=this.finishTask({ ...task, context_json: JSON.stringify(context), history_json: JSON.stringify(history) }, activity, failure ? null : account.characterId, Math.round((task.score_total + score) / (task.action_count + 1)), actionIndex > 0,now);
      if(finalPhase && !failure){
        growth=earn(this.db,account.characterId,task.activity_id,!!task.party_id);
        resolvePerk(this.db,task,account.characterId);
      }
      this.bump(shiftId);
    };
    // Presence release already owns a transaction. A pan and its failed phase
    // must be settled together before the worker's remaining claims reopen.
    if (this.db.isTransaction) saveStep();
    else transaction(this.db,saveStep);
    if(exhausted)this.leaveWorkForBreak(shiftId,account.characterId);
    else if(turnPan && finalPhase && attended && !failure)this.atGrill.add(shiftId+":"+account.characterId);
    if (turnPan) this.rounds.panFinished(shiftId,account.characterId,task.id,failure ? {
      at:now,message:panLabel+" · "+failure,outcome:failure,taskId:task.id,phase:task.phase_index,
    } : undefined);
    if (!failure) this.emitSnapshot(shiftId);
    // Only an actual mistake in front of a diner merits a reaction. Numeric
    // score modifiers, missed optional jokes and behind-the-counter work do not.
    let guestMistake:{partyId:string,seat:number,kind:string}|undefined;
    if(task.party_id && played && step?.success===false && !context.practice && !this.rehearsal){
      const partyId=String(task.party_id);
      const choices=Array.isArray(payload.inputs)?payload.inputs:[];
      if(correction){
        const wrong=correction.seats.findIndex((seat,i)=>choices[i]!==seat);
        guestMistake={partyId,seat:correction.seats[wrong]??1,kind:"seat"};
      }else if(played.conversation){
        guestMistake={partyId,seat:played.conversation.speaker?.seat??1,kind:greeting?"greeting":"order"};
      }else if(played.service){
        const wrong=played.sequence.findIndex((choice,i)=>choices[i]!==choice);
        guestMistake={partyId,seat:played.service.seats[wrong]??played.service.seats[0]??1,kind:played.service.stage};
      }else if(played.seating){
        guestMistake={partyId,seat:1,kind:"seating"};
      }
    }
    return {
      taskId: task.id,
      phaseId: phase.id,
      ...(wash?{washed:true}:{}),
      ...(exhausted?{exhausted:true}:{}),
      assessment,
      ...(guestMistake?{guestMistake}:{}),
      ...(step && "traySpilled" in step?{traySpilled:step.traySpilled}:{}),
      ...(correction?{servingCorrection:correction}:{}),
      ...(this.timedService && !this.rehearsal?{strain,fatigue}:{}),
      score,
      pressure,
      outcome: step?.outcome ?? (actionIndex!==0?"risky":timing>0?"on target":timing<0?"outside the band":"controlled"),
      ...(step ? { success: step.success, softened: step.softened, challengeModifier: step.modifier } : {}),
      completed: finalPhase,
      ...(waitingForDrinks?{waitingForDrinks:true}:{}),
      ...(rewards.returnedPlates?{handoff:"Sent back · Cook next"}:finalPhase?this.handoff(task,context):{}),
      ...(finalPhase && task.party_id ? {guestResult:this.guestResult(task,context)} : {}),
      ...(growth ? {growth} : {}),
      ...rewards,
      nextPhaseIndex: finalPhase || waitingForDrinks ? null : task.phase_index + 1,
      attributeBonus, gearStats: gear.stats,
      furnitureModifier,
      proficiency,rolePenalty,accessoryBonus,focusBonus,edition,
      rivalry: rivalryAction ? {
        challengeId: activeRivalry?.challengeId,
        dimension: activeRivalry?.dimension,
        intensity: activeRivalry?.intensity,
        scorePenalty: rivalryAction.scorePenalty,
        mitigated: rivalryAction.mitigated,
        counterplay: rivalryAction.strategy,
        resolution: finalPhase && isRivalryMetadata(context.rivalry) ? context.rivalry.resolution ?? null : null,
      } : null,
    };
  }

  private assessVisit(account:AuthenticatedAccount,kind:string,targetRestaurant:{id:string,region_id:string,owner_character_id:string|null}){
    const employedAtTarget = Boolean(this.db.prepare("SELECT 1 FROM employments WHERE character_id = ? AND restaurant_id = ? AND status = 'active'").get(account.characterId, targetRestaurant.id));
    const origin = this.db.prepare(`
      SELECT r.id, r.name, r.region_id FROM employments e
      JOIN restaurants r ON r.id = e.restaurant_id
      WHERE e.character_id = ? AND e.status = 'active' AND r.status = 'active' AND r.region_id = ? AND r.id <> ?
      UNION ALL
      SELECT r.id, r.name, r.region_id FROM restaurants r
      WHERE r.owner_character_id = ? AND r.status = 'active' AND r.region_id = ? AND r.id <> ?
      LIMIT 1
    `).get(account.characterId, targetRestaurant.region_id, targetRestaurant.id, account.characterId, targetRestaurant.region_id, targetRestaurant.id) as any;
    const visitDecision = assessRivalryVisit({
      presenceKind: kind,
      originRestaurantId: origin?.id ?? null,
      originRegionId: origin?.region_id ?? null,
      targetRestaurantId: targetRestaurant.id,
      targetRegionId: targetRestaurant.region_id,
      ownsTarget: targetRestaurant.owner_character_id === account.characterId,
      employedAtTarget,
    });
    if (!visitDecision.ok) return {origin,restriction:visitDecision.message};
    if(!this.rehearsal && (protectedHouse(this.db,targetRestaurant.id)||protectedHouse(this.db,origin.id))){
      return {origin,restriction:"New restaurants must beat three local NPC rivals before sending or receiving paid challenges."};
    }
    return {origin,restriction:""};
  }

  private guestChallenge(account: AuthenticatedAccount, current: any, shiftId: string, payload: Record<string, unknown>): Record<string, unknown> {
    const shift = activeShift(this.db, shiftId);
    const targetRestaurant = this.db.prepare("SELECT * FROM restaurants WHERE id = ? AND status = 'active'").get(shift.restaurant_id) as any;
    if (!targetRestaurant) throw new ApiError(404, "Restaurant not found.");
    const party = this.db.prepare("SELECT * FROM parties WHERE service_shift_id = ? AND guest_character_id = ? AND departed_at IS NULL AND state<>'walked-out'").get(shiftId, account.characterId) as any;
    if (!party) throw new ApiError(409, "Your guest party is not active.");

    const {origin,restriction}=this.assessVisit(account,String(current.kind),targetRestaurant);
    if(restriction)throw new ApiError(403,restriction);

    const selected = selectRivalryChallenge(payload.challenge, payload.dimension, payload.intensity);
    if (!selected.ok) throw new ApiError(400, selected.message);
    const offerings=this.db.prepare("SELECT offered_json FROM party_orders WHERE party_id=?").get(party.id);
    const menu=json<string[]>(String(offerings?.offered_json??'["house","special","tasting"]'),[]);
    if((selected.challenge.id==="special-request"&&!menu.includes("special")) ||
        (selected.challenge.id==="tasting-menu"&&!menu.includes("tasting")))
      throw new ApiError(409,"That item was not offered when your party arrived.");

    if (payload.quantity !== undefined && payload.quantity !== 1) throw new ApiError(400, "Choose one item per guest.");
    const quantity = 1;
    const explicitTarget = payload.targetTaskId !== undefined && payload.targetTaskId !== null;

    const priorChallengeRows = this.db.prepare("SELECT party_id, context_json FROM service_tasks WHERE service_shift_id = ?").all(shiftId) as any[];
    const priorChallenges = priorChallengeRows.flatMap((row) => {
      const context = json<Record<string, unknown>>(row.context_json, {});
      return isRivalryMetadata(context.rivalry) ? [{ partyId: row.party_id, rivalry: context.rivalry }] : [];
    });
    const lastCommand = this.db.prepare("SELECT MAX(created_at) AS created_at FROM command_log WHERE character_id = ? AND command_type = 'guest.challenge'").get(account.characterId) as any;
    const visitCount = Number((this.db.prepare(`SELECT COALESCE(SUM(COALESCE(json_extract(result_json,'$.quantity'),1)),0) AS count FROM command_log
      WHERE service_shift_id = ? AND character_id = ? AND command_type = 'guest.challenge' AND created_at >= ?`)
      .get(shiftId, account.characterId, current.joined_at) as any).count);
    const partyCount = priorChallenges.filter(entry => entry.rivalry.source.partyId === party.id).length;
    const capDecision = assessRivalryCaps({
      quantity,
      now: Date.now(),
      lastChallengeAt: lastCommand?.created_at === null || lastCommand?.created_at === undefined ? null : Number(lastCommand.created_at),
      visitCount,
      partyCount,
      shiftCount: priorChallenges.length,
    });
    if (!capDecision.ok) throw new ApiError(429, capDecision.message);

    const existingTask = explicitTarget
      ? this.db.prepare("SELECT * FROM service_tasks WHERE id = ?").get(String(payload.targetTaskId ?? "")) as any
      : null;
    if (explicitTarget) {
      const targetTask = existingTask;
      if (!targetTask) throw new ApiError(404, "Target service task not found.");
      const targetContext = json<Record<string, unknown>>(targetTask.context_json, {});
      const targetDecision = assessRivalryTarget({
        requestedTaskId: String(payload.targetTaskId ?? ""),
        taskShiftId: String(targetTask.service_shift_id),
        activeShiftId: shiftId,
        taskPartyId: targetTask.party_id ?? null,
        sourcePartyId: party.id,
        taskState: String(targetTask.state),
        actionCount: Number(targetTask.action_count),
        alreadyModified: isRivalryMetadata(targetContext.rivalry),
      });
      if (!targetDecision.ok) {
        const status = targetDecision.code === "challenge-stacked" || targetDecision.code === "challenge-in-progress" ? 409 : 400;
        throw new ApiError(status, targetDecision.message);
      }
      // Releasing a ticket preserves the minigame for the next worker.
      if (targetContext.reorderStage) throw new ApiError(409,"Ordinary repeat orders are separate from challenges.");
      if (targetContext.visual) throw new ApiError(409, "A worker already started this ticket.");
    }

    if(!explicitTarget && selected.challenge.activityId==="cook-heat-control"){
      const supply=availableMains(this.db,String(targetRestaurant.id),shiftId,this.timedService && !this.rehearsal);
      const main=selected.challenge.id==="special-request"?"special":selected.challenge.id==="tasting-menu"?"tasting":null;
      if(supply && main && (supply.get(main)??0)<quantity)throw new ApiError(409,"Not enough portions left for that request.");
    }
    const total = selected.costCents;
    const now = Date.now();
    const addTicket = () => {
      let targetTask = existingTask;
      let taskId: string;
      if (!targetTask) {
        taskId = this.createTask(shiftId, selected.challenge.activityId, party.id, null, {
          guestChallenge: selected.challenge.id,
          requestedBy: account.characterId,
          label: selected.challenge.label,
          compatibilityMode: true,
        }, selected.challenge.priority);
        targetTask = this.db.prepare("SELECT * FROM service_tasks WHERE id = ?").get(taskId) as any;
      } else {
        taskId = targetTask.id;
      }
      if (!targetTask) throw new ApiError(409, "The challenge target could not be created.");
      const targetActivity = this.registry.activityById.get(targetTask.activity_id);
      if (!targetActivity) throw new ApiError(409, "The target minigame content is unavailable.");
      const rivalry: RivalryMetadata = {
        schemaVersion: 1,
        status: "active",
        challengeId: selected.challenge.id,
        challengeLabel: selected.challenge.label,
        dimension: selected.dimension.id,
        dimensionLabel: selected.dimension.label,
        intensity: selected.intensity.id,
        intensityRank: selected.intensity.rank,
        costCents: selected.costCents,
        appliedAt: now,
        source: {
          characterId: account.characterId,
          displayName: account.displayName,
          partyId: party.id,
          originRestaurantId: origin.id,
          originRestaurantName: origin.name,
          targetRestaurantId: targetRestaurant.id,
          targetRestaurantName: targetRestaurant.name,
        },
        target: {
          taskId,
          activityId: targetTask.activity_id,
          activityLabel: targetActivity.label,
          ownerRoleId: targetTask.owner_role_id,
        },
        effect: selected.effect,
        telegraph: {
          visible: true,
          title: `${selected.intensity.label} ${selected.dimension.label} challenge`,
          message: `${account.displayName} of ${origin.name} added ${selected.challenge.label} to ${targetActivity.label}. ${selected.dimension.telegraph}`,
        },
        counterplay: {
          strategy: selected.dimension.counterplay,
          overcomeScore: selected.intensity.overcomeScore,
        },
        rewards: {
          bonusCashCents: selected.intensity.bonusCashCents,
          bonusXp: selected.intensity.bonusXp,
          reviewBonus: selected.intensity.reviewBonus,
        },
      };
      const original = json<Record<string, unknown>>(targetTask.context_json, {});
      // A visitor's extra request must never replace an already ordered plate.
      const targetContext = { ...original, rivalry, orderCents:Number(original.orderCents??0)+selected.challenge.baseCostCents };
      const dueAt = mealDeadline(original) ?? Math.min(Number(targetTask.due_at),Math.max(now + 5_000, Number(targetTask.due_at) - selected.effect.dueWindowReductionMs));
      const priority = Math.min(100, Number(targetTask.priority) + selected.effect.priorityBoost);
      this.db.prepare("UPDATE service_tasks SET context_json = ?, priority = ?, due_at = ?, updated_at = ? WHERE id = ?")
        .run(JSON.stringify(targetContext), priority, dueAt, now, taskId);

      this.db.prepare(`INSERT INTO ledger_entries
        (id, restaurant_id, character_id, category, amount_cents, reference_type, reference_id, created_at)
        VALUES (?, ?, ?, 'rivalry-challenge-spend', ?, 'service-task', ?, ?)`)
        .run(newId("ledger"), targetRestaurant.id, account.characterId, -selected.costCents, taskId, now);
      return { taskId, rivalry };
    };

    const { taskId, rivalry } = transaction(this.db, () => {
      const spend = this.db.prepare("UPDATE characters SET cash_cents = cash_cents - ? WHERE id = ? AND cash_cents >= ?")
        .run(total, account.characterId, total);
      if (spend.changes !== 1) throw new ApiError(409, "You cannot afford this guest experience.");
      const created = addTicket();
      this.bump(shiftId);
      return created;
    });
    this.emitSnapshot(shiftId);
    return {
      challenge: selected.challenge.id,
      costCents: total,
      quantity,
      taskId,
      taskIds: [taskId],
      targetMode: explicitTarget ? "selected-task" : "created-task",
      dimension: selected.dimension.id,
      intensity: selected.intensity.id,
      modifier: rivalry.effect,
      telegraph: rivalry.telegraph,
      counterplay: rivalry.counterplay,
      rewards: rivalry.rewards,
      limits: {
        cooldownMs: RIVALRY_LIMITS.cooldownMs,
        visitRemaining: RIVALRY_LIMITS.perVisit - visitCount - quantity,
        partyRemaining: RIVALRY_LIMITS.perParty - partyCount - quantity,
        shiftRemaining: RIVALRY_LIMITS.perShift - priorChallenges.length - quantity,
      },
      message: `${selected.challenge.label} added to the crew’s queue with ${selected.dimension.label.toLowerCase()} pressure.`,
    };
  }

  private offerWipe(shiftId:string){
    return (surface:string,surfaceName:string)=>{
      if(this.db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state IN ('open','claimed')
        AND json_extract(context_json,'$.surface')=?`).get(shiftId,surface))return;
      const refill=surface==="restroom-supplies";
      this.createTask(shiftId,refill?"host-busser-restroom-entry-standard":"dishwasher-clean-inspection",null,null,
        {surface,surfaceName,event:refill?"Refill dispensers":"Wipe "+surfaceName},10);
    };
  }

  private remake(task:any,c:Record<string,unknown>,replacing:number[],priorWaitPenalty:number){
    const {party_id:party,service_shift_id:shift}=task;
    const course=Number(c.course??1),quantity=replacing.length;
    const batch=prepForCourse(this.db,shift,c.menuId,course,quantity,c.tomato,tomatoSlices(c));
    // Only returned plates need fresh ingredients. No new guest order or sale.
    const prep={...carryMeal(c),...batch,course,courses:c.courses??1,
      ...(c.reorderStage?nextOrderStep({...c,quantity},"prep"):{chainIndex:PARTY_CHAIN.indexOf("cook-knife-prep")}),
      menuId:c.menuId,part:c.part,tomato:isTomato(c.menuId,course,c.tomato),quantity,recook:true,replacing,priorWaitPenalty};
    if(!c.reorderStage)this.db.prepare("UPDATE parties SET service_phase='cook-knife-prep' WHERE id=?").run(party);
    if(batch.prepNeeds.length)this.createTask(shift,"cook-knife-prep",party,null,prep,116);
    else if(c.reorderStage)this.advanceReorder(task,prep);
    else this.advanceParty(party,"cook-knife-prep",prep);
  }

  private finishTask(task: any, activity: any, characterId: string | null, score: number, risky: boolean, at=Date.now(),handler=characterId): Record<string,number> {
    const rewards:Record<string,number>={};
    const dimension = DIMENSION_BY_ROLE[task.owner_role_id] ?? "service";
    const context = json<Record<string, unknown>>(task.context_json, {});
    if(task.activity_id===PREBUS && context.prebus){
      const {party}=context.prebus as {party:string};
      rewards.bussed=takeFinished(this.db,task.service_shift_id,party,(context.turnover as Turnover).covers,this.walkToWork?characterId:null);
      if(rewards.bussed && handler && this.timedService && !this.rehearsal)
        dirtyHands(this.db,task.service_shift_id,handler,"Dirty dishes",at);
      this.refillCleanup(task.service_shift_id,party);
      return rewards;
    }
    const timedMeal=this.timedService && !this.rehearsal && task.party_id && mealDeadline(context)!==undefined;
    if(timedMeal && task.activity_id==="cook-heat-control")recordHeat(this.db,task,context);
    const delivery=timedMeal && task.activity_id==="server-delivery-seat-match"
      ? deliverMeal(this.db,task,context,at):null;
    if(delivery)Object.assign(rewards,delivery.result);
    if(this.timedService && !this.rehearsal)servedExposure(this.db,task,context,Boolean(delivery?.replacing.length));
    // A friend's table still uses actual cuts, recipes, service and payment.
    // The whole visit gets a break from soil and cleanup, including add-ons.
    const friend=task.party_id && this.db.prepare("SELECT 1 FROM parties WHERE id=? AND special_guest='friend'").get(task.party_id);
    if(!friend && this.timedService && !this.rehearsal && task.service_shift_id && !context.practice){
      const area=task.activity_id==="cook-knife-prep"?"prep":task.activity_id==="cook-heat-control"?"grill":
        task.activity_id==="chef-plate-inspection"?"pass":task.activity_id===BEVERAGE?"drinks":
        task.activity_id==="host-busser-arrival-dialogue"?"host":context.cleanup==="dishes"?"sink":null;
      const seated=task.party_id && !context.guestChallenge && !context.reorderStage &&
        ["server-contextual-greeting","host-busser-reset-sequence"].includes(task.activity_id);
      if(area || seated || context.surface){
        const house=String(activeShift(this.db,task.service_shift_id).restaurant_id);
        const offer=this.offerWipe(task.service_shift_id);
        if(area)useStation(this.db,house,area,offer);
        if(seated){
          const p=this.db.prepare(`SELECT p.size,p.table_label,t.object_id FROM parties p
            JOIN party_tables t ON t.party_id=p.id WHERE p.id=?`).get(task.party_id);
          if(p){
            if(task.activity_id==="host-busser-reset-sequence"){
              const last=json<{npc?:boolean,visual?:{success:boolean}}[]>(task.history_json,[]).at(-1);
              const wiped=last?.visual?.success!==false && (!last?.npc || score>=60);
              turnTables(this.db,task.party_id,house,{tableObjectId:String(p.object_id),seats:Number(p.size),label:String(p.table_label)},offer,wiped?"clean":"missed");
            }
            else {
              useStation(this.db,house,"floor",offer,Number(p.size));
              if(this.timedService)planRestroom(this.db,task.party_id,at);
            }
          }
        }
        if(context.surface)rewards.restored=wipeStation(this.db,house,context.surface as Parameters<typeof wipeStation>[2]);
      }
    }
    if(task.activity_id==="server-delivery-seat-match" && task.party_id && !context.guestChallenge && !context.drinkOnly){
      const party=this.db.prepare("SELECT size FROM parties WHERE id=?").get(task.party_id);
      const served=servedCovers(context,Number(party?.size??1));
      const returned=delivery?.returned??[];
      if(!this.rehearsal)
        this.db.prepare("UPDATE parties SET unbussed_covers=unbussed_covers+? WHERE id=?").run(Math.max(0,served-returned.length),task.party_id);
      if(!this.rehearsal && !friend){
        plateSettings(this.db,task.service_shift_id,task.party_id,context,served,Number(task.created_at??at),false,returned);
        if(returned.length)addCovers(this.db,task.service_shift_id,Math.min(served,returned.length));
        if(this.walkToWork){
          this.db.prepare("UPDATE shift_cleanup SET trash=trash+? WHERE shift_id=?").run(served,task.service_shift_id);
          addWaste(this.db,task.service_shift_id,served);
          this.refillCleanup(task.service_shift_id);
        }
      }
    }
    if(task.party_id && !context.guestChallenge && !this.rehearsal &&
        ["server-dessert-check-read","host-busser-reset-sequence"].includes(task.activity_id) &&
        busTable(this.db,task.service_shift_id,task.party_id,this.walkToWork?characterId:null)){
      if(handler && this.timedService)dirtyHands(this.db,task.service_shift_id,handler,"Dirty dishes",at);
      this.refillCleanup(task.service_shift_id,task.party_id);
    }
    const washed=task.activity_id==="dishwasher-rack-geometry"?context.rackPieces:context.dishPieces;
    if(context.filterId)serviceDishMachine(this.db,task.service_shift_id,String(context.filterId),at);
    if(!friend && task.service_shift_id && finishWork(this.db,task.service_shift_id,task.activity_id,context.cleanup,score,rewards,Number(washed??3),task.id,at,context.canId as string|undefined)){
      if(context.cleanup==="trash" && context.canId && rewards.cleared){
        this.createTask(task.service_shift_id,"dishwasher-scrape-waste",null,null,
          {cleanup:"haul",trashBag:true,canId:context.canId,worldPosition:context.bagPoint??context.worldPosition,event:"Pick up trash bag"},87);
      }
      if(context.cleanup==="dishes" && context.separateStorage && rewards.cleared){
        const shapes=visualChallenge({...task,phase_index:0},context).washLoad;
        const cleanLoad=shapes?.slice(0,rewards.cleared)??Array(rewards.cleared).fill(0);
        this.createTask(task.service_shift_id,"dishwasher-clean-distribution",null,null,
          {cleanup:"storage",cleanLoad,event:"Store clean dishes"},90);
      }
      this.refillCleanup(task.service_shift_id);
    }
    if(context.cleanLoad)this.refillCleanup(task.service_shift_id);
    const rivalry = isRivalryMetadata(context.rivalry) ? context.rivalry : null;
    const rivalryResolution = rivalry?.resolution?.overcome ? rivalry.resolution : null;
    if (task.party_id) {
      const history=json<{visual?:{success:boolean}}[]>(task.history_json,[]);
      const cents=Number(context.orderCents??0);
      const waitOverdue = context.reorderStage==="call" ? Number(context.answeredAt)-Number(context.respondBy) : 0;
      // A live meal accounts for the food at delivery. Untimed tickets
      // resolve at the grill. Neither alters the cook's execution or XP.
      const foodScore=!timedMeal && task.activity_id==="cook-heat-control"
        ? Math.round(score*Number(context.freshness??100)/100):score;
      const reaction=ticketReaction(foodScore,history,timedMeal?0:Math.max(waitOverdue,at-task.due_at),
        Math.max(cents,Number(context.stakesCents??0)),delivery?.result.mealWaitPenalty);
      // A placement mistake is one specific service loss, even with
      // perfect timing. Keep any larger penalty for another miss on this tray.
      let delta=context.misplacedLoss?Math.min(-Number(context.misplacedLoss),reaction.delta):reaction.delta;
      // A party's experience ends before the crew wipes for the next seating.
      if(task.activity_id==="host-busser-reset-sequence" && !context.guestChallenge)delta=0;
      if(delta>0){
        const praise=this.db.prepare(`SELECT COALESCE(SUM(delta),0) earned FROM review_evidence
          WHERE party_id=? AND dimension=? AND source_task_id IS NOT NULL AND delta>0`).get(task.party_id,dimension)!;
        delta=Math.min(delta,Math.max(0,4-Number(praise.earned)));
      }
      if(cents>0)this.db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.servedOrder',?) WHERE id=?")
        .run(Number(reaction.delta>=0),task.id);
      const fact=[context.misplacedLoss?"Served the wrong guest":activity.label,score+"/100",risky?"risky":"",reaction.misses?reaction.misses+" missed":"",
        delivery?.result.mealWaitPenalty?delivery.result.mealLateSeconds+"s past target":
          reaction.seconds?reaction.seconds+"s late":"",rivalryResolution?"overcame rival request":""].filter(Boolean).join(" · ");
      this.db.prepare("INSERT INTO review_evidence (id, service_shift_id, party_id, dimension, delta, fact, source_task_id, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
        .run(newId("evidence"), task.service_shift_id, task.party_id, dimension, delta, fact, task.id, Date.now());
      this.db.prepare("UPDATE parties SET satisfaction = MAX(0, MIN(100, satisfaction + ?)) WHERE id = ?").run(delta, task.party_id);
      // Reward fulfilling a real preference once. A large catalog alone
      // never changes the grade of a missed, returned or late order.
      if(context.varietyHappiness && task.activity_id==="server-delivery-seat-match" && !context.recook &&
          score>=80 && delta>=0 && !delivery?.result.lampLoss && !delivery?.result.returnedPlates && !delivery?.result.unavailablePlates){
        const bonus=Number(context.varietyHappiness),reason="Enjoyed a custom order";
        const applied=this.db.prepare(`INSERT INTO review_evidence (id,service_shift_id,party_id,dimension,delta,fact,created_at)
          SELECT ?,?,id,'value',?,?,? FROM parties WHERE id=? AND party_kind='npc'
          AND NOT EXISTS(SELECT 1 FROM review_evidence WHERE party_id=? AND fact=?)`)
          .run(newId("evidence"),task.service_shift_id,bonus,reason,at,task.party_id,task.party_id,reason);
        if(applied.changes)this.db.prepare("UPDATE parties SET satisfaction=MIN(100,satisfaction+?) WHERE id=?").run(bonus,task.party_id);
      }
      // A supplemental split check or menu request cannot skip the party's actual meal.
      if(delivery?.replacing.length){
        if(context.includeDrink){
          this.db.prepare("UPDATE drink_orders SET served=1 WHERE party_id=? AND perk='drink-forgiveness'").run(task.party_id);
          this.db.prepare("UPDATE service_tasks SET state='served-with-food',completed_at=? WHERE party_id=? AND state='deferred'").run(at,task.party_id);
        }
        this.remake(task,context,delivery.replacing,delivery.result.mealWaitPenalty);
      }else if (context.reorderStage) this.advanceReorder(task,context);
      else if (!context.guestChallenge) this.advanceParty(task.party_id,task.activity_id,context);
      else if(this.db.prepare("SELECT 1 FROM parties WHERE id=? AND service_phase='last-request'").get(task.party_id))
        this.advanceParty(task.party_id,PARTY_CHAIN[PARTY_CHAIN.length-1]!);
    }
    if (characterId) {
      const baseXp=Math.max(8,Math.round(score/4));
      const xp=baseXp+(rivalryResolution?.bonusXp??0);
      if(!this.rehearsal && !context.practice && jobReview(this.db,task.service_shift_id,characterId,task.id,task.owner_role_id,xp,score,at))
        rewards.promoted=1;
      this.db.prepare("UPDATE role_progress SET xp = xp + ?, tasks_completed = tasks_completed + 1, level = MIN(50, 1 + CAST((xp + ?) / 500 AS INTEGER)) WHERE character_id = ? AND role_id = ?")
        .run(xp, xp, characterId, task.owner_role_id);
      const carBonus=commuteBonus(this.db,task.service_shift_id,characterId,xp,at);
      if(carBonus)rewards.carBonus=carBonus;
      rewards.dutyBonus=task.service_shift_id?dutyBonus(this.db,task.service_shift_id,characterId,task.owner_role_id,baseXp):0;
      const personalXp=xp+carBonus+rewards.dutyBonus+useRestedXp(this.db,characterId,baseXp);
      rewards.personalXp=personalXp;
      this.db.prepare(`UPDATE characters SET
        xp=xp+?,level=MIN(100,1+CAST((xp+?)/1000 AS INTEGER)),cash_cents=cash_cents+? WHERE id=?`)
        .run(personalXp, personalXp, rivalryResolution?.bonusCashCents??0, characterId);
    }
    if (task.incident_id) {
      this.db.prepare("UPDATE incidents SET state = 'resolved', resolved_at = ? WHERE id = ?").run(Date.now(), task.incident_id);
      this.db.prepare("UPDATE restaurants SET sanitation = MIN(100, sanitation + 1) WHERE id = (SELECT restaurant_id FROM service_shifts WHERE id = ?)").run(task.service_shift_id);
    }
    return rewards;
  }

  private dinnerPending(partyId:string){
    return this.db.prepare(`SELECT 1 FROM service_tasks WHERE party_id=? AND state IN ('open','claimed','dining')
      AND json_extract(context_json,'$.dinnerTray') IS NOT NULL LIMIT 1`).get(partyId);
  }

  // Both a dinner request and a voluntary check use the visible half-line.
  // A guest away from their place can't answer for a refill.
  private refillSeat(shift:string,party:string,plan:ReturnType<typeof planVisit>,now:number){
    const glasses=servedDrinks(this.db,shift).get(party);
    if(!glasses)return -1;
    const away=restroomTrip(this.db,shift,now);
    let seat=-1,lowest=0.5;
    for(const [i,glass] of glasses.entries()){
      if(!glass || (away?.partyId===party && away.seat===i))continue;
      if(plan.refillSeats && !plan.refillSeats.includes(i))continue;
      const remaining=(glass.emptyAt-now)/(glass.emptyAt-glass.servedAt);
      if(remaining<=lowest){seat=i;lowest=remaining;}
    }
    return seat;
  }

  // Consume a seat when its ticket opens. The kitchen can carry on in
  // parallel without a second copy of that request firing with the meal.
  private reserveRefill(party:string,plan:ReturnType<typeof planVisit>,seat:number){
    const remaining=plan.refillSeats?.filter(i=>i!==seat)??[];
    this.db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,
      '$.plan.refillSeats',json(?),'$.plan.refillAsked',1,'$.plan.refill',?) WHERE party_id=?`)
      .run(JSON.stringify(remaining),remaining.length?plan.refill:"",party);
  }

  // An in-person check can bring the planned dinner refill forward while
  // the kitchen works. Never reveal the order before the player hears it.
  private checkDrinks(shift:string,party:string,now:number) {
    if(!this.timedService || this.rehearsal)return;
    const ticket=this.db.prepare(`SELECT id,state,activity_id FROM service_tasks WHERE party_id=?
      AND state IN ('claimed','open') AND json_extract(context_json,'$.part')='refill' LIMIT 1`).get(party);
    if(ticket)return ticket.activity_id==="server-seat-order" && ticket.state==="open"?
      {message:"Yes, please. A refill!",taskId:String(ticket.id)}:{message:"A refill is on the way."};
    const order=this.db.prepare(`SELECT json_extract(o.guest_voice,'$.plan') plan
      FROM parties p JOIN party_orders o ON o.party_id=p.id
      WHERE p.id=? AND p.service_shift_id=? AND p.party_kind='npc' AND p.created_at>?
        AND p.service_phase IN ('cook-knife-prep','cook-heat-control','chef-plate-inspection',
          'server-delivery-seat-match','server-two-bite-check','server-dessert-check-read')`)
      .get(party,shift,now-VISIT_LIMIT_MS+300_000);
    if(!order?.plan)return;
    const plan=JSON.parse(String(order.plan)) as ReturnType<typeof planVisit>;
    if(!plan.refill)return;
    const seat=this.refillSeat(shift,party,plan,now);
    if(seat<0)return;
    return transaction(this.db,()=>{
      this.reserveRefill(party,plan,seat);
      const taskId=this.createTask(shift,"server-seat-order",party,null,
        {part:"refill",item:plan.refill,quantity:1,earlyRefill:true,refillSeat:seat},110);
      this.bump(shift);
      return {message:"Seat "+(seat+1)+" would like a refill.",taskId};
    });
  }

  private waitForExtras(party:string){
    return pendingOrder(this.db,party) || this.db.prepare(`SELECT 1 FROM service_tasks WHERE party_id=?
      AND state IN ('open','claimed') AND json_extract(context_json,'$.earlyRefill')=1`).get(party);
  }

  private advanceParty(partyId: string, completedActivityId: string, completed:Record<string,unknown>={}): void {
    const party = this.db.prepare("SELECT * FROM parties WHERE id = ?").get(partyId) as any;
    if (!party || party.departed_at || party.state==="walked-out") return;
    if(completedActivityId===PARTY_CHAIN[0] && !this.rehearsal){
      registerSeating(this.db,party.service_shift_id,partyId);
      hostStand(this.db,party.service_shift_id,this.liveDutySlots(party.service_shift_id));
    }
    if(completed.earlyRefill){
      const carry={part:"refill",quantity:1,earlyRefill:true,refillSeat:completed.refillSeat};
      if(completedActivityId==="server-seat-order"){
        this.createTask(party.service_shift_id,BEVERAGE,partyId,null,{...carry,drinkId:completed.item,deliverGlass:true},115);
      }else if(completedActivityId===BEVERAGE){
        this.createTask(party.service_shift_id,"server-delivery-seat-match",partyId,null,
          {...carry,drinkOnly:true,drinkId:completed.drinkId},115);
      }else if(party.service_phase==="awaiting-delivery")this.advanceParty(partyId,"server-dessert-check-read");
      return;
    }
    if(completedActivityId===BEVERAGE && completed.deliverGlass){
      const next="server-delivery-seat-match";
      this.db.prepare("UPDATE parties SET service_phase=? WHERE id=?").run(next,partyId);
      this.createTask(party.service_shift_id,next,partyId,null,{drinkOnly:true,drinkId:completed.drinkId,
        part:completed.part,after:completed.after,refillSeat:completed.refillSeat,mainServedAt:completed.mainServedAt,quantity:1},115);
      return;
    }
    if(completed.drinkOnly)completedActivityId=BEVERAGE;
    if(completedActivityId==="server-delivery-seat-match"){
      if(!completed.dinnerTray || completed.includeDrink){
        this.db.prepare("UPDATE drink_orders SET served=1 WHERE party_id=? AND perk='drink-forgiveness'").run(partyId);
        this.db.prepare("UPDATE service_tasks SET state='served-with-food',completed_at=? WHERE party_id=? AND state='deferred'").run(Date.now(),partyId);
      }
      // A faster pair cannot start dessert, payment or cleanup on behalf
      // of everyone else. A returned plate keeps its own tray number.
      if(completed.dinnerTray && this.dinnerPending(partyId)){
        if(party.party_kind==="player" && Number(completed.dinnerTray)===1)
          diningHandoff(this.db,partyId,completedActivityId,completed,true);
        return;
      }
    }
    if(completedActivityId===PARTY_CHAIN[0] && !this.rehearsal)seatGuests(this.db,partyId);
    if(party.party_kind==="player"){
      if(completedActivityId===PARTY_CHAIN[0] && String(party.table_label).includes("+"))
        joinRows(this.db,this.registry,partyId,party.service_shift_id);
      if(diningHandoff(this.db,partyId,completedActivityId,completed))return;
    }
    if(completedActivityId==="cook-heat-control" && this.db.prepare(`SELECT 1 FROM service_tasks
        WHERE party_id=? AND activity_id=? AND state IN ('open','claimed') AND json_extract(context_json,'$.plate') IS NOT NULL AND json_extract(context_json,'$.reorderStage') IS NULL
        AND json_extract(context_json,'$.dinnerTray') IS ?`)
        .get(partyId,completedActivityId,Number(completed.dinnerTray)||null))return;
    // An order already in progress on an older save may be at the retired interview step.
    const index = PARTY_CHAIN.indexOf(completedActivityId==="server-menu-interview" ? BEVERAGE : completedActivityId);
    if (index < 0) return;
    if (index + 1 < PARTY_CHAIN.length) {
      const order=this.db.prepare("SELECT * FROM party_orders WHERE party_id=?").get(partyId);
      const plan=order?.guest_voice?JSON.parse(String(order.guest_voice)).plan as ReturnType<typeof planVisit>|undefined:undefined;
      // A refill may finish after dessert. Resume the pending check without
      // asking about dessert again or advancing before the last delivery.
      let visit=plan && party.service_phase!=="awaiting-delivery"
        ?nextCourse(plan,completedActivityId,completed,Date.now()-Number(party.created_at)):undefined;
      if(plan && party.party_kind==="npc" && visit?.next==="server-seat-order" && visit.data.part==="refill" && !visit.data.after){
        const seat=this.refillSeat(party.service_shift_id,partyId,plan,Date.now());
        if(seat<0)visit=undefined;
        else{
          this.reserveRefill(partyId,plan,seat);
          visit.data.refillSeat=seat;
        }
      }
      if(visit){
        if(visit.next==="server-split-payment" && this.waitForExtras(partyId)){
          this.db.prepare("UPDATE parties SET service_phase='awaiting-delivery' WHERE id=?").run(partyId);
          return;
        }
        const context={chainIndex:PARTY_CHAIN.indexOf(visit.next),menuId:order!.menu_id,quantity:Number(order!.quantity),
          ...visit.data};
        this.db.prepare("UPDATE parties SET service_phase=?,state=? WHERE id=?")
          .run(visit.next,visit.next==="server-seat-order"?"ordering":"dining",partyId);
        this.createTask(party.service_shift_id,visit.next,partyId,null,context,visit.next===BEVERAGE?115:undefined);
        return;
      }
      // Only delivery advances a set meal to its next course. Additional
      // orders use their own chain and never unlock the main meal's plates.
      const more=completedActivityId==="server-delivery-seat-match" && Number(completed.course)<Number(completed.courses);
      const next = more?"cook-knife-prep":PARTY_CHAIN[index + 1]!;
      // Keep one conversation open. Cook, plate and run earlier tickets
      // while the server takes the next pair's order at the same table.
      if(completedActivityId==="server-seat-order" && Number(completed.dinnerTray)<Number(completed.dinnerTrays)){
        this.createTask(party.service_shift_id,completedActivityId,partyId,null,{
          chainIndex:index,part:"main",course:completed.course??1,courses:completed.courses??1,
          tomato:false,dinnerTray:Number(completed.dinnerTray)+1,pauseMs:0,
        });
      }
      if(!completed.escort && next==="server-contextual-greeting" && party.party_kind!=="player" && String(party.table_label).includes("+"))
        joinRows(this.db,this.registry,partyId,party.service_shift_id);
      if (next==="server-split-payment" && this.waitForExtras(partyId)) {
        this.db.prepare("UPDATE parties SET service_phase='awaiting-delivery' WHERE id=?").run(partyId);
        return;
      }
      this.db.prepare("UPDATE parties SET service_phase = ?, state = ? WHERE id = ?").run(next, index > 4 ? "dining" : "ordering", partyId);
      const course=more?Number(completed.course)+1:Number(completed.course??1);
      const courses=plan?(plan.starter?2:1):order?.menu_id==="tasting"?2:1;
      // Freeze the remaining table contents at payment. Earlier bussing has
      // already moved those plates into the pit. Never ask the Host to clear them twice.
      const turnover=next==="host-busser-reset-sequence" && this.timedService && !this.rehearsal ? {
        table:String(party.table_label),guests:Number(party.size),
        covers:party.special_guest==="friend"?0:Number(party.unbussed_covers??0),
        piles:party.special_guest==="friend"?[]:finishedPlaces(Number(party.size),Number(party.unbussed_covers)),
        spotless:party.special_guest==="friend"
      }:undefined;
      // New duos fire the tomato first. On the second course serve the
      // other dish, including if this save already served a steak first.
      const tomato=plan?completed.part==="starter" && plan.starter==="tomato":next==="cook-knife-prep"
        ? courses===2 && (!more || !isTomato(order?.menu_id,completed.course,completed.tomato))
        : isTomato(order?.menu_id,course,completed.tomato);
      const dinner=completed.dinnerTray && ["cook-knife-prep","cook-heat-control","chef-plate-inspection","server-delivery-seat-match"].includes(next);
      const menuId=dinner?completed.menuId:tomato?"tasting":order?.menu_id??"house";
      const meal:Record<string,unknown>=next==="cook-knife-prep" && this.timedService && !this.rehearsal
        ? startMeal(menuId,course,Date.now(),tomato)
        : ["cook-heat-control","chef-plate-inspection","server-delivery-seat-match"].includes(next)?carryMeal(completed):{};
      const details={...meal,chainIndex:PARTY_CHAIN.indexOf(next),
        ...(next==="server-two-bite-check"?{mainServedAt:Date.now()}:
          next==="server-dessert-check-read"?{mainServedAt:completed.mainServedAt}:{}),
        menuId,...(dinner?{dinnerTray:completed.dinnerTray,dinnerTrays:completed.dinnerTrays}:{}),
        ...(plan && ["cook-knife-prep","cook-heat-control","chef-plate-inspection","server-delivery-seat-match"].includes(next)
          ?{part:tomato?"starter":"main"}:{}),
        quantity:tomato && plan && !plan.pair?1:Number(dinner || meal.recook?completed.quantity:order?.quantity??1),course,courses,tomato,
        ...(turnover?{turnover}:{})};
      // A high-touch diner asks for another plate once the original course
      // reaches the table. The dining room can exercise this without a PvP visitor.
      if (!this.rehearsal && next==="server-two-bite-check" && order && party.party_kind==="npc"
          && json<string[]>(party.traits_json,[]).includes("high-touch")) {
        // A spontaneous extra plate cannot take the last cut promised to
        // another table. Use the same reservations as a player reorder.
        const remaining=availableMains(this.db,String(activeShift(this.db,party.service_shift_id).restaurant_id),
          party.service_shift_id,this.timedService);
        if(!remaining || (remaining.get(String(details.menuId))??0)>0){
          const call = callDetails(this.db,{...party,service_phase:next},details.menuId,1);
          this.createTask(party.service_shift_id,"server-seat-order",partyId,null,call,110);
        }
      }
      if(next==="cook-knife-prep"){
        const batch=prepForCourse(this.db,party.service_shift_id,details.menuId,course,details.quantity,tomato,tomatoSlices(completed));
        if(batch.prepNeeds.length)this.createTask(party.service_shift_id,next,partyId,null,{...details,...batch});
        else this.advanceParty(partyId,next,{...details,...batch});
      }else if(next==="cook-heat-control"){
        for(let plate=1;plate<=details.quantity;plate++)
          this.createTask(party.service_shift_id,next,partyId,null,{...details,plate,
            ingredientCents:(completed.ingredientCredits as number[]|undefined)?.[plate-1]??0,
            freshness:(completed.ingredientQuality as number[]|undefined)?.[plate-1]??100,
            preparedUsed:completed.preparedUsed,
            orderCents:meal.recook?0:tomato?(plan && !plan.pair?500:0):Math.max(plate===1?0:800,Number(order?.order_cents??0))});
      }else this.createTask(party.service_shift_id, next, partyId, null, details, next===BEVERAGE?115:undefined);
    } else {
      // A supplemental paid request cannot be evaded by rushing the final reset.
      if(this.db.prepare(`SELECT 1 FROM service_tasks WHERE party_id=? AND state IN ('open','claimed')
        AND json_extract(context_json,'$.guestChallenge') IS NOT NULL`).get(partyId)){
        this.db.prepare("UPDATE parties SET service_phase='last-request' WHERE id=?").run(partyId);
        return;
      }
      const departure=this.rehearsal?Date.now():Math.min(Date.now(),party.created_at+VISIT_LIMIT_MS);
      this.db.prepare("UPDATE parties SET service_phase = 'departed', state = 'departed', departed_at = ? WHERE id = ?").run(departure,partyId);
      this.finalizeReview(partyId);
    }
  }

  private finalizeReview(partyId: string): void {
    if (this.db.prepare("SELECT 1 FROM restaurant_reviews WHERE party_id = ?").get(partyId)) return;
    const party = this.db.prepare("SELECT * FROM parties WHERE id = ?").get(partyId) as any;
    if (!party) return;
    if(this.timedService && !this.rehearsal)departureIllness(this.db,party,Date.now());
    const evidence = this.db.prepare("SELECT dimension, SUM(delta) AS delta,MAX(fact=?) AS illness,MAX(fact=?) AS dirty_table FROM review_evidence WHERE party_id = ? GROUP BY dimension").all(illnessComplaint,tableComplaint,partyId) as any[];
    const restaurantId = (this.db.prepare("SELECT restaurant_id FROM service_shifts WHERE id = ?").get(party.service_shift_id) as any).restaurant_id;
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, restaurantId);
    const dimensions = furnitureReviewBaselines(furnitureEffects);
    // A visiting player has no vote. Use only the crew's completed performance
    // for the visit baseline. Venue décor continues to inform ordinary diners.
    if(party.party_kind==="player"){
      const result=this.db.prepare(`SELECT AVG(1.0*score_total/action_count) AS mean FROM service_tasks
        WHERE party_id=? AND state='completed' AND action_count>0 AND activity_id<>'host-busser-reset-sequence'`).get(partyId)!;
      const visit=round(clamp(Number(result.mean??72)/20,1,4.8),2);
      for(const name of Object.keys(dimensions))dimensions[name]=visit;
    }
    assessVisit(this.db,partyId,dimensions,DIMENSION_BY_ROLE);
    const guests=party.party_kind==="npc" && !this.rehearsal ? guestReview(this.db,partyId) : null;
    for (const row of evidence) {
      const baseline = dimensions[row.dimension] ?? 3.6;
      const delta=Number(row.delta)*(row.delta<0 && guests ? guests.sensitivity : 1);
      dimensions[row.dimension] = round(clamp(baseline + delta / 10, 1, 5), 2);
    }
    const kind=guests?party.special_guest:"regular";
    const sick=evidence.some(e=>e.illness);
    const rating=sick?Math.min(1.5,guestRating(kind,dimensions)):guestRating(kind,dimensions);
    const house=this.db.prepare("SELECT rating,region_id FROM restaurants WHERE id=?").get(restaurantId)!;
    const rush=!this.rehearsal && regionalTime(String(house.region_id),party.created_at).rush;
    const after=reputationAfterVisit(kind,Number(house.rating),rating,rush);
    const delta=after-Number(house.rating);
    const strongest = Object.entries(dimensions).sort((a, b) => b[1] - a[1])[0]?.[0] ?? "hospitality";
    const weakest = Object.entries(dimensions).sort((a, b) => a[1] - b[1])[0]?.[0] ?? "service";
    const summary = kind==="friend"?"Friends left the table spotless.":
      kind==="critic"?`Food ${dimensions.food!.toFixed(1)}/5   ·   Rating ${delta>=0?"+":""}${delta.toFixed(2)}`:
      rating >= 4.2 ? `A confident service with standout ${strongest}.` : rating >= 3.2 ? `A solid visit. The team could improve ${weakest}.` : `The team struggled to recover ${weakest} during this visit.`;
    this.db.prepare("INSERT INTO restaurant_reviews (id, restaurant_id, party_id, rating, dimensions_json, summary, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)")
      .run(newId("review"), restaurantId, partyId, rating, JSON.stringify(dimensions),
        (sick?illnessComplaint:evidence.some(e=>e.dirty_table)?tableComplaint+" "+summary:guests?.dirtyChair ? chairComplaint+" "+summary : summary), Date.now());
    if(!this.rehearsal)payServerTip(this.db,partyId);
    if(guests){
      const gained=growFriendNetwork(this.db,restaurantId,partyId,rating);
      if(gained)this.db.prepare("UPDATE restaurant_reviews SET friend_gain_bp=? WHERE party_id=?").run(gained,partyId);
    }
    this.db.prepare("UPDATE restaurants SET rating=? WHERE id=?").run(after,restaurantId);
  }

  private maybeCreateIncident(shiftId: string, partyId: string | null, taskId: string, cause: string, score: number): void {
    const collision = cause === "Dropped tray" || cause === "Spilled drink";
    if (score > 55 || (!collision && partyId && this.db.prepare("SELECT 1 FROM parties WHERE id=? AND special_guest='friend'").get(partyId))) return;
    const shift = activeShift(this.db, shiftId);
    const id = newId("incident");
    const worker=this.db.prepare(`SELECT p.position_x AS x,p.position_y AS y FROM service_tasks t
      JOIN shift_presences p ON p.service_shift_id=t.service_shift_id AND p.character_id=t.claimed_by_character_id WHERE t.id=?`).get(taskId);
    if(!worker)return;
    const x=Number(worker.x),y=Number(worker.y);
    this.db.prepare("INSERT INTO incidents (id, service_shift_id, party_id, incident_type, state, severity, position_x, position_y, cause_json, created_at) VALUES (?, ?, ?, 'spill', 'active', ?, ?, ?, ?, ?)")
      .run(id, shiftId, partyId, score < 30 ? 3 : 2, x, y, JSON.stringify({ taskId, cause, score }), Date.now());
    this.createTask(shiftId,"dishwasher-breakage-containment",null,id,{cleanup:"spills",event:"Spill during service",worldPosition:{x,y}},100);
    this.db.prepare("UPDATE shift_cleanup SET spills=spills+1 WHERE shift_id=?").run(shiftId);
    this.refillCleanup(shiftId);
    this.db.prepare("UPDATE restaurants SET sanitation = MAX(0, sanitation - 2) WHERE id = ?").run(shift.restaurant_id);
  }

  allocateCustomers(region:string,partySize:number,automatic=false){
    return transaction(this.db,()=>{
      const market=this.market(region);
      if(!market.next)return null;
      // In a contested district the draw already favors the other houses.
      // Without an available alternative, some groups skip this outing.
      if(market.next.attraction<1 && !market.places.some(p=>p.eligible && p.attraction===1)
        && Math.random()>=market.next.attraction)return null;
      const size=Math.min(market.remaining,Math.max(1,Math.min(16,Math.floor(partySize))));
      // A room with no suitable table cannot consume the region's covers
      // or prevent a different restaurant from welcoming the same group.
      const prospect=Math.random();
      for(const place of market.places.filter(p=>p.eligible).sort((a,b)=>b.deficit-a.deficit)){
        if(automatic && this.timedService && !this.rehearsal && place.nextWalkInAt>Date.now())continue;
        if(place.estimated){
          if(recordEstimate(this.db,region,place.id,size,market.resetsAt-1))return {restaurant:place.id,party:null,size,estimated:true};
          continue;
        }
        if(this.db.prepare("SELECT 1 FROM opening_line WHERE shift_id=? AND admit_at+10000>?").get(place.shift,Date.now()))continue;
        const party=this.createParty(place.shift,"npc",null,size,prospect);
        if(party)return {restaurant:place.id,party,size};
      }
      return null;
    });
  }

  private createParty(shiftId: string, partyKind: "npc" | "player", guestCharacterId: string | null, size: number, prospect?:number,waitingId?:string): string|null {
    const id = waitingId??newId("party");
    const occasions = ["quick meal", "business dinner", "birthday", "date night", "regular visit"];
    const traits = ["patient", "menu-curious", "time-sensitive", "quiet", "high-touch"];
    const now = Date.now();
    const shift = activeShift(this.db, shiftId);
    if(shift.state==="closing")throw new ApiError(409,"Service has ended.");
    if(shift.service_mode!=="open")return null;
    // Check here as well as in the regional draw so joining as a player,
    // opening parties and manual admissions respect the same host stand.
    const seated=this.db.prepare(`SELECT COUNT(*) n FROM parties p LEFT JOIN party_group_tables g ON g.party_id=p.id
      WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'`).get(shiftId)!;
    const {seatingLimit}=seatingNow(shift,now);
    if(Number(seated.n)>=seatingLimit){
      if(partyKind==="player")throw new ApiError(409,seatingLimit?"No available table at the current seating limit.":"The restaurant is finishing its current tables.");
      return null;
    }
    size=Math.max(1,Math.round(size));
    const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
    const available=freeTables(this.db,shiftId,layout,this.registry.furnitureById);
    const groups=tableGroups(layout,this.registry.furnitureById,available,size,seatingLimit-Number(seated.n));
    const booked=groups[0];
    if(!booked){
      if(partyKind==="player")throw new ApiError(409,"No available table fits your party. Try another restaurant or a smaller group.");
      return null;
    }
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, shift.restaurant_id);
    const house=String(shift.restaurant_id);
    const menu=restaurantMenu(this.db,house);
    const portions=availableMains(this.db,house,shiftId,this.timedService && !this.rehearsal);
    if(portions){
      menu.mains=menu.mains.filter(id=>(portions.get(id)??0)>0);
      if(!menu.mains.length){
        if(partyKind==="player")throw new ApiError(409,"The kitchen has sold out of its mains.");
        return null;
      }
    }
    const auto=!this.rehearsal && partyKind==="npc";
    const market=auto?audience(this.db,house,this.registry):null;
    const banquet=(size>=5 || (size>=2 && market?.npc)) && this.timedService && !this.rehearsal && !!portions;
    // Only a table with multiple diners can request a paired plate.
    // Banquets already reserve one plate per diner on their own trays.
    const canPair=size>1 && menu.bulk;
    const dinnerMenu={...menu,bulk:canPair && !banquet};
    const meal=market?chooseMeal(dinnerMenu,market,prospect):null;
    // A declined menu spends no seats or covers. The same group can visit a rival.
    if(auto && !meal)return null;
    const order=meal??(this.rehearsal || menu.mains.includes("house")
      ? {menuId:"house",orderCents:0,quantity:1}:drawOrder(this.db,house,dinnerMenu));
    if(portions && (portions.get(order.menuId)??0)<2)order.quantity=1;
    const drink=meal?.drinkId??drawDrink(menu.drinks).id;
    const voice=this.timedService && !this.rehearsal?newPreferences(id,tableLabel(booked),menu.sides,canPair,size):null;
    if(voice)voice.board={variations:menu.variations,prices:menu.prices,dressings:menu.dressings};
    if(voice && banquet){
      // Preserve a group's first choice, allowing other enabled mains to
      // fill the remaining seats only within the actual per-person budget.
      const choices=[order.menuId,...menu.mains.filter(m=>m!==order.menuId && (!meal || !market ||
        menuPrice(m,voice.board)+menuPrice(drink,voice.board)<=meal.budget-market.base-meal.price))];
      const trays=dinnerTrays(id,size,choices,portions!,menu.sides,market?.npc);
      if(!trays){
        if(partyKind==="player")throw new ApiError(409,"The kitchen cannot serve that many mains. Try a smaller party.");
        return null;
      }
      voice.trays=trays;
      // Visiting groups use the same main-order step after a paired starter.
      if(!meal)voice.plan=planVisit(id,menu,order.menuId,drink,-1);
    }
    const special=auto && this.timedService
      ? drawSpecialGuest(Number(this.db.prepare("SELECT friend_bonus_bp FROM restaurants WHERE id=?").get(house)!.friend_bonus_bp))
      : "regular";
    const occasion=occasions[Math.floor(Math.random()*occasions.length)]??"regular visit";
    const trait=partyKind==="player"?"visitor":traits[Math.floor(Math.random()*traits.length)]??"quiet";
    if(voice && meal && market){
      const remaining=meal.budget-market.base-meal.price-meal.extra;
      voice.plan=planVisit(id,menu,order.menuId,drink,remaining,{size,occasion,trait});
      planTopping(voice,id,order.menuId,drink,order.quantity,remaining,menuVariety(menu));
    }
    const initialSatisfaction = clamp(initialFurnitureHappiness(furnitureEffects)+impact(property(this.db,shift.restaurant_id)).access,0,100);
    this.db.prepare(`INSERT INTO parties
      (id, service_shift_id, guest_character_id, party_kind, special_guest, size, state, service_phase, table_label, satisfaction, patience, occasion, traits_json, created_at)
      VALUES (?, ?, ?, ?, ?, ?, 'waiting', ?, ?, ?, 100, ?, ?, ?)`)
      .run(id,shiftId,guestCharacterId,partyKind,special,size,PARTY_CHAIN[0]!,tableLabel(booked),initialSatisfaction,occasion,JSON.stringify([trait]),now);
    this.db.prepare("INSERT INTO party_tables(party_id,object_id) VALUES(?,?)").run(id,booked[0]!.tableObjectId);
    if(booked.length>1)reserveGroup(this.db,id,booked);
    if(meal && market)arriveGuests(this.db,id,size,meal.budget-market.base);
    this.db.prepare(`INSERT INTO party_orders(party_id,menu_id,order_cents,quantity,offered_json,bulk,drink_id,offered_drinks_json,price_delta,budget_cents,guest_voice)
      VALUES(?,?,?,?,?,?,?,?,?,?,?)`).run(id,order.menuId,order.orderCents,order.quantity,JSON.stringify(menu.mains),
      Number(canPair),drink,JSON.stringify(menu.drinks),this.rehearsal?0:bands[menu.pricing],meal?.budget??null,voice?JSON.stringify(voice):null);
    this.createTask(shiftId, PARTY_CHAIN[0]!, id, null, {
      chainIndex: 0,
      ...(this.walkToWork && this.timedService && !this.rehearsal && partyKind==="npc"?{escortRequired:true}:{}),
      seating:this.timedService && !this.rehearsal?tableChoices(this.db,house,size,groups.filter(g=>g.length<=booked.length))
        :{guests:size,capacity:booked.reduce((n,t)=>n+t.seats,0),table:tableLabel(booked)},
      arrivalFurnitureHappiness: initialSatisfaction,
      arrivalFurnitureRating: furnitureEffects.restaurantRating,
    }, 90);
    return id;
  }

  private scheduleFilter(shiftId:string,filterId:string){
    this.db.prepare("UPDATE shift_cleanup SET maintenance=maintenance+1 WHERE shift_id=?").run(shiftId);
    this.createTask(shiftId,"dishwasher-preventative-maintenance",null,null,
      {cleanup:"maintenance",event:"Clean dishwasher filter",filterId,damageReport:1},94);
  }

  private washWear(shiftId:string,hp:number,dots:number,at:number){
    if(this.rehearsal || !this.walkToWork)return;
    const wear=dishMachineWear(this.db,shiftId,hp,dots,at,1,this.registry);
    if(wear?.needsService)this.scheduleFilter(shiftId,wear.id);
  }

  private refillCleanup(shiftId:string,fromParty?:string):void {
    const work=workload(this.db,shiftId);
    if(!work)return;
    const tickets=this.db.prepare(`SELECT json_extract(context_json,'$.cleanup') queue,activity_id,json_extract(context_json,'$.canId') canId,
      json_extract(context_json,'$.dishPieces') n,json_extract(context_json,'$.rackPieces') rack
      FROM service_tasks WHERE service_shift_id=? AND owner_role_id='dishwasher' AND state IN ('open','claimed')`).all(shiftId);
    const actions={dishes:"soil-treatment",trash:"scrape-waste",spills:"breakage-containment",maintenance:"preventative-maintenance"};
    const storage=this.walkToWork && this.timedService && !this.rehearsal;
    let free=storage && work.dishes?dishPitCapacity(this.db,shiftId).cleanCapacity-readyDishes(this.db,shiftId):Infinity;
    for(const t of tickets)if(t.queue==="dishes")free-=Number((t.activity_id==="dishwasher-rack-geometry"?t.rack:t.n)??3);
    for(const queue of queues) {
      if(!work[queue])continue;
      const matches=tickets.filter(t=>t.queue===queue);
      if(storage && queue==="trash" && !matches.some(t=>!t.canId)){
        const counts=trashCounts(this.db,shiftId);
        const missing=work.trash-counts.sink-counts.pass-counts.prep;
        if(missing>0)addWaste(this.db,shiftId,missing);
        if(missing<=0 && Object.entries(counts).every(([key,n])=>!n || matches.some(t=>t.canId===key)))continue;
        const layout=getLayout(this.db,this.registry,String(activeShift(this.db,shiftId).restaurant_id),false);
        const cans=trashCans(this.db,shiftId,layout,this.registry);
        for(const can of cans){
          if(!can.count || matches.some(t=>t.canId===can.id))continue;
          this.createTask(shiftId,"dishwasher-scrape-waste",null,null,{cleanup:queue,canId:can.id,
            worldPosition:{x:can.x,y:can.y},bagPoint:{x:can.bagX??can.x,y:can.bagY??can.y},event:"Sort waste"},65);
        }
        if(cans.length)continue;
      }
      const slots=queue==="dishes"?parallelLoads(work.dishes):1;
      // Replace a cleared rack even when the other two scrubbers are busy.
      let rack=matches.some(t=>t.activity_id==="dishwasher-rack-geometry");
      for(let i=matches.length;i<slots;i++){
        if(queue==="dishes" && free<=0)break;
        const activity=queue==="dishes" && i>0 && !rack && work.dishes>work.pans?"rack-geometry":actions[queue];
        if(activity==="rack-geometry")rack=true;
        const reporter=fromParty ? this.db.prepare("SELECT table_label FROM parties WHERE id=?").get(fromParty)?.table_label : undefined;
        const event={dishes:activity==="rack-geometry"?"Wash a rack":"Scrub dishes",trash:"Sort waste",
          spills:"Spill at the pass",maintenance:reporter?"Host reports a clog":"Check the drain"}[queue];
        const pieces:{rackPieces?:number;dishPieces?:number;separateStorage?:boolean}=queue==="dishes"?{rackPieces:Math.min(3,free,Math.max(1,work.dishes-work.pans)),
          dishPieces:Math.min(3,free,Math.max(1,work.dishes)),...(storage?{separateStorage:true}:{})}:{};
        this.createTask(shiftId,"dishwasher-"+activity,null,null,{cleanup:queue,event,reporter,...pieces},queue==="spills"?98:84);
        if(queue==="dishes")free-=Number(activity==="rack-geometry"?pieces.rackPieces:pieces.dishPieces);
      }
    }
  }

  private createTask(shiftId: string, activityId: string, partyId: string | null, incidentId: string | null, context: Record<string, unknown>, priorityOverride?: number): string {
    const activity = this.registry.activityById.get(activityId);
    if (!activity) throw new ApiError(409, `Activity ${activityId} is unavailable.`);
    if ((partyId || context.proactive) && ["cook","chef","server"].includes(activity.roleId)) {
      // A guest keeps the order they placed, even if the chef edits the menu.
      // Independent prep and service tickets use the currently stocked menu.
      const order=partyId ? this.db.prepare("SELECT menu_id,drink_id,order_cents,offered_json,offered_drinks_json,guest_voice FROM party_orders WHERE party_id=?").get(partyId) : null;
      if (context.guestChallenge==="special-request") context.menuId="special";
      if (context.guestChallenge==="tasting-menu") context.menuId="tasting";
      if (order) {
        context.menuId ??= order.menu_id;
        context.drinkId??=order.drink_id;
        if(activity.roleId==="server"){
          context.offeredMains=json(String(order.offered_json),[]);
          context.offeredDrinks=json(String(order.offered_drinks_json),[]);
        }
        // Stakes travel with every kitchen step, but sales are recognized
        // once per plate at the grill and once per drink at the bar.
        if(!context.guestChallenge && ["cook-knife-prep","cook-heat-control","chef-plate-inspection","server-delivery-seat-match"].includes(activityId))
          context.stakesCents??=Number(context.unitCents??order.order_cents);
        if(activityId===BEVERAGE && !context.guestChallenge && !context.spilledFrom)
          context.orderCents=drinkById(context.drinkId).cents;
        if(["cook-heat-control","chef-plate-inspection","server-delivery-seat-match"].includes(activityId))
          context.includeDrink=!context.reorderStage && context.course!==2 && Number(context.dinnerTray??1)===1 && Boolean(this.db.prepare(
            "SELECT 1 FROM drink_orders WHERE party_id=? AND perk='drink-forgiveness' AND served=0").get(partyId));
        // Even a single diner needs someone to bring their drink over.
        if(this.walkToWork && this.timedService && !this.rehearsal && activityId===BEVERAGE &&
           !context.guestChallenge && !context.reorderStage && !context.practice)context.deliverGlass=true;
        applyPreferences(context,activityId,order.guest_voice,partyId);
        if(context.dinnerTray)context.stakesCents=menuPrice(String(context.menuId),context.board as Board);
        if(context.drinkOnly){context.includeDrink=false;context.stakesCents=0;}
        if(activityId==="server-delivery-seat-match" && context.includeDrink && !context.guestChallenge)
          context.orderCents=drinkById(order.drink_id).cents;
        const board=context.board as Board|undefined;
        if(board && !context.reorderStage && !context.recook && !context.guestChallenge){
          const beverage=activityId===BEVERAGE || (activityId==="server-delivery-seat-match" && context.includeDrink);
          const pricedExtra=context.extra && activityId==="server-delivery-seat-match";
          const slot=beverage?context.drinkId:pricedExtra?context.extra:
            activityId==="cook-heat-control"?context.tomato?context.orderCents?"tomato":null:context.menuId:null;
          if(slot){
            const price=menuPrice(String(slot),board),cost=supplementCost(String(slot),board);
            const repeat=activityId==="cook-heat-control" && !context.dinnerTray && Number(context.plate)>1;
            context.orderCents=repeat?Math.max(800,price):price;
            context.menuSupplyCents=repeat?Math.max(640,cost):cost;
            if((context.servingDetails as ServingDetails|undefined)?.slot===slot){
              context.orderCents=Number(context.orderCents)+Number(context.modifierCents??0);
              context.menuSupplyCents=Number(context.menuSupplyCents)+Number(context.modifierCost??0);
            }
            if(beverage)context.stakesCents=context.orderCents;
          }
        }
      } else {
        const restaurant=this.db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shiftId)!;
        const menu=restaurantMenu(this.db,String(restaurant.restaurant_id));
        const slot=Number(context.queueSlot??0);
        context.menuId ??= menu.mains[slot%menu.mains.length];
        context.drinkId=menu.drinks[slot%menu.drinks.length];
        context.offeredMains=menu.mains;
        context.offeredDrinks=menu.drinks;
      }
    }
    let windowMs=TASK_DUE_MS;
    if(partyId){
      // The arrival period affects demand and scoring. Everyone gets the
      // same clock for a given task, regardless of rush or guest personality.
      const party=this.db.prepare(`SELECT p.party_kind,p.size,p.traits_json,p.created_at,r.region_id FROM parties p
        JOIN service_shifts s ON s.id=p.service_shift_id JOIN restaurants r ON r.id=s.restaurant_id
        WHERE p.id=?`).get(partyId);
      if(party && activityId==="server-delivery-seat-match")this.ensureDelivery(partyId,Number(party.size),context);
      if(party && !context.guestChallenge && ["server-two-bite-check","server-dessert-check-read","server-split-payment"].includes(activityId)){
        context.partySize=Number(party.size);
        // When the kitchen runs late, leave room to clear and collect payment.
        // Never start this clock at check-back or extend admission for a refill.
        if(party.party_kind==="npc" && context.mainEatingMs && context.mainServedAt)
          context.mainEatingMs=Math.min(Number(context.mainEatingMs),
            Math.max(0,Number(party.created_at)+VISIT_LIMIT_MS-3*60_000-Number(context.mainServedAt)));
        if(activityId==="server-split-payment")context.checkCents=checkCents(this.db,partyId);
      }
      if(party && !this.rehearsal)context.rush=regionalTime(String(party.region_id),Number(party.created_at)).rush;
      if(party?.party_kind==="npc"){
        context.expectation=json<string[]>(String(party.traits_json),[])[0]??"quiet";
        if(this.walkToWork && this.timedService && !this.rehearsal && !context.practice && !context.guestChallenge &&
            activityId==="server-contextual-greeting" && context.conversation)
          context.drinkReadyAt=Date.now()+randomInt(60_000,120_001);
      }
    }
    if(activityId==="server-contextual-greeting" && context.conversation)windowMs=120_000;
    if(partyId && ((this.walkToWork && this.timedService && !this.rehearsal) ||
      this.db.prepare("SELECT 1 FROM dining_visits WHERE party_id=?").get(partyId)))
      windowMs=visitWindow(activityId,context,windowMs);
    if(activityId==="server-delivery-seat-match")context.trayDirt=trayDirt(this.db,shiftId);
    // Reserve the follow-up on disk. Guests can order more while they eat.
    const delay=context.prebus?Number(context.prebusDelay??0):this.timedService && !this.rehearsal && partyId && !context.practice && !context.guestChallenge &&
      Number.isInteger(context.chainIndex) && PARTY_CHAIN[Number(context.chainIndex)]===activityId
      ? diningPause(activityId,context):0;
    if(delay)context.diningPause=delay;
    if(context.prebus)windowMs=3_600_000;
    // A Busser can get used settings to the pit while the next course is
    // being plated or some of the table is still eating. Main service never waits.
    if(this.timedService && !this.rehearsal && partyId && !context.practice && !context.recook &&
        !context.reorderStage && !context.guestChallenge && !context.extra && !context.tomato){
      const starters=activityId==="chef-plate-inspection" && context.course===2;
      if(starters || activityId==="server-dessert-check-read" && delay>90_000){
        const offer=prebusOffer(this.db,partyId,starters?"starter":"main");
        if(offer)this.createTask(shiftId,PREBUS,null,null,{...offer,prebusDelay:starters?0:delay-90_000},53);
      }
    }
    const id = newId("task");
    if(context.conversation && context.guestVoice && partyId){
      // Longer spoken requests must still leave time to answer each line.
      const ticket={id,party_id:partyId,activity_id:activityId,owner_role_id:"server" as const,phase_index:0};
      const phases=phaseCount(ticket,context);
      let listening=0;
      for(let i=0;i<phases;i++)listening+=talk({...ticket,phase_index:i},context).conversation.readMs;
      windowMs=Math.max(windowMs,listening+phases*6000);
    }
    const now = Date.now();
    const ready=now+delay;
    this.db.prepare(`INSERT INTO service_tasks
      (id, service_shift_id, party_id, incident_id, activity_id, owner_role_id, lane, priority, state, context_json, history_json, created_at, due_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, '[]', ?, ?, ?)`)
      .run(id, shiftId, partyId, incidentId, activity.id, activity.roleId, activity.lane, priorityOverride ?? activity.priority,
        delay?"dining":"open",JSON.stringify(context),ready,context.reorderStage==="call" ? Number(context.respondBy) : (mealDeadline(context)??ready + windowMs),now);
    return id;
  }

  private liveDutySlots(shiftId: string, suppliedEffects?: FurnitureEffectsSummary): any[] {
    const shift = this.db.prepare("SELECT restaurant_id FROM service_shifts WHERE id = ?").get(shiftId) as any;
    if (!shift) return [];
    const effects = suppliedEffects ?? getFurnitureEffects(this.db, this.registry, shift.restaurant_id);
    const now = Date.now();
    const activeParties = Number((this.db.prepare("SELECT COUNT(*) AS count FROM parties WHERE service_shift_id = ? AND departed_at IS NULL AND state<>'walked-out'").get(shiftId) as any)?.count ?? 0);
    const taskRows = this.db.prepare("SELECT owner_role_id AS roleId, state, due_at AS dueAt FROM service_tasks WHERE service_shift_id = ? AND state IN ('open','claimed') AND json_extract(context_json,'$.surface') IS NULL").all(shiftId) as any[];
    const slots = this.db.prepare("SELECT id, role_id AS roleId, slot_index AS slotIndex, label, occupant_character_id AS occupantCharacterId, staffing, handoff_state AS handoffState, workload FROM duty_slots WHERE service_shift_id = ? ORDER BY role_id, slot_index").all(shiftId) as any[];
    const slotsPerRole = new Map<string, number>();
    for (const slot of slots) slotsPerRole.set(slot.roleId, (slotsPerRole.get(slot.roleId) ?? 0) + 1);
    const update = this.db.prepare("UPDATE duty_slots SET workload = ?, updated_at = ? WHERE id = ? AND workload <> ?");
    const workloadByRole = new Map<string, { workload: number; furniturePressure: number }>();
    for (const role of this.registry.content.roles.filter((entry) => entry.kind === "base")) {
      const roleTasks = taskRows.filter((task) => task.roleId === role.id);
      const openTasks = roleTasks.filter((task) => task.state === "open").length;
      const claimedTasks = roleTasks.length - openTasks;
      const overdueTasks = roleTasks.filter((task) => Number(task.dueAt) < now).length;
      const slotCount = Math.max(1, slotsPerRole.get(role.id) ?? 1); // A vacant station still has a queue.
      const furniturePressure = furnitureWorkloadPressure(effects, role.id);
      const queuePressure = (openTasks * 14 + claimedTasks * 9 + overdueTasks * 12) / slotCount;
      const workload = Math.round(clamp(16 + activeParties * 2 + queuePressure + furniturePressure, 0, 100));
      workloadByRole.set(role.id, { workload, furniturePressure });
    }
    const enabled=npcStaffEnabled(this.db,shift.restaurant_id);
    const coworkers=enabled?this.coworkers.roster(shiftId,shift.restaurant_id,slots):[];
    return slots.map((slot) => {
      const current = workloadByRole.get(slot.roleId) ?? { workload: Number(slot.workload) || 0, furniturePressure: 0 };
      if (Number(slot.workload) !== current.workload) update.run(current.workload, now, slot.id, current.workload);
      const person=coworkers.find(c=>c.slot===slot.id);
      return { ...slot,staffing:!enabled && slot.staffing==="npc"?"vacant":slot.staffing,
        npc:person?this.coworkers.display(shiftId,person):null,
        workload: current.workload, furniturePressure: current.furniturePressure };
    });
  }

  private fillRoleQueues(shiftId: string): void {
    const shift = activeShift(this.db, shiftId);
    if(shift.state==="closing" || shift.service_mode!=="open")return;
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, shift.restaurant_id);
    if(!this.rehearsal){
      const brokenCount=furnitureEffects.inventory.brokenCount;
      if(brokenCount && !this.db.prepare("SELECT 1 FROM service_tasks WHERE service_shift_id=? AND json_extract(context_json,'$.damageReport')=1").get(shiftId)){
        this.db.prepare("UPDATE shift_cleanup SET maintenance=maintenance+1 WHERE shift_id=?").run(shiftId);
        this.createTask(shiftId,"dishwasher-preventative-maintenance",null,null,{
          damageReport:1,event:"Equipment fault",cleanup:"maintenance",furnitureWorkload:{brokenCount}
        },85);
      }
      this.refillCleanup(shiftId);
      return;
    }
    for (const role of this.registry.content.roles.filter((entry) => entry.kind === "base")) {
      const count = (this.db.prepare("SELECT COUNT(*) AS count FROM service_tasks WHERE service_shift_id = ? AND owner_role_id = ? AND state IN ('open','claimed')").get(shiftId, role.id) as any).count as number;
      const target = roleQueueTarget(furnitureEffects, role.id);
      const rotation=role.activityIds;
      if (!rotation.length) continue;
      for (let index = count; index < target; index += 1) {
        const activityId = rotation[(index + Math.floor(Date.now() / 10_000)) % rotation.length]!;
        this.createTask(shiftId, activityId, null, null, {
          proactive: true,
          queueSlot: index,
          furnitureWorkload: {
            pressure: furnitureWorkloadPressure(furnitureEffects, role.id),
            cleaningWorkload: furnitureEffects.cleaningWorkload,
            brokenCount: furnitureEffects.inventory.brokenCount,
          },
        });
      }
    }
  }

  // Untouched tasks remain available for humans until the NPC finishes.
  // The mix and the number of plates determine how long the handoff takes.
  private npcWorkMs(task:any):number {
    const ctx=json<Record<string,unknown>>(task.context_json,{});
    const count=phaseCount(task,ctx)-task.phase_index;
    const plates=ctx.quantity===2?2:1;
    switch(challengeKind(task)){
      case "sear":return 3000; // time to pick up the order before firing
      case "pour":return drinkById(ctx.drinkId).mix.slice(task.phase_index)
        .reduce((ms,pour)=>ms+1000+pour.ml*pour.msPerMl,1000);
      case "prep":return 2000+1500*(Array.isArray(ctx.prepNeeds)?ctx.prepNeeds.length:count);
      case "inspect":return 1500+count*plates*1500;
      case "tray":return 1500+count*1000+plates*500;
      case "scrub":return ctx.surface?12_000:4000+6000*count;
      case "rack":return 12_000+3000*count;
      case "trash":return 12_000;
      case "restock":return 15_000;
      case "spill":return 25_000;
      case "maintenance":return 45_000;
      default:return 2000+count*750;
    }
  }

  private simulateNpc(shiftId: string,readyBefore?:number): void {
    const shift = activeShift(this.db, shiftId);
    if(shift.state==="closing" || shift.service_mode!=="open" || !npcStaffEnabled(this.db,String(shift.restaurant_id)))return;
    const now=Date.now();
    // The live tick supplies its input cutoff. Immediate service and
    // explicit single-step simulations retain their original fast-forward.
    const paced=this.timedService && !this.rehearsal && readyBefore!==undefined;
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, shift.restaurant_id);
    // Finish pans already on the stove, even if a second human has just
    // clocked in or the server restarted. Ownership lives on the ticket.
    const slots=this.db.prepare(`SELECT id,role_id roleId,slot_index slotIndex,staffing FROM duty_slots
      WHERE service_shift_id=? ORDER BY role_id,slot_index`).all(shiftId) as any[];
    const team=this.coworkers.roster(shiftId,String(shift.restaurant_id),slots);
    // A staffed NPC restaurant has a permanent line crew. Give each one
    // another pan to tend, shared fairly across every ticket. Hardware and
    // live players still occupy their actual burners.
    const permanentLine=paced && !!this.db.prepare("SELECT is_npc FROM restaurants WHERE id=?").get(shift.restaurant_id)?.is_npc;
    const panLimit=(level:number)=>(level>=3?2:1)+Number(permanentLine);
    const busy=new Map<string,number>();
    const watch=new Map<string,{applianceId:string;turning:boolean;due:number}>();
    let npcPans=0;
    const hot=this.db.prepare(`SELECT * FROM service_tasks WHERE service_shift_id=? AND owner_role_id='cook'
      AND state='claimed' AND claimed_by_character_id IS NULL AND json_extract(context_json,'$.npcPan')=1`)
      .all(shiftId) as any[];
    for(const task of hot){
      const ctx=JSON.parse(task.context_json);
      const step=visualChallenge(task,ctx);
      const chef=team.find(person=>person.slot===ctx.npcSlot);
      const delay=ctx.npcLevel?Math.max(0,4-ctx.npcLevel)*400:0;
      const due=ctx.panAt+Math.ceil(step.target*panScale(step))+delay;
      let returning=false;
      if(paced && this.walkToWork && chef && ctx.burnerObjectId){
        // Heat doesn't pause while prepping. Experienced cooks peel off
        // earlier. An inaccessible pan still heats until the food burns.
        const turning=due-now<=(3+chef.level)*1000;
        if(due<(watch.get(chef.slot)?.due??Infinity))
          watch.set(chef.slot,{applianceId:ctx.burnerObjectId,turning,due});
        returning=!this.paths.at(shiftId,chef.slot,ctx.burnerObjectId)
          && !panFailure(step,ctx.panAt,ctx.panAt,now);
        if(!returning && now>=due && watch.get(chef.slot)?.due===due)watch.delete(chef.slot);
      }
      if(now<due || returning){
        if(chef)busy.set(chef.slot,(busy.get(chef.slot)??0)+1);
        npcPans++;
        continue;
      }
      if(task.phase_index+1<phaseCount(task,ctx)){
        if(chef)busy.set(chef.slot,(busy.get(chef.slot)??0)+1);
        npcPans++;
      }
      this.finishNpcWork(task,shift.restaurant_id,furnitureEffects,ctx.npcLevel??3);
    }
    this.coworkers.watch(shiftId,watch);
    const coverage=new Map(this.db.prepare(`SELECT role_id,COUNT(*) AS n FROM shift_presences
      WHERE service_shift_id=? AND kind='employee' AND left_at IS NULL GROUP BY role_id`).all(shiftId).map(r=>[String(r.role_id),Number(r.n)]));
    let floor:ReturnType<typeof getLayout>|undefined;
    const station=(task:any,context:Record<string,unknown>)=>{
      if(challengeKind(task)==="sear")return freeBurner(this.db,this.registry,shiftId).burnerObjectId;
      if(task.owner_role_id!=="dishwasher" && !context.surface)return;
      floor??=getLayout(this.db,this.registry,shift.restaurant_id,false);
      return workStop(floor,this.registry,challengeKind(task),context,task.phase_index);
    };
    for (const role of this.registry.content.roles.filter((entry) => entry.kind === "base")) {
      const working=coverage.get(role.id)??0;
      const peers=team.filter(person=>person.roleId===role.id);
      if(!peers.length)continue;
      const capacity=peers.reduce((n,person)=>n+panLimit(person.level),0);
      // Let the assigned server approach first. A teammate can still cover
      // an unattended greeting before the two-minute target.
      const stand=paced && role.id==="server"
        ? hostStand(this.db,shiftId,this.liveDutySlots(shiftId,furnitureEffects)):undefined;
      const section=new Map(stand?.tables.map(row=>[row.partyId,
        stand.rotation.find(server=>server.id===row.greeterId)?.id??row.serverId]));
      for(const person of paced?peers:peers.slice(0,1)){
        if(watch.get(person.slot)?.turning && !this.coworkers.working(shiftId,person.slot))continue;
        // Query again after a colleague acts to respect actual stock and capacity.
        let hotLineBlocked:boolean|undefined;
        const current=this.coworkers.working(shiftId,person.slot);
        const relief=paced && this.walkToWork && role.id==="manager";
        const candidates = this.db.prepare(`SELECT * FROM service_tasks WHERE service_shift_id = ?
          AND (owner_role_id = ? OR (?=1 AND (id=? OR updated_at<=?)))
          AND state = 'open' AND created_at<=? AND updated_at<=? AND (?=0 OR json_extract(context_json,'$.reorderStage') IS NOT 'call'
            OR json_extract(context_json,'$.answeredAt')>0 OR created_at<=?)
          ORDER BY priority DESC, due_at LIMIT ?`).all(shiftId,role.id,Number(relief),current??null,now-15_000,
            paced?now:now-(working?15000:0),readyBefore??now,working,now-105000,paced||role.id==="cook"?-1:1) as any[];
        let stock:ReturnType<typeof drawerStock>|undefined;
        const possible=candidates.filter(candidate=>{
          if(relief && candidate.owner_role_id!==role.id)
            return current===candidate.id || needsRelief(candidate,now,coverage.has(candidate.owner_role_id));
          // First refusal applies to new and released work, never a tray
          // that's already moving when a player comes back to the shift.
          if(paced && current!==candidate.id){
            const age=now-Math.max(candidate.created_at,candidate.updated_at);
            if(working && age<15_000)return false;
            const assigned=section.get(candidate.party_id);
            if(assigned && assigned!==npcServerId(person.slot)){
              // Call for help sooner on a hot plate than a fresh order.
              const grace=candidate.activity_id==="server-contextual-greeting"?60_000:
                candidate.activity_id==="server-delivery-seat-match"?10_000:
                assigned.startsWith("npc/")?20_000:35_000;
              if(age<grace)return false;
            }
          }
          if((candidate.activity_id==="dishwasher-clean-inspection" || candidate.activity_id==="host-busser-restroom-entry-standard") &&
             ((paced && now-candidate.created_at<60000) || inUse(this.db,shiftId,JSON.parse(candidate.context_json).surface)))return false;
          if(challengeKind(candidate)!=="sear")return true;
          if((busy.get(person.slot)??0)>=panLimit(person.level))return false;
          hotLineBlocked??=npcPans>=capacity ||
            !kitchenStatus(this.db,this.registry,shiftId,shift.restaurant_id).available;
          if(hotLineBlocked)return false;
          if(candidate.phase_index!==0)return true;
          const context=JSON.parse(candidate.context_json);
          const protein=proteinFor(context.menuId,context.course,context.tomato);
          if(!protein || context.proteinUsed)return true;
          stock??=drawerStock(this.db,String(shift.restaurant_id));
          return stock.some(row=>row.protein===protein && row.portions>0);
        });
        const helper=relief?{...person,level:Math.max(1,person.level-1)}:person;
        // Stay on dirty work through a backlog, then rinse before switching
        // back to service. A cook can still break off to rescue a hot pan.
        const dirtyWork=possible.length && possible.every(t=>t.owner_role_id==="dishwasher" && t.activity_id!=="dishwasher-clean-distribution" || t.activity_id===PREBUS);
        if(paced && (!dirtyWork || current==="wash/"+person.slot) &&
          this.coworkers.washIfNeeded(shiftId,person,now,this.walkToWork?()=>this.paths.at(shiftId,person.slot,"dish-machine"):undefined))continue;
        const task=paced?this.coworkers.plan(shiftId,helper,possible,now,t=>this.npcWorkMs(t),
          this.walkToWork?stop=>this.paths.at(shiftId,person.slot,stop):undefined,station):possible[0];
        if(!task)continue;
        if(paced && challengeKind(task)==="sear"){
          npcPans++;
          transaction(this.db,()=>{
            const context=JSON.parse(task.context_json);
            const place=freeBurner(this.db,this.registry,shiftId);
            if(visualChallenge(task,context).recipe?.portion)takeCut(this.db,shift.restaurant_id,context,undefined,
              {shift:shiftId,worker:npcServerId(person.slot),at:now});
            const table=task.party_id && this.db.prepare("SELECT table_label FROM parties WHERE id=?").get(task.party_id)?.table_label;
            Object.assign(context,place,{npcPan:true,npcSlot:person.slot,npcLevel:person.level,panAt:now,visualStartedAt:now,visual:true,
              panLabel:"Pan "+place.burner+(table?" · "+table:"")});
            this.db.prepare("UPDATE service_tasks SET state='claimed',context_json=?,updated_at=? WHERE id=?")
              .run(JSON.stringify(context),now,task.id);
            if(this.walkToWork && !watch.has(person.slot))
              watch.set(person.slot,{applianceId:place.burnerObjectId,turning:false,due:Infinity});
            this.bump(shiftId);
          });
        }else this.finishNpcWork(task,shift.restaurant_id,furnitureEffects,paced?helper.level:3,person);
      }
    }
  }

  private finishNpcWork(task:any,restaurant:string,furnitureEffects:FurnitureEffectsSummary,level:number,person?:{slot:string;name:string}):void {
    const activity = this.registry.activityById.get(task.activity_id);
    if (!activity) return;
    const shiftId=String(task.service_shift_id),now=Date.now();
    const context = { ...json<Record<string, unknown>>(task.context_json, {}) };
    const rivalry = isRivalryMetadata(context.rivalry) && context.rivalry.status === "active" ? context.rivalry : null;
    const rivalryAction = rivalry ? calculateRivalryActionEffect(rivalry, { controlled: true, offRole: false }) : null;
    const furnitureModifier = furnitureTaskModifier(furnitureEffects, task.owner_role_id);
    context.furnitureSupport = {
      scoreModifier: furnitureModifier,
      roleModifier: furnitureEffects.roleModifiers[task.owner_role_id] ?? 0,
      frontOfHouse: furnitureEffects.serviceModifiers.frontOfHouse,
      kitchenThroughput: furnitureEffects.serviceModifiers.kitchenThroughput,
      foodQuality: furnitureEffects.serviceModifiers.foodQuality,
      sanitation: furnitureEffects.serviceModifiers.sanitation,
    };
    const pressure=kitchenPenalty(this.db,shiftId,task.owner_role_id);
    task.due_at = answerCall(context, now, task.due_at);
    const challenge=visualChallenge(task,context);
    // Simulate an NPC response, not a guaranteed loss for a paid request.
    const missed=!!challenge.timeLimitMs && (3500-level*300+Math.random()*3800)>challenge.timeLimitMs ||
      !!context.npcPan && !!panFailure(challenge,Number(context.panAt),Number(context.panAt),now);
    const greeting=challenge.conversation?.part==="tone";
    if(greeting){
      const matches=Math.random()<Math.min(.85,.25+level*.08);
      chooseTone(context,matches?challenge.target:(challenge.target+1+Math.floor(Math.random()*3))%4);
    }
    const score=clamp(coworkerQuality(level,furnitureModifier,pressure,task.party_id && mealDeadline(context)===undefined?lateness(now-task.due_at,true):0,missed)+Number(context.toneEffect??0),5,100);
    // A worker can hand off a half-finished ticket. Preserve their completed
    // phases when an NPC takes over the remaining work.
    const count=phaseCount(task,context);
    const waitingForDrinks=greeting && now<Number(context.drinkReadyAt);
    const end=context.npcPan || waitingForDrinks?task.phase_index+1:count;
    const remaining = Array.from({length:end-task.phase_index},(_,i)=>
      activity.phases[Math.min(task.phase_index+i,activity.phases.length-1)]!).map((phase) => ({
      phaseId: phase.id,
      action: phase.actions[0],
      score,
      npc: true, npcLevel:level,
      ...(person && task.activity_id==="server-contextual-greeting"?{npcId:npcServerId(person.slot),npcName:person.name}:{}),
      pressure,
      controlled: true,
      furnitureModifier,
      at: now,
      rivalry: rivalryAction ? {
        challengeId: rivalry?.challengeId,
        dimension: rivalry?.dimension,
        intensity: rivalry?.intensity,
        pressure: rivalryAction.pressure,
        mitigation: rivalryAction.mitigation,
        scorePenalty: rivalryAction.scorePenalty,
        mitigated: true,
      } : null,
    }));
    const history = json<any[]>(task.history_json, []).concat(remaining);
    if(missed && remaining.length)history[history.length-1].visual={success:false};
    const total = task.score_total + score * remaining.length;
    if(end<count && !waitingForDrinks){
      // Basting and stirring continue on this same burner, using the
      // original portion. Save each step so a restart cannot reset heat.
      context.panAt=context.visualStartedAt=now;
      this.db.prepare(`UPDATE service_tasks SET phase_index=?,score_total=?,action_count=?,context_json=?,
        history_json=?,updated_at=? WHERE id=?`)
        .run(end,total,history.length,JSON.stringify(context),JSON.stringify(history),now,task.id);
      this.bump(shiftId);
      return;
    }
    if (rivalry) {
      const resolution = resolveRivalryOutcome(rivalry, {
        scores: history.map((entry) => entry.score),
        controlledActions: history.filter(entry => entry.controlled).length,
        totalActions: history.length,
      });
      context.rivalry = {
        ...rivalry,
        status: resolution.overcome ? "overcome" : "pressure-landed",
        resolution: { ...resolution, resolvedAt: now },
      } satisfies RivalryMetadata;
    }
    transaction(this.db,()=>{
      if(greeting)saveTone(this.db,task.party_id,context);
      if(person && task.activity_id==="server-contextual-greeting" && task.phase_index===0 && task.party_id && !context.guestChallenge && !context.practice)
        recordGreeting(this.db,task.party_id,npcServerId(person.slot),person.name);
      if(waitingForDrinks){
        if(person)tableContact(this.db,task.service_shift_id,task.party_id,npcServerId(person.slot),now);
        this.pauseForMenus(task,context,now,total,history);
        this.bump(shiftId);
        return;
      }
      const handler=this.timedService && !this.rehearsal && (person || context.npcSlot)
        ?npcServerId(person?.slot??String(context.npcSlot)):null;
      if(handler){
        tableWork(this.db,task,context,handler,now,true);
        hygieneStep(this.db,task,context,handler,now,true);
      }
      if(context.cleanup==="dishes" && context.separateStorage){
        context.washPieces=washLoad(this.db,shiftId,task.id,challengeKind(task)==="rack",context,now,true);
        for(let phase_index=task.phase_index;phase_index<count;phase_index++){
          const board=visualChallenge({...task,phase_index},context);
          if(board.stains){
            const power=board.stains.power+level*8;
            const hp=board.stains.hp.reduce((sum,h)=>sum+Math.min(65,Math.max(0,h-power)),0);
            this.washWear(shiftId,hp,board.sequence.length,now);
          }
        }
      }
      if(context.npcPan){
        for(const key of ["npcPan","npcSlot","npcLevel","visual","visualStartedAt","panAt","panLabel","burner","burnerObjectId","burnerPosition"])
          delete context[key];
      }else if(challenge.recipe?.portion)takeCut(this.db,restaurant,context,undefined,handler?{shift:shiftId,worker:handler,at:now}:undefined);
      this.db.prepare("UPDATE service_tasks SET state = 'completed', phase_index = ?, score_total = ?, action_count = ?, context_json = ?, history_json = ?, updated_at = ?, completed_at = ? WHERE id = ?")
        .run(Math.max(0, count - 1), total, history.length, JSON.stringify(context), JSON.stringify(history), now, now, task.id);
      this.finishTask({ ...task, context_json: JSON.stringify(context), history_json: JSON.stringify(history) }, activity, null, Math.round(total / history.length), false,now,handler);
      this.bump(shiftId);
    });
  }

  // Accumulate accepted steps, not input packets or time spent pushing against walls.
  private strides=new Map<string,number>();
  private applyMovement(deltaSeconds: number): void {
    this.rounds.tick(deltaSeconds);
    const now = Date.now();
    for (const [key, intent] of this.moveIntents) {
      if (now - intent.at > 500) { this.moveIntents.delete(key); continue; }
      const row = this.db.prepare(`SELECT p.*, r.build_width, r.build_height, s.restaurant_id, s.service_mode, s.state
        FROM shift_presences p JOIN service_shifts s ON s.id = p.service_shift_id JOIN restaurants r ON r.id = s.restaurant_id
        WHERE p.service_shift_id = ? AND p.character_id = ? AND p.left_at IS NULL`).get(intent.shiftId, intent.characterId) as any;
      if (!row) { this.moveIntents.delete(key); continue; }
      // A 1.08 m stride at roughly 111 steps/min on a 0.5 m grid.
      const speed = this.registry.walkCellsPerSecond;
      const nextX = Math.max(0.35, Math.min(row.build_width - 0.35, row.position_x + intent.x * speed * deltaSeconds));
      const nextY = Math.max(0.35, Math.min(row.build_height - 0.35, row.position_y + intent.y * speed * deltaSeconds));
      const distance = Math.hypot(nextX - row.position_x, nextY - row.position_y);
      const steps = Math.max(1, Math.ceil(distance / 0.2));
      let acceptedX = Number(row.position_x);
      let acceptedY = Number(row.position_y);
      for (let step = 1; step <= steps; step += 1) {
        const candidateX = Number(row.position_x) + (nextX - Number(row.position_x)) * step / steps;
        const candidateY = Number(row.position_y) + (nextY - Number(row.position_y)) * step / steps;
        if (!this.canTraverse(row.restaurant_id, acceptedX, acceptedY, candidateX, candidateY)) break;
        acceptedX = candidateX;
        acceptedY = candidateY;
      }
      if (acceptedX !== Number(row.position_x) || acceptedY !== Number(row.position_y)) {
        if(this.timedService && !this.rehearsal && row.service_mode==="open" && row.state==="open"){
          const cells=(this.strides.get(intent.shiftId)??0)+Math.hypot(acceptedX-row.position_x,acceptedY-row.position_y);
          if(cells>=32)useStation(this.db,row.restaurant_id,"floor",this.offerWipe(intent.shiftId),Math.floor(cells/32));
          this.strides.set(intent.shiftId,cells%32);
        }
        this.db.prepare("UPDATE shift_presences SET position_x = ?, position_y = ?, direction_x = ?, direction_y = ?, last_seen_at = ? WHERE service_shift_id = ? AND character_id = ?")
          .run(acceptedX, acceptedY, intent.x, intent.y, now, intent.shiftId, intent.characterId);
      }
    }
  }

  private canTraverse(restaurantId: string, fromX: number, fromY: number, toX: number, toY: number): boolean {
    if (this.collides(restaurantId, toX, toY)) return false;
    const fromCell = { x: Math.floor(fromX), y: Math.floor(fromY) };
    const toCell = { x: Math.floor(toX), y: Math.floor(toY) };
    const walkable = this.db.prepare("SELECT walkable FROM floor_cells WHERE restaurant_id = ? AND grid_x = ? AND grid_y = ?")
      .get(restaurantId, toCell.x, toCell.y) as any;
    if (!walkable || Number(walkable.walkable) !== 1) return false;
    if (toCell.x > fromCell.x && this.blockingWallBetween(restaurantId, fromCell.x, fromCell.y, "east", toCell.x, toCell.y, "west")) return false;
    if (toCell.x < fromCell.x && this.blockingWallBetween(restaurantId, fromCell.x, fromCell.y, "west", toCell.x, toCell.y, "east")) return false;
    if (toCell.y > fromCell.y && this.blockingWallBetween(restaurantId, fromCell.x, fromCell.y, "south", toCell.x, toCell.y, "north")) return false;
    if (toCell.y < fromCell.y && this.blockingWallBetween(restaurantId, fromCell.x, fromCell.y, "north", toCell.x, toCell.y, "south")) return false;
    return true;
  }

  private blockingWallBetween(restaurantId: string, ax: number, ay: number, edgeA: string, bx: number, by: number, edgeB: string): boolean {
    const blocks = (x: number, y: number, edge: string): boolean => {
      const wall = this.db.prepare("SELECT opening_type FROM wall_edges WHERE restaurant_id = ? AND grid_x = ? AND grid_y = ? AND edge = ?")
        .get(restaurantId, x, y, edge) as any;
      return Boolean(wall && !["door", "service-door", "arch"].includes(String(wall.opening_type)));
    };
    return blocks(ax, ay, edgeA) || blocks(bx, by, edgeB);
  }

  private findSafeSpawn(restaurantId: string, characterId: string): { x: number; y: number } {
    ensureLayout(this.db, this.registry, restaurantId);
    const openings = this.db.prepare(`SELECT grid_x AS x, grid_y AS y
      FROM wall_edges
      WHERE restaurant_id = ? AND opening_type IN ('door', 'service-door', 'arch')
      ORDER BY CASE opening_type WHEN 'door' THEN 0 WHEN 'service-door' THEN 1 ELSE 2 END, grid_y, grid_x`)
      .all(restaurantId) as any[];
    const preferred = openings.length
      ? openings.map((opening) => ({ x: Number(opening.x) + 0.5, y: Number(opening.y) + 0.5 }))
      : [{ x: 0.5, y: 0.5 }];
    const occupied = this.db.prepare(`SELECT p.position_x AS x, p.position_y AS y
      FROM shift_presences p JOIN service_shifts s ON s.id = p.service_shift_id
      WHERE s.restaurant_id = ? AND p.character_id <> ? AND p.left_at IS NULL`)
      .all(restaurantId, characterId) as any[];
    const candidates = this.db.prepare(`SELECT grid_x AS x, grid_y AS y
      FROM floor_cells WHERE restaurant_id = ? AND walkable = 1`).all(restaurantId) as any[];
    candidates.sort((left, right) => {
      const distance = (candidate: any): number => Math.min(...preferred.map((target) => (
        Math.abs(Number(candidate.x) + 0.5 - target.x) + Math.abs(Number(candidate.y) + 0.5 - target.y)
      )));
      return distance(left) - distance(right) || Number(left.y) - Number(right.y) || Number(left.x) - Number(right.x);
    });
    for (const candidate of candidates) {
      const x = Number(candidate.x) + 0.5;
      const y = Number(candidate.y) + 0.5;
      if (this.collides(restaurantId, x, y)) continue;
      if (occupied.some((other) => Math.hypot(x - Number(other.x), y - Number(other.y)) < 0.8)) continue;
      return { x, y };
    }
    throw new ApiError(409, "This restaurant has no safe, walkable entry point. Move furniture away from a door before opening the shift.");
  }

  private collides(restaurantId: string, x: number, y: number): boolean {
    const objects = this.db.prepare(`SELECT o.definition_id,o.rotation,COALESCE(t.x,o.grid_x) AS grid_x,COALESCE(t.y,o.grid_y) AS grid_y
      FROM object_instances o LEFT JOIN active_table_slides t ON t.object_id=o.id WHERE o.restaurant_id=?`).all(restaurantId) as any[];
    for (const object of objects) {
      const definition = this.registry.furnitureById.get(object.definition_id);
      if (!definition) continue;
      const width = object.rotation === 90 || object.rotation === 270 ? definition.height : definition.width;
      const height = object.rotation === 90 || object.rotation === 270 ? definition.width : definition.height;
      if (x > object.grid_x - 0.2 && x < object.grid_x + width + 0.2 && y > object.grid_y - 0.2 && y < object.grid_y + height + 0.2) return true;
    }
    return false;
  }

  private tick(): void {
    const now = Date.now();
    if(this.clockedTicks)this.emit("input-tick",now);
    this.checkStores(now);
    this.expireVisits(now);
    // The next batch can still contain a click within the 150 ms grace
    // period. Don't settle a shift that ended inside that partial second.
    const settledThrough=this.clockedTicks ? Math.floor((now-INPUT_GRACE)/INPUT_INTERVAL)*INPUT_INTERVAL : now;
    this.updateCalendar(settledThrough);
    const delta = Math.min(1.25, Math.max(0, (now - this.lastTick) / 1000));
    this.lastTick = now;
    this.simulationAccumulator += delta;
    this.snapshotAccumulator += delta;
    this.spawnAccumulator += delta;
    this.ecologyAccumulator += delta;
    for (const shiftId of this.cookingShifts) this.expirePans(shiftId,now);
    this.applyMovement(delta);
    const expired = this.db.prepare("SELECT id FROM service_shifts WHERE state IN ('crew-call','open','closing') AND closes_at <= ?").all(settledThrough) as any[];
    for (const row of expired) this.advanceClosing(row.id,now);
    if(this.estimateRivals)this.retireEmptyNpcShifts(now);
    this.advancePrep(now);
    const shifts = this.db.prepare("SELECT id, restaurant_id,state,service_mode,opened_at,closes_at FROM service_shifts WHERE state IN ('crew-call','open','closing')").all() as any[];
    // Carry the full service window through a late tick or host restart.
    for(const row of shifts){
      if(row.closes_at<=now || row.state!=="open" || row.service_mode!=="open")continue;
      if(this.db.prepare(`UPDATE service_tasks SET state='open',due_at=?+(due_at-created_at),created_at=?,updated_at=?
        WHERE service_shift_id=? AND state='dining' AND created_at<=?`).run(now,now,now,row.id,now).changes)this.bump(row.id);
    }
    if (this.simulationAccumulator >= .99) {
      this.simulationAccumulator = Math.max(0,this.simulationAccumulator-1);
      // An HTTP join without a live socket must not monopolize a duty slot.
      for (const p of this.db.prepare(`SELECT p.* FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
        WHERE p.left_at IS NULL AND s.closes_at>? AND p.last_seen_at<=?`).all(now,now-90000))
        transaction(this.db,()=>this.releasePresence(p,Number(p.last_seen_at)+90000));
      for (const row of shifts) {
        if(row.closes_at<=now || row.state==="closing" || row.service_mode!=="open")continue;
        if(row.state==="open" && this.timedService && !this.rehearsal &&
           restroomTick(this.db,row.id,row.restaurant_id,now,
             ()=>restroomAccessible(getLayout(this.db,this.registry,row.restaurant_id,false),this.registry.furnitureById),
             this.offerWipe(row.id),party=>this.refillCleanup(row.id,party)))this.bump(row.id);
        if(row.state==="open" && this.timedService && !this.rehearsal && inspectionTick(this.db,row,now)){
          this.balances.delete(row.id);
          this.bump(row.id);
        }
        // Give the crew one input interval before NPCs take new or returned work.
        this.simulateNpc(row.id,now-1000);
        this.db.prepare("UPDATE parties SET patience = MAX(0, patience - 0.5) WHERE service_shift_id = ? AND departed_at IS NULL AND EXISTS (SELECT 1 FROM service_tasks t WHERE t.party_id = parties.id AND t.state IN ('open','claimed') AND t.due_at < ?)").run(row.id, now);
        this.db.prepare("UPDATE duty_slots SET handoff_state = 'steady', updated_at = ? WHERE service_shift_id = ? AND handoff_state IN ('joining','leaving') AND updated_at < ?").run(now, row.id, now - 3000);
      }
    }
    if (this.spawnAccumulator >= 8) {
      this.spawnAccumulator = 0;
      for (const row of shifts) if(row.closes_at>now && row.state!=="closing" && row.service_mode==="open")this.fillRoleQueues(row.id);
    }
    // One regional draw per pulse, never one per restaurant. A late tick
    // skips missed pulses instead of backfilling a burst of new tables.
    const pulse=Math.floor(now/6000);
    if(pulse>this.arrivalPulse){
      this.arrivalPulse=pulse;
      const regions=this.db.prepare(`SELECT DISTINCT r.region_id AS id FROM service_shifts s
        JOIN restaurants r ON r.id=s.restaurant_id WHERE s.state='open'`).all();
      for(const region of regions){
        const id=String(region.id);
        if(pulse*6%regionalTime(id,now).arrivalSeconds===0){
          const roll=Math.random();
          this.allocateCustomers(id,roll<.94?1+Math.floor(roll*5/.94):Math.min(16,6+Math.floor((roll-.94)*11/.06)),true);
        }
      }
    }
    if (this.clockedTicks || this.snapshotAccumulator >= 1 / this.snapshotRate - .01) {
      this.snapshotAccumulator = Math.max(0,this.snapshotAccumulator-1/this.snapshotRate);
      for (const row of shifts) this.emitSnapshot(row.id);
    }
    if (!this.rehearsal && this.ecologyAccumulator >= 60) {
      this.ecologyAccumulator = 0;
      this.runNpcEcology();
    }
  }

  // Admission fixes the deadline through every course, reorder, reconnect and server restart.
  private expireVisits(now:number,onlyShift?:string,leaving?:string) {
    if(this.rehearsal)return;
    const due=this.db.prepare(`SELECT p.*,s.restaurant_id,t.object_id FROM service_shifts s
      JOIN parties p ON p.service_shift_id=s.id LEFT JOIN party_tables t ON t.party_id=p.id
      WHERE s.state='open' AND s.service_mode='open' AND p.departed_at IS NULL AND p.state<>'walked-out'
        AND ${leaving?"p.id=?":"p.created_at<=? AND p.created_at+?<=s.closes_at"} ${onlyShift===undefined?"":"AND s.id=?"}
      ORDER BY p.created_at,p.rowid`).all(...(leaving?[leaving]:[now-VISIT_LIMIT_MS,VISIT_LIMIT_MS]),...(onlyShift===undefined?[]:[onlyShift]));
    if(!due.length)return;
    transaction(this.db,()=>{
      for(const p of due){
        const id=String(p.id),shift=String(p.service_shift_id),at=leaving?now:Number(p.created_at)+VISIT_LIMIT_MS;
        // A completed check keeps its ordinary review without a free reset.
        // The ledger counts departed_at as a sale. Walkouts leave it null.
        const paid=this.db.prepare(`SELECT 1 FROM service_tasks WHERE party_id=? AND activity_id='server-split-payment'
          AND state='completed' AND json_extract(context_json,'$.guestChallenge') IS NULL`).get(id);
        const left=paid?"departed":"walked-out";
        this.db.prepare("UPDATE parties SET state=?,service_phase=?,departed_at=? WHERE id=?")
          .run(left,left,paid?at:null,id);
        const hot=this.db.prepare(`SELECT id,claimed_by_character_id AS worker FROM service_tasks
          WHERE party_id=? AND state='claimed' AND json_extract(context_json,'$.panAt') IS NOT NULL`).all(id);
        this.db.prepare(`UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=?,
          context_json=json_remove(context_json,'$.panAt','$.panAttended','$.panRotation','$.burner','$.burnerObjectId',
            '$.burnerPosition','$.panLabel','$.npcPan','$.npcSlot','$.npcLevel')
          WHERE party_id=? AND state IN ('open','claimed','dining','deferred')`).run(at,id);
        for(const pan of hot){
          if(pan.worker)this.rounds.panFinished(shift,String(pan.worker),String(pan.id));
          if(p.special_guest!=="friend")finishWork(this.db,shift,"cook-heat-control",null,0,undefined,1,String(pan.id),at);
        }
        const cleared=busTable(this.db,shift,id);
        if(cleared || hot.length)this.refillCleanup(shift,id);
        // Waiting parties never used their chairs. The last request follows an actual reset.
        if(this.timedService && p.object_id && p.special_guest!=="friend" && p.state!=="waiting" && p.service_phase!=="last-request")
          turnTables(this.db,id,String(p.restaurant_id),{tableObjectId:String(p.object_id),seats:Number(p.size),label:String(p.table_label)},this.offerWipe(shift),
            cleared || paid || this.db.prepare("SELECT 1 FROM service_tasks WHERE party_id=? AND activity_id='server-delivery-seat-match' AND state='completed'").get(id)?"missed":"unused");
        if(paid)this.finalizeReview(id);
        if(p.guest_character_id){
          closeVisit(this.db,id);
          const guest=this.db.prepare(`SELECT * FROM shift_presences WHERE service_shift_id=? AND character_id=?
            AND kind='guest' AND left_at IS NULL`).get(shift,p.guest_character_id);
          if(guest){
            this.releasePresence(guest,at);
            this.moveIntents.delete(shift+":"+p.guest_character_id);
          }
        }
        this.balances.delete(shift);
        this.bump(shift);
      }
    });
  }

  private advanceClosing(shiftId:string,now=Date.now()):boolean {
    const shift=this.db.prepare(`SELECT s.*,r.is_npc FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
      WHERE s.id=? AND s.state<>'closed' AND s.closes_at<=?`).get(shiftId,now) as any;
    if(!shift)return false;
    this.expireVisits(now,shiftId);
    this.managerCalls.delete(shiftId);
    // Only authenticated activity renews a presence. While closing, the cutoff
    // is absolute even if the server ticks late or a connection silently dies.
    if(now>=shift.closes_at+90000) {
      for(const p of this.db.prepare(`SELECT * FROM shift_presences WHERE service_shift_id=? AND left_at IS NULL
        AND last_seen_at<=?`).all(shiftId,now-90000))
        transaction(this.db,()=>this.releasePresence(p,Math.max(shift.closes_at,Number(p.last_seen_at))+90000));
    }
    if(!this.rehearsal && shift.state!=="closing")transaction(this.db,()=>{
      // Do not turn a paid check into a walkout because the Host was still
      // clearing the table. No reset reward is earned for unfinished work.
      // Extra requests still block departure through the ordinary finalizer.
      const paid=this.db.prepare(`SELECT p.id,p.size,p.special_guest,p.table_label,t.object_id
        FROM parties p LEFT JOIN party_tables t ON t.party_id=p.id
        WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
          AND p.service_phase='host-busser-reset-sequence'
          AND EXISTS(SELECT 1 FROM service_tasks s WHERE s.party_id=p.id
            AND s.activity_id='server-split-payment' AND s.state='completed'
            AND json_extract(s.context_json,'$.guestChallenge') IS NULL)
        ORDER BY p.rowid`).all(shiftId);
      for(const p of paid){
        if(this.timedService && p.object_id && p.special_guest!=="friend")
          turnTables(this.db,String(p.id),shift.restaurant_id,{tableObjectId:String(p.object_id),seats:Number(p.size),label:String(p.table_label)},()=>{},"missed");
        this.advanceParty(String(p.id),"host-busser-reset-sequence");
      }
      // Include the last uncollected dishes in the relief quote even if
      // the final worker left. The fast-close path also needs walkouts.
      busTable(this.db,shiftId);
      for(const worker of new Set(carriedDishes(this.db,shiftId).map(t=>t.workerId)))dropDishes(this.db,shiftId,worker);
      this.db.prepare("UPDATE parties SET state='walked-out' WHERE service_shift_id=? AND departed_at IS NULL").run(shiftId);
    });
    const {snapshot,fallbackAt}=cleanupState(this.db,shift,now);
    if(this.rehearsal || shift.service_mode==="training" || !workload(this.db,shiftId) ||
      (shift.is_npc && !shift.manual_close && !snapshot.workers && shift.state!=="closing")) {
      this.closeShift(shiftId,shift.closes_at);
      return true;
    }
    if(shift.state!=="closing") {
      transaction(this.db,()=>{
        this.db.prepare("UPDATE service_shifts SET state='closing',version=version+1 WHERE id=?").run(shiftId);
        // Unfinished tables leave without generating a paid cover. Only the
        // real outstanding work remains available for the closing crew.
        this.db.prepare(`UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=?,
          context_json=json_remove(context_json,'$.panAt','$.panAttended','$.panRotation','$.burner','$.burnerObjectId','$.burnerPosition','$.panLabel')
          WHERE service_shift_id=? AND state IN ('open','claimed','dining') AND json_extract(context_json,'$.cleanup') IS NULL
            AND json_extract(context_json,'$.surface') IS NULL`)
          .run(shift.closes_at,shiftId);
        this.refillCleanup(shiftId);
      });
    }
    if(snapshot.workers || now<fallbackAt)return false;
    this.closeShift(shiftId,fallbackAt);
    return true;
  }

  private closeShift(shiftId: string,now=Date.now()): void {
    this.expireVisits(now,shiftId);
    const closed = transaction(this.db, () => {
      const shift = this.db.prepare("SELECT * FROM service_shifts WHERE id = ?").get(shiftId) as any;
      if (!shift || shift.state === "closed") return false;
      closeVisits(this.db,shiftId);
      // Training and forced closures can still have employees on the clock.
      // End the intervals before calculating settlement or rolling hourly loot.
      for(const worker of this.db.prepare(`SELECT * FROM shift_presences WHERE service_shift_id=?
        AND kind='employee' AND left_at IS NULL`).all(shiftId))clockOut(this.db,worker,now);
      this.db.prepare("UPDATE shift_presences SET left_at=? WHERE service_shift_id=? AND kind='employee' AND left_at IS NULL")
        .run(now,shiftId);
      // Empty guest previews and abandoned bot-only prep owe no full shift fee.
      const emptyPreview=now<shift.closes_at && this.db.prepare(`SELECT 1 FROM restaurants WHERE id=? AND is_npc=1
        AND NOT EXISTS(SELECT 1 FROM parties WHERE service_shift_id=? AND departed_at IS NOT NULL)`)
        .get(shift.restaurant_id,shiftId);
      const neverEntered=shift.manual_close && !this.db.prepare("SELECT 1 FROM shift_presences WHERE service_shift_id=? AND kind='employee'").get(shiftId);
      const owesWages=emptyPreview &&
        this.db.prepare("SELECT 1 FROM shift_work WHERE shift_id=? AND wage_cents>0").get(shiftId);
      if((!emptyPreview || owesWages) && !neverEntered)this.settleShift(shiftId,now);
      settleOpponent(this.db,shiftId);
      rollShiftLoot(this.db,this.registry,shiftId,undefined,now);
      this.db.prepare("UPDATE shift_cleanup SET dishes=0,pans=0,trash=0,spills=0,maintenance=0 WHERE shift_id=?").run(shiftId);
      this.db.prepare("DELETE FROM shift_dishware WHERE shift_id=?").run(shiftId);
      this.db.prepare("DELETE FROM shift_trash_cans WHERE shift_id=?").run(shiftId);
      this.db.prepare(`UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=?,
        context_json=json_remove(context_json,'$.panAt','$.panAttended','$.panRotation','$.burner','$.burnerObjectId','$.burnerPosition','$.panLabel')
        WHERE service_shift_id=? AND state IN ('open','claimed','dining')`).run(now,shiftId);
      this.db.prepare("UPDATE service_shifts SET state = 'closed', closed_at = ?, version = version + 1 WHERE id = ?").run(now, shiftId);
      this.db.prepare("UPDATE shift_presences SET left_at = COALESCE(left_at, ?), last_seen_at = ? WHERE service_shift_id = ?").run(now, now, shiftId);
      this.db.prepare("UPDATE duty_slots SET occupant_character_id = NULL, staffing = 'npc', handoff_state = 'steady', updated_at = ? WHERE service_shift_id = ?").run(now, shiftId);
      return true;
    });
    if (!closed) return;
    this.strides.delete(shiftId);
    this.cookingShifts.delete(shiftId);
    this.managerCalls.delete(shiftId);
    this.balances.delete(shiftId);
    this.rounds.close(shiftId);
    this.motion.close(shiftId);
    this.paths.clear(shiftId);
    this.coworkers.close(shiftId);
    for (const key of this.atGrill) if(key.startsWith(shiftId+":"))this.atGrill.delete(key);
    for (const key of this.bufferedCooks) if(key.startsWith(shiftId+":"))this.bufferedCooks.delete(key);
    for (const key of this.moveIntents.keys()) {
      if (key.startsWith(`${shiftId}:`)) this.moveIntents.delete(key);
    }
    this.emit("shift-closed", shiftId);
  }

  private settlementPreview(shiftId:string,now=Date.now()) {
    const shift = this.db.prepare(`SELECT s.*, r.region_id, r.is_npc, r.owner_character_id, r.rating, r.treasury_cents,
      rg.demand, rg.cost_index, rg.resources_json, address.cell
      FROM service_shifts s JOIN restaurants r ON r.id = s.restaurant_id JOIN regions rg ON rg.id = r.region_id
      LEFT JOIN district_sites address ON address.restaurant_id=r.id
      WHERE s.id = ?`).get(shiftId) as any;
    if (!shift) return;
    // A guest may ask for the check after drinks or starters. Only count
    // paid dinner covers here. Their other courses are in orderTotals.
    const served=this.db.prepare(`SELECT CASE WHEN v.party_id IS NULL THEN p.size WHEN o.quantity=0 THEN 0
        ELSE p.size-EXISTS(SELECT 1 FROM json_each(v.lines_json) l WHERE l.value->>'course'='main' AND l.value->>'refunded'=1)
      END size,p.created_at,COALESCE(o.price_delta,0) price
      FROM parties p LEFT JOIN party_orders o ON o.party_id=p.id LEFT JOIN dining_visits v ON v.party_id=p.id
      WHERE p.service_shift_id=? AND p.departed_at IS NOT NULL ORDER BY p.created_at`).all(shiftId);
    let covers=0,rushCovers=0,menuSales=0,rushMenuSales=0;
    for(const table of served){
      covers+=Number(table.size);
      const price=Number(table.price)*Number(table.size);
      menuSales+=price;
      if(!this.rehearsal && regionalTime(shift.region_id,Number(table.created_at)).rush){
        rushCovers+=Number(table.size);
        rushMenuSales+=price;
      }
    }
    const taskQuality = Number((this.db.prepare("SELECT COALESCE(AVG(CASE WHEN action_count > 0 THEN score_total * 1.0 / action_count ELSE 55 END), 55) AS quality FROM service_tasks WHERE service_shift_id = ? AND state = 'completed'").get(shiftId) as any).quality);
    const incidents = Number((this.db.prepare("SELECT COUNT(*) AS count FROM incidents WHERE service_shift_id = ? AND state <> 'resolved'").get(shiftId) as any).count);
    const terms=marketTerms({...shift,id:shift.region_id},eventsAt(this.registry,shift.opened_at));
    const location=shift.cell==null?terms:neighborhood(terms,shift.cell);
    const supplyPressure = supplyPressureFor(location.resources);
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, shift.restaurant_id);

    const bonuses=salesBonuses(this.db,shiftId);
    const orders=orderTotals(this.db,shiftId);
    const hours=shift.manual_close ? Math.max(0,Math.min(now,shift.closes_at)-shift.opened_at)/3_600_000
      : Math.max(1,Math.round((shift.closes_at-shift.opened_at)/3600000));
    const separatePayroll=!this.rehearsal && (!!shift.manual_close || shift.service_mode==="training" ||
      !!this.db.prepare("SELECT 1 FROM shift_presences WHERE service_shift_id=? AND kind='employee'").get(shiftId));
    const payroll=shiftPayroll(this.db,shiftId,now);
    const wages=payroll.wages;
    const npcWages=separatePayroll && shift.service_mode!=="training" && npcStaffEnabled(this.db,shift.restaurant_id)?payroll.npc:0;
    const base=operatingResult({covers,hours,demand:terms.demand,liveService:this.timedService && !this.rehearsal,separatePayroll,
      costIndex:location.costIndex,supplyPressure,quality:taskQuality,revenueBonus:furnitureEffects.serviceModifiers.revenue});
    const revenue=base.revenue+menuSales+checkPremium(base.revenue,covers,rushCovers)+Math.round(.05*rushMenuSales)+bonuses.sales+orders.sales;
    // Portions were paid for on delivery order. Credit only ingredients
    // included in an actual supply charge. Unserved waste stays a cost.
    const prepaid=this.db.prepare(`SELECT
      COALESCE(SUM(CASE WHEN json_extract(t.context_json,'$.orderCents')>0
        THEN COALESCE(json_extract(t.context_json,'$.proteinCostCents'),0)+COALESCE(json_extract(t.context_json,'$.ingredientCents'),0) END),0) extras,
      COALESCE(SUM(CASE WHEN COALESCE(json_extract(t.context_json,'$.orderCents'),0)=0
        AND p.departed_at IS NOT NULL AND json_extract(t.context_json,'$.guestChallenge') IS NULL
        AND json_extract(t.context_json,'$.recook') IS NULL
        THEN COALESCE(json_extract(t.context_json,'$.proteinCostCents'),0)+COALESCE(json_extract(t.context_json,'$.ingredientCents'),0) END),0) regular,
      COALESCE(SUM(CASE WHEN json_extract(t.context_json,'$.recook')=1
        THEN COALESCE(json_extract(t.context_json,'$.proteinCostCents'),0)+COALESCE(json_extract(t.context_json,'$.ingredientCents'),0) END),0) remakes
      FROM service_tasks t JOIN parties p ON p.id=t.party_id
      WHERE t.service_shift_id=? AND t.state='completed' AND t.activity_id='cook-heat-control'`).get(shiftId)!;
    orders.supplies=Math.max(0,orders.supplies-Number(prepaid.extras));
    const fraction=!shift.manual_close && shift.is_npc && now<shift.closes_at ? clamp((now-shift.opened_at)/(shift.closes_at-shift.opened_at),0,1):1;
    const operatingCost=Math.max(0,Math.round(base.operatingCost*fraction)-bonuses.savings-Number(prepaid.regular));
    const unresolvedCost = incidents * 18_000;
    const baseCleaningCents=Math.round(clamp(furnitureEffects.cleaningWorkload,0,500)*30);
    const furnitureCleaning=inspectionCleaning(this.db,shiftId,baseCleaningCents);
    const {facility,labor,relief}=cleanupState(this.db,shift,now,payroll);
    const net = revenue - operatingCost - wages - npcWages - unresolvedCost - furnitureCleaning - facility - labor - relief - orders.supplies;
    const cashCents=Number(shift.treasury_cents);
    const instalment=Math.min(shift.manual_close?Math.round(25000*Math.min(1,hours)):25000,debt(this.db,shift.restaurant_id),Math.max(0,cashCents+net));
    // Ingredient purchases hit the till up front. Count the value consumed
    // when evaluating service, without charging the till twice.
    const prepaidCents=Number(prepaid.regular)+Number(prepaid.extras)+Number(prepaid.remakes);
    // Care was paid from the treasury at the table. Include it in the shift
    // result, without posting a second cash expense.
    const recoveryCents=Number(this.db.prepare(`SELECT COALESCE(SUM(r.cost_cents),0) AS total
      FROM service_recoveries r JOIN parties p ON p.id=r.party_id WHERE p.service_shift_id=?`).get(shiftId)!.total);
    const balance={covers,salesCents:revenue,costCents:revenue-net,loanCents:instalment,cashCents,
      cashAfterCents:cashCents+net-instalment,prepaidCents,recoveryCents,serviceCents:net-prepaidCents-recoveryCents,
      baseCleaningCents,cleaningCents:furnitureCleaning,wagesCents:wages,npcWagesCents:npcWages};
    return {shift,net,instalment,incidents,revenue,operatingCost,unresolvedCost,furnitureCleaning,facility,labor,relief,orders,balance,wages,npcWages};
  }

  private settleShift(shiftId:string,now=Date.now()):void {
    const estimate=this.settlementPreview(shiftId,now);
    if(!estimate)return;
    const {shift,net,instalment,incidents,revenue,operatingCost,unresolvedCost,furnitureCleaning,facility,labor,relief,orders}=estimate;
    for(const [category,cents] of [["staff-wages",estimate.wages],["npc-wages",estimate.npcWages],
      ["closing-facility",facility],["closing-labor",labor],["closing-relief",relief],["order-supplies",orders.supplies]] as const) {
      if(cents>0)this.db.prepare(`INSERT INTO ledger_entries (id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at)
        VALUES (?,?,?,?,'shift',?,?)`).run(newId("ledger"),shift.restaurant_id,category,-cents,shiftId,now);
    }
    this.db.prepare("UPDATE restaurants SET treasury_cents = treasury_cents + ?, sanitation = MAX(0, sanitation - ?) WHERE id = ?").run(net, incidents * 2, shift.restaurant_id);
    this.db.prepare("INSERT INTO ledger_entries (id, restaurant_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, 'shift-revenue', ?, 'shift', ?, ?)").run(newId("ledger"), shift.restaurant_id, revenue, shiftId, now);
    this.db.prepare("INSERT INTO ledger_entries (id, restaurant_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, 'shift-costs', ?, 'shift', ?, ?)").run(newId("ledger"), shift.restaurant_id, -(operatingCost + unresolvedCost), shiftId, now);
    if (furnitureCleaning > 0) {
      this.db.prepare("INSERT INTO ledger_entries (id, restaurant_id, category, amount_cents, reference_type, reference_id, created_at) VALUES (?, ?, 'furniture-cleaning', ?, 'shift', ?, ?)")
        .run(newId("ledger"), shift.restaurant_id, -furnitureCleaning, shiftId, now);
      applyPaidCleaning(this.db,shift.restaurant_id,furnitureCleaning);
    }
    if(instalment){
      this.db.prepare("UPDATE restaurant_plots SET debt_cents=debt_cents-? WHERE restaurant_id=?").run(instalment,shift.restaurant_id);
      this.db.prepare("UPDATE restaurants SET treasury_cents=treasury_cents-? WHERE id=?").run(instalment,shift.restaurant_id);
      this.db.prepare("INSERT INTO ledger_entries (id,restaurant_id,category,amount_cents,reference_type,reference_id,created_at) VALUES (?,?,'loan-payment',?,'shift',?,?)")
        .run(newId("ledger"),shift.restaurant_id,-instalment,shiftId,now);
    }
    this.advanceFurnitureWear(shift.restaurant_id, now);
  }

  private advanceFurnitureWear(restaurantId: string, now: number): void {
    const objects = this.db.prepare("SELECT id, definition_id, state, wear FROM object_instances WHERE restaurant_id = ? ORDER BY id").all(restaurantId) as any[];
    const exposure=impact(property(this.db,restaurantId)).wear;
    const update = this.db.prepare("UPDATE object_instances SET wear = ?, state = ?, updated_at = ? WHERE id = ?");
    for (const object of objects) {
      const definition = this.registry.furnitureById.get(object.definition_id) as any;
      if (!definition) continue;
      const configuredWear = Number(definition.wearPerShift ?? (100 / Math.max(20, Number(definition.breakageHorizonShifts) || 500)));
      const wearPerShift = clamp(Number.isFinite(configuredWear) ? configuredWear : 0.2, 0.01, 5);
      const nextWear = object.state === "broken" ? 100 : round(clamp(Number(object.wear) + wearPerShift*exposure, 0, 100), 3);
      const nextState = nextWear >= 100 || object.state === "broken"
        ? "broken"
        : nextWear >= 60 || object.state === "worn"
          ? "worn"
          : "placed";
      update.run(nextWear, nextState, now, object.id);
    }
  }

  private runNpcEcology(): void {
    const doomed = this.db.prepare(`SELECT r.* FROM restaurants r
      WHERE r.is_npc = 1 AND r.status = 'active'
        AND (r.treasury_cents < -250000 OR r.rating < 2.1 OR r.sanitation < 18)
        AND NOT EXISTS (SELECT 1 FROM service_shifts s WHERE s.restaurant_id = r.id AND s.state IN ('crew-call','open','closing'))`).all() as any[];
    for (const restaurant of doomed) {
      this.db.prepare("UPDATE restaurants SET status = 'failed', closed_at = ? WHERE id = ?").run(Date.now(), restaurant.id);
      this.emit("restaurant-failed", { restaurantId: restaurant.id, regionId: restaurant.region_id, generation: restaurant.generation });
    }
    const regions = this.db.prepare(`SELECT rg.*,
      (SELECT COUNT(*) FROM restaurants r WHERE r.region_id = rg.id AND r.status = 'active' AND r.is_npc = 1) AS npc_count,
      (SELECT COUNT(*) FROM restaurants r WHERE r.region_id = rg.id AND r.status = 'active') AS active_count
      FROM regions rg`).all() as any[];
    for (const region of regions) {
      const target = Math.max(1, Math.round(region.capacity * 0.2));
      if (region.npc_count >= target || region.active_count >= region.capacity || Math.random() > 0.22) continue;
      const id = newId("restaurant");
      const generation = Number((this.db.prepare("SELECT COALESCE(MAX(generation), 0) AS generation FROM restaurants WHERE region_id = ?").get(region.id) as any).generation) + 1;
      const first = ["Lantern", "Juniper", "Copper", "Sunday", "Harbor", "Market", "Cedar", "Night"][Math.floor(Math.random() * 8)] ?? "New";
      const second = ["Table", "House", "Kitchen", "Room", "Spoon", "Grill", "Cafe", "Counter"][Math.floor(Math.random() * 8)] ?? "House";
      const concept = this.registry.content.concepts[Math.floor(Math.random() * this.registry.content.concepts.length)] ?? "Neighborhood Restaurant";
      const style = this.registry.content.styles[Math.floor(Math.random() * this.registry.content.styles.length)] ?? "Modern";
      this.db.prepare(`INSERT INTO restaurants
        (id, region_id, name, concept, style, status, rating, sanitation, treasury_cents, build_width, build_height, generation, is_npc, opened_at)
        VALUES (?, ?, ?, ?, ?, 'active', ?, ?, 900000, ?, ?, ?, 1, ?)`)
        .run(id, region.id, `${first} ${second}`, concept, style, 3.2 + Math.random() * 0.9, 76 + Math.floor(Math.random() * 20), this.registry.content.construction.grid.defaultWidth, this.registry.content.construction.grid.defaultHeight, generation, Date.now());
      placeHouse(this.db,id,String(region.id));
      ensureLayout(this.db, this.registry, id);
      this.emit("restaurant-sprouted", { restaurantId: id, regionId: region.id, generation });
    }
  }

  private bump(shiftId: string): void {
    this.db.prepare("UPDATE service_shifts SET version = version + 1 WHERE id = ?").run(shiftId);
  }

  private emitSnapshot(shiftId: string): void {
    if(this.batchShift===shiftId)return;
    try { this.emit("snapshot", shiftId, this.snapshot(shiftId)); } catch (error) { this.emit("error", error); }
  }
}
