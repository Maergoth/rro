import test from "node:test";
import assert from "node:assert/strict";
import {once} from "node:events";
import {loadContent} from "../dist/server/content.js";
import {createDatabase} from "../dist/server/database.js";
import {signup,login,addCharacter,authenticateToken,selectCharacter} from "../dist/server/auth.js";
import {createHttpServer} from "../dist/server/http-server.js";
import {LiveService} from "../dist/server/live-service.js";
import {retireCharacter} from "../dist/server/retirement.js";
import {closeMonths} from "../dist/server/career.js";
import {worldDate} from "../dist/server/calendar.js";

const reg=loadContent();
const credentials={username:"remove_me",password:"TestCrew1904!",email:"remove@example.invalid",displayName:"Robin"};
const signIn={login:credentials.username,password:credentials.password};
function fixture(t){
  const db=createDatabase(":memory:",reg);
  t.after(()=>db.close());
  const {account,sessionToken:token}=signup(db,reg,credentials);
  const id=account.characterId;
  const confirm={id,confirmName:account.displayName};
  return {db,account,token,id,confirm,remove:()=>retireCharacter(db,account,token,confirm)};
}

test("delete requires an exact name, ownership and another character, with a fresh roster and safe session fallback",async t=>{
  const {db,account,token,id,confirm}=fixture(t);
  const live=new LiveService(db,reg,10,5);
  const server=createHttpServer(db,reg,live);
  server.listen(0,"127.0.0.1");
  await once(server,"listening");
  try{
    async function request(body,status=200,key=token,suffix=body?"/delete":""){
      const res=await fetch("http://127.0.0.1:"+server.address().port+"/v1/characters"+suffix,{
        method:body?"POST":"GET",headers:{authorization:"Bearer "+key,"content-type":"application/json"},
        body:JSON.stringify(body)
      });
      const value=await res.json();
      assert.equal(res.status,status,JSON.stringify(value.error));
      return value;
    }
    await request(confirm,409);
    const second=addCharacter(db,reg,account,"Pat");
    const third=addCharacter(db,reg,account,"Lane");
    const stranger=signup(db,reg,{...credentials,username:"other",email:"other@example.invalid"});
    await request(confirm,404,stranger.sessionToken);
    for(const confirmName of [undefined,{},true,"robin","Robin "])await request({id,confirmName},400);
    const old=login(db,signIn).sessionToken;
    const initial=await request();
    const unchanged=await request({id:third.characterId,confirmName:"Lane"});
    assert.equal(unchanged.selectedId,id);
    const roster=await request(confirm);
    assert.deepEqual(roster,await request());
    assert.equal(roster.accountCents,initial.accountCents);
    assert.equal(roster.selectedId,second.characterId);
    assert.deepEqual(roster.characters.map(row=>row.name),["Pat"]);
    assert.equal(login(db,signIn).account.characterId,second.characterId);
    await request(undefined,401,old);
    await request({id},404,token,"/select");
    await request(confirm,404);
    await request({id:second.characterId,confirmName:"Pat"},409);
    assert.ok(db.prepare("SELECT 1 FROM pending_character_fees WHERE character_id=?").get(second.characterId));
  }finally{server.close();live.stop();}
});

