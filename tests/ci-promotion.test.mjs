import test from "node:test";
import assert from "node:assert/strict";
import { previousVerification } from "../.github/ci/prior-verification.mjs";

const env = { GITHUB_REPOSITORY: "owner/repo", GITHUB_SHA: "a".repeat(40), GITHUB_RUN_ID: "3" };
function run(id, branch, extra = {}) {
  return { id, run_number: id, head_branch: branch, head_sha: env.GITHUB_SHA,
    head_repository: { full_name: env.GITHUB_REPOSITORY }, path: ".github/workflows/ci.yml",
    event: "push", status: "completed", conclusion: "success", ...extra };
}
const develop = run(1, "develop");
const integration = run(2, "test");
const master = run(3, "master");
const matrix = ["ubuntu-latest", "windows-latest"].map(os => ({
  name: "Verify (" + os + ")", head_sha: env.GITHUB_SHA, conclusion: "success"
}));
const reused = [{ name: "Check previous verification", conclusion: "success" },
  { name: "Verify", conclusion: "skipped" }];

function check(runs, results = {}) {
  return previousVerification(env, path => {
    const base = "repos/owner/repo/actions";
    if (path === base + "/workflows/ci.yml/runs?head_sha=" + env.GITHUB_SHA + "&event=push&per_page=20") {
      return { workflow_runs: runs };
    }
    const match = path.match(/^repos\/owner\/repo\/actions\/runs\/(\d+)\/jobs\?filter=latest$/);
    assert.ok(match, path);
    const jobs = results[match[1]];
    assert.ok(jobs, "Unexpected job lookup for " + match[1]);
    return { jobs };
  });
}

test("promotions point to the run that actually tested both platforms", () => {
  assert.equal(check([master]), null);
  assert.equal(check([develop, master], { 1: matrix }), develop);
  assert.equal(check([develop, integration, master], { 2: reused, 1: matrix }), develop);
  assert.equal(check([integration, master], { 2: reused }), null);
  assert.equal(check([develop, integration], { 2: matrix }), integration);
  assert.equal(check([develop, run(4, "test", { status: "queued" })], { 1: matrix }), develop);
});

test("another SHA, repository, workflow, feature branch or PR cannot authorize a promotion", () => {
  for (const extra of [{ head_sha: "b".repeat(40) }, { head_repository: { full_name: "other/repo" } },
    { head_branch: "feature" }, { path: ".github/workflows/release.yml" }, { event: "pull_request" }]) {
    assert.equal(check([{ ...develop, ...extra }]), null);
  }
});

test("missing, skipped and failed jobs trigger verification even with older successes", () => {
  for (const result of [{ status: "in_progress" }, { conclusion: "failure" }, { conclusion: "cancelled" }]) {
    assert.equal(check([develop, { ...integration, ...result }]), null);
  }
  for (const jobs of [[], [matrix[0]], [matrix[1]], [matrix[0], { ...matrix[1], head_sha: "b".repeat(40) }],
    [matrix[0], { ...matrix[1], conclusion: "skipped" }], [matrix[1], { ...matrix[0], conclusion: "failure" }]]) {
    assert.equal(check([develop, integration], { 2: jobs }), null);
  }
});
