import assert from "node:assert/strict";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { scanContent } from "../dist/server/content-scan.js";
import { loadContent } from "../dist/server/content.js";
import { ACTIVITY, CONTENT_CONTRACT, ROLE } from "../dist/server/content-bindings.js";
import { generateBindings, renderBindings } from "../tools/content-bindings.mjs";

const data = "packages/game-data", fair = "seasonal/summer-street-fair";
const read = path => JSON.parse(readFileSync(path,"utf8"));

function fixture(t) {
  const root = mkdtempSync(join(tmpdir(),"rro-bindings-"));
  t.after(()=>rmSync(root,{recursive:true,force:true}));
  cpSync(data,root,{recursive:true});
  function edit(file,change) {
    const path = join(root,file+".json");
    const value = read(path);
    change(value);
    writeFileSync(path,JSON.stringify(value));
  }
  function addPack(id,fields = {}) {
    const dir = join(root,"packs",id);
    mkdirSync(dir,{recursive:true});
    writeFileSync(join(dir,"pack.json"),JSON.stringify({id,label:id,type:"seasonal",priority:34,schemaVersion:1,version:"1.0.0",...fields}));
    edit("manifest",m=>m.packs.push({id,directory:"packs/"+id,enabled:true}));
    return (file,value)=>writeFileSync(join(dir,file+".json"),JSON.stringify(value));
  }
  const scan = (options={})=>scanContent(root,{now:Date.parse("2028-01-01T00:00:00Z"),...options});
  return {root,edit,addPack,scan};
}

test("generation reproduces both checked-in bindings from the same live registry, independent of authoring order", t=>{
  generateBindings(true);
  const {root,edit,scan} = fixture(t);
  const registry = loadContent(root);
  assert.deepEqual(new Set(Object.values(ROLE)),new Set(registry.roleById.keys()));
  assert.deepEqual(new Set(Object.values(ACTIVITY)),new Set(registry.activityById.keys()));
  assert.ok(!Object.values(ROLE).includes("owner"));
  const initial = scan({projectRoot:process.cwd()});
  assert.equal(initial.contract,CONTENT_CONTRACT);
  for (const [name,code] of renderBindings(initial)) {
    assert.equal(readFileSync(name,"utf8").replaceAll("\r\n","\n"),code);
  }
  edit("core/roles",r=>r.reverse());
  edit("core/activities",r=>r.activities.reverse());
  assert.deepEqual(renderBindings(scan()),renderBindings(initial));
  edit("core/roles",r=>{r.find(item=>item.id==="chef").label="Kitchen Lead";});
  assert.throws(()=>loadContent(root),/bindings do not match.*generate:bindings/);
  assert.match([...renderBindings(scan()).values()].find(code=>code.startsWith("#")),/Kitchen Lead/);
});

test("the runtime and compiler reject unknown fields, bad versions and malformed nested records with source locations", t=>{
  const {root,edit,scan} = fixture(t);
  edit("core/activities",r=>{r.activities[1].phases[0].actons=[];});
  assert.throws(()=>loadContent(root),/core\/activities\.json\.activities\[1\]\.phases\[0\]\.actons: unknown Phase/);
  edit("core/activities",r=>{delete r.activities[1].phases[0].actons;r.activities[0].lane="maybe";});
  assert.throws(()=>scan(),/lane: expected one of.*maybe/);
  edit("core/activities",r=>{r.schemaVersion=2;});
  assert.throws(()=>scan(),/core\/activities\.json\.schemaVersion: expected 1, got 2/);
  edit(fair+"/pack",r=>{r.schemaVersion=2;});
  assert.throws(()=>scan(),/summer-street-fair\/pack\.json\.schemaVersion/);
  edit("manifest",r=>{r.packs[1].directory="../outside";});
  assert.throws(()=>scan(),/manifest\.json\.packs\[1\]\.directory/);
});