test("retirement rejects stale sessions, shift work, active businesses, loans and auction liabilities",t=>{
  const {db,id,account,token,remove}=fixture(t);
  const other=addCharacter(db,reg,account,"Pat");
  selectCharacter(db,account,token,other.characterId);
  assert.throws(remove,/character changed/);
  selectCharacter(db,other,token,id);
  const house=db.prepare("SELECT id FROM restaurants WHERE owner_character_id IS NULL AND status='active' LIMIT 1").get().id;
  db.prepare("UPDATE restaurants SET owner_character_id=? WHERE id=?").run(id,house);
  assert.throws(remove,/restaurant/);
  db.prepare("UPDATE restaurants SET owner_character_id=NULL WHERE id=?").run(house);
  db.prepare("INSERT INTO service_shifts(id,restaurant_id,state,opened_at,closes_at) VALUES('current',?,'open',1,999)").run(house);
  db.prepare("INSERT INTO shift_presences(service_shift_id,character_id,kind,joined_at,last_seen_at) VALUES('current',?,'employee',1,1)").run(id);
  assert.throws(remove,/shift/);
  db.exec("UPDATE shift_presences SET left_at=2");
  assert.throws(remove,/shift/);
  db.exec("UPDATE service_shifts SET state='closed'");
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,monthly_cents) VALUES(?,'mini',997)").run(id);
  db.prepare("INSERT INTO vehicle_contracts(character_id,sku,edition,price,payment,balance,start_period) VALUES(?,'mini',0,100,1,24,1)").run(id);
  assert.throws(remove,/financed/);
  db.exec("UPDATE vehicle_contracts SET balance=0");
  db.exec("INSERT INTO world_shop_days(day,item_id,price_cents,stock_limit) VALUES(123,'prize',10,1)");
  db.prepare("INSERT INTO world_bids(day,account_id,character_id,generation,bid,placed_at) VALUES(123,?,?,1,10,1)").run(account.id,id);
  assert.throws(remove,/auction/);
  db.exec("UPDATE world_bids SET result='won'");
  remove();
  assert.ok(db.prepare("SELECT 1 FROM world_bids WHERE character_id=?").get(id));
  assert.ok(db.prepare("SELECT 1 FROM shift_presences WHERE character_id=?").get(id));
  assert.equal(db.prepare("SELECT 1 FROM personal_vehicles WHERE character_id=?").get(id),undefined);
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
});

test("retirement atomically releases homes, keys, crew, parking and inventory without wiping accrued bills or generating future ones",t=>{
  const {db,id,account,token,remove}=fixture(t);
  const other=addCharacter(db,reg,account,"Pat").characterId;
  for(const key of [id,other])db.prepare("INSERT INTO player_housing(character_id) VALUES(?)").run(key);
  db.prepare("INSERT INTO home_access(owner_id,visitor_id,can_move) VALUES(?,?,1),(?,?,1)").run(id,other,other,id);
  db.prepare("INSERT INTO crews VALUES(?,'ABC')").run(id);
  db.prepare("INSERT INTO crew_members VALUES(?,?,'any',0)").run(other,id);
  db.prepare("INSERT INTO personal_vehicles(character_id,sku,monthly_cents) VALUES(?,'mini',997)").run(id);
  db.prepare("UPDATE personal_ownership SET occurred_at=0 WHERE character_id=?").run(id);
  db.prepare("INSERT INTO street_parking(character_id,sku,region_id,x,z,yaw) VALUES(?,'mini','us-mid-atlantic',1,2,3)").run(id);
  db.exec("CREATE TEMP TRIGGER fail BEFORE DELETE ON personal_vehicles BEGIN SELECT RAISE(ABORT,'rollback'); END;");
  assert.throws(remove,/rollback/);
  assert.equal(authenticateToken(db,token).characterId,id);
  assert.equal(db.prepare("SELECT count(*) n FROM home_access").get().n,2);
  db.exec("DROP TRIGGER fail");
  remove();
  for (const table of ["street_parking","personal_vehicles","crews","crew_members","home_access"])
    assert.equal(db.prepare("SELECT count(*) n FROM "+table).get().n,0,table);
  assert.equal(db.prepare("SELECT character_id FROM player_housing").get().character_id,other);
  const {year,month}=worldDate();
  closeMonths(db,reg,Date.UTC(year,month+2,10));
  const bills=db.prepare("SELECT billed_cents FROM personal_statements WHERE character_id=?").all(id);
  assert.equal(bills.length,1);
  assert.ok(bills[0].billed_cents>=0&&bills[0].billed_cents<=997);
  assert.deepEqual(db.prepare("PRAGMA foreign_key_check").all(),[]);
});
