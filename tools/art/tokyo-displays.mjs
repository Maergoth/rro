// Original paper-cut display art. Four separate cases share one mipmapped
// sheet. The game supplies the glass, brass framing, lights and reflections.
// Rebuild with node tools/art/tokyo-displays.mjs, then Godot --headless --import.
import {writeFileSync} from "node:fs";
const sheet = ['<svg xmlns="http://www.w3.org/2000/svg" width="2048" height="1024" viewBox="0 0 1600 800">'];
const draw = line => sheet.push(line);
const group = transform => draw(`<g transform="${transform}">`);
const end = () => draw("</g>");
const rect = (x,y,w,h,fill,r=0) => draw(`<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="#${fill}"/>`);
const oval = (x,y,w,h,fill) => draw(`<ellipse cx="${x}" cy="${y}" rx="${w}" ry="${h}" fill="#${fill}"/>`);
const path = (d,fill) => draw(`<path d="${d}" fill="#${fill}"/>`);
const ink="1e3039", red="b5412b", cream="f5dbab", honey="dd9947", wood="834627", mint="79bcb2";
const palette=[red,cream,"387378","9e4636",honey,"48677e","9baf89"];
function casework(x,y,wall,trim){
  group(`translate(${x} ${y})`);
  rect(0,0,800,400,wall);
  for(let i=0;i<16;i++) rect(i*50,0,3,392,trim);
  for(const side of [18,755]) rect(side,0,27,400,ink);
  shelf(363,wall);
}
function shelf(y,edge=honey){
  rect(0,y,800,21,"452823");
  rect(0,y,800,13,wood);
  rect(0,y,800,4,edge);
}
function print(x,y,w,h,sunset){
  group(`translate(${x} ${y}) scale(${w/200} ${h/160})`);
  rect(0,0,200,160,"422921");
  rect(5,5,190,150,honey);
  rect(7,7,186,146,cream);
  rect(17,17,166,126,sunset?"e39154":mint);
  oval(126,54,26,26,sunset?"ffdf91":"eb6140");
  rect(17,91,166,52,sunset?"b45946":"3a8892");
  path("M17 104 L40 79 56 85 86 45 100 45 131 81 145 70 183 95 V111 H17Z",sunset?"704858":"31536a");
  path("M68 69 L86 45 H100 L115 64 104 59 96 65 87 57 78 67 80 58Z","fff0d3");
  for(let i=0;i<5;i++) rect(80+(i*31)%53,116+i*5,32-(i*3),2,cream);
  path("M17 85 Q58 103 62 121 L92 143 H17Z M183 91 L143 131 118 143 H183Z",ink);
  rect(161,29,9,18,red);
  end();
}

// Indigo bindery. Two prints above rows of cloth spines and gilt bands.
casework(0,0,"365467","2c4656");
print(190,42,210,151,true);
print(424,62,180,131,false);
shelf(193);
for(let i=0,x=53;x<738;i++){
  const w=13+i*7%13, h=89+i*47%61;
  rect(x,363-h,w,h,palette[(i*11+Math.floor(i/6))%7],2);
  rect(x+1,373-h,w-2,3,honey);
  rect(x+2,345,w-4,2,cream);
  rect(x+4,384-h,w-8,31,i%3===0?ink:cream);
  if(i%2===1) rect(x+6,388-h,w-12,21,wood);
  x+=w+2;
}
for(const x of [80,635])for(let j=0;j<5;j++){
  const offset=x+(j*7)%10;
  rect(offset,176-j*17,100,16,palette[(x+j)%7],3);
  rect(offset+5,179-j*17,89,10,cream);
}
end();

// A tokonoma showing a pruned pine and an arrangement of plum branches.
casework(800,0,"e3bc87","d2ab77");
rect(77,8,191,321,"486c63");
rect(94,31,157,252,"f7ebc6");
oval(171,117,52,52,red);
path("M94 212 L136 186 172 208 207 156 251 205 V283 H94Z","799c89");
path("M94 224 L155 249 206 213 251 200 V283 H94Z","325858");
rect(65,326,215,8,wood);
rect(329,315,285,48,"633b25");
rect(314,303,315,15,wood);
path("M396 262 Q490 236 421 189 Q351 125 493 103 L519 62 541 67 Q535 125 450 140 Q397 154 493 202 L553 148 571 150 504 219 Q527 243 509 261Z","513521");
path("M462 260 Q493 232 453 207 Q394 163 414 148 L433 141 Q414 166 465 194 Q526 226 493 245Z","915237");
path("M409 174 L307 147 305 154 426 196Z M464 135 L593 99 594 108 462 150Z","513521");
for(const [x,y,r] of [[506,66,81],[591,103,80],[417,115,85],[324,151,83],[564,161,63],[254,174,54]]){
  oval(x,y,r,r*.29,"17453f");
  for(let j=0;j<6;j++)oval(x-r*.73+j*r*.29,y-r*.12-(j%3)*6,r*.33,r*.24,j%2?"3c7161":"4c805c");
  oval(x-9,y-r*.38,r*.52,r*.14,"92a753");
}
path("M352 250 H556 L530 297 H376Z",ink);
rect(342,246,224,12,"386068",4);
rect(386,296,136,7,"282e32");
for(const [x,y,w,h] of [[129,264,46,87],[640,218,52,131]]){
  group(`translate(${x} ${y})`);
  path("M-2 45 L-13 -11 -62 -51 -17 -25 -31 -81 -10 -46 7 8 14 -21 43 -47 19 -10 5 48Z","432926");
  for(const [u,v] of [[-30,-77],[-19,-27],[-48,-44],[29,-31],[44,-48]]){
    for(let i=0;i<5;i++)oval(Math.round(u+9*Math.cos(i*1.257)),Math.round(v+9*Math.sin(i*1.257)),7,7,"db6157");
    oval(u,v,5,5,"ffd981");
  }
  oval(0,Math.round(h*.64),w,Math.round(h*.46),"288284");
  rect(-17,13,34,45,"288284");
  rect(-21,11,42,6,"1e5157");
  end();
}
end();

