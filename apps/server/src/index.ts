import { appendFileSync, writeFileSync, unlinkSync, existsSync, mkdirSync } from "node:fs";
import { randomBytes } from "node:crypto";
import { dirname, resolve } from "node:path";
import { inspect } from "node:util";
import { loadConfig } from "./config.js";
import { loadContent } from "./content.js";
import { createDatabase } from "./database.js";
import { createHttpServer } from "./http-server.js";
import { LiveService } from "./live-service.js";
import { attachRealtime } from "./realtime.js";
import {reportFailure} from "./server-errors.js";
import {serverTiming} from "./server-timing.js";
import {capacity} from "./capacity.js";
import {catalogSkills,MAX_SKILL_RANK} from "./mastery.js";
import {scheduleAudit} from "./world-audit.js";

const config = loadConfig();
const logPath = resolve(process.cwd(), "logs/server.log");
mkdirSync(dirname(logPath), { recursive: true });
serverTiming.enable(resolve(dirname(logPath),"server-hitches.jsonl"));
const originalLog = console.log.bind(console);
const originalError = console.error.bind(console);
const writeLog = (level: "INFO" | "ERROR", values: unknown[]): void => {
  const message = values.map((value) => typeof value === "string" ? value : inspect(value, { depth: 6, breakLength: 180 })).join(" ");
  appendFileSync(logPath, `${new Date().toISOString()} ${level} ${message}\n`, "utf8");
};
console.log = (...values: unknown[]): void => { writeLog("INFO", values); originalLog(...values); };
console.error = (...values: unknown[]): void => {
  originalError(...values);
  try { writeLog("ERROR", values); } catch { /* Keep stderr usable if the file system is full. */ }
};
const registry = loadContent();
const databasePath = config.database === ":memory:" ? ":memory:" : resolve(process.cwd(), config.database);
const db = createDatabase(databasePath, registry);
const stopAudit=scheduleAudit(databasePath,catalogSkills(registry),MAX_SKILL_RANK);
const live = LiveService.career(db, registry, config.tickRate, config.snapshotRate);
const pidPath = resolve(process.cwd(), "run/rro-server.pid");
const controlTokenPath = resolve(process.cwd(), "run/rro-control.token");
const controlToken = randomBytes(32).toString("base64url");
mkdirSync(dirname(pidPath), { recursive: true });

let shuttingDown = false;
async function shutdown(signal: string): Promise<void> {
  if (shuttingDown) return;
  shuttingDown = true;
  stopAudit();
  console.log(`RRO received ${signal}. Closing live simulation and database.`);
  live.stop();
  await realtime.close().catch(() => undefined);
  await new Promise<void>((resolveClose) => server.close(() => resolveClose()));
  await capacity.stop();
  db.close();
  await serverTiming.drain();
  if (existsSync(pidPath)) unlinkSync(pidPath);
  if (existsSync(controlTokenPath)) unlinkSync(controlTokenPath);
}

const server = createHttpServer(db, registry, live, { token: controlToken, shutdown: () => { void shutdown("local server control").then(() => process.exit(0)); } });
const realtime = attachRealtime(server, db, live);

process.on("SIGINT", () => { void shutdown("SIGINT").then(() => process.exit(0)); });
process.on("SIGTERM", () => { void shutdown("SIGTERM").then(() => process.exit(0)); });
if(process.platform==="win32")process.on("SIGHUP", () => { void shutdown("console closed").then(() => process.exit(0)); });
process.on("uncaughtException", (error) => {
  reportFailure("server.uncaughtException",error);
  void shutdown("uncaughtException").then(() => process.exit(1));
});
process.on("unhandledRejection", (error) => {
  reportFailure("server.unhandledRejection",error);
  void shutdown("unhandledRejection").then(() => process.exit(1));
});

server.listen(config.port, config.host, () => {
  writeFileSync(pidPath, String(process.pid), "utf8");
  writeFileSync(controlTokenPath, controlToken, { encoding: "utf8", mode: 0o600 });
  live.start(config.estimateNpcRivals);
  capacity.start(db,config.tickRate,resolve(dirname(logPath),"server-capacity.jsonl"));
  console.log(`Rush & Revenue Online Alpha 2 server listening at http://${config.host}:${config.port}`);
  console.log(`Protocol ${registry.manifest.protocol}; content ${registry.manifest.contentHash.slice(0, 12)}; database ${databasePath===":memory:"?"in memory":"on disk"}`);
});
