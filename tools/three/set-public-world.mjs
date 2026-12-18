// Publish only an origin that is actually serving R&R over HTTPS and WSS.
import { writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import WebSocket from "ws";

const supplied = process.argv[2];
if (!supplied) throw new Error("Usage: node tools/three/set-public-world.mjs https://your-public-hostname");
const url = new URL(supplied);
if (url.protocol !== "https:" || url.username || url.password || url.pathname !== "/" || url.search || url.hash) {
  throw new Error("Provide a public HTTPS origin without credentials, paths or query strings.");
}

const response = await fetch(new URL("/health", url), { redirect: "error", signal: AbortSignal.timeout(10000) });
if (!response.ok) throw new Error(`World health check returned HTTP ${response.status}`);
const health = await response.json();
if (!health.ok || health.protocol !== "rro.v1") throw new Error("Endpoint is not a healthy R&R world.");

const socketUrl = new URL("/v1/realtime", url);
socketUrl.protocol = "wss:";
await new Promise((resolve, reject) => {
  const socket = new WebSocket(socketUrl, { handshakeTimeout: 10000, followRedirects: false });
  socket.once("open", () => {
    socket.close();
    resolve();
  });
  socket.once("error", reject);
  socket.once("unexpected-response", (_request, response) => {
    response.resume();
    socket.terminate();
    reject(new Error(`Realtime upgrade returned HTTP ${response.statusCode}`));
  });
});

const manifest = fileURLToPath(new URL("../../config/public-world.json", import.meta.url));
writeFileSync(manifest, JSON.stringify({ protocol: "rro.v1", url: url.origin }, null, 2) + "\n");
console.log(`Verified public R&R world and realtime connection: ${url.origin}`);