// Kiln exhibition. Thrown bottles, slipware, nested bowls, cobalt plates.
casework(0,400,"79442b","67351f");
for(const [x,y,r] of [[218,176,102],[529,156,78],[664,220,60]]){
  for(const [scale,color] of [[1,ink],[.964,cream],[.88,"335579"],[.84,cream],[.55,"467790"],[.52,"f4d6a5"]]){
    oval(x,y,Math.round(r*scale),Math.round(r*scale),color);
  }
  for(let i=0;i<8;i++){
    group(`translate(${x} ${y}) rotate(${45*i}) scale(${r/100})`);
    path("M0 -43 Q29 -19 0 0 Q-29 -19 0 -43 M0 -81 L10 -68 0 -58 -10 -68Z","255471");
    end();
  }
  oval(x,y,9,9,honey);
}
shelf(276);
for(const [x,y,scale,tone] of [[356,276,1.26,"d49342"],[430,276,.76,mint],[143,363,.69,"226775"],[593,363,.89,"d95c37"]]){
  group(`translate(${x} ${y}) scale(${scale})`);
  path("M-20 0 Q-68 -61 -21 -88 Q-7 -98 -15 -138 H15 Q7 -98 21 -88 Q68 -61 20 0Z",tone);
  rect(-18,-142,36,9,ink,4);
  rect(-39,-61,78,16,cream);
  rect(-39,-55,78,4,"265272");
  rect(-24,-5,48,6,"583321");
  end();
}
for(const [x,y,count,c] of [[234,276,3,"4c8697"],[530,276,2,"2c5156"],[266,362,2,"dc6b46"],[427,362,2,"437676"],[689,362,2,"235366"]]){
  for(let i=0;i<count;i++){
    group(`translate(${x} ${y-i*16})`);
    path("M-61 -43 Q-55 -9 -28 -4 V0 H28 V-4 Q55 -9 61 -43Z",c);
    rect(-61,-45,122,5,cream,2);
    rect(-55,-34,110,3,honey);
    end();
  }
}
end();

// Ribbed paper lamps. Deep red ribs, brass caps and braided tassels.
casework(800,400,"29363e","212e35");
for(const [x,y,w,h,col] of [[120,166,53,85,"eca04b"],[691,212,49,92,"efb55c"],[408,164,90,114,"ffcf76"],[251,225,66,77,"e54d2c"],[562,138,51,93,"d43c2b"]]){
  rect(x-3,0,6,y-h+10,"151d26");
  rect(x-5,y+h-8,10,58,red);
  rect(x-11,y+h+32,22,28,"da7130",4);
  rect(x-w*.44,y-h-8,w*.88,h*2+16,"101c21",7);
  rect(x-w*.37,y-h-6,w*.74,7,honey);
  oval(x,y,w,h,col);
  oval(x,y,w*.76,h*.98,col==="ffcf76"?"ffecb2":"ff9953");
  for(let j=-8;j<=8;j++){
    const breadth=Math.floor(w*Math.sqrt(1-(j/9)**2));
    rect(x-breadth,Math.round(y+j*h/9)-1,breadth*2,3,col==="ffcf76"?"d79851":"ac452a");
  }
  oval(x,y,w*.55,w*.55,ink);
  oval(x,y,w*.46,w*.46,cream);
  for(let j=0;j<6;j++){
    group(`translate(${x} ${y}) rotate(${j*60}) scale(${w/100})`);
    path("M0 -40 L10 -20 0 0 -10 -20Z",red);
    end();
  }
}
end();
draw("</svg>");
writeFileSync(new URL("../../apps/client-godot/assets/objects/tokyo-displays.svg",import.meta.url),sheet.join("\n")+"\n");
