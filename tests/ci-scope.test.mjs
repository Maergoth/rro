import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { linux, windows, selectChecks } from "../.github/ci/scope.mjs";
import { selectedFiles } from "../.github/ci/run-scoped.mjs";
import { planChecks } from "../.github/ci/prior-verification.mjs";

const changed = filename => ({ filename, status: "modified" });
const choose = (...paths) => selectChecks(paths.map(changed)).jobs;
const client = "apps/client-godot/scripts/home_builder.gd";
const host = "tools/three/ServerLauncher.cs";
const doc = "docs/CAREER.md";
function expectFull(jobs) {
  assert.deepEqual(jobs.map(job => job.os), [linux, windows]);
  assert.ok(jobs.every(job => job.full && job.godot));
}

test("ordinary notes cost no builds, documentation used by tests keeps its checks", () => {
  assert.deepEqual(choose(doc, "docs/CHANGELOG-31.1.md"), []);
  for (const path of ["docs/ALPHA_FEATURES.md", "README.md", "docs/design/SERVICE.md"]) {
    const [job] = choose(path);
    assert.deepEqual(job.tests, ["release-boundary-v1"]);
    assert.ok(job.backlog && !job.godot);
  }
  assert.ok(choose("docs/ART_DIRECTION.md")[0].art);
});

test("client, art, launcher and edited tests only run the relevant jobs", () => {
  const clientJobs = choose(client, client + ".uid", "tools/three/check-home-builder.gd", doc);
  assert.equal(clientJobs.length, 1);
  assert.equal(clientJobs[0].os, linux);
  assert.ok(clientJobs[0].godot && !clientJobs[0].art);
  assert.ok(clientJobs[0].tests.includes("client-reliability-v1"));
  assert.deepEqual(choose("tools/three/coworker-fixture.mjs"), clientJobs);
  assert.deepEqual(choose("tools/three/windows_client.py", "tools/three/check-packaged-client.py"), choose(host));
  const [art] = choose("artwork/3d/models/armchair.glb", "tools/three/stage.mjs");
  assert.ok(art.art && art.godot && art.tests.includes("operations"));
  for (const file of [host, "tools/three/ServerRemote.cs", "tools/three/remote-admin/app.js", "tools/three/share-update.ps1", "tools/three/windows_patch.py", "Play RTX.cmd"]) {
    const jobs = choose(file);
    assert.equal(jobs.length, 1);
    assert.equal(jobs[0].os, windows);
    assert.ok(!jobs[0].godot && jobs[0].tests.includes("update-retention-server"));
  }
  const [only] = choose("tests/housing.test.mjs");
  assert.deepEqual(selectedFiles(only), ["tests/housing.test.mjs"]);
  assert.equal(choose("tests/launcher-release-handoff.test.mjs")[0].os, windows);
  assert.deepEqual(choose(client, host), [...clientJobs, ...choose(host)]);
  assert.throws(() => selectedFiles({ tests: [], modules: [] }));
});

test("gameplay jobs combine related suites, direct imports and edited tests once", () => {
  for (const [module, suite] of [["home-sleep", "home-visits"], ["personal-inventory", "closet"],
    ["dealership", "commute"], ["arcade", "parlor"], ["web-talents", "skill-stats"]]) {
    const jobs = choose("apps/server/src/" + module + ".ts", "tests/alpha-career.test.mjs");
    assert.equal(jobs.length, 1);
    const [job] = jobs;
    assert.ok(!job.godot && job.os === linux && job.tests.includes(suite) && job.tests.includes("alpha-network"));
    const files = selectedFiles(job);
    assert.ok(files.every(f => existsSync(f)), files.join(", "));
    assert.equal(files.filter(f => f === "tests/alpha-career.test.mjs").length, 1);
  }
  const [job] = choose(client, "apps/server/src/housing.ts", "apps/server/src/parking.ts", "tests/phone.test.mjs");
  assert.ok(job.godot && job.tests.includes("housing") && job.tests.includes("phone"));
  assert.deepEqual(job.modules, ["housing", "parking"]);
  const [direct] = choose("apps/server/src/dealership.ts");
  const fromImports = selectedFiles({ ...direct, tests: ["ci-scope"] });
  assert.ok(fromImports.includes("tests/dealership.test.mjs"));
});

