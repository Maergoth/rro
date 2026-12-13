// Vector event symbols, rasterized at the prop catalog's native resolution.
import {readFileSync,writeFileSync} from "node:fs";
import sharp from "sharp";
import {inspectPNG} from "./inspect.mjs";
const ink="#123453",gold="#ffcd4e";
const path="planning/prop-manifest.json";
const catalog=JSON.parse(readFileSync(path));
const repeat=(n,step,origin,element)=>Array.from({length:n},(_,i)=>
  '<g transform="rotate('+i*step+' '+origin+')">'+element+'</g>').join("");
const star=(x,y,s)=>`<path fill="#fff9c1" stroke-width="4" transform="translate(${x} ${y}) scale(${s})" d="M0-22 Q3-4 20 0Q3 4 0 22 Q-3 4-20 0 Q-3-4 0-22Z"/>`;
const symbols={
  "winter-lights":`<path fill="none" d="M26 39 Q126 113 226 39M128 76v19"/>
    <path fill="#4a92ac" d="M108 97h40v25h-40z"/>
    <circle cx="128" cy="167" r="63" fill="#bf3949"/><circle cx="122" cy="158" r="52" stroke="none" fill="#f55a5c"/>
    <g stroke="#fff5e0" stroke-width="6">${repeat(6,60,"128 165",'<path fill="none" d="M128 165v-40m-12 6 12 11 12-11"/>')}</g>
    ${star(51,103,1)}${star(205,108,.9)}${star(177,45,.65)}`,
  "spring-garden":`<path fill="#58b768" d="M118 213Q24 220 15 121Q113 122 118 213ZM144 214Q219 217 239 136Q155 134 144 214Z"/>
    <path fill="#d87b41" d="M73 164h110l-15 67H88Z"/><path fill="#f9b259" d="M65 152h126v31H65Z"/>
    ${repeat(6,60,"128 95",'<ellipse cx="128" cy="56" rx="25" ry="39" fill="#ff9fac"/>')}
    <circle cx="128" cy="95" r="33" fill="${gold}"/><circle cx="116" cy="82" r="9" fill="#fff5c3" stroke="none"/>
    ${star(205,62,.8)}${star(43,94,.65)}`,
  "autumn-harvest":`<path fill="#619441" d="M130 92Q62 89 46 23Q126 16 130 92Z"/>
    <path fill="#a2753d" d="M116 97Q113 49 144 24L169 43Q137 61 142 96Z"/>
    <path fill="#f37d24" d="M128 86C-13 25-20 227 98 213Q128 226 161 213C267 223 262 31 128 86Z"/>
    <ellipse cx="128" cy="150" rx="65" ry="70" fill="#ffa131"/>
    <ellipse cx="128" cy="150" rx="33" ry="72" fill="#ffbb47"/>
    <path fill="none" stroke="#ffeda7" d="M117 146Q117 120 127 104"/>
    ${star(204,52,1)}${star(39,73,.6)}`
};
for(const [id,shape] of Object.entries(symbols)){
  const doc=`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="1024" height="1024"><g stroke="${ink}" stroke-width="8" stroke-linecap="round" stroke-linejoin="round">${shape}</g></svg>`;
  const bytes=await sharp(Buffer.from(doc)).resize(256,256).png().toBuffer();
  const file="artwork/props/"+id+".png";
  const {width,height,sha256}=inspectPNG(bytes);
  writeFileSync(file,bytes);
  const entry={id,path:file,width,height,sha256,group:"market"};
  const old=catalog.props.find(p=>p.id===id);
  if(old)Object.assign(old,entry);
  else catalog.props.push(entry); // stable P-codes for earlier sprites
}
writeFileSync(path,JSON.stringify(catalog,null,2)+"\n");
