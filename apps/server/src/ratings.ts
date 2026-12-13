// A shared shop projection for the server, standalone studio and HTML directory.
// Keep role modifiers and the simulation's detailed inputs independent of shop labels.
type Stats=Record<string,number>;
const score=(n:number)=>Math.min(10,Math.max(0,Math.round(n)));

export function furnitureRatings(s:Stats) {
  const work=Object.entries(s).filter(([k])=>!["ambience","comfort","community","reliability","cleanability","noise","waste","breakage"].includes(k));
  const strength=Math.max(0,...work.map(([,value])=>value));
  return {
    form:score(1+(s.ambience??0)*.50+(s.comfort??0)*.45+(s.community??0)*.3),
    function:score((s.cleanability??5)*.22+(s.reliability??5)*.24+Math.min(10,strength)*.36)
  };
}

export function floorRatings(s:Stats) {
  return {form:score((s.ambience??0)*10/14),function:score((s.sanitation??0)*10/12)};
}

// Cents per completed task for tools worn in the working role.
// Short-lived stationery costs more per dollar of purchase price than durable kit.
export function equipmentUpkeep(i:{id:string;artId?:string;kind:string;priceCents:number;durability?:number}) {
  if (i.kind!=="equipment")return 0;
  const model=i.artId??i.id;
  const usesPerPoint=model==="server-click-pen"?2:/pad|notebook|book|cards/.test(model)?8:45;
  return Math.max(1,Math.round(i.priceCents/(Math.max(1,i.durability??50)*usesPerPoint)));
}

// Monthly charge per owned unit, including items left in storage.
export function itemMonthlyCents(priceCents:number) {
  return priceCents>0 ? Math.max(1,Math.round(priceCents/50)) : 0;
}

// Legacy garages charged 1% of the old list. New personal cars use age-based terms.
export function vehicleMonthlyCents(priceCents:number) {
  return priceCents>0 ? Math.max(1,Math.round(priceCents/100)) : 0;
}

// Original starter pieces predate per-shift upkeep. Use the authored amount where available.
export function furnitureUpkeep(i:{upkeepCents?:number;costCents:number}){
  return i.upkeepCents??Math.round(i.costCents*.004);
}
