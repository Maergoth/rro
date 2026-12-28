import assert from "node:assert/strict";
import {brotliDecompressSync} from "node:zlib";
import test from "node:test";
import {cityPlans} from "../dist/server/city-atlas.generated.js";
import {cityRoadGroups} from "../dist/server/city-road-groups.js";

function roads(nodes,edges){
  return cityRoadGroups({nodes,edges:edges.map(([a,b,rank=1,bridge=0,label=0])=>[a,b,rank,bridge,label]),
    names:["","Canal Street","Chartres Street"]});
}

test("a curved road keeps both bridge transitions, its tile split and a cross street in travel order",()=>{
  const nodes=[[0,0],[20,0],[40,7],[50,14],[60,21],[65,-10],[35,38],[49,-10],[49,38]];
  const edges=[[1,0,3,0,1],[2,3,3,1],[3,4,3,0,1],[1,2,3,1],[3,5],[6,3],[7,8]];
  assert.deepEqual(roads(nodes,edges),[[0,3,1,2],[4,5],[6]]);
  assert.deepEqual(roads(nodes,edges.map(([a,b,...rest])=>[b,a,...rest])),[[0,3,1,2],[4,5],[6]]);
});

test("a spur, freeway ramp, ambiguous fork and disconnected namesake remain separate",()=>{
  const nodes=[[0,0],[25,0],[50,4],[55,0],[25,30],[100,0],[150,0],[175,-10],[175,10]];
  const edges=[[0,1,5,0,1],[1,2,5,0,1],[1,3,2],[1,4],[5,6,5,0,1],[6,7,5],[6,8,5]];
  assert.deepEqual(roads(nodes,edges),[[0,1],[2],[3],[4],[5],[6]]);
});

test("an unnamed stretch cannot blend two named streets together",()=>{
  const nodes=[[0,0],[10,0],[20,0],[30,10],[40,20]];
  const edges=[[0,1,1,0,1],[1,2],[2,3],[3,4,1,0,2]];
  assert.deepEqual(roads(nodes,edges),[[0,1],[2,3]]);
});

test("a short turnaround does not join two parallel carriageways into one double-length road",()=>{
  const nodes=[[0,0],[80,0],[90,5],[90,15],[80,20],[0,20]];
  const groups=roads(nodes,[[0,1,3,0,1],[1,2,3],[2,3,3],[3,4,3],[4,5,3,0,1]]);
  assert.equal(groups.length,2);
  assert.notEqual(groups.find(g=>g.includes(0)),groups.find(g=>g.includes(4)));
});

test("a roundabout is one continuous loop, with named sectors split only at real transitions",()=>{
  const nodes=Array.from({length:10},(_,i)=>[20*Math.cos(i*Math.PI/5),20*Math.sin(i*Math.PI/5)]);
  const ring=nodes.map((_,i)=>[i,(i+1)%nodes.length]);
  assert.deepEqual(roads(nodes,ring),[ring.map((_,i)=>i)]);
  const halves=roads(nodes,ring.map(([a,b])=>[a,b,1,0,a>=2&&a<7?1:2]));
  assert.deepEqual(halves,[[1,0,9,8,7],[2,3,4,5,6]]);
});

test("every atlas edge appears once in a continuous, unambiguous, repeatable street",()=>{
  for(const [id,raw] of Object.entries(cityPlans)){
    const {network}=JSON.parse(brotliDecompressSync(Buffer.from(raw,"base64")));
    const {edges,names}=network;
    const groups=cityRoadGroups(network);
    assert.deepEqual(cityRoadGroups(network),groups,id);
    const covered=new Uint8Array(edges.length);
    let previous=-1;
    for(const group of groups){
      assert.ok(group.length>0);
      const minimum=Math.min(...group);
      assert.ok(minimum>previous);
      previous=minimum;
      const [a,b]=edges[group[0]];
      const second=edges[group[1]];
      const start=second&&(second[0]===a||second[1]===a)?b:a;
      const visited=new Set([start]);
      let at=start,label="";
      for(let i=0;i<group.length;i++){
        const index=group[i];
        assert.equal(covered[index]++,0);
        const [from,to,,,source]=edges[index];
        assert.ok(at===from||at===to,"Missing connection in "+id);
        at=at===from?to:from;
        assert.ok(!visited.has(at)||i===group.length-1&&at===start,"Unexpected U-turn in "+id);
        visited.add(at);
        if(!names[source])continue;
        if(label)assert.equal(names[source],label);
        label=names[source];
      }
    }
    assert.equal(covered.indexOf(0),-1,id);
  }
});