test("unknown, shared, ambiguous or truncated changes cannot narrow the suite", () => {
  for (const path of ["apps/server/src/database.ts", "apps/server/src/http-server.ts", "apps/server/src/types.ts",
    "apps/server/src/auth.ts", "apps/server/src/brand-new.ts", "apps/client-godot/project.godot",
    ".github/ci/scope.mjs", ".github/workflows/ci.yml", "package.json", "packages/game-data/core/roles.json",
    "tests/serving.mjs", "tools/three/pack-linux.py", "tests/bad name.test.mjs"]) expectFull(choose(doc, client, path));
  for (const files of [null, [], [{}], [null], Array(300).fill(changed(doc)),
    [{ ...changed(doc), status: "removed" }], [{ ...changed(doc), status: "renamed", previous_filename: client }],
    [{ ...changed(doc), previous_filename: client }]]) expectFull(selectChecks(files).jobs);
});

const base = "b".repeat(40), sha = "a".repeat(40);
const env = { GITHUB_REPOSITORY: "owner/repo", GITHUB_REF_NAME: "test", GITHUB_RUN_ATTEMPT: "1",
  GITHUB_EVENT_NAME: "push", GITHUB_SHA: sha, GITHUB_RUN_ID: "3" };
const run = { id: 1, head_sha: base, head_branch: "develop", head_repository: { full_name: env.GITHUB_REPOSITORY },
  path: ".github/workflows/ci.yml", status: "completed", conclusion: "success", event: "push" };
function plan({ before = base, event = {}, context = {}, prior = run, diff = {}, jobs } = {}) {
  return planChecks({ ...env, ...context }, { before, ...event }, path => {
    if (path.includes("head_sha=" + base)) return { workflow_runs: prior ? [prior] : [] };
    if (path.endsWith("/compare/" + base + "..." + sha)) {
      return { status: "ahead", merge_base_commit: { sha: base }, commits: [{ sha }], total_commits: 1,
        files: [changed(client), changed(host)], ...diff };
    }
    if (path.includes("head_sha=" + sha)) return { workflow_runs: jobs ? [{ ...run, id: 2, head_sha: sha }] : [] };
    if (path.includes("runs/2/jobs")) return { jobs };
    assert.fail(path);
  });
}

test("push and PR scopes require the right baseline and an unambiguous diff", () => {
  assert.equal(plan().jobs[0].suffix, " from " + base);
  const event = { pull_request: { base: { sha: base } } };
  assert.deepEqual(plan({ event, context: { GITHUB_EVENT_NAME: "pull_request" } }).jobs, plan().jobs);
  for (const prior of [null, { ...run, status: "in_progress" }, { ...run, conclusion: "failure" },
    { ...run, conclusion: "cancelled" }, { ...run, head_branch: "feature" }, { ...run, event: "pull_request" }])
    expectFull(plan({ prior }).jobs);
  for (const diff of [{ status: "diverged" }, { total_commits: 251 }, { commits: [{ sha: base }] },
    { merge_base_commit: { sha } }, { files: [] }]) expectFull(plan({ diff }).jobs);
  expectFull(plan({ before: "0".repeat(40) }).jobs);
  expectFull(plan({ event: { forced: true } }).jobs);
  expectFull(plan({ context: { GITHUB_RUN_ATTEMPT: "2" } }).jobs);
  expectFull(plan({ context: { GITHUB_EVENT_NAME: "workflow_dispatch" } }).jobs);
});

test("a scoped promotion requires every selected job on the same commit and base", () => {
  const jobs = [linux, windows].map(os => ({ head_sha: sha, name: `Verify from ${base} (${os})`, conclusion: "success" }));
  assert.equal(plan({ jobs }).previous.id, 2);
  assert.equal(plan({ jobs, diff: { files: [changed(client)] } }).previous.id, 2);
  assert.equal(plan({ jobs, prior: null }).previous, null);
  for (const override of [{ head_sha: base }, { name: "Verify from " + sha + " (" + windows + ")" },
    { conclusion: "skipped" }, { conclusion: "failure" }])
    assert.equal(plan({ jobs: [jobs[0], { ...jobs[1], ...override }] }).previous, null);
  assert.equal(plan({ jobs: [jobs[0]] }).previous, null);
});

test("tagged Windows packaging verifies once and still smoke-tests the server", () => {
  const workflow = readFileSync(".github/workflows/release.yml", "utf8");
  assert.equal(workflow.match(/npm run verify/g)?.length, 1);
  assert.doesNotMatch(workflow, /npm run release/);
  assert.match(workflow, /npm run smoke:server[\s\S]*node tools\/make-v1-release\.mjs/);
});
