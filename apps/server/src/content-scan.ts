// Shared between the authoring CLI (Node's type stripping) and server startup.
// Keep I/O confined to startup. The resolver reuses this exact, validated snapshot.
import { createHash } from "node:crypto";
import { existsSync, readFileSync, realpathSync, statSync } from "node:fs";
import { isAbsolute, relative, resolve } from "node:path";

type Schema = {
  version: number; protocol: string;
  core: Record<string, string>; extensions: Record<string, string>;
  enums: Record<string, string[]>; records: Record<string, Record<string, string | number>>;
};
type Pack = {id: string; version: string; dependencies?: string[]; conflicts?: string[]; expiresAt?: string};
type Manifest = {schemaVersion: number; packs: {id: string; directory: string; enabled: boolean}[]};
type Source = {pack: string; path: string};
type Reference = Source & {family: string; id: string};
// Dynamic JSON stays inside the scanner. Record hooks run only after schema checks.
type RecordData = Record<string, any>;
type Entry = Source & {value: RecordData};
type ScanOptions = { projectRoot?: string; now?: number; recordAdditions?: boolean };
const core = "core-hospitality";
const schemaFile = "schemas/content-v1.json";
export const stableIdFile = "schemas/persistent-ids.v1.json";
const fail = (path: string, message: string): never => { throw new Error(`${path}: ${message}`); };
const object = (value: unknown): value is RecordData =>
  value !== null && typeof value === "object" && !Array.isArray(value);
const validId = (v: unknown): v is string => typeof v === "string" && /^[a-z0-9]+([._-][a-z0-9]+)*$/.test(v);
const primitive: Record<string, (v: any) => boolean> = {
  id: validId,
  text: v => typeof v === "string" && v.trim().length > 0,
  directory: v => typeof v === "string" && v.split("/").every(validId),
  semver: v => typeof v === "string" && /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/.test(v),
  timestamp: v => typeof v === "string" && /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)$/.test(v)
    && Number.isFinite(Date.parse(v)) && new Date(v.slice(0,10)).toISOString().slice(0,10) === v.slice(0,10),
  boolean: v => typeof v === "boolean",
  number: Number.isFinite,
  integer: Number.isSafeInteger,
  positive: v => Number.isSafeInteger(v) && v > 0,
  cents: v => Number.isSafeInteger(v) && v >= 0,
  object,
  numbers: v => object(v) && Object.values(v).every(Number.isFinite),
};

function acyclic(kind: string, links: Map<string,string[]>, path: (key: string) => string) {
  const done = new Set<string>(), chain: string[] = [];
  function visit(key: string) {
    if (done.has(key)) return;
    if (chain.includes(key)) fail(path(key), `cyclic ${kind}: ${[...chain.slice(chain.indexOf(key)), key].join(" -> ")}`);
    chain.push(key);
    for (const next of links.get(key) ?? []) visit(next);
    chain.pop();
    done.add(key);
  }
  for (const key of links.keys()) visit(key);
}

function confined(root: string, file: string) {
  const candidate = resolve(root, file);
  if (!existsSync(candidate)) return fail(file, "missing file");
  const child = relative(root, realpathSync(candidate));
  if (isAbsolute(child) || child.startsWith("..") || !statSync(candidate).isFile()) fail(file,"expected a file inside the content root");
  return candidate;
}

