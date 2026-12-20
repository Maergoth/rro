import { execFileSync } from "node:child_process";
import { appendFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const branches = new Set(["develop", "test", "master"]);
const required = ["Verify (ubuntu-latest)", "Verify (windows-latest)"];

function github(path) {
  return JSON.parse(execFileSync("gh", ["api", path], {
    encoding: "utf8", timeout: 15000, maxBuffer: 4 * 1024 * 1024
  }));
}

// Read GitHub's own job results. A successful promotion that skipped the
// matrix is never proof by itself. Keep looking for the actual test run.
export function previousVerification({ GITHUB_REPOSITORY: repo, GITHUB_SHA: sha, GITHUB_RUN_ID: id }, api = github) {
  const actions = `repos/${repo}/actions`;
  const { workflow_runs: runs } = api(`${actions}/workflows/ci.yml/runs?head_sha=${sha}&event=push&per_page=20`);
  for (const run of runs.sort((a, b) => b.run_number - a.run_number)) {
    if (String(run.id) === id || run.head_sha !== sha || run.event !== "push" ||
        run.head_repository?.full_name !== repo || run.path !== ".github/workflows/ci.yml" ||
        !branches.has(run.head_branch) || ["queued", "pending", "waiting"].includes(run.status)) continue;
    // A more recent failure or cancellation takes precedence over an old pass.
    if (run.status !== "completed" || run.conclusion !== "success") return null;
    const { jobs } = api(`${actions}/runs/${run.id}/jobs?filter=latest`);
    const passed = required.every(name => jobs.some(job =>
      job.name === name && job.head_sha === sha && job.conclusion === "success"));
    if (passed) return run;
    if (!jobs.some(job => job.name === "Check previous verification" && job.conclusion === "success") ||
        jobs.some(job => job.name.startsWith("Verify") && job.conclusion !== "skipped")) return null;
  }
  return null;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  let previous;
  try {
    previous = previousVerification(process.env);
  } catch {
    console.warn("::warning::Could not verify the previous GitHub run. Running both platforms.");
  }
  const message = previous
    ? `Reusing Windows and Linux checks from [${previous.head_branch} #${previous.run_number}](${previous.html_url}) for \`${previous.head_sha}\`.`
    : "Running the full Windows and Linux checks for this commit.";
  console.log(message);
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, message + "\n");
  appendFileSync(process.env.GITHUB_OUTPUT, `verified=${Boolean(previous)}\n`);
}
