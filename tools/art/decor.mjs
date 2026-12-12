// Storage, acoustics, hanging pieces, the street fair and greenery.
export function decor(s){
  const {box,ball,rod,cyl,group,n,w,d,style,p,second}=s;
  const cheap=style==="essential", posh=style==="precision", sides=[-1,1],pi=Math.PI;
  const {trim,accent,body,top,cloth,dark}=p;
  const W=w-.12,D=d-.12,X=W/2-.06,Y=D/2-.06;
  const timber=cheap?"plywood":style==="endurance"?"iron":posh?"jade":body;
  function row(count,span,draw){for(let j=0;j<count;j++)draw(span*((j+.5)/count-.5),j)}
  function patch(x,y,z){
    for(const sign of sides)box(x,y+.007*sign,z,.38,.024,.102,"tape",.008,0,0,.68*sign);
  }
  function leafPot(x,y,z,R,k,flowers=true){
    const c=k===0?"#b85e37":k===2?"iron":k===3?"cream":k===4?"marble":timber;
    const h=R*(second?1.34:1.09);
    if(second){
      box(x,y,z+h/2,R*1.74,R*1.74,h,c,.11);
      for(const v of [.08,.82,.97])box(x,y,z+h*v,R*1.8,R*1.8,.046,trim);
    }else{
      cyl(x,y,z+h/2,R*.68,h,c,R);
      for(const v of [.08,.84,.98])cyl(x,y,z+h*v,R*(.73+.34*v),.056,trim);
    }
    if(posh||k===1)for(let i=0;i<18;i++){
      const a=i*pi/9;
      if(!second)rod(x+R*.71*Math.sin(a),y+R*.71*Math.cos(a),z+.07,x+R*Math.sin(a),y+R*Math.cos(a),z+h-.04,.018,"gold");
    }
    cyl(x,y,z+h,R*.94,.033,"#3c281c");
    const colors=["#326338","#579344","#8db83e","#16514a","#458657","#aec847"];
    for(let j=0;j<21;j++){
      const a=j*2.4,L=R*(.63+.29*Math.sin(j*8)**2),bend=(k===2?.34:.61)+.39*Math.cos(j*1.75);
      const r=.73*L*Math.sin(bend),u=x+Math.cos(a)*r,v=y+Math.sin(a)*r;
      const b=z+h+.81*L*Math.cos(bend);
      ball(u,v,b,L*(k===2?.092:.2),L*(k===1?.51:.31),L,colors[(j+k)%6],a,0,bend);
      if(flowers && j%5===0 && k!==2){
        const f=k===4?"#f6a332":j===5?"#ffbc32":"#cf3437";
        const e=z+h+1.5*R+.2*R*Math.sin(j);
        rod(x,y,z+h,u,v,e,.017,"green");
        for(let i=0;i<6;i++)ball(u+.122*R*Math.cos(i*pi/3),v+.122*R*Math.sin(i*pi/3),e,.14*R,.14*R,.087*R,f);
        ball(u,v,e+.056*R,.09*R,.09*R,.11*R,"glow");
      }
    }
    if(cheap)patch(x,y-.94*R,z+h*.63);
  }
  function storage(cold,linen,chemical){
    const levels=second?4:3,H=cheap?2.32:posh?2.9:2.65;
    const wood=chemical?"#e7a72d":n===30?"steel":timber;
    const frame=chemical?"iron":n===30?"chrome":trim;
    for(const a of sides)for(const b of sides){
      const h=H+(cheap?a*b*.04:0);
      box(a*X,b*Y,h/2,.1,.1,h,frame);
      if(posh)cyl(a*X,b*Y,h+.025,.09,.1,"gold");
    }
    if(linen||chemical||cold){
      box(0,Y,H/2,W,.066,H,wood);
      for(const a of sides)box(X*a,0,H/2,.076,D,H,wood);
    }else for(const e of sides)rod(-X,Y,.5*H+e*.37*H,X,Y,.5*H-e*.37*H,.026,frame);
    const gap=(H-.16)/levels;
    for(let j=0;j<=levels;j++){
      const z=.145+gap*j;
      box(0,0,z,W,D,.096,wood,.021,0,0,cheap?(j%2?-.03:.016):0);
      if(j===levels)break;
      box(0,-Y-.04,z+.015,W,.027,.079,cold?"led":frame);
      if(linen){
        row(3,W-.14,(x,i)=>{
          for(let k=0;k<(second?3:4);k++){
            const shade=(i+j)%3?["white","cream","white",cloth][k]:cloth;
            box(x,0,z+.14+k*.144,W/3-.11,D*.76,.135,shade,.054);
            box(x,-D*.38,z+.145+k*.144,W/3-.18,.016,.014,trim);
          }
        });
      }else if(cold){
        const bins=n===30?3:(n+j)%2+2;
        row(bins,W-.15,(x,i)=>{
          const b=(W-.32)/bins;
          box(x,0,z+.22,b,.684,.32,n===30?"#75a5b8":accent,.045);
          box(x,0,z+.353,b+.027,.714,.052,posh?"gold":"chrome");
          for(let a=0;a<9;a++)ball(x+(a%3-1)*.26*b,(Math.floor(a/3)-1)*.18,z+.414,b*.14,.124,.144,["#f8cc3b","#dd5040","#729943","#f29c51"][(j+i+n)%4]);
        });
        if(n!==30)for(const e of sides)box(e*X,0,z+gap*.47,.122,.56,gap*.53,accent,.04);
      }else{
        const count=chemical?4:second?8:7;
        row(count,W-.17,(x,i)=>{
          const r=(W-.23)/(count*2)-.021,h=gap*(.54+.18*((i+2*j)%3)/2);
          const c=chemical?["#267096","white","#49a2a8","#29567e"][i]:["#c4563f","#558879","#e3c16c","#df7e35","cream","#89ac5c"][(i+j*4)%6];
          if(chemical||i%3===0){
            box(x,0,z+.063+h/2,r*1.9,.428,h,c,.049);
            box(x,-.222,z+.045+h*.45,r*1.43,.023,h*.44,"cream");
            cyl(x-.045,0,z+.109+h,r*.44,.092,"iron");
          }else{
            cyl(x,0,z+.06+h/2,r,h,c);
            cyl(x,0,z+.06+h,r+.007,.028,trim);
            cyl(x,0,z+.045+h*.42,r+.005,h*.268,"cream");
          }
        });
      }
    }
    if(chemical){
      box(0,-D/2,H/2,W,.065,.18,"iron");
      box(0,-D/2-.067,H/2,.256,.123,.31,"brass");
      ball(0,-D/2-.126,H/2,.035,.023,.053,"black");
    }
    if(cheap)patch(-X*.57,-Y-.075,H-.07);
    if(second||posh)box(0,0,H+.076,W+.035,D+.035,.108,top);
  }
  function light(){
    const pendants=n===14||n===41;
    const count=n===41?1:n===14?3:second?3:2;
    const color=n===14?"#dfa631":n===41?"brass":body;
    const z=2.85;
    box(0,0,4.04,W*.85,.152,.106,trim);
    if(!pendants){
      box(0,0,z+.35,W,.68,.224,color,.103);
      row(15,W-.03,x=>box(x,0,z+.283,.068,.722,.343,cloth,.025));
      for(const e of sides){
        rod(e*X*.76,0,z+.32,e*X*.76,0,4.04,.02,trim);
        box(0,e*.372,z+.26,W,.034,.093,trim);
      }
    }
    row(count,W*.94,(x,i)=>{
      const b=z+(second?i%2*.135:0),r=n===41?.389:.26;
      if(pendants)rod(x,0,b+.333,x,0,4.01,.026,"iron");
      cyl(x,0,b+.269,r*.22,.244,trim);
      if(second)ball(x,0,b+.165,r,r,r*.91,color);
      else cyl(x,0,b+.149,r,.3,color,r*.405);
      cyl(x,0,b+.022,r*1.03,.047,trim);
      ball(x,0,b,.77*r,.77*r,r*.64,"glow");
      if(posh||n===41)for(let j=0;j<8;j++){
        const a=j*pi/4;
        rod(x+r*Math.sin(a),r*Math.cos(a),b,x+r*.398*Math.sin(a),r*.398*Math.cos(a),b+.3,.014,"gold");
      }
    });
    if(cheap)patch(0,-.388,z+.28);
  }
  function partition(){
    const H=second?2.35:1.97;
    for(const a of sides){
      box(a*X,0,.096,.198,.737,.185,trim);
      box(a*X,0,H/2,.14,.147,H,timber);
      ball(a*X,0,H,.112,.112,.099,trim);
    }
    for(const z of [.244,H-.04])box(0,0,z,W,.169,.127,trim);
    row(second?7:12,W-.194,(x,i)=>{
      const c=style==="hospitality"?"cream":n===37?"oak":timber;
      box(x,0,H/2+.082,second?.188:.091,.091,H-.39,c,.02,second?.48:0,0,cheap?.044*Math.sin(i):0);
    });
    if(posh||second)for(const a of sides)rod(-.72,a*.117,.28,.72,a*.117,H-.06,.032,trim);
    if(n!==37)row(4,W-.25,(x,i)=>leafPot(x,0,H,.154,i,false));
    if(cheap)patch(-.58,-.074,1.04);
  }
  function wallArt(){
    const sets=n===16?3:second?2:1;
    row(sets,W,(x,i)=>{
      const z=2.28,l=W/sets-.054,h=sets===3?.92:1.09;
      box(x,0,z,l,.126,h,n===40?"walnut":"gold");
      for(const side of sides){
        if(n===40){
          row(7,l-.14,(u,j)=>box(x+u,side*.09,z,(l-.14)/7,.11,h-.128,j%3?"teal":"brass",.046));
        }else{
          box(x,side*.063,z,l-.084,.038,h-.088,"cream");
          box(x,side*.086,z,l*.828,.024,h*.824,["#28475a","#b7573b","#49726d"][i]);
          ball(x-l*.119,side*.114,z+.111,l*.16,.021,h*.17,"#ffc15a");
          for(let k=0;k<3;k++)ball(x+l*(k%2?.134:-.124),side*(.128+.02*k),z-h*(.181+.052*k),l*.278,.022,h*(.196-.044*k),["#e89454","#a6463d","#1d6267"][k]);
        }
      }
    });
  }
  if(n===229){
    for(const a of sides)for(const b of sides)box(a*X,b*Y,1.64,.085,.085,3.28,"oak");
    const count=second?11:7;
    row(count,W,(x,i)=>{
      const c=i%2?"cream":"#edaa23";
      for(const e of sides){
        box(x,e*D*.25,3.469,W/count+.004,D*.561,.104,c,.013,0,-e*.463);
        box(x,e*D*.49,3.096,W/count,.062,.323,c,.025);
        ball(x,e*D*.49,2.959,W/count*.495,.037,.094,c);
      }
    });
    return;
  }
  if(n===14||n===41||n>=209)return light();
  if(n===16||n===39||n===40)return wallArt();
  if(n===15){
    for(const h of [.88,1.76]){box(0,0,h,W,.564,.106,"walnut");row(5,W-.08,(x,i)=>leafPot(x,0,h+.048,.243,i,false))}
    for(const a of sides)box(a*X,.224,1.238,.113,.141,2.476,"iron");
    return;
  }
  if(n===38||n>=203)return leafPot(0,0,0,.684,n===38?1:n-203,n!==38);
  if(n===37||n>=197)return partition();
  storage(n===30||n>=185&&n<=190,n===43||n>=191,n===32);
}
