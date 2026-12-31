import assert from "node:assert/strict";
import { once } from "node:events";
import { standaloneGuide } from "../tools/standalone-guide.mjs";
import { readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import test from "node:test";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import { LiveService } from "../dist/server/live-service.js";

const text = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

test("standalone guides resolve supporting material at the packaged revision", () => {
  const revision = "a".repeat(40);
  const base = `https://github.com/Maergoth/rro/blob/${revision}/`;
  for (const name of ["GAME_README.md", "SERVER_README.md"]) {
    const guide = standaloneGuide(name, revision);
    assert.ok(guide.includes(base + "docs/WINDOWS_RELEASES.md"));
    for (const [, link] of guide.matchAll(/\]\(([^)\s]+)\)/g)) {
      if (link.startsWith(base)) assert.ok(text(link.slice(base.length).split("#")[0]));
      else {
        assert.ok(link.startsWith("https://") || link.startsWith("#"), link);
        assert.ok(text("docs/" + name).includes(`](${link})`));
      }
    }
  }
  assert.ok(standaloneGuide("GAME_README.md", revision).includes(base + ".github/workflows/playtest-windows.yml"));
  assert.ok(standaloneGuide("SERVER_README.md", revision).includes("](#developer-operation)"));
});

test("local server control requires the per-run token and accepts graceful shutdown", async () => {
  const registry = loadContent();
  const db = createDatabase(":memory:", registry);
  const live = new LiveService(db, registry, 10, 5);
  const token = "v1-control-token-".padEnd(40, "x");
  let shutdownRequests = 0;
  const server = createHttpServer(db, registry, live, { token, shutdown: () => { shutdownRequests += 1; } });
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  const address = server.address();
  const endpoint = `http://127.0.0.1:${address.port}/v1/local-admin/shutdown`;
  try {
    const rejected = await fetch(endpoint, { method: "POST", headers: { "x-rro-control-token": "wrong-token" }, body: "{}" });
    assert.equal(rejected.status, 403);
    assert.equal(shutdownRequests, 0);

    const accepted = await fetch(endpoint, { method: "POST", headers: { "x-rro-control-token": token }, body: "{}" });
    assert.equal(accepted.status, 202);
    await new Promise((resolve) => setImmediate(resolve));
    assert.equal(shutdownRequests, 1);
  } finally {
    await new Promise((resolve) => server.close(resolve));
    live.stop();
    db.close();
  }
});

test("V1 player controls are graphical, separable, and stop only their recorded server", () => {
  const start = text("launchers/windows-v1/Start RRO Server.vbs");
  const stop = text("launchers/windows-v1/Stop RRO Server.vbs");
  const game = text("launchers/windows-v1/Rush and Revenue Launcher.hta");
  const control = text("launchers/windows-v1/RRO Server Control.hta");

  assert.match(start, /shell\.Run command, 0, False/);
  assert.match(stop, /\/v1\/local-admin\/shutdown/);
  assert.match(stop, /taskkill\.exe \/PID/);
  assert.doesNotMatch(stop, /taskkill\.exe \/IM/i);
  assert.match(game, /fso\.FileExists\(controlPath\)/);
  assert.match(game, /separate packages/i);
  assert.match(control, /Replace\(document\.location\.pathname, "%20", " "\)/);
});

