import { generatePlots } from "./plots.js";
import { depart } from "./parking.js";
import { garage, supplier } from "./supplier.js";
import { creatorPatch } from "./creator.js";
import {buyStartingCar,requireStartingCar,startingCar,previewCars,previewNewCars} from "./starting-car.js";
import {checkout, draftRevision, nextLineupSeed} from "./character-checkout.js";
import {assertCanShop, assertStyleOwnership, changeStyle, styleShop} from "./style-shop.js";
import { restaurantMenu, setMenu } from "./menu.js";
import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { randomUUID } from "node:crypto";
import type { ContentRegistry } from "./content.js";
import { authenticateRequest, login, logout, signup, selectCharacter } from "./auth.js";
import {careerStatus,startOver} from "./career.js";
import {personalUpkeep} from "./personal-upkeep.js";
import {schedule,setSchedule} from "./operations.js";
import { transaction } from "./database.js";
import { editLot, editObjectFitting, editParking, expandRestaurant, foundRestaurant, getLayout, moveObject, paintFloor, placeObject, repairObject, sellObject, upsertWall } from "./layout-service.js";
import { worldShop, buyWorldItem } from "./world-shop.js";
import { lootOffers, decideLoot } from "./shift-loot.js";
import { equipInventoryItem, getInventoryCatalog, getInventoryState, purchaseInventoryItem, unequipInventoryItem, useInventoryItem } from "./inventory-service.js";
import type { LiveService } from "./live-service.js";
import { ApiError, type AuthenticatedAccount, type Database } from "./types.js";

const MAX_BODY_BYTES = 256 * 1024;

function send(res: ServerResponse, status: number, payload: unknown): void {
  const encoded = JSON.stringify(payload);
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "content-length": Buffer.byteLength(encoded),
    "cache-control": "no-store",
    "x-content-type-options": "nosniff",
  });
  res.end(encoded);
}

async function readBody(req: IncomingMessage): Promise<Record<string, unknown>> {
  let size = 0;
  const chunks: Buffer[] = [];
  for await (const chunk of req) {
    const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
    size += buffer.length;
    if (size > MAX_BODY_BYTES) throw new ApiError(413, "Request body is too large.");
    chunks.push(buffer);
  }
  if (!chunks.length) return {};
  try {
    const parsed = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("object expected");
    return parsed as Record<string, unknown>;
  } catch {
    throw new ApiError(400, "Request body must be a JSON object.");
  }
}

function bearer(req: IncomingMessage): string {
  const authorization = String(req.headers.authorization ?? "");
  return authorization.startsWith("Bearer ") ? authorization.slice(7).trim() : "";
}

import {practice} from "./practice.js";
import {training,train} from "./training.js";
import {skillWeb,specialize} from "./mastery.js";
import {getCrew,manageCrew} from "./crew.js";

function characterLook(character:any,accessories:string[]) {
  return {accessories,creator:character.creator_json ? JSON.parse(character.creator_json) : null,
    outfit:character.outfit,primaryColor:character.primary_color,secondaryColor:character.secondary_color,
    skinTone:character.skin_tone,hairStyle:character.hair_style,hairColor:character.hair_color};
}

function roster(db:Database,registry:ContentRegistry,account:AuthenticatedAccount) {
  const wallet=db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?").get(account.id)!;
  const characters=db.prepare("SELECT * FROM characters WHERE account_id=? ORDER BY created_at,rowid").all(account.id)
    .map(row=>{
      const id=String(row.id),roleId=String(row.active_role_id);
      return {id,name:row.name,level:row.level,xp:row.xp,roleId,activeRoleId:roleId,
        appearance:characterLook(row,styleShop(db,id,roleId,false).equipped),
        homeRegionId:row.home_region_id,starter:training(db,registry,id).starter};
    });
  return {selectedId:account.characterId,cashCents:wallet.cash_cents,characters};
}

