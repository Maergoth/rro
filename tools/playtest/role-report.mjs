// node tools/playtest/role-report.mjs [directory with crew.mjs summaries]
import assert from "node:assert/strict";
import {readFileSync, writeFileSync} from "node:fs";
import {resolve} from "node:path";
import {fileURLToPath} from "node:url";
import {loadContent} from "../../dist/server/content.js";
import {challengeKind} from "../../dist/server/visual-tasks.js";

const root=fileURLToPath(new URL("../../",import.meta.url));
const input=process.argv[2]??resolve(root,"run/playtest");
const output=resolve(root,"docs/playtests/ACTIVITY-COVERAGE.md");
const {content}=loadContent(resolve(root,"packages/game-data"));
const roles=content.roles.filter(role=>role.kind==="base");
const catalog=content.activities.map(({id,roleId:role})=>({
  id,role,game:challengeKind({owner_role_id:role,activity_id:id})
}));
const byId=new Map(catalog.map(row=>[row.id,row]));
assert.equal(byId.size,catalog.length,"Duplicate activity ID");
for(const row of catalog)assert.ok(roles.some(role=>role.id===row.role),row.id);

const sum=items=>items.reduce((a,b)=>a+b,0);
const count=n=>n.toLocaleString("en-US");
const code=s=>"`"+s+"`";
const games=[...new Set(catalog.map(row=>row.game))].sort();
function session(label,name){
  const summary=JSON.parse(readFileSync(resolve(input,name+"-summary.json"),"utf8"));
  assert.equal(summary.name,name);
  const records=new Map();
  for(const {id,role,game,n,completed,expired} of summary.issued){
    assert.deepEqual(byId.get(id),{id,role,game},name+" disagrees with the built activity catalog for "+id);
    assert.ok(!records.has(id) && n>0 && completed+expired===n,name+" needs one settled row for "+id);
    records.set(id,{issued:n,completed,expired,scripted:0});
  }
  let cover=0;
  for(const [worker,results] of Object.entries(summary.outcomes)){
    assert.equal(sum(Object.values(results.activities)),results.finished,name+" "+worker);
    for(const [id,n] of Object.entries(results.activities)){
      const row=records.get(id);
      assert.ok(row,name+" has an unissued finish for "+id);
      row.scripted+=n;
      assert.ok(row.scripted<=row.completed,name+" has excess finishes for "+id);
      if(byId.get(id).role!==(summary.duties?.[worker]??worker))cover+=n;
    }
  }
  return {name,label,records,cover,care:summary.outcomes.manager.apologies??0};
}

const runs=[
  session("Lunch","seven-lunch-full-paced-visit"),
  session("Lunch +","coordinated-seven-lunch-full-paced-visit"),
  session("Rush","seven-rush-full-adaptive-visit"),
  session("Rush +","coordinated-seven-rush-full-adaptive-visit"),
];
function tally(rows,subset=runs){
  const records=subset.flatMap(run=>rows.map(({id})=>run.records.get(id)).filter(Boolean));
  const total=key=>sum(records.map(r=>r[key]));
  const scripted=total("scripted");
  return {issued:total("issued"),scripted,other:total("completed")-scripted,expired:total("expired"),
    seen:rows.filter(({id})=>subset.some(run=>run.records.has(id))).length};
}
const pair=({issued,scripted})=>issued?count(issued)+" / "+count(scripted):"—";
const byGame=game=>catalog.filter(a=>a.game===game);
const totals=tally(catalog);
const observed=games.filter(game=>tally(byGame(game)).seen).length;
const lines=[];
function table(headers,rows){
  lines.push("| "+headers.join(" | ")+" |","| "+headers.map(()=>"---").join(" | ")+" |");
  for(const row of rows)lines.push("| "+row.join(" | ")+" |");
  lines.push("");
}
function sessionRow(label,subset){
  const {issued,scripted,other,expired}=tally(catalog,subset);
  return [label,...[issued,scripted,other,expired,sum(subset.map(s=>s.cover)),sum(subset.map(s=>s.care))].map(count)];
}
function series(rows){
  return [...runs.map(run=>pair(tally(rows,[run]))),pair(tally(rows))];
}
const columns=[...runs.map(run=>run.label),"Total"];
const groups=catalog.map(row=>({...row,...tally([row])}));
const labels=rows=>rows.map(({id})=>code(id)).join(", ");
lines.push("# Seven-player activity coverage","",
  "**"+totals.seen+" of "+catalog.length+" activity IDs** and **"+observed+" of "+games.length+
  " games** appeared in four one-hour shifts. The scripts finished "+count(totals.scripted)+" of "+count(totals.issued)+
  " issued tickets across "+groups.filter(row=>row.scripted).length+" distinct activities.","",
  "Lunch used paced seating. Rush used adaptive seating. **+** marks coordinated play. The Cook gave the Chef first access to plating and the Manager used Guest Care.","");
table(["Session","Issued","Scripted finishes","Other finishes","Expired","Cross-role finishes","Apologies"],
  [...runs.map(run=>sessionRow(run.label,[run])),sessionRow("**All**",runs)]);
lines.push("Other finishes have a completed server ticket without a scripted finish. Cross-role finishes are included under the ticket’s original station. Apologies are separate commands. Owners ordered stock and set the seating policy outside the ticket system.","");
if(totals.expired)lines.push("Expired "+labels(groups.filter(row=>row.expired))+" ("+count(totals.expired)+").","");
lines.push("## By station and game","",
  "Cells show **issued / finished by scripts**. A dash means no ticket appeared in that run. It does not establish whether an activity is available in other modes, via a separate control or under different conditions. Games for unobserved IDs come from the built challenge mapping.","");
function group(label,rows){
  return [label,tally(rows).seen+" / "+rows.length,...series(rows)];
}
table(["Station","IDs seen",...columns],roles.map(role=>group(role.label,catalog.filter(row=>row.role===role.id))));
table(["Game","IDs seen",...columns],games.map(game=>group(code(game),byGame(game))));
lines.push("## Activity IDs","","Each cell uses the same **issued / scripted** counts. A dash means unobserved.","");
for(const role of roles){
  lines.push("### "+role.label,"");
  const rows=groups.filter(row=>row.role===role.id).sort((a,b)=>b.issued-a.issued || a.id.localeCompare(b.id,"en"));
  table(["Activity ID","Game",...columns],rows.map(row=>[code(row.id),row.game,...series([row])]));
}
lines.push("## Regenerate","",
  "After building the server, run "+code("node tools/playtest/role-report.mjs")+" from the project root. The report reads the following [crew playtest](../../tools/playtest/crew.mjs) summaries from "+code("run/playtest")+" without starting any shifts.","",
  ...runs.map(({name,label})=>"- **"+label+"** "+code(name+"-summary.json")),"");
writeFileSync(output,lines.join("\n"));
console.log({output,...totals,activities:catalog.length,observedGames:observed,games:games.length});
