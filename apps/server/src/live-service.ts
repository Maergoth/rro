import {prepareOnce} from "./statements.js";
import {businessAddress} from "./city-world.js";
import {iceJobs,takeIce} from "./bar-ice.js";
import {looseTable,seatLooseGlass} from "./bar-service.js";
import {hostVisits,welcome} from "./host-door.js";
import {towDueCars,windowParking} from "./street-parking.js";
import { FloorRounds } from "./floor-rounds.js";
import {playerError,reportFailure,reportLinkIssue,type PlayerError} from "./server-errors.js";
import {serverTiming} from "./server-timing.js";
import {capacity} from "./capacity.js";
import {entryCells} from "./floor-shell.js";
import {RoomAdmissions} from "./room-delivery.js";
import {tableContact,tableWork} from "./table-contact.js";
import {managerFloor} from "./manager-floor.js";
import {checkIn,guestFeedback,labelCheckIns} from "./table-checkin.js";
import {missedRequest,resolveRequest,passRecooks} from "./checkin-requests.js";
import {writeTicket,routeTicket,redirectDelivery} from "./written-ticket.js";
import {softDrinkOptions} from "./soft-drinks.js";
import {drinkMenu,startDrink,drinkDestination,requests as drinkRequests,retireDrinkTrays,checkedPours,
  planDrinkLoad,otherOnTray,type DrinkLoad} from "./drink-service.js";
import {orderLine} from "./pos-history.js";
import {grillFinish,grillScore,panFinish,type PanFinish} from "./grill-cooking.js";
import {tendPan} from "./pans.js";
import {condition,spend,toll,fatiguePenalty,requireFit} from "./vitals.js";
import {judgeSeats,tableParty,type SeatPlan} from "./seat-service.js";
import {clockInHands,dirtyHands,handleFood,hands,hygieneStep,departureIllness,illnessComplaint,interruptWash,servedExposure,washHands} from "./hygiene.js";
import {menuPrice,menuVariety,supplementCost,recipeItem,type Board} from "./menu-board.js";
import {barRecipe} from "./bar-stock.js";
import {availableDispensers,barWells,houseBarWells} from "./bar-access.js";
import {freeSlot,dispenseGun,adultSeat,allAdults,barCleanup,barCommand,barSnapshot,barJobs,npcMix,barPickup,serveBar,barGrade,routeBarRound,remakeGlass,resolveShortage} from "./bar-service.js";
import {inspectIds} from "./bar-id.js";
import {walkAreas} from "./sanitation.js";
import {privateInbox,socialCommand} from "./social.js";
import {createHash,randomInt} from "node:crypto";
import { Movement,collisionMap, type Collision, type Body, type Impact } from "./movement.js";
import {streetDiningActivity,publicCrew} from "./street-dining.js";
import { CrewPaths } from "./crew-paths.js";
import { CrewRequests } from "./crew-requests.js";
import {toolsOnFloor,handleTool,handleServingTray,mopStation,markWorkPoints,requireWorkPosition,workStop,needsCheckPrint,burnersInReach,setLighting,near,atPass,atRestroomSink,handsBusy} from "./floor-work.js";
import {ticketSides,makeSide,sideStatus,sidesReady,pullSides,clearSides,carriedSide,releaseSides} from "./side-batches.js";
import {kitchenTickets} from "./kitchen-tickets.js";
import {expireItems,refundNotes} from "./order-refusals.js";
import {entreeStarter,pairedPlates} from "./entree-starters.js";
import {carriedDishes,dropDishes} from "./host-service.js";
import {answerGuest,guestQuestion,hostWipe,moveGuests,moveOffer} from "./host-hospitality.js";
import {plateSettings,rackSpace,readyDishes,washLoad} from "./dishware.js";
import {addWaste,trashCans,trashCounts} from "./trash-cans.js";
import {discardTray} from "./tray-discard.js";
import {exteriorDoors} from "./trash-bags.js";
import {atDumpster,recoverySpot} from "./recovery-spots.js";
import {ensureDrawers,drawerView,stockCarry,pickStock,dropStock,returnStock} from "./drawers.js";
import {totalCuts} from "./protein-stock.js";
import {missingProduce} from "./pantry.js";
import {dishMachineWear,dishPitCapacity,serviceDishMachine,wornDishMachine} from "./dish-machine.js";
import {availableMains,drawerStock,proteinFor,proteinCatalog,wholeStock,receive,prepForCourse,stockAlert} from "./protein-stock.js";
import {checkNpcStock} from "./manager-stock.js";
import {prepTargets} from "./prep-targets.js";
import {pantry,meatDates,prepIngredient,prepToOrder,prepOpeningPack} from "./pantry.js";
import {dutyBonus} from "./duty-xp.js";
import {trading,settleDaily,recoverTrading,resumeTrading,pauseTrading} from "./service-bonus.js";
import {diningBuff,diningXp} from "./dining-xp.js";
import {portionWhole} from "./protein-prep.js";
import { takeCut, startPan, leavePan, panScale, panHeat, panFailure, panRotation, type PanFailure } from "./pans.js";
import { checkOperator, freeBurner, grillOperators, kitchenCapacity, kitchenStatus } from "./burners.js";
import { districtOverview, marketTerms, regionalMarket, recordEstimate, MAX_EXISTING_VISIT_MS } from "./market.js";
import { checkPremium, regionalTime } from "./regional-time.js";
import { restaurantWeather } from "./restaurant-weather.js";
import { neighborhood } from "./market-sites.js";
import { addCovers, busTable, cleanupState, clockOut, finishWork, kitchenPenalty, parallelLoads, quickRackReady, queues, workload } from "./cleanup.js";
import { editionBonus, gearForAction, spendBoost } from "./gear-stats.js";
import {closeNpcJobs,openings,promotion,jobReview} from "./npc-jobs.js";
import {applyForJob,waitingRoles} from "./job-market.js";
import {Coworkers,coworkerQuality,visitWindow,needsRelief,sideWork} from "./coworkers.js";
import {covering as coverDuty,failurePenalty,type Worker} from "./employee-performance.js";
import {npcSeating,panLimit} from "./npc-seating.js";
import {TableCalls,approachVisitors,biteFood,beginVisit,closeVisit,closeVisits,defaultsForVisit,DiningTurns,diningHandoff,leaveSeat,orderCourse,sipDrink,visitFor,visitServer} from "./dining-visit.js";
import {currentParty,diners,tableAction,tableInvitation} from "./dining-seats.js";
import {npcStaffEnabled} from "./npc-staff.js";
import {openOwnerReport,closeOwnerReport} from "./owner-report.js";
import { regionalEmployees, staffDirectory } from "./staff.js";
import { isTomato, restaurantMenu, drawOrder, drawDrink, drinkById } from "./menu.js";
import {audience,bands,chooseMeal} from "./menu-demand.js";
import { glass as drinkGlass, servicePass, servedCovers, servedDrinks, servedMeals, splitDelay, trayContents } from "./service-pass.js";
import {counterId} from "./dining-tables.js";
import {checkbackNeeds} from "./checkback.js";
import {settleAuctions} from "./world-shop.js";
import {carryMeal,deliverMeal,mealDeadline,recordHeat,setCookFinishes,startMeal} from "./meal-delivery.js";
import {exchangeMeal} from "./meal-exchange.js";
import { callDetails, pendingOrder, orderStatus, nextOrderStep, answerCall } from "./reorders.js";
import { tableCue, forObserver, kitchenRank, recipeForClient } from "./perception.js";
import {applyPreferences,chooseTone,dinnerTrays,drinkBatches,eyeContactBonus,newPreferences,planTopping,remainingDinnerSeats,speechDuration,talk,timedLaugh,tomatoSlices,saveTone,type ServingDetails} from "./table-conversation.js";
import {openingDrinks,planVisit,nextCourse,TABLE_PAUSE_MS,VISIT_LIMIT_MS} from "./meal-sequence.js";
import {trayDirt,stillAboard,trayCount,type TrayGroup} from "./tray.js";
import { ranks } from "./mastery.js";
import {operatingResult,supplyPressureFor} from "./settlement.js";
import {DEFAULT_RATES,restaurantRates,shiftPayroll,payBarCommission} from "./payroll.js";
import {ticketReaction,lateness,orderTotals} from "./guest-experience.js";
import {friendChanceBp,drawSpecialGuest,guestRating,reputationAfterVisit,growFriendNetwork,
  arriveGuests,seatGuests,guestReview,chairComplaint,tableComplaint} from "./guest-standards.js";
import {adjustTimer,stationTimers} from "./egg-timer.js";
import {PREP_MS,changeSeating,declareTraining,prepState,seatingNow,trainingLead,canCloseStore,storeDoor} from "./shift-prep.js";
import {ranked} from "./equipment-ranks.js";
import {clearHeld,heldMains,holdMain} from "./held-mains.js";
import {rollEquipmentReward} from "./equipment.js";
import type {openingChecklist} from "./opening.js";
import {suggestCover} from "./support.js";
import {applyPaidCleaning,inUse,inspectionDraw,inspectionCleaning,inspectionTick,reopenSurfaces,restroomWork,sanitationState,useStation,wipeStation} from "./sanitation.js";
import {restedClaimed,restedXp,useRestedXp} from "./rested-xp.js";
import {startCommute,commuteBonus} from "./commute-xp.js";
import {snackBonus} from "./vehicle-energy.js";
import {earnShiftLoot,rollShiftLoot,rewardProgress} from "./shift-loot.js";
import {payServerTip,labelServerTickets,tipRecipients} from "./server-tips.js";
import {hostStand,npcServerId,recordGreeting,registerSeating,serviceCoverage} from "./host-rotation.js";
import {serverSections,tableSection} from "./server-sections.js";
import {blockedTables,setTableBlock} from "./table-blocks.js";
import {canUsePos} from "./pos.js";
import {changeCheck,openChecks,paymentContext,posSettlement} from "./pos-checks.js";
import {splitRequest} from "./split-checks.js";
import {assessAction,assessVisit,matchPercent,scorecard,shiftAssessments} from "./work-assessment.js";
import { recoverService, recoveryStatus } from "./service-recovery.js";
import { batchChallenge, challengeKind, isCleaning, judgeStep, missedStep, phaseCount, visualChallenge, visualPerks } from "./visual-tasks.js";
import { styleRatings } from "./style-shop.js";
import {activeEvents as eventsAt,auctionWindow,worldDate} from "./calendar.js";
import { catchUp,isOpen } from "./operations.js";
import {houseChallenge,opposition,placeHouse,protectedHouse,recordOpponent,settleOpponent} from "./opponents.js";
import { debt, impact, property } from "./plots.js";
import { frontage } from "./supplier.js";
import { EventEmitter } from "node:events";
import type { ContentRegistry } from "./content.js";
import { newId, transaction } from "./database.js";
import type { FurnitureEffectsSummary } from "./furniture-effects.js";
import { ensureLayout, getFurnitureEffects, getLayout, upgradeVenueLayouts } from "./layout-service.js";
import { accessibleStalls,diningTables,floorAccess,freeTables,hostFloorTables } from "./floor-visits.js";
import { STOREY,type CommercialGround } from "./commercial-walk.js";
import {planRestroom,restroomTick,restroomTrips} from "./guest-restroom.js";
import {PREBUS,joinRows,finishedPlaces,partyTables,reserveGroup,hostGroups,npcReservation,tableLabel,turnTables,prebusOffer,refreshTables,seatParty,tableChoices,takeFinished,giveMenu,sitDown,walkInPartySize,occupiedTables,type Escort,type Seating,type Turnover} from "./host-service.js";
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
import {barSeats,installedWells,replaceFlagship,venueFormat} from "./npc-venues.js";
import {roomPlan} from "./room-plans.js";
export {ROLE_SLOT_COUNTS} from "./crew.js";
import {training,previewEffects} from "./training.js";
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
  bartender: "service",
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

const mixingRounds=prepareOnce(`SELECT json_extract(context_json,'$.roundId') id FROM service_tasks
      WHERE service_shift_id=? AND state IN ('open','claimed') AND json_extract(context_json,'$.freePour')=1
      AND (state='claimed' OR updated_at>?)`);
const hasGuest=prepareOnce("SELECT 1 FROM shift_presences WHERE service_shift_id=? AND kind='guest' AND left_at IS NULL");
const permanentCrew=prepareOnce("SELECT is_npc FROM restaurants WHERE id=?");
const npcPansDue=prepareOnce(`SELECT * FROM service_tasks WHERE service_shift_id=? AND owner_role_id='cook'
      AND state='claimed' AND claimed_by_character_id IS NULL AND json_extract(context_json,'$.npcPan')=1`);
const workingEmployees=prepareOnce(`SELECT role_id,COUNT(*) AS n FROM shift_presences
      WHERE service_shift_id=? AND kind='employee' AND left_at IS NULL GROUP BY role_id`);
