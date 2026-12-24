import { execFileSync } from "node:child_process";
import { appendFileSync, readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { full, selectChecks } from "./scope.mjs";

const branches = new Set(["develop", "test", "master"]);
const required = ["Verify (ubuntu-latest)", "Verify (windows-latest)"];

function github(path) {
  return JSON.parse(execFileSync("gh", ["api", path], {
    encoding: "utf8", timeout: 15000, maxBuffer: 4 * 1024 * 1024
  }));
}

function trustedRuns(repo, sha, api) {
  const { workflow_runs: runs } = api(`repos/${repo}/actions/workflows/ci.yml/runs?head_sha=${sha}&event=push&per_page=20`);
  return runs.filter(run => run.head_sha === sha && run.event === "push" &&
    run.head_repository?.full_name === repo && run.path === ".github/workflows/ci.yml" &&
    branches.has(run.head_branch)).sort((a, b) => b.run_number - a.run_number);
}

// A skipped promotion isn't proof. Only reuse a full run or every scoped
// job for the exact same pair of commits, never a subset or another base.
export function previousVerification({ GITHUB_REPOSITORY: repo, GITHUB_SHA: sha, GITHUB_RUN_ID: id }, api = github, scoped = []) {
  for (const run of trustedRuns(repo, sha, api)) {
    if (String(run.id) === id || ["queued", "pending", "waiting"].includes(run.status)) continue;
    // A more recent failure or cancellation takes precedence over an old pass.
    if (run.status !== "completed" || run.conclusion !== "success") return null;
    const { jobs } = api(`repos/${repo}/actions/runs/${run.id}/jobs?filter=latest`);
    const passed = names => names.length && names.every(name => jobs.some(job =>
      job.name === name && job.head_sha === sha && job.conclusion === "success"));
    if (passed(required) || passed(scoped)) return run;
    if (!jobs.some(job => job.name === "Check previous verification" && job.conclusion === "success") ||
        jobs.some(job => job.name.startsWith("Verify") && job.conclusion !== "skipped")) return null;
  }
  return null;
}

export function planChecks(env, event, api = github) {
  const { GITHUB_REPOSITORY: repo, GITHUB_SHA: sha, GITHUB_EVENT_NAME: kind } = env;
  if (env.GITHUB_RUN_ATTEMPT !== "1" || !["push", "pull_request"].includes(kind))
    return full("Manual run or retry");

  const base = kind === "push" ? event.before : event.pull_request?.base?.sha;
  let plan = full("No successful baseline");
  // A failed, skipped or still-running predecessor may have introduced
  // untested changes outside this diff. Never narrow CI on that basis.
  if (/^[0-9a-f]{40}$/.test(base) && !/^0+$/.test(base) && !event.forced) {
    const [prior] = trustedRuns(repo, base, api);
    if (prior?.status === "completed" && prior.conclusion === "success") {
      const diff = api(`repos/${repo}/compare/${base}...${sha}`);
      if (diff.status === "ahead" && diff.merge_base_commit?.sha === base &&
          diff.commits?.at(-1)?.sha === sha && diff.total_commits === diff.commits.length) {
        plan = selectChecks(diff.files);
        for (const job of plan.jobs) if (!job.full) job.suffix = " from " + base;
      } else plan = full("Incomplete or divergent comparison");
    }
  }
  if (kind === "push" && branches.has(env.GITHUB_REF_NAME) && plan.jobs.length) {
    const names = plan.jobs.filter(job => !job.full).map(job => `Verify${job.suffix} (${job.os})`);
    plan.previous = previousVerification(env, api, names);
  }
  return plan;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  let plan;
  try {
    plan = planChecks(process.env, JSON.parse(readFileSync(process.env.GITHUB_EVENT_PATH, "utf8")));
  } catch {
    console.warn("::warning::Could not verify the comparison or previous checks. Running both platforms.");
    plan = full("Verification lookup unavailable");
  }
  const { previous, reason, jobs } = plan;
  const message = previous
    ? `Reusing [${previous.head_branch} #${previous.run_number}](${previous.html_url}) for \`${previous.head_sha}\`.`
    : reason + ". " + (jobs.length ? jobs.map(job =>
      `\n- ${job.os} — ${job.full ? "full suite" : job.tests.length + " selected test files plus direct imports"}${job.godot ? " and headless Godot" : ""}`).join("") : "No build or gameplay tests needed.");
  console.log(message);
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, message + "\n");
  appendFileSync(process.env.GITHUB_OUTPUT,
    `skip=${Boolean(previous) || !jobs.length}\nmatrix=${jobs.length ? JSON.stringify(jobs) : ""}\n`);
}
