import { readFileSync } from "node:fs";

// A standalone ZIP includes one guide, without its neighbouring docs.
// Keep in-page jumps local and link other guides to this release's source.
export function standaloneGuide(name, revision = process.env.GITHUB_SHA || "master") {
  const source = readFileSync(new URL(`../docs/${name}`, import.meta.url), "utf8");
  const base = `https://github.com/Maergoth/rro/blob/${revision}/docs/`;
  return source.replace(/\]\(([^)#\s][^)\s]*)\)/g, (match, target) =>
    target.includes(":") ? match : `](${new URL(target, base).href})`);
}
