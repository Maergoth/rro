import type { DatabaseSync } from "node:sqlite";
import type { Employment, Grammar, Lane, RoleKind } from "./content-bindings.js";

export type Database = DatabaseSync;
export type PresenceKind = "employee" | "guest";
export type ShiftState = "crew-call" | "open" | "closing" | "closed" | "emergency-closed";
export type WorkLane = Lane;

export interface SkillEffect {
  type: string;
  value: number;
  roleId: string;
  branchId?: string;
}

export interface SkillDefinition {
  id: string;
  branch?: string;
  label: string;
  cost: number;
  requires: string | null;
  description: string;
  rankDescriptions?: string[];
  effect: SkillEffect;
}

export interface RoleDefinition {
  id: string;
  label: string;
  color: string;
  icon: string;
  fantasy: string;
  kind: RoleKind;
  parentRoleId: string | null;
  employmentMode: Employment;
  permissions: string[];
  tags: string[];
  attributeWeights: Record<string, number>;
  fundamentalStatId: string;
  branches: Array<{ id: string; label: string; description: string; statId: string; secondaryStatId: string }>;
  skills: SkillDefinition[];
  activityIds: string[];
}

export interface ActivityPhase {
  id: string;
  prompt: string;
  actions: [string, string];
}

export interface ActivityDefinition {
  id: string;
  roleId: string;
  label: string;
  grammar: Grammar;
  lane: WorkLane;
  priority: number;
  description: string;
  phases: ActivityPhase[];
  successActions: string[];
  riskActions: string[];
  tags: string[];
}

export interface FurnitureDefinition {
  id: string;
  name: string;
  category: string;
  burners?: number;
  dishPit?: {dirtyCapacity:number; cleanCapacity:number};
  style: string;
  tier?: string;
  costCents: number;
  width: number;
  height: number;
  symbol: string;
  assetId?: string;
  legacyAssetId?: string;
  inventoryScope?: "restaurant";
  ratings?: { form:number; function:number };
  upkeepCents?: number;
  durability?: number;
  breakageHorizonShifts?: number;
  wearPerShift?: number;
  repairCostCents?: number;
  roleEffects?: Record<string, number>;
  utilities?: string[];
  stats: Record<string, number>;
  tags?: string[];
}

export type RoleEquipmentKind = "equipment" | "consumable";
export type RoleEquipmentTier = "basic" | "professional" | "specialist" | "premium";
export type WorkRarity = "green" | "blue" | "purple" | "orange";

export type EditionWorkTag = "team" | "money" | "drinks" | "cleaning" | "plates" |
  "kitchen" | "heat" | "guests" | "tables" | "dishwashing" | "plating" |
  "cooking" | "orders" | "payments" | "seating";
export type EditionTrigger = "rush" | "late" | "miss" | EditionWorkTag;
export type EditionEffect = {trigger:EditionTrigger,amount:number};
export interface GearEdition {
  roleId: string;
  slotLabel: string;
  setId: string | null;
  setName: string | null;
  required: 1 | 2;
  members: Array<{id:string,name:string,slotLabel:string}>;
  special: string;
  specialty: string;
  generalEffect: EditionEffect;
  roleEffect: EditionEffect;
  equippedByRole?: Record<string,number>;
  activeByRole?: Record<string,boolean>;
  specialtyActiveByRole?: Record<string,boolean>;
}

export interface RoleEquipmentSlotDefinition {
  id: string;
  label: string;
  description: string;
}

export interface RoleEquipmentDefinition {
  restaurantOnly: boolean;
  taskLabel?: string;
  id: string;
  artId: string;
  rarity: WorkRarity;
  lootOnly: boolean;
  edition?: GearEdition;
  name: string;
  description: string;
  iconId: string;
  category: string;
  kind: RoleEquipmentKind;
  qualityTier: RoleEquipmentTier;
  priceCents: number;
  upkeepCents?: number;
  monthlyCents?: number;
  stackLimit: number;
  allowedRoleIds: string[];
  preferredRoleIds?: string[];
  requiredRoleLevel: number;
  equipSlots: string[];
  roleStats: Record<string, Record<string, number>>;
  modifiers: Record<string, number>;
  useEffects?: Record<string, number>;
  durability?: number;
  tags: string[];
}

export interface RoleEquipmentCatalog {
  schemaVersion: 1;
  slots: RoleEquipmentSlotDefinition[];
  roleSlots: Record<string, string[]>;
  items: RoleEquipmentDefinition[];
}

export interface ConstructionContent {
  schemaVersion: number;
  grid: { defaultWidth: number; defaultHeight: number; cellMeters: number; rotations: number[] };
  surfaces: Array<{ id: string; label: string; spaceType: "outdoor"|"bathroom"|"kitchen"|"dining"|"bar"; costCents: number; stats: Record<string, number>; assetId: string }>;
  wallStyles: Array<{ id: string; label: string; costCents: number; assetId: string }>;
  utilityTypes: string[];
}

export interface SeasonalEventDefinition {
  id: string;
  label: string;
  description: string;
  startsAt: string;
  endsAt: string;
  accent: string;
  modifiers: Record<string, number>;
  tags: string[];
  contentPackId: string;
}

