import {employerClosure,employmentDetails} from "./npc-jobs.js";
import { worldBuild } from "./config.js";
import {hiringStatus,quitJob,withdrawApplications} from "./job-market.js";
import {houseDispensers} from "./bar-access.js";
import { generatePlots } from "./plots.js";
import { characterAttributes, roleFit } from "./attributes.js";
import {webEffects} from "./web-talents.js";
import { depart } from "./parking.js";
import {commute} from "./commute.js";
import {CITY_REVISION,businessAddress,cityHouses,cityRestaurant,cityBusinesses,getCity} from "./city-world.js";
import {cityGuestParking} from "./city-guest-parking.js";
import {cityDealers,cityPiers,cityServices} from "./city-services.js";
import {cityPlayer,cityPresence,leaveCity} from "./city-presence.js";
import {businessParcel} from "./property-sign.js";
import {energyShop} from "./energy-shop.js";
import {healthCare} from "./health-care.js";
import {condition} from "./vitals.js";
import {commitLayoutDraft,streetDiningRoom} from "./layout-service.js";
import {gzipSync} from "node:zlib";
import {fishing,fishingInventory,nearbyChests} from "./fishing.js";
import {sharedRide,rideNotice,withdrawRide} from "./shared-ride.js";
import {leaveStreet,streetPlayer,streetPresence,returnLocation} from "./street-presence.js";
import {exterior} from "./exterior.js";
import { garage, supplier } from "./supplier.js";
import {companyComputer,computerPermissions} from "./company-computer.js";
import { creatorPatch } from "./creator.js";
import {closet} from "./closet.js";
import {oncePerOrder} from "./commerce.js";
import {personalInventory,manageInventory} from "./personal-inventory.js";
import {buyStartingCar,requireStartingCar,startingCar,previewCars,previewNewCars,setupFee,CHARACTER_CREATION_CENTS} from "./starting-car.js";
import {checkout, draftRevision, finishMove, nextLineupSeed, startMove} from "./character-checkout.js";
import {assertCanShop, assertOutfitUnchanged, changeStyle, equippedStyles, styleShop} from "./style-shop.js";
import { restaurantMenu, setMenu, menuDraft } from "./menu.js";
import {menuRates} from "./menu-upkeep.js";
import {staffMenu} from "./staff-menu.js";
import {catalog} from "./menu-board.js";
import { orderProteins, proteinStock, starterBasket } from "./protein-stock.js";
import {audience,forecast} from "./menu-demand.js";
import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { randomUUID } from "node:crypto";
import type { ContentRegistry } from "./content.js";
import { authenticateSession, login, logout, signup, selectCharacter } from "./auth.js";
import {exportAccount} from "./account-export.js";
import {retireCharacter} from "./retirement.js";
import {careerStatus,startOver} from "./career.js";
import {wallet} from "./wallet.js";
import {personalCosts,personalUpkeep} from "./personal-upkeep.js";
import {schedule,setSchedule} from "./operations.js";
import { transaction } from "./database.js";
import { editLot, editObjectFitting, editParking, expandRestaurant, foundRestaurant, getLayout, moveObject, paintFloor, placeObject, repairObject, sellObject, upsertWall } from "./layout-service.js";
import { worldShop, bidWorldItem } from "./world-shop.js";
import { lootOffers, decideLoot } from "./shift-loot.js";
import {lastShiftReport} from "./shift-report.js";
import { equipInventoryItem, getInventoryCatalog, getInventoryState, purchaseInventoryItem, unequipInventoryItem, useInventoryItem } from "./inventory-service.js";
import type { LiveService } from "./live-service.js";
import { ApiError, type AuthenticatedAccount, type Database } from "./types.js";
import {playerError,reportLinkIssue} from "./server-errors.js";
import {serverTiming} from "./server-timing.js";
import {capacity,httpFamily} from "./capacity.js";
import {LocalPlayers} from "./local-players.js";
import {readNotepad,saveNotepad} from "./notepad.js";
import {WorldNotices} from "./world-notices.js";

const MAX_BODY_BYTES = 256 * 1024;
// An authenticated full rebuild may include 20 floors of 56×44 cells,
// walls and switches. Normal editor saves omit unchanged upper grids.
const MAX_HOME_BYTES = 24 * 1024 * 1024;

function send(res: ServerResponse, status: number, payload: unknown): void {
  const encoded = serverTiming.encode(payload);
  const bytes=Buffer.byteLength(encoded);
  capacity.network("httpOut",bytes);
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "content-length": bytes,
    "cache-control": "no-store",
    "x-content-type-options": "nosniff",
  });
  res.end(encoded);
}

function sendCompressed(req:IncomingMessage,res:ServerResponse,room:unknown){
  if(!/\bgzip\b/.test(req.headers["accept-encoding"]??""))return send(res,200,room);
  const data=gzipSync(serverTiming.encode(room),{level:1});
  capacity.network("httpOut",data.byteLength);
  res.writeHead(200,{"content-type":"application/json; charset=utf-8","content-length":data.byteLength,
    "content-encoding":"gzip","cache-control":"no-store","x-content-type-options":"nosniff"});
  return res.end(data);
}

