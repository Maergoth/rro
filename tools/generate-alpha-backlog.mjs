import assert from "node:assert/strict";
import {readFileSync,statSync,writeFileSync} from "node:fs";

const root=new URL("../",import.meta.url);
const read=path=>readFileSync(new URL(path,root),"utf8").replaceAll("\r\n","\n");
const check=process.argv.includes("--check")||process.argv.includes("--require-complete");
const {target,categories,tasks,schemaVersion}=JSON.parse(read("planning/alpha-backlog.json"));
assert.equal(schemaVersion,3);
assert.equal(target,"Alpha 2 (0.2)");
const categoryIds=new Set(categories.map(c=>c.id));
assert.ok(categories.length && categoryIds.size===categories.length,"Duplicate or missing categories");
assert.equal(new Set(tasks.map(t=>t.id)).size,tasks.length,"Duplicate task ID");
for(const t of tasks){
  assert(categoryIds.has(t.categoryId)&&/^[A-Z]+-\d{2}$/.test(t.id),"Unknown category or invalid ID "+t.id);
  assert(["Verified","Partial","Open"].includes(t.status),t.id+" needs a status");
  for(const field of ["title","description","acceptance","remaining"]){
    assert(typeof t[field]==="string"&&!/[|\r\n]/.test(t[field]),t.id+" has an invalid "+field);
    if(field!=="remaining")assert(t[field].trim(),t.id+" needs "+field);
  }
  assert.equal(!t.remaining.trim(),t.status==="Verified",t.id+" must identify unfinished checks until verified");
  if(t.status!=="Open"){
    assert(t.evidence.some(file=>file.startsWith("docs/")),t.id+" needs a guide");
    assert(t.evidence.some(file=>/^(tools|tests)\//.test(file)),t.id+" needs a check");
  }
  for(const path of t.evidence){
    assert(/^(tests|tools|docs)\/[\w.\/-]+$/.test(path)&&!path.includes(".."),"Invalid path for "+t.id);
    assert(statSync(new URL(path,root)).isFile(),"Missing evidence for "+t.id);
  }
}

const verified=tasks.filter(t=>t.status==="Verified").length;
const features=[
  "# "+target+" feature list","",
  "**"+tasks.length+" outcomes for a small to medium-sized restaurant MMO.** Build a career with friends. Learn each station, get paid, improve your home and come back to a world that remembers your choices.","",
  "The [roadmap](ALPHA_ROADMAP.md) explains the order of work. The [test list](ALPHA_BACKLOG.md) links each outcome to its evidence. The [scope review](design/ALPHA-SCOPE-REVIEW.md) records the cuts from the original 240 entries.",""
];
const backlog=[
  "# "+target+" acceptance checks","",
  "**"+verified+" of "+tasks.length+" verified.** "+(verified===tasks.length?
    "The current Alpha 2 checks passed on the development build. See the reports for the test setup and limits.":
    (tasks.length-verified)+" still need the checks described below."),"",
  "The [expanded home catalog, lighting and auction checks](ALPHA_2_CHANGES.md#verification) extend the housing and economy coverage.","",
  "[Multiplayer dinner](ALPHA_DINING.md) · [Floor service](ALPHA_FLOOR.md) · [Careers and money](ALPHA_CAREER.md) · [Kitchen, housing and Windows](ALPHA_REHEARSAL.md)","",
  "See the [feature list](ALPHA_FEATURES.md) for the player experience and the [release gate](V1_RELEASE_GATE.md) for build checks. Edit [the source list](../planning/alpha-backlog.json), record the result and run `npm run generate:backlog`. The [historical review](design/ALPHA-SCOPE-REVIEW.md) stays outside the completion count.",""
];
for(const category of categories){
  const group=tasks.filter(t=>t.categoryId===category.id);
  assert(group.length,"No tasks for "+category.id);
  features.push("## "+category.name,"",category.focus,"","| ID | Feature | What players can do |","|---|---|---|");
  backlog.push("## "+category.name,"","| ID | Check | Status | Evidence |","|---|---|---|---|");
  for(const t of group){
    features.push("| "+t.id+" | **"+t.title+"** | "+t.description+" |");
    const refs=t.evidence.map(path=>"["+path.split("/").at(-1).replace(/\.test\.mjs$|\.md$|\.gd$|\.mjs$/,"")+"](../"+path+")").join(" · ");
    backlog.push("| "+t.id+" | "+t.acceptance+" | **"+t.status+"**"+(t.remaining?" "+t.remaining:"")+" | "+refs+" |");
  }
  features.push("");
  backlog.push("");
}
function render(path,lines){
  const body=lines.join("\n").trimEnd()+"\n";
  if(check)assert(read(path)===body,"Regenerate "+path);
  else writeFileSync(new URL(path,root),body);
}
render("docs/ALPHA_FEATURES.md",features);
render("docs/ALPHA_BACKLOG.md",backlog);
console.log(target+" · "+verified+" of "+tasks.length+" checks verified");
if(process.argv.includes("--require-complete")){
  const unverified=tasks.filter(t=>t.status!=="Verified").map(t=>t.id);
  const unchecked=(read("docs/POLISH.md").match(/^- \[ \] /gm)??[]).length;
  if(unverified.length||unchecked){
    if(unverified.length)console.error("Still to verify in Alpha 2 — "+unverified.join(", "));
    if(unchecked)console.error(unchecked+" unchecked playtest items");
    process.exitCode=1;
  }
}