test("release tooling preserves the clean V1 artifact boundary", () => {
  const packageJson = JSON.parse(text("package.json"));
  const release = text("tools/make-v1-release.mjs");
  const rootReadme = text("README.md");
  const gdd = text("docs/GAME_DESIGN_DOCUMENT.md");

  assert.equal(packageJson.version, "0.3.0-alpha.3");
  const lock=JSON.parse(text("package-lock.json"));
  assert.equal(lock.version,packageJson.version);
  assert.equal(lock.packages[""].version,packageJson.version);
  assert.ok(text("apps/server/src/index.ts").includes("Rush & Revenue Online Alpha 3 server listening"));
  assert.ok(text("apps/client-godot/scripts/main.gd").includes(`CLIENT_VERSION := "${packageJson.version}"`));
  assert.ok(text("apps/client-godot/project.godot").includes(`config/version="${packageJson.version}"`));
  const preset=text("apps/client-godot/export_presets.cfg");
  assert.ok(preset.includes(`application/file_version="${packageJson.version.split("-")[0]}.0"`));
  assert.ok(preset.includes(`application/product_version="${packageJson.version}"`));
  assert.doesNotMatch(JSON.stringify(packageJson.scripts), /legacy|apps\/client(?!-godot)/);
  assert.match(release, /"legacy"/);
  assert.match(release, /RRO-Standalone-Server/);
  assert.match(release, /RRO-GitHub-Source/);
  assert.match(release, /RRO-Godot-Client-Source/);
  assert.match(release, /PRODUCTION_AUDIT_AND_ROADMAP/);
  assert.match(release, /planning\/next-steps\.json/);
  assert.match(release, /if \(existsSync\(gameExe\)\)/);
  assert.match(rootReadme, /comprehensive design document/i);
  assert.match(gdd, /Document version 5\.3/);
  assert.match(gdd, /ACTIVITIES\.md#notice-a-table-and-take-a-repeat-order/);
  const trees = JSON.parse(text("packages/game-data/core/role-progression.json")).roles;
  const cue = trees.find(role=>role.roleId==="server").branches.recovery[0];
  assert.equal(cue.id,"server-recovery-1");
  assert.ok(text("docs/ACTIVITIES.md").includes(cue.label));
  assert.match(gdd, /design\/RESTAURANT_FLOW\.md/);
  assert.match(text("docs/design/SERVICE_RECOVERY.md"), /[Mm]anager/);
  assert.match(gdd, /design\/CAMPAIGN\.md/);
  const campaign = text("docs/design/CAMPAIGN.md");
  assert.equal(campaign.match(/^## C\d+ \|/gm).length, 4);
  assert.equal(campaign.match(/^\*\*Check\*\*/gm).length, 4);
  assert.match(campaign, /^## C03 .+\| Career$/m);
  assert.match(campaign, /^## C04 .+\| Build$/m);
  assert.match(gdd, /130 NPC restaurants across 650 addresses/i);
  assert.match(gdd, /20% initial occupancy/i);
  assert.match(gdd, /nine working seats/);
  const systems = text("docs/design/SERVICE.md");
  const drills = text("docs/design/DRILLS.md");
  assert.equal(systems.match(/^## S\d+ \|/gm).length, 34);
  assert.equal(systems.match(/^\*\*Check\*\*/gm).length, 34);
  assert.equal(drills.match(/^### [A-Z]+\d+ \|/gm).length, 47);
  assert.equal(drills.match(/^\*\*Check\*\*/gm).length, 47);
  assert.equal(new Set([...drills.matchAll(/^- `([a-z0-9-]+)`/gm)].map(m=>m[1])).size, 89);
});

test("the active Alpha 2 scope drives both views and the completion check", () => {
  const before=text("planning/alpha-backlog.json");
  const verify=(...flags)=>spawnSync(process.execPath,["tools/generate-alpha-backlog.mjs","--check",...flags],
    {cwd:new URL("..",import.meta.url),encoding:"utf8"});
  const result=verify();
  assert.equal(result.status,0,result.stderr);
  assert.equal(text("planning/alpha-backlog.json"),before);
  const {target,categories,tasks}=JSON.parse(before);
  assert.equal(target,"Alpha 2 (0.2)");
  assert.deepEqual(categories.map(c=>c.id),["Sync","Career","Service","Money","Home","Basics"]);
  const rows=text("docs/ALPHA_FEATURES.md").split(/\r?\n/).filter(line=>/^\| [A-Z]+-\d{2} \|/.test(line));
  assert.deepEqual(rows,tasks.map(t=>"| "+t.id+" | **"+t.title+"** | "+t.description+" |"));
  const remaining=tasks.filter(t=>t.status!=="Verified");
  const gate=verify("--require-complete");
  assert.equal(gate.status,remaining.length||/^- \[ \] /m.test(text("docs/POLISH.md"))?1:0);
  for(const t of remaining)assert.ok(gate.stderr.includes(t.id));
  assert.doesNotMatch(gate.stderr,/\b[A-Z]+-\d{3}\b/);
});

test("the archived scope accounts for every old ID without adding old work to the release gate",()=>{
  const archive=text("docs/design/ALPHA-SCOPE-REVIEW.md");
  const rows=[...archive.matchAll(/^\| ([A-Z]+-\d{3}) \| [^|]+ \| [^|]+ \| (Cut · [a-z]+|Part → [A-Z]+-\d{2}) \|/gm)];
  assert.equal(rows.length,240);
  assert.equal(new Set(rows.map(r=>r[1])).size,240);
  assert.equal(rows.filter(r=>r[2].startsWith("Cut")).length,87);
  const active=new Set(JSON.parse(text("planning/alpha-backlog.json")).tasks.map(t=>t.id));
  for(const [,id,reason] of rows){
    if(reason.startsWith("Part"))assert.ok(active.has(reason.split(" ").at(-1)),id);
    else assert.ok(archive.includes("**"+reason.split(" ").at(-1)+"**"),id);
  }
});