function characterPayload(db: Database, registry: ContentRegistry, account: AuthenticatedAccount): Record<string, unknown> {
  const character = db.prepare("SELECT * FROM characters WHERE id = ?").get(account.characterId) as any;
  const attributes = db.prepare("SELECT attribute_id AS attributeId, value, potential FROM character_attributes WHERE character_id = ? ORDER BY attribute_id").all(account.characterId);
  const roleProgress = db.prepare("SELECT role_id AS roleId, level, xp, tasks_completed AS tasksCompleted, failures_recovered AS failuresRecovered FROM role_progress WHERE character_id = ? ORDER BY role_id").all(account.characterId);
  const skills = db.prepare("SELECT role_id AS roleId, skill_id AS skillId, unlocked_at AS unlockedAt FROM skill_unlocks WHERE character_id = ? ORDER BY unlocked_at").all(account.characterId);
  const chooseTeam=!!db.prepare("SELECT 1 FROM starting_builds s LEFT JOIN career_paths p ON s.character_id=p.character_id WHERE s.character_id=? AND p.character_id IS NULL").get(account.characterId);
  const shop=styleShop(db,account.characterId,character.active_role_id,chooseTeam);
  return {
    id: character.id,
    name: character.name,
    level: character.level,
    xp: character.xp,
    cashCents: character.cash_cents,
    reputation: character.reputation,
    skillPoints: character.skill_points,
    homeCountryId: character.home_country_id,
    startingCar: startingCar(db,registry,account.characterId),
    firstCars: previewCars(db,registry,account.characterId),
    newCharacterCars: previewNewCars(registry,character.cash_cents,nextLineupSeed(db,account)),
    draftRevision: draftRevision(db,account.characterId),
    activeRoleId: character.active_role_id,
    homeRegionId: character.home_region_id,
    appearance:characterLook(character,shop.equipped),
    styleShop:shop,
    attributes,
    roleProgress,
    unlockedSkills: skills,
    training:training(db,registry,account.characterId),
    chooseTeam,
    web:skillWeb(db,registry,account.characterId),
    personalUpkeep:personalUpkeep(db,registry,account.characterId),
    recommendedRoles: registry.content.roles.filter((role) => role.kind === "base").map((role) => {
      let score = 0;
      let total = 0;
      for (const attribute of attributes as any[]) {
        const weight = role.attributeWeights[attribute.attributeId] ?? 0;
        score += attribute.value * weight;
        total += weight;
      }
      return { roleId: role.id, fit: total ? Math.round(score / total) : 50 };
    }).sort((a, b) => b.fit - a.fit),
  };
}

function updateAppearance(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, body: Record<string, unknown>): Record<string, unknown> {
  const color = (value: unknown, fallback: string): string => /^#[0-9A-Fa-f]{6}$/.test(String(value ?? "")) ? String(value) : fallback;
  const current = db.prepare("SELECT * FROM characters WHERE id = ?").get(account.characterId) as any;
  const update = body.creator === undefined ? null : creatorPatch(body.creator);
  if (update) assertStyleOwnership(db,account.characterId,JSON.parse(update.record));
  if (update) body = { ...body, ...update };
  const outfit = registry.content.appearance.outfitSilhouettes.includes(String(body.outfit)) ? String(body.outfit) : current.outfit;
  const primary = color(body.primaryColor, current.primary_color);
  const secondary = color(body.secondaryColor, current.secondary_color);
  const skinTone = color(body.skinTone, current.skin_tone);
  const hairColor = color(body.hairColor, current.hair_color);
  const hairStyle = String(body.hairStyle ?? current.hair_style).replace(/[^a-z0-9-]/gi, "").slice(0, 24) || current.hair_style;
  if (!update && body.hairStyle!==undefined && /^cut-/i.test(hairStyle))
    throw new ApiError(400,"Choose numbered hairstyles in the creator.");
  const previous = current.creator_json && JSON.parse(current.creator_json);
  const record = update?.record ?? (previous ? JSON.stringify({ ...previous, primary: primary.slice(1), secondary: secondary.slice(1), hair_primary: hairColor.slice(1) }) : null);
  db.prepare("UPDATE characters SET outfit = ?, primary_color = ?, secondary_color = ?, skin_tone = ?, hair_style = ?, hair_color = ?, creator_json = ? WHERE id = ?")
    .run(outfit, primary, secondary, skinTone, hairStyle, hairColor, record, account.characterId);
  return characterPayload(db, registry, account);
}