export function scanContent(root: string, options: ScanOptions = {}) {
  root = realpathSync(root);
  const files = new Map<string,unknown>();
  function read<T>(name: string): T {
    const key = resolve(root, name);
    if (!files.has(key)) {
      const path = confined(root, name);
      try { files.set(key, JSON.parse(readFileSync(path, "utf8"))); }
      catch (error) { fail(name, `invalid JSON. ${(error as Error).message}`); }
    }
    return files.get(key) as T;
  }
  const schema = read<Schema>(schemaFile);
  if (schema.version !== 1 || schema.protocol !== "rro.v1") fail(schemaFile,"unsupported content schema or protocol");
  const now = options.now ?? Date.now();
  const ledger = read<{schemaVersion:number; ids: Record<string,string[]>; eventLinks:string[]}>(stableIdFile);
  if (ledger.schemaVersion !== schema.version || !object(ledger.ids) || !Array.isArray(ledger.eventLinks)) fail(stableIdFile,"invalid compatibility ledger");
  const entries = new Map<string,Map<string,Entry>>(), pending: Reference[] = [];
  const hooks: Array<{type: string; entry: Entry}> = [];
  const packs = new Map<string,Pack>(), paths = new Map<string,string>();
  const assets = new Set<string>(), eventLinks = new Set<string>();
  function define(family: string, id: string, item: Entry) {
    const list = entries.get(family) ?? new Map<string,Entry>();
    const previous = list.get(id);
    if (previous) fail(item.path,`duplicate ${family} "${id}" already defined at ${previous.path}`);
    list.set(id,item);
    entries.set(family,list);
  }
  function reference(family: string, id: string, source: Source) {
    pending.push({family,id,pack:source.pack,path:source.path});
  }
  // # declares a stable ID, @ resolves an ID after all packs have been read.
  function check(type: string|number, value: any, pack: string, path: string, parent?: Entry): void {
    const mismatch = () => fail(path,`expected ${type}, got ${value === undefined ? "missing field" : JSON.stringify(value).slice(0,70)}`);
    if (typeof type === "number") { if (value !== type) mismatch(); return; }
    if (type.startsWith("map:")) {
      if (!object(value)) return mismatch();
      for (const [key,item] of Object.entries(value)) {
        if (!validId(key)) fail(path,"expected ID keys");
        check(type.slice(4),item,pack,`${path}.${key}`);
      }
    } else if (type.endsWith("[]")) {
      if (!Array.isArray(value)) return mismatch();
      value.forEach((item,i) => check(type.slice(0,-2),item,pack,`${path}[${i}]`));
    } else if (type.endsWith("?")) {
      if (value !== null) check(type.slice(0,-1),value,pack,path,parent);
    } else if (type[0] === "@" || type[0] === "#") {
      if (!validId(value)) return mismatch();
      if (type[0] === "@") reference(type.slice(1),value,{pack,path});
      else define(type.slice(1),value,parent ?? {pack,path,value:{}});
    } else if (type === "pack") {
      if (value !== pack) fail(path,`expected containing pack "${pack}"`);
    } else if (Object.hasOwn(primitive,type)) {
      if (!primitive[type]!(value)) mismatch();
    } else if (Object.hasOwn(schema.enums,type)) {
      if (!schema.enums[type]!.includes(value)) fail(path,`expected one of ${schema.enums[type]!.join(", ")}, got ${JSON.stringify(value)}`);
    } else {
      const fields = schema.records[type] ?? fail(schemaFile,`unknown type "${type}"`);
      if (!object(value)) return mismatch();
      const entry = {pack,path,value};
      for (const key of Object.keys(value)) {
        if (key.endsWith("?") || (!Object.hasOwn(fields,key) && !Object.hasOwn(fields,key+"?"))) fail(path+"."+key,`unknown ${type} field in schema v${schema.version}`);
      }
      for (const [field,rule] of Object.entries(fields)) {
        const key = field.replace(/\?$/,"");
        if (field !== key && !Object.hasOwn(value,key)) continue;
        check(rule,value[key],pack,path+"."+key,entry);
      }
      hooks.push({type,entry});
    }
  }

  const manifest = read<Manifest>("manifest.json");
  check("Manifest",manifest,core,"manifest.json");
  const known = new Set<string>(), folders = new Set<string>();
  for (const {id,directory,enabled} of manifest.packs) {
    const path = directory+"/pack.json";
    if (known.has(id) || folders.has(directory)) fail("manifest.json",`duplicate pack or directory "${id}" at ${directory}`);
    known.add(id); folders.add(directory);
    if (!enabled) continue;
    const pack = read<Pack>(path);
    check("Pack",pack,id,path);
    if (pack.id !== id || (id === core && directory !== "core")) fail(path,`pack must match manifest "${id}" and core must use core/`);
    if (pack.expiresAt && Date.parse(pack.expiresAt) <= now) fail(path+".expiresAt",`enabled pack "${id}" has expired`);
    packs.set(id,pack); paths.set(id,path);
  }
  if (!packs.has(core)) fail("manifest.json",`enable ${core}`);
  const dependencies = new Map<string,string[]>();
  for (const [id,pack] of packs) {
    const path = paths.get(id)!;
    const deps = pack.dependencies ?? [];
    for (const name of deps) if (!packs.has(name)) fail(path+".dependencies",`missing or disabled pack "${name}" required by "${id}"`);
    for (const name of pack.conflicts ?? []) if (packs.has(name)) fail(path+".conflicts",`disable conflicting pack "${name}"`);
    dependencies.set(id,deps);
  }
  acyclic("pack dependency",dependencies,id=>paths.get(id)!);
  for (const {id,directory,enabled} of manifest.packs) {
    if (!enabled) continue;
    const base = id === core;
    for (const [file,type] of Object.entries(base ? schema.core : schema.extensions)) {
      const name = base ? file : directory+"/"+file;
      if (!base && !existsSync(resolve(root,name))) continue;
      check(type,read(name),id,name);
    }
  }

  const assetRoot = options.projectRoot && realpathSync(options.projectRoot);
  function asset(path: string, source: Entry) {
    if (assets.has(path)) return;
    if (assetRoot) {
      try { if (!statSync(confined(assetRoot,path)).size) fail(path,"empty file"); }
      catch (error) { fail(source.path,`missing or invalid asset ${(error as Error).message}`); }
    }
    assets.add(path);
  }
  const ids = (family: string) => entries.get(family) ?? new Map<string,Entry>();
  const parents = new Map<string,string[]>(), prerequisites = new Map<string,string[]>();
  const recipe = read<{tiers:string[];styles:string[]}>("operations.json");
  const activeTrees = new Set<string>();
  for (const id of Object.keys(read<Record<string,string[]>>("core/table-service.json"))) {
    if (!ids("furniture").has(id)) fail("core/table-service.json."+id,"service directions reference unknown furniture");
  }
  for (const {type,entry} of hooks) {
    const {path,pack,value:v} = entry;
    const refs = (group:string, field:string) => {
      for (const id of Object.keys(v[field] ?? {})) reference(group,id,{pack,path:path+"."+field+"."+id});
    };
    switch (type) {
      case "Role":
        if (v.kind === "subclass" && !v.parentRoleId) fail(path+".parentRoleId","subclass requires a parent");
        if (v.kind === "base") for (const field of ["schemaVersion","basePayCents","fundamentalStatId","attributeWeights","branches","primaryTaskMode"]) {
          if (!(field in v)) fail(path+"."+field,"required on base roles");
        }
        if (v.parentRoleId === "owner") fail(path+".parentRoleId","owner is a historical role");
        parents.set(v.id,v.parentRoleId ? [v.parentRoleId] : []);
        refs("attribute","attributeWeights");
        if (v.primaryTaskMode && !schema.enums.Grammar!.includes(v.primaryTaskMode)) reference("task",v.primaryTaskMode,{pack,path:path+".primaryTaskMode"});
        break;
      case "Tree": {
        if (activeTrees.has(v.roleId)) fail(path,`duplicate progression tree for ${v.roleId}`);
        activeTrees.add(v.roleId);
        const branchIds = ids("role").get(v.roleId)?.value.branches?.map((b: RecordData)=>b.id) ?? [];
        for (const [branch,skills] of Object.entries<RecordData[]>(v.branches)) {
          if (!branchIds.includes(branch)) fail(path+".branches."+branch,`unknown branch on ${v.roleId}`);
          if (skills.some(skill=>skill.effect.branchId && skill.effect.branchId !== branch)) fail(path+".branches."+branch,"mismatched skill effect branch");
        }
        const skills: RecordData[] = [v.fundamentals,...Object.values(v.branches)].flat();
        for (const skill of skills) {
          const source = ids("skill").get(skill.id)!.path;
          if (skill.effect.roleId !== v.roleId) fail(source+".effect.roleId",`expected ${v.roleId}`);
          if (skill.requires && !skills.some(other=>other.id === skill.requires)) fail(source+".requires",`unknown prerequisite "${skill.requires}" on ${v.roleId}`);
          prerequisites.set(skill.id,skill.requires ? [skill.requires] : []);
        }
        break;
      }
      case "Activity": {
        if (!v.phases.length || new Set(v.phases.map((phase:RecordData)=>phase.id)).size !== v.phases.length) fail(path+".phases","expected unique activity phases");
        for (const field of ["successActions","riskActions"]) {
          if (v[field].length !== v.phases.length) fail(path+"."+field,"expected one action per phase");
          v.phases.forEach((phase: RecordData,i: number)=>{
            if (!phase.actions.includes(v[field][i])) fail(`${path}.${field}[${i}]`,`action "${v[field][i]}" is missing from phase "${phase.id}"`);
          });
        }
        break;
      }
      case "Event":
        if (Date.parse(v.endsAt) <= Date.parse(v.startsAt)) fail(path+".endsAt","must follow startsAt");
        break;
      case "Furniture":
        refs("role","roleEffects");
        asset(`apps/client-godot/assets/objects/generated/${v.assetId ?? v.id}.png`,entry);
        if (v.eventId) {
          const link = v.id+"@"+v.eventId;
          const event = ids("event").get(v.eventId);
          if (event && Date.parse(event.value.endsAt) <= now && !ledger.eventLinks.includes(link)) fail(path+".eventId",`new reference to expired event "${v.eventId}"`);
          eventLinks.add(link);
        }
        break;
      case "Item": asset(`apps/client-godot/assets/items/${v.iconId.replaceAll(".","-")}.png`,entry); break;
      case "Equipment": refs("role","roleSlots"); break;
      case "Rules": refs("role","jobOpenings"); break;
      case "Surface": asset(`artwork/construction/floors/${v.assetId}.png`,entry); break;
      case "Wall": asset(`artwork/construction/${v.assetId}-solid/0.png`,entry); break;
      case "Voice": asset(`apps/client-godot/assets/sound/guests/${v.id}.bank`,entry); break;
      case "Fragment":
        refs("voice","lengthMs");
        for (const voice of ids("voice").keys()) if (!(v.lengthMs[voice]>0)) fail(path+".lengthMs",`missing timing for voice "${voice}"`);
        break;
      case "Variant":
        if (!recipe.tiers.includes(v.tier) || !recipe.styles.includes(v.style)) fail(path,`unknown supplier tier or style "${v.tier} / ${v.style}"`);
        break;
    }
  }
  for (const {family,id,path,pack} of pending) {
    const target = ids(family).get(id) ?? fail(path,`unknown ${family} "${id}". Check its spelling and enable the providing pack`);
    if (target.pack !== pack && target.pack !== core && !dependencies.get(pack)!.includes(target.pack))
      fail(path,`${family} "${id}" is from "${target.pack}". Add it to dependencies in ${paths.get(pack)}`);
  }
  acyclic("role inheritance",parents,id=>ids("role").get(id)!.path);
  acyclic("skill prerequisites",prerequisites,id=>ids("skill").get(id)!.path);
  for (const [id,item] of ids("role")) if (item.value.kind === "base" && !activeTrees.has(id)) fail(item.path,`missing base progression for "${id}"`);

  // Normal generation can never bless a removed ID or changed placement footprint.
  const stable: Record<string,string[]> = {};
  for (const [family,list] of [...entries].sort(([a],[b])=>a < b ? -1 : 1)) {
    stable[family] = [...list].map(([id,{value:v}])=>family === "furniture" ? `${id}@${v.width}x${v.height}` : id).sort();
  }
  for (const [family,stored] of Object.entries(ledger.ids)) {
    const actual = new Set(stable[family]);
    for (const id of stored) if (!actual.has(id)) fail(stableIdFile,`unsafe removal or resize of ${family} "${id}". Restore the definition or migrate existing saves`);
  }
  if (!options.recordAdditions) {
    for (const [family,list] of Object.entries(stable)) {
      const recorded = new Set(ledger.ids[family]);
      for (const id of list) if (!recorded.has(id)) fail(stableIdFile,`unrecorded ${family} "${id}". Review and run node tools/content-bindings.mjs --record-additions`);
    }
    if (eventLinks.size !== ledger.eventLinks.length || ledger.eventLinks.some(key=>!eventLinks.has(key))) fail(stableIdFile,"review changed event links and run node tools/content-bindings.mjs --record-additions");
  }
  const live = (family: string) => [...ids(family).values()].map(item=>item.value)
    .filter(v=>v.id !== "owner" && v.employmentMode !== "ownership" && v.roleId !== "owner")
    .sort((a,b)=>a.id < b.id ? -1 : 1);
  const roles = live("role").map(v=>({id:String(v.id),label:String(v.label)}));
  const activities = live("activity").map(v=>({id:String(v.id),roleId:String(v.roleId),grammar:String(v.grammar),lane:String(v.lane)}));
  const contract = createHash("sha256").update(JSON.stringify({schema,roles,activities,assets:[...assets].sort()})).digest("hex");
  function readJson<T>(name: string): T {
    const key = resolve(name);
    return files.has(key) ? files.get(key) as T : fail(name,"file was not validated");
  }
  function readOptional<T>(name: string, fallback: T): T {
    return files.has(resolve(name)) ? readJson<T>(name) : fallback;
  }
  return {manifest,readJson,readOptional,roles,activities,contract,schema,
    ledger:{schemaVersion:schema.version,ids:stable,eventLinks:[...eventLinks].sort()}};
}
