import assert from "node:assert/strict";
import { once } from "node:events";
import test from "node:test";
import { signup } from "../dist/server/auth.js";
import { loadContent } from "../dist/server/content.js";
import { createDatabase } from "../dist/server/database.js";
import { createHttpServer } from "../dist/server/http-server.js";
import { foundRestaurant } from "../dist/server/layout-service.js";
import {ServiceAfterPrep} from "./serving.mjs";
import { district } from "../dist/server/opponents.js";

const registry = loadContent(), regionId = "us-mid-atlantic";
function fixture(t) {
  const db = createDatabase(":memory:", registry);
  const live = new ServiceAfterPrep(db, registry, 10, 5);
  t.after(() => { live.stop(); db.close(); });
  return { db, live };
}

test("district addresses match the map and NPC crews are stable by venue, concept and size", t => {
  const { db, live } = fixture(t);
  const other = fixture(t).live;
  const regions = live.listWorld().countries.flatMap(country => country.regions);
  const crews = new Set();
  for (const region of regions) {
    const venues = live.listRestaurants(region.id);
    const replica = new Map(other.listRestaurants(region.id).map(row => [row.id, row.staff]));
    assert.equal(venues.length, region.sites.length);
    for (const site of region.sites) {
      const venue = venues.find(row => row.id === site.id);
      assert.equal(venue.cell, site.cell);
      assert.equal(venue.serving, Boolean(site.serving));
      assert.equal("staff" in site, false);
      assert.deepEqual(venue.staff, replica.get(site.id));
      assert.equal(new Set(venue.staff.map(member => member.name)).size, venue.staff.length);
      assert.ok(venue.staff.every(member => member.npc && registry.roleById.has(member.roleId)));
      for (const role of ["manager", "server", "cook"]) assert.ok(venue.staff.some(member => member.roleId === role));
      crews.add(JSON.stringify(venue.staff));
    }
  }
  assert.equal(crews.size, regions.flatMap(region => region.sites).length);
  assert.equal(db.prepare("SELECT COUNT(*) n FROM characters").get().n, 0);
  const venues = live.listRestaurants(regionId);
  const counter = venues.find(row => row.concept === "Breakfast Counter");
  const dining = venues.find(row => row.concept === "Tasting Room");
  assert.ok(dining.staff.length > counter.staff.length);
  assert.ok(dining.staff.some(member => member.roleId === "chef"));
  assert.ok(!counter.staff.some(member => member.roleId === "chef"));
  db.prepare("UPDATE restaurants SET build_width=40, build_height=30 WHERE id=?").run(counter.id);
  assert.ok(live.listRestaurants(regionId).find(row => row.id === counter.id).staff.length > counter.staff.length);
});

test("the regional endpoint lists active hires and owners, protects private data and fills NPC openings", async t => {
  const { db, live } = fixture(t);
  const login = name => signup(db, registry, {
    username: name, displayName: name, email: name+"@example.invalid", password: "Restaurant2026!",
  });
  const owner = login("Priya"), hire = login("Sasha"), viewer = login("Quinn");
  const restaurant = foundRestaurant(db, registry, owner.account, { name: "Pine Hill", regionId, finance: true });
  live.ensureNpcShifts();
  const shift = live.openShift(restaurant.id, owner.account);
  live.apply(viewer.account, restaurant.id, { roleId: "manager", note: "Private application" });
  const server = createHttpServer(db, registry, live);
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => server.close());
  const base = "http://127.0.0.1:" + server.address().port + "/v1/";
  const list = async () => {
    const response = await fetch(base+"regions/"+regionId+"/restaurants", {
      headers: { authorization: "Bearer " + viewer.sessionToken },
    });
    assert.equal(response.status, 200);
    const { restaurants } = await response.json();
    const data = JSON.stringify(restaurants);
    assert.doesNotMatch(data, /treasury|cashCents|characterId|accountId|salary|upkeep|replacementValue|Private application|@example/i);
    for (const person of [owner, hire, viewer]) assert.ok(!data.includes(person.account.characterId));
    for (const venue of restaurants) {
      assert.equal(typeof venue.rating, "number");
      assert.equal(typeof venue.sanitation, "number");
      assert.equal(typeof venue.concept, "string");
      assert.equal(venue.serving, !!district(db,regionId).find(site => site.id === venue.id).serving);
      for (const person of venue.staff) {
        assert.deepEqual(Object.keys(person).sort(),person.npc?["level","name","npc","roleId"]:person.isOwner?["isOwner","name","npc","roleId"]:["name","npc","roleId"]);
        if(person.npc)assert.ok(Number.isInteger(person.level) && person.level>=1 && person.level<=5);
      }
    }
    return restaurants;
  };
  const work = async (id, roleId) => {
    const response = await fetch(base+"restaurants/"+id+"/apply", {
      method: "POST", body: JSON.stringify({ roleId }),
      headers: { authorization: "Bearer " + hire.sessionToken, "content-type": "application/json" },
    });
    assert.equal(response.status, 201);
  };
  const quit = () => db.prepare("UPDATE employments SET status='quit' WHERE character_id=?").run(hire.account.characterId);
  const house = async () => (await list()).find(row => row.id === restaurant.id);
  await work(restaurant.id, "cook");
  const playerVenue = await house();
  assert.equal(playerVenue.jobOpenings,null);
  assert.equal(playerVenue.cell,db.prepare("SELECT cell FROM district_sites WHERE restaurant_id=?").get(restaurant.id).cell);
  assert.equal(playerVenue.serving, true);
  assert.equal(playerVenue.liveShift.id, shift.id);
  assert.deepEqual(playerVenue.staff, [
    { name: "Priya", roleId: "host-busser", isOwner: true, npc: false },
    { name: "Sasha", roleId: "cook", npc: false },
  ]);
  quit();
  live.closeShift(shift.id);
  assert.deepEqual((await house()).staff, playerVenue.staff.slice(0,1));
  assert.equal((await house()).serving, false);
  const rival = (await list()).find(row => row.isNpc && row.jobOpenings.length);
  const [roleId]=rival.jobOpenings;
  await work(rival.id, roleId);
  const hired = (await list()).find(row => row.id === rival.id);
  assert.deepEqual(hired.jobOpenings,rival.jobOpenings.slice(1));
  const expected = structuredClone(rival.staff);
  const replace=expected.findIndex(member=>member.roleId===roleId);
  expected[replace<0?expected.length:replace]={name:"Sasha",roleId,npc:false};
  assert.deepEqual(hired.staff, expected);
  quit();
  const restored=(await list()).find(row => row.id === rival.id);
  assert.deepEqual(restored.staff,rival.staff);
  assert.deepEqual(restored.jobOpenings,rival.jobOpenings);
});