export interface GameContent {
  roles: RoleDefinition[];
  activities: ActivityDefinition[];
  furniture: FurnitureDefinition[];
  roleEquipment: RoleEquipmentCatalog;
  construction: ConstructionContent;
  appearance: {
    schemaVersion: number;
    outfitSilhouettes: string[];
    defaultPrimary: string;
    defaultSecondary: string;
    palettes: Array<{ id: string; primary: string; secondary: string }>;
  };
  world: Array<Record<string, unknown>>;
  attributes: Array<Record<string, unknown>>;
  concepts: string[];
  styles: string[];
  events: SeasonalEventDefinition[];
  contentPacks: Array<{ id: string; enabled: boolean; directory: string }>;
}

export interface AuthenticatedAccount {
  id: string;
  username: string;
  displayName: string;
  characterId: string;
}

export interface ServerConfig {
  host: string;
  port: number;
  database: string;
  tickRate: number;
  snapshotRate: number;
  estimateNpcRivals: boolean;
  logLevel: string;
}

export interface CommandEnvelope {
  id: string;
  type: string;
  shiftId?: string;
  payload?: Record<string, unknown>;
}

export interface Snapshot {
  crewRequest?:import("./crew-requests.js").CrewRequest;
  bar?:ReturnType<typeof import("./bar-service.js").barSnapshot>;
  softDrinks?:ReturnType<typeof import("./soft-drinks.js").softDrinkOptions>;
  pourMenu?:{id:string,label:string}[];
  visit?:Record<string,unknown>;
  balance?:{covers:number;salesCents:number;costCents:number;loanCents:number;cashCents:number;cashAfterCents:number;prepaidCents:number;recoveryCents:number;serviceCents:number;baseCleaningCents:number;cleaningCents:number;wagesCents:number;npcWagesCents:number};
  social?:ReturnType<typeof import("./social.js").privateInbox>;
  pass?:ReturnType<typeof import("./service-pass.js").servicePass>;
  scorecard?:ReturnType<typeof import("./work-assessment.js").scorecard>;
  restedXp?:number;
  diningBonus?:{percent:number,until:number};
  restedClaimed?:boolean;
  canDeclareTraining?:boolean;
  stockAlert?:ReturnType<typeof import("./protein-stock.js").stockAlert>;
  proteinDrawer?:ReturnType<typeof import("./protein-stock.js").drawerStock>;
  drawers?:ReturnType<typeof import("./drawers.js").drawerView>;
  stockCarry?:ReturnType<typeof import("./drawers.js").stockCarry>;
  proteinCatalog?:ReturnType<typeof import("./protein-stock.js").proteinCatalog>;
  prepTargets?:ReturnType<typeof import("./prep-targets.js").prepTargets>;
  wholeStock?:ReturnType<typeof import("./protein-stock.js").wholeStock>;
  pantry?:Array<ReturnType<typeof import("./pantry.js").pantry>[number] & {board?:import("./visual-tasks.js").Challenge}>;
  meatDates?:ReturnType<typeof import("./pantry.js").meatDates>;
  rewardProgress?:ReturnType<typeof import("./shift-loot.js").rewardProgress>;
  kitchen: import("./burners.js").KitchenStatus;
  checkSpots?: import("./floor-visits.js").CheckSpot[];
  walkingTo?: string;
  checkResult?: {id:string,spotId:string,at:number,message:string,taskId?:string,pan?:boolean,phase?:number,
    pans?:import("./pans.js").PanSample[],rail?:Record<string,string>} | null;
  panNotice?: import("./pans.js").PanNotice;
  panNotices?: import("./pans.js").PanNotice[];
  protocol: "rro.v1";
  sanitation?:ReturnType<typeof import("./sanitation.js").sanitationState>;
  support?:{id:string;reason:string};
  managerCallId?:string;
  floorHints?:{dishes:boolean;trash:boolean;faults:boolean;incidents:boolean};
  vitals?:ReturnType<typeof import("./vitals.js").condition>;
  hygiene?:ReturnType<typeof import("./hygiene.js").hands>;
  managerFloor?:ReturnType<typeof import("./manager-floor.js").managerFloor>;
  cleanup: import("./cleanup.js").CleanupSnapshot;
  busTubs?: import("./host-service.js").BusTub[];
  friendGrowth?: Record<string,unknown>|null;
  specialReviews?: Array<Record<string,unknown>>;
  visitorReviews: Array<Record<string,unknown>>;
  shift: Record<string, unknown>;
  restaurant: Record<string, unknown>;
  layout: Record<string, unknown>;
  dutySlots: Array<Record<string, unknown>>;
  hostStand?: ReturnType<typeof import("./host-rotation.js").hostStand> & {
    floorTables: Array<ReturnType<typeof import("./floor-visits.js").hostFloorTables>[number] &
      ReturnType<typeof import("./server-sections.js").tableSection> & {sat:boolean;blocked:boolean}>
  };
  posChecks?: ReturnType<typeof import("./pos-checks.js").openChecks>;
  presences: Array<Record<string, unknown>>;
  trainingTables: Array<{tableLabel:string;tableObjectId:string;characterId:string;displayName:string}>;
  parties: Array<Record<string, unknown>>;
  tasks: Array<Record<string, unknown>>;
  incidents: Array<Record<string, unknown>>;
  serverTime: number;
  version: number;
}

export class ApiError extends Error {
  constructor(public readonly status: number, message: string) {
    super(message);
  }
}
