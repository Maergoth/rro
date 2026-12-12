// Prop coordinates use the reference rig's palm center. Local -Y projects to +Z in Godot.
export function kitchenTool(s,n){
  const {box,cyl,rod,ball,group}=s;
  const left=n===19||n===30, teal="#197e74",steel="#bacad0", dark="#303b47",gold="#f2ac44";
  s.mark(left?"Hand_L":"Hand_R");
  group((left?1:-1)*.404528,-.203,1.566,0,()=>{
    if(n===19){
      cyl(0,0,.105,.377,.04,"walnut");
      cyl(0,0,.132,.38,.024,"brass");
      cyl(0,0,.146,.363,.019,teal);
      cyl(0,0,.156,.329,.016,"#c8854b");
      for(let i=0;i<24;i++){
        const a=i*Math.PI/12;
        box(.347*Math.cos(a),.347*Math.sin(a),.16,.012,.034,.01,"#fed887",.003,a);
      }
    }
    if(n===0 || n===30){
      const fine=n===30, end=fine?.315:.43;
      for(const sign of [-1,1]){
        if(!fine&&sign===1)s.mark("Tine");
        const spread=sign*(fine?.027:.041);
        rod(0,.123,0,spread,-end+.067,0,fine?.012:.018,steel);
        rod(spread,-end+.067,0,sign*.013,-end,-.025,fine?.009:.021,"chrome");
        if(!fine){
          for(let j=0;j<3;j++)ball(sign*.021,-end+.015-j*.028,-.032,.013,.032,.041,steel);
          rod(sign*.008,.075,0,sign*.022,-.11,0,.024,sign===1?teal:"#185759");
        }
      }
      s.mark(left?"Hand_L":"Hand_R");
      cyl(0,.108,0,.034,.054,gold);
      box(0,.035,0,.063,.168,.056,teal,.023);
    }
    if(n===28 || n===34){
      box(0,.006,0,.068,.273,.069,n===28?dark:"walnut",.024);
      for(const y of [-.08,.007,.094])cyl(0,y,.033,.012,.008,gold);
      box(0,-.126,0,.078,.039,.081,"chrome",.012);
      if(n===28){
        box(0,-.258,-.021,.023,.255,.121,steel,.009);
        box(0,-.397,-.005,.021,.084,.086,steel,.009,0,-.27);
        ball(0,-.418,.01,.011,.065,.033,steel);
        box(0,-.252,.038,.027,.223,.012,"#effbff",.005);
        box(0,-.214,-.012,.026,.079,.021,teal,.005);
      }else{
        rod(0,-.135,0,0,-.259,-.055,.024,"steel");
        box(0,-.347,-.06,.189,.245,.022,steel,.01);
        for(const x of [-.049,0,.049])box(x,-.353,-.047,.023,.165,.004,dark,.001);
      }
    }
  });
}
