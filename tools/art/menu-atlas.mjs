// Import RGBA sheets in the specified order. Requires npm ci in tools/art.
// The .bank is the editable source of the game sprites. Re-running this optional importer
// only makes sense with new sheets. Ordinary menu builds have no sharp dependency.
import sharp from 'sharp';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import assert from 'node:assert/strict';
const sheets=JSON.parse(readFileSync(process.argv[2],'utf8'));
const keys=[
  'house special tasting smash smokehouse mushroom-swiss green-chile patty-melt pepper-steak strip ribeye filet flat-iron skirt short-rib beef-skewers',
  'steak-sandwich chicken-club chicken-skillet chicken-quarters chicken-fajitas jerk-chicken chicken-kebab chicken-burger chicken-and-onions pork-chop pork-apple pork-medallions ham-steak pork-skewers lamb-chops lamb-burger',
  'lamb-kebab salmon salmon-honey tuna swordfish trout fish-sandwich shrimp scallops lobster-tail portobello cauliflower tofu bean-burger veg-fajitas eggplant',
  'halloumi fries salad potatoes vegetables baked-potato sweet-potato wedges shoestring sweet-fries mash gratin onion-rings fried-pickles corn asparagus',
  'green-beans brussels peas cabbage slaw cucumber caesar-side fruit rice wild-rice coconut-rice pilaf risotto black-beans mac biscuits',
  'cornbread garlic-toast tomato garden wedge caprese beet shrimp-cocktail smoked-fish hummus melon bruschetta leek-soup gazpacho zucchini peppers',
  'cheese-toast pineapple stuffed-mushrooms cake sundae apple-pie pecan-pie lime-pie lemon-tart cheesecake carrot-cake brownie bread-pudding rice-pudding mousse banana-split',
  'vanilla-scoop lemon-sorbet peaches waffle churros orange berry lime soda sunset water sparkling cola diet-cola root-beer ginger-ale',
  'cherry-cola vanilla-cola lemonade pink-lemonade orange-juice apple-juice peach-tea iced-tea half-and-half black-tea mint-tea coffee espresso latte mocha cold-brew',
  'hot-cocoa vanilla-shake chocolate-shake berry-shake banana-shake ginger-spark melon-cooler sunrise hibiscus lager amber-ale red-wine white-wine rum-cola peach-bellini citrus-sour',
  'ginger-mule island +slice +melted +strips +gherkins +rings +saute +garlic-butter +butter +sour-cream +cheddar +bacon +chives +broccoli +chili',
  '+parmesan +cinnamon +honey +gravy +garlic +lime-zest +chili-flakes +croutons +cucumber-dice +olive-oil +mint +scallions +breadcrumbs +cream +peppercorn +salsa',
  '+lemon-wedge +lime-wedge +sprinkles +cherry +fudge +caramel +whipped-cream +berries +scoop +sugar +tomato-band +bacon-band +pickle-band +onion-band +mushroom-band +cheddar-band',
  '+ramekin +saucer +ice +parsley +ranch +caesar +balsamic +honey-mustard cold-black-tea cold-mint-tea cold-coffee cold-latte cold-mocha +chips +salt +peel',
  '+blue-cheese +italian +thousand-island +french +green-goddess +raspberry +sesame +ginger +chipotle-ranch +lemon-tahini +poppy-seed +citrus +avocado-lime +chili-crisp +pesto +maple-dijon',
  'pancakes french-toast omelet breakfast-burrito egg-muffin avocado-toast breakfast-hash steak-eggs fish-tacos quesadilla buffalo-wrap cubano reuben cheesesteak teriyaki-bowl salmon-bowl',
  'wings nachos mozzarella-sticks calamari dumplings crab-cakes spinach-dip pretzel tomato-soup onion-soup chowder chicken-noodle cobb greek southwest pear-salad',
  'hash-browns grits oatmeal yogurt soup-beans plantains noodles pasta-salad tiramisu creme-brulee flan lava-cake beignets sugar-cookie cannoli cobbler',
  '+base-house +base-smash +base-smokehouse +base-mushroom-swiss +base-green-chile +base-chicken-burger +base-lamb-burger +base-portobello +base-bean-burger +bun-sesame +bun-brioche +bun-oat +burger-lettuce +burger-tomato +burger-cheese +burger-plate',
  '+open-plain +open-house +open-garlic +open-bbq +open-pesto +open-mustard +open-ketchup +open-tzatziki +grill-patty +grill-smash +fan-pickle +fan-onion +fan-bacon +fan-mushroom +fan-tomato +oval',
].flatMap(s=>s.split(' '));
assert.equal(sheets.length*16,keys.length);
const header={},buffers=[];
let offset=0;
for(const [sheet,file] of sheets.entries()){
  const {data,info:{width:w,height:h,channels}}=await sharp(file).raw().toBuffer({resolveWithObject:true});
  assert.equal(channels,4);
  // Find the transparent gutter nearest each quarter. Some rows on the hand-painted
  // sheets sit higher than others. Ignore nearly transparent isolated edge pixels.
  const alpha=(x,y)=>data[(y*w+x)*4+3];
  function cuts(size,at){
    const div=[0];
    for(let k=1;k<4;k++){
      const p=Math.round(size*k/4);
      let best=Infinity,edge=p;
      for(let x=p-43;x<=p+43;x++){
        const score=at(x)+at(x-1)+Math.abs(p-x)*.2;
        if(score<best){best=score;edge=x}
      }
      div.push(edge);
    }
    return [...div,size];
  }
  function visible(a,b,fn){
    let n=0;
    for(let i=a;i<b;i++)if(fn(i)>110)n++;
    return n;
  }
  const y=cuts(h,j=>visible(0,w,i=>alpha(i,j)));
  for(let row=0;row<4;row++){
    const x=cuts(w,i=>visible(y[row],y[row+1],j=>alpha(i,j)));
    for(let col=0;col<4;col++){
      const id=keys[16*sheet+row*4+col];
      let left=x[col+1],right=x[col],top=y[row+1],bottom=y[row];
      for(let j=y[row];j<y[row+1];j++)
        for(let i=x[col];i<x[col+1];i++)
          if(alpha(i,j)>105){
            left=Math.min(left,i);top=Math.min(top,j);right=Math.max(right,i);bottom=Math.max(bottom,j);
          }
      left=Math.max(x[col],left-2);top=Math.max(y[row],top-2);
      const width=Math.min(x[col+1],right+3)-left,height=Math.min(y[row+1],bottom+3)-top;
      assert(width>30&&height>30,id);
      const source=sharp(data,{raw:{width:w,height:h,channels}}).extract({left,top,width,height});
      if(id.startsWith('+') && !/^\+(base|bun|burger)-/.test(id))source.resize({width:212,height:148,fit:'inside',withoutEnlargement:true});
      const result=await source.webp({quality:90,alphaQuality:95,effort:5}).toBuffer({resolveWithObject:true});
      header[id]=[offset,result.data.length,result.info.width,result.info.height];
      buffers.push(result.data);
      offset+=result.data.length;
    }
  }
}
const dir=new URL('../../apps/client-godot/assets/menu/',import.meta.url);
mkdirSync(dir,{recursive:true});
const json=Buffer.from(JSON.stringify(header)),prefix=Buffer.alloc(4);
prefix.writeUInt32LE(json.length);
writeFileSync(new URL('illustrations.bank',dir),Buffer.concat([prefix,json,...buffers]));
console.log(Object.keys(header).length,'transparent sprites,',offset,'bytes');
