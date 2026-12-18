import { createHash, randomBytes, scryptSync, timingSafeEqual } from "node:crypto";
import { BASE_ATTRIBUTE } from "./attributes.js";
import type { IncomingMessage } from "node:http";
import type { ContentRegistry } from "./content.js";
import { newId, STARTER_SKILL_POINTS, transaction } from "./database.js";
import { ApiError, type AuthenticatedAccount, type Database } from "./types.js";

import {worldDate} from "./calendar.js";
const SESSION_MS = 30 * 24 * 60 * 60 * 1000;

function sha256(value: string): string {
  return createHash("sha256").update(value).digest("hex");
}

function passwordHash(password: string, salt: string): string {
  return scryptSync(password, salt, 64).toString("hex");
}

function clean(value: unknown, max: number): string {
  return String(value ?? "").replace(/[<>\u0000-\u001f]/g, "").replace(/\s+/g, " ").trim().slice(0, max);
}

function accountPayload(row: any): AuthenticatedAccount {
  return { id: row.account_id ?? row.id, username: row.username, displayName: row.name, characterId: row.character_id };
}

function issueSession(db: Database, accountId: string): string {
  const ban=db.prepare("SELECT reason FROM account_bans WHERE account_id=?").get(accountId);
  if(ban)throw new ApiError(403,`This account is banned. ${ban.reason}`);
  const token = randomBytes(32).toString("base64url");
  const now = Date.now();
  const selected=db.prepare("SELECT id FROM characters WHERE account_id=? AND retired_period IS NULL ORDER BY created_at,rowid LIMIT 1").get(accountId);
  if(!selected)throw new ApiError(404,"No characters found for this account.");
  db.prepare("INSERT INTO sessions (id, account_id, character_id, token_hash, created_at, expires_at, last_seen_at) VALUES (?, ?, ?, ?, ?, ?, ?)")
    .run(newId("session"), accountId, selected.id!, sha256(token), now, now + SESSION_MS, now);
  return token;
}

export function signup(db: Database, registry: ContentRegistry, body: Record<string, unknown>): { account: AuthenticatedAccount; sessionToken: string } {
  const username = clean(body.username, 20);
  const email = clean(body.email, 100).toLowerCase();
  const name = clean(body.displayName, 40);
  const password = String(body.password ?? "");
  if (!/^[A-Za-z0-9_-]{3,20}$/.test(username)) throw new ApiError(400, "Username must be 3–20 letters, numbers, dashes, or underscores.");
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new ApiError(400, "Enter a valid email address.");
  if (body.displayName!==undefined && name.length<2) throw new ApiError(400,"Character name must be at least two characters.");
  if (password.length < 6 || password.length > 128) throw new ApiError(400, "Password must be 6–128 characters.");
  if (db.prepare("SELECT 1 FROM accounts WHERE username = ? OR email = ?").get(username, email)) throw new ApiError(409, "That username or email is already registered.");

  const accountId = newId("account");
  const salt = randomBytes(16).toString("hex");
  const now = Date.now();
  const account=transaction(db, () => {
    db.prepare("INSERT INTO accounts (id, username, email, password_salt, password_hash, created_at) VALUES (?, ?, ?, ?, ?, ?)")
      .run(accountId, username, email, salt, passwordHash(password, salt), now);
    db.prepare("INSERT INTO account_wallets(account_id,cash_cents) VALUES(?,?)").run(accountId,registry.startingCashCents);
    return createCharacter(db,registry,{id:accountId,username},name,true);
  });
  return {account,sessionToken:issueSession(db,accountId)};
}

// Adding another character always incurs a fee,
// regardless of which characters remain or have finished their setup.
export function addCharacter(db:Database, registry:ContentRegistry, account:Pick<AuthenticatedAccount,"id"|"username">, displayName:string):AuthenticatedAccount {
  return createCharacter(db,registry,account,displayName,false);
}

function createCharacter(db:Database, registry:ContentRegistry, account:Pick<AuthenticatedAccount,"id"|"username">, displayName:string, first:boolean):AuthenticatedAccount {
  const name=clean(displayName,40);
  if(typeof displayName!=="string" || (name.length<2 && !(first&&name==="")))throw new ApiError(400,"Character name must be at least two characters.");
  return transaction(db,()=>{
    const accountId=account.id, characterId=newId("character"), now=Date.now();
    const wallet=db.prepare("SELECT cash_cents FROM account_wallets WHERE account_id=?").get(accountId);
    if(!wallet)throw new ApiError(404,"Account wallet not found.");
    db.prepare(`INSERT INTO characters
      (id, account_id, name, primary_color, secondary_color, cash_cents, skill_points, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)`)
      .run(characterId, accountId, name, registry.content.appearance.defaultPrimary, registry.content.appearance.defaultSecondary, wallet.cash_cents!, STARTER_SKILL_POINTS, now);
    db.prepare("INSERT INTO careers(character_id,period) VALUES(?,?)").run(characterId,worldDate(now).period);
    if(!first)db.prepare("INSERT INTO pending_character_fees(character_id) VALUES(?)").run(characterId);
    const insertAttribute = db.prepare("INSERT INTO character_attributes (character_id, attribute_id, value) VALUES (?, ?, ?)");
    for (const attribute of registry.content.attributes) insertAttribute.run(characterId, String(attribute.id), BASE_ATTRIBUTE);
    const insertProgress = db.prepare("INSERT INTO role_progress (character_id, role_id) VALUES (?, ?)");
    for (const role of registry.content.roles) insertProgress.run(characterId, role.id);
    return {id:accountId,username:account.username,displayName:name,characterId};
  });
}

