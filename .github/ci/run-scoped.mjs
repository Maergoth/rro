import { execFileSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

export function selectedFiles({ tests, modules }) {
  if (!tests?.length || !tests.every(name => /^[a-z0-9-]+$/.test(name))) throw new Error("Invalid test selection");
  const files = new Set(tests.map(name => `tests/${name}.test.mjs`));
  if (modules.length) {
    for (const name of readdirSync("tests")) {
      if (!name.endsWith(".test.mjs")) continue;
      const source = readFileSync("tests/" + name, "utf8");
      if (modules.some(mod => source.includes(`dist/server/${mod}.js`))) files.add("tests/" + name);
    }
  }
  return [...files].sort();
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const files = selectedFiles(JSON.parse(process.env.RRO_CHECK_JOB));
  console.log(`Running ${files.length} test files: ${files.join(" ")}`);
  execFileSync(process.execPath, ["--test", ...files], { stdio: "inherit" });
}
