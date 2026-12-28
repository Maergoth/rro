// Only narrow CI for components with known regression coverage. Shared services,
// contracts, generated content, build inputs and unmatched paths keep both jobs.
export const linux = "ubuntu-latest";
export const windows = "windows-latest";
export const full = reason => ({ reason, jobs: [linux, windows].map(os => ({ os, full: true, godot: true })) });

const launcher = new Set([
  "Play.cmd", "Play RTX.cmd", "Play Vulkan.cmd",
  ...["ClientLauncher.cs", "ServerLauncher.cs", "PackageCredits.cs", "ServerPerformance.cs", "ServerRemote.cs",
    "remote-admin/bridge.mjs", "remote-admin/index.html", "remote-admin/app.css", "remote-admin/app.js",
    "share-bootstrap.ps1", "share-update.ps1", "share-windows.py", "check-share-windows.py",
    "windows_patch.py", "windows_notices.py", "windows_client.py", "check-packaged-client.py",
    "desktop.mjs", "check-installed-account.gd"]
    .map(file => "tools/three/" + file)
]);
const windowsTests = "desktop-launcher launcher-release-handoff remote-admin windows-client-launcher update-delta update-patch update-retention update-retention-server".split(" ");
const clientTests = "client-reliability-v1 release-boundary-v1 finishes guest-cadence local-guest menu-presentation pinball";
const checkedDocs = /^(?:README\.md|docs\/(?:design\/.*|ALPHA_FEATURES|ALPHA_BACKLOG|GAME_DESIGN_DOCUMENT|ACTIVITIES|POLISH)\.md)$/;
const art = /^(?:artwork\/|apps\/client-godot\/assets\/|planning\/art-references\/|tools\/art\/|docs\/ART_DIRECTION\.md$|tests\/supplier-shape\.mjs$)/;
const artTools = new Set([
  "casework.py", "fleet.py", "operations.py", "stock_review.py", "supplier_finishes.py",
  "stage.mjs", "audit-assets.mjs", "coach-glazing.mjs", "car-bays.mjs", "crowd-lods.mjs"
].map(file => "tools/three/" + file));

// Exercise the surrounding gameplay as well as the individual module. The
// scoped runner also adds any test importing a changed server module directly.
const gameplay = [
  ["housing", /^(?:home-(?:layout|cabinets|sleep|occupancy|snapshot|visits|wardrobe|loan)|household|housing|exterior)$/,
    "family-housing home-snapshot home-switches home-visits closet household housing finishes personal-upkeep personal-inventory style-shop property-market commute hardship furniture-effects-v1 furniture-live-v1"],
  ["inventory", /^(?:personal-inventory|style-shop|closet)$/,
    "closet style-shop personal-inventory inventory-v1 gear-editions household housing home-visits world-shop shift-loot personal-upkeep"],
  ["travel", /^(?:dealership|parking|vehicle-terms|shared-ride|street-presence|starting-car|commute|commute-xp|personal-devices|phone)$/,
    "commute commute-xp dealership street-presence starting-car phone household housing home-visits personal-inventory personal-upkeep account-roster inventory-v1 district-market"],
  ["leisure", /^(?:fishing|fishing-gear|arcade|arcade-replay|parlor(?:-darts|-pinball|-pool|-stakes)?)$/,
    "arcade fishing parlor pinball career phone home-visits housing social personal-inventory"],
  ["skills", /^(?:web-talents|mastery|crew-paths)$/,
    "crew-mastery crew-paths crew-rounds skill-stats starter-ranks web-talents duty-xp attributes career work-assessment server-tips working-owner"]
];

export function selectChecks(files) {
  if (!Array.isArray(files) || !files.length || files.length >= 300) return full("Missing or potentially truncated comparison");
  const groups = new Set(), modules = new Set();
  const suites = new Map([[linux, new Set()], [windows, new Set()]]);
  function add(group, tests, os = linux) {
    groups.add(group);
    for (const name of tests.split(" ")) suites.get(os).add(name);
  }

  for (const file of files) {
    // Renames and removals may break consumers of the original path.
    if (!["added", "modified"].includes(file?.status) || typeof file.filename !== "string" || file.previous_filename)
      return full("Removed, renamed or unrecognized file change");
    const path = file.filename;
    if (launcher.has(path)) {
      add("launchers", [...windowsTests, "release-boundary-v1", "server-errors"].join(" "), windows);
    } else if (art.test(path) || artTools.has(path)) {
      add("art", clientTests + " operations room-plans dealership");
    } else if (checkedDocs.test(path)) {
      add("documentation contracts", "release-boundary-v1");
    } else if (/^docs\/.+\.md$/.test(path)) {
      continue;
    } else if (/^apps\/client-godot\/(?:scripts\/[\w/-]+\.(?:gd|gdshader|gdshaderinc|tscn)(?:\.uid)?|main\.tscn)$/.test(path) ||
               /^tools\/three\/(?:check-[a-z0-9-]+|measure-assets)\.gd$/.test(path) ||
               path === "tools/three/coworker-fixture.mjs") {
      add("client", clientTests);
    } else if (/^tests\/[a-z0-9-]+\.test\.mjs$/.test(path)) {
      const name = path.slice("tests/".length, -".test.mjs".length);
      add("edited tests", name, windowsTests.includes(name) ? windows : linux);
    } else {
      const module = /^apps\/server\/src\/([a-z0-9-]+)\.ts$/.exec(path)?.[1];
      const match = module && gameplay.find(([, pattern]) => pattern.test(module));
      if (!match) return full("Shared or unmapped inputs");
      modules.add(module);
      add(match[0], match[2] + " alpha-career alpha-economy alpha-network live-service-v1");
    }
  }
  const jobs = [];
  for (const [os, tests] of suites) {
    if (!tests.size) continue;
    jobs.push({ os, tests: [...tests].sort(), modules: os === linux ? [...modules].sort() : [],
      godot: os === linux && (groups.has("client") || groups.has("art")),
      art: os === linux && groups.has("art"),
      backlog: os === linux && groups.has("documentation contracts") });
  }
  return { jobs, reason: [...groups].sort().join(", ") || "Documentation only" };
}