function unlockSkill(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, body: Record<string, unknown>): Record<string, unknown> {
  const roleId = String(body.roleId ?? "");
  const skillId = String(body.skillId ?? "");
  const role = registry.roleById.get(roleId);
  const skill = role?.skills.find((entry) => entry.id === skillId);
  if (!role || !skill) throw new ApiError(404, "Skill node not found for that role.");
  if (db.prepare("SELECT 1 FROM skill_unlocks WHERE character_id = ? AND skill_id = ?").get(account.characterId, skillId)) throw new ApiError(409, "That skill is already unlocked.");
  if (skill.requires && !db.prepare("SELECT 1 FROM skill_unlocks WHERE character_id = ? AND skill_id = ?").get(account.characterId, skill.requires)) throw new ApiError(409, "Unlock the prerequisite first.");
  const character = db.prepare("SELECT skill_points FROM characters WHERE id = ?").get(account.characterId) as any;
  if (character.skill_points < skill.cost) throw new ApiError(409, "You do not have enough skill points.");
  db.exec("BEGIN IMMEDIATE");
  try {
    db.prepare("UPDATE characters SET skill_points = skill_points - ? WHERE id = ?").run(skill.cost, account.characterId);
    db.prepare("INSERT INTO skill_unlocks (character_id, role_id, skill_id, unlocked_at) VALUES (?, ?, ?, ?)").run(account.characterId, roleId, skillId, Date.now());
    db.exec("COMMIT");
  } catch (error) {
    db.exec("ROLLBACK");
    throw error;
  }
  return { roleId, skillId, remainingSkillPoints: character.skill_points - skill.cost };
}

