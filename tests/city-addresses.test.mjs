import assert from "node:assert/strict";
import test from "node:test";
import {brotliDecompressSync} from "node:zlib";
import {addressBooks,addressSurvey,marketAddresses,serviceAddresses} from "../dist/server/city-addresses.generated.js";
import {cityPlans,surveyRevision} from "../dist/server/city-atlas.generated.js";

test("every playable region has an address book from the same survey",()=>{
  assert.equal(addressSurvey,surveyRevision);
  const regions=Object.keys(cityPlans).sort();
  assert.ok(regions.length>=13);
  assert.deepEqual(Object.keys(addressBooks).sort(),regions);
  assert.deepEqual(Object.keys(marketAddresses).sort(),regions);
  assert.deepEqual(Object.keys(serviceAddresses).sort(),regions);
});

// Decode only the street directory. Keeping every full region alive for
// this check would retain the geometry and terrain of the entire world.
for(const [region,source] of Object.entries(addressBooks)){
  test(region+" names every road and assigns a unique number to each frontage",()=>{
    const {names,labels,numbers,streets,facilities,piers}=JSON.parse(
      brotliDecompressSync(Buffer.from(source,"base64")).toString("utf8"));
    assert.equal(names[0],"");
    const used=new Set(),roads=new Map();
    for(let i=1;i<names.length;i++){
      const name=names[i];
      assert.equal(name,name.trim());
      assert.match(name,/^\S+(?: \S+){1,2}$/u);
      assert.match(name,/\p{L}/u);
      assert.doesNotMatch(name,/^(?:local|unnamed|unknown|service|private|access) \S+$/i);
      // Changing only the road type or punctuation is still ambiguous
      // to someone being told where to turn over voice chat.
      const base=name.slice(0,name.lastIndexOf(" ")).normalize("NFKD").toLowerCase().replace(/[^\p{L}\d]/gu,"");
      assert.ok(base&&!used.has(base),name);
      used.add(base);
      roads.set(name,i);
    }
    assert.ok(labels.length>0);
    assert.equal(new Set(labels).size,names.length-1);
    for(const index of labels)assert.ok(Number.isInteger(index)&&index>0&&index<names.length);
    const assigned=new Set();
    function reserve(index,n){
      assert.ok(Number.isInteger(index)&&index>0&&index<names.length);
      assert.ok(Number.isSafeInteger(n)&&n>0);
      const address=n+" "+names[index];
      assert.ok(!assigned.has(address),address);
      assigned.add(address);
    }
    assert.ok(numbers.length>0);
    assert.equal(streets.length,numbers.length);
    for(let i=0;i<numbers.length;i++)reserve(streets[i],numbers[i]);
    assert.ok(marketAddresses[region].length);
    assert.equal(facilities.length,13);
    assert.equal(piers.length,3);
    assert.deepEqual(serviceAddresses[region],{clinic:facilities.slice(0,3),fuel:facilities.slice(3,8),
      dealer:facilities.slice(8),fishing:piers});
    for(const address of [...marketAddresses[region],...facilities,...piers]){
      const match=/^([1-9]\d*) (.+)$/.exec(address);
      assert.ok(match,address);
      assert.ok(roads.has(match[2]),address);
      reserve(roads.get(match[2]),Number(match[1]));
    }
  });
}
