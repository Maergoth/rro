import {walkAreas} from "./sanitation.js";
import type {Database,Snapshot} from "./types.js";
import type {Coworkers} from "./coworkers.js";

const remarks:Record<string,string>={
  service:"Could you check on our order?",food:"Something was off with the food.",
  cleanliness:"Could someone clean this up?",value:"That wasn't what we expected for the price.",
  ambience:"It's been uncomfortable over here."
};

export function managerFloor(db:Database,team:Coworkers,enabled:boolean,state:Snapshot) {
  const house=String(state.shift.restaurantId),shift=String(state.shift.id);
  const staff=enabled?team.floor(shift,house):[];
  const areas=walkAreas(db,house,shift);
  const reviews=db.prepare(`SELECT p.table_label label,r.rating,r.summary FROM restaurant_reviews r
    JOIN parties p ON p.id=r.party_id WHERE p.service_shift_id=? AND p.departed_at IS NOT NULL
    ORDER BY r.created_at DESC LIMIT 12`).all(shift);
  const issues:Record<string,string>={};
  for(const party of state.parties){
    const recovery=party.recovery as {eligible:boolean;complaint?:string;dimension:string};
    if(recovery?.eligible)issues[String(party.id)]=recovery.complaint || remarks[recovery.dimension] || "Can we talk?";
  }
  const reading=state.checkResult;
  const visit=reading && state.parties.some(p=>p.id===reading.spotId)?
    {partyId:reading.spotId,message:issues[reading.spotId]??reading.message}:null;
  return {areas,staff,reviews,issues,visit};
}
