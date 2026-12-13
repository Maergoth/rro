// Run on the host with filesystem access. There is no player-facing expansion endpoint.
import {existsSync} from "node:fs";
import {DatabaseSync} from "node:sqlite";
import {expandDistrict} from "../../dist/server/opponents.js";
const [file,region,expected,rows]=process.argv.slice(2);
if(!file||!existsSync(file)||!region||!expected||!rows)throw new Error(
  "Usage: node tools/three/expand-region.mjs <existing database> <region id> <current capacity> <new rows>");
const db=new DatabaseSync(file);
try{
  db.exec("PRAGMA busy_timeout = 5000");
  const count=expandDistrict(db,region,Number(expected),Number(rows));
  console.log(region+" now has "+count+" addresses. All existing assignments have been retained.");
}finally{db.close();}
