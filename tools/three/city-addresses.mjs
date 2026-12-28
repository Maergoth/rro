// Address book for the playable road network. Never use an owner's name,
// a restaurant's current concept or the order in which characters logged in.
import assert from "node:assert/strict";
import {cityRoadGroups} from "../../apps/server/src/city-road-groups.ts";

const words=s=>s.split(" ");
const common=words("Park Main Oak Pine Maple Cedar Elm Lake Hill Church Union Orchard Spring Mill Garden Market King Queen River Broadway Victoria Station School Green Bridge Prince Washington Sunset Lincoln Madison Walnut Willow Jackson Cherry Birch Ash Grant Highland Railway Forest Chestnut Laurel Jefferson Pearl Water Canal Lakeview Riverside Franklin Central College Independence Meadow Sycamore Cypress Hillcrest Northwood Cottonwood Fairview Belmont Summit Woodside Rose Pleasant Courtland Grove");
const local={
  "us-gulf-coast":"Audubon Cypress Bayou Esplanade Magazine Valence Laurel Iberville Decatur Royal Bourbon Carondelet Chartres Bienville Rampart Claiborne Tchoupitoulas Magnolia Acadia Natchez Orleans Mandeville Tulane Jackson Pontchartrain Pecan Felicity Satsuma Barataria Port Dauphine Lafayette",
  "us-mid-atlantic":"Charles Baltimore Chesapeake Calvert Monument Pratt Harbor Canton Guilford Camden Fulton Patterson Fleet Lexington Patapsco Hopkins Waverly Lombard",
  "us-pacific-northwest":"Alder Douglas Hawthorne Willamette Burnside Morrison Fremont Belmont Tillamook Sandy Flanders Cascade Columbia Powell Rainier Pacific Stumptown Hood Albina",
  "ca-british-columbia":"Granville Burrard Fraser Pacific Robson Davie Hastings Sequoia Douglas Fir Pender Cambie Georgia Cypress Maple Coast",
  "ca-great-lakes":"King Queen Spadina Yonge Dundas Front Bay Jarvis College Lake Ontario Bloor York Wellington Bathurst Carlton Parliament",
  "gb-london":"High Station Church Park London Green Kings Mill Victoria Albert Queen Queens Richmond Regent Clarence Kensington Oxford Cambridge Baker Chelsea Paddington Camden Bloomsbury Thames Grosvenor Bedford Trafalgar Windsor Abbey Winchester",
  "gb-northwest":"High Station Church Park Mill Manchester Green Victoria Albert Kings Queen Stockport Oxford Salford Mersey Canal Piccadilly Newton Ashton",
  "jp-kanto":"Sakura Ginza Chuo Sumida Kanda Asakusa Marunouchi Tokyo Aoyama Meiji Ueno Harajuku Shibuya Shinjuku Nihonbashi Akasaka Hibiya Roppongi Akihabara Koto Fuji Takada Ebisu Yoyogi Meguro Waseda",
  "jp-kansai":"Sakura Namba Osaka Umeda Tenma Dotonbori Minami Kita Sakai Kobe Yodo Nara Kyoto Shinmachi Shinsaibashi Midosuji Nakanoshima",
  "fr-provence":"Mistral Provence Canebière Marseille Prado Calanques Arles République Église Mairie Moulin Tilleuls Liberté Roses Pasteur",
  "fr-idf":"Église Mairie République Liberté Tilleuls Moulin Pasteur Victor Voltaire Paris Rivoli Seine Bastille Montmartre Concorde Belleville Louvre",
  "mx-central":"Hidalgo Juárez Zapata Reforma Independencia Morelos México Insurgentes Chapultepec Madero Alameda Zaragoza Coyoacán Durango Puebla Oaxaca",
  "mx-yucatan":"Hidalgo Juárez Zapata Reforma Independencia Morelos Yucatán Cancún Tulum Mérida Kabah Itzá Caribe Mayab Palma Ceiba Coral"
};
const trees=words("Alder Almond Amber Apple Apricot Arbor Ash Aspen Aster Autumn Azalea Bamboo Bay Bayberry Beech Birch Bluebell Boxwood Bracken Briar Brook Buckeye Camellia Cedar Cherry Chestnut Clover Copper Coral Cottonwood Cypress Dahlia Dogwood Dove Eagle Elder Elm Emerald Evergreen Falcon Fern Fig Fir Fox Garden Ginger Golden Grape Green Grey Hawthorn Hazel Heather Heron Hickory Holly Honey Honeysuckle Ivy Jasmine Juniper King Laurel Lavender Lemon Lilac Linden Lion Lotus Magnolia Maple Meadow Mint Moss Mulberry Myrtle Oak Olive Orange Orchid Palm Peach Pear Pine Plum Poplar Poppy Primrose Quail Raven Redbud Reed Robin Rose Rowan Ruby Sage Silver Sparrow Spruce Star Stone Summer Swan Sycamore Walnut White Willow Winter Wren Yew");
const families=words("Abbott Adams Alexander Allen Anderson Andrews Baker Baldwin Banks Barnes Beck Bell Bennett Bentley Bishop Blake Bradley Brooks Brown Bryant Burke Butler Campbell Carter Chambers Chapman Clark Collins Cooper Cox Crawford Dalton Davis Dawson Dean Douglas Ellis Evans Fisher Ford Foster Fox Francis Franklin Freeman George Gibson Gordon Graham Grant Gray Green Griffin Hall Hamilton Harris Harrison Hayes Henderson Henry Hill Holmes Howard Hughes Hunter Jackson James Johnson Jones Jordan Kelly Kennedy King Lane Lawrence Lewis Long Martin Mason Miller Mitchell Moore Morris Murphy Nelson Oliver Palmer Parker Perry Phillips Porter Powell Price Reed Richardson Roberts Robinson Rose Russell Scott Shaw Simpson Smith Spencer Taylor Thomas Walker Ward Watson White Williams Wilson Wright Young");
const ends=words("Acres Bank Banks Bay Bend Bluff Branch Bridge Brook Chase Close Commons Corner Court Creek Crest Cross Crossing Dale Downs End Farm Fields Ford Forest Gardens Gate Glen Green Grove Hall Harbor Haven Heights Hill Hills Hollow Knoll Landing Lodge Manor Marsh Meadow Meadows Mill Oaks Orchard Park Pass Place Point Pond Quay Ridge Rise River Rock Run Sands Shore Springs Square Station Terrace Vale Valley View Village Walk Way Wharf Wood Woods Yard");
// Names carried through from the map take priority. Keep each local name
// to at most two words and place the street type last in the English UI.
const suffixes=words("Alley Approach Avenue Boulevard Chase Circle Close Court Crescent Crossing Drive End Expressway Gardens Gate Green Grove Heights Highway Hill Lane Link Loop Mall Mews Parade Park Parkway Passage Path Place Plaza Promenade Quay Rise Road Row Square Street Terrace Trail Turnpike Walk Way Wharf Yard");
const types=new Map(suffixes.map(x=>[x.toLowerCase(),x]));
for(const [k,v] of Object.entries({rue:"Street",avenue:"Avenue",boulevard:"Boulevard",calle:"Street",avenida:"Avenue",paseo:"Way",chemin:"Lane",route:"Road",place:"Square",allée:"Lane",chaussée:"Road",calzada:"Road",impasse:"Close",autoroute:"Expressway",quai:"Quay",carretera:"Highway"}))types.set(k,v);
const slug=s=>s.normalize("NFKD").toLowerCase().replace(/[^\p{L}\d]/gu,"");
const hash=s=>{let h=2166136261;for(const c of s)h=Math.imul(h^c.charCodeAt(0),16777619);return h>>>0;};
function fromSource(raw,tail){
  // The English UI supplies one suffix, including on mapped local names.
  const stem=raw.trim().replace(/(?:[- ](?:d[oō]ri|kaid[oō])|商店街|街道|道路|通り|通|道)$/iu,"");
  let tokens=stem.split(/\s+/);
  if(tokens.length>1&&types.has(tokens.at(-1).toLowerCase()))tail=types.get(tokens.pop().toLowerCase());
  else if(tokens.length>1&&types.has(tokens[0].toLowerCase()))tail=types.get(tokens.shift().toLowerCase());
  tokens=tokens.filter(t=>!['le','la','les','de','du','des','el','del','los','las'].includes(t.toLowerCase()));
  if(!tokens.length||tokens.length>2||tokens.some(t=>!/^\p{L}[\p{L}\p{M}'’-]*$|^\d+(?:st|nd|rd|th)$/u.test(t)))return;
  if(['local','unnamed','service','unknown','access','private'].includes(slug(tokens.join(''))))return;
  return [tokens.join(" "),tail];
}
function nameRoads(region,network,roads){
  const {names}=network;
  const used=new Set(),display=[""];
  function accept(road,base,tail){
    const key=slug(base);
    if(!key||used.has(key)||base.toLowerCase().split(' ').includes(tail.toLowerCase()))return false;
    used.add(key);
    display[road.id]=base+" "+tail;
    return true;
  }
  const first=words(local[region]);
  const japanese=region.startsWith("jp-");
  const places=words("Sakae Takamatsu Midori Aoba Shinagawa Yamato Fujiwara Kiyose Kiyomizu Shirokane Chiyoda Konan Tachibana Shimizu Izumi Fujimi Fujisawa Higashioka Hachiman Asahi Kaede Matsuba Tsubaki Ota Ume Sumire Satsuki Nishiki Kogane Kamei Kaigan Akebono Yamashita Hamada Sakuragi Hoshino Fukuoka Yanagi Tsurumi Mori Kawasaki Kasumi Arai Kitaoka Matsubara Honda Tsukiji Onishi Takahashi Hashimoto Koenji Okubo Hamamatsu Sakai Hongo Takao Ohashi Hanazono Miyako Nagata Hayashi Kato Sato Suzuki Tanaka Watanabe Yamamoto Mizuno Inoue Kobayashi Yoshida Takeda Saito Noguchi Hirata Nakamura Yamazaki Ito Yamada Goto Nishimura Mita Murakami Tamagawa Tama Shiba Shima Toyama Matsuyama Miyazaki Oka Nakano Ueda Seto Senju Otsuka Nakajima Honjo Shinden Okada Minato Aoki Taito Nishioka Nogawa Okura Kitayama Matsumoto Sugiyama Kurokawa Hara Ikeda Takayama Torii Tani Kiyota Iida Yamaguchi Abe Kaneko Kawaguchi Ishii Ishida Morioka Miyamoto Furukawa Inaba Kanazawa Araki Kitamura Oda Maeda Shibata Nakayama Kojima Yokoyama Akiyama Sakurai Murata Sawada Taniguchi Yoshikawa Takagi Kikuchi Nomura Yasuda Nakagawa Mizutani Aizawa Kondo Hasegawa Fujita Gakuen Nishihara Fukuda Machida Sakuma Sugita Nogami Kawamura Ishikawa Takahata Kodama Masuda Fukui Sakaguchi Itabashi Sugamo Ikebukuro Bunkyo Akabane Kanaya Sakamoto Fuchu Nobori Nagano Harumi Hirano Hamacho Uehara Yotsuya Nishida Nishikawa Mochizuki Ogi Ogawa Sakata Tachikawa Kurata Kuroda Koga Ikuta Tamura Kawai Hayama Enoki Setagaya Shiro Omiya Tanabe Kyobashi Hamamachi Komatsu Kuroki Aoyagi Fujisaki Wakaba Fujino Sugita Minamino Sakuragaoka Kawasaki Sakurazaka Amaya Okazaki Sakurano Yamabuki Shibaura Hiroo Aomi Harada Yamagata Okamoto Ono Ishibashi Yanagida Kitano Naito Sakuraba Hayakawa Noda Yokota Kawasaki Aki Fujioka Kashiwagi Ishizaki Haruno Wakayama Ueno Sakurako Amagi Yamamura Kamata Sumiyoshi Shibasaki Ishigami Hino Nagasawa Nakajuku Nishiura Ishihara Komiya Takayama Fushimi Shijo Fujimori Takarada Matsuda Kawagoe Toranomon Ichikawa Asuka Ogura Ogata Kuroishi Amano Nobuta Kinoshita Edogawa Ariake Hoshikawa");
  const roots=[...new Set(japanese?[...first,...places]:[...first,...common,...trees,...families])];
  const bases=roots;
  const pair=(a,b)=>a.flatMap(x=>b.filter(y=>!x.toLowerCase().endsWith(y.toLowerCase())).map(y=>x+" "+y));
  const pairs=japanese ? [
    ...pair(words("Shin Kita Minami Nishi Higashi Kami Shimo Naka Moto"),roots),
    ...pair(roots,words("West East North South River Station Garden Central Market Crossing Heights Bridge Plaza Gate Hill Port Green Gardens Bay Grove Park Temple Tower Terrace Canal Spring Valley College Wood Lake Wharf Square Court Harbor Ridge Village Mall Meadow View Orchard Field Pines Hall Shore Woods Point Creek Falls Brook Bank Rise Castle Corner Walk Row School Place"))]
    :pair(roots,ends.filter(x=>!types.has(x.toLowerCase())));
  const seed=hash(region);
  const shuffle=(a)=>{let h=seed;for(let i=a.length-1;i>0;i--){
    h=(Math.imul(h,1664525)+1013904223)>>>0;
    const j=h%(i+1);[a[i],a[j]]=[a[j],a[i]];
  }};
  shuffle(pairs);
  // Long local routes get first claim on a familiar single-word name.
  // Each road owns the base itself, even if another suffix is available.
  const order=[...roads].sort((a,b)=>b.length-a.length||a.id-b.id);
  for(const r of order){
    const list=r.rank>=4?["Boulevard","Avenue","Highway","Road"]:r.length>=350?["Avenue","Street","Road","Way"]:
      r.length<95?["Lane","Way","Place","Close","Court","Row"]:["Street","Road","Avenue","Lane","Drive","Way"];
    r.tail=list[hash(region+"-"+r.id)%list.length];
    if(r.label){
      const src=fromSource(names[r.label],r.tail);
      if(src)accept(r,...src);
    }
  }
  let i=0,j=0;
  for(const r of order){
    while(!display[r.id]){
      let base=bases[i++];
      if(!base){
        assert(j<pairs.length,"Expand regional names for "+region);
        base=pairs[j++];
      }
      accept(r,base,r.tail);
    }
  }
  return display;
}

export function cityAddresses(city){
  const {network,region}=city,{nodes,edges}=network;
  const pieces=[],pages=new Map(),labels=new Array(edges.length);
  const page=(x,z)=>x+z*4096;
  const index=v=>Math.floor(v/48);
  const roads=cityRoadGroups(network).map((group,g)=>{
    const road={id:g+1,rank:0,length:0,label:0,addresses:[]};
    const one=edges[group[0]],next=group.length>1?edges[group[1]]:null;
    let node=next&&(one[0]===next[0]||one[0]===next[1])?one[1]:one[0];
    for(const k of group){
      const [a,b,rank,bridge,label]=edges[k];
      assert(node===a||node===b,"Discontinuous street in "+region);
      const [x,z]=nodes[node];node=a===node?b:a;
      const dx=nodes[node][0]-x,dz=nodes[node][1]-z;
      const length=Math.hypot(dx,dz);
      assert(length>0);
      pieces[k]={x,z,dx,dz,length,offset:road.length,road,bridge};
      labels[k]=road.id;
      for(let row=index(Math.min(z,z+dz));row<=index(Math.max(z,z+dz));row++)
        for(let col=index(Math.min(x,x+dx));col<=index(Math.max(x,x+dx));col++){
          const p=page(col,row);
          if(!pages.has(p))pages.set(p,[]);
          pages.get(p).push(k);
        }
      road.length+=length;
      road.rank=Math.max(rank,road.rank);
      if(label)road.label=label;
    }
    return road;
  });
  const names=nameRoads(region,network,roads);
  // The surveyed entrance touches a centre line. Project it onto the
  // ordered chain, measuring in metres rather than using a parcel index.
  function assign([x,z],cx,cz){
    let best,distance=Infinity;
    const col=index(x),row=index(z);
    for(let j=row-1;j<=row+1;j++)for(let i=col-1;i<=col+1;i++){
      for(const k of pages.get(page(i,j))??[]){
        const s=pieces[k],vx=x-s.x,vz=z-s.z;
        const t=Math.max(0,Math.min(1,(s.dx*vx+s.dz*vz)/(s.length*s.length)));
        const d=(vx-s.dx*t)**2+(vz-s.dz*t)**2+(s.bridge ? .0001 : 0);
        if(d<distance){
          distance=d;
          best={road:s.road.id,along:s.offset+s.length*t,side:s.dx*(cz-z)-s.dz*(cx-x)>0?1:0};
        }
      }
    }
    assert(best&&distance<25,region+" missing street at "+[x,z]+" by "+Math.sqrt(distance));
    roads[best.road-1].addresses.push(best);
    return best;
  }
  const homes=[...city.ordinary,...city.lots,...city.belt.lots].map(p=>assign(p.entrance,p.x+p.width*.5,p.z+p.depth*.5));
  const commercial=city.venues.map(({access:a})=>assign(a.entrance,...a.path.at(-1)));
  const facilities=city.facilities.map(s=>assign(s.entrance,s.x,s.z));
  for(const r of roads){
    const last=[-1,0];
    for(const item of r.addresses.sort((a,b)=>a.along-b.along)){
      const number=Math.max(last[item.side]+2,2*Math.floor(item.along/12)+1+item.side);
      last[item.side]=item.number=number;
    }
  }
  const format=p=>p.number+" "+names[p.road];
  const numbers=homes.map(p=>p.number),streets=homes.map(p=>p.road);
  const promenade=names.find(s=>s==="Shore Walk");
  assert(promenade);
  const piers=[3,1,5].map(n=>n+" "+promenade);
  const all=[...homes,...commercial,...facilities].map(format).concat(piers);
  assert.equal(new Set(all).size,all.length);
  return {names,labels,numbers,streets,commercial:commercial.map(format),facilities:facilities.map(format),piers};
}