test("declared dependencies resolve across packs, with explicit conflicts, cycles and expiry", t=>{
  const {edit,scan,addPack}=fixture(t);
  const addSchool=addPack("school");
  const addBakery=addPack("bakery");
  addSchool("roles",[{id:"apprentice",kind:"subclass",label:"Apprentice",parentRoleId:"cook"}]);
  addBakery("roles",[{id:"pastry",kind:"subclass",label:"Pastry",parentRoleId:"apprentice"}]);
  assert.throws(()=>scan(),/bakery\/roles\.json.*apprentice.*school.*dependencies/);
  edit("packs/bakery/pack",v=>{v.dependencies=["school"];});
  assert.throws(()=>scan(),/unrecorded role.*record-additions/);
  assert.ok(scan({recordAdditions:true}).roles.some(r=>r.id==="pastry"));
  edit("packs/school/pack",v=>{v.dependencies=["bakery"];});
  assert.throws(()=>scan(),/cyclic pack dependency: school -> bakery -> school/);
  edit("packs/school/pack",v=>{v.dependencies=[];v.conflicts=["bakery"];});
  assert.throws(()=>scan(),/conflicting pack "bakery"/);
  edit("packs/school/pack",v=>{v.conflicts=[];v.expiresAt="2027-12-31T23:59:59Z";});
  assert.throws(()=>scan(),/school\/pack\.json\.expiresAt.*expired/);
  edit("manifest",r=>{r.packs.find(p=>p.id==="school").enabled=false;});
  assert.throws(()=>scan(),/missing or disabled pack "school".*bakery/);
});

test("inheritance and progression cycles include the failing chain", t=>{
  const {edit,scan,addPack}=fixture(t);
  const add=addPack("extras");
  const role=(id,parentRoleId)=>({id,parentRoleId,label:id,kind:"subclass"});
  add("roles",[role("east","west"),role("west","east")]);
  assert.throws(()=>scan(),/cyclic role inheritance: east -> west -> east/);
  add("roles",[role("east","gone")]);
  assert.throws(()=>scan(),/\.parentRoleId: unknown role "gone"/);
  add("roles",[]);
  edit("core/role-progression",r=>{const s=r.roles[0].fundamentals;s[0].requires=s[1].id;s[1].requires=s[0].id;});
  assert.throws(()=>scan(),/cyclic skill prerequisites: .+ -> .+ -> /);
});

test("historical seasonal placements survive expiry but cannot acquire new links after an event ends", t=>{
  const {edit,scan}=fixture(t);
  assert.ok(scan().ledger.eventLinks.includes("summer-patio-two@street-fair-week"));
  edit(fair+"/furniture",rows=>rows.push({...rows[0],id:"extra-patio"}));
  assert.throws(()=>scan({recordAdditions:true}),/furniture\.json.*eventId: new reference to expired event "street-fair-week"/);
  edit(fair+"/events",rows=>{rows[0].endsAt="2029-01-01T00:00:00Z";});
  assert.ok(scan({recordAdditions:true}).ledger.eventLinks.includes("extra-patio@street-fair-week"));
  edit(fair+"/events",rows=>{rows[0].startsAt="2029-01-02T00:00:00Z";});
  assert.throws(()=>scan(),/endsAt: must follow startsAt/);
});

test("new definitions cannot override saved IDs and recording additions never blesses a removal or resize", t=>{
  const {edit,scan}=fixture(t);
  const fin=read(join(data,fair,"furniture.json"))[0];
  edit(fair+"/furniture",rows=>rows.push(fin));
  assert.throws(()=>scan({recordAdditions:true}),/duplicate furniture.*already defined/);
  edit(fair+"/furniture",rows=>{rows.pop();rows[0].width++;});
  assert.throws(()=>scan({recordAdditions:true}),/unsafe removal or resize of furniture/);
  edit(fair+"/furniture",rows=>{rows[0].width--;});
  edit("operations",r=>r.items[0].variants.pop());
  assert.throws(()=>scan({recordAdditions:true}),/unsafe removal or resize of variant/);
});

test("asset and cross-catalog failures identify the authoring row and target",t=>{
  const {root,edit,scan}=fixture(t);
  edit("core/furniture",rows=>{rows[0].assetId="missing-chest";});
  assert.throws(()=>scan({projectRoot:process.cwd()}),/core\/furniture\.json\[0\].*asset.*missing-chest\.png/);
  assert.throws(()=>loadContent(root),/bindings do not match/);
  edit("menu/catalog",r=>{r.items[0].fragmentId="missing.fragment";});
  assert.throws(()=>scan(),/fragmentId: unknown fragment "missing\.fragment"/);
  edit("core/role-equipment",r=>{r.shiftRewards[0].artId="unknown-art";});
  assert.throws(()=>scan(),/artId: unknown item "unknown-art"/);
});