const waitingGlasses=prepareOnce("SELECT 1 FROM bar_glasses WHERE shift_id=? AND status='waiting'");
const lowIce=prepareOnce("SELECT 1 FROM bar_ice WHERE shift_id=? AND (remaining<=12 OR cracked_at>0)");
const dueSides=prepareOnce(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state IN ('open','claimed')
            AND activity_id IN ('cook-heat-control','chef-plate-inspection') AND created_at<=?
            AND json_array_length(context_json,'$.sideOrders')>0 LIMIT 1`);
const roomWrites=prepareOnce("SELECT total_changes() AS n");
const npcOpenTickets=prepareOnce(`SELECT * FROM service_tasks WHERE service_shift_id = ?
      AND (owner_role_id = ? OR (?=1 AND (id=? OR updated_at<=?))
        OR (?=1 AND owner_role_id='server' AND party_id IS NOT NULL)
        OR (?=1 AND owner_role_id='dishwasher' AND (activity_id='dishwasher-clean-distribution'
          OR (activity_id='dishwasher-scrape-waste' AND json_extract(context_json,'$.trashBag')=1))))
      AND state = 'open' AND json_extract(context_json,'$.freePour') IS NOT 1
      AND created_at<=? AND updated_at<=? AND (?=0 OR json_extract(context_json,'$.reorderStage') IS NOT 'call'
        OR json_extract(context_json,'$.answeredAt')>0 OR created_at<=?)
      ORDER BY priority DESC, due_at LIMIT ?`);

const readShift=prepareOnce("SELECT * FROM service_shifts WHERE id = ? AND state IN ('crew-call', 'open', 'closing')");
// total_changes() sees writes on this connection. data_version catches
// commits from another connection, including maintenance tools.
const changeStamp=prepareOnce("SELECT total_changes() || '/' || data_version AS stamp FROM pragma_data_version");
type PreparedFrame={frame:Snapshot;stamp:string};
const SERVICE_HOUR=3_600_000;
type ServiceRoom={id:string;restaurant_id:string;state:string;service_mode:string;opened_at:number;closes_at:number;unobserved?:number};
const serviceRooms=prepareOnce(`SELECT id,restaurant_id,state,service_mode,opened_at,closes_at,
  CASE WHEN crew_handoff THEN NOT EXISTS(SELECT 1 FROM shift_presences p
    WHERE p.service_shift_id=s.id AND p.left_at IS NULL) ELSE 0 END AS unobserved
  FROM service_shifts s WHERE state IN ('crew-call','open','closing')`);
const dueDining=prepareOnce(`UPDATE service_tasks SET state='open',due_at=?+(due_at-created_at),created_at=?,updated_at=?
  WHERE service_shift_id=? AND state='dining' AND created_at<=?`);
const latePatience=prepareOnce(`UPDATE parties SET patience = MAX(0, patience - 0.5)
  WHERE service_shift_id = ? AND departed_at IS NULL AND EXISTS (SELECT 1 FROM service_tasks t
  WHERE t.party_id = parties.id AND t.state IN ('open','claimed') AND t.due_at < ?)`);
const steadySlots=prepareOnce(`UPDATE duty_slots SET handoff_state = 'steady', updated_at = ?
  WHERE service_shift_id = ? AND handoff_state IN ('joining','leaving') AND updated_at < ?`);
const readPresence=prepareOnce("SELECT * FROM shift_presences WHERE service_shift_id = ? AND character_id = ? AND left_at IS NULL");
const touchPresence=prepareOnce(`UPDATE shift_presences SET last_seen_at=? WHERE service_shift_id=? AND character_id=?
      AND left_at IS NULL AND last_seen_at<?`);
const recordedCommand=prepareOnce("SELECT result_json FROM command_log WHERE character_id = ? AND command_id = ?");
const saveCommand=prepareOnce(`INSERT INTO command_log
  (service_shift_id,character_id,command_id,command_type,payload_json,result_json,created_at)
  VALUES (?,?,?,?,?,?,?)`);
function recordCommand(db:Database,shift:string,character:string,command:CommandEnvelope,result:Record<string,unknown>){
  saveCommand(db).run(shift,character,command.id,command.type,JSON.stringify(command.payload??{}),JSON.stringify(result),Date.now());
}
const setOrdering=prepareOnce("UPDATE parties SET state='ordering',service_phase=? WHERE id=?");
const taskOrder=prepareOnce("SELECT menu_id,drink_id,order_cents,offered_json,offered_drinks_json,guest_voice FROM party_orders WHERE party_id=?");
const bumpVersion=prepareOnce("UPDATE service_shifts SET version = version + 1 WHERE id = ?");
const createTicket=prepareOnce(`INSERT INTO service_tasks
  (id, service_shift_id, party_id, incident_id, activity_id, owner_role_id, lane, priority, state, context_json, history_json, created_at, due_at, updated_at)
  VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, '[]', ?, ?, ?)`);
const onFoot=prepareOnce("SELECT character_id AS id, position_x AS x, position_y AS y,elevation FROM shift_presences WHERE service_shift_id=? AND (kind='employee' OR away_from_table=1) AND left_at IS NULL");
const servingStaff=prepareOnce(`SELECT p.character_id AS characterId,c.name,p.kind,p.role_id AS roleId,
  p.position_x AS x,p.position_y AS y FROM shift_presences p JOIN characters c ON c.id=p.character_id
  WHERE p.service_shift_id=? AND p.left_at IS NULL AND p.kind='employee' AND p.role_id IN ('server','manager')`);
const closingShift=prepareOnce(`SELECT s.*,r.is_npc FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
      WHERE s.id=? AND s.state<>'closed' AND s.closes_at<=?`);

const visitDeadline=(scoped:boolean,specific=false)=>prepareOnce(`SELECT p.*,s.restaurant_id,t.object_id FROM service_shifts s
      JOIN parties p ON p.service_shift_id=s.id LEFT JOIN party_tables t ON t.party_id=p.id
      WHERE s.state='open' AND s.service_mode='open' AND p.departed_at IS NULL AND p.state<>'walked-out'
        AND ${specific?"p.id=?":"p.created_at<=? AND p.created_at+?<=s.closes_at"} ${scoped?"AND s.id=?":""}
      ORDER BY p.created_at,p.rowid`);
const dueHere=visitDeadline(true), dueEverywhere=visitDeadline(false), checkoutHere=visitDeadline(true,true);

function activeShift(db: Database, shiftId: string): any {
  const row = readShift(db).get(shiftId);
  if (!row) throw new ApiError(404, "Live shift not found.");
  return row;
}

function presence(db: Database, shiftId: string, characterId: string): any {
  const row = readPresence(db).get(shiftId, characterId);
  if (!row) throw new ApiError(403, "Join this shift before sending live commands.");
  return row;
}

function publicRestaurantRow(row: any, furnitureEffects: FurnitureEffectsSummary): Record<string, unknown> {
  const reviewRating = Number(row.rating);
  const furnitureRating = furnitureEffects.restaurantRating;
  return {
    id: row.id,
    regionId: row.region_id,
    address: row.cell==null?"":businessAddress(row.region_id,Number(row.cell)),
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
  const job=[...Object.keys(ROLE_SLOT_COUNTS),"bartender"].indexOf(task.owner_role_id);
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
type Receipt={commandId:string;result?:Record<string,unknown>;error?:PlayerError};
type WaiterFrame=Pick<Snapshot,"layout"|"presences"|"dutySlots">;
type FrameReads={floors:Map<string,Collision>;bodies?:Body[];waiters:()=>WaiterFrame;workLayout?:ReturnType<typeof getLayout>};

export class LiveService extends EventEmitter {
  // Local and hosted careers have the same clocks, movement and dining rules.
  static career(db:Database,registry:ContentRegistry,tickRate=1,snapshotRate=1){
    return new LiveService(db,registry,tickRate,snapshotRate,false,true,true);
  }

  // A short-lived call for cover is a suggestion, never a reservation.
  private readonly managerCalls=new Map<string,{id:string;by:string;until:number}>();
  private readonly moveIntents = new Map<string, MoveIntent>();
  // A pending load reserves no stock and has no timer tick or server writes.
  private readonly bottleLoads=new Map<string,import("./bar-service.js").BottleLoad>();
  private readonly motion: Movement;
  private readonly paths=new CrewPaths();
  private readonly streetCrew=new Map<string,ReturnType<typeof publicCrew>>();
  private readonly diningTurns=new DiningTurns();
  private readonly calls=new TableCalls();
  private readonly crewRequests=new CrewRequests();
  private readonly coworkers:Coworkers;
  // An attended flip keeps the cook at the grill until they move or start other work.
  private readonly atGrill=new Set<string>();
  private readonly bufferedCooks = new Set<string>();
  private batchShift = "";
  private readonly cookingShifts = new Set<string>();
  private readonly balances=new Map<string,{at:number,balance:NonNullable<Snapshot["balance"]>}>();
  private readonly rounds: FloorRounds;
  private timer: NodeJS.Timeout | null = null;
  private readonly queuedFrames=new Map<string,PreparedFrame|undefined>();
  private readonly admissions=new RoomAdmissions();
  private frameTurn:NodeJS.Timeout|undefined;
  private serviceTurn:NodeJS.Timeout|undefined;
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
    this.motion=new Movement(db,registry,this.walkToWork && !this.rehearsal);
    this.rounds=new FloorRounds(db,registry,this.canTraverse.bind(this),this.checkDrinks.bind(this));
  }

  private lastPeriod=-1;
  private lastAuction=-1;
  updateCalendar(now=Date.now()):void {
    if(this.rehearsal)return;
    const period=worldDate(now).ordinal;
    const {round}=auctionWindow(now);
    if(this.lastPeriod>=period && this.lastAuction>=round)return;
    if(this.lastPeriod<period)catchUp(this.db,this.registry,now,(start,end)=>{
      // Backfill in close-time order, even when an overnight shift crossed a statement boundary.
      const pending=this.db.prepare(`SELECT id FROM service_shifts WHERE state IN ('crew-call','open','closing')
        AND closes_at<=? ORDER BY closes_at,id`).all(end);
      for(const s of pending)this.advanceClosing(String(s.id),end);
    });
    if(this.lastPeriod<period)settleDaily(this.db,now);
    if(this.lastAuction<round)settleAuctions(this.db,this.registry,now);
    this.lastAuction=round;
    this.lastPeriod=period;
  }

  start(estimateNpcRivals = true): void {
    if (this.timer) return;
    if(!this.rehearsal)recoverTrading(this.db,Date.now());
    // Recover departures before an abandoned pan can complete a ticket for
    // guests who already went home.
    this.expireVisits(Date.now());
    // A process restart invalidates the previous server's sockets. Release
    // their claims and charge through the last persisted heartbeat only.
    transaction(this.db,()=>{
      if(this.walkToWork && !this.rehearsal)
        for(const row of this.db.prepare("SELECT id,restaurant_id FROM service_shifts WHERE state IN ('open','closing')").all()){
          returnStock(this.db,String(row.id));
          releaseSides(this.db,String(row.id),Date.now());
          this.prepareDrawers(String(row.restaurant_id));
        }
      for(const p of this.db.prepare("SELECT * FROM shift_presences WHERE left_at IS NULL").all())
        this.releasePresence(p,Number(p.last_seen_at));
      retireDrinkTrays(this.db,Date.now());
    });
    this.checkStores(Date.now(),true);
    this.updateCalendar();
    this.estimateRivals=estimateNpcRivals && !this.rehearsal;
    if(this.estimateRivals)this.retireEmptyNpcShifts(Date.now());
    if(!this.rehearsal)resumeTrading(this.db,Date.now());
    if(!this.rehearsal)upgradeVenueLayouts(this.db,this.registry);
    this.lastTick = Date.now();
    if(this.tickRate===1)this.armTick();
    else {
      this.timer = setInterval(() => this.tick(), Math.round(1000 / this.tickRate));
      this.timer.unref?.();
    }
  }

  get clockedTicks() {return !!this.timer && this.tickRate===1;}

  async admit<T>(read:()=>T){
    return this.clockedTicks?this.admissions.enqueue(read):read();
  }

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
      this.tick(-remaining);
      // Multi-room service re-arms the clock once its last room commits.
      if(this.timer && !this.serviceTurn)this.armTick();
    };
    this.timer=setTimeout(run,deadline-now);
    this.timer.unref();
  }

  stop(): void {
    this.admissions.stop();
    clearTimeout(this.serviceTurn);
    this.serviceTurn=undefined;
    clearTimeout(this.frameTurn);
    this.frameTurn=undefined;
    this.queuedFrames.clear();
    if (this.timer) clearInterval(this.timer);
    if(this.timer)transaction(this.db,()=>{
      this.expireVisits(Date.now());
      for(const p of this.db.prepare("SELECT * FROM shift_presences WHERE left_at IS NULL").all())
        this.releasePresence(p,Date.now());
      if(!this.rehearsal)pauseTrading(this.db,Date.now());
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
      SELECT r.*, site.cell, ${installedWells} AS wells,
        (SELECT (SELECT COUNT(*) FROM floor_cells WHERE restaurant_id=r.id) +
            COALESCE((SELECT SUM(json_array_length(value,'$.cells')) FROM json_each(cs.plan_json,'$.upper')),0)
         FROM commercial_sites cs WHERE cs.restaurant_id=r.id) AS laid_tiles,
        (SELECT json_group_object(role_id,cents) FROM restaurant_wages WHERE restaurant_id=r.id) AS posted_rates,
        s.id AS live_shift_id, s.state AS shift_state, COALESCE(s.dining_since,s.opened_at) AS shift_opened_at, s.closes_at AS shift_closes_at,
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
      // Count both capacities from an unopened NPC's plan in one pass.
      // A built kitchen uses the same working burners as the live grill.
      let wells=Number(row.wells);
      // Only custom layouts may obstruct a service side. Reuse the
      // cached floor graph there and leave the seeded directory cheap.
      if(wells && !row.is_npc)wells=houseBarWells(this.db,this.registry,row.id).length;
      let seats=furnitureEffects.serviceModifiers.seats, burners=0;
      if(row.is_npc && !furnitureEffects.inventory.placedCount){
        const plan=roomPlan(row.concept,row.style,venueFormat(row.id,row.build_width));
        for(const [sku] of plan.objects){
          const def=this.registry.furnitureById.get(sku);
          seats+=def?.stats.seats??0;
          burners+=def?.burners??0;
          if(sku==="bar-well")wells++;
        }
      }else burners=kitchenCapacity(this.db,this.registry,row.id).capacity;
      const hired=(employees.get(row.id)??[]).filter(m=>!m.isOwner).map(m=>m.roleId);
      const jobs=row.is_npc?openings(row.id,hired,wells):null;
      const waiting=waitingRoles(row.id,!!row.is_npc,hired,wells);
      const rates:Record<string,number>={...DEFAULT_RATES,...json(row.posted_rates,{})};
      const available=jobs?[...jobs,...waiting]:Object.keys(DEFAULT_RATES).filter(id=>id!=="bartender" || wells>0);
      return {
        ...summary,
        seats,burners,areaSqFt:Math.round((row.laid_tiles??row.build_width*row.build_height)*this.registry.content.construction.grid.cellMeters**2*10.76391),
        cell: row.cell,
        location: cells[row.cell],
        serving: Boolean(place?.shift),
        lastSeatingReached: place?.lastSeatingReached??false,
        barWells:wells,staff: staffDirectory(row, employees.get(row.id),wells),
        jobOpenings:jobs,waitingRoles:waiting,hourlyCents:Object.fromEntries(available.map(role=>[role,rates[role]])),
        market:{budget:market.budget,remaining:market.remaining,resetsAt:market.resetsAt,share:place?.share??0,covers:(market.served.get(row.id)??0)-(market.estimated.get(row.id)??0),estimatedCovers:market.estimated.get(row.id)??0},
        reviewCount: row.review_count,
        liveShift: row.live_shift_id ? { id: row.live_shift_id, state: row.shift_state, openedAt: row.shift_opened_at, closesAt: row.shift_closes_at, openDutySlots: row.open_duty_slots } : null,
      };
    });
  }

  getRestaurant(restaurantId: string): Record<string, unknown> {
    const row = this.db.prepare(`
      SELECT r.*, site.cell, rg.name AS region_name, c.name AS country_name,
        s.id AS live_shift_id, s.state AS shift_state, COALESCE(s.dining_since,s.opened_at) AS shift_opened_at, s.closes_at AS shift_closes_at
      FROM restaurants r JOIN regions rg ON rg.id = r.region_id JOIN countries c ON c.id = rg.country_id
      LEFT JOIN district_sites site ON site.restaurant_id = r.id
      LEFT JOIN service_shifts s ON s.restaurant_id = r.id AND s.state IN ('crew-call','open','closing')
      WHERE r.id = ? AND r.status = 'active'
    `).get(restaurantId) as any;
    if (!row) throw new ApiError(404, "Restaurant not found.");
    const applications = this.db.prepare("SELECT role_id, status, COUNT(*) AS count FROM employment_applications WHERE restaurant_id = ? GROUP BY role_id, status").all(restaurantId);
    const reviews = this.db.prepare("SELECT id, rating, dimensions_json AS dimensions, summary, created_at AS createdAt FROM restaurant_reviews WHERE restaurant_id = ? ORDER BY created_at DESC LIMIT 10").all(restaurantId) as any[];
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, row.id);
    const wells=row.is_npc?barSeats(this.db,row.id):houseBarWells(this.db,this.registry,row.id).length;
    const hired=this.db.prepare("SELECT role_id FROM employments WHERE restaurant_id=? AND status='active' AND character_id IS NOT ?")
      .all(row.id,row.owner_character_id).map(e=>String(e.role_id));
    return {
      ...publicRestaurantRow(row, furnitureEffects),
      regionName: row.region_name,
      countryName: row.country_name,
      liveShift: row.live_shift_id ? { id: row.live_shift_id, state: row.shift_state, openedAt: row.shift_opened_at, closesAt: row.shift_closes_at } : null,
      applications,
      barWells:wells,
      jobOpenings:row.is_npc?openings(row.id,hired,wells):null,waitingRoles:waitingRoles(row.id,!!row.is_npc,hired,wells),
      reviews: reviews.map((review) => ({ ...review, dimensions: json(review.dimensions, {}) })),
    };
  }

  apply(account:AuthenticatedAccount,restaurantId:string,body:Record<string,unknown>,mode:"pending"|"apply"|"wait"="pending"):Record<string,unknown>{
    return applyForJob(this.db,this.registry,account.characterId,restaurantId,String(body.roleId??""),cleanNote(body.note),mode);
  }

  crewBoard(account:AuthenticatedAccount, restaurantId:string) {
    const house=this.db.prepare(`SELECT r.name,r.region_id,r.owner_character_id,r.is_npc,r.build_width,c.name AS owner,c.active_role_id AS owner_role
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
    // Read the actual slots. A vacancy is not a substitute, and a worker
    // covering another station keeps the outfit of their usual duty.
    const duty=here?this.db.prepare(`SELECT d.role_id AS roleId,d.slot_index AS slotIndex,d.cover_role AS cover,
      d.staffing,c.id,c.name,c.primary_color AS primaryColor,c.secondary_color AS secondaryColor,
      c.skin_tone AS skinTone,c.hair_color AS hairColor,c.hair_style AS hairStyle,c.creator_json,
      (SELECT json_group_array(i.item_id ORDER BY i.item_id) FROM style_items i WHERE i.character_id=c.id AND i.slot IS NOT NULL) AS carried
      FROM duty_slots d LEFT JOIN characters c ON c.id=d.occupant_character_id
      WHERE d.service_shift_id=? ORDER BY d.role_id,d.slot_index`).all(here.shift) as {
        roleId:string,slotIndex:number,cover:string|null,staffing:string,id:string|null,name:string|null,
        primaryColor:string,secondaryColor:string,skinTone:string,hairColor:string,hairStyle:string,
        creator_json:string|null,carried:string
      }[]:[];
    const profiles=here && npcStaffEnabled(this.db,restaurantId)?this.coworkers.profiles(here.shift,restaurantId,duty):null;
    const worn=here && duty.some(d=>d.id)?this.visibleKit(here.shift):null;
    const faces=duty.map(({roleId,slotIndex,cover,staffing,id,name,creator_json,carried,...appearance})=>{
      if(id && name)return {roleId,name,npc:false,...appearance,creator:json(creator_json,null),
        accessories:json(carried,[]),equippedItemIds:worn?.get(id)??[]};
      const worker=staffing==="npc" && profiles?.get(roleId+"/"+slotIndex);
      return worker?{roleId:cover??roleId,name:worker.name,npc:true,homeRoleId:roleId}:null;
    }).filter(person=>person!==null);
    const staff=house.is_npc?venueFormat(restaurantId,Number(house.build_width))?.staff:undefined;
    const wells=house.is_npc?barSeats(this.db,restaurantId):houseBarWells(this.db,this.registry,restaurantId).length;
    const roles=Object.entries({...(staff??ROLE_SLOT_COUNTS),bartender:wells})
      .filter(([,capacity])=>capacity>0).map(([role,capacity])=>({
      label:this.registry.roleById.get(role)?.label??role, capacity,
      team:members.filter(m=>{
        const job=this.registry.roleById.get(String(m.role));
        return (job?.parentRoleId??job?.id)===role;
      }).map(m=>m.name),
      working:duty.filter(person=>person.roleId===role && person.name).map(person=>person.name),
      faces:faces.filter(person=>person.roleId===role),
      vacancies:duty.filter(d=>d.roleId===role && !d.id && (!profiles || d.staffing!=="npc")).length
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
    const shift=this.openShift(restaurantId,null,1,1,true);
    if(shift.prepUntil || shift.closedTraining || shift.state!=="open")
      throw new ApiError(409,"This restaurant isn’t seating guests yet.");
    if(shift.lastSeatingReached)throw new ApiError(409,"Last seating has passed. This restaurant is finishing its current tables.");
    return {id:shift.id};
  }

  // Attended service has a rolling horizon. After an intentional handoff,
  // closes_at is a fixed deadline, including across a server restart.
  private checkStores(now:number,restart=false){
    if(!this.walkToWork || this.rehearsal)return;
    const stores=this.db.prepare(`SELECT s.id,s.state,s.opened_at,s.closes_at,
      MAX(COALESCE(p.left_at,p.last_seen_at)) last_active,
      MIN(CASE WHEN p.left_at IS NULL THEN p.last_seen_at END) oldest,
      COUNT(CASE WHEN p.character_id IS NOT NULL AND p.left_at IS NULL THEN 1 END) crew
      FROM service_shifts s LEFT JOIN shift_presences p ON p.service_shift_id=s.id AND p.kind='employee'
      WHERE s.state IN ('open','closing') AND s.manual_close=1 AND s.crew_handoff=0 GROUP BY s.id`).all();
    for(const row of stores){
      const id=String(row.id);
      const last=Number(row.last_active??row.opened_at);
      let crew=Number(row.crew);
      // A dropped HTTP-only session may never signal leave(). Count the
      // reconnect grace once and stop charging at the last heartbeat.
      if(crew && Number(row.oldest)<=now-90_000) {
        const stale=this.db.prepare(`SELECT * FROM shift_presences WHERE service_shift_id=?
          AND kind='employee' AND left_at IS NULL AND last_seen_at<=?`).all(id,now-90_000);
        for(const p of stale)this.expirePresence(p,now,Number(p.last_seen_at));
        crew-=stale.length;
      }
      if(!crew && (restart || last+90_000<=now)){
        if(row.state==="open")this.endStore(id,last);
        else this.advanceClosing(id,now);
      }else if(row.state==="open" && Number(row.closes_at)<now+SERVICE_HOUR/2){
        this.db.prepare("UPDATE service_shifts SET closes_at=? WHERE id=?").run(now+SERVICE_HOUR,id);
      }
    }
  }

  private endStore(id:string,at:number){
    this.db.prepare(`UPDATE service_shifts SET closes_at=MAX(opened_at,?),door_locked=1,
      version=version+1 WHERE id=? AND manual_close=1 AND state='open'`).run(at,id);
    this.balances.delete(id);
    return this.advanceClosing(id,at);
  }

  // Run inside the departure transaction, after changing the presence.
  // A dropped connection still has the short reconnect grace.
  private handOffService(shiftId:string,now:number,clockingOut:boolean){
    if(!this.walkToWork)return;
    const last=this.db.prepare(`SELECT 1 FROM service_shifts s
      WHERE s.id=? AND s.manual_close=1 AND s.state='open' AND s.closes_at>? AND NOT EXISTS(
        SELECT 1 FROM shift_presences p WHERE p.service_shift_id=s.id AND p.kind='employee' AND p.left_at IS NULL)`)
      .get(shiftId,now);
    if(!last)return;
    if(!clockingOut)storeDoor(this.db,shiftId,true);
    else this.db.prepare("UPDATE service_shifts SET crew_handoff=1,closes_at=?,version=version+1 WHERE id=?")
      .run(now+SERVICE_HOUR,shiftId);
  }

  private retireEmptyNpcShifts(now:number){
    const empty=this.db.prepare(`SELECT s.id FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
      WHERE r.is_npc=1 AND s.state='open' AND s.manual_close=0 AND s.closes_at>? AND s.opened_at<=?
      AND NOT EXISTS(SELECT 1 FROM shift_presences p WHERE p.service_shift_id=s.id
        AND (p.left_at IS NULL OR p.left_at>?))`).all(now,now-90000,now-90000);
    for(const s of empty)this.closeShift(String(s.id),now);
  }

  private prepareDrawers(house:string){
    if(!this.walkToWork || this.rehearsal || !this.timedService)return;
    if(!getLayout(this.db,this.registry,house,false).walkIn)return;
    receive(this.db,house,Date.now());
    ensureDrawers(this.db,house);
  }

  openShift(restaurantId: string, account: AuthenticatedAccount | null, workers=1,hours:unknown=1,walkIn=false): Record<string, unknown> {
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
    if(!restaurant.is_npc && this.walkToWork && !this.rehearsal && restaurant.owner_character_id){
      const checklist=getLayout(this.db,this.registry,restaurantId).openingChecklist as ReturnType<typeof openingChecklist>;
      const missing=checklist.items.filter(i=>i.level==="required" && i.have<i.need);
      if(missing.length)throw new ApiError(409,"Opening checklist · "+missing.map(i=>i.label).join(", "));
    }
    const prep=!this.rehearsal && (!restaurant.is_npc || !!account);
    if(existing)this.closeShift(existing.id);
    const now = Date.now();
    transaction(this.db, () => {
      this.db.prepare("INSERT INTO service_shifts (id, restaurant_id, opened_by_character_id, state, opened_at, closes_at, manual_close) VALUES (?, ?, ?, 'open', ?, ?, ?)")
        .run(id, restaurantId, account?.characterId ?? null, now, now + duration,Number(manual));
      if(!this.rehearsal)this.db.prepare("INSERT INTO shift_cleanup (shift_id) VALUES (?)").run(id);
      if(!this.rehearsal && restaurant.owner_character_id && !restaurant.is_npc)
        openOwnerReport(this.db,restaurantId,id);
      if(this.walkToWork && !this.rehearsal){
        this.prepareDrawers(restaurantId);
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
      // ensureLayout can upgrade a previously visited restaurant between
      // shifts. Read its final footprint when staffing the first new shift.
      const staff:Record<string,number>|undefined=restaurant.is_npc && !this.rehearsal
        ?venueFormat(restaurantId,Number(this.db.prepare("SELECT build_width FROM restaurants WHERE id=?").get(restaurantId)?.build_width))?.staff
        :undefined;
      const insertSlot = this.db.prepare("INSERT INTO duty_slots (id, service_shift_id, role_id, slot_index, label, staffing, handoff_state, workload, updated_at, hourly_cents) VALUES (?, ?, ?, ?, ?, 'npc', 'steady', 50, ?, ?)");
      for (const role of this.registry.content.roles.filter((entry) => entry.kind === "base")) {
        const count = role.id==="bartender" ? (this.rehearsal?0:houseBarWells(this.db,this.registry,restaurantId).length) : (staff??ROLE_SLOT_COUNTS)[role.id] ?? 1;
        for (let index = 0; index < count; index += 1) insertSlot.run(newId("duty"), id, role.id, index, `${role.label} ${index + 1}`, now,this.rehearsal?0:rates[role.id]!);
      }
    });
    if(!prep)this.openDiningRoom(id,workers,false,walkIn && !!restaurant.is_npc && !account && !this.rehearsal && this.timedService);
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
    const markets=new Map<string,ReturnType<typeof regionalMarket>>();
    for(const row of due)transaction(this.db,()=>{
      const shift=String(row.shift_id),size=Number(row.size);
      // Pausing at opening or resuming a late tick must not release a batch.
      if(this.db.prepare(`SELECT 1 FROM opening_line WHERE shift_id=? AND
        (admitted_at>? OR (admitted_at IS NULL AND admit_at<? AND admit_at+60000>?))`)
        .get(shift,now-10000,row.admit_at!,now))return;
      const region=String(row.region_id);
      const market=markets.get(region)??this.market(region);
      markets.set(region,market);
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
      // The opening line already has a cadence. Keep a group outside the
      // visit clock if the kitchen can't cover both opening tables.
      if(!this.roomForWalkIn(shift,place.id,size,now,true))return;
      if(this.createParty(shift,"npc",null,size,undefined,String(row.id))){
        markets.delete(region);
        this.db.prepare("UPDATE opening_line SET admitted_at=? WHERE id=?").run(now,row.id!);
        this.bump(shift);
      }
    });
  }

  private openDiningRoom(id:string,workers:number,afterPrep=false,walkIn=false){
    const nearby=transaction(this.db,()=>{
      if(afterPrep && !this.db.prepare(`UPDATE service_shifts SET service_mode='open',version=version+1
        WHERE id=? AND state='open' AND service_mode='prep'`).run(id).changes)return [];
      if(!this.rehearsal)trading(this.db,id,true);
      const restaurant=this.db.prepare(`SELECT r.* FROM restaurants r JOIN service_shifts s
        ON s.restaurant_id=r.id WHERE s.id=?`).get(id) as any;
      if(this.timedService && !this.rehearsal)
        reopenSurfaces(this.db,restaurant.id,this.offerWipe(id));
      const plan=restaurant.is_npc?null:opposition(this.db,restaurant.region_id,restaurant.id);
      if(plan)recordOpponent(this.db,id,restaurant.id,plan,3*(this.rehearsal?workers:1));
      // The first two tables are charged to the region just like later arrivals.
      const market=this.market(restaurant.region_id);
      const opening=market.places.find(p=>p.shift===id);
      if(walkIn && opening?.eligible){
        const remaining=Math.min(market.remaining,Math.ceil(market.budget*opening.share/100)-opening.covers);
        this.resumeDining(id,restaurant.id,remaining,market.service.rush,opening.attraction);
      }else if(opening && !opening.covers && !this.db.prepare("SELECT 1 FROM opening_line WHERE shift_id=?").get(id)){
        let available=Math.min(Math.floor(5*opening.attraction),market.remaining,Math.ceil(market.budget*opening.share/100));
        for(const requested of [2,3]){
          const n=Math.min(available,requested);
          if(n>0 && this.roomForWalkIn(id,restaurant.id,n,Date.now(),true))this.createParty(id,"npc",null,n);
          available-=n;
        }
      }
      this.fillRoleQueues(id);
      return plan?.nearby??[];
    });
    if(this.fixtureRivals)for(const neighbor of nearby)this.openShift(String(neighbor.id),null);
  }

  // An idle venue has no live tickets to replay. Reconstruct a handful of
  // tables once, in the admission transaction. Don't tick the district,
  // backdate wages or run an unattended kitchen while the room is unloaded.
  private resumeDining(shift:string,house:string,remaining:number,rush:boolean,attraction:number){
    // Only the public service clock predates activation. Payroll, last
    // seating, expiry of unjoined previews and shift loot use opened_at.
    const now=Date.now();
    const quarter=15*60_000;
    this.db.prepare("UPDATE service_shifts SET dining_since=? WHERE id=?").run((Math.floor(now/quarter)-1)*quarter,shift);
    if(remaining<1)return;
    const layout=getLayout(this.db,this.registry,house,false);
    const tables=freeTables(this.db,shift,layout,this.registry.furnitureById);
    const sizes=[2,3,1,2,4,2];
    const count=Math.min(sizes.length,Math.floor(tables.length/2),Math.ceil((rush?2:1)*(1+tables.length/20)*attraction));
    const servers=new Map(this.coworkers.roster(shift,house,this.crewSlots(shift))
      .filter(person=>person.roleId==="server" || person.roleId==="bartender").map(person=>[npcServerId(person.slot),person.name]));
    for(let i=0;i<count && remaining>0;i++){
      const size=Math.min(remaining,sizes[i]!);
      if(!this.roomForWalkIn(shift,house,size,now,true))break;
      const age=Math.min(MAX_EXISTING_VISIT_MS,30_000+(count-i-1)*90_000);
      const party=this.createParty(shift,"npc",null,size,undefined,undefined,{at:now-age,section:(i+.5)/count});
      if(!party)break;
      remaining-=size;
      this.resumeTable(party,now-age,now,servers);
    }
  }

  private resumeTable(party:string,seated:number,now:number,servers:Map<string,string>){
    // Record prior milestones without grading work, granting XP, soiling
    // equipment or faking a paid check. New jobs use the actual live clock.
    const host=this.db.prepare(`UPDATE service_tasks SET state='completed',created_at=?,updated_at=?,completed_at=?
      WHERE party_id=? AND activity_id=? AND state='open'`).run(seated,seated,seated,party,PARTY_CHAIN[0]!);
    if(!host.changes)return;
    this.advanceParty(party,PARTY_CHAIN[0]!);
    const npcId=String(this.db.prepare("SELECT server_id FROM host_rotation WHERE party_id=?").get(party)?.server_id);
    const npcName=servers.get(npcId);
    if(!npcName)return;
    const ready=seated+90_000;
    const complete=(activity:string,from:number,at:number)=>{
      const task=this.db.prepare(`SELECT * FROM service_tasks WHERE party_id=? AND activity_id=? AND state='open'
        AND json_extract(context_json,'$.barRound') IS NOT 1 ORDER BY rowid LIMIT 1`)
        .get(party,activity) as any;
      if(!task)return false;
      const context=JSON.parse(task.context_json);
      if(activity==="server-contextual-greeting"){
        context.orderedAt=ready;
        recordGreeting(this.db,party,npcId,npcName,seated);
        context.drinkReadyAt=ready;
        if(ready>now){
          this.pauseForMenus(task,context,seated,0,[]);
          return false;
        }
      }
      if(activity===BEVERAGE)Object.assign(context,{servedOrder:1,drinkOrderedAt:ready});
      // Preserve the actual menu, orders and assigned server for the POS.
      const history=context.conversation?Array.from({length:phaseCount(task,context)},(_,phase_index)=>({
        npc:true,npcId,npcName,at,order:orderLine(visualChallenge({...task,phase_index},context),context,undefined,false,{by:npcId,at})
      })):[];
      this.db.prepare(`UPDATE service_tasks SET state='completed',created_at=?,updated_at=?,completed_at=?,
        history_json=?,context_json=? WHERE id=?`)
        .run(from,at,at,JSON.stringify(history),JSON.stringify(context),task.id);
      this.advanceParty(party,activity,context);
      return true;
    };
    if(!complete("server-contextual-greeting",seated,ready) || !this.walkToWork || now-ready<60_000)return;
    // Prepared soft drinks can already be on the table. Bar orders must
    // still go through the live stock, ID checks and pickup workflow.
    while(complete(BEVERAGE,ready,ready+30_000)){
      if(!complete("server-delivery-seat-match",ready+30_000,ready+60_000))break;
    }
    if(now-ready>=180_000)complete("server-seat-order",ready+60_000,now);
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
        openedAt: row.dining_since??row.opened_at,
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
      openedAt: row.dining_since??row.opened_at,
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
    // Resuming an existing session must not release a duty slot, repay XP,
    // reset the dining timer or spawn another party.
    if(body.resume===true){
      const p=this.db.prepare(`SELECT role_id,duty_slot_id FROM shift_presences WHERE
        service_shift_id=? AND character_id=? AND kind=? AND left_at IS NULL`).get(shiftId,account.characterId,kind);
      if(!p)throw new ApiError(409,"The previous visit ended.");
      const {view:snapshot}=this.arrivalView(shiftId,account.characterId);
      return {timedService:this.timedService,shiftId,uses:uses(this.db,account.characterId,shiftId),
        restaurantId:shift.restaurant_id,kind,roleId:p.role_id,dutySlotId:p.duty_slot_id,snapshot};
    }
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
        if (!slot && roleId==="bartender" && !houseBarWells(this.db,this.registry,String(restaurant.id)).length)
          throw new ApiError(409,"This restaurant needs a working bar with clear access on both sides.");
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
        const existingParty=currentParty(this.db,shiftId,account.characterId);
        partyId = existingParty ?? this.createParty(shiftId, "player", account.characterId, Math.max(1, Math.min(16, Number(body.partySize) || 2)));
        if(!existingParty && partyId && this.timedService && !this.rehearsal && (this.walkToWork || body.dineIn===true))
          beginVisit(this.db,this.registry,String(shift.restaurant_id),String(partyId));
      }
      this.db.prepare(`INSERT INTO shift_presences
        (service_shift_id, character_id, kind, role_id, duty_slot_id, position_x, position_y, joined_at, last_seen_at, left_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, NULL)
        ON CONFLICT(service_shift_id, character_id) DO UPDATE SET kind = excluded.kind, role_id = excluded.role_id, duty_slot_id = excluded.duty_slot_id, position_x = excluded.position_x, position_y = excluded.position_y, elevation=0, joined_at = excluded.joined_at, last_seen_at = excluded.last_seen_at, away_from_table=0, left_at = NULL`)
        .run(shiftId, account.characterId, kind, roleId, dutySlotId, spawn.x, spawn.y, now, now);
      if(kind==="guest" && prior?.kind==="guest" && prior.away_from_table && prior.left_at===null)
        this.db.prepare(`UPDATE shift_presences SET away_from_table=1,position_x=?,position_y=?,elevation=?
          WHERE service_shift_id=? AND character_id=?`)
          .run(prior.position_x,prior.position_y,prior.elevation,shiftId,account.characterId);
      if(kind==="guest" && prior?.kind==="employee" && prior.left_at===null)
        this.handOffService(shiftId,now,true);
      if(this.timedService && !this.rehearsal && kind==="employee"){
        if(this.walkToWork && shift.state==="open" && shift.service_mode!=="training")
          this.db.prepare("UPDATE service_shifts SET manual_close=1,crew_handoff=0,closes_at=? WHERE id=?")
            .run(now+SERVICE_HOUR,shiftId);
        clockInHands(this.db,shiftId,account.characterId,shift.service_mode==="prep"?Math.max(now,shift.opened_at+PREP_MS):now);
        interruptWash(this.db,shiftId,account.characterId,now);
      }
      this.bump(shiftId);
    });
    // The joining client gets an immediate view below. Everyone else can
    // receive all arrivals and departures together on the next room tick.
    if(!this.clockedTicks)this.emitSnapshot(shiftId);
    const guestRestriction=kind==="guest"?this.assessVisit(account,kind,restaurant).restriction:"";
    const {view:snapshot}=this.arrivalView(shiftId,account.characterId);
    return { timedService:this.timedService,shiftId, carXp, uses:uses(this.db,account.characterId,shiftId), restaurantId: shift.restaurant_id, kind, roleId, dutySlotId, partyId, guestRestriction, snapshot };
  }

  arrivalView(shift:string,character:string){
    const read=()=>{
      const frame=this.snapshot(shift);
      return {frame,view:this.view(frame,character)};
    };
    return this.clockedTicks?transaction(this.db,read):read();
  }

  private expirePresence(current:any,now:number,releaseAt:number):void {
    transaction(this.db,()=>this.releasePresence(current,releaseAt));
    reportLinkIssue("shift.presence","expired",0,now-Number(current.last_seen_at));
  }

  private releasePresence(current:any,now:number): void {
    const shiftId=current.service_shift_id;
    if(this.walkToWork)returnStock(this.db,shiftId,current.character_id);
    if(this.walkToWork && current.kind==="employee")releaseSides(this.db,shiftId,now,current.character_id);
    if(this.managerCalls.get(shiftId)?.by===current.character_id)this.managerCalls.delete(shiftId);
    this.motion.leave(shiftId,current.character_id);
    this.bottleLoads.delete(current.character_id);
    if(current.ice_pail)this.db.prepare("UPDATE shift_presences SET ice_pail=NULL WHERE service_shift_id=? AND character_id=?").run(shiftId,current.character_id);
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
    this.db.prepare("UPDATE shift_presences SET left_at = ?, last_seen_at = ?, serving_tray=NULL, tray_at=NULL WHERE service_shift_id = ? AND character_id = ?")
      .run(now,now,shiftId,current.character_id);
    this.db.prepare("UPDATE bar_glasses SET status='waiting',well=NULL,mixer=NULL,started=NULL WHERE shift_id=? AND mixer=? AND status='mixing'")
      .run(shiftId,current.character_id);
    this.db.prepare("DELETE FROM bar_prepared WHERE shift_id=? AND mixer=? AND slot IS NULL").run(shiftId,current.character_id);
    this.unclaim(shiftId,current.character_id);
    this.bump(shiftId);
  }

  heartbeat(account:AuthenticatedAccount,shiftId:string) {
    touchPresence(this.db).run(Date.now(),shiftId,account.characterId,Date.now()-1000);
  }

  practice(account:AuthenticatedAccount,body:Record<string,unknown>) {
    return practice(this.db,this.registry,account.characterId,body,shiftId=>{
      this.rounds.cancel(shiftId,account.characterId);
      this.moveIntents.delete(shiftId+":"+account.characterId);
      this.emitSnapshot(shiftId);
    },this.walkToWork && !this.rehearsal);
  }

  leave(account: AuthenticatedAccount, shiftId: string, clockingOut=true): void {
    this.expireVisits(Date.now(),shiftId);
    // A deliberate exit frees an unpaid table. A socket interruption keeps
    // it and the guest can reconnect without ordering or paying twice.
    if(clockingOut){
      const open=currentParty(this.db,shiftId,account.characterId);
      if(open && this.db.prepare(`SELECT 1 FROM dining_visits WHERE party_id=? AND stage NOT IN ('paid','closed')
        AND EXISTS(SELECT 1 FROM shift_presences WHERE service_shift_id=? AND character_id=? AND kind='guest' AND left_at IS NULL)`)
          .get(open,shiftId,account.characterId) && !transaction(this.db,()=>leaveSeat(this.db,open,account.characterId,this.issueFor(shiftId,open)))){
        this.expireVisits(Date.now(),shiftId,open);
        if(!this.clockedTicks)this.emitSnapshot(shiftId);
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
    const now=Date.now();
    transaction(this.db, () => {
      this.releasePresence(current,now);
      if(clockingOut)rollShiftLoot(this.db,this.registry,shiftId,account.characterId);
      if(current.kind==="employee")this.handOffService(shiftId,now,clockingOut);
    });
    this.moveIntents.delete(`${shiftId}:${account.characterId}`);
    if(clockingOut && this.estimateRivals && this.db.prepare(`SELECT 1 FROM service_shifts s JOIN restaurants r ON r.id=s.restaurant_id
      WHERE s.id=? AND s.state='open' AND s.manual_close=0 AND r.is_npc=1 AND s.closes_at>?
      AND NOT EXISTS(SELECT 1 FROM shift_presences WHERE service_shift_id=s.id AND left_at IS NULL)`).get(shiftId,Date.now())){
      this.closeShift(shiftId);
      return;
    }
    if(!this.advanceClosing(shiftId) && !this.clockedTicks)this.emitSnapshot(shiftId);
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
    // Consecutive diners see the same waiter positions. Every order still
    // re-reads its own revision, cash, stock and bill in its transaction.
    let waiters:WaiterFrame|undefined;
    const reads:FrameReads={floors:new Map(),waiters:()=>waiters??=this.waiterFrame(shiftId)};
    const timeline=packets.flatMap(({account,commands},packet)=>
      commands.map((command,index)=>({account,command,packet,index})));
    timeline.sort((a,b)=>a.command.issuedAt-b.command.issuedAt);
    this.batchShift=shiftId;
    try {
      for(const {account,command,packet,index} of timeline){
        try {
          if(command.shiftId!==shiftId)throw new ApiError(400,"Invalid shift for this input.");
          if(command.type!=="move"){
            reads.floors.clear();
            delete reads.bodies;
          }
          // Only claims and initial greetings can retain a layout. A direct
          // task action checks its actual activity and phase below.
          const direct=command.type==="task.action" && command.payload?.courseLines===undefined && command.payload?.pours===undefined;
          if(command.type!=="task.claim" && !direct)delete reads.workLayout;
          if(command.type!=="guest.course")waiters=undefined;
          const result=serverTiming.input(command.type,()=>this.handleCommand(account,command,command.issuedAt,reads));
          replies[packet]![index]={commandId:command.id,result};
        } catch (error) {
          waiters=undefined;
          delete reads.bodies;
          delete reads.workLayout;
          // Command IDs, types and payloads all originate with the sender.
          replies[packet]![index]={commandId:command.id,error:playerError("live.command",error)};
        }
      }
      return replies;
    } finally {
      this.batchShift="";
      if(publish)this.emitSnapshot(shiftId);
    }
  }

  handleCommand(account: AuthenticatedAccount, command: CommandEnvelope, inputAt=Date.now(),reads?:FrameReads): Record<string, unknown> {
    // A click just before last call still belongs to service even if the
    // collection window ends after close. Never reopen an already closed shift.
    this.updateCalendar(inputAt);
    if (!command.id || command.id.length > 100) throw new ApiError(400, "Every command needs a bounded idempotency id.");
    const shiftId = String(command.shiftId ?? "");
    const departed=this.expireVisits(inputAt,shiftId);
    const closing=this.advanceClosing(shiftId,inputAt);
    if(reads && (departed || closing))delete reads.bodies;
    const shift=activeShift(this.db, shiftId);
    const current = presence(this.db, shiftId, account.characterId);
    this.heartbeat(account,shiftId);
    const cached = recordedCommand(this.db).get(account.characterId, command.id) as any;
    if (cached) return json(cached.result_json, {});
    // A landing is a usable floor. The inclined section between landings
    // is never a workstation. Absolute legacy move requests carry no height.
    if(current.elevation>0 && (command.type==="move" && !command.payload?.runs ||
        current.elevation%3!==0 && (/^(floor|kitchen|hygiene|host|table|task|bar|lighting|guest|timer)\./.test(command.type) ||
          command.type==="manager.visit")))
      throw new ApiError(409,"Step onto a landing first.");
    // Players can coordinate during prep, closed training and cleanup.
    // A private message never advances service, claims work or moves anyone.
    if(command.type==="social.dm" || command.type==="social.mute"){
      const response=socialCommand(this.db,shiftId,account.characterId,command.id,command.type,command.payload??{});
      this.emitSnapshot(shiftId);
      return response;
    }
    if (this.cookingShifts.has(shiftId)) this.expirePans(shiftId,Date.now(),undefined,inputAt);
    const prepping=(command.type==="kitchen.portion" || command.type==="kitchen.prep" ||
      command.type==="kitchen.side" && command.payload?.action) && shift.service_mode==="prep";
    const planning=shift.service_mode==="prep" && (
      ["bar.ice","bar.restock","shift.seating","host.block","manager.assign","manager.stock","floor.tool","floor.tray","floor.stock","floor.restroom","hygiene.wash","shift.door","shift.close","lighting.set"].includes(command.type) ||
      ["task.claim","task.action","task.release"].includes(command.type) && this.db.prepare(`SELECT 1 FROM service_tasks
        WHERE service_shift_id=? AND id=? AND context_json->>'surface' IN ('restroom','restroom-supplies')`)
        .get(shiftId,String(command.payload?.taskId??"")));
    if(shift.service_mode!=="open" && !prepping && !planning && command.type!=="move" && !command.type.startsWith("timer."))
      throw new ApiError(409,"Service is closed. Use Training or the supply closet.");
    if(shift.state==="closing" && command.type.startsWith("guest."))throw new ApiError(409,"Service has ended.");
    if(current.kind==="guest" && ["guest.challenge","guest.reorder"].includes(command.type) &&
      this.db.prepare("SELECT 1 FROM dining_visits WHERE party_id=?").get(currentParty(this.db,shiftId,account.characterId)??null))
      throw new ApiError(409,"Order from your table’s menu.");
    if((command.type.startsWith("task.") || command.type.startsWith("bar.") || command.type.startsWith("kitchen.") ||
      command.type.startsWith("manager.") || command.type.startsWith("floor.") || command.type.startsWith("table.") || command.type==="hygiene.wash" || command.type==="lighting.set" || command.type.startsWith("host.") || command.type==="move") &&
      this.db.prepare("SELECT 1 FROM training_tables WHERE character_id=?").get(account.characterId))
      throw new ApiError(409,"Stand up before returning to live work.");
    const payload = command.type==="kitchen.side"?{...command.payload}:command.payload ?? {};
    let result: Record<string, unknown>;
    const cookKey=shiftId+":"+account.characterId;
    if(current.ice_pail && command.type!=="bar.ice" && command.type!=="bar.release" &&
        /^(bar|floor|kitchen|task|table|hygiene|host)\./.test(command.type))
      throw new ApiError(409,"Pour or empty your bucket before starting another job.");
    if(command.type!=="bar.ice" && command.type!=="bar.restock" && command.type!=="move" && !command.type.startsWith("timer."))
      this.bottleLoads.delete(account.characterId);
    if(this.timedService && !this.rehearsal && current.kind==="employee" &&
      !(command.type==="bar.ice" && ["drop","cancel"].includes(String(payload.operation))) &&
      !["move","bar.release","task.release","kitchen.leave","shift.door","shift.close"].includes(command.type) &&
      !(["floor.tool","floor.tray"].includes(command.type) && payload.operation==="return"))
      requireFit(this.db,shiftId,account.characterId,inputAt);
    if(this.motion.recent(shiftId,account.characterId,inputAt) &&
      ["task.action","task.claim","floor.check","floor.pickup","floor.discard","floor.stock","floor.unload","floor.pour","floor.tray","floor.restroom","table.serve","table.checkin","table.resolve","table.redirect","lighting.set","host.block"].includes(command.type))
      throw new ApiError(409,"Regain your footing first.");
    if(this.timedService && !this.rehearsal && current.kind==="employee" &&
      (command.type.startsWith("kitchen.") || command.type.startsWith("task.") ||
       command.type.startsWith("floor.") || command.type==="lighting.set" || command.type.startsWith("host.") || command.type==="manager.visit" || command.type.startsWith("table.")) &&
      hands(this.db,shiftId,account.characterId,inputAt).washingUntil)
      throw new ApiError(409,"Finish washing or move to cancel.");
    if(this.walkToWork && current.kind==="employee" &&
      (["task.action","task.claim","floor.pickup","floor.pour","floor.tool","floor.tray","floor.restroom","table.serve","hygiene.wash"].includes(command.type)
        || (command.type.startsWith("kitchen.") && command.type!=="kitchen.leave")) && stockCarry(this.db,shiftId,account.characterId))
      throw new ApiError(409,"Stock the drawer or return the crate to the walk-in first.");
    if(this.walkToWork && current.kind==="employee" && command.type!=="kitchen.side" && command.type!=="kitchen.leave" &&
      (command.type.startsWith("kitchen.") || command.type.startsWith("task.") || command.type.startsWith("table.") ||
       command.type.startsWith("floor.") || command.type==="hygiene.wash") &&
      carriedSide(this.db,shiftId,account.characterId))
      throw new ApiError(409,"Store the batch or return it to the original station first.");
    if(current.tray_at && ["table.serve","floor.discard","floor.pickup"].includes(command.type))
      throw new ApiError(409,"Pick up the tray you set down first.");
    if(current.serving_tray && !current.tray_at && (command.type==="floor.stock" && payload.action==="pick" ||
      command.type==="floor.tool" && payload.operation==="take" || command.type==="kitchen.side" && payload.action==="pickup"))
      throw new ApiError(409,"Put down your tray at the pass or drinks station first.");
    if(["move","floor.check","task.claim","kitchen.leave"].includes(command.type))this.atGrill.delete(cookKey);
    // Starting heat, switching pans and quick turns are separate commands
    // from a claim. Validate the current position again, even with a live UI.
    let nearbyRanges:Set<string>|undefined;
    if(this.walkToWork && !this.rehearsal && current.kind==="employee" &&
      ["kitchen.start","kitchen.focus","kitchen.turn","kitchen.flip","kitchen.check","kitchen.side","kitchen.portion","kitchen.prep"].includes(command.type)){
      const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
      const side=command.type==="kitchen.side"?payload.action:undefined;
      const prep=command.type==="kitchen.portion" || command.type==="kitchen.prep" || side==="prep" || side==="begin";
      // A pickup belongs to the appliance that holds the pan, even if a
      // second cook opens a different oven after the batch was started.
      const pan=side==="finish"?
        this.db.prepare(`SELECT b.grill_id AS burnerObjectId,o.definition_id AS station FROM side_batches b
          JOIN object_instances o ON o.id=b.grill_id WHERE b.shift_id=? AND b.id=?`)
          .get(shiftId,String(payload.id??"")):
        ["kitchen.focus","kitchen.turn","kitchen.flip","kitchen.check","kitchen.side"].includes(command.type) ?
        this.db.prepare(`SELECT json_extract(context_json,'$.burnerObjectId') AS burnerObjectId FROM service_tasks
          WHERE service_shift_id=? AND id=? AND state='claimed'`)
          .get(shiftId,String(payload.taskId??"")):undefined;
      const ovenId=side==="bake"?payload.applianceId:side==="finish"?pan?.burnerObjectId:undefined;
      if(side==="pickup" || side==="return"){
        if(side==="pickup" && (handsBusy(this.db,shiftId,account.characterId) ||
            carriedDishes(this.db,shiftId).some(t=>t.workerId===account.characterId) ||
            this.db.prepare("SELECT 1 FROM floor_tools WHERE shift_id=? AND worker=?").get(shiftId,account.characterId)))
          throw new ApiError(409,"Free your hands before picking up a side pan.");
        const source=this.db.prepare(`SELECT COALESCE(m.source_id,b.grill_id) id FROM side_batches b
          LEFT JOIN side_handling m ON m.pan_id=b.id WHERE b.shift_id=? AND b.id=?`).get(shiftId,String(payload.id??""));
        if(!source?.id)throw new ApiError(409,"Choose an available pan.");
        markWorkPoints(layout,this.registry);
        const stop=workStop(layout,this.registry,"",{},0,String(source.id));
        if(!stop || !near(current,stop,layout))throw new ApiError(409,"Walk to the original station first.");
        nearbyRanges=new Set([String(source.id)]);
      }else if(side==="begin" || side==="prep"){
        markWorkPoints(layout,this.registry);
        const counter=workStop(layout,this.registry,"prep",{},0);
        const id=counter && (counter.objectIds??[counter.objectId]).find(id=>{
          if(payload.applianceId!==undefined && payload.applianceId!==id)return false;
          const stop=workStop(layout,this.registry,"",{},0,id);
          return stop && near(current,stop,layout);
        });
        if(!id)throw new ApiError(409,"Walk to the prep counter.");
        payload.applianceId=id;
      }else if(side==="store"){
        markWorkPoints(layout,this.registry);
        const stop=workStop(layout,this.registry,"",{},0,String(payload.applianceId??""));
        if(!stop || !near(current,stop,layout))throw new ApiError(409,"Walk to the bain-marie.");
      }else if(side==="relief"){
        // A cook can leave a bowl for relief after stepping away.
      }else if(side==="bake" || pan?.station==="convection-oven"){
        requireWorkPosition(this.db,this.registry,current,layout,{},{burnerObjectId:ovenId},"bake",true);
        nearbyRanges=new Set([String(ovenId)]);
      }else{
        if(!prep)nearbyRanges=burnersInReach(this.registry,current,layout);
        requireWorkPosition(this.db,this.registry,current,layout,{},pan??{},prep?"prep":"sear",true,nearbyRanges);
      }
    }
    switch (command.type) {
      case "floor.restroom": {
        if(current.kind!=="employee" || !this.timedService || !this.walkToWork || this.rehearsal || shift.state!=="open")
          throw new ApiError(403,"Live staff only.");
        const surface=payload.surface;
        if(surface!=="restroom" && surface!=="restroom-supplies")throw new ApiError(400,"Choose cleaning or supplies.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        markWorkPoints(layout,this.registry);
        if(!atRestroomSink(current,layout))throw new ApiError(409,"Walk to the restroom sink.");
        result=transaction(this.db,()=>{
          const work=restroomWork(this.db,String(shift.restaurant_id),surface);
          if(!work)throw new ApiError(409,surface==="restroom"?"The restroom is already clean.":"The dispensers are full.");
          const taskId=this.offerWipe(shiftId)(surface,work.name);
          return {...this.claimTask(account,current,shiftId,{taskId,visual:true},inputAt),restroomService:true};
        });
        break;
      }
      case "hygiene.wash": {
        if(!this.timedService || this.rehearsal || shift.state!=="open")throw new ApiError(409,"Wash during live service.");
        if(carriedDishes(this.db,shiftId).some(t=>t.workerId===account.characterId))
          throw new ApiError(409,"Drop the bus tub at the dish pit first.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        if(this.walkToWork)markWorkPoints(layout,this.registry);
        result=transaction(this.db,()=>washHands(this.db,this.registry,current,layout,Math.max(current.joined_at,inputAt),this.offerWipe(shiftId)));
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
          if(payload.target!=="dumpster" || !atDumpster(current,layout))
            throw new ApiError(409,"Take the bag outside to the dumpster.");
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
      case "floor.tray": {
        if(current.kind!=="employee" || !this.walkToWork || !this.timedService || this.rehearsal)
          throw new ApiError(403,"Live staff only.");
        if(carriedDishes(this.db,shiftId).some(t=>t.workerId===account.characterId))
          throw new ApiError(409,"Drop the bus tub at the dish pit first.");
        result=handleServingTray(this.db,this.registry,current,this.workLayout(shiftId,reads),payload);
        this.rounds.cancel(shiftId,account.characterId,true);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "floor.tool": {
        if(carriedDishes(this.db,shiftId).some(t=>t.workerId===account.characterId) && payload.operation==="take")
          throw new ApiError(409,"Drop the bus tub at the dish pit first.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        if(this.walkToWork)markWorkPoints(layout,this.registry);
        result=handleTool(this.db,current,layout,payload.tool,payload.operation,!!this.coworkers.mopHolder(shiftId));
        this.rounds.cancel(shiftId,account.characterId,true);
        break;
      }
      case "floor.stock": {
        if(current.kind!=="employee" || !this.walkToWork || this.rehearsal || !this.timedService || shift.state!=="open")
          throw new ApiError(403,"Restock during prep or service.");
        const house=String(shift.restaurant_id),worker=account.characterId;
        const layout=getLayout(this.db,this.registry,house,false);
        result=transaction(this.db,()=>{
          receive(this.db,house,Date.now());
          if(payload.action==="drop"){
            const carry=stockCarry(this.db,shiftId,worker);
            if(!carry)throw new ApiError(409,"Pick up a crate in the walk-in.");
            const kind=carry.kind==="protein"?"sear":"prep";
            if(kind==="prep" && !workStop(layout,this.registry,kind,{},0))throw new ApiError(409,"No prep counter is available.");
            requireWorkPosition(this.db,this.registry,current,layout,{phase_index:0},{},kind,true);
            const stocked=dropStock(this.db,house,shiftId,worker);
            this.bump(shiftId);
            return {stocked};
          }
          if(recoverySpot(layout,Number(current.position_x),Number(current.position_y),Number(current.elevation))!=="walkIn")
            throw new ApiError(409,"Move closer to the walk-in.");
          if(payload.action==="return"){
            returnStock(this.db,shiftId,worker);
            this.bump(shiftId);
            return {returned:true};
          }
          if(payload.action!=="pick" || (payload.kind!=="protein" && payload.kind!=="produce") ||
            typeof payload.item!=="string" || typeof payload.count!=="number" || !Number.isSafeInteger(payload.count) || payload.count<1)
            throw new ApiError(400,"Choose an item and a quantity.");
          if(carriedDishes(this.db,shiftId).some(t=>t.workerId===worker) ||
             this.db.prepare("SELECT 1 FROM floor_tools WHERE shift_id=? AND worker=?").get(shiftId,worker) ||
             this.db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=? AND state='claimed'
               AND (activity_id<>'cook-heat-control' OR json_extract(context_json,'$.panAt') IS NULL)`).get(shiftId,worker))
            throw new ApiError(409,"Set down what you’re carrying first.");
          const carried=pickStock(this.db,house,shiftId,worker,payload.kind,payload.item,payload.count);
          this.bump(shiftId);
          return {stockCarry:carried};
        });
        this.emitSnapshot(shiftId);
        break;
      }
      case "lighting.set": {
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        result=setLighting(this.db,this.registry,shift.restaurant_id,current,layout,payload.level);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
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
      case "host.welcome": {
        if(this.rehearsal || !this.walkToWork || shift.state!=="open")throw new ApiError(409,"Live service only.");
        result=welcome(this.db,shiftId,current,getLayout(this.db,this.registry,shift.restaurant_id,false),payload,Date.now());
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "host.block": {
        if(current.kind!=="employee" || this.rehearsal)throw new ApiError(403,"Staff only.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        markWorkPoints(layout,this.registry);
        if(this.walkToWork && !(layout.objects as {id:string;definitionId:string}[]).some(obj=>{
          if(obj.definitionId!=="host-stand")return false;
          const station=workStop(layout,this.registry,"",{},0,obj.id);
          return station && near(current,station,layout);
        }))throw new ApiError(409,"Move closer to the host stand.");
        result=setTableBlock(this.db,shiftId,diningTables(layout,this.registry.furnitureById),payload);
        this.bump(shiftId);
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
      case "kitchen.flip":
      case "kitchen.side":
      case "kitchen.check":
        if(current.kind!=="employee" || shift.state!=="open")throw new ApiError(409,"Use an active pan.");
        if(command.type==="kitchen.side" && payload.action!==undefined){
          if(!this.timedService || !this.walkToWork || this.rehearsal)throw new ApiError(409,"Prepare sides during a live shift.");
          result={sidePan:makeSide(this.db,this.registry,shiftId,account.characterId,payload,inputAt,nearbyRanges)};
          if(payload.action==="store")this.refillCleanup(shiftId);
          if(payload.action==="start" || payload.action==="prep")
            useStation(this.db,String(shift.restaurant_id),payload.action==="prep"?"prep":"grill",this.offerWipe(shiftId));
        }else result=tendPan(this.db,shiftId,account.characterId,payload,inputAt,command.type);
        this.bump(shiftId);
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
          if(this.leavePans(shiftId,account.characterId))this.bump(shiftId);
        } else if (command.type==="kitchen.focus") {
          // Editing focus is atomic. Both slots keep their original stove,
          // claim clock, heating rate and sensing roll, even across retries.
          result=transaction(this.db,()=>{
            const owned=this.db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=?
              AND owner_role_id='cook' AND state='claimed' AND claimed_by_character_id=?`);
            const source=owned.get(String(payload.from??""),shiftId,account.characterId);
            const target=this.db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=?
              AND owner_role_id='cook' AND state='claimed'`).get(String(payload.taskId??""),shiftId);
            if(!target || target.phase_index!==payload.phase || source?.id===target.id ||
              (payload.from!==undefined && (!source || source.phase_index!==payload.fromPhase)))
              throw new ApiError(409,"Choose another unattended pan.");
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
            this.switchWork(shiftId,account.characterId,String(target.id));
            this.takePan(target,ctx,current,true);
            const challenge=visualChallenge(target as any,ctx);
            return {taskId:target.id,focused:true,panActive:true,challenge:recipeForClient(challenge),
              applianceId:ctx.burnerObjectId,position:ctx.burnerPosition,
              ...(challenge.recipe?.portion?{portion:challenge.recipe.portion}:{}),
              panScale:panScale(challenge),panLabel:ctx.panLabel,rotation:ctx.panRotation??0,heatedMs:Math.max(0,Date.now()-ctx.panAt)};
          });
          this.cookingShifts.add(shiftId);
          if(this.batchShift)this.bufferedCooks.add(cookKey);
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
          // A quick turn can collect another cook's idle pan. Roll back the
          // transfer too if the click, position or timing is invalid.
          result=transaction(this.db,()=>{
            const pan=this.db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=?
              AND owner_role_id='cook' AND state='claimed' AND json_extract(context_json,'$.panAt') IS NOT NULL`)
              .get(String(payload.taskId??""),shiftId);
            if(pan){
              const ctx=JSON.parse(String(pan.context_json));
              if(!ctx.panAttended)this.switchWork(shiftId,account.characterId,String(pan.id));
              this.takePan(pan,ctx,current,false);
            }
            return this.actOnTask(account,current,shiftId,payload,true,undefined,inputAt);
          });
          this.rounds.cancel(shiftId,account.characterId);
          break;
        }
        this.emitSnapshot(shiftId);
        break;
      }
      case "guest.table": {
        if(current.kind!=="guest" || current.away_from_table)throw new ApiError(403,"Use your own table to invite another diner.");
        const answer=transaction(this.db,()=>{
          const result=tableAction(this.db,this.registry,shiftId,account.characterId,payload,party=>{
            // Free the old table without signing its guest out of the room.
            closeVisit(this.db,party);
            this.db.prepare("UPDATE parties SET guest_character_id=NULL WHERE id=?").run(party);
            this.expireVisits(Date.now(),shiftId,party);
          });
          recordCommand(this.db,shiftId,account.characterId,command,result);
          this.bump(shiftId);
          return result;
        });
        this.emitSnapshot(shiftId);
        return answer;
      }
      case "guest.call": {
        if(current.kind!=="guest" || current.away_from_table)throw new ApiError(403,"Call from your table.");
        result=this.calls.request(shiftId,account.characterId,visitFor(this.db,shiftId,account.characterId),payload,inputAt);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "guest.seat": {
        if(current.kind!=="guest" || typeof payload.seated!=="boolean")throw new ApiError(403,"For dining guests only.");
        const v=visitFor(this.db,shiftId,account.characterId);
        if(!v || v.partyId!==payload.partyId || !v.tableObjectId || ["seating","paid","closed"].includes(v.stage)
          || inputAt>=v.admittedAt+VISIT_LIMIT_MS)throw new ApiError(409,"Your table is unavailable.");
        result={seated:payload.seated};
        if(payload.seated===!current.away_from_table)break;
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        markWorkPoints(layout,this.registry);
        const points=(layout.interactionPoints as Record<string,{x:number,y:number,elevation?:number}[]>)[v.tableObjectId]??[];
        const point=payload.seated?points.find(p=>near(current,{...p,label:v.tableLabel,reach:2.5},layout)):points[0];
        if(!point)throw new ApiError(409,payload.seated?"Walk back to "+v.tableLabel+" to sit down.":"No clear aisle at this table.");
        this.db.prepare(`UPDATE shift_presences SET away_from_table=?,position_x=?,position_y=?,elevation=?,direction_x=0,direction_y=0
          WHERE service_shift_id=? AND character_id=?`).run(Number(!payload.seated),point.x,point.y,point.elevation??0,shiftId,account.characterId);
        this.moveIntents.delete(shiftId+":"+account.characterId);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "move": {
        if(current.kind==="guest" && !current.away_from_table && this.db.prepare("SELECT 1 FROM dining_visits WHERE party_id=?").get(currentParty(this.db,shiftId,account.characterId)??null))
          throw new ApiError(409,"You’re at your table.");
        if (payload.runs) {
          // Commands are resolved synchronously in click order. Reuse the
          // on-foot roster during a run of steps and advance each body
          // immediately so the next walker collides with its new position.
          const bodies=this.walkToWork?(reads?reads.bodies??=this.people(shiftId):this.people(shiftId)):undefined;
          const nearby=bodies?.filter(p=>p.id!==account.characterId).concat(this.paths.get(shiftId));
          result=this.motion.apply(current,String(shift.restaurant_id),payload,inputAt,nearby,reads?.floors);
          if(reads && bodies && typeof result.x==="number" && typeof result.y==="number"){
            const body=bodies.find(p=>p.id===account.characterId);
            if(!body || result.impact || result.exhausted)delete reads.bodies;
            else {body.x=result.x;body.y=result.y;body.elevation=Number(result.elevation??0);}
          }
          if(result.impact)this.onImpact(shiftId,account.characterId,result.impact as Impact,result);
          if(result.exhausted)this.leaveWorkForBreak(shiftId,account.characterId);
          this.moveIntents.delete(shiftId+":"+account.characterId);
          this.rounds.cancel(shiftId,account.characterId);
        } else {
          if(this.motion.seq(shiftId,account.characterId))throw new ApiError(409,"Continue using ordered movement.");
          if(reads)delete reads.bodies;
          result=this.move(current,shiftId,account.characterId,payload);
        }
        if(current.kind==="employee" && this.timedService && !this.rehearsal && result.x!==undefined &&
          (payload.runs ? current.position_x!==result.x || current.position_y!==result.y : result.x || result.y)){
          interruptWash(this.db,shiftId,account.characterId,inputAt);
          this.bottleLoads.delete(account.characterId);
        }
        break;
      }
      case "table.redirect": {
        if(current.kind!=="employee" || shift.state!=="open" || !this.walkToWork || this.rehearsal)
          throw new ApiError(403,"Live staff only.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        markWorkPoints(layout,this.registry);
        result=redirectDelivery(this.db,this.registry,layout,current,String(payload.taskId??""),inputAt);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "bar.break":case "bar.ice":
      case "bar.resolve":case "bar.id":case "bar.order":case "bar.claim":case "bar.keep":case "bar.release":case "bar.restock":{
        if(current.kind!=="employee" || !this.walkToWork || this.rehearsal || shift.state!=="open")
          throw new ApiError(403,"Live staff only.");
        if(command.type!=="bar.release" && (this.motion.recent(shiftId,account.characterId,inputAt) ||
          hands(this.db,shiftId,account.characterId,inputAt).washingUntil || stockCarry(this.db,shiftId,account.characterId) ||
          carriedSide(this.db,shiftId,account.characterId)))
          throw new ApiError(409,"Finish what you’re carrying first.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        if(command.type==="bar.resolve")result=transaction(this.db,()=>{
          const {message,finished}=resolveShortage(this.db,this.registry,layout,current,shift.restaurant_id,payload,inputAt);
          if(finished)this.resumeBar(finished,JSON.parse(String(finished.context_json)));
          return {message,resolved:"shortage"};
        });
        else result=transaction(this.db,()=>{
          const reply=barCommand(this.db,this.registry,layout,current,shift.restaurant_id,
            command.type,payload,inputAt,(party,c)=>this.barTray(shiftId,party,c),this.bottleLoads);
          if("loose" in reply){
            const carrying=this.createTask(shiftId,"server-delivery-seat-match",null,null,reply.loose,118);
            this.takeGlass(shiftId,account.characterId,current,carrying,inputAt);
            return {kept:true,openPour:true,carrying};
          }
          if("carrying" in reply && reply.carrying)this.takeGlass(shiftId,account.characterId,current,reply.carrying,inputAt);
          if("handoff" in reply && reply.handoff){
            // One delivery record for guest drink state, checks and round progression.
            // Complete in this transaction, before a runner or NPC can see or claim it.
            const task=this.db.prepare(`UPDATE service_tasks SET state='completed',completed_at=?,updated_at=?,
              phase_index=1,score_total=100,action_count=1,history_json='[{"counterHandoff":true,"score":100}]'
              WHERE id=? AND service_shift_id=? AND state='open' RETURNING *`).get(inputAt,inputAt,reply.handoff,shiftId)!;
            this.finishTask(task,this.registry.activityById.get("server-delivery-seat-match"),null,100,inputAt,account.characterId);
          }
          return reply;
        });
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "table.receipt": {
        if(current.kind!=="employee" || shift.state!=="open" || !this.walkToWork || this.rehearsal)throw new ApiError(403,"Live staff only.");
        if(this.motion.recent(shiftId,account.characterId,inputAt))throw new ApiError(409,"Regain your footing first.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        if(!canUsePos(layout,this.registry,current,payload.objectId))throw new ApiError(409,"Use a POS terminal.");
        result=changeCheck(this.db,shiftId,account.characterId,payload,inputAt);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "kitchen.recook":
      case "table.resolve": {
        if(current.kind!=="employee" || shift.state!=="open" || this.rehearsal)throw new ApiError(403,"Live staff only.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        const replace=(c:Record<string,unknown>)=>{
          // Treat it as one independent replacement. The original meal and
          // its payment may still be in progress, especially on joined tables.
          const party=String(payload.partyId);
          const ticket={
            ...startMeal(c.menuId,c.course,inputAt,c.tomato),menuId:c.menuId,course:c.course??1,tomato:c.tomato??false,
            originalOrderedAt:c.originalOrderedAt??c.orderedAt??inputAt,sourceDinnerTray:c.dinnerTray,
            reorderStage:"call",calledAt:inputAt,answeredAt:inputAt,unitCents:0,requestSeat:c.requestSeat,
            orderedTemperature:c.orderedTemperature,servingRequest:c.servingRequest,
            board:c.board,servingDetails:c.servingDetails,orderSide:c.orderSide,omitTomato:c.omitTomato
          };
          if(c.extra)this.createTask(shiftId,"chef-plate-inspection",party,null,{
            ...ticket,reorderStage:"inspect",extra:c.extra,part:c.part,quantity:1,recook:true,orderCents:0,replacing:[c.requestPlate]
          },116);
          else this.remake({party_id:party,service_shift_id:shiftId},ticket,[Number(c.requestPlate)],0);
          this.refillCleanup(shiftId,party);
        };
        if(command.type==="kitchen.recook"){
          if(!this.walkToWork || !this.timedService || !atPass(this.registry,current,layout,payload.objectId))
            throw new ApiError(409,"Walk to the pass to request a recook.");
          result=passRecooks(this.db,shiftId,String(shift.restaurant_id),payload,replace);
          if(result.recookChoices)break;
        }else result=resolveRequest(this.db,this.registry,layout,current,payload,inputAt,replace);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "table.checkin": {
        if(current.kind!=="employee")throw new ApiError(403,"Staff only.");
        if(shift.state!=="open" || this.rehearsal)throw new ApiError(409,"Check in during live service.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        if(this.walkToWork)markWorkPoints(layout,this.registry);
        result=checkIn(this.db,this.registry,layout,current,String(payload.partyId??""),inputAt);
        this.leavePans(shiftId,account.characterId);
        this.rounds.cancel(shiftId,account.characterId,true);
        this.moveIntents.delete(cookKey);
        this.atGrill.delete(cookKey);
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      }
      case "manager.stock": {
        const house=String(shift.restaurant_id);
        if(!this.walkToWork || !this.timedService || this.rehearsal || shift.state!=="open" ||
           current.kind!=="employee" || !npcStaffEnabled(this.db,house))
          throw new ApiError(403,"Ask the manager while working a live shift.");
        const manager=this.coworkers.roster(shiftId,house,this.crewSlots(shiftId))
          .find(p=>p.slot===payload.slot && p.homeRoleId==="manager");
        const position=this.paths.get(shiftId).find(p=>p.id===payload.slot);
        if(!manager || !position || !near(current,{...position,label:"Manager",reach:4.5},getLayout(this.db,this.registry,house,false)))
          throw new ApiError(409,"Move closer to the manager to ask about stock.");
        const checked=checkNpcStock(this.db,house,shiftId,account.characterId,manager.name);
        if(checked.kitchenOrder || checked.ordered.length)this.bump(shiftId);
        result=checked;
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
          const hasBar=payload.roleId==="bartender" && this.walkToWork && !this.rehearsal &&
            houseBarWells(this.db,this.registry,house).length>0;
          result=this.coworkers.assign(shiftId,house,String(payload.slot),String(payload.roleId),hasBar);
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
        result=activate(this.db,account.characterId,shiftId,payload,party=>{
          retireDrinkTrays(this.db,inputAt,party);
          this.advanceParty(party,BEVERAGE);
        });
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
        break;
      case "floor.pour": {
        if(current.kind!=="employee" || !this.walkToWork || !this.timedService || this.rehearsal)
          throw new ApiError(403,"Use the drinks station on shift.");
        result=transaction(this.db,()=>{
          const tap=payload.stationId!==undefined || payload.line!==undefined?{
            station:payload.stationId,line:payload.line,layout:getLayout(this.db,this.registry,shift.restaurant_id,false)}:undefined;
          const context=startDrink(this.db,this.registry,shiftId,shift.restaurant_id,payload.drink,account.characterId,tap);
          if(context.roundId)this.coworkers.takeOver(shiftId,String(context.roundId));
          const id=this.createTask(shiftId,BEVERAGE,null,null,context);
          return {...this.claimTask(account,current,shiftId,{taskId:id,visual:true},inputAt),openDrink:!tap,tapStarted:!!tap};
        });
        break;
      }
      case "table.serve": {
        if(current.kind!=="employee")throw new ApiError(403,"Staff only.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        result=transaction(this.db,()=>{
          const id=String(payload.taskId??"");
          if(this.walkToWork && this.timedService && !this.rehearsal && shift.state==="open"){
            const food=exchangeMeal(this.db,this.registry,layout,current,id,String(payload.objectId??""),inputAt,
              task=>this.coworkers.carrying(shiftId,task));
            if(food){
              if(food.openMeal){
                this.coworkers.takeOver(shiftId,food.taskId);
                this.bump(shiftId);
              }
              return food;
            }
          }
          const {tray,ctx,party,match}=drinkDestination(this.db,this.registry,layout,current,id,String(payload.objectId??""));
          if(ctx.looseBar){
            const size=looseTable(this.db,shiftId,party);
            delete ctx.seatPlan;
            this.ensureDelivery(party,size,ctx);
            this.db.prepare("UPDATE service_tasks SET party_id=?,context_json=?,updated_at=? WHERE id=?")
              .run(party,JSON.stringify(ctx),inputAt,tray.id!);
            this.bump(shiftId);
            return {taskId:tray.id,partyId:party,openDrink:true};
          }
          if(!match){
            return {taskId:id,keptOnTray:true,guestMistake:{partyId:party,seat:1,kind:"order"},
              message:"Nobody here ordered that drink. It's still on your tray."};
          }
          const {row,c,count}=match;
          const ticket={...ctx,roundId:row.id,part:c.part,after:c.after,mainServedAt:c.mainServedAt,
            drinkOrderedAt:c.drinkOrderedAt??row.created_at,drinkSeats:c.drinkSeats,mealHandoff:c.mealHandoff,
            openingRound:c.openingRound,repeatDrink:c.repeatDrink,earlyRefill:c.earlyRefill,refillSeat:c.refillSeat,
            drinkId:c.drinkId,board:c.board,servingDetails:ctx.servingDetails??c.servingDetails};
          delete ticket.seatPlan;
          this.ensureDelivery(party,Number(row.size),ticket);
          if(c.drinkSeats)ticket.seatPlan.targets=c.drinkSeats;
          else if(count>1)ticket.seatPlan.targets=ticket.seatPlan.seats.map((s:{seat:number})=>s.seat);
          this.coworkers.takeOver(shiftId,String(row.id));
          this.db.prepare("UPDATE service_tasks SET party_id=?,context_json=?,updated_at=? WHERE id=?")
            .run(party,JSON.stringify(ticket),inputAt,tray.id!);
          this.bump(shiftId);
          return {taskId:tray.id,partyId:party,openDrink:true};
        });
        this.emitSnapshot(shiftId);
        break;
      }
      case "floor.discard": {
        if(current.kind!=="employee" || !this.walkToWork || !this.timedService || this.rehearsal)
          throw new ApiError(403,"Live staff only.");
        const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
        const bin=trashCans(this.db,shiftId,layout,this.registry).find(b=>b.id===payload.canId);
        if(!bin || !near(current,{...bin,reach:2.35,label:"Trash can"},layout))
          throw new ApiError(409,"Approach a trash can.");
        result=transaction(this.db,()=>{
          const first=discardTray(this.db,shiftId,account.characterId,String(payload.taskId??""),bin.id,inputAt);
          const {task}=first;
          const group=[first,...otherOnTray(this.db,shiftId,account.characterId,task.id,first.c.drinkRun)
            .map(row=>discardTray(this.db,shiftId,account.characterId,String(row.id),bin.id,inputAt))];
          let total=0;
          for(const ticket of group){
            this.replaceDiscarded(ticket,inputAt);
            total+=ticket.discarded;
          }
          this.refillCleanup(shiftId);
          this.bump(shiftId);
          return {taskId:task.id,canId:bin.id,discarded:total,message:"Tray emptied."};
        });
        this.emitSnapshot(shiftId);
        break;
      }
      case "floor.pickup":
        result=this.claimTask(account,current,shiftId,{taskId:payload.taskId,visual:true},inputAt,true);
        break;
      case "task.claim": result = this.claimTask(account, current, shiftId, payload,inputAt,false,reads); break;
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
      case "task.action":
        result=payload.courseLines!==undefined ? this.sendCourse(account,current,shiftId,payload,inputAt)
          :payload.pours===undefined ? this.actOnTask(account,current,shiftId,payload,false,undefined,inputAt,undefined,reads)
          : this.keepDrink(account,current,shiftId,payload,inputAt);
        break;
      case "guest.bite": {
        if(current.kind!=="guest" || current.away_from_table)throw new ApiError(403,"Eat at your own table.");
        result=biteFood(this.db,shiftId,account.characterId,payload,inputAt);
        if(result.ate){
          this.bump(shiftId);
          this.emitSnapshot(shiftId);
        }
        break;
      }
      case "guest.sip": {
        if(current.away_from_table)throw new ApiError(409,"Return to your table for your drink.");
        if(current.kind!=="guest")throw new ApiError(403,"Drink from your own seat.");
        result=transaction(this.db,()=>{
          const sip=sipDrink(this.db,shiftId,account.characterId,payload,inputAt);
          if(sip.drank)this.bump(shiftId);
          return sip;
        });
        if(result.drank)this.emitSnapshot(shiftId);
        break;
      }
      case "guest.course": {
        if(current.away_from_table)throw new ApiError(409,"Return to your table to order.");
        if(current.kind!=="guest")throw new ApiError(403,"Order from a guest seat.");
        result=this.placeCourse(shiftId,account.characterId,payload,reads?.waiters,command);
        this.emitSnapshot(shiftId);
        return result;
      }
      case "guest.reorder":
        if (current.kind!=="guest") throw new ApiError(403,"Only a seated guest can order more.");
        result = this.requestMore(account.characterId,shiftId,payload);
        break;
      case "guest.challenge": result = this.guestChallenge(account, current, shiftId, payload); break;
      default: throw new ApiError(400, "Unknown command type.");
    }
    if(command.type!=="move")recordCommand(this.db,shiftId,account.characterId,command,result);
    return result;
  }

  private guestSeats(party:string){
    const members=diners(this.db,party);
    return members.length?{guestSeats:members.filter(m=>m.leftAt===null).map(m=>({seat:m.seat,characterId:m.character}))}:{};
  }

  private issueFor(shift:string,party:string){
    return (activity:string,data:Record<string,unknown>)=>{
      setOrdering(this.db).run(activity,party);
      return this.createTask(shift,activity,party,null,{chainIndex:PARTY_CHAIN.indexOf(activity),...data},105);
    };
  }

  private placeCourse(shift:string,character:string,payload:Record<string,unknown>,frame:()=>WaiterFrame=()=>this.waiterFrame(shift),command?:CommandEnvelope){
    return transaction(this.db,()=>{
      const ordered=orderCourse(this.db,shift,character,payload,this.issueFor(shift,String(payload.partyId)),
        this.walkToWork?table=>visitServer(frame(),table,(slot,stop)=>this.paths.at(shift,slot,stop)):undefined);
      this.bump(shift);
      // A receipt and a paid order must survive a restart together. An
      // automatic selection has no client command to acknowledge.
      if(command)recordCommand(this.db,shift,character,command,ordered);
      return ordered;
    });
  }

  private automaticOrders(shift:string,now:number){
    for(const turn of this.diningTurns.expired(shift,now)){
      const frame=this.snapshot(shift);
      const {partyId,revision,character}=turn;
      // A manual order, departing waiter, disconnect or course change wins.
      if(this.diningTurns.deadline(shift,partyId,revision,character)!==turn.until)continue;
      const v=visitFor(this.db,shift,character);
      if(!v || v.partyId!==partyId || v.revision!==revision)continue;
      // Never spend for an absent tablemate. Wait through the ordinary
      // reconnect window, then decline their course without blocking service.
      const present=frame.presences.some(p=>p.characterId===character && p.kind==="guest" && !p.awayFromTable);
      const absentChoice=["starter","dessert","refill"].includes(v.stage)?{skip:true}:{course:"check"};
      for(const choice of present?defaultsForVisit(v):[absentChoice]){
        try{
          this.placeCourse(shift,character,{partyId,revision,...choice},()=>frame);
          break;
        }catch(e){
          // A main can be available for one but insufficient for the group.
          if(!(e instanceof ApiError && e.status===409 && choice.course==="main"))throw e;
        }
      }
    }
  }

  view(snapshot: Snapshot, characterId:string, stage:"view"|"dinerView"="view",knownMenu?:string) {
    return serverTiming.measure(stage,()=>this.buildView(snapshot,characterId,knownMenu));
  }

  // Only share queries with identical inputs during one synchronous broadcast.
  // Outside that stack a new view must see all intervening transactions.
  private publishing?:{frame:Snapshot;cache:Map<string,unknown>}|undefined;
  private buildView(snapshot: Snapshot, characterId:string,knownMenu?:string) {
    const cache=this.publishing?.frame===snapshot?this.publishing.cache:undefined;
    function shared<T>(key:string,read:()=>T):T{
      if(!cache)return read();
      if(!cache.has(key))cache.set(key,read());
      return cache.get(key) as T;
    }
    const presence=snapshot.presences.find(p=>p.characterId===characterId);
    const employee=presence?.kind==="employee"?presence:undefined;
    // Empty diner patches have no worker-only challenges, signals or rounds.
    // The mailbox and last visit are still personal, even after the table clears.
    const emptyDiner=presence?.kind==="guest" && !snapshot.parties.length && !snapshot.tasks.length;
    const staffRows=employee && cache?shared("staffRows",()=>({})):undefined;
    const learned=employee?ranks(this.db,characterId):undefined;
    const state=emptyDiner?{...snapshot}:this.rounds.view(forObserver(this.db,snapshot,characterId,staffRows,learned),
      characterId,read=>shared("checkSpots",read));
    if(emptyDiner)delete state.floorHints;
    const inTransit=(id:string)=>this.coworkers.carrying(String(state.shift.id),id);
    state.tasks=state.tasks.filter(t=>!inTransit(String(t.id)) && !(t.context as any).barRound && !(t.context as any).loadingFor);
    if(presence)state.social=privateInbox(this.db,String(state.shift.id),characterId);
    else delete state.social;
    // Prepare only visible ticket steps, after sensing and privacy filters.
    // Burners and timing checks remain exclusive to the actual cook.
    if(!employee){
      if(presence)state.vitals=condition(this.db,"",characterId,state.serverTime);
      const visit=visitFor(this.db,String(state.shift.id),characterId,knownMenu);
      const away=!!presence?.awayFromTable;
      if(visit)state.visit={...visit,awayFromTable:away,
        invitation:!visit.seat && (visit.stage==="seating" || visit.stage==="drink")?
          tableInvitation(this.db,this.registry,String(state.shift.id),characterId,state.serverTime):undefined,
        orderUntil:this.diningTurns.deadline(String(state.shift.id),visit.partyId,visit.revision,characterId),...visitServer(state,away?null:visit.tableObjectId,
        (slot,table)=>this.paths.at(String(state.shift.id),slot,table))};
      return state;
    }
    if(employee.roleId==="manager")
      state.managerFloor=managerFloor(this.db,this.coworkers,npcStaffEnabled(this.db,String(state.shift.restaurantId)),state);
    const attributes=characterAttributes(this.db,characterId);
    state.vitals=condition(this.db,String(state.shift.id),characterId,state.serverTime,state.serverTime,state.layout,attributes);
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
    state.proteinDrawer=shared("proteinDrawer",()=>drawerStock(this.db,String(state.shift.restaurantId)));
    const houseId=String(state.shift.restaurantId);
    if(this.walkToWork && !this.rehearsal && state.layout.walkIn){
      state.drawers=shared("drawers",()=>drawerView(this.db,houseId));
      const carry=stockCarry(this.db,String(state.shift.id),characterId);
      if(carry)state.stockCarry=carry;
    }
    const allCuts=shared("allCuts",()=>state.drawers?.length?totalCuts(this.db,houseId):state.proteinDrawer!);
    if(this.walkToWork && !this.rehearsal && shared("hasBar",()=>barWells(state.layout,this.registry).length))
      state.bar=shared("bar",()=>barSnapshot(this.db,String(state.shift.id),houseId,Date.now(),state.layout));
    if(state.bar){
      // The gun shares the numbered rail with the bar. Reuse the running
      // shift's task snapshot instead of querying stock or adding a tick.
      const ready=state.bar.ready;
      for(const t of state.tasks){
        const c=t.context as Record<string,any>;
        if(!c.dispensedSlot || !c.barWell || !c.freePour || c.drinkCarried || !c.drinkOnly)continue;
        if(state.bar.ready===ready)state.bar={...state.bar,ready:[...ready]};
        state.bar.ready.push({id:String(t.id),wellId:c.barWell,slot:c.dispensedSlot,tableLabel:"Open pour",
          seat:0,label:c.drinkLabel,drinkId:c.drinks?.[0]?.id??c.drinkId,glass:"tall",color:c.drinkColor,garnish:"",modifiers:[],iceScoops:c.iceScoops});
      }
    }
    const prepMenu=shared("prepMenu",()=>restaurantMenu(this.db,houseId,!!state.bar,
      this.walkToWork && !this.rehearsal?availableDispensers(state.layout,this.registry):undefined));
    if(this.walkToWork && this.timedService && !this.rehearsal && state.shift.serviceMode==="open"){
      const rounds=state.tasks.filter(t=>t.activityId===BEVERAGE && t.partyId).map(t=>t.context as Record<string,unknown>);
      state.softDrinks=shared("softDrinks",()=>softDrinkOptions(prepMenu.drinks,prepMenu));
      state.pourMenu=[...drinkMenu(prepMenu,rounds).values()].filter(d=>{
        const recipe=barRecipe(d.id);
        return !recipe || (!recipe.alcoholic && !state.bar);
      }).map(({id,label})=>({id,label})).sort((a,b)=>a.label.localeCompare(b.label,"en"));
    }
    state.proteinCatalog=shared("proteinCatalog",()=>proteinCatalog(prepMenu));
    state.wholeStock=shared("wholeStock",()=>wholeStock(this.db,String(state.shift.restaurantId)));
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
      state.stockAlert=stockAlert(this.db,houseId,String(state.shift.id),characterId,allCuts,state.wholeStock);
    state.meatDates=shared("meatDates",()=>meatDates(this.db,String(state.shift.restaurantId)));
    state.pantry=shared("pantry",()=>pantry(this.db,String(state.shift.restaurantId)).map(row=>({...row,
      ...(row.whole?{board:batchChallenge(String(state.shift.id),row.label)}:{})})));
    state.prepTargets=shared("prepTargets",()=>prepTargets(this.db,houseId,prepMenu,allCuts,state.drawers?.length?pantry(this.db,houseId,true):state.pantry!));
    state.kitchen={...state.kitchen,timers:shared("stationTimers",()=>stationTimers(this.db,this.registry,houseId,String(state.shift.id),state.serverTime))};
    state.restedXp=restedXp(this.db,characterId);
    const dining=diningBuff(this.db,characterId,state.serverTime);
    if(dining)state.diningBonus=dining;
    state.restedClaimed=restedClaimed(this.db,characterId,String(state.shift.id));
    state.canDeclareTraining=Boolean(state.shift.trainingAvailable) && Date.now()<Number(state.shift.prepUntil)
      && trainingLead(this.db,String(state.shift.id),characterId);
    if(state.shift.prepUntil || state.shift.closedTraining)state.checkSpots=[];
    else state.rewardProgress=rewardProgress(this.db,String(state.shift.id),characterId);
    state.pass=shared("pass",()=>servicePass(this.db,String(state.shift.id)).filter(t=>!inTransit(t.taskId)));
    const assessments=cache && shared("manyWorkers",()=>snapshot.presences.filter(p=>p.kind==="employee").length>=4)
      ?shared("assessments",()=>shiftAssessments(this.db,String(state.shift.id))):undefined;
    state.scorecard=scorecard(this.db,String(state.shift.id),characterId,assessments);
    if(!this.rehearsal){
      state.hostStand=shared("hostStand",()=>{
        const floor=hostFloorTables(snapshot,this.registry.furnitureById);
        const plan=serverSections(this.db,String(state.shift.id),state.dutySlots,state.layout,floor);
        const stand=hostStand(this.db,String(state.shift.id),plan);
        const blocks=blockedTables(this.db,String(state.shift.id));
        // Every member of a joined party shares its actual seating status.
        // The lobby's provisional reservation is internal, as is the greeting.
        const seated=new Set(stand.tables.map(t=>t.partyId));
        return {...stand,floorTables:floor.map(t=>({...t,...tableSection(plan,t.tableObjectId),
          sat:t.partyId!==null && seated.has(t.partyId),blocked:blocks.has(t.tableObjectId)}))};
      });
      if(this.walkToWork && this.timedService)
        state.kitchen={...state.kitchen,tickets:shared("kitchenTickets",()=>kitchenTickets(this.db,snapshot,state.hostStand!))};
      if(this.walkToWork && canUsePos(state.layout,this.registry,{position_x:employee.x,position_y:employee.y,elevation:employee.elevation})){
        state.posChecks=shared("posChecks",()=>openChecks(this.db,String(state.shift.id)));
      }
      labelServerTickets(this.db,snapshot,state,()=>shared("tipRecipients",()=>tipRecipients(this.db,snapshot)));
      labelCheckIns(this.db,snapshot,state,characterId,staffRows);
      if(this.walkToWork && this.timedService){
        const request=this.crewRequests.view(state,characterId,String(employee.roleId));
        if(request)state.crewRequest=request;
      }
    }
    const effects=previewEffects(this.registry,attributes,learned!);
    const power=this.spongePower(characterId,attributes);
    const held=(state.layout.tools as any[])?.find(r=>r.worker===characterId)?.tool;
    for(const t of state.tasks) {
      if(this.walkToWork)t.stop=shared("workStop/"+t.id,()=>{
        const p=state.parties.find(p=>p.id===(t.partyId??(t.context as any).prebus?.party));
        const burner=t.challengeKind==="sear"?state.kitchen.burners.find(b=>b.taskId===t.id):undefined;
        const target=burner?{...t.context as object,burnerObjectId:burner.applianceId}:t.context;
        // A register is a preparation stop only. Claim and submit always
        // check the actual party position, including a joined table or bar seat.
        const print=needsCheckPrint(this.db,state.layout,target,t.partyId);
        const stop=workStop(state.layout,this.registry,print?"print-check":String(t.challengeKind),target,Number(t.phaseIndex),p?.tableObjectId as string|undefined);
        return stop && stop.objectId===p?.tableObjectId && Array.isArray(p?.tables) && !(t.context as any).surface
          ?{...stop,tableIds:p.tables.map(member=>member.tableObjectId)}:stop;
      });
      if((t.context as any).conversation)continue;
      if(this.walkToWork && (t.context as any).checkCents!=null && !(t.context as any).practice && t.claimedByCharacterId!==characterId){
        // Do not send the guest's spoken split or receipt choice to the POS.
        delete t.challenge;
        continue;
      }
      // Build seat challenges from the private plan, then strip the correct seats.
      // The snapshot itself contains only the diners, sides and public tray.
      if((t.context as any).seatPlan && t.claimedByCharacterId!==characterId)delete t.challenge;
      if((t.context as any).panActive || (t.claimedByCharacterId && t.claimedByCharacterId!==characterId))continue;
      const activity=this.registry.activityById.get(String(t.activityId));
      const context={spongePower:power,...(t.context as object),floorTool:held,
        floorToolRank:(state.layout.toolBays as Record<string,{rank:number}>|undefined)?.[held]?.rank??1,
        ...visualPerks(effects(String(t.ownerRoleId)))};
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
          !(t.context as any).visual && quickRackReady(this.db,String(state.shift.id),Number((t.context as any).rackPieces??2))){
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
    const supply=availableMains(this.db,String(activeShift(this.db,shiftId).restaurant_id),shiftId,this.timedService && !this.rehearsal,details.board);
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
          ...(this.timedService && !this.rehearsal ? startMeal(context.menuId,1,Number(context.orderedAt??Date.now())):{})};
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
    return onFoot(this.db).all(id) as Body[];
  }

  // Keep completed handoffs. Each original ticket owns its replacement
  // and its wait, including when the tray spans several tables.
  private replaceDiscarded({task,c,plates,glasses}:ReturnType<typeof discardTray>,inputAt:number){
    const {service_shift_id:shiftId,party_id:party}=task;
    if(c.freePour || !party)return;
    if(c.drinkOnly){
      if(c.barGlass)remakeGlass(this.db,task.id,inputAt,glasses);
      else this.createTask(shiftId,BEVERAGE,party,null,{drinkId:c.drinkId,part:c.part,after:c.after,
        mainServedAt:c.mainServedAt,earlyRefill:c.earlyRefill,refillSeat:c.refillSeat,openingRound:c.openingRound,repeatDrink:c.repeatDrink,
        drinkOrderedAt:c.drinkOrderedAt??task.created_at,drinkSeats:glasses,mealHandoff:c.mealHandoff,
        servingDetails:c.servingDetails,deliverGlass:true,recook:true,orderCents:0,spilledFrom:task.id},115);
    }else{
      if(c.includeDrink && !glasses.length){
        this.db.prepare("UPDATE drink_orders SET served=1 WHERE party_id=? AND perk='drink-forgiveness'").run(party);
        this.db.prepare("UPDATE service_tasks SET state='served-with-food',completed_at=? WHERE party_id=? AND state='deferred'").run(inputAt,party);
      }
      if(plates.length){
        c.orderedAt??=task.created_at;
        c.originalOrderedAt??=c.calledAt??c.orderedAt;
        if(c.extra){
          const next="chef-plate-inspection";
          if(!c.withEntree)this.db.prepare("UPDATE parties SET service_phase=? WHERE id=?").run(next,party);
          const missing=plates.map(n=>c.replacing?c.replacing.indexOf(n):n-1);
          this.createTask(shiftId,next,party,null,{...carryMeal(c),menuId:c.menuId,extra:c.extra,
            withEntree:c.withEntree,bundled:c.bundled,part:c.part,quantity:plates.length,course:c.course,
            returnSeats:missing.map(i=>c.seatPlan.targets[i]),returnSides:missing.map(i=>c.seatPlan.sides[i]),
            tomato:false,stakesCents:c.stakesCents,replacing:plates,chainIndex:PARTY_CHAIN.indexOf(next),recook:true},116);
        }else this.remake(task,c,plates,Number(c.priorWaitPenalty??0));
      }else if(glasses.length){
        // A drink deferred to the meal still has its original ticket.
        // Reopen it so a single request owns both the wait and refund.
        const reopened=c.includeDrink && this.db.prepare(`UPDATE service_tasks SET state='open',updated_at=?,
          context_json=json_set(context_json,'$.drinkSeats',json(?),'$.mealHandoff',?,'$.deliverGlass',1,
            '$.drinkOrderedAt',coalesce(json_extract(context_json,'$.drinkOrderedAt'),created_at),
            '$.orderCents',0,'$.recook',1,'$.spilledFrom',?)
          WHERE party_id=? AND activity_id=? AND state='deferred'`)
          .run(inputAt,JSON.stringify(glasses),task.id,task.id,party,BEVERAGE).changes;
        if(!reopened)this.createTask(shiftId,BEVERAGE,party,null,{drinkId:c.drinkId,part:c.part,after:c.after,
          mainServedAt:c.mainServedAt,earlyRefill:c.earlyRefill,refillSeat:c.refillSeat,openingRound:c.openingRound,repeatDrink:c.repeatDrink,
          drinkOrderedAt:c.drinkOrderedAt??task.created_at,drinkSeats:glasses,mealHandoff:c.includeDrink?task.id:c.mealHandoff,
          deliverGlass:true,recook:true,orderCents:0,spilledFrom:task.id},115);
      }
    }
  }

  private onImpact(shift:string,worker:string,hit:Impact,result:Record<string,unknown>){
    result.message=hit.wet?"Slipped on a wet floor.":hit.fall?"You fell.":"You stumbled.";
    const tray=this.db.prepare(`SELECT * FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=?
      AND state='claimed' AND activity_id='server-delivery-seat-match' AND
      (phase_index>0 OR json_extract(context_json,'$.drinkCarried')=1) LIMIT 1`).get(shift,worker);
    if(!tray || hit.force<.7 || readPresence(this.db).get(shift,worker)?.tray_at)return;
    const first=json<Record<string,unknown>>(String(tray.context_json),{});
    const group=[tray,...otherOnTray(this.db,shift,worker,String(tray.id),first.drinkRun)];
    const drink=group.every(ticket=>JSON.parse(String(ticket.context_json)).drinkOnly);
    transaction(this.db,()=>{
      this.maybeCreateIncident(shift,tray.party_id?String(tray.party_id):null,String(tray.id),drink?"Spilled drink":"Dropped tray",35);
      const at=Date.now();
      for(const tray of group){
        const ctx=json<Record<string,unknown>>(String(tray.context_json),{});
        if(tray.party_id && !ctx.freePour)this.db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-4) WHERE id=?").run(tray.party_id);
        if(ctx.drinkOnly || ctx.handedOut){
          this.replaceDiscarded(discardTray(this.db,shift,worker,String(tray.id),undefined,at),at);
          continue;
        }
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
          // A dropped soup or salad needs another portion, never a second
          // entree. The companion runner must not rewind the table's phase.
          const next="chef-plate-inspection";
          if(!ctx.withEntree)this.db.prepare("UPDATE parties SET service_phase=? WHERE id=?").run(next,party);
          this.createTask(shift,next,party,null,{...carryMeal(ctx),menuId:ctx.menuId,extra:ctx.extra,
            ...(ctx.withEntree?{withEntree:true,bundled:ctx.bundled}:{}),
            part:ctx.part,quantity,course:ctx.course,tomato:false,stakesCents:ctx.stakesCents,
            chainIndex:PARTY_CHAIN.indexOf(next),recook:true,spilledFrom:tray.id},116);
        }else{
          // A second spill of a partial remake must keep the original guest
          // index. Never borrow a cut already held for another ticket.
          const places=(ctx.replacing as number[]|undefined)??Array.from({length:quantity},(_,i)=>i+1);
          const stock=proteinFor(ctx.menuId,ctx.course,ctx.tomato,ctx.board as Board|undefined)
            ? availableMains(this.db,String(activeShift(this.db,shift).restaurant_id),shift,true,ctx.board as Board|undefined):null;
          const replacing=places.slice(0,stock?.get(String(ctx.menuId))??(stock?0:places.length));
          if(replacing.length<quantity){
            this.db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-16) WHERE id=?").run(party);
            this.db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,source_task_id,created_at)
              VALUES (?,?,?,'food',-16,'Dropped food unavailable for remake',?,?)`)
              .run(newId("evidence"),shift,party,tray.id!,Date.now());
            result.unavailablePlates=Number(result.unavailablePlates??0)+quantity-replacing.length;
          }
          if(replacing.length)this.remake(tray,ctx,replacing,Number(ctx.priorWaitPenalty??0));
          else if(ctx.reorderStage)this.advanceReorder(tray,ctx);
          else this.advanceParty(party,String(tray.activity_id),{...ctx,droppedWithoutReplacement:true});
        }
      }
      this.refillCleanup(shift);
      this.bump(shift);
    });
    hit.dropped=drink?"drink":"tray";
    result.dropped=hit.dropped;
    result.message=drink?"Drink spilled. Mix a replacement.":"Tray dropped. Kitchen notified.";
  }

  streetDining(character:string,venue:unknown,now:number,session="",city?:{regionId:string;x:number;z:number}){
    return streetDiningActivity(this.db,this.paths,character,venue,now,this.streetCrew,session,city);
  }

  snapshot(shiftId: string): Snapshot {
    return serverTiming.measure("snapshot",()=>{
      const frame=this.buildSnapshot(shiftId);
      if(this.walkToWork)this.diningTurns.sync(this.db,shiftId,frame,(slot,table)=>this.paths.at(shiftId,slot,table));
      this.calls.publish(shiftId,frame,(slot,table)=>this.paths.at(shiftId,slot,table));
      serverTiming.snapshot(frame);
      return frame;
    });
  }

  // The order decision needs physical staff positions and line of sight.
  // Keep the same pathing as a published room without loading every guest's
  // appearance, the kitchen, reviews, or unrelated tasks and challenges.
  private waiterFrame(shiftId:string):WaiterFrame{
    const shift=activeShift(this.db,shiftId);
    const {layout,dutySlots}=serverTiming.measure("snapshot",()=>this.serviceFloor(shiftId,shift));
    const presences=servingStaff(this.db).all(shiftId);
    return {layout,dutySlots,presences};
  }

  private serviceFloor(shiftId:string,shift:ReturnType<typeof activeShift>){
    serverTiming.stage("layout");
    const layout = getLayout(this.db, this.registry, shift.restaurant_id, false);
    if(this.walkToWork && !this.rehearsal)markWorkPoints(layout,this.registry);
    // Old saves numbered parties before there was a physical table binding.
    if(this.db.prepare(`SELECT 1 FROM parties p LEFT JOIN party_tables pt ON pt.party_id=p.id
      WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out' AND pt.party_id IS NULL LIMIT 1`).get(shiftId))
      freeTables(this.db,shiftId,layout,this.registry.furnitureById);
    layout.walkToWork=this.walkToWork;
    if(this.walkToWork)layout.exits=exteriorDoors(layout);
    const cleanup=cleanupState(this.db,shift).snapshot;
    if(this.walkToWork && !this.rehearsal)cleanup.cans=trashCans(this.db,shiftId,layout,this.registry);
    else delete cleanup.pit;
    layout.collision=collisionMap(layout,this.registry,cleanup.cans);
    if(layout.restroom){
      const trips=restroomTrips(this.db,shiftId,Date.now());
      layout.restroomTrips=trips;
      layout.restroomTrip=trips[0];
    }
    const furnitureEffects = layout.furnitureEffects as FurnitureEffectsSummary;
    serverTiming.stage("snapshot");
    const dutySlots=this.liveDutySlots(shiftId,furnitureEffects);
    const tools=toolsOnFloor(this.db,shiftId);
    const mop=this.coworkers.mopHolder(shiftId);
    layout.tools=mop?[...tools,mop]:tools;
    if(this.walkToWork){
      const people=this.people(shiftId);
      const now=Date.now();
      if(shift.service_mode==="open")approachVisitors(this.db,shiftId,dutySlots,layout,this.calls.active(shiftId,now));
      layout.crewPositions=serverTiming.measure("paths",()=>this.paths.update(shiftId,layout,dutySlots,people,now,{
        mode:shift.service_mode,requests:this.crewRequests.routes(shiftId,people,now)
      }));
      layout.impacts=people.flatMap(p=>{
        const hit=this.motion.audible(shiftId,p.id,Date.now());
        return hit?[hit]:[];
      });
    }
    return {layout,dutySlots,cleanup,furnitureEffects};
  }

  private visibleKit(shiftId:string){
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
    return worn;
  }

  private buildSnapshot(shiftId:string):Snapshot{
    const shift = this.db.prepare("SELECT * FROM service_shifts WHERE id = ?").get(shiftId) as any;
    if (!shift) throw new ApiError(404, "Shift not found.");
    const restaurant = this.db.prepare("SELECT * FROM restaurants WHERE id = ?").get(shift.restaurant_id) as any;
    const {layout,dutySlots,cleanup,furnitureEffects}=this.serviceFloor(shiftId,shift);
    const partialPlates=new Map<string,number>();
    const plated=servedMeals(this.db,shiftId,undefined,partialPlates);
    const glasses=servedDrinks(this.db,shiftId);
    const refusals=refundNotes(this.db,shiftId);
    const worn=this.visibleKit(shiftId);
    const now=Date.now();
    const frame:Snapshot={
      protocol: "rro.v1",
      kitchen: {...kitchenStatus(this.db,this.registry,shiftId,shift.restaurant_id),heldMains:heldMains(this.db,shiftId),
        ...(this.walkToWork && this.timedService && !this.rehearsal?sideStatus(this.db,shiftId):{})},
      cleanup,
      busTubs:carriedDishes(this.db,shiftId),
      ...(this.timedService && !this.rehearsal && (shift.service_mode==="open" || shift.service_mode==="prep")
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
      shift: { id: shift.id, restaurantId: shift.restaurant_id, state: shift.state, serviceMode: shift.service_mode, ...seatingNow(shift), openedAt: shift.dining_since??shift.opened_at, closesAt: shift.closes_at, version: shift.version,
        ...(this.walkToWork && !this.rehearsal && dutySlots.some(s=>s.roleId==="host-busser" && s.staffing==="player")
          ?{hostVisits:hostVisits(this.db,shiftId,now)}:{}),
        ...prepState(this.db,shift),service:{...regionalTime(restaurant.region_id,now),
          weather:restaurantWeather(restaurant.region_id,now)},lightLevel:restaurant.light_level },
      restaurant: { ...publicRestaurantRow(restaurant, furnitureEffects), playlist:restaurant.playlist, npcStaffEnabled:npcStaffEnabled(this.db,shift.restaurant_id), frontage: frontage(this.db,shift.restaurant_id),
        ...(this.walkToWork&&!this.rehearsal?{guestParking:windowParking(this.db,restaurant.region_id,shift.restaurant_id,now)}:{}) },
      layout,
      dutySlots,
      trainingTables: this.db.prepare(`SELECT t.table_label AS tableLabel,t.object_id AS tableObjectId,
        t.character_id AS characterId,c.name AS displayName FROM training_tables t
        JOIN characters c ON c.id=t.character_id WHERE t.service_shift_id=? ORDER BY t.table_label`)
        .all(shiftId) as Snapshot["trainingTables"],
      presences: (this.db.prepare(`SELECT p.character_id AS characterId, c.name, p.kind, p.role_id AS roleId, p.duty_slot_id AS dutySlotId,
        p.away_from_table AS away,p.serving_tray AS traySize,p.tray_at AS trayAt,h.washing_until AS washing, p.elevation, p.position_x AS x, p.position_y AS y, p.direction_x AS directionX, p.direction_y AS directionY,
        c.primary_color AS primaryColor, c.secondary_color AS secondaryColor, c.outfit, c.creator_json, c.skin_tone AS skinTone, c.hair_color AS hairColor, c.hair_style AS hairStyle,
        (SELECT json_group_array(i.item_id ORDER BY i.item_id) FROM style_items i WHERE i.character_id=c.id AND i.slot IS NOT NULL) AS carried
        FROM shift_presences p JOIN characters c ON c.id = p.character_id
        LEFT JOIN shift_hygiene h ON p.kind='employee' AND h.shift_id=p.service_shift_id AND h.worker=p.character_id
        WHERE p.service_shift_id = ? AND p.left_at IS NULL`).all(shiftId) as any[])
        .map(({creator_json,carried,away,washing,traySize,trayAt,elevation,...row}) => ({ ...row,...(elevation?{elevation}:{}),...(traySize?{traySize}:{}),...(trayAt?{trayAt}:{}),...(away?{awayFromTable:true}:{}),...(washing>now?{washingUntil:washing}:{}),moveSeq:this.motion.seq(shiftId,row.characterId),
          movePath:this.motion.path(shiftId,row.characterId),creator: json(creator_json,null), accessories:json(carried,[]), equippedItemIds: worn.get(row.characterId) ?? [] })),
      // Only friends identify themselves during service. Critic status stays private
      // until the completed review appears in specialReviews, including on reconnect.
      parties: (this.db.prepare(`SELECT p.*,EXISTS(SELECT 1 FROM opening_line q WHERE q.id=p.id) AS from_queue,
        CASE WHEN pt2.second_stool=1 THEN pt.object_id||'/2' ELSE pt.object_id END AS tableObjectId,o.offered_json,o.bulk,o.quantity,o.menu_id,
        CASE WHEN p.guest_character_id IS NOT NULL THEN json_extract(o.guest_voice,'$.board') END AS guest_board,d.perk AS drinks
        FROM parties p LEFT JOIN party_tables pt ON pt.party_id=p.id LEFT JOIN party_orders o ON o.party_id=p.id
        LEFT JOIN party_group_tables pt2 ON pt2.party_id=p.id AND pt2.ordinal=0
        LEFT JOIN drink_orders d ON d.party_id=p.id
        WHERE p.service_shift_id=? AND p.departed_at IS NULL AND p.state<>'walked-out'
        ORDER BY p.created_at`).all(shiftId) as any[]).map((row) => ({ id: row.id, admittedAt:row.created_at, fromQueue:!!row.from_queue, order:{...orderStatus(this.db,row),bulk:Boolean(row.bulk),mains:json(row.offered_json,["house","special","tasting"]),main:row.menu_id??"house",quantity:row.quantity??1}, recovery: recoveryStatus(this.db,shiftId,row.id), drinks: row.drinks, drinksServed: glasses.has(row.id), ...(glasses.has(row.id)?{servedDrinkId:glasses.get(row.id)?.find(g=>g)?.id,servedDrinks:glasses.get(row.id)}:{}), platesOnTable: Number(row.unbussed_covers)+(partialPlates.get(row.id)??0), ...(plated.has(row.id)?{servedMeals:plated.get(row.id)}:{}), guestCharacterId: row.guest_character_id, ...(row.guest_character_id?this.guestSeats(row.id):{}), kind: row.party_kind, specialGuest: row.special_guest==="friend"?"friend":"regular", size: row.size, state: row.state, servicePhase: row.service_phase, tableLabel:row.tableObjectId?row.table_label:null, tableObjectId:row.tableObjectId, ...(String(row.table_label).includes("+")?{tables:partyTables(this.db,row.id)}:{}), ...(refusals.has(row.id)?{refunds:refusals.get(row.id)!.notes}:{}), satisfaction: round(row.satisfaction*(1-(refusals.get(row.id)?.seats.size??0)/row.size),2), patience: row.patience, occasion: row.occasion, traits: json(row.traits_json, []) })),
      tasks: (this.db.prepare("SELECT * FROM service_tasks WHERE service_shift_id = ? AND state IN ('open','claimed') ORDER BY priority DESC, due_at").all(shiftId) as any[]).filter(row=>
        row.activity_id!=="dishwasher-clean-inspection" || !inUse(this.db,shiftId,JSON.parse(row.context_json).surface)
      ).map((row) => this.publicTask(row)),
      incidents: (this.db.prepare("SELECT * FROM incidents WHERE service_shift_id = ? AND state <> 'resolved' ORDER BY severity DESC, created_at").all(shiftId) as any[]).map((row) => {
        const cause=json(row.cause_json, {}) as Record<string,unknown>;
        return {id:row.id,partyId:row.party_id,type:row.incident_type,state:row.state,severity:row.severity,
          x:row.position_x,y:row.position_y,...(cause.elevation?{elevation:Number(cause.elevation)}:{}),cause,createdAt:row.created_at};
      }),
      serverTime: now,
      version: shift.version,
    };
    if(this.walkToWork)this.streetCrew.set(shiftId,publicCrew(frame));
    return frame;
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
    delete context.trayPrior;
    delete context.exchangedBatch;
    delete context.noteTaker;
    delete context.drinkUnitCents;
    delete context.openingRound;
    delete context.repeatDrink;
    delete context.noteAttention;
    delete context.sharedLaugh;
    delete context.posRefundCents;
    delete context.noteStart;
    delete context.notedNext;
    delete context.roundId;
    delete context.requestSeat;
    delete context.sourceDinnerTray;
    for(const key of ["guestVoice","voiceReplay","voicePhase","toneEffect","modifierCost","mainEatingMs","drinkReadyAt","returnSeats","returnSides","drinkSeats","mealHandoff"])delete context[key];
    if(context.seatPlan){
      const plan=context.seatPlan as SeatPlan;
      if(row.phase_index===0 && (!context.drinkOnly || context.drinkTray))context.loadSeats=plan.targets;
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
      ...(row.state==="claimed" && context.visual && !(context.freePour && context.drinkCarried && !row.party_id) ? {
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

  private leavePans(shift:string,worker:string){
    return this.db.prepare(`UPDATE service_tasks SET context_json=json_set(context_json,'$.panAttended',json('false'))
      WHERE service_shift_id=? AND claimed_by_character_id=? AND state='claimed'
      AND json_extract(context_json,'$.panAt') IS NOT NULL AND json_extract(context_json,'$.panAttended')=1`).run(shift,worker).changes;
  }

  private switchWork(shift:string,worker:string,next:string){
    // Hand back ordinary unfinished steps with their score and deadline.
    // A pan keeps heating, and a physical load or a noted order still
    // belongs to its handler while they speak to another table.
    this.leavePans(shift,worker);
    const previous=this.db.prepare(`SELECT id,activity_id,phase_index,context_json FROM service_tasks
      WHERE service_shift_id=? AND claimed_by_character_id=? AND state='claimed' AND id<>?
      AND json_extract(context_json,'$.visual')=1 AND json_extract(context_json,'$.panAt') IS NULL`)
      .all(shift,worker,next);
    for(const task of previous){
      const ctx=JSON.parse(String(task.context_json));
      if(ctx.escort || ctx.deferredOrder || ctx.drinkCarried || ctx.cleanCarried || ctx.bagCarried ||
          (this.walkToWork && task.activity_id==="server-delivery-seat-match" && Number(task.phase_index)>0))continue;
      this.unclaim(shift,worker,String(task.id));
    }
  }

  private leaveWorkForBreak(shift:string,worker:string){
    this.leavePans(shift,worker);
    for(const task of this.db.prepare(`SELECT id FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=?
      AND state='claimed' AND json_extract(context_json,'$.panAt') IS NULL`).all(shift,worker))
      this.unclaim(shift,worker,String(task.id));
    this.rounds.cancel(shift,worker,true);
    this.atGrill.delete(shift+":"+worker);
  }

  private unclaim(shiftId: string, characterId: string, taskId: string | null = null): boolean {
    // A runner leaving with a tray cannot leave the next worker a delivery
    // at the table with no pickup. Keep completed handoffs and the original bill.
    let lostTray=false;
    if(this.walkToWork){
      const carried=this.db.prepare(`SELECT id FROM service_tasks WHERE service_shift_id=? AND claimed_by_character_id=?
        AND state='claimed' AND activity_id='server-delivery-seat-match' AND phase_index>0
        AND (? IS NULL OR id=?) AND (json_extract(context_json,'$.barGlass') IS NOT NULL
          OR json_extract(context_json,'$.looseBar')=1)`)
        .all(shiftId,characterId,taskId,taskId);
      for(const row of carried){
        const now=Date.now();
        const {task,c,glasses}=discardTray(this.db,shiftId,characterId,String(row.id),undefined,now);
        if(c.barGlass)remakeGlass(this.db,task.id,now,glasses);
        lostTray=true;
      }
      if(lostTray)this.refillCleanup(shiftId);
    }
    if(this.timedService && !this.rehearsal)this.db.prepare(`UPDATE parties SET satisfaction=MAX(0,satisfaction-4)
      WHERE departed_at IS NULL AND id IN (SELECT party_id FROM service_tasks
        WHERE service_shift_id=? AND claimed_by_character_id=? AND state='claimed' AND (? IS NULL OR id=?)
          AND (activity_id='server-seat-order' OR (activity_id='server-contextual-greeting' AND phase_index>0))
          AND json_extract(context_json,'$.conversation') IS NOT NULL
          AND NOT COALESCE(json_extract(context_json,'$.deferredOrder'),0)
          AND NOT COALESCE(json_extract(context_json,'$.guestChallenge'),0)
          AND NOT COALESCE(json_extract(context_json,'$.practice'),0))`).run(shiftId,characterId,taskId,taskId);
    // Keep visual mode, earned scores, due time and phase. The next worker
    // brings their own training and starts a new clock for the unfinished step.
    // Cancel an unfinished fountain pour outright. Its real table request
    // remains open, and a finished pour on a delivery ticket can be reloaded.
    return !!this.db.prepare(`UPDATE service_tasks SET claimed_by_character_id=NULL, updated_at=?,
      state=CASE WHEN activity_id=? AND json_extract(context_json,'$.freePour')=1 THEN 'expired' ELSE 'open' END,
      phase_index=coalesce(json_extract(context_json,'$.noteStart'),phase_index),
      context_json=json_remove(context_json,'$.claimedRoleId','$.offRole','$.rolePenalty',
        '$.noteStart','$.notingOrder','$.drinkLoad','$.loadingFor','$.drinkRun','$.trayPrior','$.traySize','$.trayPositions','$.trayCup',
        '$.panAt','$.panAttended','$.panRotation','$.burner','$.burnerObjectId','$.burnerPosition','$.panLabel',
        '$.visualSenseRank','$.visualMastery','$.visualResist','$.visualStartedAt',
        '$.visualSafety','$.visualPourMs','$.visualScrubMs','$.visualScrubRank','$.spongePower','$.floorTool','$.drinkCarried','$.cleanCarried','$.bagCarried')
      WHERE service_shift_id=? AND claimed_by_character_id=? AND state='claimed' AND (? IS NULL OR
        (id=? AND json_extract(context_json,'$.loadingFor') IS NULL) OR json_extract(context_json,'$.loadingFor')=? OR
        (json_extract(context_json,'$.deferredOrder')=1 AND json_extract(context_json,'$.courseGroup')=
          (SELECT json_extract(context_json,'$.courseGroup') FROM service_tasks WHERE id=?)))`)
      .run(Date.now(),BEVERAGE,shiftId,characterId,taskId,taskId,taskId,taskId).changes || lostTray;
  }

  private takePan(task:any,ctx:any,current:any,focus:boolean){
    const shift=task.service_shift_id,worker=current.character_id;
    checkOperator(this.db,shift,ctx.burnerObjectId,worker);
    if(task.claimed_by_character_id!==worker){
      if(ctx.panAttended || ctx.practice || !ctx.visual || ctx.panAt==null || challengeKind(task)!=="sear")
        throw new ApiError(409,"Choose an unattended pan.");
      if(carriedDishes(this.db,shift).some(t=>t.workerId===worker))
        throw new ApiError(409,"Drop the bus tub at the dish pit first.");
      // Transfer the work, never the previous handler's skills. Keep the
      // original cut, stage, heat, rotation, deadline and completed actions.
      delete ctx.npcPan;
      delete ctx.npcSlot;
      delete ctx.npcLevel;
      const role=training(this.db,this.registry,worker).roles.find(r=>r.id===task.owner_role_id);
      ctx.claimedRoleId=current.role_id;
      ctx.offRole=current.role_id!==task.owner_role_id;
      ctx.rolePenalty=ctx.offRole?(role?.cover??18):0;
      ctx.visualSenseRank=kitchenRank(ranks(this.db,worker),task.owner_role_id);
      Object.assign(ctx,visualPerks(role));
    }else if(!focus)return;
    ctx.panAttended=focus;
    this.db.prepare("UPDATE service_tasks SET claimed_by_character_id=?,context_json=? WHERE id=?")
      .run(worker,JSON.stringify(ctx),task.id);
  }

  private spongePower(id:string,attributes=characterAttributes(this.db,id)){
    const points=attributes.filter(a=>a.attributeId==="stamina" || a.attributeId==="dexterity")
      .reduce((n,a)=>n+Math.max(0,a.value-5),0);
    return 100+Math.min(60,points*7);
  }
  private workLayout(shiftId:string,reads?:FrameReads) {
    // Adjacent claims and opening greetings can't change installed furniture.
    // Membership, worker positions and tools still come from the current command.
    if(reads?.workLayout)return reads.workLayout;
    const layout=getLayout(this.db,this.registry,String(activeShift(this.db,shiftId).restaurant_id),false);
    if(reads)reads.workLayout=layout;
    return layout;
  }

  private claimTask(account: AuthenticatedAccount, current: any, shiftId: string, payload: Record<string, unknown>, inputAt:number,pickup=false,reads?:FrameReads): Record<string, unknown> {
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
    if(stored.loadingFor)throw new ApiError(409,"That drink is already being loaded.");
    if(stored.barRound)throw new ApiError(409,"Mix that drink at the bar.");
    if(task.activity_id==="chef-plate-inspection" && !sidesReady(this.db,shiftId,stored,inputAt))
      throw new ApiError(409,"The sides are not ready to plate.");
    if(stored.escortRequired && this.db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=?
      AND claimed_by_character_id=? AND state='claimed' AND id<>? AND json_extract(context_json,'$.escort') IS NOT NULL`)
      .get(shiftId,account.characterId,task.id))throw new ApiError(409,"Seat the party you're leading first.");
    const carryDrink=this.walkToWork && this.timedService && !this.rehearsal &&
      task.activity_id==="server-delivery-seat-match" && stored.drinkOnly && !stored.guestChallenge;
    const carryClean=Array.isArray(stored.cleanLoad);
    const carryBag=!!stored.trashBag;
    if(pickup && ((!carryDrink && !carryClean && !carryBag) || task.state!=="open"))
      throw new ApiError(409,"Choose a load waiting at the station.");
    if(pickup && stored.freePour && task.party_id &&
        !drinkRequests(this.db,shiftId,[task.id]).some(r=>r.row.id===stored.roundId && r.row.party_id===task.party_id))
      throw new ApiError(409,"Someone else is handling this round.");
    if(!pickup && carryClean && !stored.cleanCarried)throw new ApiError(409,"Collect the clean dishes at the pit first.");
    if(!pickup && carryBag)throw new ApiError(409,"Take the bag outside to the dumpster.");
    const loadingDrinks=carryDrink && stored.drinkTray && task.phase_index===0;
    const delivery=this.walkToWork && this.timedService && !this.rehearsal &&
      task.activity_id==="server-delivery-seat-match" && !stored.practice && !stored.guestChallenge;
    if(delivery && current.tray_at)throw new ApiError(409,"Pick up the tray you set down first.");
    if(current.serving_tray && !current.tray_at && (carryClean || carryBag || task.activity_id===PREBUS || task.activity_id==="host-busser-reset-sequence"))
      throw new ApiError(409,"Put down your tray at the pass or drinks station first.");
    if(loadingDrinks && (pickup || !payload.visual))throw new ApiError(409,"Load the drinks onto the tray first.");
    if(payload.drinkLoads!==undefined){
      if(!loadingDrinks)throw new ApiError(409,"Choose drinks waiting for pickup.");
      stored.drinkLoad=planDrinkLoad(this.db,shiftId,account.characterId,task.id,payload.drinkLoads);
      if((stored.drinkLoad as DrinkLoad).some(d=>this.coworkers.carrying(shiftId,d.taskId)))
        throw new ApiError(409,"A coworker is already carrying that.");
    }
    if(!pickup && carryDrink && !stored.drinkCarried && !loadingDrinks)
      throw new ApiError(409,"Pick up this order at the drinks station first.");
    let nearbyRanges:Set<string>|undefined;
    const talking=task.activity_id==="server-contextual-greeting" || task.activity_id==="server-seat-order";
    const resuming=delivery && task.phase_index>0 && task.claimed_by_character_id===account.characterId;
    const prior:TrayGroup[]=[];
    if(this.walkToWork && !talking && !stored.drinkCarried && !resuming){
      const carried=this.db.prepare(`SELECT id,context_json FROM service_tasks WHERE service_shift_id=? AND state='claimed'
        AND claimed_by_character_id=? AND id<>? AND
        ((activity_id='server-delivery-seat-match' AND (phase_index>0 OR json_extract(context_json,'$.drinkCarried')=1))
        OR json_extract(context_json,'$.cleanCarried')=1 OR json_extract(context_json,'$.bagCarried')=1)
        ORDER BY created_at,id`).all(shiftId,account.characterId,task.id);
      for(const row of carried){
        const c=JSON.parse(String(row.context_json));
        if(!delivery || task.phase_index!==0 || pickup || payload.visual!==true || !c.drinkRun ||
            (!loadingDrinks && stored.drinkOnly) || c.cleanCarried || c.bagCarried)
          throw new ApiError(409,"Set down what you're carrying first.");
        const group=stillAboard(String(row.id),c);
        if(group.items.length)prior.push(group);
        stored.drinkRun=c.drinkRun;
      }
      if(prior.length)stored.trayPrior=prior;
      else delete stored.trayPrior;
    }
    const settling=this.walkToWork && !this.rehearsal && stored.checkCents!=null && !stored.practice && !stored.guestChallenge;
    if(settling && payload.visual!==true)throw new ApiError(409,"Present the check to the guests first.");
    if((this.timedService || settling) && !this.rehearsal){
      const layout=this.workLayout(shiftId,reads);
      if(!talking && ![PREBUS,"host-busser-reset-sequence"].includes(task.activity_id) &&
        carriedDishes(this.db,shiftId).some(t=>t.workerId===account.characterId))throw new ApiError(409,"Drop the bus tub at the dish pit first.");
      if(this.walkToWork && challengeKind(task)==="sear")nearbyRanges=burnersInReach(this.registry,current,layout);
      stored.floorTool=requireWorkPosition(this.db,this.registry,current,layout,task,stored,challengeKind(task),this.walkToWork,nearbyRanges);
      if(delivery && !resuming && !stored.drinkCarried){
        const size=current.serving_tray??"";
        const older=prior.flatMap(group=>group.items);
        const incoming=stillAboard(task.id,stored).items;
        const count=older.length+((stored.drinkLoad as DrinkLoad|undefined)?.reduce((n,d)=>n+d.count,0)??incoming.length);
        const spaces=count+[...older,...incoming].filter(item=>item.kind==="plate").length;
        if(!size && count>1)throw new ApiError(409,"Take a tray at the kitchen pass or drinks station to carry more than one item.");
        if(spaces>8)throw new ApiError(409,"A large tray holds 8 drinks or 4 plates. Serve some before adding more.");
        if(size==="small" && spaces>4)throw new ApiError(409,"A small tray holds 4 drinks or 2 plates. Take a large tray at the kitchen pass.");
        stored.traySize=size;
      }
      if(this.walkToWork && task.activity_id==="cook-knife-prep" && task.party_id){
        const need=missingProduce(this.db,String(layout.restaurantId??activeShift(this.db,shiftId).restaurant_id),stored);
        if(need)throw new ApiError(409,"Restock "+need+" from the walk-in first.");
      }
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
    if (challengeKind(task)==="sear") freeBurner(this.db,this.registry,shiftId,{reachable:nearbyRanges});
    // A rack and a sponge are alternatives for the same small load. Change
    // the existing ticket only on a successful claim, never on preview.
    if(payload.dishMethod!==undefined){
      if(payload.dishMethod!=="rack" || payload.visual!==true || task.activity_id!=="dishwasher-soil-treatment"
          || stored.cleanup!=="dishes" || task.action_count || task.state!=="open" || stored.ability || stored.rivalry || stored.washRemaining
          || stored.visual || !quickRackReady(this.db,shiftId,Number(stored.rackPieces??2)))
        throw new ApiError(409,"This load changed. Check the dish station for available racks.");
      task.activity_id="dishwasher-rack-geometry";
      stored.event="Wash a rack";
      stored.quickRack=true;
    }
    const offRole = current.role_id !== task.owner_role_id && !hostWipe(current.role_id,stored);
    const roles = training(this.db,this.registry,account.characterId).roles;
    const ability=roles.find(r=>r.id===task.owner_role_id);
    const rolePenalty=offRole?(ability?.cover??18):0;
    const context: Record<string, unknown> = { ...stored, offRole, claimedRoleId: current.role_id, rolePenalty };
    if(stored.seating && !stored.escort){
      const plan=refreshTables(this.db,this.registry,shiftId,String(activeShift(this.db,shiftId).restaurant_id),stored.seating as Seating);
      if(this.timedService && !this.rehearsal && task.party_id && task.activity_id===PARTY_CHAIN[0] &&
          !stored.practice && !stored.guestChallenge)plan.canDecline=true;
      if(plan.canDecline && stored.escortRequired && payload.visual)guestQuestion(context,plan,inputAt);
      context.seating=plan;
    }else if(stored.escortRequired && stored.escort && !(stored.escort as Escort).sittingAt && !stored.moved){
      const plan=context.seating as Seating;
      const house=String(activeShift(this.db,shiftId).restaurant_id);
      const suggestion=moveOffer(this.db,this.registry,shiftId,house,task.party_id,plan);
      if(suggestion)plan.move=suggestion.offer;
      else delete plan.move;
    }
    if(pickup){
      // Reserve delivery rights without starting seat recall at the bar.
      // The same worker claims the visual step once they reach the table.
      if(carryClean)context.cleanCarried=true;
      else if(carryBag){
        context.bagCarried=true;
        dirtyHands(this.db,shiftId,account.characterId,"Trash",inputAt);
      }
      else {context.drinkCarried=true;context.drinkRun=task.id;}
      delete context.visual;
      delete context.visualStartedAt;
      if(carryDrink)handleFood(this.db,task,context,account.characterId,inputAt);
    }else if (payload.visual === true && typeof stored.visualStartedAt !== "number") {
      context.visual = true;
      if(task.activity_id==="server-two-bite-check" && task.party_id && !stored.guestChallenge && !stored.practice && !this.rehearsal)
        context.checkback=checkbackNeeds(this.db,shiftId,task.party_id,Number(stored.partySize),inputAt);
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
    // A course may be split into a number of two-plate kitchen tickets.
    // On interruption the notes travel together, including a handoff to
    // another employee. Never let a POS claim split an unfinished visit.
    const siblings=talking && stored.courseGroup && task.party_id?this.db.prepare(`SELECT * FROM service_tasks
      WHERE party_id=? AND activity_id=? AND id<>? AND state IN ('open','claimed')
        AND json_extract(context_json,'$.courseGroup')=?`)
      .all(task.party_id,task.activity_id,task.id,String(stored.courseGroup)):[];
    for(const row of siblings){
      if(row.claimed_by_character_id && row.claimed_by_character_id!==account.characterId)
        throw new ApiError(409,"A coworker is taking this order.");
      if(!JSON.parse(String(row.context_json)).deferredOrder)
        throw new ApiError(409,"Finish listening at the table first.");
    }
    if(talking && task.party_id)remainingDinnerSeats(this.db,task.party_id,context);
    this.rounds.cancel(shiftId,account.characterId,true);
    const dueAt = answerCall(context, Math.max(inputAt,task.created_at,current.joined_at), task.due_at);
    if(payload.visual===true)this.switchWork(shiftId,account.characterId,task.id);
    for(const row of siblings){
      if(row.state==="claimed")continue;
      const sibling=this.ticketContext(row);
      Object.assign(sibling,visualPerks(ability),{claimedRoleId:current.role_id,offRole,rolePenalty,visualStartedAt:inputAt});
      remainingDinnerSeats(this.db,task.party_id,sibling);
      this.db.prepare("UPDATE service_tasks SET state='claimed',claimed_by_character_id=?,context_json=?,updated_at=? WHERE id=?")
        .run(account.characterId,JSON.stringify(sibling),Date.now(),row.id!);
      this.coworkers.takeOver(shiftId,String(row.id));
    }
    const claim=()=>this.db.prepare("UPDATE service_tasks SET state = 'claimed', claimed_by_character_id = ?, context_json = ?, updated_at = ?, due_at = ?, activity_id = ? WHERE id = ?")
      .run(account.characterId, JSON.stringify(context), Date.now(), dueAt, task.activity_id, task.id);
    if(payload.drinkLoads!==undefined)transaction(this.db,()=>{
      const reserve=this.db.prepare(`UPDATE service_tasks SET state='claimed',claimed_by_character_id=?,updated_at=?,
        context_json=json_set(context_json,'$.loadingFor',?) WHERE id=? AND service_shift_id=? AND state='open'`);
      for(const drink of (context.drinkLoad as DrinkLoad).slice(1)){
        if(!reserve.run(account.characterId,inputAt,task.id,drink.taskId,shiftId).changes)
          throw new ApiError(409,"That drink is no longer available.");
      }
      claim();
    });
    else claim();
    if(payload.drinkLoads!==undefined)
      for(const drink of (context.drinkLoad as DrinkLoad).slice(1))this.coworkers.takeOver(shiftId,drink.taskId);
    this.coworkers.takeOver(shiftId,task.id);
    if(this.managerCalls.get(shiftId)?.id===task.id)this.managerCalls.delete(shiftId);
    this.bump(shiftId);
    this.emitSnapshot(shiftId);
    if(pickup)return {taskId:task.id,...(carryClean?{cleanCarried:true}:carryBag?{bagCarried:true}:{drinkCarried:true})};
    return { taskId: task.id, claimed: true, offRole, rolePenalty,
      ...(task.activity_id==="server-two-bite-check" && task.party_id && context.checkback?
        guestFeedback(this.db,shiftId,task.party_id,inputAt):{}),
      ...(context.seating || context.checkCents!=null ? {claimVersion:activeShift(this.db,shiftId).version} : {}),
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

  // The player can empty the glass and start again right up to Keep. Only
  // the accepted recipe spends effort, rolls for spills or creates a tray.
  private takeGlass(shiftId:string,worker:string,current:any,taskId:string,inputAt:number){
    // An edge drag is one hand pickup. Reserve only this glass, in
    // the same transaction as the pour. A refusal rolls stock back.
    if(current.tray_at || carriedDishes(this.db,shiftId).some(t=>t.workerId===worker) ||
      this.db.prepare(`SELECT 1 FROM service_tasks WHERE service_shift_id=? AND state='claimed'
        AND claimed_by_character_id=? AND (activity_id='server-delivery-seat-match'
        OR json_extract(context_json,'$.cleanCarried')=1 OR json_extract(context_json,'$.bagCarried')=1)`)
        .get(shiftId,worker))
      throw new ApiError(409,"Finish the load you are carrying before taking another glass.");
    // Match the physical tray's packed center (x 540, y 252) so a
    // bartender already holding a tray starts with a balanced glass.
    const hand=this.db.prepare(`UPDATE service_tasks SET state='claimed',claimed_by_character_id=?,
      phase_index=1,updated_at=?,context_json=json_set(context_json,'$.drinkCarried',json('true'),
      '$.drinkRun',id,'$.trayPositions',json_array(252*1024+540),'$.traySize',?)
      WHERE id=? AND service_shift_id=? AND state='open'`)
      .run(worker,inputAt,current.serving_tray??"",taskId,shiftId);
    if(!hand.changes)throw new ApiError(409,"The drink is no longer available.");
    barPickup(this.db,this.registry,taskId,shiftId,null,inputAt);
  }

  private keepDrink(account:Pick<AuthenticatedAccount,"characterId">,current:any,shiftId:string,
    payload:Record<string,unknown>,at:number){
    const result=transaction(this.db,()=>{
      const task=this.db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=?
        AND activity_id=? AND state='claimed' AND claimed_by_character_id=?`)
        .get(String(payload.taskId??""),shiftId,BEVERAGE,account.characterId) as any;
      if(!task)throw new ApiError(409,"Start pouring this drink first.");
      const context=this.ticketContext(task);
      if(!context.visual || payload.phase!==task.phase_index)
        throw new ApiError(400,"Finish the whole drink before keeping it.");
      const parts=checkedPours(payload.pours,phaseCount(task,context)-task.phase_index,at-Number(context.visualStartedAt));
      let receipt:Record<string,unknown>={};
      for(const [i,part] of parts.entries()){
        receipt=this.actOnTask(account,current,shiftId,{taskId:task.id,phase:task.phase_index+i,
          action:part.action,inputs:part.inputs,tapSlot:payload.tapSlot,iceScoops:payload.iceScoops,destination:payload.destination},false,undefined,at,part.elapsedMs);
        if(receipt.exhausted)break;
      }
      return receipt;
    });
    this.emitSnapshot(shiftId);
    return result;
  }

  // A single Send commits all the seats. Reuse the normal scoring, stock,
  // payment and kitchen paths inside one transaction. An invalid last seat
  // must never leave the first seat on a bill or the grill.
  private sendCourse(account:AuthenticatedAccount,current:any,shift:string,payload:Record<string,unknown>,at:number){
    if(!this.walkToWork || this.rehearsal || !Number.isInteger(payload.tableNumber))
      throw new ApiError(400,"Select a table.");
    const lines=payload.courseLines;
    if(!Array.isArray(lines) || !lines.length || lines.length>16 ||
        lines.some(l=>!Number.isInteger(l?.seat) || !Array.isArray(l.inputs) || typeof l.inputs[0]!=="string"))
      throw new ApiError(400,"Choose an item for each seat.");
    const bySeat=new Map(lines.map(l=>[l.seat,l]));
    if(bySeat.size!==lines.length)throw new ApiError(400,"Choose each seat once.");
    const previous=this.batchShift;
    this.batchShift=shift;
    try{
      const result=transaction(this.db,()=>{
        const origin=this.db.prepare(`SELECT * FROM service_tasks WHERE id=? AND service_shift_id=?
          AND state='claimed' AND claimed_by_character_id=? AND activity_id IN ('server-contextual-greeting','server-seat-order')`)
          .get(String(payload.taskId),shift,account.characterId) as any;
        if(!origin || origin.phase_index!==payload.phase || !origin.party_id)
          throw new ApiError(409,"This order changed. Reopen the table.");
        const ctx=this.ticketContext(origin);
        if(!ctx.conversation || ctx.practice || ctx.guestChallenge || !ctx.visual)
          throw new ApiError(409,"Open the order first.");
        const spoken=talk(origin,ctx).conversation;
        if(!spoken.courseSeats || spoken.part==="tone" || !ctx.deferredOrder && !spoken.courseLast)
          throw new ApiError(409,"Wait for the rest of the table.");
        if(spoken.courseSeats.length!==lines.length || spoken.courseSeats.some(seat=>!bySeat.has(seat)))
          throw new ApiError(400,"Complete each seat's order.");
        if(!ctx.deferredOrder){
          const layout=getLayout(this.db,this.registry,String(activeShift(this.db,shift).restaurant_id),false);
          if(!(layout.pos as {tablets:boolean}).tablets)throw new ApiError(409,"Send from a POS terminal.");
          // Move the last speaker to the same unbilled state as the previous
          // speakers. This records attention only. No player notes are created.
          if(!ctx.withEntree)this.actOnTask(account,current,shift,{taskId:origin.id,phase:origin.phase_index,
            deferOrder:true,eyeContactMs:payload.eyeContactMs,
            laughMs:bySeat.get(spoken.speaker?.seat)?.inputs[2]},false,undefined,at);
        }
        const group=ctx.courseGroup??origin.id;
        const tickets=this.db.prepare(`SELECT * FROM service_tasks WHERE service_shift_id=? AND party_id=?
          AND activity_id=? AND state='claimed' AND claimed_by_character_id=?
          AND coalesce(context_json->>'courseGroup',id)=? ORDER BY rowid`)
          .all(shift,origin.party_id,origin.activity_id,account.characterId,String(group)) as any[];
        let receipt:Record<string,unknown>={};
        let mistake:unknown;
        for(const task of tickets){
          const c=this.ticketContext(task);
          if(!c.deferredOrder && !(task.id===origin.id && c.withEntree))throw new ApiError(409,"Finish listening first.");
          const count=phaseCount(task,c);
          for(let phase=task.phase_index;phase<count;phase++){
            const line=talk({...task,phase_index:phase},c).conversation;
            const seat=line.speaker?.seat;
            const entry=seat && bySeat.get(seat);
            if(!entry || !bySeat.delete(seat!))throw new ApiError(400,"Complete each seat's order.");
            const inputs=[...entry.inputs];
            const category=line.part==="main"?"entrees":line.part==="starter"?"appetizers":line.part==="dessert"?"desserts":"drinks";
            const row=line.menu.find(r=>r.id===inputs[0] && r.category===category);
            if(!row)throw new ApiError(400,"Choose an item from the current course.");
            if(typeof entry.modifier==="string")inputs[1]=row.modifiers.indexOf(entry.modifier);
            if(line.withSide && typeof entry.sideModifier==="string")
              inputs[4]=line.menu.find(r=>r.category==="sides" && r.id===inputs[3])?.modifiers.indexOf(entry.sideModifier);
            receipt=this.actOnTask(account,current,shift,{taskId:task.id,phase,inputs,
              tableNumber:payload.tableNumber,eyeContactMs:payload.eyeContactMs},false,undefined,at);
            mistake??=receipt.guestMistake;
          }
        }
        if(bySeat.size || !receipt.completed)throw new ApiError(409,"Check the seats on this course.");
        return {...receipt,...(mistake?{guestMistake:mistake}:{}),taskId:origin.id,courseSent:true,tableNumber:payload.tableNumber};
      });
      this.batchShift=previous;
      this.emitSnapshot(shift);
      return result;
    }finally{this.batchShift=previous;}
  }

  // Listening advances the speaker without ringing in food. When a ticket
  // is fully heard, rewind to its first unwritten line for POS entry. The
  // worker can then hear the next pair without going back to the terminal.
  private noteOrder(task:any,c:Record<string,unknown>,worker:string,now:number){
    const shift=task.service_shift_id,party=task.party_id;
    const result=transaction(this.db,()=>{
      tableWork(this.db,task,c,worker,now,false);
      c.noteTaker??=worker;
      c.courseGroup??=task.id;
      remainingDinnerSeats(this.db,party,c);
      c.noteStart??=task.phase_index;
      c.orderedAt??=now;
      c.visualStartedAt=now;
      const more=task.phase_index+1<phaseCount(task,c);
      const phase=more?task.phase_index+1:Number(c.noteStart);
      c.voicePhase=phase;
      c.voiceReplay=!more;
      let nextTaskId:string|undefined;
      let challenge;
      if(more){
        c.notingOrder=true;
        challenge=recipeForClient(visualChallenge({...task,phase_index:phase},c));
      }else{
        delete c.noteStart;
        delete c.notingOrder;
        c.deferredOrder=true;
        if(task.activity_id==="server-seat-order" && (c.withEntree || Number(c.dinnerTray)<Number(c.dinnerTrays))){
          const next={chainIndex:PARTY_CHAIN.indexOf(task.activity_id),part:"main",tomato:false,pauseMs:0,
            ...(c.withEntree?{course:2,courses:2,pairedStarter:c.item,
              quantity:Number(this.db.prepare("SELECT quantity FROM party_orders WHERE party_id=?").get(party)?.quantity??1)}
              :{course:c.course??1,courses:c.courses??1,dinnerTray:Number(c.dinnerTray)+1}),
            ...(!c.withEntree?{courseGroup:c.courseGroup}:{}),
            visual:true,visualStartedAt:now,visualSafety:c.visualSafety,claimedRoleId:c.claimedRoleId,
            offRole:c.offRole,rolePenalty:c.rolePenalty,voicePhase:0,notingOrder:true};
          nextTaskId=this.createTask(shift,task.activity_id,party,null,next);
          c.notedNext=nextTaskId;
          this.db.prepare("UPDATE service_tasks SET state='claimed',claimed_by_character_id=? WHERE id=?")
            .run(worker,nextTaskId);
          challenge=recipeForClient(visualChallenge({...task,id:nextTaskId,phase_index:0},next));
        }
      }
      this.db.prepare("UPDATE service_tasks SET context_json=?,phase_index=?,updated_at=? WHERE id=?")
        .run(JSON.stringify(c),phase,now,task.id);
      this.bump(shift);
      return {taskId:task.id,noted:true,completed:false,...(nextTaskId?{nextTaskId}:{}),
        ...(challenge?{challenge,nextPhaseIndex:nextTaskId?0:phase}:{deferredOrder:true,nextPhaseIndex:null})};
    });
    this.emitSnapshot(shift);
    return result;
  }

  private actOnTask(account: Pick<AuthenticatedAccount,"characterId">, current: any, shiftId: string,
    payload: Record<string, unknown>, turnPan=false, failure?:PanFailure, inputAt=Date.now(),pourElapsed?:number,reads?:FrameReads): Record<string, unknown> {
    if (current.kind !== "employee") throw new ApiError(403, "Guests influence service through guest challenges, not employee task controls.");
    const task = this.db.prepare("SELECT * FROM service_tasks WHERE id = ? AND service_shift_id = ? AND state IN ('open','claimed')").get(String(payload.taskId ?? ""), shiftId) as any;
    if (!task) throw new ApiError(404, "Available task not found.");
    if (task.claimed_by_character_id && task.claimed_by_character_id !== account.characterId) throw new ApiError(409, "A coworker owns this task.");
    const context = this.ticketContext(task);
    if(task.activity_id===BEVERAGE && context.dispenserId){
      const slot=payload.tapSlot;
      if(payload.destination==="carry"){
        if(slot!==undefined || pourElapsed===undefined)throw new ApiError(400,"Choose the hand or a pickup spot.");
      }else if(typeof slot!=="number" || !Number.isSafeInteger(slot) || !freeSlot(this.db,String(context.dispenserId),slot))
        throw new ApiError(409,"Choose an empty spot for the glass.");
      context.dispensedSlot=slot;
      if(context.sodaGun && (pourElapsed===undefined || !Number.isFinite(context.visualStartedAt)))
        throw new ApiError(400,"Finish a measured pour with the bar gun.");
    }
    const visual = context.visual === true;
    if(task.activity_id==="server-delivery-seat-match" && current.tray_at)
      throw new ApiError(409,"Pick up the tray you set down first.");
    if(context.loadingFor)throw new ApiError(409,"Finish loading the tray first.");
    if(context.freePour && context.drinkCarried && !task.party_id)throw new ApiError(409,"Bring the drinks to a table.");
    const loadingDrinks=context.drinkTray && task.phase_index===0;
    if(this.walkToWork && !this.rehearsal && context.drinkOnly && (!visual || (!context.drinkCarried && !loadingDrinks)))
      throw new ApiError(409,"Carry the drinks to the table and start serving there.");
    if(context.trashBag || (context.cleanLoad && (!context.cleanCarried || !visual)))
      throw new ApiError(409,"Pick up the load and take it to its destination.");
    const cleaning = isCleaning(challengeKind(task)) || challengeKind(task)==="restock";
    if (cleaning && !visual) throw new ApiError(409, "Start cleaning before submitting a wipe.");
    const firstGreeting=task.activity_id==="server-contextual-greeting" && task.phase_index===0;
    if(reads && !firstGreeting)delete reads.workLayout;
    let writtenTableId:string|undefined;
    let floorEffects:FurnitureEffectsSummary|undefined;
    if(!this.rehearsal && !turnPan && (this.walkToWork || context.cleanup==="spills")){
      const layout=this.workLayout(shiftId,firstGreeting?reads:undefined);
      floorEffects=layout.furnitureEffects as FurnitureEffectsSummary;
      requireWorkPosition(this.db,this.registry,current,layout,task,context,challengeKind(task),this.walkToWork);
      // Accept transcription mistakes for real destinations. A made-up number
      // would otherwise silently send the runner back to the correct table.
      if(context.conversation && payload.tableNumber!==undefined){
        writtenTableId=diningTables(layout,this.registry.furnitureById).find(t=>t.label==="T"+payload.tableNumber)?.tableObjectId;
        if(!writtenTableId)throw new ApiError(400,"That table isn't in this restaurant. Check the table number.");
      }
      if(this.walkToWork && !context.practice && !context.guestChallenge && context.conversation && task.party_id &&
          (task.activity_id==="server-seat-order" || task.phase_index>0)){
        const pos=layout.pos as {tablets:boolean,terminalIds:string[]};
        if(payload.deferOrder===true){
          if(!pos.tablets && !pos.terminalIds.some(id=>(layout.interactionPoints as any)?.[id]?.length))
            throw new ApiError(409,"No POS terminal is available.");
        }else if(payload.repeatOrder!==true && payload.checkIds!==true && !context.deferredOrder && (!pos.tablets || context.notingOrder))
          throw new ApiError(409,"Use N to type in your notepad. Send from a POS terminal.");
      }
    }
    const now=Math.max(inputAt,Number(context.visualStartedAt??0),Number(context.panAt??0),Number(task.created_at));
    const attended=context.panAttended===true;
    let cooked:PanFinish|undefined;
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
      const side=challenge.recipe?.sideCooking;
      if(!failure && side && this.walkToWork && !this.rehearsal && task.phase_index+1>=phaseCount(task,context)){
        if(!side.startedAt)throw new ApiError(409,"Start the side first.");
        if(now<side.startedAt+side.seconds*1000)throw new ApiError(409,side.label+" still cooking.");
      }
      // A premature pull can miss the finish, but a raw order cannot
      // skip an entire live stage and go straight to the pass.
      if(!failure && this.timedService && !this.rehearsal && challenge.recipe?.stageSeconds &&
          panHeat(challenge,start,now)<challenge.target*.70)
        throw new ApiError(409,"Still cooking. Leave it on the heat a little longer.");
      // Ignore any duration supplied by the player.
      const flips=Number(context.flipCount??(payload.finish===true?0:1));
      const heat=panHeat(challenge,start,now);
      const angle=panRotation(payload.rotation===undefined?context.panRotation:payload.rotation);
      cooked=panFinish(challenge,heat,flips,angle);
      if(challenge.recipe?.action==="grill" && challenge.targetTempF)context.cookFinish=grillFinish(challenge,heat);
      payload={taskId:task.id,phase:payload.phase,action:payload.action,
        inputs:[heat,angle,flips]};
      delete context.flipCount;
      delete context.checkReadyAt;
      delete context.panAt;
      delete context.panRotation;
      delete context.panLabel;
      delete context.panAttended;
      delete context.burner;
      delete context.burnerObjectId;
      delete context.burnerPosition;
    }
    if(this.walkToWork && !this.rehearsal && context.checkCents!=null && !context.practice && !context.guestChallenge && !visual)
      throw new ApiError(409,"Present the check to the guests first.");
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
    // Older clients can still send a second choice. Keep its inputs and use the same scoring path.
    const action = phase.actions[0];
    if (!phase.actions.includes(String(payload.action ?? (visual ? action : ""))))
      throw new ApiError(400, "Choose one of the current phase actions.");
    const played=visual?visualChallenge(task,context):null;
    if(context.looseBar && task.party_id && played?.recipe?.serving && Array.isArray(payload.inputs)){
      // An unsolicited single glass has no assigned recipient. The player
      // selects the seat by actually putting the drink there.
      const seat=payload.inputs[0];
      if(!Number.isInteger(seat) || seat<1 || seat>played.recipe.serving.seats.length || payload.inputs.length!==1)
        throw new ApiError(400,"Hand the glass to one seated guest.");
      played.sequence=[seat];
      (context.seatPlan as SeatPlan).targets=[seat];
    }
    const drinksStep=played?.conversation?.part==="drink" || played?.conversation?.part==="refill";
    if(payload.checkIds===true){
      if(!drinksStep || !played?.conversation?.verifyIds || !task.party_id || context.deferredOrder)
        throw new ApiError(409,"Check IDs while taking the drink order.");
      const opening=(context.guestVoice as ReturnType<typeof newPreferences>)?.plan?.opening;
      const seats=context.part==="refill"?[Number(context.refillSeat??0)+1]:
        opening?opening.flatMap((slot,i)=>barRecipe(recipeItem(slot,context.board as Board)?.id??"")?.alcoholic?[i+1]:[]):
          Array.from({length:Number(this.db.prepare("SELECT size FROM parties WHERE id=?").get(task.party_id)!.size)},(_,i)=>i+1);
      const reply=transaction(this.db,()=>{
        const check=inspectIds(this.db,shiftId,task.party_id,seats,account.characterId,payload,now);
        if(check.idsChecked)this.db.prepare("UPDATE service_tasks SET context_json=json_remove(context_json,'$.verifyIds'),updated_at=? WHERE id=?")
          .run(now,task.id);
        return check;
      });
      if(reply.idResult || reply.idsChecked){
        this.bump(shiftId);
        this.emitSnapshot(shiftId);
      }
      return {taskId:task.id,...reply};
    }
    if(drinksStep && played?.conversation?.verifyIds && payload.repeatOrder!==true)
      throw new ApiError(409,"Check IDs first.");
    if(payload.escort==="decline"){
      if(!this.timedService || this.rehearsal || task.activity_id!==PARTY_CHAIN[0] || !task.party_id ||
          !played?.seating?.canDecline || context.escort || context.practice || context.guestChallenge ||
          this.coworkers.carrying(shiftId,task.id) || !this.turnAway(shiftId,task.party_id,task.id,now))
        throw new ApiError(409,"Only a party still waiting at the host stand can be turned away.");
      this.emitSnapshot(shiftId);
      return {taskId:task.id,completed:true,turnedAway:true,message:"Party turned away."};
    }
    if(turnPan)delete context.firstFlipHeat;
    if(payload.continueServing===true || context.handedOut){
      if(!played?.recipe?.serving || played.kind!=="tray" || !task.party_id || !played.parts || !Array.isArray(payload.inputs))
        throw new ApiError(409,"Start serving at the table first.");
      const inputs=payload.inputs,prior=context.handedOut as number[]|undefined;
      if(prior?.some((seat,i)=>seat && inputs[i]!==seat))
        throw new ApiError(409,"A guest already received that item.");
      if(payload.continueServing===true){
        // Count the items already handed out without settling the ticket,
        // revealing the correct seats or awarding another action per plate.
        const {accuracy}=judgeSeats(played.recipe.serving.seats,played.sequence,played.parts,inputs,true);
        if(!prior || prior.some((seat,i)=>inputs[i]!==seat)){
          context.firstHandoffAt??=now;
          const times=context.handoffTimes as number[]|undefined;
          context.handoffTimes=inputs.map((seat:number,i:number)=>seat?(times?.[i]||now):0);
          context.handedOut=inputs;
          context.handoffAccuracy=accuracy;
          this.db.prepare("UPDATE service_tasks SET context_json=?,updated_at=? WHERE id=?")
            .run(JSON.stringify(context),now,task.id);
          this.bump(shiftId);
          this.emitSnapshot(shiftId);
        }
        const served=inputs.filter(Boolean).length;
        return {taskId:task.id,completed:false,servingSaved:true,served,outstanding:inputs.length-served,accuracy};
      }
      delete context.handedOut;
      delete context.handoffAccuracy;
    }
    const attention=eyeContactBonus(played?.conversation,payload.eyeContactMs,now-Number(context.visualStartedAt??now));
    if(payload.deferOrder===true){
      if(!this.walkToWork || this.rehearsal || !played?.conversation || played.conversation.part==="tone" ||
        context.deferredOrder || !task.party_id || payload.inputs!==undefined || payload.repeatOrder)
        throw new ApiError(409,"Listen while the guest is ordering. Use N for notes.");
      const noted=(context.noteAttention??={}) as Record<number,number>;
      noted[task.phase_index]=attention;
      // The course may be sent minutes later. Only the original speaker's
      // live window can earn the bonus, just as with eye contact.
      if(timedLaugh(played.conversation,payload.laughMs,now-Number(context.visualStartedAt??now))){
        const laughs=(context.sharedLaugh??={}) as Record<number,string>;
        laughs[task.phase_index]=account.characterId;
      }
      return this.noteOrder(task,context,account.characterId,now);
    }
    if(payload.repeatOrder===true){
      if(!played?.conversation || played.conversation.part==="tone" || context.deferredOrder || !task.party_id)
        throw new ApiError(409,"Ask while the guest is placing an order.");
      const {conversation}=talk(task,{...context,voiceReplay:false});
      if(!this.rehearsal && !context.practice){
        this.db.prepare("UPDATE parties SET satisfaction=MAX(0,satisfaction-2) WHERE id=?").run(task.party_id);
        this.db.prepare(`INSERT INTO review_evidence(id,service_shift_id,party_id,dimension,delta,fact,created_at)
          VALUES(?,?,?,'service',-2,'Had to repeat an order',?)`).run(newId("evidence"),shiftId,task.party_id,now);
      }
      // Repeating speech grants neither a second laugh cue nor a new deadline.
      this.bump(shiftId);
      this.emitSnapshot(shiftId);
      return {taskId:task.id,phase:task.phase_index,repeatedOrder:true,conversation:{...conversation,laughAtMs:0}};
    }
    const visualSafety=Number(context.visualSafety??0);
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
        if(payload.escort==="answer"){
          const result=checkpoint(answerGuest(context,plan,payload.choice,now));
          this.emitSnapshot(shiftId);
          return result;
        }
        if(payload.escort!=="lead")throw new ApiError(409,"Choose a table and walk the party there.");
        const seats=Array.from({length:plan.guests},(_,i)=>i);
        const result=transaction(this.db,()=>{
          const house=String(activeShift(this.db,shiftId).restaurant_id);
          seatParty(this.db,this.registry,shiftId,house,task.party_id,
            plan,plan.choices?[payload.tableCode,...seats]:seats);
          delete plan.canDecline;
          delete plan.question;
          context.escort={ledAt:now,table:plan.table,menus:[]};
          if(plan.table.includes("+"))joinRows(this.db,this.registry,task.party_id,shiftId);
          // The host keeps the same claim when returning to this ticket at
          // the table. Supply the offer now, before any seat is occupied.
          const suggestion=moveOffer(this.db,this.registry,shiftId,house,task.party_id,plan);
          if(suggestion)plan.move=suggestion.offer;
          return checkpoint({leading:true,table:plan.table});
        });
        this.emitSnapshot(shiftId);
        return result;
      }
      if(!escort.sittingAt){
        if(payload.escort==="move"){
          const house=String(activeShift(this.db,shiftId).restaurant_id);
          const result=transaction(this.db,()=>{
            const moved=moveGuests(this.db,this.registry,shiftId,house,task.party_id,context,plan,payload.tableCode,now);
            return checkpoint(moved?{leading:true,moved:true,table:(context.seating as Seating).table}:{moveUnavailable:true});
          });
          this.emitSnapshot(shiftId);
          return result;
        }
        if(payload.escort!=="seat")throw new ApiError(409,"Seat the party first.");
        delete plan.move;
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
      // A live escort bypasses judgeStep. Roll once on the party's final penalty.
      if(!placement.success)placement=missedStep(-placement.modifier,placement.outcome,visualSafety);
      placement.modifier+=Number(context.hospitality??0);
    }
    const step = placement ?? (failure ? {success:false,modifier:-88,softened:false,outcome:failure}
      : played ? judgeStep(played, payload.inputs,
      pourElapsed ?? now - Number(context.visualStartedAt), visualSafety, turnPan) : null);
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
    const placements=Array.isArray(payload.inputs)?payload.inputs:[];
    const misplaced=correction?.seats.findIndex((seat,i)=>placements[i]>0 && placements[i]!==seat)??-1;
    if(correction){
      context.passingUntil=now+1000*correction.seconds;
      context.misplacedLoss=correction.loss;
      if(played?.parts?.[misplaced]?.kind==="drink")context.misplacedDrink=true;
    }
    const greeting=played?.conversation?.part==="tone";
    const deferredOrder=context.deferredOrder===true;
    const eyeContactPercent=deferredOrder?
      ((context.noteAttention as Record<number,number>|undefined)?.[task.phase_index]??0):attention;
    if(task.phase_index+1>=phaseCount(task,context))delete context.deferredOrder;
    const waitingForDrinks=greeting && now<Number(context.drinkReadyAt);
    const welcome=step && "rapport" in step && "tone" in step && typeof step.rapport==="number" && typeof step.tone==="number"
      ?{tone:step.tone,rapport:step.rapport}:undefined;
    let greetingSatisfaction:number|undefined;
    if(greeting)chooseTone(context,welcome?.tone??(payload.inputs as number[])[0]!,welcome?.rapport);
    if(played?.conversation){
      if(!greeting)writeTicket(context,payload);
      context.voicePhase=task.phase_index+1;
      context.voiceReplay=false;
    }
    if (visual) context.visualStartedAt = now;
    const offRole = current.role_id !== task.owner_role_id && !hostWipe(current.role_id,context);
    const attributeValues=characterAttributes(this.db,account.characterId);
    const ability=training(this.db,this.registry,account.characterId,attributeValues).roles.find(r=>r.id===task.owner_role_id);
    const rolePenalty=offRole?(ability?.cover??18):0;
    const energy=condition(this.db,shiftId,account.characterId,now,now,undefined,attributeValues);
    const gear = gearForAction(this.db, this.registry, account.characterId, task.owner_role_id,shiftId,current.role_id,task.activity_id,context);
    const taskRole = this.registry.roleById.get(task.owner_role_id);
    const attributeBonus = taskRole ? scoreAttributes(taskRole, attributeValues, gear.stats) : 0;
    for (const [stat,value] of Object.entries(styleRatings(this.db,account.characterId)))gear.stats[stat]=(gear.stats[stat]??0)+value;
    const strain=toll(challengeKind(task),!!failure || step?.success===false,
      !!(step && "traySpilled" in step && step.traySpilled),attributeValues,gear.stats,context);
    // A round still costs one trip. Splitting the conversation by diner
    // shouldn't exhaust the server before the tray reaches a large party.
    if(played?.conversation?.part==="drink" && Number(context.drinkLines)>1){
      strain.physical/=Number(context.drinkLines);
      strain.mental/=Number(context.drinkLines);
    }else if(context.dinnerTray&&!failure&&step?.success!==false&&!(step&&"traySpilled" in step&&step.traySpilled)){
      // One dinner tray is one trip. Share the normal cost across its
      // prompts, checks or seat placements. A miss still costs a full try.
      const parts=Math.max(1,phaseCount(task,context));
      strain.physical/=parts;
      strain.mental/=parts;
    }
    const fatigue=!this.timedService || this.rehearsal?0:fatiguePenalty(energy,strain);
    const exhausted=this.timedService && !this.rehearsal && !energy.exhausted && !energy.zen &&
      (energy.physical-strain.physical<1e-8 || energy.mental-strain.mental<1e-8);
    // Preserve the receipt breakdown, but personal items add only their
    // primary stats. Round the combined stat total just once.
    const accessoryBonus=taskRole?scoreAttributes(taskRole,attributeValues,gear.stats)-attributeBonus:0;
    const taskShift = activeShift(this.db, shiftId);
    const upkeep=context.surface==="restroom" || context.surface==="restroom-supplies"
      ?restroomWork(this.db,String(taskShift.restaurant_id),context.surface):undefined;
    if(upkeep?.early)context.preventive=true;
    const furnitureEffects = floorEffects??getFurnitureEffects(this.db, this.registry, taskShift.restaurant_id);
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
      ? calculateRivalryActionEffect(activeRivalry, { controlled: !failure, offRole })
      : null;
    const band=timingBand(task,activeRivalry?.intensityRank??0);
    const marker=1-Math.abs(2*((now-band.start)%band.period)/band.period-1);
    const gap=Math.abs(marker-band.center);
    const sharedLaugh=deferredOrder && (context.sharedLaugh as Record<number,string>|undefined)?.[task.phase_index]===account.characterId;
    const timing=step ? step.modifier+(sharedLaugh?5:0) : (this.timedService ? (gap<=band.radius?8:-Math.min(58,Math.round(22+(gap-band.radius)*86))) : 0);
    const finalPhase = task.phase_index + 1 >= phaseCount(task,context);
    const treeBonus=ability?.treeBonus[actionNode.get(task.activity_id)??""]??0;
    const proficiency=ability?ability.score+treeBonus+ability.controlled
      +(task.phase_index===0?ability.opener:0)+(finalPhase?ability.finish:0)+(step?.success?ability.correct:0)
      +Math.min(latePenalty,ability.late)+Math.min(Math.max(0,-timing),ability.miss+(context.ability==="steady-heat"?22:0)):0;
    const pressure=kitchenPenalty(this.db,shiftId,task.owner_role_id);
    const edition=failure?0:editionBonus(this.db,this.registry,account.characterId,current.role_id,task.owner_role_id,{
      activityId:task.activity_id,context,first:task.phase_index===0,final:finalPhase,controlled:true,success:!!step?.success,
      guest:!!task.party_id,rush:!!context.rush,late:latePenalty-(ability?.late??0),pressure,
      timing:timing+(ability?(ability.miss+(context.ability==="steady-heat"?22:0)):0),
    },shiftId);
    // The previous neutral stat adjustment of −1 is in the action base now.
    const focusBonus=context.rush===false && task.party_id && step?.success && now<=(mealDue??task.due_at) ? 2 : 0;
    const actionScore = failure ? 5 :
      Math.max(5, Math.min(100, 87 + timing + attributeBonus + furnitureModifier + accessoryBonus + focusBonus
      + proficiency + edition - latePenalty - rolePenalty - pressure - fatigue + (greeting?0:Number(context.toneEffect??0))));
    const score=eyeContactPercent && !failure?Math.min(100,Math.round(actionScore*(1+eyeContactPercent/100))):
      grillScore(actionScore,played,step && "accuracy" in step?Number(step.accuracy):undefined);
    const history = json<any[]>(task.history_json, []);
    if(cooked){
      if(played?.recipe?.heat[task.phase_index+1]==="baste")context.grillCarry=cooked;
      else delete context.grillCarry;
    }
    history.push({
      phaseId: phase.id,
      action,
      ...(cooked?{temperatureF:cooked.temperatureF}:{}),
      order:orderLine(played,context,writtenTableId,this.walkToWork && !this.rehearsal,
        {by:account.characterId,at:now,inputs:payload.inputs}),
      ...(eyeContactPercent?{eyeContactPercent}:{}),
      score,
      at: now,
      characterId: account.characterId,
      dutyRoleId:current.role_id,
      offRole,
      ...(step ? { visual: wash?{...wash,washRemaining:undefined}:step } : {}),
      attributeBonus, gearStats: gear.stats,
      furnitureModifier,
      proficiency,rolePenalty,accessoryBonus,pressure,focusBonus,edition,
      controlled: !failure,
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
    let producePrep:ReturnType<typeof prepToOrder>=[];
    let growth:ReturnType<typeof earn>|undefined,additionalGrowth:typeof growth;
    // A tray can combine several bar pickups and a server action. Return
    // the final balance of each class with the full amount just earned.
    function addGrowth(next:ReturnType<typeof earn>|undefined){
      if(!next)return;
      if(growth && growth.role===next.role){
        next.amount+=growth.amount;
        next.rankUp ||= growth.rankUp;
      }else if(growth)additionalGrowth=growth;
      growth=next;
    }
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
    let ringIn=false,carrying:string|undefined;
    const saveStep=() => {
      if(finalPhase && context.looseBar){
        if(!played?.recipe?.serving || !task.party_id || !placements.length)throw new ApiError(409,"Hand the drink to a seated guest.");
        ringIn=seatLooseGlass(this.db,shiftId,String(taskShift.restaurant_id),task.party_id,placements[0],task.id,context,now);
      }
      if(finalPhase && task.activity_id===BEVERAGE && context.sodaGun){
        if(payload.iceScoops!==0 && payload.iceScoops!==1)throw new ApiError(400,"Choose ice or no ice for this glass.");
        takeIce(this.db,shiftId,String(context.dispenserId),payload.iceScoops,now);
        context.iceScoops=payload.iceScoops;
        // The dispenser references a menu slot, which need not be the
        // recipe in the glass (e.g. sparkling water in the soda slot).
        context.servingDetails={course:"drink",...drinkGlass(context),
          ...context.servingDetails as object,glass:"tall",color:context.drinkColor,iceScoops:payload.iceScoops};
        Object.assign(rewards,dispenseGun(this.db,shiftId,String(taskShift.restaurant_id),now,
          played?.mix?.parts[0],(payload.inputs as number[])[1]!,pourElapsed));
      }
      if(finalPhase && task.activity_id==="cook-knife-prep" && task.party_id && !this.rehearsal){
        const coverage=step && "coverage" in step?Number(step.coverage):100;
        const accuracy=step && "accuracy" in step?Math.round(Number(step.accuracy)*coverage/100):score;
        const quality=coverage<75 || accuracy<40 ? 0 : accuracy+edition;
        producePrep=prepToOrder(this.db,String(taskShift.restaurant_id),context,now,quality,task.service_shift_id);
      }
      if(wash && played){
        this.washWear(shiftId,wash.machineHp,played.sequence.length,now);
        if(!finalPhase)context.washPieces=washLoad(this.db,shiftId,task.id,challengeKind(task)==="rack",context,now);
      }
      if(task.activity_id==="server-contextual-greeting" && task.phase_index===0 && task.party_id && !context.guestChallenge && !context.practice)
        recordGreeting(this.db,task.party_id,account.characterId);
      if(!context.escort && played?.seating && step?.success && task.party_id)
        seatParty(this.db,this.registry,shiftId,String(taskShift.restaurant_id),task.party_id,played.seating,payload.inputs);
      if(greeting)greetingSatisfaction=saveTone(this.db,task.party_id,context);
      if(this.timedService && !this.rehearsal)spend(this.db,shiftId,account.characterId,now,strain.physical,strain.mental);
      if(this.timedService && !this.rehearsal && !failure){
        if(played?.balance && this.walkToWork && !context.practice && !context.guestChallenge){
          const inputs=payload.inputs as number[];
          const count=trayCount(context);
          context.drinkRun??=task.id;
          context.trayPositions=inputs.slice(0,count);
          if(loadingDrinks)context.trayCup=played.balance.radii[0];
          if(context.trayPrior){
            let offset=(context.drinkLoad as DrinkLoad|undefined)?.reduce((n,d)=>n+d.count,0)??count;
            const earlier=otherOnTray(this.db,shiftId,account.characterId,task.id,context.drinkRun);
            const update=this.db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?");
            for(const group of context.trayPrior as TrayGroup[]){
              const old=earlier.find(row=>row.id===group.taskId);
              if(!old)throw new ApiError(409,"The contents of this tray changed.");
              const c=JSON.parse(String(old.context_json));
              const end=offset+group.items.length;
              c.trayPositions=Array.from({length:trayCount(c)},(_,i)=>c.handedOut?.[i]?0:inputs[offset++]);
              if(offset!==end)throw new ApiError(409,"The contents of this tray changed.");
              update.run(JSON.stringify(c),old.id!);
            }
            delete context.trayPrior;
          }
        }
        if(loadingDrinks && played?.balance){
          context.drinkCarried=true;
          if(context.drinkLoad){
            // Share the balance step, keeping pour scores, recipes, orders
            // and subsequent seat handoffs on their original tickets.
            const carry={...visualPerks(ability),offRole,rolePenalty,claimedRoleId:current.role_id,
              visual:true,visualStartedAt:now,drinkCarried:true,drinkRun:context.drinkRun,loadingFor:null};
            const load=this.db.prepare(`UPDATE service_tasks SET phase_index=1,updated_at=?,score_total=score_total+?,
              action_count=action_count+1,history_json=?,context_json=json_patch(context_json,?)
              WHERE id=? AND service_shift_id=? AND state='claimed' AND claimed_by_character_id=? AND phase_index=0
                AND json_extract(context_json,'$.loadingFor')=?`);
            let offset=Number(context.drinkTray);
            for(const drink of (context.drinkLoad as DrinkLoad).slice(1)){
              const group={...carry,traySize:context.traySize,trayCup:context.trayCup,
                trayPositions:(payload.inputs as number[]).slice(offset,offset+drink.count)};
              offset+=drink.count;
              if(!load.run(now,score,JSON.stringify(history),JSON.stringify(group),drink.taskId,shiftId,account.characterId,task.id).changes)
                throw new ApiError(409,"The drinks on this tray changed.");
              if(context.barWell)addGrowth(barPickup(this.db,this.registry,drink.taskId,shiftId,account.characterId,now));
            }
            delete context.drinkLoad;
          }
          if(context.barGlass)addGrowth(barPickup(this.db,this.registry,task.id,shiftId,account.characterId,now));
          handleFood(this.db,task,context,account.characterId,now);
        }
        if(!deferredOrder)tableWork(this.db,task,context,account.characterId,now,finalPhase);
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
      if(!this.rehearsal && !context.freePour && !context.preventive)
        earnShiftLoot(this.db,shiftId,account.characterId,task.owner_role_id,current.role_id,score,!!failure,
          context.practice || context.guestChallenge?null:now);
      if (!failure && gear.boost) spendBoost(this.db, gear.boost);
      if (!failure && gear.consume)this.db.prepare("DELETE FROM house_stock WHERE id=? AND shift_id=? AND borrower=?")
        .run(gear.consume,shiftId,account.characterId);
      // Give the actual conversation its full window. A late hello already
      // earns its own lateness penalty and shouldn't time out the first seat.
      const nextDue=greeting && context.drinkReadyAt
        ?now+(task.due_at-task.created_at):task.due_at;
      if(waitingForDrinks)this.pauseForMenus(task,context,now,task.score_total+score,history);
      else this.db.prepare(`UPDATE service_tasks SET state = ?, phase_index = ?, claimed_by_character_id = ?, score_total = score_total + ?,
        action_count = action_count + 1, context_json = ?, history_json = ?, updated_at = ?, completed_at = ?, due_at = ? WHERE id = ?`)
        .run(finalPhase ? "completed" : "claimed", finalPhase ? task.phase_index : task.phase_index + 1,
          account.characterId, score, JSON.stringify({ ...context, offRole, rolePenalty }), JSON.stringify(history), now, finalPhase ? now : null, nextDue, task.id);
      if (turnPan && !finalPhase && (failure || !attended)) this.unclaim(shiftId,account.characterId,task.id);
      if(finalPhase && context.freePour && task.activity_id===BEVERAGE){
        const pourScore=Math.round((task.score_total+score)/(task.action_count+1));
        this.db.prepare("UPDATE service_tasks SET state='poured' WHERE id=?").run(task.id);
        const byHand=payload.destination==="carry" && !!context.dispenserId;
        // One handheld cup cannot fill (or reserve) a multi-guest round.
        const roundId=byHand && context.roundSize!==1?undefined:context.roundId;
        const glass=this.createTask(shiftId,"server-delivery-seat-match",null,null,{freePour:true,drinkOnly:true,menuId:"house",
          roundId,drinkId:context.drinkId,drinkLabel:context.drinkLabel,board:context.board,servingDetails:context.servingDetails,
          ...(context.dispenserId?{dispenserId:context.dispenserId,dispensedSlot:context.dispensedSlot,
            ...(context.sodaGun?{barWell:context.dispenserId,drinkColor:context.drinkColor,gunDispensedMl:rewards.dispensedMl,iceScoops:context.iceScoops}:{})}:{}),
          pouredBy:account.characterId,pourScore,pourId:task.id,drinkTray:byHand?1:context.roundSize,seatPlan:{seats:[],targets:[],sides:[]}},115);
        if(byHand){
          this.takeGlass(shiftId,account.characterId,current,glass,now);
          carrying=glass;
        }
        useStation(this.db,String(taskShift.restaurant_id),"drinks",this.offerWipe(shiftId));
        rewards.pourScore=pourScore;
      }else if(finalPhase){
        if(context.freePour){
          const pourGrowth=this.collectPour(task,context,now);
          if(context.pouredBy===account.characterId)addGrowth(pourGrowth);
          rewards.pourScore=Number(context.pourScore);
          earnShiftLoot(this.db,shiftId,account.characterId,task.owner_role_id,current.role_id,score,false,now);
        }
        Object.assign(rewards,this.finishTask({ ...task, context_json: JSON.stringify(context), history_json: JSON.stringify(history) }, activity, failure ? null : account.characterId, Math.round((task.score_total + score) / (task.action_count + 1)),now));
      }
      if(finalPhase && !failure && !context.preventive && !(context.freePour && task.activity_id===BEVERAGE)){
        addGrowth(earn(this.db,account.characterId,task.activity_id,!!task.party_id));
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
    if (!failure && pourElapsed===undefined) this.emitSnapshot(shiftId);
    // Only an actual mistake in front of a diner merits a reaction. Numeric
    // score modifiers, missed optional jokes and behind-the-counter work do not.
    let guestMistake:{partyId:string,seat:number,kind:string}|undefined;
    if(task.party_id && played && (step?.success===false || (welcome && welcome.rapport<=35)) && !context.practice && !this.rehearsal){
      const partyId=String(task.party_id);
      if(correction){
        guestMistake={partyId,seat:correction.seats[misplaced]??1,kind:"seat"};
      }else if(played.conversation){
        guestMistake={partyId,seat:played.conversation.speaker?.seat??1,kind:greeting?"greeting":"order"};
      }else if(played.service){
        const wrong=played.sequence.findIndex((choice,i)=>placements[i]!==choice);
        guestMistake={partyId,seat:played.service.seats[wrong]??played.service.seats[0]??1,kind:played.service.stage};
      }else if(played.seating){
        guestMistake={partyId,seat:1,kind:"seating"};
      }
    }
    const returned=Number(rewards.returnedPlates??0)+Number(rewards.unavailablePlates??0);
    const returnNote=returned?[
      rewards.returnedPlates?"Sent back for a remake":"",
      rewards.unavailablePlates?"Sent back without a replacement":""
    ].filter(Boolean).join(" · "):"";
    return {
      taskId: task.id,
      phaseId: phase.id,
      ...(upkeep && "refill" in upkeep?{refill:upkeep.refill}:{}),
      ...(carrying?{carrying}:{}),
      ...(ringIn?{ringIn:true,message:"Served. Ring in this glass at the POS."}:{}),
      ...(wash?{washed:true}:{}),
      ...(eyeContactPercent?{eyeContactPercent}:{}),
      ...(producePrep.length?{producePrep}:{}),
      ...(exhausted?{exhausted:true}:{}),
      assessment,
      ...(guestMistake?{guestMistake}:{}),
      ...(welcome?{rapport:welcome.rapport,greetingSatisfaction}:{}),
      ...(step && "traySpilled" in step?{traySpilled:step.traySpilled}:{}),
      ...(correction?{servingCorrection:correction}:{}),
      ...(this.timedService && !this.rehearsal?{strain,fatigue}:{}),
      score,
      pressure,
      outcome: returnNote || (step?.outcome ?? (timing>0?"on target":timing<0?"outside the band":"complete")),
      ...(step ? { success: step.success, softened: step.softened, challengeModifier: step.modifier } : {}),
      completed: finalPhase,
      ...(waitingForDrinks?{waitingForDrinks:true}:{}),
      ...(returnNote?{handoff:returnNote}:finalPhase?this.handoff(task,context):{}),
      ...(finalPhase && task.party_id ? {guestResult:{...this.guestResult(task,context),
        ...(returned>=Number(context.quantity??1)?{served:false}:{})}} : {}),
      ...(growth ? {growth} : {}),
      ...(additionalGrowth ? {additionalGrowth} : {}),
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
      // These two challenge recipes always request the standard steak or medallion.
      const supply=availableMains(this.db,String(targetRestaurant.id),shiftId,this.timedService && !this.rehearsal,{variations:{},prices:{}});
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
      const pending=this.db.prepare(`SELECT id FROM service_tasks WHERE service_shift_id=? AND state IN ('open','claimed')
        AND json_extract(context_json,'$.surface')=?`).get(shiftId,surface);
      if(pending)return String(pending.id);
      const refill=surface==="restroom-supplies";
      return this.createTask(shiftId,refill?"host-busser-restroom-entry-standard":
        surface==="restroom"?"host-busser-closing-room":"dishwasher-clean-inspection",null,null,
        {surface,surfaceName,event:refill?"Refill dispensers":"Wipe "+surfaceName},10);
    };
  }

  private remake(task:any,c:Record<string,unknown>,replacing:number[],priorWaitPenalty:number){
    const {party_id:party,service_shift_id:shift}=task;
    const course=Number(c.course??1),quantity=replacing.length;
    const batch=prepForCourse(this.db,shift,c.menuId,course,quantity,c.tomato,tomatoSlices(c));
    // Plate numbers are relative to the original tray, not seat numbers.
    // A partial remake (and a subsequent spill) must keep the same target.
    const plan=c.seatPlan as SeatPlan|undefined;
    const indices=replacing.map(n=>(c.replacing as number[]|undefined)?.indexOf(n)??n-1);
    const targets=indices.map(i=>plan?.targets[i]);
    const sides=indices.map(i=>plan?.sides?.[i] || (i===1?c.secondSide:c.orderSide) || "");
    // Only returned plates need fresh ingredients. No new guest order or sale.
    const prep={...carryMeal(c),...batch,course,courses:c.courses??1,
      ...(c.reorderStage?nextOrderStep({...c,quantity},"prep"):{chainIndex:PARTY_CHAIN.indexOf("cook-knife-prep")}),
      ...(targets.every(n=>Number(n)>0)?{returnSeats:targets,returnSides:sides}:{}),
      menuId:c.menuId,part:c.part,tomato:isTomato(c.menuId,course,c.tomato),quantity,recook:true,replacing,priorWaitPenalty};
    if(!c.reorderStage)this.db.prepare("UPDATE parties SET service_phase='cook-knife-prep' WHERE id=?").run(party);
    if(batch.prepNeeds.length)this.createTask(shift,"cook-knife-prep",party,null,prep,116);
    else if(c.reorderStage)this.advanceReorder(task,prep);
    else this.advanceParty(party,"cook-knife-prep",prep);
  }

  private collectPour(task:any,context:Record<string,unknown>,at:number){
    // A committed gun stream has already used paid stock. Remove only that
    // serving's base supply cost. Keep modifiers and any other seats intact.
    const prepaid=context.gunDispensedMl?supplementCost(String(context.drinkId),context.board as Board):0;
    // Move the saved execution to the actual guest ticket exactly once.
    // The delivery advances service, even if another employee mixed it.
    const ticket=this.db.prepare(`UPDATE service_tasks SET state='completed',completed_at=?,updated_at=?,claimed_by_character_id=?,
      (score_total,action_count,history_json)=(SELECT score_total,action_count,history_json FROM service_tasks WHERE id=? AND state='poured'),
      context_json=json_set(CASE WHEN ?>0 THEN json_set(context_json,'$.menuSupplyCents',
        MAX(0,COALESCE(json_extract(context_json,'$.menuSupplyCents'),0)-?)) ELSE context_json END,'$.pourCredit',1)
      WHERE id=? AND party_id=? AND service_shift_id=? AND activity_id=? AND state='open' RETURNING *`)
      .get(at,at,String(context.pouredBy),String(context.pourId),prepaid,prepaid,String(context.roundId),task.party_id,task.service_shift_id,BEVERAGE);
    if(!ticket)throw new ApiError(409,"This round was already served.");
    this.finishTask(ticket,this.registry.activityById.get(BEVERAGE),String(context.pouredBy),Number(context.pourScore),at);
    const growth=earn(this.db,String(context.pouredBy),BEVERAGE,true);
    this.db.prepare("UPDATE service_tasks SET state='credited' WHERE id=?").run(String(context.pourId));
    return growth;
  }

  private finishTask(task: any, activity: any, characterId: string | null, score: number, at=Date.now(),handler=characterId): Record<string,number> {
    const rewards:Record<string,number>={};
    const dimension = DIMENSION_BY_ROLE[task.owner_role_id] ?? "service";
    const context = json<Record<string, unknown>>(task.context_json, {});
    if(context.barGlass)score=barGrade(this.db,task.id,score);
    if(task.activity_id==="chef-plate-inspection" && context.sideOrders){
      const sides=pullSides(this.db,task.service_shift_id,context,at);
      if(sides){
        // Sides account for a quarter of the plate. Preserve the same
        // adjustment for delivery assessment and the cook's task outcome.
        const factor=.75+sides.quality/400;
        score=Math.round(score*factor);
        context.sidePlates=sides.plates;
        this.db.prepare(`UPDATE service_tasks SET score_total=ROUND(score_total*?),
          context_json=json_set(context_json,'$.sidePlates',json(?),'$.sideCredit',?) WHERE id=?`)
          .run(factor,JSON.stringify(sides.plates),sides.prepaid,task.id);
        rewards.sidePortions=sides.portions;
        this.refillCleanup(task.service_shift_id);
      }
    }
    if(task.activity_id===BEVERAGE && task.party_id && context.deliverGlass)
      retireDrinkTrays(this.db,at,task.party_id);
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
        task.activity_id==="chef-plate-inspection"?"pass":task.activity_id===BEVERAGE && !context.pourCredit?"drinks":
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
        plateSettings(this.db,task.service_shift_id,task.party_id,context,served,Number(task.created_at??at),false,returned,task.id);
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
    // Only a plated main releases its pan. A finished pan no longer accrues
    // heat or reserves an operator. Cleanup also handles abandoned meals.
    const kitchenWork=challengeKind(task)==="sear"?"cook-heat-control":task.activity_id;
    const holding=this.walkToWork && timedMeal && !context.practice && task.activity_id==="cook-heat-control" && !friend;
    if(holding)holdMain(this.db,task.id,context,visualChallenge(task,context).recipe?.name??"Main",score);
    if(task.activity_id==="chef-plate-inspection" && timedMeal && this.walkToWork && !context.extra &&
        clearHeld(this.db,task.service_shift_id,at,task.party_id,context))this.refillCleanup(task.service_shift_id);
    if(!holding && !friend && !context.practice && task.service_shift_id && finishWork(this.db,task.service_shift_id,kitchenWork,context.cleanup,score,rewards,Number(washed??3),task.id,at,context.canId as string|undefined)){
      if(context.cleanup==="trash" && context.canId && rewards.cleared){
        this.createTask(task.service_shift_id,"dishwasher-scrape-waste",null,null,
          {cleanup:"haul",trashBag:true,canId:context.canId,worldPosition:context.bagPoint??context.worldPosition,event:"Pick up trash bag"},87);
      }
      if(context.cleanup==="dishes" && context.separateStorage && rewards.cleared){
        // Rack tickets already show their shapes. Hand-scrubbed pans keep
        // their handles through pickup, handoff and sorting at the pass.
        const shapes=visualChallenge({...task,phase_index:0},context).washLoad;
        const pieces=Array.isArray(context.washPieces)?context.washPieces:null;
        const cleanLoad=shapes?.slice(0,rewards.cleared)??Array.from({length:rewards.cleared},(_,i)=>
          (pieces?pieces[i]?.residue==="pan":i<Number(rewards.pansCleared))?3:0);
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
      const split=this.timedService && !this.rehearsal && task.activity_id==="server-delivery-seat-match" &&
        splitDelay(this.db,task.party_id,task.id,context,at);
      if(split)delta=Math.min(0,delta)-4;
      // A party's experience ends before the crew wipes for the next seating.
      if(task.activity_id==="host-busser-reset-sequence" && !context.guestChallenge)delta=0;
      if(delta>0){
        const praise=this.db.prepare(`SELECT COALESCE(SUM(delta),0) earned FROM review_evidence
          WHERE party_id=? AND dimension=? AND source_task_id IS NOT NULL AND delta>0`).get(task.party_id,dimension)!;
        delta=Math.min(delta,Math.max(0,4-Number(praise.earned)));
      }
      if(cents>0)this.db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.servedOrder',?) WHERE id=?")
        .run(Number(reaction.delta>=0),task.id);
      const handoff=context.misplacedDrink||context.drinkOnly?"Served the wrong guest a drink":"Served the wrong guest";
      const fact=[context.misplacedLoss?handoff:activity.label,split?"Our orders arrived more than a minute apart":"",score+"/100",reaction.misses?reaction.misses+" missed":"",
        delivery?.result.mealWaitPenalty?delivery.result.mealLateSeconds+"s past target":
          reaction.seconds?reaction.seconds+"s late":"",rivalryResolution?"overcame rival request":""].filter(Boolean).join(" · ");
      this.db.prepare("INSERT INTO review_evidence (id, service_shift_id, party_id, dimension, delta, fact, source_task_id, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
        .run(newId("evidence"), task.service_shift_id, task.party_id, dimension, delta, fact, task.id, Date.now());
      this.db.prepare("UPDATE parties SET satisfaction = MAX(0, MIN(100, satisfaction + ?)) WHERE id = ?").run(delta, task.party_id);
      // Reward fulfilling a real preference once. A large catalog alone
      // never changes the grade of a missed, returned or late order.
      if(context.varietyHappiness && task.activity_id==="server-delivery-seat-match" && !context.recook &&
          score>=80 && delta>=0 && !delivery?.result.lampLoss && !delivery?.result.thinCuts && !delivery?.result.returnedPlates && !delivery?.result.unavailablePlates){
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
      }else if(context.barGlass){
        const source=serveBar(this.db,task.id,context.barSource,at);
        if(source)this.resumeBar(task,JSON.parse(String(source.context_json)));
        else if(context.barExtra && !context.barSource)this.resumeBar(task,context);
      }else if (context.reorderStage) this.advanceReorder(task,context);
      else if (!context.guestChallenge && !context.pourCredit) this.advanceParty(task.party_id,task.activity_id,context);
      else if(this.db.prepare("SELECT 1 FROM parties WHERE id=? AND service_phase='last-request'").get(task.party_id))
        this.advanceParty(task.party_id,PARTY_CHAIN[PARTY_CHAIN.length-1]!);
    }
    if (characterId && !context.preventive) {
      const baseXp=Math.max(8,Math.round(score/4));
      const xp=baseXp+(rivalryResolution?.bonusXp??0);
      if(!this.rehearsal && !context.practice && jobReview(this.db,task.service_shift_id,characterId,task.id,task.owner_role_id,xp,score,at))
        rewards.promoted=1;
      this.db.prepare("UPDATE role_progress SET xp = xp + ?, tasks_completed = tasks_completed + 1, level = MIN(50, 1 + CAST((xp + ?) / 500 AS INTEGER)) WHERE character_id = ? AND role_id = ?")
        .run(xp, xp, characterId, task.owner_role_id);
      const carBonus=commuteBonus(this.db,task.service_shift_id,characterId,xp,at);
      if(carBonus)rewards.carBonus=carBonus;
      rewards.dutyBonus=task.service_shift_id?dutyBonus(this.db,task.service_shift_id,characterId,task.owner_role_id,baseXp):0;
      const meal=(!context.practice && !this.rehearsal)?diningXp(this.db,characterId,baseXp,at):0;
      const snack=task.service_shift_id&&!context.practice&&!this.rehearsal?snackBonus(this.db,characterId,task.service_shift_id):0;
      if(snack)rewards.snackBonus=snack;
      const personalXp=xp+carBonus+rewards.dutyBonus+useRestedXp(this.db,characterId,baseXp)+meal+snack;
      rewards.personalXp=personalXp;
      this.db.prepare("UPDATE characters SET xp=xp+?,cash_cents=cash_cents+? WHERE id=?")
        .run(personalXp, rivalryResolution?.bonusCashCents??0, characterId);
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
  private refillSeats(shift:string,party:string,plan:ReturnType<typeof planVisit>,now:number){
    const glasses=servedDrinks(this.db,shift,party).get(party);
    if(!glasses)return [];
    const away=new Set(restroomTrips(this.db,shift,now).filter(t=>t.partyId===party).map(t=>t.seat));
    const seats:number[]=[];
    for(const [i,glass] of glasses.entries()){
      if(!glass || away.has(i) || barRecipe(glass.id)?.alcoholic)continue;
      if(plan.refillSeats && !plan.refillSeats.includes(i))continue;
      const remaining=(glass.emptyAt-now)/(glass.emptyAt-glass.servedAt);
      if(remaining<=.5)seats.push(i);
    }
    return seats;
  }

  // Consume a seat when its ticket opens. The kitchen can carry on in
  // parallel without a second copy of that request firing with the meal.
  private reserveRefill(party:string,plan:ReturnType<typeof planVisit>,seats:number[]){
    const remaining=plan.refillSeats?.filter(i=>!seats.includes(i))??[];
    this.db.prepare(`UPDATE party_orders SET guest_voice=json_set(guest_voice,
      '$.plan.refillSeats',json(?),'$.plan.refillAsked',1,'$.plan.refill',?) WHERE party_id=?`)
      .run(JSON.stringify(remaining),remaining.length?plan.refill:"",party);
    return {refillSeat:seats[0],refillSeats:seats,item:plan.opening?.[seats[0]!]??plan.refill,repeatDrink:!!plan.opening};
  }

  private resumeBar(task:any,order:Record<string,unknown>){
    if(order.barExtra){
      if(this.db.prepare("SELECT service_phase FROM parties WHERE id=?").get(task.party_id)?.service_phase==="awaiting-delivery")
        this.advanceParty(task.party_id,"server-dessert-check-read");
    }else if(order.reorderStage)this.advanceReorder(task,order);
    else this.advanceParty(task.party_id,"server-delivery-seat-match",{...order,deliverGlass:false,drinkOnly:true});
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
    const seats=this.refillSeats(shift,party,plan,now);
    if(!seats.length)return;
    return transaction(this.db,()=>{
      const taskId=this.createTask(shift,"server-seat-order",party,null,
        {part:"refill",...this.reserveRefill(party,plan,seats),quantity:1,earlyRefill:true},110);
      this.bump(shift);
      return {message:seats.length===1?"Seat "+(seats[0]!+1)+" would like a refill.":seats.length+" guests would like refills.",taskId};
    });
  }

  private canOrderRound(party:{id:string,size:number,service_shift_id:string},slot:string,seat:number,board?:Board){
    if(!barRecipe(recipeItem(slot,board)?.id??"")?.alcoholic)return true;
    return adultSeat(party.id,seat+1) && houseBarWells(this.db,this.registry,activeShift(this.db,party.service_shift_id).restaurant_id).length>0 &&
      Number(this.db.prepare(`SELECT count(*) n FROM bar_glasses WHERE party_id=? AND seat=? AND status<>'void'
        AND json_extract(recipe,'$.alcoholic')=1`).get(party.id,seat+1)!.n)<2;
  }

  private waitForExtras(party:string){
    return pendingOrder(this.db,party) || this.db.prepare("SELECT 1 FROM bar_glasses WHERE party_id=? AND status NOT IN ('served','void')").get(party)
      || this.db.prepare(`SELECT 1 FROM service_tasks WHERE party_id=?
      AND state IN ('open','claimed') AND (json_extract(context_json,'$.earlyRefill')=1
        OR json_extract(context_json,'$.withEntree')=1)`).get(party);
  }

  private advanceParty(partyId: string, completedActivityId: string, completed:Record<string,unknown>={}): void {
    const party = this.db.prepare("SELECT * FROM parties WHERE id = ?").get(partyId) as any;
    if (!party || party.departed_at || party.state==="walked-out") return;
    if(completedActivityId===PARTY_CHAIN[0] && !this.rehearsal){
      registerSeating(this.db,party.service_shift_id,partyId);
      this.seatingPlan(party.service_shift_id);
    }
    if(completedActivityId==="server-seat-order" && Array.isArray(completed.refillSeats) && completed.refillSeats.length>1){
      // One conversation and POS send, then individual pours. Different
      // recipes can go to the well and fountain at the same time.
      const opening=(completed.guestVoice as {plan?:{opening?:string[]}})?.plan?.opening;
      const drinkOrderedAt=completed.orderedAt??Date.now();
      if(!completed.earlyRefill)this.db.prepare("UPDATE parties SET service_phase=?,state='dining' WHERE id=?").run(BEVERAGE,partyId);
      for(const seat of completed.refillSeats){
        this.createTask(party.service_shift_id,BEVERAGE,partyId,null,{
          part:"refill",quantity:1,refillSeat:seat,repeatDrink:completed.repeatDrink,earlyRefill:completed.earlyRefill,
          mainServedAt:completed.mainServedAt,drinkId:opening?.[seat]??completed.item,drinkOrderedAt,deliverGlass:true},115);
      }
      return;
    }
    if(completed.earlyRefill){
      const carry={part:"refill",quantity:1,earlyRefill:true,refillSeat:completed.refillSeat,repeatDrink:completed.repeatDrink};
      if(completedActivityId==="server-seat-order"){
        this.createTask(party.service_shift_id,BEVERAGE,partyId,null,
          {...carry,drinkId:completed.item,drinkOrderedAt:completed.orderedAt,deliverGlass:true},115);
      }else if(completedActivityId===BEVERAGE){
        this.createTask(party.service_shift_id,"server-delivery-seat-match",partyId,null,
          {...carry,drinkOnly:true,drinkId:completed.drinkId,drinkOrderedAt:completed.drinkOrderedAt},115);
      }else if(party.service_phase==="awaiting-delivery")this.advanceParty(partyId,"server-dessert-check-read");
      return;
    }
    if(completedActivityId===BEVERAGE && completed.deliverGlass){
      const next="server-delivery-seat-match";
      this.db.prepare("UPDATE parties SET service_phase=? WHERE id=?").run(next,partyId);
      this.createTask(party.service_shift_id,next,partyId,null,{drinkOnly:true,drinkId:completed.drinkId,
        drinkOrderedAt:completed.drinkOrderedAt,drinkSeats:completed.drinkSeats,mealHandoff:completed.mealHandoff,
        openingRound:completed.openingRound,repeatDrink:completed.repeatDrink,
        part:completed.part,after:completed.after,refillSeat:completed.refillSeat,mainServedAt:completed.mainServedAt,quantity:1},115);
      return;
    }
    if(completed.drinkOnly && completed.mealHandoff){
      // Only the drink was discarded from a meal tray. Resume this course
      // once its replacement arrives, without ordering the plates again.
      const original=this.db.prepare("SELECT context_json FROM service_tasks WHERE id=? AND party_id=? AND state='expired'")
        .get(String(completed.mealHandoff),partyId);
      if(original)return this.advanceParty(partyId,"server-delivery-seat-match",JSON.parse(String(original.context_json)));
    }
    // Every preparation finishes independently. A first glass must not
    // advance the table while the well, fountain or another runner is busy.
    if(completed.openingRound && completed.drinkOnly && this.db.prepare(`SELECT 1 FROM service_tasks
        WHERE party_id=? AND state IN ('open','claimed','dining')
        AND json_extract(context_json,'$.openingRound')=1 LIMIT 1`).get(partyId)){
      if(party.party_kind==="player")diningHandoff(this.db,partyId,BEVERAGE,completed,true);
      return;
    }
    if(completed.drinkOnly && completed.part==="refill" && this.db.prepare(`SELECT 1 FROM service_tasks
        WHERE party_id=? AND state IN ('open','claimed','dining') AND json_extract(context_json,'$.part')='refill'
        AND json_extract(context_json,'$.earlyRefill') IS NOT 1 LIMIT 1`).get(partyId))return;
    if(completed.drinkOnly)completedActivityId=BEVERAGE;
    if(completedActivityId==="server-delivery-seat-match" && completed.withEntree){
      if(party.party_kind==="player")diningHandoff(this.db,partyId,completedActivityId,completed);
      if(party.service_phase==="awaiting-delivery")this.advanceParty(partyId,"server-dessert-check-read");
      return;
    }
    if(completedActivityId==="server-delivery-seat-match"){
      if(!completed.dinnerTray || completed.includeDrink){
        this.db.prepare("UPDATE drink_orders SET served=1 WHERE party_id=? AND perk='drink-forgiveness'").run(partyId);
        this.db.prepare("UPDATE service_tasks SET state='served-with-food',completed_at=? WHERE party_id=? AND state='deferred'").run(Date.now(),partyId);
      }
      // A faster pair cannot start dessert, payment or cleanup on behalf
      // of everyone else. A returned plate keeps its own tray number.
      if(completed.dinnerTray && this.dinnerPending(partyId)){
        if(party.party_kind==="player")
          diningHandoff(this.db,partyId,completedActivityId,completed,true);
        return;
      }
    }
    if(completedActivityId===PARTY_CHAIN[0] && !this.rehearsal)seatGuests(this.db,partyId);
    if(party.party_kind==="player"){
      if(completedActivityId===PARTY_CHAIN[0] && String(party.table_label).includes("+"))
        joinRows(this.db,this.registry,partyId,party.service_shift_id);
      if(diningHandoff(this.db,partyId,completedActivityId,completed,false,this.issueFor(party.service_shift_id,partyId)))return;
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
      const voice=order?.guest_voice?JSON.parse(String(order.guest_voice)):undefined;
      const plan=voice?.plan as ReturnType<typeof planVisit>|undefined;
      if(completedActivityId==="server-contextual-greeting" && plan?.opening?.length){
        this.db.prepare("UPDATE parties SET service_phase=?,state='ordering' WHERE id=?").run(BEVERAGE,partyId);
        const drinkOrderedAt=completed.orderedAt??Date.now();
        const batches=drinkBatches(plan,voice);
        // A whole-table drink perk cannot defer half of a mixed order.
        const chainIndex=batches.length===1?PARTY_CHAIN.indexOf(BEVERAGE):undefined;
        for(const batch of batches){
          this.createTask(party.service_shift_id,BEVERAGE,partyId,null,
            {...batch,openingRound:true,drinkOrderedAt,chainIndex,quantity:1},115);
        }
        return;
      }
      // Keep add-ons independent of the food chain. Use the same speaker,
      // POS, maker and runner as an in-person refill. Consume each request
      // once, even when a party needs several trays or a course is remade.
      if(plan?.rounds?.length && party.party_kind==="npc" && completedActivityId==="server-seat-order" &&
         completed.part!=="refill" && !completed.reorderStage && !completed.recook && !completed.refused &&
         Number(completed.dinnerTray??1)===1){
        const course=completed.part??"main";
        const i=plan.rounds.findIndex(r=>r.course===course);
        if(i>=0){
          const {seat,slot}=plan.rounds.splice(i,1)[0]!;
          this.db.prepare("UPDATE party_orders SET guest_voice=json_set(guest_voice,'$.plan.rounds',json(?)) WHERE party_id=?")
            .run(JSON.stringify(plan.rounds),partyId);
          if(Date.now()-party.created_at<VISIT_LIMIT_MS-300_000 && !restroomTrips(this.db,party.service_shift_id,Date.now())
            .some(t=>t.partyId===partyId && t.seat===seat) && this.canOrderRound(party,slot,seat,voice.board)){
            this.createTask(party.service_shift_id,"server-seat-order",partyId,null,
              {part:"refill",item:slot,drinkId:slot,quantity:1,earlyRefill:true,refillSeat:seat,withCourse:course},110);
          }
        }
      }
      if(plan && completedActivityId==="chef-plate-inspection" && (completed.withEntree || completed.pairedStarter && !completed.recook)){
        // A dropped companion travels alone. The original entree may
        // already be in front of its diner, or still waiting at the pass.
        const pair=completed.recook?undefined:pairedPlates(this.db,partyId,completed);
        if(!completed.recook && !pair)return;
        const runner=nextCourse(plan,completedActivityId,pair?.starter??completed,0)!;
        this.createTask(party.service_shift_id,runner.next,partyId,null,
          {...runner.data,chainIndex:PARTY_CHAIN.indexOf(runner.next)});
        if(!pair)return;
        completed=pair.main;
      }
      // A refill may finish after dessert. Resume the pending check without
      // asking about dessert again or advancing before the last delivery.
      let visit=plan && party.service_phase!=="awaiting-delivery"
        ?nextCourse(plan,completedActivityId,completed,Date.now()-Number(party.created_at)):undefined;
      // On a walking shift the initial greeting has already waited for the
      // party's 60–120 second menu clock. The drink handoff must not start
      // a second browse timer. A refill keeps its own course timing.
      const firstOrder=this.walkToWork && completedActivityId===BEVERAGE && !!completed.drinkOnly &&
        completed.part!=="refill" && party.party_kind==="npc";
      if(completed.refused && visit?.data.part==="refill")visit=undefined;
      if(plan && party.party_kind==="npc" && visit?.next==="server-seat-order" && visit.data.part==="refill" && !visit.data.after){
        const seats=this.refillSeats(party.service_shift_id,partyId,plan,Date.now());
        if(!seats.length)visit=undefined;
        else Object.assign(visit.data,this.reserveRefill(partyId,plan,seats));
      }
      if(visit){
        if(completed.notedNext && completed.withEntree && visit.next==="server-seat-order")return;
        if(visit.next==="server-split-payment" && this.waitForExtras(partyId)){
          this.db.prepare("UPDATE parties SET service_phase='awaiting-delivery' WHERE id=?").run(partyId);
          return;
        }
        const context={chainIndex:PARTY_CHAIN.indexOf(visit.next),menuId:order!.menu_id,quantity:Number(order!.quantity),
          ...visit.data,
          ...(firstOrder && visit.next==="server-seat-order"?{pauseMs:0}:{}),
          ...(completedActivityId==="server-seat-order" && completed.orderedAt && visit.next===BEVERAGE
            ?{drinkOrderedAt:completed.orderedAt}:{}),
          ...(completedActivityId==="server-seat-order" && completed.orderedAt && visit.data.extra
            ?{orderedAt:completed.orderedAt}:{})};
        this.db.prepare("UPDATE parties SET service_phase=?,state=? WHERE id=?")
          .run(visit.next,visit.next==="server-seat-order"?"ordering":"dining",partyId);
        this.createTask(party.service_shift_id,visit.next,partyId,null,context,
          visit.next===BEVERAGE || firstOrder && visit.next==="server-seat-order"?115:undefined);
        return;
      }
      // Only delivery advances a set meal to its next course. Additional
      // orders use their own chain and never unlock the main meal's plates.
      const more=completedActivityId==="server-delivery-seat-match" && Number(completed.course)<Number(completed.courses);
      const next = more?"cook-knife-prep":PARTY_CHAIN[index + 1]!;
      // Keep one conversation open. Cook, plate and run earlier tickets
      // while the server takes the next pair's order at the same table.
      if(completedActivityId==="server-seat-order" && !completed.notedNext && Number(completed.dinnerTray)<Number(completed.dinnerTrays)){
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
        ? startMeal(menuId,course,completedActivityId==="server-seat-order"?Number(completed.orderedAt??Date.now()):Date.now(),tomato)
        : ["cook-heat-control","chef-plate-inspection","server-delivery-seat-match"].includes(next)?carryMeal(completed):{};
      if(next==="server-delivery-seat-match")delete meal.pairedStarter;
      if(next==="cook-knife-prep" && completed.pairedStarter && plan){
        this.createTask(party.service_shift_id,"chef-plate-inspection",partyId,null,{
          ...meal,part:"starter",course:1,extra:completed.pairedStarter,tomato:false,
          quantity:1,withEntree:true,bundled:plan.pair,stakesCents:plan.pair?0:menuPrice(String(completed.pairedStarter),completed.board as Board)
        });
        meal.pairedStarter=completed.pairedStarter;
      }
      const details={...meal,chainIndex:PARTY_CHAIN.indexOf(next),
        ...(firstOrder && next==="server-seat-order"?{pauseMs:0}:{}),
        ...(next===BEVERAGE && completed.orderedAt?{drinkOrderedAt:completed.orderedAt}:{}),
        ...(next==="server-two-bite-check"?{mainServedAt:Date.now()}:
          next==="server-dessert-check-read"?{mainServedAt:completed.mainServedAt}:{}),
        menuId,...(dinner?{dinnerTray:completed.dinnerTray,dinnerTrays:completed.dinnerTrays}:{}),
        ...(plan && ["cook-knife-prep","cook-heat-control","chef-plate-inspection","server-delivery-seat-match"].includes(next)
          ?{part:tomato?"starter":"main"}:{}),
        quantity:tomato && plan && !plan.pair?1:Number(dinner || meal.recook?completed.quantity:order?.quantity??1),course,courses,tomato,
        ...(turnover?{turnover}:{})};
      // A high-touch diner asks for another plate once the original course
      // reaches the table. The dining room can exercise this without a PvP visitor.
      if (!this.rehearsal && !completed.refused && next==="server-two-bite-check" && order && party.party_kind==="npc"
          && json<string[]>(party.traits_json,[]).includes("high-touch")) {
        // A spontaneous extra plate cannot take the last cut promised to
        // another table. Use the same reservations as a player reorder.
        const remaining=availableMains(this.db,String(activeShift(this.db,party.service_shift_id).restaurant_id),
          party.service_shift_id,this.timedService,completed.board as Board|undefined);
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
      }else this.createTask(party.service_shift_id, next, partyId, null, details,
        next===BEVERAGE || firstOrder && next==="server-seat-order"?115:undefined);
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
    missedRequest(this.db,partyId,Date.now());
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
    const refused=Number(this.db.prepare("SELECT COUNT(DISTINCT seat) n FROM order_refusals WHERE party_id=?").get(partyId)?.n??0);
    const ordinary=sick?Math.min(1.5,guestRating(kind,dimensions)):guestRating(kind,dimensions);
    // Each refused guest gives the minimum review. Keep the existing
    // one-star floor and apply the same blend to the gratuity dimensions.
    const blend=(stars:number)=>1+(stars-1)*(1-refused/party.size);
    const rating=refused?round(blend(ordinary),2):ordinary;
    if(refused)for(const name of Object.keys(dimensions))dimensions[name]=round(blend(dimensions[name]!),2);
    const house=this.db.prepare("SELECT rating,region_id FROM restaurants WHERE id=?").get(restaurantId)!;
    const rush=!this.rehearsal && regionalTime(String(house.region_id),party.created_at).rush;
    const after=reputationAfterVisit(kind,Number(house.rating),rating,rush);
    const delta=after-Number(house.rating);
    const strongest = Object.entries(dimensions).sort((a, b) => b[1] - a[1])[0]?.[0] ?? "hospitality";
    const weakest = Object.entries(dimensions).sort((a, b) => a[1] - b[1])[0]?.[0] ?? "service";
    const summary = refused?"We waited 30 minutes and asked for a refund.":kind==="friend"?"Friends left the table spotless.":
      kind==="critic"?`Food ${dimensions.food!.toFixed(1)}/5   ·   Rating ${delta>=0?"+":""}${delta.toFixed(2)}`:
      rating >= 4.2 ? `A confident service with standout ${strongest}.` : rating >= 3.2 ? `A solid visit. The team could improve ${weakest}.` : `The team struggled to recover ${weakest} during this visit.`;
    this.db.prepare("INSERT INTO restaurant_reviews (id, restaurant_id, party_id, rating, dimensions_json, summary, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)")
      .run(newId("review"), restaurantId, partyId, rating, JSON.stringify(dimensions),
        (sick?illnessComplaint:evidence.some(e=>e.dirty_table)?tableComplaint+" "+summary:guests?.dirtyChair ? chairComplaint+" "+summary : summary), Date.now());
    if(!this.rehearsal){
      payServerTip(this.db,partyId);
      payBarCommission(this.db,partyId);
    }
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
    const worker=this.db.prepare(`SELECT p.position_x AS x,p.position_y AS y,p.elevation FROM service_tasks t
      JOIN shift_presences p ON p.service_shift_id=t.service_shift_id AND p.character_id=t.claimed_by_character_id WHERE t.id=?`).get(taskId);
    if(!worker)return;
    let x=Number(worker.x),y=Number(worker.y),elevation=Number(worker.elevation??0);
    // Scrubbing is a standing action. On a flight, let the spill settle on
    // the nearest reachable landing instead of stranding a mop mid-stair.
    if(elevation%STOREY){
      const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
      const access=floorAccess(layout,this.registry.furnitureById);
      const flight=(layout as CommercialGround).site?.stairs?.find(f=>f.level===Math.floor(elevation/STOREY)
        && x>=f.x && x<f.x+3 && y>f.y+1 && y<f.y+7);
      const level=Math.round(elevation/STOREY);
      elevation=level*STOREY;
      if(access && flight){
        const row=flight.y+(level===flight.level?7:0);
        const lanes=[flight.x,flight.x+1,flight.x+2].sort((a,b)=>Math.abs(a+.5-x)-Math.abs(b+.5-x));
        const lane=lanes.find(col=>access.reached[access.index(col,row,level)]);
        if(lane!==undefined){x=lane+.5;y=row+.5;}
      }
    }
    const height=elevation?{elevation}:{};
    this.db.prepare("INSERT INTO incidents (id, service_shift_id, party_id, incident_type, state, severity, position_x, position_y, cause_json, created_at) VALUES (?, ?, ?, 'spill', 'active', ?, ?, ?, ?, ?)")
      .run(id, shiftId, partyId, score < 30 ? 3 : 2, x, y, JSON.stringify({ taskId, cause, score,...height }), Date.now());
    this.createTask(shiftId,"dishwasher-breakage-containment",null,id,{cleanup:"spills",event:"Spill during service",worldPosition:{x,y,...height}},100);
    this.db.prepare("UPDATE shift_cleanup SET spills=spills+1 WHERE shift_id=?").run(shiftId);
    this.refillCleanup(shiftId);
    this.db.prepare("UPDATE restaurants SET sanitation = MAX(0, sanitation - 2) WHERE id = ?").run(shift.restaurant_id);
  }

  private crewSlots(shift:string){
    return this.db.prepare(`SELECT id,role_id roleId,slot_index slotIndex,staffing FROM duty_slots
      WHERE service_shift_id=? ORDER BY role_id,slot_index`).all(shift) as Parameters<Coworkers["roster"]>[2];
  }

  private roomForWalkIn(shift:string,house:string,size:number,now:number,opening=false){
    if(!this.timedService || this.rehearsal || !npcStaffEnabled(this.db,house))return true;
    const slots=this.crewSlots(shift);
    const crew=this.coworkers.roster(shift,house,slots);
    const human=(role:string)=>slots.filter(s=>s.roleId===role && s.staffing==="player").length;
    const permanent=!!this.db.prepare("SELECT is_npc FROM restaurants WHERE id=?").get(house)?.is_npc;
    const pace=npcSeating(this.db,this.registry,shift,house,now,crew,permanent,human("cook"),
      id=>this.coworkers.carrying(shift,id));
    // A human host can keep seating above the target by taking the next
    // party. Don't reserve the whole room or start dozens of visit clocks.
    return pace.accepts(size,opening) || (human("host-busser")>0 && !pace.waiting);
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
        if(automatic && !this.roomForWalkIn(place.shift,place.id,size,Date.now()))continue;
        const party=this.createParty(place.shift,"npc",null,size,prospect);
        if(party)return {restaurant:place.id,party,size};
      }
      return null;
    });
  }

  private createParty(shiftId: string, partyKind: "npc" | "player", guestCharacterId: string | null, size: number, prospect?:number,waitingId?:string,
      existing?:{at:number,section:number}): string|null {
    const id = waitingId??newId("party");
    const occasions = ["quick meal", "business dinner", "birthday", "date night", "regular visit"];
    const traits = ["patient", "menu-curious", "time-sensitive", "quiet", "high-touch"];
    const now=existing?.at??Date.now();
    const shift = activeShift(this.db, shiftId);
    if(shift.state==="closing")throw new ApiError(409,"Service has ended.");
    if(shift.service_mode!=="open")return null;
    // Check here as well as in the regional draw so joining as a player,
    // opening parties and manual admissions respect the same host stand.
    const {seatingLimit}=seatingNow(shift,now);
    // 8 is the saved "open" selection. Physical tables set its ceiling.
    const unrestricted=seatingLimit===8;
    const seated=unrestricted?0:occupiedTables(this.db,shiftId);
    if(!unrestricted && seated>=seatingLimit){
      if(partyKind==="player")throw new ApiError(409,seatingLimit?"No available table at the current seating limit.":"The restaurant is finishing its current tables.");
      return null;
    }
    size=Math.max(1,Math.round(size));
    const layout=getLayout(this.db,this.registry,shift.restaurant_id,false);
    const available=freeTables(this.db,shiftId,layout,this.registry.furnitureById);
    const blocked=blockedTables(this.db,shiftId);
    const groups=hostGroups(layout,this.registry.furnitureById,available,size,
      unrestricted?available.length:seatingLimit-seated,blocked);
    // Spread existing parties around the room instead of filling one
    // server's section. Leave combinations of tables for actual arrivals.
    const options=existing?groups.filter(g=>g.length===1 && !blocked.has(g[0]!.tableObjectId)):groups;
    const booked=options[existing?Math.floor(options.length*existing.section):0];
    if(!booked){
      if(partyKind==="player")throw new ApiError(409,"No available table fits your party. Try another restaurant or a smaller group.");
      return null;
    }
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, shift.restaurant_id);
    const house=String(shift.restaurant_id);
    const hasBar=this.walkToWork && !this.rehearsal && barWells(layout,this.registry).length>0;
    const dispensers=this.walkToWork && !this.rehearsal?availableDispensers(layout,this.registry):undefined;
    let menu=restaurantMenu(this.db,house,!this.walkToWork || this.rehearsal || hasBar,dispensers);
    const mixedAge=hasBar && !allAdults(id,size);
    const originalDrinks=menu.drinks;
    if(mixedAge){
      // The lead pairing must always be safe, even on an older shared
      // visit. Adult companions get the full menu after admission.
      const options=menu.drinks.filter(slot=>!barRecipe(recipeItem(slot,menu)?.id??"")?.alcoholic);
      if(options.length)menu.drinks=options;
      else menu=restaurantMenu(this.db,house,false,dispensers);
    }
    const portions=availableMains(this.db,house,shiftId,this.timedService && !this.rehearsal,menu);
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
    if(voice){
      voice.board={variations:menu.variations,prices:menu.prices,dressings:menu.dressings};
      voice.starters=menu.starters;
      voice.desserts=menu.desserts;
    }
    if(voice && banquet){
      // Preserve a group's first choice, allowing other enabled mains to
      // fill the remaining seats only within the actual per-person budget.
      const choices=[order.menuId,...menu.mains.filter(m=>m!==order.menuId && (!meal || !market ||
        menuPrice(m,voice.board)+menuPrice(drink,voice.board)<=meal.budget-market.base-meal.price))];
      const trays=dinnerTrays(id,size,choices,portions!,menu.sides,market?.npc,voice.board);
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
      if(mixedAge && size>1)menu.drinks=originalDrinks;
      const opening=this.walkToWork?openingDrinks(id,menu,drink,size,remaining+menuPrice(drink,menu),
        seat=>!mixedAge || adultSeat(id,seat)):undefined;
      voice.plan=planVisit(id,menu,order.menuId,drink,remaining,{size,occasion,trait,courseOrders:this.walkToWork,...(opening?{opening}:{})});
      planTopping(voice,id,order.menuId,drink,order.quantity,remaining,menuVariety(menu));
    }
    const initialSatisfaction = clamp(initialFurnitureHappiness(furnitureEffects)+impact(property(this.db,shift.restaurant_id)).access,0,100);
    this.db.prepare(`INSERT INTO parties
      (id, service_shift_id, guest_character_id, party_kind, special_guest, size, state, service_phase, table_label, satisfaction, patience, occasion, traits_json, created_at)
      VALUES (?, ?, ?, ?, ?, ?, 'waiting', ?, ?, ?, 100, ?, ?, ?)`)
      .run(id,shiftId,guestCharacterId,partyKind,special,size,PARTY_CHAIN[0]!,tableLabel(booked),initialSatisfaction,occasion,JSON.stringify([trait]),now);
    this.db.prepare("INSERT INTO party_tables(party_id,object_id) VALUES(?,?)").run(id,counterId(booked[0]!.tableObjectId));
    if(booked.length>1 || booked[0]!.tableObjectId.endsWith("/2"))reserveGroup(this.db,id,booked);
    if(meal && market)arriveGuests(this.db,id,size,meal.budget-market.base);
    this.db.prepare(`INSERT INTO party_orders(party_id,menu_id,order_cents,quantity,offered_json,bulk,drink_id,offered_drinks_json,price_delta,budget_cents,guest_voice)
      VALUES(?,?,?,?,?,?,?,?,?,?,?)`).run(id,order.menuId,order.orderCents,order.quantity,JSON.stringify(menu.mains),
      Number(canPair),drink,JSON.stringify(menu.drinks),this.rehearsal?0:bands[menu.pricing],meal?.budget??null,voice?JSON.stringify(voice):null);
    this.createTask(shiftId, PARTY_CHAIN[0]!, id, null, {
      chainIndex: 0,
      ...(partyKind==="player" && this.walkToWork?{playerArrival:true}:{}),
      ...(this.walkToWork && this.timedService && !this.rehearsal && partyKind==="npc"?{escortRequired:true}:{}),
      seating:this.timedService && !this.rehearsal?{...tableChoices(this.db,house,size,groups),canDecline:true}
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
            worldPosition:{x:can.x,y:can.y,...(can.elevation?{elevation:can.elevation}:{})},
            bagPoint:{x:can.bagX??can.x,y:can.bagY??can.y,...(can.elevation?{elevation:can.elevation}:{})},event:"Sort waste"},65);
        }
        if(cans.length)continue;
      }
      // A live scrubber handles up to three items, not the commercial
      // closing crew's 24. Release another lane when a full load is waiting.
      const slots=queue==="dishes"?parallelLoads(work.dishes,storage):1;
      const rackable=queue==="dishes" && work.dishes>work.pans?rackSpace(this.db,shiftId):0;
      // Replace a cleared rack even when the other two scrubbers are busy.
      let rack=matches.some(t=>t.activity_id==="dishwasher-rack-geometry");
      for(let i=matches.length;i<slots;i++){
        if(queue==="dishes" && free<=0)break;
        const activity=queue==="dishes" && i>0 && !rack && rackable?"rack-geometry":actions[queue];
        if(activity==="rack-geometry")rack=true;
        const reporter=fromParty ? this.db.prepare("SELECT table_label FROM parties WHERE id=?").get(fromParty)?.table_label : undefined;
        const event={dishes:activity==="rack-geometry"?"Wash a rack":"Scrub dishes",trash:"Sort waste",
          spills:"Spill at the pass",maintenance:reporter?"Host reports a clog":"Check the drain"}[queue];
        const pieces:{rackPieces?:number;dishPieces?:number;separateStorage?:boolean}=queue==="dishes"?{rackPieces:Math.min(3,free,Math.max(1,rackable)),
          dishPieces:Math.min(3,free,Math.max(1,work.dishes)),...(storage?{separateStorage:true}:{})}:{};
        this.createTask(shiftId,"dishwasher-"+activity,null,null,{cleanup:queue,event,reporter,...pieces},queue==="spills"?98:84);
        if(queue==="dishes")free-=Number(activity==="rack-geometry"?pieces.rackPieces:pieces.dishPieces);
      }
    }
  }

  // Identical drinks for the same party can share a tray until a runner
  // begins loading. Never add a glass to an NPC's tray on the way out.
  private barTray(shift:string,party:string,c:Record<string,any>){
    if(c.counterHandoff || c.barHandCarry)return this.createTask(shift,"server-delivery-seat-match",party,null,c,118);
    const ready=this.db.prepare(`SELECT t.id,t.context_json FROM service_tasks t JOIN bar_glasses b ON b.tray=t.id
      WHERE t.party_id=? AND t.state='open' AND t.phase_index=0 AND b.status='ready' AND b.well=?
      AND b.source IS ? AND json_extract(b.recipe,'$.id')=? LIMIT 1`).get(party,c.barWell,c.barSource,c.drinkId);
    if(ready && !this.coworkers.carrying(shift,String(ready.id))){
      const ticket=JSON.parse(String(ready.context_json));
      if(ticket.drinkSeats.length<4){
        // A matched set can occupy disjoint pads. Each physical glass
        // should resolve to the same indivisible tray claim.
        ticket.barGlasses??=[ticket.barGlass];
        ticket.barGlasses.push(c.barGlass);
        ticket.drinkSeats.push(...c.drinkSeats);
        ticket.seatPlan.targets=ticket.drinkSeats;
        ticket.drinkTray=ticket.drinkSeats.length;
        this.db.prepare("UPDATE service_tasks SET context_json=? WHERE id=?").run(JSON.stringify(ticket),ready.id!);
        this.coworkers.takeOver(shift,String(ready.id));
        return String(ready.id);
      }
    }
    return this.createTask(shift,"server-delivery-seat-match",party,null,c,118);
  }

  private createTask(shiftId: string, activityId: string, partyId: string | null, incidentId: string | null, context: Record<string, unknown>, priorityOverride?: number): string {
    const activity = this.registry.activityById.get(activityId);
    if (!activity) throw new ApiError(409, `Activity ${activityId} is unavailable.`);
    if ((partyId || context.proactive) && ["cook","chef","server"].includes(activity.roleId)) {
      // Remakes are due on receipt. Keep the original dining deadline for
      // guest patience, and carry a separate rush time through the kitchen.
      if(context.recook)context.recookAt??=Date.now();
      // A guest keeps the order they placed, even if the chef edits the menu.
      // Independent prep and service tickets use the currently stocked menu.
      const order=partyId ? taskOrder(this.db).get(partyId) : null;
      if (context.guestChallenge==="special-request") context.menuId="special";
      if (context.guestChallenge==="tasting-menu") context.menuId="tasting";
      if (order) {
        context.menuId ??= order.menu_id;
        context.drinkId??=context.part==="refill" && context.item?context.item:order.drink_id;
        if(activityId===BEVERAGE && !context.guestChallenge && !context.practice)context.drinkOrderedAt??=Date.now();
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
          context.includeDrink=!context.reorderStage && !context.withEntree && context.course!==2 && Number(context.dinnerTray??1)===1 && Boolean(this.db.prepare(
            "SELECT 1 FROM drink_orders WHERE party_id=? AND perk='drink-forgiveness' AND served=0").get(partyId));
        // Even a single diner needs someone to bring their drink over.
        if(this.walkToWork && this.timedService && !this.rehearsal && activityId===BEVERAGE &&
           !context.guestChallenge && !context.reorderStage && !context.practice)context.deliverGlass=true;
        const details=context.servingDetails;
        applyPreferences(context,activityId,order.guest_voice,partyId,this.walkToWork && !this.rehearsal);
        if(activityId==="server-seat-order" && Number(context.dinnerTray)>1 && partyId)
          remainingDinnerSeats(this.db,partyId,context);
        if(this.walkToWork && !this.rehearsal && context.conversation &&
            (activityId==="server-contextual-greeting" || context.part==="refill") &&
            ((activityId==="server-contextual-greeting" && (context.guestVoice as ReturnType<typeof newPreferences>).plan?.opening) ||
              [context.drinkId]).some(slot=>barRecipe(recipeItem(slot,context.board as Board)?.id??"")?.alcoholic) &&
            houseBarWells(this.db,this.registry,activeShift(this.db,shiftId).restaurant_id).length)
          context.verifyIds=true;
        if(context.barGlass){
          context.servingDetails=details;
          context.drinkLabel=recipeItem(context.drinkId)?.label;
        }
        if(context.recook && Array.isArray(context.returnSides)){
          const sides=context.returnSides;
          if(sides[Number(context.plate??1)-1])context.orderSide=sides[Number(context.plate??1)-1];
          if(sides[1])context.secondSide=sides[1];
        }
        if(this.walkToWork && this.timedService && !this.rehearsal && activityId==="server-seat-order" &&
          context.part==="starter" && !(context.guestVoice as ReturnType<typeof newPreferences>|undefined)?.sharedChoices && entreeStarter(context.item,context.board as Board|undefined))
          context.withEntree=true;
        if(context.dinnerTray)context.stakesCents=menuPrice(String(context.menuId),context.board as Board);
        if(context.drinkOnly){context.includeDrink=false;context.stakesCents=0;}
        if(activityId==="server-delivery-seat-match" && context.includeDrink && !context.guestChallenge)
          context.orderCents=drinkById(order.drink_id).cents;
        const board=context.board as Board|undefined;
        if(context.drinkOnly)context.drinkLabel??=recipeItem(context.drinkId,board)?.label;
        if(board && !context.reorderStage && !context.recook && !context.guestChallenge){
          const beverage=activityId===BEVERAGE || (activityId==="server-delivery-seat-match" && context.includeDrink);
          const pricedExtra=context.extra && activityId==="server-delivery-seat-match";
          const slot=beverage?context.drinkId:pricedExtra?context.extra:
            activityId==="cook-heat-control"?context.tomato?context.orderCents?"tomato":null:context.menuId:null;
          if(slot && !context.bundled){
            const price=menuPrice(String(slot),board),cost=supplementCost(String(slot),board);
            const repeat=activityId==="cook-heat-control" && !context.dinnerTray && Number(context.plate)>1;
            context.orderCents=repeat?Math.max(800,price):price;
            context.menuSupplyCents=repeat?Math.max(640,cost):cost;
            if((context.servingDetails as ServingDetails|undefined)?.slot===slot){
              context.orderCents=Number(context.orderCents)+Number(context.modifierCents??0);
              context.menuSupplyCents=Number(context.menuSupplyCents)+Number(context.modifierCost??0);
            }
            if(context.openingRound && Array.isArray(context.drinkSeats)){
              context.drinkUnitCents=context.orderCents;
              context.orderCents=Number(context.orderCents)*context.drinkSeats.length;
              context.menuSupplyCents=Number(context.menuSupplyCents)*context.drinkSeats.length;
            }
            if(beverage)context.stakesCents=context.orderCents;
          }
        }
      } else {
        const restaurant=this.db.prepare("SELECT restaurant_id FROM service_shifts WHERE id=?").get(shiftId)!;
        const menu=restaurantMenu(this.db,String(restaurant.restaurant_id));
        const slot=Number(context.queueSlot??0);
        context.menuId ??= menu.mains[slot%menu.mains.length];
        if(!context.practice)context.board??={variations:menu.variations,prices:menu.prices,dressings:menu.dressings};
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
      if(activityId==="server-delivery-seat-match" && !context.drinkOnly && !context.practice && !context.guestChallenge && !context.extra)
        setCookFinishes(this.db,partyId,context);
      if(context.seatPlan && Array.isArray(context.returnSeats)){
        const plan=context.seatPlan as SeatPlan;
        plan.targets.splice(0,context.returnSeats.length,...context.returnSeats);
        plan.sides=context.returnSides as string[];
      }
      if(party && this.walkToWork && this.timedService && !this.rehearsal &&
        (activityId==="cook-heat-control" || activityId==="chef-plate-inspection")){
        const lines=ticketSides(context,Number(party.size),activityId==="cook-heat-control");
        if(lines.length)context.sideOrders=lines;
      }
      if(party && this.walkToWork && !this.rehearsal && activityId==="server-delivery-seat-match" &&
          context.drinkOnly && context.seatPlan && !context.practice && !context.guestChallenge){
        const plan=context.seatPlan as SeatPlan;
        const refill=context.part==="refill" || context.refillSeat!=null || context.reorderStage;
        if(Array.isArray(context.drinkSeats)){
          context.drinkTray=context.drinkSeats.length;
          plan.targets=context.drinkSeats;
        }else{
          context.drinkTray=refill?1:plan.seats.length;
          if(!refill)plan.targets=plan.seats.map(s=>s.seat);
        }
      }
      if(party && this.walkToWork && !this.rehearsal && activityId==="server-delivery-seat-match")
        routeTicket(this.db,this.registry,partyId,context,()=>getLayout(this.db,this.registry,activeShift(this.db,shiftId).restaurant_id,false));
      if(context.requestSeat && context.seatPlan)(context.seatPlan as SeatPlan).targets=[Number(context.requestSeat)];
      if(party && !context.guestChallenge && ["server-two-bite-check","server-dessert-check-read","server-split-payment"].includes(activityId)){
        context.partySize=Number(party.size);
        if(activityId==="server-dessert-check-read" && party.party_kind==="player" &&
           this.db.prepare("SELECT 1 FROM dining_visits WHERE party_id=? AND stage='settling'").get(partyId))context.pauseMs=0;
        // When the kitchen runs late, leave room to clear and collect payment.
        // Never start this clock at check-back or extend admission for a refill.
        if(party.party_kind==="npc" && context.mainEatingMs && context.mainServedAt)
          context.mainEatingMs=Math.min(Number(context.mainEatingMs),
            Math.max(0,Number(party.created_at)+VISIT_LIMIT_MS-3*60_000-Number(context.mainServedAt)));
        if(activityId==="server-split-payment")Object.assign(context,paymentContext(this.db,partyId));
      }
      if(party && !this.rehearsal)context.rush=regionalTime(String(party.region_id),Number(party.created_at)).rush;
      if(party?.party_kind==="npc"){
        if(activityId==="server-contextual-greeting" && this.walkToWork && this.timedService && !this.rehearsal && !context.practice)
          context.splitAfter=splitRequest(Number(party.size),randomInt(96));
        context.expectation=json<string[]>(String(party.traits_json),[])[0]??"quiet";
        if(this.walkToWork && this.timedService && !this.rehearsal && !context.practice && !context.guestChallenge &&
            activityId==="server-contextual-greeting" && context.conversation)
          // Most parties can order as soon as the server says hello. Only
          // guests who like to study the menu need a return visit.
          context.drinkReadyAt=Date.now()+(context.expectation==="menu-curious"?randomInt(60_000,120_001):0);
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
    const recipe=partyId && activityId===BEVERAGE && context.deliverGlass && !context.practice && !context.guestChallenge &&
      this.walkToWork && !this.rehearsal ? barRecipe(recipeItem(context.drinkId,context.board as Board)?.id??""):undefined;
    const toBar=recipe && houseBarWells(this.db,this.registry,activeShift(this.db,shiftId).restaurant_id).length;
    if(toBar)context.barRound=true;
    if(context.conversation && context.guestVoice && partyId){
      // Longer spoken requests must still leave time to answer each line.
      const ticket={id,party_id:partyId,activity_id:activityId,owner_role_id:"server" as const,phase_index:0};
      const phases=phaseCount(ticket,context);
      let listening=0;
      for(let i=0;i<phases;i++)listening+=speechDuration({...ticket,phase_index:i},context);
      windowMs=Math.max(windowMs,listening+phases*6000);
    }
    const now = Date.now();
    const ready=now+delay;
    createTicket(this.db)
      .run(id, shiftId, partyId, incidentId, activity.id, activity.roleId, activity.lane, priorityOverride ?? activity.priority,
        delay?"dining":"open",JSON.stringify(context),ready,context.reorderStage==="call" ? Number(context.respondBy) : (mealDeadline(context)??ready + windowMs),now);
    if(toBar && recipe && partyId)routeBarRound(this.db,shiftId,partyId,id,context,recipe,ready);
    return id;
  }

  private seatingPlan(shiftId:string,layout?:Snapshot["layout"],effects?:FurnitureEffectsSummary) {
    layout??=getLayout(this.db,this.registry,String(activeShift(this.db,shiftId).restaurant_id),false);
    const tables=diningTables({...layout,walkToWork:true},this.registry.furnitureById);
    return hostStand(this.db,shiftId,serverSections(this.db,shiftId,this.liveDutySlots(shiftId,effects),layout,tables));
  }

  sectionsChanged(shiftId:string) {
    this.seatingPlan(shiftId);
    this.venueChanged(shiftId);
  }

  venueChanged(shiftId:string) {
    this.bump(shiftId);
    this.emitSnapshot(shiftId);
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
      // Bar work starts with actual rounds at a well, never generic practice tickets.
      if(role.id==="bartender")continue;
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
      case "scrub":{
        if(ctx.surface)return 12_000;
        const load=ctx.cleanup==="dishes"?washLoad(this.db,task.service_shift_id,task.id,false,ctx,Date.now()):[];
        const pans=load.slice(task.phase_index).filter(p=>p.residue==="pan").length;
        return 4000+6000*(count+pans);
      }
      case "rack":return 12_000+3000*count;
      case "trash":return 12_000;
      case "restock":return 15_000;
      case "spill":return 25_000;
      case "maintenance":return 45_000;
      default:return 2000+count*750;
    }
  }

  private turnAway(shift:string,party:string,task:string,now:number){
    const waiting=this.db.prepare(`SELECT 1 FROM parties WHERE service_shift_id=? AND id=?
      AND state='waiting' AND service_phase=? AND departed_at IS NULL`).get(shift,party,PARTY_CHAIN[0]!);
    if(!waiting)return false;
    // The same exit as leaving voluntarily releases tables, reserved cuts
    // and any visit prepayment without completing a scored seating task.
    this.expireVisits(now,shift,party);
    this.coworkers.takeOver(shift,task);
    return true;
  }

  // Make this call once at the stand, before an NPC starts the escort.
  // Players can take the same party regardless of the line's current load.
  private admitAtStand(shift:string,house:string,task:{id:string;party_id:string|null;context_json:string},now:number){
    if(!task.party_id || this.rehearsal || !this.timedService)return true;
    const {seating,escort,guestChallenge,practice}=JSON.parse(task.context_json);
    if(escort || practice || guestChallenge || !seating || seating.guests<=4)return true;
    const {capacity}=kitchenCapacity(this.db,this.registry,house);
    const queued=Number(this.db.prepare(`SELECT COUNT(*) n FROM service_tasks WHERE service_shift_id=?
      AND state IN ('open','claimed') AND activity_id='cook-heat-control'`).get(shift)!.n);
    // Budget two rounds of mains. A hot side needs one pan per four
    // portions, after setting aside any batches promised to other tables.
    const {sideOrders,sidePans}=sideStatus(this.db,shift,now);
    const hot=sideOrders.filter(s=>s.hot);
    const ready=hot.reduce((n,s)=>n+Math.max(0,s.ready-s.needed),0);
    const portions=Math.ceil(seating.guests*hot.length/Math.max(1,sideOrders.length));
    const pans=sidePans.filter(p=>p.state==="cooking" && p.hot && !p.oven).length+Math.ceil(Math.max(0,portions-ready)/4);
    if(queued+pans+seating.guests<=2*capacity)return true;
    return !this.turnAway(shift,task.party_id,task.id,now);
  }

  // During setup there are no guest tickets. Reuse the normal carry, handwash
  // and board timers, keeping the first batch available to a human on the line.
  private openingKitchen(shift:string,house:string,opened:number,now:number){
    // Owners decide how far to prep ahead and may still declare training.
    if(!npcStaffEnabled(this.db,house) || !this.db.prepare("SELECT 1 FROM restaurants WHERE id=? AND is_npc=1").get(house))return;
    const slots=this.crewSlots(shift);
    const cooks=this.coworkers.roster(shift,house,slots).filter(p=>p.roleId==="cook");
    if(!cooks.length)return;
    const staffed=slots.some(s=>s.staffing!=="npc" && (s.roleId==="cook" || s.roleId==="chef"));
    // Look for new deliveries periodically. Already-started jobs keep ticking.
    const check=!staffed && Math.floor((now-opened)/1000)%10===1 && opened+PREP_MS-now>25_000;
    let floor:ReturnType<typeof getLayout>|undefined;
    const destination=(kind:"protein"|"produce")=>{
      floor??=getLayout(this.db,this.registry,house,false);
      if(!floor.walkIn)return;
      return workStop(floor,this.registry,kind==="protein"?"sear":"prep",{},0)?.objectId;
    };
    // NPC kitchens open one pan of each garnish their menu will need.
    const nextPack=()=>{
      if(!destination("produce"))return;
      const stock=pantry(this.db,house,true);
      const {ingredients}=prepTargets(this.db,house,restaurantMenu(this.db,house),[],stock,now);
      return stock.find(p=>p.whole && !p.portions && (ingredients[p.ingredient]?.needed??0)>=p.yieldCount)?.ingredient;
    };
    for(const [index,cook] of cooks.entries()){
      const current=this.coworkers.working(shift,cook.slot);
      if(!current && !check)continue;
      const at=(stop:string)=>this.paths.at(shift,cook.slot,stop);
      if(this.coworkers.washIfNeeded(shift,cook,now,()=>at("dish-machine")))continue;
      const pack=!staffed && (current?.startsWith("opening/")?current.slice(8):!current && index===0?nextPack():undefined);
      if(!current && !pack && this.coworkers.restock(shift,house,cook,now,new Set(),true,destination,true))continue;
      const jobs=pack?[{id:"opening/"+pack,activity_id:"cook-knife-prep",party_id:null,priority:1,
        created_at:opened,updated_at:opened,due_at:opened+PREP_MS,context_json:"{}"}]:[];
      const done=this.coworkers.plan(shift,cook,jobs,now,()=>9000,at);
      // Re-check the day's target after the walk in case a player got there first.
      if(done && pack && pack===nextPack() &&
          prepOpeningPack(this.db,house,shift,npcServerId(cook.slot),pack,now,cook.level)){
        useStation(this.db,house,"prep",this.offerWipe(shift));
        this.bump(shift);
      }
    }
  }

  private simulateNpc(shiftId: string,readyBefore?:number): void {
    const shift = activeShift(this.db, shiftId);
    if(shift.state==="closing" || shift.service_mode!=="open" || !npcStaffEnabled(this.db,String(shift.restaurant_id)))return;
    const now=Date.now();
    const mixing=new Set(mixingRounds(this.db).all(shiftId,now-60_000).map(r=>r.id));
    // The live tick supplies its input cutoff. Immediate service and
    // explicit single-step simulations retain their original fast-forward.
    const paced=this.timedService && !this.rehearsal && readyBefore!==undefined;
    const furnitureEffects = getFurnitureEffects(this.db, this.registry, shift.restaurant_id);
    // Finish pans already on the stove, even if a second human has just
    // clocked in or the server restarted. Ownership lives on the ticket.
    const slots=this.crewSlots(shiftId);
    const team=this.coworkers.roster(shiftId,String(shift.restaurant_id),slots);
    const mayServe=paced?serviceCoverage(this.db,shiftId,now,new Set(team.map(p=>npcServerId(p.slot)))):undefined;
    // Leave an approaching server free to hear the guest's choice. After
    // submission the visit leaves its ordering stage and work resumes.
    const takingOrders=new Set<string>();
    if(paced && this.walkToWork && hasGuest(this.db).get(shiftId)){
      const servers=team.filter(p=>p.roleId==="server" || p.roleId==="manager" || p.roleId==="bartender")
        .map(p=>({id:p.slot,staffing:"npc",npc:this.coworkers.display(shiftId,p)}));
      approachVisitors(this.db,shiftId,servers,undefined,this.calls.active(shiftId,now));
      for(const slot of servers)if("visitOrder" in slot.npc)takingOrders.add(slot.id);
    }
    // A staffed NPC restaurant has a permanent line crew. Give each one
    // another pan to tend, shared fairly across every ticket. Hardware and
    // live players still occupy their actual burners.
    const permanentLine=paced && !!permanentCrew(this.db).get(shift.restaurant_id)?.is_npc;
    let seating:ReturnType<typeof npcSeating>|undefined;
    const busy=new Map<string,number>();
    const watch=new Map<string,{applianceId:string;turning:boolean;due:number}>();
    const operators=grillOperators(this.db,shiftId);
    let npcPans=0;
    const hot=npcPansDue(this.db)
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
      // The NPC must also wait for the controls. An unattended pan keeps
      // heating in the meantime and can still burn.
      if(now<due || returning || (operators.has(ctx.burnerObjectId) && !panFailure(step,ctx.panAt,ctx.panAt,now))){
        if(chef)busy.set(chef.slot,(busy.get(chef.slot)??0)+1);
        npcPans++;
        continue;
      }
      if(task.phase_index+1<phaseCount(task,ctx)){
        if(chef)busy.set(chef.slot,(busy.get(chef.slot)??0)+1);
        npcPans++;
      }
      this.finishNpcWork(task,shift.restaurant_id,furnitureEffects,ctx.npcLevel??3,chef);
    }
    this.coworkers.watch(shiftId,watch);
    const coverage=new Map(workingEmployees(this.db).all(shiftId).map(r=>[String(r.role_id),Number(r.n)]));
    const iceWork=paced && this.walkToWork && lowIce(this.db).get(shiftId);
    const pendingBar=paced && this.walkToWork && (iceWork || waitingGlasses(this.db).get(shiftId));
    // Bar, stock and cleaning routes read one physical floor per crew tick.
    let floor=pendingBar?getLayout(this.db,this.registry,shift.restaurant_id,false):undefined;
    const wells=floor?barWells(floor,this.registry).map(w=>w.id):[];
    const staffed=!!coverage.get("bartender");
    const drinkJobs=floor?[...(iceWork?iceJobs(this.db,shiftId,wells,floor,now,staffed):[]),
      ...barJobs(this.db,shiftId,shift.restaurant_id,wells,now,staffed)]:[];
    const stockDestination=(kind:"protein"|"produce")=>{
      floor??=getLayout(this.db,this.registry,shift.restaurant_id,false);
      if(!floor.walkIn)return;
      return workStop(floor,this.registry,kind==="protein"?"sear":"prep",{},0)?.objectId;
    };
    // Resolve only while a spill competes for a mop. Revalidate on each
    // crew tick but share the answer across dishwashers and relief staff.
    let bay:ReturnType<typeof mopStation>|null;
    const mopBay=()=>{
      if(bay===undefined)bay=mopStation(this.db,this.registry,shiftId,
        floor??=getLayout(this.db,this.registry,shift.restaurant_id,false))??null;
      return bay??undefined;
    };
    const station=(task:any,context:Record<string,unknown>)=>{
      if(task.barJob)return task.barJob.target??task.barJob.well;
      if(task.sideJob)return task.sideJob.applianceId;
      if(challengeKind(task)==="sear")return freeBurner(this.db,this.registry,shiftId,{operator:"npc"}).burnerObjectId;
      if(task.owner_role_id!=="dishwasher" && !context.surface)return;
      floor??=getLayout(this.db,this.registry,shift.restaurant_id,false);
      return workStop(floor,this.registry,challengeKind(task),context,task.phase_index);
    };
    // One shared set of routes per tick. Only a change to the stove,
    // the plating queue or the sides invalidates another cook's choice.
    let sides:ReturnType<typeof sideWork>|undefined;
    const sideRoutes=()=>{
      if(!sides){
        const allowStarts=!(coverage.has("cook") || coverage.has("chef")) ||
          !!dueSides(this.db).get(shiftId,now-15_000);
        sides=sideWork(sideStatus(this.db,shiftId,now),now,operators,
          ()=>freeBurner(this.db,this.registry,shiftId,{operator:"npc"}),allowStarts);
      }
      return sides;
    };
    const hasLineCrew=team.some(p=>p.roleId==="cook" || p.roleId==="chef");
    // Keep someone at the door. Other idle bussers can collect clean
    // loads or tied bags, leaving the wash crew on dirty work.
    const runners=paced && this.walkToWork?team.filter(p=>p.roleId==="host-busser").slice(1,3):[];
    let bins:ReturnType<typeof trashCounts>|undefined;
    // Coworkers choose from the same ordered queue until one of them
    // changes the database. Read once per role instead of copying every
    // party's private order for each server. Manager relief also depends
    // on the specific ticket already in that manager's hands.
    const revision=roomWrites(this.db);
    const blocked=blockedTables(this.db,shiftId);
    const waitingForHost=new Set<string>();
    let sectionPlan:ReturnType<typeof hostStand>|undefined;
    const open=npcOpenTickets(this.db);
    const roles=this.registry.content.roles.filter(entry=>entry.kind==="base");
    const flexible=paced && this.walkToWork?team.filter(p=>p.legend==="adapt" && !p.onBreak):[];
    const vacancies=new Set<string>();
    if(flexible.length){
      // A specialist may cover an empty station. Give them first refusal
      // before general manager relief, while retaining every existing route.
      for(const seat of slots)if(!coverage.has(seat.roleId))vacancies.add(seat.roleId);
      for(const p of team)if(!p.onBreak)vacancies.delete(p.roleId);
      if(vacancies.size){
        const first=new Set(flexible.map(p=>p.roleId));
        roles.sort((a,b)=>Number(first.has(b.id))-Number(first.has(a.id)));
      }
    }
    for (const role of roles) {
      const working=coverage.get(role.id)??0;
      const peers=team.filter(person=>person.roleId===role.id);
      if(!peers.length)continue;
      if(vacancies.size)peers.sort((a,b)=>Number(b.legend==="adapt")-Number(a.legend==="adapt"));
      const capacity=peers.reduce((n,person)=>n+panLimit(person.level,permanentLine),0);
      // Let the assigned server approach first. A teammate can still cover
      // an unattended greeting before the two-minute target.
      const barDuty=paced && role.id==="bartender";
      const stand=paced && (role.id==="server" || barDuty)
        ? sectionPlan??=this.seatingPlan(shiftId,floor??=getLayout(this.db,this.registry,shift.restaurant_id,false),furnitureEffects):undefined;
      const section=new Map(stand?.tables.map(row=>[row.partyId,
        row.greeterId??row.serverId]));
      const includeHauls=role.id==="host-busser" && (runners.length>0 || peers.some(p=>this.coworkers.loaded(shiftId,p.slot)));
      let queue:{revision:number,assignment:string|null,relief:boolean,rows:any[]}|undefined;
      for(const person of paced?peers:peers.slice(0,1)){
        if(paced && this.coworkers.pause(shiftId,person,now,takingOrders.has(person.slot) || busy.has(person.slot)))continue;
        if(takingOrders.has(person.slot))continue;
        if(watch.get(person.slot)?.turning && !this.coworkers.working(shiftId,person.slot))continue;
        // Query again after a colleague acts to respect actual stock and capacity.
        let hotLineBlocked:boolean|undefined;
        const current=this.coworkers.working(shiftId,person.slot);
        const adapt=person.legend==="adapt" && (vacancies.size>0 || !!current);
        const relief=paced && this.walkToWork && (role.id==="manager" || adapt);
        const n=Number(revision.get()!.n),assignment=relief?current??null:null;
        const runner=includeHauls && (runners.includes(person) || this.coworkers.loaded(shiftId,person.slot));
        if(!queue || queue.revision!==n || queue.assignment!==assignment || queue.relief!==relief){
          queue={revision:n,assignment,relief,rows:open.all(shiftId,role.id,Number(relief),assignment,now-15_000,Number(barDuty),Number(includeHauls),
            paced?now:now-(working?15000:0),readyBefore??now,working,now-105000,
            paced || role.id==="cook" || role.id==="host-busser" && blocked.size?-1:1)};
        }
        const candidates=queue.rows;
        let stock:ReturnType<typeof drawerStock>|undefined;
        const shortages=new Set<string>();
        const reservations={};
        let possible=candidates.filter(candidate=>{
          if(barDuty && candidate.owner_role_id==="server" && candidate.id!==current &&
            section.get(candidate.party_id)!==npcServerId(person.slot))return false;
          if(mixing.has(candidate.id) || candidate.context_json.includes('"barRound":true'))return false;
          if(paced && candidate.activity_id===PARTY_CHAIN[0] && candidate.party_id &&
              !this.coworkers.carrying(shiftId,candidate.id)){
            seating??=npcSeating(this.db,this.registry,shiftId,shift.restaurant_id,now,team,permanentLine,
              coverage.get("cook")??0,id=>this.coworkers.carrying(shiftId,id));
            if(seating.held.has(candidate.id))return false;
          }
          if(blocked.size && candidate.activity_id===PARTY_CHAIN[0] && candidate.party_id &&
              !this.coworkers.carrying(shiftId,candidate.id)){
            if(waitingForHost.has(candidate.id))return false;
            const decision=npcReservation(this.db,this.registry,shiftId,shift.restaurant_id,candidate,blocked,reservations);
            // Drop stale walking destinations before the planner reads the
            // new table. A party already following its host is committed.
            if(decision!=="ready")this.coworkers.takeOver(shiftId,candidate.id);
            if(decision==="wait"){
              waitingForHost.add(candidate.id);
              return false;
            }
            if(decision==="moved")this.bump(shiftId);
          }
          if(includeHauls && candidate.owner_role_id==="dishwasher")
            return runner && (current===candidate.id || (!current && (!coverage.has("dishwasher") || now-candidate.updated_at>=15_000)));
          if(paced && this.walkToWork && candidate.activity_id==="dishwasher-scrape-waste" &&
            !candidate.action_count && current!==candidate.id && now-candidate.created_at<150_000){
            const c=JSON.parse(candidate.context_json);
            if(c.cleanup==="trash" && c.canId){
              bins??=trashCounts(this.db,shiftId);
              // A single scrap should not send a worker across the
              // restaurant. Players can still sort at any fill level.
              if((bins[c.canId as keyof typeof bins]??0)<8)return false;
            }
          }
          if(candidate.owner_role_id==="dishwasher" && runners.length && current!==candidate.id && now-candidate.updated_at<8_000 &&
            (candidate.activity_id==="dishwasher-clean-distribution" || candidate.context_json.includes('"trashBag":true')))return false;
          const covering=relief && candidate.owner_role_id!==role.id;
          if(covering && current!==candidate.id){
            if(adapt && !vacancies.has(candidate.owner_role_id))return false;
            if(!needsRelief(candidate,now,coverage.has(candidate.owner_role_id),person.intelligence,adapt))return false;
          }
          // The same grace applies to relief managers. Keep a tray already
          // picked up in its carrier's hands. No restriction on player help.
          if(mayServe && candidate.owner_role_id==="server" && candidate.party_id &&
            !(current===candidate.id && this.coworkers.loaded(shiftId,person.slot)) &&
            !mayServe(npcServerId(person.slot),candidate.party_id,Math.max(candidate.created_at,candidate.updated_at)))return false;
          // First refusal applies to new and released work, never a tray
          // that's already moving when a player comes back to the shift.
          if(paced && !covering && current!==candidate.id){
            const age=now-Math.max(candidate.created_at,candidate.updated_at);
            if(working && age<15_000)return false;
            const assigned=section.get(candidate.party_id);
            if(assigned && assigned!==npcServerId(person.slot) &&
              !(assigned.startsWith("npc/") && this.coworkers.continues(shiftId,person.slot,candidate,now))){
              // Call for help sooner on a hot plate than a fresh order.
              const grace=candidate.activity_id==="server-contextual-greeting"?60_000:
                candidate.activity_id==="server-delivery-seat-match"?10_000:
                assigned.startsWith("npc/")?20_000:35_000;
              if(age<grace)return false;
            }
          }
          if((candidate.activity_id==="dishwasher-clean-inspection" || candidate.activity_id==="host-busser-restroom-entry-standard" ||
              candidate.activity_id==="host-busser-closing-room") &&
             ((paced && now-candidate.created_at<60000) || inUse(this.db,shiftId,JSON.parse(candidate.context_json).surface)))return false;
          if(paced && this.walkToWork && candidate.activity_id==="cook-knife-prep"){
            const ingredient=missingProduce(this.db,String(shift.restaurant_id),JSON.parse(candidate.context_json));
            if(ingredient){shortages.add(ingredient);return false;}
          }
          if(candidate.activity_id==="chef-plate-inspection" && !sidesReady(this.db,shiftId,JSON.parse(candidate.context_json),now))return false;
          if(challengeKind(candidate)!=="sear")return true;
          if((busy.get(person.slot)??0)>=panLimit(person.level,permanentLine))return false;
          if(hotLineBlocked===undefined){
            const kitchen=kitchenStatus(this.db,this.registry,shiftId,shift.restaurant_id);
            hotLineBlocked=npcPans>=capacity || !kitchen.appliances.some(a=>!operators.has(a.id) &&
              kitchen.burners.filter(b=>b.applianceId===a.id).length<a.count);
          }
          if(hotLineBlocked)return false;
          if(candidate.phase_index!==0)return true;
          const context=JSON.parse(candidate.context_json);
          const protein=proteinFor(context.menuId,context.course,context.tomato,context.board);
          if(!protein || context.proteinUsed)return true;
          stock??=drawerStock(this.db,String(shift.restaurant_id));
          if(stock.some(row=>row.protein===protein && row.portions>0))return true;
          shortages.add(protein);
          return false;
        });
        if(paced && this.walkToWork && (role.id==="cook" || role.id==="chef" || relief && !hasLineCrew)){
          const {routes,preparing}=sideRoutes();
          if(preparing.has("npc:"+person.slot)){
            this.coworkers.stayAtPrep(shiftId,person.slot,now);
            continue;
          }
          for(const route of routes)
            if(route.sideJob.action!=="prep" || !busy.has(person.slot))possible.push(route);
        }
        if(role.id==="bartender" || (role.id==="server" && !team.some(p=>p.roleId==="bartender")))
          possible.push(...drinkJobs);
        if(runner && !current && possible.some(t=>t.owner_role_id==="host-busser"))
          possible=possible.filter(t=>t.owner_role_id==="host-busser");
        const helping=runner && possible.some(t=>t.owner_role_id==="dishwasher");
        const helper=relief && !adapt || helping?coverDuty(person):person;
        // Stay on dirty work through a backlog, then rinse before switching
        // back to service. A cook can still break off to rescue a hot pan.
        const dirtyWork=possible.length && possible.every(t=>t.owner_role_id==="dishwasher" && t.activity_id!=="dishwasher-clean-distribution" || t.activity_id===PREBUS);
        if(paced && (!dirtyWork || current==="wash/"+person.slot) &&
          this.coworkers.washIfNeeded(shiftId,person,now,this.walkToWork?()=>this.paths.at(shiftId,person.slot,"dish-machine"):undefined))continue;
        // Keep hot pans and existing hauls with their operators. Idle cooks
        // can stock the line between orders. Relief follows the same route
        // if a ticket is blocked and no cook can bring the ingredients.
        if(paced && this.walkToWork && !current && !busy.has(person.slot) &&
            (shortages.size || (role.id==="cook" && !possible.length)) &&
            this.coworkers.restock(shiftId,String(shift.restaurant_id),person,now,shortages,!shortages.size,stockDestination))continue;
        const task=paced?this.coworkers.plan(shiftId,helper,possible,now,t=>t.barJob?.ms??(t.sideJob?3000:this.npcWorkMs(t)),
          this.walkToWork?stop=>this.paths.at(shiftId,person.slot,stop):undefined,station,
          t=>this.admitAtStand(shiftId,shift.restaurant_id,t,now),mopBay):possible[0];
        if(!task)continue;
        if((!paced || !this.walkToWork) && task.activity_id===PARTY_CHAIN[0] &&
            !this.admitAtStand(shiftId,shift.restaurant_id,task,now))continue;
        if(task.barJob){
          transaction(this.db,()=>npcMix(this.db,shiftId,shift.restaurant_id,npcServerId(person.slot),
            helper.level,task.barJob,now,(party,c)=>this.barTray(shiftId,party,c)));
          this.bump(shiftId);
          continue;
        }
        if(task.sideJob){
          const pan=makeSide(this.db,this.registry,shiftId,"npc:"+person.slot,task.sideJob,now);
          if(!pan.hot)this.coworkers.stayAtPrep(shiftId,person.slot,now);
          this.bump(shiftId);
          sides=undefined;
          continue;
        }
        if(task.owner_role_id==="cook" || task.owner_role_id==="chef")sides=undefined;
        if(paced && challengeKind(task)==="sear"){
          npcPans++;
          transaction(this.db,()=>{
            const context=JSON.parse(task.context_json);
            const place=freeBurner(this.db,this.registry,shiftId,{operator:"npc"});
            const meal=visualChallenge(task,context).recipe;
            if(meal?.sideCooking)context.sideStartedAt??=now;
            if(meal?.portion)takeCut(this.db,shift.restaurant_id,context,undefined,
              {shift:shiftId,worker:npcServerId(person.slot),at:now});
            const table=task.party_id && this.db.prepare("SELECT table_label FROM parties WHERE id=?").get(task.party_id)?.table_label;
            Object.assign(context,place,{npcPan:true,npcSlot:person.slot,npcLevel:helper.level,panAt:now,visualStartedAt:now,visual:true,
              panLabel:"Pan "+place.burner+(table?" · "+table:"")});
            this.db.prepare("UPDATE service_tasks SET state='claimed',context_json=?,updated_at=? WHERE id=?")
              .run(JSON.stringify(context),now,task.id);
            if(this.walkToWork && !watch.has(person.slot))
              watch.set(person.slot,{applianceId:place.burnerObjectId,turning:false,due:Infinity});
            this.bump(shiftId);
          });
        }else{
          const level=paced?helper.level:3;
          this.finishNpcWork(task,shift.restaurant_id,furnitureEffects,level,person,true);
          // A shared trip preserves independent station tickets, timeouts,
          // ingredients and tips. A cancelled glass must not be resurrected.
          for(const id of task.drinkGroup??[]){
            const next=this.db.prepare(`SELECT * FROM service_tasks t WHERE t.id=? AND t.state='open'
              AND t.party_id=? AND EXISTS(SELECT 1 FROM bar_glasses b WHERE b.tray=t.id AND b.status='carried')`)
              .get(id,task.party_id);
            if(next)this.finishNpcWork(next,shift.restaurant_id,furnitureEffects,level,person,true);
          }
        }
      }
    }
  }

  private finishNpcWork(task:any,restaurant:string,furnitureEffects:FurnitureEffectsSummary,level:number,person?:Worker,arrivalChecked=false):void {
    const activity = this.registry.activityById.get(task.activity_id);
    if (!activity) return;
    const shiftId=String(task.service_shift_id),now=Date.now();
    if(!arrivalChecked && task.activity_id===PARTY_CHAIN[0] && task.party_id){
      const blocked=blockedTables(this.db,shiftId);
      if(blocked.size && npcReservation(this.db,this.registry,shiftId,restaurant,task,blocked)==="wait")return;
    }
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
    const heat=context.npcPan?panHeat(challenge,Number(context.panAt),now):undefined;
    const cooked=heat!=null?panFinish(challenge,heat,1,90):undefined;
    if(cooked){
      if(challenge.recipe?.action==="grill" && challenge.targetTempF)context.cookFinish=grillFinish(challenge,heat!);
      if(challenge.recipe?.heat[task.phase_index+1]==="baste")context.grillCarry=cooked;
      else delete context.grillCarry;
    }
    const missed=!!challenge.timeLimitMs && (3500-level*300+Math.random()*3800)>challenge.timeLimitMs ||
      !!context.npcPan && !!panFailure(challenge,Number(context.panAt),Number(context.panAt),now);
    const greeting=challenge.conversation?.part==="tone";
    if(greeting){
      const matches=Math.random()<Math.min(.85,.25+level*.08);
      chooseTone(context,matches?challenge.target:(challenge.target+1+Math.floor(Math.random()*3))%4);
    }
    const tone=Number(context.toneEffect??0);
    const late=task.party_id && mealDeadline(context)===undefined?lateness(now-task.due_at,true):0;
    const grace=person?.legend==="grace";
    const score=clamp(coworkerQuality(level,furnitureModifier,pressure,late,missed,Math.random(),person?.charisma,grace)
      +(tone<0?-failurePenalty(-tone,person?.charisma,grace && !missed):tone),5,100);
    // A worker can hand off a half-finished ticket. Preserve their completed
    // phases when an NPC takes over the remaining work.
    const count=phaseCount(task,context);
    const waitingForDrinks=greeting && now<Number(context.drinkReadyAt);
    const end=context.npcPan || waitingForDrinks?task.phase_index+1:count;
    const remaining = Array.from({length:end-task.phase_index},(_,i)=>
      activity.phases[Math.min(task.phase_index+i,activity.phases.length-1)]!).map((phase,i) => ({
      phaseId: phase.id,
      action: phase.actions[0],
      order:challenge.conversation?orderLine(i?visualChallenge({...task,phase_index:task.phase_index+i},context):challenge,context,
        undefined,false,{by:person?npcServerId(person.slot):String(context.npcSlot??"house"),at:now}):undefined,
      score,
      npc: true, npcLevel:level,
      ...(cooked?{temperatureF:cooked.temperatureF}:{}),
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
        if(!context.deferredOrder)tableWork(this.db,task,context,handler,now,true);
        hygieneStep(this.db,task,context,handler,now,true);
      }
      delete context.deferredOrder;
      if(context.cleanup==="dishes" && context.separateStorage){
        context.washPieces=washLoad(this.db,shiftId,task.id,challengeKind(task)==="rack",context,now,true);
        for(let phase_index=task.phase_index;phase_index<count;phase_index++){
          const board=visualChallenge({...task,phase_index},context);
          if(board.stains){
            const power=(board.stains.pan?board.stains.scour:board.stains.power)+level*8;
            const rinse=board.stains.machine??0;
            // The coworker scrubs until the remaining soil can be rinsed off.
            const hp=board.stains.hp.reduce((sum,h)=>{
              const passes=Math.max(1,Math.ceil((h-rinse)/power));
              return sum+Math.max(0,h-passes*power);
            },0);
            this.washWear(shiftId,hp,board.sequence.length,now);
          }
        }
      }
      if(task.activity_id==="cook-knife-prep" && task.party_id && !this.rehearsal)
        prepToOrder(this.db,restaurant,context,now,score,shiftId);
      if(context.npcPan){
        for(const key of ["npcPan","npcSlot","npcLevel","visual","visualStartedAt","panAt","panLabel","burner","burnerObjectId","burnerPosition"])
          delete context[key];
      }else if(challenge.recipe?.portion)takeCut(this.db,restaurant,context,undefined,handler?{shift:shiftId,worker:handler,at:now}:undefined);
      this.db.prepare("UPDATE service_tasks SET state = 'completed', phase_index = ?, score_total = ?, action_count = ?, context_json = ?, history_json = ?, updated_at = ?, completed_at = ? WHERE id = ?")
        .run(Math.max(0, count - 1), total, history.length, JSON.stringify(context), JSON.stringify(history), now, now, task.id);
      this.finishTask({ ...task, context_json: JSON.stringify(context), history_json: JSON.stringify(history) }, activity, null, Math.round(total / history.length),now,handler);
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
    const occupied = this.db.prepare(`SELECT p.position_x AS x, p.position_y AS y
      FROM shift_presences p JOIN service_shifts s ON s.id = p.service_shift_id
      WHERE s.restaurant_id = ? AND p.character_id <> ? AND p.left_at IS NULL AND p.elevation=0`)
      .all(restaurantId, characterId) as any[];
    // Only the door ordering is static. A player, moved table or new
    // fixture can block a different tile on every arrival.
    const objects=this.obstacles(restaurantId);
    for(const {x,y} of entryCells(this.db,restaurantId)){
      if(occupied.some(other=>Math.hypot(x-Number(other.x),y-Number(other.y))<.8))continue;
      if(!this.collides(restaurantId,x,y,objects))return {x,y};
    }
    throw new ApiError(409, "This restaurant has no safe, walkable entry point. Move furniture away from a door before opening the shift.");
  }

  private obstacles(restaurantId:string) {
    return this.db.prepare(`SELECT o.definition_id,o.equipment_rank,o.rotation,COALESCE(t.x,o.grid_x) AS grid_x,COALESCE(t.y,o.grid_y) AS grid_y
      FROM object_instances o LEFT JOIN active_table_slides t ON t.object_id=o.id WHERE o.restaurant_id=?`).all(restaurantId) as any[];
  }

  private collides(restaurantId: string, x: number, y: number,objects=this.obstacles(restaurantId)): boolean {
    for (const object of objects) {
      const definition = ranked(this.registry.furnitureById.get(object.definition_id),object.equipment_rank);
      if (!definition) continue;
      const width = object.rotation === 90 || object.rotation === 270 ? definition.height : definition.width;
      const height = object.rotation === 90 || object.rotation === 270 ? definition.width : definition.height;
      if (x > object.grid_x - 0.2 && x < object.grid_x + width + 0.2 && y > object.grid_y - 0.2 && y < object.grid_y + height + 0.2) return true;
    }
    return false;
  }

  private tick(lateMs=0): void {
    serverTiming.measure("tick",()=>this.advanceTick(),lateMs);
  }

  private advanceTick():void{
    const now = Date.now();
    serverTiming.stage("inputs");
    if(this.clockedTicks)this.emit("input-tick",now);
    serverTiming.stage("stores");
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
    serverTiming.stage("movement");
    for (const shiftId of this.cookingShifts) this.expirePans(shiftId,now);
    this.applyMovement(delta);
    serverTiming.stage("shifts");
    const expired = this.db.prepare("SELECT id FROM service_shifts WHERE state IN ('crew-call','open','closing') AND closes_at <= ?").all(settledThrough) as any[];
    for (const row of expired) this.advanceClosing(row.id,now);
    if(this.estimateRivals)this.retireEmptyNpcShifts(now);
    this.advancePrep(now);
    const shifts=serviceRooms(this.db).all() as ServiceRoom[];
    const service=this.simulationAccumulator>=.99;
    if(service){
      serverTiming.stage("service");
      if(!this.rehearsal)towDueCars(this.db,now);
      this.simulationAccumulator=Math.max(0,this.simulationAccumulator-1);
      // An HTTP join without a live socket must not monopolize a duty slot.
      for (const p of this.db.prepare(`SELECT p.* FROM shift_presences p JOIN service_shifts s ON s.id=p.service_shift_id
        WHERE p.left_at IS NULL AND s.closes_at>? AND p.last_seen_at<=?`).all(now,now-90000))
        this.expirePresence(p,now,Number(p.last_seen_at)+90000);
    }
    // Direct simulations and a single room keep their synchronous boundary.
    // Only yield between independent rooms, after the input cutoff for all of them.
    if(service && this.timer && this.clockedTicks && shifts.length>1){
      this.scheduleService(shifts,now);
      return;
    }
    for(const room of shifts)this.stepRoom(room,now,service);
    this.finishTick(shifts,now);
  }

  private stepRoom(row:ServiceRoom,now:number,service:boolean,unobserved=row.unobserved){
    if(row.closes_at<=now || row.state==="closing")return;
    if(row.state==="open" && row.service_mode==="open"){
      if(this.walkToWork && !this.rehearsal)barCleanup(this.db,row.id,now,id=>this.coworkers.carrying(row.id,id));
      if(dueDining(this.db).run(now,now,now,row.id,now).changes)this.bump(row.id);
    }
    if(!service)return;
    // With no viewer there is no outgoing frame to advance crew paths.
    // Keep physical station arrivals ticking, without building a player view.
    if(unobserved && this.walkToWork){
      const {dutySlots}=this.serviceFloor(row.id,activeShift(this.db,row.id));
      // Even with the last human off duty the street sees the NPCs at
      // their stations. Drop any former player's appearance at this tick.
      this.streetCrew.set(row.id,publicCrew({dutySlots,parties:[],presences:[]}));
    }
    if(row.state==="open" && row.service_mode==="prep" &&
        this.walkToWork && this.timedService && !this.rehearsal)
      serverTiming.measure("npc",()=>this.openingKitchen(row.id,row.restaurant_id,row.opened_at,now));
    if(row.service_mode!=="open")return;
    if(row.state==="open" && this.timedService && !this.rehearsal &&
       restroomTick(this.db,row.id,row.restaurant_id,now,
         ()=>accessibleStalls(getLayout(this.db,this.registry,row.restaurant_id,false),this.registry.furnitureById),
         this.offerWipe(row.id),party=>this.refillCleanup(row.id,party)))this.bump(row.id);
    if(row.state==="open" && this.timedService && !this.rehearsal && inspectionTick(this.db,row,now)){
      this.balances.delete(row.id);
      this.bump(row.id);
    }
    this.automaticOrders(row.id,now);
    // Give the crew one input interval before NPCs take new or returned work.
    serverTiming.measure("npc",()=>this.simulateNpc(row.id,now-1000));
    latePatience(this.db).run(row.id,now);
    steadySlots(this.db).run(now,row.id,now-3000);
  }

  private scheduleService(shifts:ServiceRoom[],now:number){
    const start=performance.now();
    let index=0;
    const original=new Set(shifts.map(room=>room.id));
    const run=()=>{
      this.serviceTurn=undefined;
      if(!this.timer)return;
      try{
        serverTiming.measure("rooms",()=>{
          const until=performance.now()+3;
          do{
            const slot=shifts[index++]!;
            // A leave, stop or promotion during a yield can close a room
            // or change its mode. Never replay old prep work against live service.
            const row=readShift(this.db).get(slot.id) as ServiceRoom|undefined;
            if(!row)continue;
            if(row.service_mode!==slot.service_mode || row.state!==slot.state || row.closes_at<=Date.now())continue;
            try{
              transaction(this.db,()=>this.stepRoom(row,now,true,slot.unobserved));
            }catch(error){
              reportFailure("live.service",error);
            }
          }while(index<shifts.length && performance.now()<until);
          if(index===shifts.length){
            // Earlier rooms can also close while the remaining crew works.
            const current=serviceRooms(this.db).all() as ServiceRoom[];
            this.finishTick(current.filter(row=>original.has(row.id)),now);
          }
        });
      }finally{
        if(this.timer){
          if(index<shifts.length)queue();
          else{
            capacity.roomCycle(performance.now()-start);
            this.armTick();
          }
        }
      }
    };
    const queue=()=>{
      this.serviceTurn=setTimeout(run,1);
      this.serviceTurn.unref();
    };
    queue();
  }

  private finishTick(shifts:ServiceRoom[],now:number){
    serverTiming.stage("arrivals");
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
          this.allocateCustomers(id,walkInPartySize(Math.random()),true);
        }
      }
    }
    if (this.clockedTicks || this.snapshotAccumulator >= 1 / this.snapshotRate - .01) {
      serverTiming.stage("broadcast");
      this.snapshotAccumulator = Math.max(0,this.snapshotAccumulator-1/this.snapshotRate);
      for (const row of shifts) {
        // NPCs still serve tables during a handoff. With no player in the
        // room, skip assembling a client view until someone visits.
        if(row.unobserved)continue;
        // Publish once per clock boundary, separately from settlement.
        if(this.clockedTicks){
          this.queuedFrames.set(row.id,undefined);
          this.scheduleFrame();
        }else this.emitSnapshot(row.id);
      }
    }
    if (!this.rehearsal && this.ecologyAccumulator >= 60) {
      serverTiming.stage("ecology");
      this.ecologyAccumulator = 0;
      this.runNpcEcology();
    }
  }

  // Admission fixes the deadline through every course, reorder, reconnect and server restart.
  // Collect one pan per unfinished recipe when service actually ends,
  // even if the first cook has stepped away between heat stages.
  private clearHotLine(shift:string,at:number,party?:string){
    if(!party)clearSides(this.db,shift,at);
    const resting=clearHeld(this.db,shift,at,party);
    const used=this.db.prepare(`SELECT t.id,t.activity_id,t.owner_role_id,t.claimed_by_character_id worker,p.special_guest
      FROM service_tasks t LEFT JOIN parties p ON p.id=t.party_id
      WHERE t.service_shift_id=? AND (? IS NULL OR t.party_id=?) AND t.owner_role_id='cook' AND t.state IN ('open','claimed')
        AND (json_extract(t.context_json,'$.panAt') IS NOT NULL OR t.phase_index>0
          OR json_extract(t.context_json,'$.proteinUsed') IS NOT NULL)
        AND NOT COALESCE(json_extract(t.context_json,'$.practice'),0)`).all(shift,party??null,party??null);
    let count=resting;
    for(const pan of used){
      if(challengeKind({owner_role_id:"cook",activity_id:String(pan.activity_id)})!=="sear")continue;
      if(pan.worker)this.rounds.panFinished(shift,String(pan.worker),String(pan.id));
      if(pan.special_guest==="friend")continue;
      finishWork(this.db,shift,"cook-heat-control",null,0,undefined,1,String(pan.id),at);
      count++;
    }
    return count;
  }

  private expireVisits(now:number,onlyShift?:string,leaving?:string) {
    if(this.rehearsal)return;
    if(this.timedService)expireItems(this.db,now,onlyShift,{
      pan:(shift,worker,id)=>this.rounds.panFinished(shift,worker,id),
      release:(shift,id)=>{
        this.coworkers.takeOver(shift,id);
        this.balances.delete(shift);
        this.bump(shift);
      },
      resume:(task,c)=>{
        this.refillCleanup(task.service_shift_id);
        if(c.barExtra){
          if(this.db.prepare("SELECT service_phase FROM parties WHERE id=?").get(task.party_id)?.service_phase==="awaiting-delivery")
            this.advanceParty(task.party_id,"server-dessert-check-read");
        }else if(c.reorderStage)this.advanceReorder(task,{...c,reorderStage:"deliver"});
        else this.advanceParty(task.party_id,"server-delivery-seat-match",c);
      }
    });
    const due=onlyShift===undefined?dueEverywhere(this.db).all(now-VISIT_LIMIT_MS,VISIT_LIMIT_MS)
      :leaving?checkoutHere(this.db).all(leaving,onlyShift)
      :dueHere(this.db).all(now-VISIT_LIMIT_MS,VISIT_LIMIT_MS,onlyShift);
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
        const hot=this.clearHotLine(shift,at,id);
        this.db.prepare(`UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=?,
          context_json=json_remove(context_json,'$.panAt','$.panAttended','$.panRotation','$.burner','$.burnerObjectId',
            '$.burnerPosition','$.panLabel','$.npcPan','$.npcSlot','$.npcLevel')
          WHERE party_id=? AND state IN ('open','claimed','dining','deferred')`).run(at,id);
        const cleared=busTable(this.db,shift,id);
        if(cleared || hot)this.refillCleanup(shift,id);
        // Waiting parties never used their chairs. The last request follows an actual reset.
        if(this.timedService && p.object_id && p.special_guest!=="friend" && p.state!=="waiting" && p.service_phase!=="last-request")
          turnTables(this.db,id,String(p.restaurant_id),{tableObjectId:String(p.object_id),seats:Number(p.size),label:String(p.table_label)},this.offerWipe(shift),
            cleared || paid || this.db.prepare("SELECT 1 FROM service_tasks WHERE party_id=? AND activity_id='server-delivery-seat-match' AND state='completed'").get(id)?"missed":"unused");
        if(paid)this.finalizeReview(id);
        if(p.guest_character_id){
          closeVisit(this.db,id);
          const members=diners(this.db,id);
          for(const character of members.length?members.filter(m=>m.leftAt===null).map(m=>m.character):[String(p.guest_character_id)]){
            const guest=this.db.prepare(`SELECT * FROM shift_presences WHERE service_shift_id=? AND character_id=?
              AND kind='guest' AND left_at IS NULL`).get(shift,character);
            if(guest){
              this.releasePresence(guest,at);
              this.moveIntents.delete(shift+":"+character);
            }
          }
        }
        this.balances.delete(shift);
        this.bump(shift);
      }
    });
    return true;
  }

  private advanceClosing(shiftId:string,now=Date.now()):boolean {
    const shift=closingShift(this.db).get(shiftId,now) as any;
    if(!shift)return false;
    this.expireVisits(now,shiftId);
    this.managerCalls.delete(shiftId);
    // Only authenticated activity renews a presence. While closing, the cutoff
    // is absolute even if the server ticks late or a connection silently dies.
    if(now>=shift.closes_at+90000) {
      for(const p of this.db.prepare(`SELECT * FROM shift_presences WHERE service_shift_id=? AND left_at IS NULL
        AND last_seen_at<=?`).all(shiftId,now-90000))
        this.expirePresence(p,now,Math.max(shift.closes_at,Number(p.last_seen_at))+90000);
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
      if(shift.service_mode!=="training")this.clearHotLine(shiftId,shift.closes_at);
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
        this.db.prepare("UPDATE bar_glasses SET status='void',slot=NULL WHERE shift_id=? AND status NOT IN ('served','void')").run(shiftId);
        this.db.prepare("DELETE FROM bar_prepared WHERE shift_id=?").run(shiftId);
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
      trading(this.db,shiftId,false,now);
      returnStock(this.db,shiftId);
      clearHeld(this.db,shiftId,now);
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
      else if(neverEntered)this.db.prepare("DELETE FROM owner_shift_reports WHERE shift_id=?").run(shiftId);
      settleOpponent(this.db,shiftId);
      rollShiftLoot(this.db,this.registry,shiftId,undefined,now);
      this.db.prepare("UPDATE shift_cleanup SET dishes=0,pans=0,trash=0,spills=0,maintenance=0 WHERE shift_id=?").run(shiftId);
      this.db.prepare("DELETE FROM shift_dishware WHERE shift_id=?").run(shiftId);
      this.db.prepare("DELETE FROM shift_trash_cans WHERE shift_id=?").run(shiftId);
      this.db.prepare(`UPDATE service_tasks SET state='expired',claimed_by_character_id=NULL,updated_at=?,
        context_json=json_remove(context_json,'$.panAt','$.panAttended','$.panRotation','$.burner','$.burnerObjectId','$.burnerPosition','$.panLabel')
        WHERE service_shift_id=? AND state IN ('open','claimed','dining')`).run(now,shiftId);
      this.db.prepare("UPDATE service_shifts SET state = 'closed', closed_at = ?, version = version + 1 WHERE id = ?").run(now, shiftId);
      this.db.prepare("UPDATE bar_glasses SET status='void',slot=NULL WHERE shift_id=? AND status NOT IN ('served','void')").run(shiftId);
      this.db.prepare("DELETE FROM bar_prepared WHERE shift_id=?").run(shiftId);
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
    for(const [worker,load] of this.bottleLoads)if(load.shift===shiftId)this.bottleLoads.delete(worker);
    this.paths.clear(shiftId);
    this.streetCrew.delete(shiftId);
    this.diningTurns.clear(shiftId);
    this.calls.clear(shiftId);
    this.crewRequests.clear(shiftId);
    this.coworkers.close(shiftId);
    for (const key of this.atGrill) if(key.startsWith(shiftId+":"))this.atGrill.delete(key);
    for (const key of this.bufferedCooks) if(key.startsWith(shiftId+":"))this.bufferedCooks.delete(key);
    for (const key of this.moveIntents.keys()) {
      if (key.startsWith(`${shiftId}:`)) this.moveIntents.delete(key);
    }
    this.queuedFrames.delete(shiftId);
    this.emit("shift-closed", shiftId);
  }

  private settlementPreview(shiftId:string,now=Date.now()) {
    const shift = this.db.prepare(`SELECT s.*, r.region_id, r.is_npc, r.owner_character_id, r.rating, r.treasury_cents,
      rg.demand, rg.cost_index, rg.resources_json, address.cell
      FROM service_shifts s JOIN restaurants r ON r.id = s.restaurant_id JOIN regions rg ON rg.id = r.region_id
      LEFT JOIN district_sites address ON address.restaurant_id=r.id
      WHERE s.id = ?`).get(shiftId) as any;
    if (!shift) return;
    // Player visits have a fixed quote. The POS knows which mains arrived
    // even if a companion lost a tray and the kitchen ran out of stock.
    const served=this.db.prepare(`SELECT p.size,v.party_id AS visit,p.created_at,COALESCE(o.price_delta,0) price
      FROM parties p LEFT JOIN party_orders o ON o.party_id=p.id LEFT JOIN dining_visits v ON v.party_id=p.id
      WHERE p.service_shift_id=? AND p.departed_at IS NOT NULL ORDER BY p.created_at`).all(shiftId);
    let estimatedCovers=0,rushCovers=0,menuSales=0,rushMenuSales=0,visits=false;
    for(const table of served){
      if(table.visit){visits=true;continue;}
      estimatedCovers+=Number(table.size);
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
    const wages=payroll.wages+payroll.bar;
    const npcWages=payroll.npcBar+(separatePayroll && shift.service_mode!=="training" && npcStaffEnabled(this.db,shift.restaurant_id)?payroll.npc:0);
    const usePOS=this.walkToWork && !this.rehearsal;
    const pos=usePOS || visits?posSettlement(this.db,shiftId):{adjustment:0,visitCovers:0,visitSales:0};
    const covers=estimatedCovers+pos.visitCovers;
    const inputs={covers,hours,demand:terms.demand,liveService:this.timedService && !this.rehearsal,separatePayroll,
      costIndex:location.costIndex,supplyPressure,quality:taskQuality,revenueBonus:furnitureEffects.serviceModifiers.revenue};
    const base=operatingResult(inputs);
    // Every served cover costs supplies. Only estimated checks earn
    // quality and rush premiums outside the printed sale.
    const estimated=pos.visitCovers?operatingResult({...inputs,covers:estimatedCovers}).revenue:base.revenue;
    const credits=Number(this.db.prepare(`SELECT SUM(q.credit_cents) AS cents FROM checkin_requests q
      JOIN parties p ON p.id=q.party_id WHERE p.service_shift_id=? AND p.departed_at IS NOT NULL
      AND q.kind='credit' AND q.resolved_at IS NOT NULL`).get(shiftId)?.cents??0);
    const refused=Number(this.db.prepare(`SELECT SUM(f.credit_cents) cents FROM order_refusals f
      JOIN parties p ON p.id=f.party_id WHERE p.service_shift_id=? AND p.departed_at IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM dining_visits v WHERE v.party_id=p.id)`).get(shiftId)?.cents??0);
    const revenue=Math.max(0,estimated+menuSales+checkPremium(estimated,estimatedCovers,rushCovers)+Math.round(.05*rushMenuSales)+
      bonuses.sales+orders.sales-credits-refused+pos.visitSales+(usePOS?pos.adjustment:0));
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
    const sideCredits=this.db.prepare(`SELECT COALESCE(SUM(json_extract(t.context_json,'$.sideCredit')),0) credit
      FROM service_tasks t JOIN parties p ON p.id=t.party_id
      WHERE t.service_shift_id=? AND t.state='completed' AND t.activity_id='chef-plate-inspection'
      AND p.departed_at IS NOT NULL AND json_extract(t.context_json,'$.guestChallenge') IS NULL`).get(shiftId)!;
    const fraction=!shift.manual_close && shift.is_npc && now<shift.closes_at ? clamp((now-shift.opened_at)/(shift.closes_at-shift.opened_at),0,1):1;
    const operatingCost=Math.max(0,Math.round(base.operatingCost*fraction)-bonuses.savings-Number(prepaid.regular)-Number(sideCredits.credit));
    const unresolvedCost = incidents * 18_000;
    const baseCleaningCents=Math.round(clamp(furnitureEffects.cleaningWorkload,0,500)*30);
    const furnitureCleaning=inspectionCleaning(this.db,shiftId,baseCleaningCents);
    const {facility,labor,relief}=cleanupState(this.db,shift,now,payroll);
    const net = revenue - operatingCost - wages - npcWages - unresolvedCost - furnitureCleaning - facility - labor - relief - orders.supplies;
    const cashCents=Number(shift.treasury_cents);
    const instalment=Math.min(shift.manual_close?Math.round(25000*Math.min(1,hours)):25000,debt(this.db,shift.restaurant_id),Math.max(0,cashCents+net));
    // Ingredient purchases hit the till up front. Count the value consumed
    // when evaluating service, without charging the till twice.
    const prepaidCents=Number(prepaid.regular)+Number(prepaid.extras)+Number(prepaid.remakes)+Number(sideCredits.credit);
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
    if(!this.rehearsal && revenue>0)rollEquipmentReward(this.db,shift.restaurant_id,shiftId);
    if(!this.rehearsal && shift.owner_character_id && !shift.is_npc)
      closeOwnerReport(this.db,shiftId,now,estimate.balance,labor,relief);
    this.advanceFurnitureWear(shift.restaurant_id, now);
  }

  private advanceFurnitureWear(restaurantId: string, now: number): void {
    const objects = this.db.prepare("SELECT id, definition_id, equipment_rank, state, wear FROM object_instances WHERE restaurant_id = ? AND id NOT GLOB 'pos_*' ORDER BY id").all(restaurantId) as any[];
    const exposure=impact(property(this.db,restaurantId)).wear;
    const update = this.db.prepare("UPDATE object_instances SET wear = ?, state = ?, updated_at = ? WHERE id = ?");
    for (const object of objects) {
      const definition = ranked(this.registry.furnitureById.get(object.definition_id),object.equipment_rank);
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
    const successor=doomed.length?transaction(this.db,()=>{
      const now=Date.now();
      const close=this.db.prepare("UPDATE restaurants SET status='failed',closed_at=? WHERE id=?");
      for(const restaurant of doomed)close.run(now,restaurant.id);
      closeNpcJobs(this.db);
      return replaceFlagship(this.db,now);
    }):undefined;
    for (const restaurant of doomed) {
      this.emit("restaurant-failed", { restaurantId: restaurant.id, regionId: restaurant.region_id, generation: restaurant.generation });
    }
    if(successor)this.emit("restaurant-sprouted",successor);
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
    bumpVersion(this.db).run(shiftId);
  }

  private scheduleFrame(){
    if(this.frameTurn || !this.queuedFrames.size)return;
    // A check-phase immediate may run in the same iteration as the input
    // timer. Give pending I/O and due actions a turn before reading a room.
    // Space a burst of room reads out over the beginning of the second.
    // Keep the original one-millisecond yield for a single room, a split
    // read or a large queue where the extra spacing would delay the tail.
    const rooms=this.queuedFrames.size;
    const spacing=rooms>1 && rooms<=20 ? 3 : 1;
    this.frameTurn=setTimeout(()=>{
      this.frameTurn=undefined;
      const shift=this.queuedFrames.keys().next().value;
      if(!shift)return;
      serverTiming.measure("capture",()=>this.emitSnapshot(shift,true));
      this.scheduleFrame();
    },spacing);
  }

  private emitSnapshot(shiftId: string,scheduled=false): void {
    if(this.batchShift===shiftId)return;
    const pending=scheduled?this.queuedFrames.get(shiftId):undefined;
    this.queuedFrames.delete(shiftId);
    const prior=this.publishing;
    const publish=(frame:Snapshot)=>{
      this.publishing={frame,cache:new Map()};
      this.emit("snapshot",shiftId,frame);
    };
    try {
      if(!this.clockedTicks)return publish(this.snapshot(shiftId));
      if(pending){
        transaction(this.db,()=>{
          // No transaction survives a yield. If anything changed, take a
          // fresh frame now, without another retry or another timer.
          const fresh=pending.stamp===changeStamp(this.db).get()!.stamp;
          capacity.resumeFrame(fresh);
          publish(fresh?pending.frame:this.snapshot(shiftId));
        });
        return;
      }
      const read=transaction(this.db,()=>{
        const raw=this.snapshot(shiftId);
        // Only split crowded reads when no other room is waiting. An
        // explicit publish, a close or a new tick replaces this work.
        if(scheduled && raw.presences.length>=64 && !this.queuedFrames.size){
          return {frame:raw,stamp:String(changeStamp(this.db).get()!.stamp)};
        }
        return {frame:raw};
      });
      if(read.stamp!==undefined)this.queuedFrames.set(shiftId,{frame:read.frame,stamp:read.stamp});
      else publish(read.frame);
    } catch (error) {
      if(this.listenerCount("error"))this.emit("error",error);
      else reportFailure("live.snapshot",error);
    } finally {this.publishing=prior;}
  }
}
