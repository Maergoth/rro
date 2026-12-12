// Loose inventory, table service pieces, incidents and map miniatures.
// All items stand on their own base plane so they can also occupy work surfaces.
const sides=[-1,1],pi=Math.PI,{cos,sin}=Math;
const honey="#eca336",lime="#8cb446",tomato="#c23423",aqua="#36b9bc",plum="#6f3658",ink="#273047";
function slip(s,x,y,z,w,h,col="cream",angle=0){
  s.group(x,y,z,angle,()=>{
    s.box(0,0,.01,w,h,.02,col,.006);
    s.box(-.16*w,.29*h,.022,w*.48,.092*h,.006,"teal",.002);
    for(let j=0;j<4;j++)s.box(-.04*w,h*(.1-j*.117),.022,w*(j===3?.5:.71),.021*h,.006,ink,.002);
  });
}
function bottle(s,x,y,z,color,cap,h=.45){
  s.group(x,y,z,0,()=>{
    s.cyl(0,0,h*.33,.103,h*.66,color);
    s.cyl(0,0,h*.73,.103,h*.15,color,.047);
    s.cyl(0,0,h*.89,.052,h*.18,cap);
    s.cyl(0,0,h*.997,.055,.026,"white");
    s.cyl(0,0,h*.36,.105,h*.334,"cream");
    s.box(0,-.104,h*.36,.064,.009,h*.166,cap,.004);
  });
}
export function consumable(s,n){
  const {box,cyl,rod,ball}=s;
  if([8,20].includes(n)){
    const accent=n===8?"red":"teal";
    cyl(0,0,.068,.183,.136,accent);cyl(0,0,.137,.187,.022,"chrome");
    cyl(0,0,.15,.159,.022,ink);
    for(let j=0;j<10;j++){
      const a=j*2.4,r=Math.sqrt(j)*.041;
      ball(r*cos(a),r*sin(a),.175,.039,.039,.027,n===8?[tomato,honey,lime][j%3]:"white");
    }
    cyl(.16,.202,.141,.181,.044,accent,.181,0,-1.05,.39);
    cyl(.16,.209,.164,.149,.021,"gold",.149,0,-1.05,.39);
  }else if(n===9){
    box(0,0,.062,.456,.294,.124,"red",.035);
    box(0,0,.131,.459,.298,.045,"steel",.019);
    for(const a of sides)box(.13*a,-.155,.098,.055,.026,.073,"gold");
    for(let i=-1;i<=1;i++)box(i*.106,.007,.164,.078,.214,.022,"cream",.009,-.12);
    cyl(.079,-.03,.19,.052,.033,tomato);
  }else if([14,15].includes(n)){
    for(let i=0;i<(n===14?6:1);i++)slip(s,0,0,.024*i,.393,.241,n===14?"cream":"#bfdcd6",i*.039);
    if(n===15){
      box(.13,0,.026,.078,.22,.01,"gold",.003);
      for(let i=0;i<6;i++)box(.104+i*.009,0,.032,.004,.142,.004,ink,.001);
      cyl(-.117,.004,.034,.042,.02,"teal");
    }else box(.057,0,.074,.065,.254,.151,"brass",.007);
  }else if(n===21){
    cyl(0,0,.17,.052,.34,"white");cyl(0,0,.376,.057,.131,tomato);
    cyl(0,0,.181,.053,.123,"teal");box(.051,0,.345,.026,.027,.171,"steel");
  }else if([26,33,44].includes(n)){
    bottle(s,0,0,0,n===26?"steel":n===33?"glass":"teal",n===26?lime:n===33?"chrome":honey,n===44?.65:.44);
    if(n===44){box(0,0,.69,.23,.092,.066,"cream");rod(-.086,0,.679,-.057,0,.57,.02,tomato)}
    if(n===26){cyl(.135,-.058,.048,.075,.096,"cream");cyl(.135,-.058,.098,.063,.01,lime)}
  }else if(n===32){
    box(0,0,.035,.134,.541,.07,ink,.019);box(0,0,.081,.127,.503,.037,"steel",.012);
    for(let i=-4;i<=4;i++)box(0,i*.046,.104,.096,.012,.009,"chrome",.003,.356);
  }else if(n===45){
    slip(s,0,0,0,.493,.392,"cream");for(let j=0;j<4;j++){
      const x=j*.059-.123,c=[honey,aqua,tomato,lime][j];
      rod(x,-.161,.055,x+.052,.093,.055,.023,c);
      rod(x+.052,.093,.055,x+.064,.146,.055,.024,"pine",.002);
    }
  }else if([27,38,39].includes(n)){
    const color=({27:aqua,38:ink,39:"cream"})[n];
    box(0,0,.026,.261,.321,.052,color,.022);
    for(const a of sides)box(0,a*.162,.026,.27,.031,.031,"chrome",.003);
    box(0,0,.057,.163,.198,.016,n===39?tomato:"cream");
    for(const a of [0,pi/2])box(0,0,.069,.039,.119,.009,n===39?"white":n===27?"teal":honey,.003,a);
  }else throw Error("Unknown consumable "+n);
}
export function prop(s,n){
  const {box,ball,cyl,rod,group}=s;
  const plate=(z=0,r=.306)=>{
    cyl(0,0,z+.023,r*.68,.046,"cream",r);cyl(0,0,z+.052,r,.013,"gold");
    cyl(0,0,z+.061,r*.955,.016,"white");cyl(0,0,z+.071,r*.78,.008,"cream");
  };
  const fish=(x,y,z,c)=>group(x,y,z,.29,()=>{
    ball(0,0,0,.245,.09,.067,c);ball(.23,0,0,.061,.111,.027,c);ball(-.161,-.034,.051,.018,.018,.012,ink);
    for(let j=-1;j<=1;j++)box(j*.053,0,.066,.018,.137,.013,"cream",.006,-.37);
  });
  const bunch=(x,y,z,size,color)=>{
    for(let j=0;j<6;j++)ball(x+.061*cos(j),y+.06*sin(j),z+.007*j,size,size,size*.92,j===3?lime:color);
  };
  if(n<=6){
    const color=["walnut","teal","red","green","iron",honey][n-1];
    box(0,0,.06,2.05,1.641,.12,"steel");
    box(0,.1,.67,1.777,1.112,1.134,n===3?"chrome":"cream",n===3?.18:.04);
    if(n===1||n===4)for(const a of sides)box(0,.1+a*.352,1.41,1.981,.905,.105,color,.026,0,-a*.50);
    else {box(0,.1,1.26,1.894,1.223,.129,color);box(.367,.197,1.374,.581,.442,.116,"steel")}
    for(const a of sides){
      box(.551*a,-.462,.662,.573,.039,.592,color);
      box(.551*a,-.489,.668,.49,.022,.496,n===1?"glow":"glass");
      box(.551*a,-.51,.668,.029,.02,.49,"cream");
      if(n===4){box(.553*a,-.599,.326,.533,.181,.144,"oak");bunch(.551*a,-.606,.444,.123,"green")}
      if(n===5){cyl(.41*a,.245,1.611,.143,.736,"copper");cyl(.41*a,.245,1.94,.167,.085,"iron")}
    }
    box(0,-.462,.494,.377,.061,.793,color);ball(.126,-.515,.474,.037,.039,.036,"gold");
    for(let j=-5;j<=5;j++){
      const c=j%2?color:n===2?"iron":"white";
      box(.161*j,-.603,1.105,.16,.374,.055,c,.005,0,.24);
      if(n!==2)ball(.161*j,-.784,1.028,.082,.027,.073,c);
    }
    if(n===6)group(.93,0,.055,0,()=>prop(s,10));
    if(n===3)box(0,.08,1.494,.894,.13,.387,tomato,.086);
  }else if(n===7||n===23){
    cyl(0,0,.044,.129,.088,"brass",.074);cyl(0,0,.101,.056,.123,tomato,.168);
    ball(0,0,.227,.18,.078,.18,n===7?tomato:"gold");
    ball(0,-.071,.23,.106,.032,.106,"cream");
    if(n===7)for(let j=0;j<5;j++)rod(0,-.111,.23,.082*sin(j*1.257),-.111,.23+.082*cos(j*1.257),.028,"gold",.002);
    else {ball(0,-.103,.22,.081,.019,.052,"iron");box(0,-.116,.189,.173,.021,.013,ink)}
  }else if(n===8){
    for(const a of sides){cyl(a*.579,0,.041,.143,.082,"brass",.081);cyl(a*.579,0,.458,.039,.805,"brass");ball(a*.579,0,.917,.078,.078,.078,"gold")}
    const h=x=>.619+x*x*.604;
    for(let j=-6;j<6;j++)rod(j*.096,0,h(j*.096),(j+1)*.096,0,h((j+1)*.096),.036,"red");
  }else if([9,12,18,33].includes(n)){
    const w=n===9?.834:.463;
    box(0,0,.025,w,.684,.05,n===12?"oak":"leather");
    if(n===9)for(const a of sides)slip(s,.199*a,0,.033,.381,.625);
    else slip(s,0,0,.051,.405,.61);
    if(n===33){slip(s,.134,-.143,.081,.241,.153,"teal",-.08);box(.201,-.13,.109,.052,.052,.016,"gold")}
    else box(0,.318,.081,.203,.099,.061,"steel");
  }else if(n===10||n===11){
    cyl(0,0,.071,.095,.142,n===10?"gold":"teal",.062);
    for(let j=-2;j<=2;j++){
      const h=(n===10?1.08:.5)-Math.abs(j)*.085;
      rod(0,0,.103,j*.134,0,h,.008,n===10?"cream":"green");
      ball(j*.134,.029*j,h,.12,.122,n===10?.164:.093,n===10?[tomato,lime,honey,aqua,plum][j+2]:j%2?tomato:plum);
    }
  }else if(n===13){
    cyl(0,0,.026,.391,.052,"walnut");cyl(0,0,.064,.394,.034,"brass");
    for(const a of sides){
      const x=a*.16;cyl(x,0,.264,.091,.374,"glass",.126);cyl(x,0,.454,.111,.025,a>0?honey:tomato);
      rod(x,.023,.32,x+.086,.023,.631,.012,"white");
      cyl(x-.052,-.081,.47,.071,.028,honey,.071,0,1.3);
      for(let j=0;j<3;j++)ball(x+.064*cos(j*2),.067*sin(j*2),.477,.033,.033,.033,"chrome");
    }
  }else if(n===14){
    plate();for(let j=-1;j<=1;j++)group(.146*j,0,.089,.22,()=>{
      box(0,0,.044,.132,.298,.088,"oak",.042);
      for(let i=-2;i<=2;i++)box(.017*(i%2),i*.043,.11,.073,.071,.061,i%3?tomato:"green",.022,i*.773);
    });
  }else if(n===15){plate();fish(.016,-.066,.122,"#db7656");bunch(-.087,.117,.126,.055,"green");cyl(.131,.121,.127,.079,.03,honey);cyl(.131,.121,.149,.061,.023,"cream")}
  else if(n===16){
    plate();for(let i=0;i<5;i++)box(0,0,.11+i*.052,.243,.292,.052,i%2?"#bd7c4a":"#553223",.014);
    ball(0,0,.379,.082,.082,.059,"white");ball(.015,.018,.448,.04,.04,.04,tomato);
    for(const a of sides)ball(a*.121,-.154,.126,.047,.047,.047,plum);
  }else if(n===17){
    plate(0,.233);cyl(0,0,.186,.102,.232,"white",.148);cyl(0,0,.304,.131,.009,"walnut");
    for(let j=0;j<8;j++)rod(.134+.089*sin(j*pi/8),0,.192+.079*cos(j*pi/8),.134+.089*sin((j+1)*pi/8),0,.192+.079*cos((j+1)*pi/8),.016,"white");
    cyl(-.101,-.16,.102,.075,.041,"oak");
  }else if([19,20].includes(n)){
    for(let i=0;i<(n===19?3:6);i++)group(n===19?i*.034:0,0,i*.062,0,()=>plate());
    if(n===19){ball(0,0,.204,.195,.143,.028,tomato);bunch(.074,-.029,.209,.04,lime);rod(.02,-.119,.231,.306,-.216,.263,.018,"steel")}
  }else if(n===21||n===22){
    box(0,0,.069,.844,.581,.137,n===21?"teal":"steel");
    for(const a of sides)box(a*.387,0,.246,.067,.579,.303,n===21?"teal":"steel");
    if(n===22){box(0,0,.212,.736,.561,.306,"steel");box(0,0,.376,.853,.621,.063,"chrome");box(0,0,.43,.252,.087,.069,"iron")}
    else for(let j=-3;j<=3;j++){cyl(j*.093,0,.321,.235,.033,"cream",.235,0,0,1.39);for(const a of sides)rod(j*.093,a*.229,.098,j*.093,a*.229,.311,.016,aqua)}
  }else if(n===24){
    for(let i=0;i<5;i++)ball(.222*cos(i),.147*sin(i),.012,.226,.153,.011,"#589fa6");
    rod(-.217,0,.103,-.536,.107,.079,.101,"glass",.077);
    for(let i=0;i<4;i++)ball(.452,-.256+i*.134,.013,.047,.034,.01,"#589fa6");
  }else if(n===25||n===26){
    box(0,0,.046,.86,.651,.093,"oak");
    for(const a of sides){
      box(a*.406,0,.176,.056,.65,.327,"walnut");
      for(let j=0;j<3;j++)box(0,.297*a,.062+j*.111,.866,.052,.092,"pine");
    }
    if(n===26)for(let j=-1;j<=1;j++)fish(0,j*.169,.324,j%2?"steel":"teal");
    else for(let i=-1;i<=1;i++)for(let j=-1;j<=1;j++)bunch(i*.212,j*.146,.286+i*i*.038,.081,[lime,tomato,"green"][j+1]);
  }else if(n===27){
    box(0,0,.131,.759,.616,.248,"teal",.096);box(0,0,.257,.547,.577,.083,"cream");
    cyl(0,0,.392,.214,.217,"white");
    for(let i=0;i<6;i++)ball(.157*cos(i*1.047),.157*sin(i*1.047),.54,.13,.13,.164,"white");
  }else if(n===28){
    box(0,0,.312,.47,.274,.624,tomato,.064);box(.063,0,.681,.277,.114,.124,ink);
    for(const a of sides)rod(-.168,-.145,.324+a*.181,.17,-.145,.324-a*.181,.023,"red");
    cyl(-.148,0,.629,.073,.139,ink);
  }else if(n===29){bottle(s,0,0,0,"teal","cream",.648);box(0,0,.683,.316,.106,.082,"red");box(.163,-.069,.061,.198,.344,.122,honey);box(.163,-.069,.126,.201,.35,.024,"green")}
  else if(n===30){
    box(0,0,.399,1.89,.89,.48,"green",.103);box(.316,0,.827,1.281,.904,.539,"cream");
    box(-.582,0,.747,.634,.838,.388,"glass",.084);box(-.571,0,.962,.674,.864,.074,"cream");
    for(const a of sides){for(const b of sides){
      rod(a*.604,b*.392,.19,a*.604,b*.492,.19,.191,ink);rod(a*.604,b*.494,.19,a*.604,b*.506,.19,.087,"chrome");
    }box(-.963,a*.26,.406,.047,.195,.121,"glow");box(.307,a*.458,.846,.659,.019,.19,"teal")}
  }else if(n===31){
    box(0,0,.087,1.876,1.238,.174,"steel");
    for(const a of sides){cyl(a*.429,-.117,.329,.419,.32,"chrome");cyl(a*.429,-.117,.491,.365,.017,aqua);box(a*.429,-.117,.53,.853,.086,.052,"iron");cyl(a*.552,.442,.577,.115,.844,"steel");cyl(a*.552,.442,.964,.125,.101,honey)}
  }else if(n===32){
    cyl(0,0,.034,.217,.068,"walnut",.193);cyl(0,0,.073,.196,.031,"brass");ball(0,0,.077,.178,.178,.149,"gold");cyl(0,0,.244,.025,.083,"iron");ball(0,0,.285,.056,.056,.019,"brass");
  }else if(n===34){
    box(0,0,.328,.69,.513,.476,honey,.07);box(0,0,.591,.748,.549,.079,honey);box(0,0,.625,.626,.43,.026,"iron");
    for(const a of sides)for(const b of sides)ball(.268*a,.2*b,.085,.084,.061,.084,"iron");
    rod(0,0,.341,.735,.108,2.557,.036,"chrome");box(.093,.123,.721,.621,.342,.194,"red");
  }else if(n===35){
    box(0,0,.045,.509,.235,.091,"walnut");rod(0,.109,.331,0,-.11,.331,.323,"brass");rod(0,-.114,.331,0,-.127,.331,.277,"cream");
    for(let j=0;j<12;j++)ball(.241*cos(j*pi/6),-.136,.331+.241*sin(j*pi/6),.017,.013,.017,ink);
    rod(0,-.15,.331,.145,-.15,.459,.013,ink);rod(0,-.154,.331,-.092,-.154,.386,.019,tomato);
  }else if(n===36){
    ball(0,0,.172,.255,.211,.171,"leather");cyl(0,0,.314,.137,.15,"leather",.169);cyl(0,0,.281,.149,.062,"brass");
    for(let j=0;j<16;j++){const r=.264+.068*(j%3);cyl(r*cos(j*2.38),r*sin(j*2.38),.019,.068,.038,"gold")}
  }else throw Error("Unknown prop "+n);
}
