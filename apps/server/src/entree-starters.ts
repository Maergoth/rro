import {recipeItem,type Board} from "./menu-board.js";
import type {Database} from "./types.js";

type Context=Record<string,unknown>;
const saladsAndColdSoups=new Set(["garden","wedge","caprese","beet","gazpacho","leek-soup"]);
export function entreeStarter(id:unknown,board?:Board){
  const recipe=recipeItem(id,board);
  return recipe?.kind==="starter" && (recipe.family==="Soup" || recipe.family==="Salad" || saladsAndColdSoups.has(recipe.id));
}

// The first entree and its soup or salad have separate seats and trays.
// Release both to runners together, whichever plate the chef finished first.
export function pairedPlates(db:Database,party:string,c:Context){
  const rows=db.prepare(`SELECT id,context_json FROM service_tasks WHERE party_id=? AND state='completed'
    AND activity_id='chef-plate-inspection' AND json_extract(context_json,'$.orderedAt')=?
    AND (json_extract(context_json,'$.pairedStarter') IS NOT NULL OR json_extract(context_json,'$.withEntree')=1)`)
    .all(party,Number(c.orderedAt));
  if(rows.length<2){
    if(rows[0])db.prepare("UPDATE service_tasks SET context_json=json_set(context_json,'$.waitingForPair',1) WHERE id=?")
      .run(rows[0].id!);
    return;
  }
  const pair=rows.map(row=>JSON.parse(String(row.context_json)) as Context);
  for(const row of rows)db.prepare("UPDATE service_tasks SET context_json=json_remove(context_json,'$.waitingForPair') WHERE id=?")
    .run(row.id!);
  return {main:pair.find(t=>t.pairedStarter)!,starter:pair.find(t=>t.withEntree)!};
}