export function selectCharacter(db:Database,account:AuthenticatedAccount,token:string,id:string):AuthenticatedAccount {
  return transaction(db,()=>{
    const character=db.prepare("SELECT name FROM characters WHERE id=? AND account_id=? AND retired_period IS NULL").get(id,account.id);
    if(!character)throw new ApiError(404,"That character is unavailable.");
    if(id!==account.characterId && db.prepare("SELECT 1 FROM shift_presences WHERE left_at IS NULL AND character_id IN (?,?)")
      .get(id,account.characterId))throw new ApiError(409,"Clock out before switching characters.");
    const updated=db.prepare(`UPDATE sessions SET character_id=? WHERE account_id=? AND character_id=?
      AND token_hash=? AND expires_at>?`).run(id,account.id,account.characterId,sha256(token),Date.now());
    if(updated.changes!==1)throw new ApiError(401,"The session changed. Sign in again.");
    return {...account,characterId:id,displayName:String(character.name)};
  });
}

export function login(db: Database, body: Record<string, unknown>): { account: AuthenticatedAccount; sessionToken: string } {
  const loginValue = clean(body.login, 100);
  const password = String(body.password ?? "");
  const row = db.prepare(`
    SELECT a.*, c.id AS character_id, c.name
    FROM accounts a JOIN characters c ON c.account_id = a.id AND c.retired_period IS NULL
    WHERE a.username = ? OR a.email = ?
    ORDER BY c.created_at,c.rowid LIMIT 1
  `).get(loginValue, loginValue.toLowerCase()) as any;
  if (!row) throw new ApiError(401, "Username/email or password is incorrect.");
  const candidate = Buffer.from(passwordHash(password, row.password_salt), "hex");
  const expected = Buffer.from(row.password_hash, "hex");
  if (candidate.length !== expected.length || !timingSafeEqual(candidate, expected)) throw new ApiError(401, "Username/email or password is incorrect.");
  return { account: accountPayload(row), sessionToken: issueSession(db, row.id) };
}

export function authenticateSession(db:Database,token:string) {
  if (!token) throw new ApiError(401, "Authentication is required.");
  const row = db.prepare(`
    SELECT a.id AS account_id, a.username, c.id AS character_id, c.name, s.id AS session_id, s.last_seen_at
    FROM sessions s JOIN accounts a ON a.id = s.account_id JOIN characters c ON c.account_id = a.id AND c.id=s.character_id
    WHERE s.token_hash = ? AND s.expires_at > ? AND c.retired_period IS NULL
  `).get(sha256(token), Date.now()) as any;
  if (!row) throw new ApiError(401, "The session is invalid or expired.");
  // Polls reauthenticate after the request body arrives. Keep the heartbeat
  // coarse without ever caching credentials, expiry or character selection.
  if(Date.now()-Number(row.last_seen_at)>=30_000)
    db.prepare("UPDATE sessions SET last_seen_at = ? WHERE id = ?").run(Date.now(), row.session_id);
  return {account:accountPayload(row),sessionId:String(row.session_id)};
}

export function authenticateToken(db: Database, token: string): AuthenticatedAccount {
  return authenticateSession(db,token).account;
}

export function authenticateRequest(db: Database, req: IncomingMessage): AuthenticatedAccount {
  const authorization = String(req.headers.authorization ?? "");
  const token = authorization.startsWith("Bearer ") ? authorization.slice(7).trim() : "";
  return authenticateToken(db, token);
}

export function logout(db: Database, token: string): void {
  if (token) db.prepare("DELETE FROM sessions WHERE token_hash = ?").run(sha256(token));
}

// Only the local desktop launcher calls this function. No network login bypass.
export function desktopSession(db:Database,registry:ContentRegistry,slot:number) {
  const key="local_profile_"+slot;
  const row=db.prepare("SELECT value FROM application_meta WHERE key=?").get(key);
  if(row)return issueSession(db,String(row.value));
  const username="local_"+randomBytes(7).toString("hex");
  const initial=signup(db,registry,{username,email:username+"@example.invalid",
    displayName:["River","June","Sage","Flynn","Remy","Jo","Kit","Luca","Sam","Sky","Riley","Alex"][slot]??"Player "+(slot+1),
    password:randomBytes(32).toString("hex")});
  db.prepare("INSERT INTO application_meta(key,value) VALUES (?,?)").run(key,initial.account.id);
  return initial.sessionToken;
}
