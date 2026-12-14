import { ApiError } from "./types.js";
import { readFileSync } from "node:fs";

// Index 0 is the free outfit. Append cuts at the end to preserve existing saves.
type Garment={model:string,label:string,priceCents:number,stat:string,rating:number,
  bonus?:"controlled"|"risk"|"party"|"house"};
export const tailoring=JSON.parse(readFileSync("packages/game-data/core/tailoring.json","utf8")) as
  Record<"top"|"legs"|"shoes",Garment[]>;

// All haircuts are free. The apron field remains for compatibility with older saves.
const bounds = { head: 20, hair: 24, tone: 14, beard: 5, top: tailoring.top.length+1, apron: 3,
  legs: tailoring.legs.length+1, shoes: tailoring.shoes.length+1 };
const colors = ["primary","secondary","hair_primary","hair_secondary"];
const flags = ["broad","earrings","towel"];
const skin = ["ffe0ca","f7c8a7","edb994","e0a57d","db996f","c97f57","b97350","aa6748","945639","80452f","6c3c2c","583023","4d2a21","3e221b"];

// Appearance never grants items. Only the role loadout can supply a tray or tools.
export function creatorPatch(input: unknown) {
  if (!input || typeof input !== "object" || Array.isArray(input)) throw new ApiError(400,"Invalid creator record.");
  const data:Record<string,unknown> = {apron:2,...input};
  const out: Record<string, number | string | boolean> = {};
  for (const [key,max] of Object.entries(bounds)) {
    const value = data[key];
    if (typeof value !== "number" || !Number.isInteger(value) || value < 0 || value >= max) throw new ApiError(400,"Invalid selection for "+key);
    out[key] = value;
  }
  for (const key of colors) {
    const value = data[key];
    if (typeof value !== "string" || !/^[0-9a-fA-F]{6}$/.test(value)) throw new ApiError(400,"Invalid color for "+key);
    out[key] = value.toLowerCase();
  }
  for (const key of flags) {
    const value = data[key];
    if (typeof value !== "boolean") throw new ApiError(400,"Invalid option for "+key);
    out[key] = value;
  }
  if (out.earrings || out.towel) throw new ApiError(400,"Carry accessories from the shop instead.");
  if (Object.keys(data).length !== Object.keys(out).length) throw new ApiError(400,"Unknown appearance field.");
  return { record: JSON.stringify(out), primaryColor:"#"+out.primary, secondaryColor:"#"+out.secondary,
    hairColor:"#"+out.hair_primary, skinTone:"#"+skin[Number(out.tone)], hairStyle:"cut-"+out.hair };
}
