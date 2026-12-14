// Small illustrated family marks for menu navigation. Keep them separate
// from the game board art so the directory can open without Godot.
export function illustration(item){
  const {id,kind,family,base,protein}=item;
  const hash=[...id].reduce((n,c)=>(n*31+c.charCodeAt(0))>>>0,0);
  const cream="#fff4d5",ink="#233c41",gold="#ffb341",red="#f36845",leaf="#62a66a",mint="#afe07b";
  const shades=["#f58554","#eaa24b","#b76645","#f28773","#ffbf44","#fce6c9","#8cc984","#bc839e"];
  const tone=shades[hash%shades.length];
  const path=(d,fill,width=1.6)=>'<path d="'+d+'" fill="'+fill+'" stroke-width="'+width+'"/>';
  const ellipse=(x,y,a,b,c,w=1.6)=>'<ellipse cx="'+x+'" cy="'+y+'" rx="'+a+'" ry="'+b+'" fill="'+c+'" stroke-width="'+w+'"/>';
  const box=(x,y,a,b,r,c)=>'<rect x="'+x+'" y="'+y+'" width="'+a+'" height="'+b+'" rx="'+r+'" fill="'+c+'"/>';
  const rotate=(deg,x,y,child)=>'<g transform="rotate('+deg+' '+x+' '+y+')">'+child+'</g>';
  const repeat=(n,fn)=>Array.from({length:n},(_,i)=>fn(i)).join("");
  const shine=(x,y)=>path("M"+x+" "+y+"l1 4 4 1-4 1-1 4-1-4-4-1 4-1Z","#fff",.3);
  const plate=ellipse(58,63,47,25,"#f8efda")+ellipse(58,59,47,25,"#fffefa")+ellipse(58,59,38,18,"#dfece7",1);
  const garnish=(x,y)=>ellipse(x,y,7,5,red)+ellipse(x-2,y-1,2,1,cream,0)+rotate(-24,x,y,ellipse(x+8,y,7,3,mint));
  const dots=(x,y,color)=>repeat(9,i=>ellipse(x+i*13%31,y+i*7%14,1.5,1.5,color,0));
  let art=plate;
  if(kind==="drink"){
    const color={coffee:"#734538","black-tea":"#b96132","mint-tea":leaf,lime:"#98d962",soda:"#81d5eb",water:"#cee6ed",berry:"#ed577c",sunset:"#f88e45",cola:"#804c3c","red-wine":"#9e3c5d",orange:"#ffb245"}[id]||tone;
    if(["Coffee","Tea","Chocolate"].includes(family)){
      art=ellipse(55,73,39,13,cream)+ellipse(83,47,16,14,"#f5faf3")+ellipse(83,47,10,9,"#efdaac")
        +path("M25 34Q29 74 49 74H62Q82 72 85 34Z","#fff9e9")+ellipse(55,34,30,10,cream)+ellipse(55,35,25,7,color)
        +path("M38 52Q40 62 49 65","none",2)+repeat(3,i=>path("M"+(44+11*i)+" 24q4-4 0-8t2-8","none",1.4));
    }else if(["Wine","Cocktail"].includes(family)){
      art=ellipse(57,83,19,4,"#fffef7")+path("M55 48h4l1 33h-6Z",cream)
        +path("M29 16Q21 61 57 61Q93 61 85 16Z","#fffff5")
        +path("M31 28Q31 57 57 57Q83 57 83 28Z",color,1)+ellipse(57,27,25,5,color)
        +path("M37 35l4 10","none",2)+ellipse(81,17,12,12,gold)+ellipse(81,17,8,8,"#ffe9a0",.7);
    }else{
      art=path("M27 22H87L79 78Q57 88 35 78Z","#fffdfa")+path("M32 31H82L76 75Q57 82 38 75Z",color,1)
        +ellipse(57,24,30,8,"#fafffc")+ellipse(57,25,25,5,color,1)
        +path("M59 26L72 6H94","none",5)+'<path d="M59 26L72 6H94" stroke="'+red+'" stroke-width="3"/>'
        +rotate(-16,46,40,box(41,36,13,12,3,"#fffdedaa"))+rotate(22,64,54,box(56,45,14,13,3,"#fffded96"))
        +path("M43 59L45 70","none",2);
      if(base!=="soda")art+=ellipse(32,22,14,14,id==="lime"?leaf:gold)+ellipse(32,22,10,10,cream,.7)+path("M24 18l16 8m-4-12-8 16","none",.8);
    }
  }else if(family==="Burger"||family==="Sandwich"){
    art+=box(22,54,71,17,8,"#d57a32")+box(20,44,75,18,9,protein==="plant"?leaf:"#7b422c")
      +path("M22 42L89 40L91 48L76 48L63 60L51 49L20 47Z","#ffcd49")
      +path("M21 37Q12 44 25 46Q32 54 39 45Q50 39 57 48Q64 53 70 43Q87 50 94 43L85 34Z",mint)
      +box(25,34,64,8,4,red)+path("M19 34Q22 8 59 8Q91 9 95 34Q89 44 19 34Z",gold)
      +repeat(7,i=>rotate(i%2?30:-20,32+i*8,23,ellipse(32+i*8,23+i*7%8,2.4,1.1,cream,0)));
  }else if(kind==="dessert" && base==="cake"){
    art+=path("M25 38L79 17 85 61 25 74Z","#8b513b")+path("M25 48L82 31 83 38 25 56Z",cream,1)
      +path("M25 62L84 47 84 52 25 68Z",cream,1)+path("M25 38L64 9Q81 13 90 25L84 33Z",id==="cake"?"#6e4035":tone)
      +ellipse(63,19,8,7,red)+path("M63 14Q60 6 72 4","none");
  }else if(kind==="dessert"){
    art=ellipse(58,80,23,5,cream)+box(52,54,12,27,5,cream)+ellipse(58,39,35,16,"#f8fcff")
      +ellipse(45,33,18,18,cream)+ellipse(72,35,19,18,tone)+ellipse(56,22,18,15,"#ffb7bf")
      +path("M22 40Q30 72 58 70Q89 68 94 40Q60 54 22 40Z","#8fd3d5")
      +ellipse(57,10,6,6,red)+dots(42,20,"#9c4b32");
  }else if(base==="fries"){
    art+=repeat(11,i=>rotate(i*7-40,51,60,box(33+i*4,18+i%3*5,9,50,3,i%3?gold:"#ffdb7a")))
      +path("M24 46Q57 52 88 46L80 74Q57 81 33 74Z",red)+ellipse(56,63,12,10,cream)+path("M52 63h8","none",3);
  }else if(kind==="side"&&family==="Potato"){
    art+=rotate(-13,56,50,ellipse(56,50,35,23,"#b56839")+ellipse(56,43,28,14,"#ffdb96")+ellipse(56,39,19,10,cream)
      +box(51,29,16,12,3,"#ffcd48")+dots(38,34,leaf)+dots(45,36,red));
  }else if(kind==="side"||base==="garden"){
    const green=family==="Greens"||family==="Vegetable"||base==="garden";
    art+=ellipse(57,45,39,18,cream)+repeat(15,i=>rotate(i*29,56,43,ellipse(54+i%3*6,21+i*9%19,10,6,green?[mint,leaf,"#badf7b"][i%3]:[tone,gold,cream][i%3])))
      +garnish(42,34)+garnish(68,39)+path("M18 45Q23 79 57 79Q92 79 96 45Q54 63 18 45Z","#f4f3dc")+path("M24 55Q59 73 90 55","none",1.3);
  }else{
    const c=protein==="chicken"?gold:protein==="fish"?"#f88e69":protein==="plant"?leaf:kind==="starter"?red:"#aa543b";
    art+=rotate(-15,55,48,path("M24 50Q25 21 47 20Q83 17 86 42Q85 65 70 66Q44 69 24 50Z",c)
      +path("M37 32L49 57M49 27L61 57M61 27L73 52M35 45L65 30M45 54L77 38","none",2.7));
    if(base==="special"||base==="tasting")art+=rotate(18,56,32,box(49,24,17,13,2,"#ffda72"));
    art+=garnish(74,67)+garnish(29,53);
  }
  return '<svg viewBox="0 0 116 96" aria-hidden="true" xmlns="http://www.w3.org/2000/svg"><ellipse cx="58" cy="82" rx="40" ry="7" fill="#213e3e20"/><g fill="none" stroke="'+ink+'" stroke-linejoin="round" stroke-linecap="round" stroke-width="1.6">'+art+shine(13,21)+shine(101,58)+'</g></svg>';
}