export function createHttpServer(db: Database, registry: ContentRegistry, live: LiveService, localControl?: { token: string; shutdown: () => void },
  rehearsal?: (account:AuthenticatedAccount,body:Record<string,unknown>)=>unknown) {
  return createServer(async (req, res) => {
    const requestId = randomUUID();
    res.setHeader("x-rro-request-id", requestId);
    try {
      const url = new URL(req.url ?? "/", "http://local.rro");
      const method = req.method ?? "GET";
      live.updateCalendar();
      if (method === "GET" && url.pathname === "/health") return send(res, 200, { ok: true, protocol: registry.manifest.protocol, schemaVersion: registry.manifest.schemaVersion, contentHash: registry.manifest.contentHash, uptimeSeconds: Math.floor(process.uptime()) });
      if (method === "POST" && url.pathname === "/v1/local-admin/shutdown") {
        const remote = String(req.socket.remoteAddress ?? "");
        const loopback = remote === "127.0.0.1" || remote === "::1" || remote === "::ffff:127.0.0.1";
        const supplied = String(req.headers["x-rro-control-token"] ?? "");
        if (!localControl || !loopback || supplied.length < 32 || supplied !== localControl.token) throw new ApiError(403, "Local server control authorization failed.");
        send(res, 202, { ok: true, message: "Graceful shutdown accepted." });
        setImmediate(localControl.shutdown);
        return;
      }
      if (method === "POST" && url.pathname === "/v1/auth/signup") return send(res, 201, signup(db, registry, await readBody(req)));
      if (method === "POST" && url.pathname === "/v1/auth/login") return send(res, 200, login(db, await readBody(req)));
      if (method === "POST" && url.pathname === "/v1/auth/logout") {
        const leaving=authenticateRequest(db,req);
        for (const p of db.prepare("SELECT service_shift_id FROM shift_presences WHERE character_id=? AND left_at IS NULL").all(leaving.characterId))
          live.leave(leaving,String(p.service_shift_id));
        logout(db, bearer(req));
        return send(res, 200, { ok: true });
      }
      if (method === "GET" && url.pathname === "/v1/content/manifest") return send(res, 200, registry.manifest);

      const account = authenticateRequest(db, req);
      if(method==="GET" && url.pathname==="/v1/characters")return send(res,200,roster(db,registry,account));
      if(method==="POST" && url.pathname==="/v1/characters/select"){
        const {id}=await readBody(req);
        if(typeof id!=="string" || !id) throw new ApiError(400,"Choose a character.");
        selectCharacter(db,account,bearer(req),id);
        return send(res,200,{ok:true});
      }
      if(rehearsal && method==="POST" && url.pathname==="/v1/rehearsal")
        return send(res,200,rehearsal(account,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/character/practice")
        return send(res,200,practice(db,registry,account.characterId,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/character/specialize")
        return send(res,200,{...specialize(db,registry,account.characterId,await readBody(req)),training:training(db,registry,account.characterId)});
      if(method==="POST" && url.pathname==="/v1/character/train")
        return send(res,200,train(db,registry,account.characterId,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/character/checkout"){
        const draft=await readBody(req);
        checkout(db,registry,account,bearer(req),draft,(target,creator)=>updateAppearance(db,registry,target,{creator}));
        return send(res,200,{ok:true});
      }
      if(method==="POST" && url.pathname==="/v1/character/starting-car"){
        buyStartingCar(db,registry,account.characterId,await readBody(req));
        return send(res,200,characterPayload(db,registry,account));
      }
      if(method==="POST" && url.pathname==="/v1/character/style-shop"){
        const input=await readBody(req);
        transaction(db,()=>changeStyle(db,account.characterId,input));
        return send(res,200,characterPayload(db,registry,account));
      }
      if(url.pathname==="/v1/crew"){
        if(method==="GET")return send(res,200,getCrew(db,registry,account.characterId));
        if(method==="POST"){
          const input=await readBody(req);
          requireStartingCar(db,account.characterId);
          return send(res,200,manageCrew(db,registry,account.characterId,input));
        }
      }
      if(method==="POST" && url.pathname==="/v1/career/reset")
        return send(res,200,startOver(db,registry,account.characterId,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/career/acknowledge"){
        db.prepare("UPDATE careers SET notice='' WHERE character_id=?").run(account.characterId);
        return send(res,200,{ok:true});
      }
      if (url.pathname === "/v1/character/world-shop") {
        if (method === "GET") return send(res,200,worldShop(db,registry,account));
        if (method === "POST") {
          assertCanShop(db,account.characterId);
          return send(res,200,buyWorldItem(db,registry,account,await readBody(req)));
        }
      }
      if (method === "POST" && url.pathname === "/v1/character/loot")
        return send(res,200,decideLoot(db,registry,account,await readBody(req)));
      if (method === "GET" && url.pathname === "/v1/bootstrap") {
        const ownedRestaurants = db.prepare("SELECT id, name, region_id AS regionId, rating, sanitation, treasury_cents AS treasuryCents FROM restaurants WHERE owner_character_id = ? AND status = 'active'").all(account.characterId);
        const employment = db.prepare("SELECT e.id, e.restaurant_id AS restaurantId, e.region_id AS regionId, e.role_id AS roleId, e.status, e.hired_at AS hiredAt, r.name AS restaurantName, r.rating, r.sanitation FROM employments e JOIN restaurants r ON r.id = e.restaurant_id WHERE e.character_id = ? AND e.status = 'active'").get(account.characterId) as any ?? null;
        const offers=lootOffers(db,registry,account.characterId);
        return send(res, 200, { protocol: "rro.v1", account, worldShop:worldShop(db,registry,account), lootOffers:offers, loot:offers[0]??null, career:careerStatus(db,account.characterId),opening:ownedRestaurants.length?schedule(db,String(ownedRestaurants[0]!.id)):null,character: characterPayload(db, registry, account), inventory: getInventoryState(db, account), content: registry.content, plots:generatePlots(account.characterId), contentManifest: registry.manifest, world: live.listWorld(), ownedRestaurants, employment, realtimePath: "/v1/realtime" });
      }
      if (method === "POST" && url.pathname === "/v1/character/garage") {
        const input=await readBody(req);
        if(String(input.action)==="buy")assertCanShop(db,account.characterId);
        return send(res,200,garage(db,registry,account,input));
      }
      if (method === "POST" && url.pathname === "/v1/restaurant/supplier") return send(res, 200, supplier(db,registry,account,await readBody(req)));
      if (method === "PATCH" && url.pathname === "/v1/character/appearance") return send(res, 200, updateAppearance(db, registry, account, await readBody(req)));
      if (method === "POST" && url.pathname === "/v1/character/skills/unlock") {
        if(training(db,registry,account.characterId).starter)throw new ApiError(409,"Finish your starting build before training.");
        return send(res, 200, unlockSkill(db, registry, account, await readBody(req)));
      }
      if (method === "GET" && url.pathname === "/v1/character/inventory") return send(res, 200, getInventoryState(db, account));
      if (method === "GET" && url.pathname === "/v1/character/inventory/catalog") return send(res, 200, getInventoryCatalog(db, registry, account));
      if (method === "POST" && ["/v1/character/inventory/purchase","/v1/character/inventory/equip"].includes(url.pathname)) {
        const input=await readBody(req);
        assertCanShop(db,account.characterId);
        if (url.pathname.endsWith("/purchase")) return send(res, 201, purchaseInventoryItem(db, registry, account, input));
        return send(res, 200, equipInventoryItem(db, registry, account, input));
      }
      if (method === "POST" && url.pathname === "/v1/character/inventory/unequip") return send(res, 200, unequipInventoryItem(db, registry, account, await readBody(req)));
      if (method === "POST" && url.pathname === "/v1/character/inventory/use") return send(res, 200, useInventoryItem(db, registry, account, await readBody(req)));
      if (method === "POST" && url.pathname === "/v1/character/set-region") {
        const body = await readBody(req);
        const regionId = String(body.regionId ?? "");
        const character = db.prepare("SELECT home_region_id FROM characters WHERE id = ?").get(account.characterId) as any;
        if (character.home_region_id) throw new ApiError(409, "Home region is already set.");
        const region = db.prepare("SELECT id FROM regions WHERE id = ?").get(regionId);
        if (!region) throw new ApiError(404, "Region not found.");
        db.prepare("UPDATE characters SET home_region_id = ? WHERE id = ?").run(regionId, account.characterId);
        return send(res, 200, { ok: true, regionId });
      }
      if (method === "GET" && url.pathname === "/v1/character/employment") {
        const employment = db.prepare("SELECT e.id, e.restaurant_id AS restaurantId, e.region_id AS regionId, e.role_id AS roleId, e.status, e.hired_at AS hiredAt, r.name AS restaurantName, r.rating, r.sanitation FROM employments e JOIN restaurants r ON r.id = e.restaurant_id WHERE e.character_id = ? AND e.status = 'active'").get(account.characterId) ?? null;
        return send(res, 200, { employment });
      }
      if (method === "POST" && url.pathname === "/v1/character/quit-job") {
        const active = db.prepare("SELECT id,restaurant_id FROM employments WHERE character_id = ? AND status = 'active'").get(account.characterId) as any;
        if (!active) throw new ApiError(404, "No active employment.");
        transaction(db,()=>{
          db.prepare("UPDATE employments SET status = 'quit', quit_at = ? WHERE id = ?").run(Date.now(), active.id);
          db.prepare("UPDATE crew_members SET ready_until=0 WHERE character_id=?").run(account.characterId);
          if(db.prepare(`SELECT 1 FROM personal_vehicles v WHERE character_id=? AND parked_at=?
            AND NOT EXISTS(SELECT 1 FROM personal_trips WHERE character_id=v.character_id)`).get(account.characterId,active.restaurant_id))
            depart(db,account.characterId);
        });
        return send(res, 200, { ok: true });
      }
      if (method === "GET" && url.pathname === "/v1/world") return send(res, 200, live.listWorld());
      if (method === "GET" && url.pathname === "/v1/shifts") return send(res, 200, { shifts: live.listShifts(url.searchParams.get("regionId") ?? undefined) });
      if (method === "POST" && url.pathname === "/v1/restaurants") {
        const input=await readBody(req);
        requireStartingCar(db,account.characterId);
        if(input.ownerOptIn!==true || typeof input.plotId!=="string")throw new ApiError(400,"Choose a property and opt into ownership.");
        return send(res,201,foundRestaurant(db,registry,account,input));
      }

      let match = url.pathname.match(/^\/v1\/regions\/([^/]+)\/restaurants$/);
      if (method === "GET" && match) {
        // The map needs the rating but not the underlying upkeep and repair ledger.
        const restaurants = live.listRestaurants(decodeURIComponent(match[1]!)).map(({ furnitureEffects, ...summary }) => summary);
        return send(res, 200, { restaurants });
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)$/);
      if (method === "GET" && match) return send(res, 200, live.getRestaurant(decodeURIComponent(match[1]!)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/crew$/);
      if (method === "GET" && match) return send(res, 200, live.crewBoard(account,decodeURIComponent(match[1]!)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/apply$/);
      if (method === "POST" && match) {
        const restaurantId = decodeURIComponent(match[1]!);
        const body = await readBody(req);
        const roleId = String(body.roleId ?? "");
        const role = registry.roleById.get(roleId);
        if (!role || role.employmentMode !== "job") throw new ApiError(400, "Choose a valid employable role.");
        const restaurant = db.prepare("SELECT id, region_id, is_npc FROM restaurants WHERE id = ? AND status = 'active'").get(restaurantId) as any;
        if (!restaurant) throw new ApiError(404, "Restaurant not found.");
        const existing = db.prepare("SELECT id FROM employments WHERE character_id = ? AND status = 'active'").get(account.characterId) as any;
        if (existing) throw new ApiError(409, "Quit your current job first.");
        const prior = db.prepare("SELECT id FROM employments WHERE character_id = ? AND restaurant_id = ?").get(account.characterId, restaurantId) as any;
        const id = prior?.id ?? randomUUID();
        const now = Date.now();
        transaction(db, () => {
          if (prior) {
            db.prepare("UPDATE employments SET region_id = ?, role_id = ?, status = 'active', hired_at = ?, quit_at = NULL WHERE id = ?")
              .run(restaurant.region_id, roleId, now, id);
          } else {
            db.prepare("INSERT INTO employments (id, character_id, restaurant_id, region_id, role_id, hired_at) VALUES (?, ?, ?, ?, ?, ?)")
              .run(id, account.characterId, restaurantId, restaurant.region_id, roleId, now);
          }
        });
        const employment = db.prepare("SELECT e.id, e.restaurant_id AS restaurantId, e.region_id AS regionId, e.role_id AS roleId, e.status, e.hired_at AS hiredAt, r.name AS restaurantName, r.rating, r.sanitation FROM employments e JOIN restaurants r ON r.id = e.restaurant_id WHERE e.id = ?").get(id);
        return send(res, 201, { employment });
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout$/);
      if (method === "GET" && match) return send(res, 200, getLayout(db, registry, decodeURIComponent(match[1]!)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/lot$/);
      if(method==="POST"&&match)return send(res,200,editLot(db,registry,account,decodeURIComponent(match[1]!),await readBody(req)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/parking$/);
      if (method === "POST" && match) return send(res, 200, editParking(db,registry,account,decodeURIComponent(match[1]!),await readBody(req)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/floor$/);
      if (method === "PATCH" && match) return send(res, 200, paintFloor(db, registry, account, decodeURIComponent(match[1]!), await readBody(req)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/walls$/);
      if (method === "PUT" && match) return send(res, 200, upsertWall(db, registry, account, decodeURIComponent(match[1]!), await readBody(req)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/objects\/([^/]+)\/fitting$/);
      if (method === "POST" && match) return send(res, 200, editObjectFitting(db,registry,account,decodeURIComponent(match[1]!),decodeURIComponent(match[2]!),await readBody(req)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/objects$/);
      if (method === "POST" && match) return send(res, 201, placeObject(db, registry, account, decodeURIComponent(match[1]!), await readBody(req)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/objects\/([^/]+)$/);
      if (method === "PATCH" && match) return send(res, 200, moveObject(db, registry, account, decodeURIComponent(match[1]!), decodeURIComponent(match[2]!), await readBody(req)));
      if (method === "DELETE" && match) return send(res, 200, sellObject(db, registry, account, decodeURIComponent(match[1]!), decodeURIComponent(match[2]!)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/objects\/([^/]+)\/repair$/);
      if (method === "POST" && match) return send(res, 200, repairObject(db, registry, account, decodeURIComponent(match[1]!), decodeURIComponent(match[2]!)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/expand$/);
      if (method === "POST" && match) return send(res, 200, expandRestaurant(db, registry, account, decodeURIComponent(match[1]!), await readBody(req)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/shifts$/);
      if (method === "POST" && match) {
        const body=await readBody(req);
        return send(res,201,live.openShift(decodeURIComponent(match[1]!),account,1,body.hours??1));
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/menu$/);
      if (method==="GET" && match) return send(res,200,restaurantMenu(db,decodeURIComponent(match[1]!)));
      if (method==="POST" && match) return send(res,200,setMenu(db,decodeURIComponent(match[1]!),account.characterId,await readBody(req)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/schedule$/);
      if(method==="PUT" && match)return send(res,200,setSchedule(db,account,decodeURIComponent(match[1]!),await readBody(req)));
      match = url.pathname.match(/^\/v1\/shifts\/([^/]+)$/);
      if (method === "GET" && match) return send(res, 200, live.shiftSummary(decodeURIComponent(match[1]!)));
      match = url.pathname.match(/^\/v1\/shifts\/([^/]+)\/snapshot$/);
      if (method === "GET" && match) {
        const shiftId=decodeURIComponent(match[1]!);
        live.heartbeat(account,shiftId);
        return send(res,200,live.view(live.snapshot(shiftId),account.characterId));
      }
      match = url.pathname.match(/^\/v1\/shifts\/([^/]+)\/join$/);
      if (method === "POST" && match) return send(res, 200, live.join(account, decodeURIComponent(match[1]!), await readBody(req)));
      match = url.pathname.match(/^\/v1\/shifts\/([^/]+)\/leave$/);
      if (method === "POST" && match) { live.leave(account, decodeURIComponent(match[1]!)); return send(res, 200, { ok: true }); }

      throw new ApiError(404, "API route not found.");
    } catch (error) {
      const status = error instanceof ApiError ? error.status : 500;
      const message = error instanceof Error ? error.message : "Unexpected server error.";
      if (status >= 500) console.error(`[${requestId}]`, error);
      send(res, status, { error: { status, message, requestId } });
    }
  });
}
