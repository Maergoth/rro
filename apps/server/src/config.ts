import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import type { ServerConfig } from "./types.js";

// The launcher can update while the world continues to run its previous
// package. Identify the server's own stamp, independently of the save path.
export function worldBuild(stamp = new URL("../rro-release.json", import.meta.url)): string | null {
  try {
    const version = JSON.parse(readFileSync(stamp, "utf8")).version;
    if (typeof version !== "string") return null;
    return /^\d+\.\d+\.\d+(?:-[a-z0-9.-]+)?\+build\.(\d+\.\d+)$/i.exec(version)?.[1] ?? null;
  } catch {
    // Source checkouts and older packages have no release stamp.
    return null;
  }
}

const defaults: ServerConfig = {
  host: "127.0.0.1",
  port: 8788,
  database: "data/rro-v1.sqlite",
  tickRate: 1,
  snapshotRate: 1,
  estimateNpcRivals: true,
  logLevel: "info",
};

export function loadConfig(path = process.env.RRO_V1_CONFIG ?? resolve(process.cwd(), "config/server.v1.json")): ServerConfig {
  const file = existsSync(path) ? JSON.parse(readFileSync(path, "utf8")) as Partial<ServerConfig> : {};
  const config = { ...defaults, ...file };
  // Respect an older world's opt-out without creating ambient service shifts.
  if(file.estimateNpcRivals===undefined && "autoOpenNpcShifts" in file && file.autoOpenNpcShifts===false)
    config.estimateNpcRivals=false;
  if (!Number.isInteger(config.port) || config.port < 1 || config.port > 65535) throw new Error("Server port must be an integer from 1 to 65535.");
  if (!Number.isInteger(config.tickRate) || config.tickRate < 1 || config.tickRate > 30) throw new Error("tickRate must be from 1 through 30.");
  if (!Number.isInteger(config.snapshotRate) || config.snapshotRate < 1 || config.snapshotRate > config.tickRate) throw new Error("snapshotRate must be positive and no greater than tickRate.");
  return config;
}
