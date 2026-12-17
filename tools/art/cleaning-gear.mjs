// Render the builder icons offline using the restaurant furniture studio.
import {scene,render} from "./studio.mjs";

const rubber="#20303d", mint="#248e8c", amber="#f2ac36", yellow="#ffd564", red="#db6445";
const sides=[-1,1];

function mop({box,cyl,rod}){
  for(const x of sides)for(const y of sides){
    cyl(.35*x,.22*y,.099,.086,.083,rubber,.086,0,Math.PI/2);
    rod(.35*x,.22*y,.09,.35*x,.22*y,.21,.033,"steel");
  }
  box(0,0,.4,.90,.66,.54,amber,.095);
  box(0,0,.67,.95,.699,.09,yellow,.045);
  box(-.115,0,.711,.574,.523,.018,"#418799",.04);
  for(let i=0;i<13;i++){
    const a=i*Math.PI*2/13;
    rod(-.116,0,.859,-.116+.216*Math.cos(a),.217*Math.sin(a),.725,.038,i%2?"#f1ebe3":"#dbd4c8");
  }
  rod(-.116,0,.849,-.44,.13,1.537,.038,"steel");
  rod(-.106,0,.827,-.153,.016,.945,.078,mint);
  rod(-.432,.126,1.51,-.508,.158,1.68,.053,mint);
  box(.278,0,.817,.326,.54,.325,red,.031);
  for(const x of [.208,.337])rod(x,-.239,.986,x,.239,.986,.062,rubber);
  for(let j=0;j<4;j++)box(.176+j*.071,-.274,.84,.04,.016,.157,rubber,.008);
  rod(.38,-.215,.85,.631,-.215,1.277,.031,"steel");
  rod(.631,-.215,1.277,.631,.084,1.277,.051,rubber);
}

function broom({box,rod}){
  for(let i=0;i<26;i++){
    const x=(i-12.5)*.036;
    rod(x*1.105,-.08,.018,x,-.027,.215,.032,i%3===0?"#84502e":"#b16b30",.021);
  }
  box(0,0,.236,1,.224,.115,"oak",.036);
  box(0,0,.289,.95,.209,.041,mint,.02);
  for(const side of sides)rod(side*.35,-.025,.292,.052,0,.488,.017,"steel");
  rod(0,0,.297,.405,.095,1.665,.043,"pine");
  rod(0,0,.282,.044,.011,.451,.075,mint);
  rod(.342,.08,1.452,.424,.101,1.724,.057,rubber);
  rod(.342,.08,1.452,.358,.083,1.51,.061,yellow);
}

function vacuum({box,cyl,rod}){
  box(0,0,.127,.769,.525,.19,rubber,.075);
  box(0,-.052,.194,.746,.462,.14,mint,.06);
  box(0,-.241,.244,.50,.046,.042,"#c4fdf5",.019);
  for(const side of sides)cyl(.292*side,.149,.122,.114,.10,"iron",.114,0,0,Math.PI/2);
  box(0,.079,.717,.45,.332,.965,mint,.086,0,-.121);
  box(0,-.085,.691,.33,.165,.629,"#9fc1c8",.048,0,-.121);
  box(0,-.04,1.03,.368,.17,.136,rubber,.041,0,-.121);
  for(let i=0;i<3;i++)box(0,-.142,.485+i*.059,.263,.087,.024,rubber,.009);
  box(0,-.057,.854,.119,.248,.069,amber,.019);
  rod(0,.13,1.128,0,.22,1.595,.056,"steel");
  rod(0,.22,1.587,0,-.121,1.63,.062,rubber);
  for(let i=0;i<13;i++)cyl(.243,.091,.38+i*.052,.06,.061,i%2?"iron":rubber);
}

function bainMarie({box,cyl,rod}){
  for(const x of sides)for(const y of sides){
    box(x*.698,y*.24,.19,.087,.083,.386,"steel",.01);
    cyl(x*.698,y*.24,.025,.058,.046,rubber);
  }
  box(0,0,.139,1.49,.55,.044,"steel",.014);
  box(0,0,.515,1.56,.641,.351,"steel",.036);
  box(0,-.322,.499,1.509,.036,.173,rubber,.014);
  box(0,0,.71,1.624,.719,.056,"steel",.02);
  box(0,.332,.796,1.574,.032,.145,"steel",.015);
  const wells=["#fea029","#6eaf47","#227da8","#36bfc9"];
  for(let i=0;i<4;i++){
    const x=(i-1.5)*.384;
    box(x,-.011,.741,.354,.574,.049,rubber,.029);
    box(x,-.011,.762,.309,.535,.04,"steel",.02);
    box(x,-.011,.783,.281,.5,.012,"#a6b7c2",.02);
    for(const s of sides)rod(x+.085*s,-.01,.78,x+.085*s,-.01,.839,.016,rubber);
    rod(x-.085,-.01,.839,x+.085,-.01,.839,.019,rubber);
    box(x+.059,-.347,.504,.144,.014,.067,wells[i],.008);
    cyl(x-.1,-.352,.509,.06,.07,"steel",.06,0,Math.PI/2);
    box(x-.1,-.391,.53,.011,.011,.037,rubber,.003);
  }
}

for(const [id,build] of Object.entries({"mop-bucket":mop,broom,vacuum,"bain-marie":bainMarie})){
  const model=scene();
  build(model);
  await render(model.parts,-16,"apps/client-godot/assets/objects/generated/"+id+".png",{density:238});
}