async function parseBody(req: IncomingMessage,limit=MAX_BODY_BYTES): Promise<Record<string, unknown>> {
  let size = 0;
  const chunks: Buffer[] = [];
  for await (const chunk of req) {
    const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
    size += buffer.length;
    if (size > limit) throw new ApiError(413, "Request body is too large.");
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

import {training,train} from "./training.js";
import {household,hasPremiumPhone} from "./household.js";
import {regionalTime,SERVICE_ZONES} from "./regional-time.js";
import {restaurantWeather,streetWeather} from "./restaurant-weather.js";
import {deviceCatalog,deviceProfile} from "./personal-devices.js";
import {phone} from "./phone.js";
import {PHOTO_BODY_LIMIT} from "./phone-social.js";
import {cityResidenceUpdate,housingCheckout,furnitureProgress,housing,housingOptions,housingParcels,housingSummary} from "./housing.js";
import {Parlor} from "./parlor.js";
import {accessibleHomes,visitDirectory,homeVisit} from "./home-visits.js";
import {compactHomePlan} from "./home-layout.js";
import {characterLook} from "./character-look.js";
import {maxLevel,skillWeb,specialize} from "./mastery.js";
import {bonusHistory} from "./service-bonus.js";
import {diningBuff} from "./dining-xp.js";
import {getCrew,manageCrew} from "./crew.js";
import {npcStaffSettings,setNpcStaff} from "./npc-staff.js";
import {lastPay,setWages,wageSettings} from "./payroll.js";

function sendHome(req:IncomingMessage,res:ServerResponse,payload:ReturnType<typeof housing>|ReturnType<typeof homeVisit>){
  const data="data" in payload?payload.data:payload;
  if(req.headers["x-rro-home-format"]==="finish-runs"&&data&&"home" in data&&data.home){
    const packed={...data,home:{...data.home,layout:compactHomePlan(data.home.layout)}};
    return send(res,200,"data" in payload?{...payload,data:packed}:packed);
  }
  return send(res,200,payload);
}

function roster(db:Database,registry:ContentRegistry,account:AuthenticatedAccount) {
  const {streak,balance,accountCents}=careerStatus(db,account.characterId);
  const characters=db.prepare("SELECT * FROM characters WHERE account_id=? AND retired_period IS NULL ORDER BY created_at,rowid").all(account.id)
    .map(row=>{
      const id=String(row.id),roleId=String(row.active_role_id);
      return {id,name:row.name,level:row.level,xp:row.xp,skillPoints:row.skill_points,roleId,activeRoleId:roleId,
        streak,balance,sharedCents:accountCents,cashCents:accountCents,
        appearance:characterLook(row,equippedStyles(db,id)),
        upkeepCents:personalCosts(db,registry,id).totalCents,
        homeRegionId:row.home_region_id,starter:training(db,registry,id).starter};
    });
  return {selectedId:account.characterId,cashCents:accountCents,sharedCents:accountCents,accountCents,streak,newCharacterFeeCents:CHARACTER_CREATION_CENTS,characters};
}

function characterPayload(db: Database, registry: ContentRegistry, account: AuthenticatedAccount): Record<string, unknown> {
  const character = db.prepare("SELECT * FROM characters WHERE id = ?").get(account.characterId) as any;
  const effects=webEffects(db,account.characterId);
  const attributes = characterAttributes(db, account.characterId,effects);
  const roleProgress = db.prepare("SELECT role_id AS roleId, level, xp, tasks_completed AS tasksCompleted, failures_recovered AS failuresRecovered FROM role_progress WHERE character_id = ? ORDER BY role_id").all(account.characterId);
  const skills = db.prepare("SELECT role_id AS roleId, skill_id AS skillId, ranks, unlocked_at AS unlockedAt FROM skill_unlocks WHERE character_id = ? ORDER BY unlocked_at").all(account.characterId);
  const path=db.prepare("SELECT p.choice FROM starting_builds s LEFT JOIN career_paths p USING(character_id) WHERE s.character_id=?").get(account.characterId);
  const chooseTeam=path?.choice===null;
  const shop=styleShop(db,account.characterId,character.active_role_id,chooseTeam);
  const build=training(db,registry,account.characterId,attributes);
  const commute=startingCar(db,registry,account.characterId);
  const funds=wallet(db,account.characterId);
  return {
    id: character.id,
    name: character.name,
    level: character.level,
    levelCap:maxLevel(registry),
    dailyBonuses:bonusHistory(db,account.characterId),
    diningBonus:diningBuff(db,account.characterId,Date.now()),
    xp: character.xp,
    ...funds,
    reputation: character.reputation,
    skillPoints: character.skill_points,
    homeCountryId: character.home_country_id,
    ...deviceProfile(db,account.characterId),
    starterDevices:deviceCatalog(0,true),
    creationFeeCents:build.starter || commute.pending ? setupFee(db,account.characterId) : 0,
    newCharacterFeeCents:CHARACTER_CREATION_CENTS,
    startingCar: commute,
    movingIn:path?.choice==="moving",
    firstCars: previewCars(db,registry,account.characterId),
    newCharacterCars: previewNewCars(registry,funds.sharedCents-CHARACTER_CREATION_CENTS,nextLineupSeed(db,account)),
    draftRevision: draftRevision(db,account.characterId),
    activeRoleId: character.active_role_id,
    homeRegionId: character.home_region_id,
    appearance:characterLook(character,shop.equipped),
    styleShop:shop,
    attributes,
    webEffects:effects,
    roleProgress,
    unlockedSkills: skills,
    training:build,
    chooseTeam,
    web:skillWeb(db,registry,account.characterId),
    personalUpkeep:personalUpkeep(db,registry,account.characterId),
    recommendedRoles: registry.content.roles.filter(role => role.kind === "base")
      .map(role => ({ roleId: role.id, fit: roleFit(role, attributes) })).sort((a, b) => b.fit - a.fit),
  };
}

function updateAppearance(db: Database, registry: ContentRegistry, account: AuthenticatedAccount, body: Record<string, unknown>): Record<string, unknown> {
  const color = (value: unknown, fallback: string): string => /^#[0-9A-Fa-f]{6}$/.test(String(value ?? "")) ? String(value) : fallback;
  const current = db.prepare("SELECT * FROM characters WHERE id = ?").get(account.characterId) as any;
  const update = body.creator === undefined ? null : creatorPatch(body.creator);
  if (update) assertOutfitUnchanged(current.creator_json,JSON.parse(update.record));
  if (update) body = { ...body, ...update };
  const outfit = registry.content.appearance.outfitSilhouettes.includes(String(body.outfit)) ? String(body.outfit) : current.outfit;
  if(outfit!==current.outfit)throw new ApiError(403,"Change clothes at a wardrobe.");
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

export function createHttpServer(db: Database, registry: ContentRegistry, live: LiveService, localControl?: { token: string; shutdown: () => void },
  rehearsal?: (account:AuthenticatedAccount,body:Record<string,unknown>)=>unknown) {
  const parlor=new Parlor(db,registry.startingCashCents);
  const build = worldBuild();
  const localPlayers=new LocalPlayers(db,live);
  const notices=new WorldNotices(live,localControl?.shutdown);
  return createServer(async (req, res) => {
    const started=performance.now();
    const requestId = randomUUID();
    res.setHeader("x-rro-request-id", requestId);
    try {
      const url = new URL(req.url ?? "/", "http://local.rro");
      const method = req.method ?? "GET";
      live.updateCalendar();
      if (method === "GET" && url.pathname === "/health") return send(res, 200, { ok: true, build, protocol: registry.manifest.protocol, schemaVersion: registry.manifest.schemaVersion, contentHash: registry.manifest.contentHash, uptimeSeconds: Math.floor(process.uptime()) });
      if (url.pathname.startsWith("/v1/local-admin/")) {
        const remote = String(req.socket.remoteAddress ?? "");
        const loopback = remote === "127.0.0.1" || remote === "::1" || remote === "::ffff:127.0.0.1";
        const supplied = String(req.headers["x-rro-control-token"] ?? "");
        if (!localControl || !loopback || supplied.length < 32 || supplied !== localControl.token) throw new ApiError(403, "Local server control authorization failed.");
        if(method==="GET" && url.pathname==="/v1/local-admin/players")return send(res,200,{players:localPlayers.list()});
        if(method==="GET" && url.pathname==="/v1/local-admin/accounts")return send(res,200,localPlayers.accounts(url.searchParams.get("search")??"",Number(url.searchParams.get("page")??0)));
        if(method==="POST" && url.pathname==="/v1/local-admin/player-action")return send(res,200,localPlayers.action(await parseBody(req,4096)));
        if(method==="GET" && url.pathname==="/v1/local-admin/notices")return send(res,200,notices.state());
        if(method==="POST" && url.pathname==="/v1/local-admin/announce")return send(res,200,notices.announce(await parseBody(req,4096)));
        if(method==="POST" && url.pathname==="/v1/local-admin/restart")return send(res,200,notices.schedule(await parseBody(req,4096)));
        if(method==="POST" && url.pathname==="/v1/local-admin/cancel-restart")return send(res,200,notices.cancel());
        if(method==="POST" && url.pathname==="/v1/local-admin/shutdown"){
          send(res, 202, { ok: true, message: "Graceful shutdown accepted." });
          setImmediate(localControl.shutdown);
          return;
        }
        throw new ApiError(404,"Unknown local administration endpoint.");
      }
      if (method === "POST" && url.pathname === "/v1/auth/signup") return send(res, 201, signup(db, registry, await parseBody(req)));
      if (method === "POST" && url.pathname === "/v1/auth/login") return send(res, 200, login(db, await parseBody(req)));
      if (method === "POST" && url.pathname === "/v1/auth/logout") {
        const {account:leaving,sessionId:leavingSession}=authenticateSession(db,bearer(req));
        for (const p of db.prepare("SELECT service_shift_id FROM shift_presences WHERE character_id=? AND left_at IS NULL").all(leaving.characterId))
          live.leave(leaving,String(p.service_shift_id));
        leaveStreet(db,leaving.characterId);
        leaveCity(db,leaving.characterId,leavingSession);
        withdrawRide(db,leaving.characterId);
        logout(db, bearer(req));
        return send(res, 200, { ok: true });
      }
      if (method === "GET" && url.pathname === "/v1/content/manifest") return send(res, 200, registry.manifest);

      const {account,sessionId}=authenticateSession(db,bearer(req));
      // A character can be switched or deleted while a request is arriving.
      // Never apply a queued action to a retired character or its replacement.
      function verifyCharacter(){
        const current=authenticateSession(db,bearer(req));
        if(current.sessionId!==sessionId||current.account.characterId!==account.characterId)
          throw new ApiError(409,"Your character changed. Reopen this screen.");
      }
      async function readBody(request:IncomingMessage,limit=MAX_BODY_BYTES){
        const body=await parseBody(request,limit);
        verifyCharacter();
        return body;
      }
      if(method==="POST" && url.pathname==="/v1/character/check-in")return send(res,200,{...localPlayers.checkIn(account,await readBody(req,2048)),notices:notices.state()});
      if(method==="GET" && url.pathname==="/v1/world/notices")return send(res,200,notices.state());
      if(method==="GET" && url.pathname==="/v1/character/notepad")return send(res,200,readNotepad(db,account.characterId));
      if(method==="PUT" && url.pathname==="/v1/character/notepad")return send(res,200,saveNotepad(db,account.characterId,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/account/export"){
        if(url.search)throw new ApiError(400,"Use the signed-in account for this export.");
        const body=await readBody(req,256);
        return send(res,200,exportAccount(db,account,sessionId,body));
      }
      if(method==="GET" && url.pathname==="/v1/characters")return send(res,200,roster(db,registry,account));
      if((method==="GET"||method==="POST")&&url.pathname==="/v1/character/energy")
        return send(res,200,energyShop(db,account.characterId,sessionId,method==="GET"?{action:"view"}:await readBody(req,2048)));
      if((method==="GET"||method==="POST")&&url.pathname==="/v1/character/vitals")
        return send(res,200,healthCare(db,registry,account.characterId,sessionId,method==="GET"?{action:"view"}:await readBody(req,1024)));
      if(method==="GET" && url.pathname==="/v1/character/forecast"){
        if(!hasPremiumPhone(db,account.characterId))throw new ApiError(403,"Upgrade your phone to see the forecast.");
        const region=url.searchParams.get("region")??"";
        if(!Object.hasOwn(SERVICE_ZONES,region))throw new ApiError(400,"Choose a district.");
        const now=Date.now();
        const hours=Array.from({length:5},(_,i)=>{
          const at=i?Math.floor(now/3600000+i)*3600000:now;
          return {time:regionalTime(region,at).localTime,...restaurantWeather(region,at)};
        });
        return send(res,200,{region,hours});
      }
      if(method==="POST" && url.pathname==="/v1/character/phone")
        return send(res,200,phone(db,account.characterId,await readBody(req),Date.now(),
          (id,kind)=>live.emit("phone-update",id,kind)));
      if(method==="POST" && url.pathname==="/v1/character/phone/photo"){
        const input=await readBody(req,PHOTO_BODY_LIMIT);
        if(input.action!=="post" && input.action!=="save")throw new ApiError(400,"Choose how to save this photo.");
        return send(res,200,phone(db,account.characterId,input));
      }
      if(method==="POST" && url.pathname==="/v1/characters/delete"){
        const selected=retireCharacter(db,account,bearer(req),await readBody(req),registry);
        return send(res,200,roster(db,registry,selected));
      }
      if(method==="POST" && url.pathname==="/v1/characters/select"){
        const {id}=await readBody(req);
        if(typeof id!=="string" || !id) throw new ApiError(400,"Choose a character.");
        selectCharacter(db,account,bearer(req),id);
        return send(res,200,{ok:true});
      }
      if(rehearsal && method==="POST" && url.pathname==="/v1/rehearsal")
        return send(res,200,rehearsal(account,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/character/practice")
        return send(res,200,live.practice(account,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/character/specialize"){
        const result=specialize(db,registry,account.characterId,await readBody(req));
        const effects=webEffects(db,account.characterId);
        const attributes=characterAttributes(db,account.characterId,effects);
        return send(res,200,{...result,levelCap:maxLevel(registry),training:training(db,registry,account.characterId,attributes),attributes,webEffects:effects});
      }
      if(method==="POST" && url.pathname==="/v1/character/train")
        return send(res,200,train(db,registry,account.characterId,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/character/checkout"){
        const draft=await readBody(req);
        checkout(db,registry,account,bearer(req),draft,(target,creator)=>updateAppearance(db,registry,target,{creator}));
        return send(res,200,{ok:true});
      }
      if(method==="POST" && (url.pathname==="/v1/character/starting-car"||url.pathname==="/v1/character/starting-home")){
        const input=await readBody(req);
        const id=account.characterId;
        if(url.pathname.endsWith("/starting-home")){
          finishMove(db,id,input);
          return send(res,200,{ok:true});
        }
        transaction(db,()=>{
          if(input.enterWorld===true && input.revision!==draftRevision(db,id))
            throw new ApiError(409,"Your character changed. Reopen the dealership.");
          buyStartingCar(db,registry,id,input);
          if(input.enterWorld===true)startMove(db,id); // Also resume pre-world offers.
        });
        return send(res,200,characterPayload(db,registry,account));
      }
      if(method==="POST" && url.pathname==="/v1/character/style-shop"){
        const input=await readBody(req);
        transaction(db,()=>changeStyle(db,account.characterId,input));
        return send(res,200,characterPayload(db,registry,account));
      }
      if(method==="GET" && url.pathname==="/v1/exterior")
        return send(res,200,exterior(db,account.characterId,url.searchParams.get("kind"),url.searchParams.get("id")));
      if(method==="POST" && url.pathname==="/v1/exterior"){
        const body=await readBody(req);
        return send(res,200,exterior(db,account.characterId,body.kind,body.id,body,undefined,sessionId));
      }
      if(method==="POST" && url.pathname==="/v1/fishing")
        return send(res,200,fishing(db,account.characterId,sessionId,await readBody(req,4096)));
      if(method==="GET" && url.pathname==="/v1/commute/parcel"){
        const cell=url.searchParams.get("cell")??"";
        return send(res,200,businessParcel(db,url.searchParams.get("regionId")??"",/^\d+$/.test(cell)?Number(cell):undefined));
      }
      if(method==="GET" && url.pathname==="/v1/city/map"){
        // An indoor phone needs the same streets and front doors without
        // starting another journey, moving a car or opening a live room.
        const region=url.searchParams.get("regionId")??"",now=Date.now();
        const city=getCity(region);
        const {commercial,walks}=cityBusinesses(db,region,now);
        const {homes}=cityResidenceUpdate(db,region,account.characterId,now,undefined);
        const project={...city,walks,services:cityServices(db,region),piers:cityPiers(city),dealers:cityDealers(db,region)};
        return sendCompressed(req,res,{project,commercial,homes,houses:{manors:cityHouses.manors}});
      }
      if(method==="POST" && url.pathname==="/v1/city"){
        const body=await readBody(req);
        const region=String(body.regionId??""),id=account.characterId,now=Date.now();
        const city=getCity(region);
        const destination=body.action==="start"?cityRestaurant(db,region,typeof body.restaurantId==="string"?body.restaurantId:undefined):undefined;
        const room=destination?streetDiningRoom(db,registry,destination.restaurantId):undefined;
        const state=cityPresence(db,id,sessionId,body,now,registry);
        if(body.action==="leave")return send(res,200,state);
        // One physical location per character. Don't keep a second sign
        // within reach on the compact district after the player moves.
        if(destination)leaveStreet(db,id);
        const here=cityPlayer(db,id,now);
        const venue=body.frontRoom??destination?.restaurantId;
        const frontRoom=here&&venue?live.streetDining(id,venue,now,sessionId,here):undefined;
        const ownership=cityResidenceUpdate(db,region,id,now,destination?undefined:body.homesRevision);
        if(req.headers["x-rro-home-format"]==="finish-runs"&&ownership.homes){
          for(const site of ownership.homes){
            if(site.layout?.sparse)Object.assign(site,{layout:compactHomePlan(site.layout)});
          }
        }
        const clock={...regionalTime(region,now),weather:streetWeather(region,now)};
        const {commercial,walks}=cityBusinesses(db,region,now);
        const guestParking=cityGuestParking(db,region,venue,here,now);
        const chests=here&&nearbyChests(db,id,now);
        const shared={...state,revision:CITY_REVISION,clock,...ownership,frontRoom,commercial,walks,guestParking,
          ...(chests?.length?{chests}:{})};
        if(!destination)return ownership.homes?.length?sendCompressed(req,res,shared):send(res,200,shared);
        const project={...city,walks,services:cityServices(db,region),piers:cityPiers(city),dealers:cityDealers(db,region)};
        return sendCompressed(req,res,{...shared,project,trip:{...destination,room},houses:cityHouses});
      }
      if(method==="POST" && url.pathname==="/v1/commute"){
        const body=await readBody(req);
        if(body.action==="ride")return send(res,200,sharedRide(db,account.characterId,sessionId,body));
        if(body.action==="presence"){
          const now=Date.now();
          const presence=streetPresence(db,account.characterId,body,now,sessionId);
          if(!body.leave&&!body.watch&&streetPlayer(db,account.characterId,now)?.session===sessionId)
            leaveCity(db,account.characterId);
          const chests=body.quay===true&&!body.leave?nearbyChests(db,account.characterId,Date.now()):undefined;
          const frontRoom=body.frontRoom&&!body.leave?live.streetDining(account.characterId,body.frontRoom,Date.now(),sessionId):undefined;
          return send(res,200,{...presence,chests,frontRoom,ride:body.seat===true&&!body.leave?rideNotice(db,account.characterId,sessionId):undefined});
        }
        return send(res,200,commute(db,account.characterId,body));
      }
      if(url.pathname==="/v1/crew"){
        if(method==="GET")return send(res,200,getCrew(db,registry,account.characterId,sessionId));
        if(method==="POST"){
          const input=await readBody(req);
          requireStartingCar(db,account.characterId);
          return send(res,200,manageCrew(db,registry,account.characterId,input,sessionId));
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
          return send(res,200,bidWorldItem(db,registry,account,await readBody(req)));
        }
      }
      if (method === "POST" && url.pathname === "/v1/character/loot")
        return send(res,200,decideLoot(db,registry,account,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/parlor")
        return send(res,200,parlor.update(account.characterId,sessionId,await readBody(req,4096)));
      if(method==="GET" && url.pathname==="/v1/housing/parcels")
        return send(res,200,housingParcels(db,url.searchParams.get("regionId")??"",url.searchParams.get("area")??"",
          url.searchParams.get("shape")??"single"));
      if(method==="GET" && url.pathname==="/v1/housing/visits")
        return send(res,200,visitDirectory(db,account.characterId));
      if(method==="POST" && url.pathname==="/v1/housing/visits")
        return sendHome(req,res,homeVisit(db,account.characterId,sessionId,await readBody(req,MAX_HOME_BYTES)));
      if (method==="GET" && url.pathname==="/v1/housing")
        return sendHome(req,res,housing(db,account.characterId,url.searchParams.get("regionId")??undefined,
          url.searchParams.get("preview")??undefined,url.searchParams.get("area")??undefined,url.searchParams.get("shape")??undefined,
          url.searchParams.has("lot")?Number(url.searchParams.get("lot")||NaN):undefined,
          url.searchParams.has("apartmentFloor")?Number(url.searchParams.get("apartmentFloor")||NaN):undefined,
          url.searchParams.get("city")==="true",url.searchParams.get("starting")==="true"));
      if (method==="POST" && url.pathname==="/v1/housing"){
        const body=await readBody(req,MAX_HOME_BYTES);
        return sendHome(req,res,housingCheckout(db,account.characterId,sessionId,body));
      }
      if (method === "GET" && url.pathname === "/v1/bootstrap") {
        const ownedRestaurants = db.prepare(`SELECT r.id,r.name,r.region_id AS regionId,r.rating,r.sanitation,r.treasury_cents AS treasuryCents,d.cell,
          NOT EXISTS(SELECT 1 FROM service_shifts s WHERE s.restaurant_id=r.id AND s.state<>'crew-call') AS supplierAvailable
          FROM restaurants r LEFT JOIN district_sites d ON d.restaurant_id=r.id
          WHERE r.owner_character_id=? AND r.status='active'`).all(account.characterId)
          .map(({cell,...row})=>({...row,id:String(row.id),address:cell==null?"":businessAddress(String(row.regionId),Number(cell))}));
        const employment = employmentDetails(db,account.characterId);
        const offers=lootOffers(db,registry,account.characterId);
        const furnitureRewards=furnitureProgress(db,account.characterId);
        return send(res, 200, { protocol: "rro.v1", account, furnitureRewards, housing:housingSummary(db,account.characterId), worldShop:worldShop(db,registry,account), lootOffers:offers, loot:offers[0]??null, career:careerStatus(db,account.characterId),opening:ownedRestaurants.length?schedule(db,String(ownedRestaurants[0]!.id)):null,character: characterPayload(db, registry, account), inventory: getInventoryState(db, account), content: registry.content, plots:generatePlots(account.characterId), contentManifest: registry.manifest, world: live.listWorld(), ownedRestaurants, employment,
          housingOptions:housingOptions(db),homeInvites:accessibleHomes(db,account.characterId).filter(h=>h.access==="invite").length,
          vitals:condition(db,"",account.characterId,Date.now()),lastShiftReport:lastShiftReport(db,account.characterId),
          returnLocation:returnLocation(db,account.characterId),
          employerClosure:employment ? null : employerClosure(db,account.characterId), realtimePath: "/v1/realtime" });
      }
      if (method === "POST" && url.pathname === "/v1/character/household") {
        const input=await readBody(req);
        return send(res,200,household(db,registry,account.characterId,sessionId,input));
      }
      if (method === "POST" && url.pathname === "/v1/character/garage") {
        const input=await readBody(req);
        if(String(input.action)==="buy")assertCanShop(db,account.characterId);
        return send(res,200,garage(db,registry,account,input,Date.now(),sessionId));
      }
      if(method==="POST" && url.pathname==="/v1/restaurant/computer")
        return send(res,200,await companyComputer(db,registry,live,account,sessionId,await readBody(req)));
      if(method==="POST" && url.pathname==="/v1/restaurant/supplier"){
        const input=await readBody(req),permissions=computerPermissions(db,registry,String(input.restaurantId),account,sessionId);
        const order=()=>supplier(db,registry,account,input,Date.now(),permissions);
        return send(res,200,input.action==="view"?order():oncePerOrder(db,account.id,input,order));
      }
      if (method === "PATCH" && url.pathname === "/v1/character/appearance") return send(res, 200, updateAppearance(db, registry, account, await readBody(req)));
      if (method === "POST" && url.pathname === "/v1/character/skills/unlock") {
        throw new ApiError(409,"Choose starting skills during character creation. Spend earned points in their own tree.");
      }
      if (method === "POST" && url.pathname === "/v1/shift/training")
        return send(res,200,live.declareTraining(account,await readBody(req)));
      if (method === "POST" && url.pathname === "/v1/shift/closet"){
        const input=await readBody(req),apply=()=>closet(db,registry,account.characterId,input);
        return send(res,200,input.action==="buy"?oncePerOrder(db,account.id,input,apply):apply());
      }
      if (method === "POST" && url.pathname === "/v1/character/inventory/manage")
        return send(res,200,manageInventory(db,registry,account,await readBody(req)));
      if (method === "GET" && url.pathname === "/v1/character/inventory") {
        const state=url.searchParams.get("gear")==="1"?personalInventory(db,account):getInventoryState(db,account);
        if(url.searchParams.get("fishing")==="1")state.fishing=fishingInventory(db,account.characterId);
        return send(res,200,state);
      }
      if (method === "GET" && url.pathname === "/v1/character/inventory/catalog") return send(res, 200, getInventoryCatalog(db, registry, account));
      if (method === "POST" && ["/v1/character/inventory/purchase","/v1/character/inventory/equip"].includes(url.pathname)) {
        const input=await readBody(req);
        assertCanShop(db,account.characterId);
        if (url.pathname.endsWith("/purchase")) return send(res, 201, oncePerOrder(db,account.id,input,
          ()=>purchaseInventoryItem(db, registry, account, input)));
        return send(res, 200, equipInventoryItem(db, registry, account, input));
      }
      if (method === "POST" && url.pathname === "/v1/character/inventory/unequip") return send(res, 200, unequipInventoryItem(db, registry, account, await readBody(req)));
      if (method === "POST" && url.pathname === "/v1/character/inventory/use") {
        const input=await readBody(req);
        return send(res,200,oncePerOrder(db,account.id,input,()=>useInventoryItem(db,registry,account,input)));
      }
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
        const employment = employmentDetails(db,account.characterId);
        return send(res, 200, { employment,...hiringStatus(db,account.characterId) });
      }
      if (method==="POST" && url.pathname==="/v1/character/withdraw-application"){
        const {id}=await readBody(req);
        if(typeof id!=="string" || !withdrawApplications(db,account.characterId,Date.now(),id))
          throw new ApiError(409,"This application has changed. Check Jobs again.");
        return send(res,200,{ok:true});
      }
      if (method === "POST" && url.pathname === "/v1/character/quit-job") {
        transaction(db,()=>{
          if(!quitJob(db,registry,account.characterId,Date.now()))throw new ApiError(404,"No active employment.");
          db.prepare("UPDATE crew_members SET ready_until=0 WHERE character_id=?").run(account.characterId);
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
        return send(res,201,foundRestaurant(db,registry,account,input,sessionId));
      }

      let match = url.pathname.match(/^\/v1\/regions\/([^/]+)\/restaurants$/);
      if (method === "GET" && match) {
        // The map needs the rating but not the underlying upkeep and repair ledger.
        const restaurants = live.listRestaurants(decodeURIComponent(match[1]!)).map(({ furnitureEffects, ...summary }) => summary);
        return send(res, 200, { restaurants,employment:employmentDetails(db,account.characterId),...hiringStatus(db,account.characterId) });
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)$/);
      if (method === "GET" && match) return send(res, 200, live.getRestaurant(decodeURIComponent(match[1]!)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/crew$/);
      if (method === "GET" && match) return send(res, 200, live.crewBoard(account,decodeURIComponent(match[1]!)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/wages$/);
      if(method==="GET" && match)return send(res,200,wageSettings(db,decodeURIComponent(match[1]!),account.characterId,registry));
      if(method==="PUT" && match)return send(res,200,setWages(db,decodeURIComponent(match[1]!),account.characterId,await readBody(req),registry));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/npc-staff$/);
      if (method==="GET" && match) return send(res,200,npcStaffSettings(db,decodeURIComponent(match[1]!)));
      if (method==="PUT" && match) return send(res,200,setNpcStaff(db,decodeURIComponent(match[1]!),account.characterId,await readBody(req)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/apply$/);
      if (method === "POST" && match) {
        const restaurantId = decodeURIComponent(match[1]!);
        const body = await readBody(req);
        const result=live.apply(account,restaurantId,body,body.wait===true?"wait":"apply");
        return send(res,result.employment?201:202,result);
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/front-room$/);
      if(method==="GET"&&match){
        const room=streetDiningRoom(db,registry,decodeURIComponent(match[1]!));
        return sendCompressed(req,res,room);
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout$/);
      if (method === "GET" && match) return send(res, 200, getLayout(db, registry, decodeURIComponent(match[1]!)));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/layout\/draft$/);
      if (method === "POST" && match) return send(res,200,commitLayoutDraft(db,registry,account,decodeURIComponent(match[1]!),await readBody(req,4*1024*1024)));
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
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/visit$/);
      if (method === "POST" && match) {
        return send(res,201,live.visitNpc(decodeURIComponent(match[1]!),account));
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/shifts$/);
      if (method === "POST" && match) {
        const body=await readBody(req);
        return send(res,201,live.openShift(decodeURIComponent(match[1]!),account,1,body.hours??1));
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/proteins$/);
      if (method==="GET" && match) {
        const id=decodeURIComponent(match[1]!);
        const info=proteinStock(db,id,account.characterId,computerPermissions(db,registry,id,account,sessionId).includes("purchasing"));
        return send(res,200,info.firstOrder && info.eligible
          ? {...info,starterBasket:starterBasket(db,registry,info.restaurantId)} : info);
      }
      if(method==="POST" && match){
        const id=decodeURIComponent(match[1]!),input=await readBody(req);
        const purchasing=computerPermissions(db,registry,id,account,sessionId).includes("purchasing");
        return send(res,200,orderProteins(db,id,account.characterId,input,purchasing));
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/menu\/guest$/);
      if(method==="GET" && match)
        return send(res,200,staffMenu(db,registry,decodeURIComponent(match[1]!),account.characterId));
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/menu\/preview$/);
      if (method==="POST" && match) {
        const id=decodeURIComponent(match[1]!);
        const query=await readBody(req);
        const draft=menuDraft(db,id,account.characterId,query,()=>houseDispensers(db,registry,id));
        const covers=Number(query.covers??24);
        if(!Number.isInteger(covers) || covers<1 || covers>80)throw new ApiError(400,"Choose 1–80 covers per hour.");
        return send(res,200,{...forecast(draft,audience(db,id,registry),covers),
          customOrderChance:draft.customOrderChance,varietyHappiness:draft.varietyHappiness});
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/menu$/);
      if (method==="GET" && match) {
        const id=decodeURIComponent(match[1]!);
        const menu=restaurantMenu(db,id,true,houseDispensers(db,registry,id));
        return send(res,200,{...menu,...menuRates(menu),catalog,baseCents:audience(db,id,registry).base});
      }
      if (method==="POST" && match) {
        const id=decodeURIComponent(match[1]!);
        const saved=setMenu(db,id,account.characterId,await readBody(req),()=>houseDispensers(db,registry,id));
        return send(res,200,{...saved,...menuRates(saved),catalog,baseCents:audience(db,id,registry).base});
      }
      match = url.pathname.match(/^\/v1\/restaurants\/([^/]+)\/schedule$/);
      if(method==="PUT" && match)return send(res,200,setSchedule(db,account,decodeURIComponent(match[1]!),await readBody(req)));
      match = url.pathname.match(/^\/v1\/shifts\/([^/]+)$/);
      if (method === "GET" && match) return send(res, 200, live.shiftSummary(decodeURIComponent(match[1]!)));
      match = url.pathname.match(/^\/v1\/shifts\/([^/]+)\/snapshot$/);
      if (method === "GET" && match) {
        const shiftId=decodeURIComponent(match[1]!);
        return await live.admit(()=>{
          if(res.destroyed)return;
          verifyCharacter();
          live.heartbeat(account,shiftId);
          send(res,200,live.arrivalView(shiftId,account.characterId).view);
        });
      }
      match = url.pathname.match(/^\/v1\/shifts\/([^/]+)\/join$/);
      if (method === "POST" && match){
        const shiftId=decodeURIComponent(match[1]!),body=await parseBody(req);
        return await live.admit(()=>{
          if(res.destroyed)return;
          verifyCharacter();
          send(res,200,live.join(account,shiftId,body));
        });
      }
      match = url.pathname.match(/^\/v1\/shifts\/([^/]+)\/leave$/);
      if (method === "POST" && match) {
        const id=decodeURIComponent(match[1]!);
        live.leave(account,id);
        return send(res,200,{ok:true,pay:lastPay(db,id,account.characterId)});
      }

      throw new ApiError(404, "API route not found.");
    } catch (error) {
      // Only use a known route family. URLs may contain private IDs or tokens.
      const method=["GET","POST","PUT","DELETE","PATCH"].includes(req.method??"")?req.method:"other";
      const failure=playerError("http "+method+" "+httpFamily(req.url),error,requestId);
      if(failure.status<500){
        const action=/^\/v1\/shifts\/[^/?]+\/(join|leave|snapshot)(?:\?|$)/.exec(req.url??"")?.[1];
        if(action==="join" || action==="leave" || action==="snapshot")
          reportLinkIssue(`http.${action}`,"rejected",failure.status,Math.round(performance.now()-started),requestId);
      }
      if(res.headersSent)return res.destroy();
      send(res,failure.status,{error:{...failure,requestId}});
    } finally {
      capacity.http(performance.now()-started,res.statusCode,Number(req.headers["content-length"]),req.url);
    }
  });
}
