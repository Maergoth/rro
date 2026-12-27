// Exercise the same camera path with the server's actual street parcels.
// A fresh in-memory world contains no saved characters or private homes.
import {createDatabase} from "../../dist/server/database.js";
import {loadContent} from "../../dist/server/content.js";
import {commute} from "../../dist/server/commute.js";
import {mkdirSync,writeFileSync} from "node:fs";
import {resolve} from "node:path";

const dir=resolve("run/relay-study");
mkdirSync(dir,{recursive:true});
const db=createDatabase(":memory:",loadContent());
try {
  const now=Date.parse("2026-08-12T18:15:00Z");
  const regionId="us-mid-atlantic";
  const {places}=commute(db,"probe",{regionId,action:"places"},now);
  for (const station of places.filter(p=>p.kind==="fuel")){
    const {x,z}=station;
    const {chunks}=commute(db,"probe",{regionId,action:"chunks",x,z},now);
    const output=resolve(dir,station.id+".json");
    writeFileSync(output,JSON.stringify({regionId,places,chunks,origin:station}));
    console.log(station.branchName,x,z,output);
  }
} finally {
  db.close();
}
