// Eight vertical tower names. Original line drawings keep the Latin
// lettering and Japanese marks legible in a build without system fonts.
// Each 128 x 1024 panel has an enamel gutter for the smaller mip levels.
import {writeFileSync} from "node:fs";
const panels=[
  ["SORA","205b94","153967","M48 7L53 14M12 31V21H89V31M36 27Q32 41 13 48M58 28V40Q58 46 67 46H85L87 39M20 56H81M50 57V86M9 87H92"],
  ["MORI","197567","154443","M50 5V42M20 16H80M48 17Q37 33 18 39M53 17Q64 33 85 38M27 43V93M7 56H44M26 57L6 83M29 58L42 73M72 43V93M54 56H94M71 57L49 85M74 57L94 83"],
  ["HANA","bb415e","782742","M8 18H92M32 6V30M68 6V30M38 35Q29 52 9 65M26 52V92M55 36V82Q55 89 63 89H83Q90 89 90 74M56 64Q74 56 87 43"],
  ["YAMA","b24225","702c26","M50 10V81M15 34V89M15 82H85M85 34V89"],
  ["TSUKI","584f86","282d5d","M12 90Q26 73 26 49V12H77V89H60M27 36H75M27 60H75"],
  ["HOSHI","b87a27","804128","M22 9H78V44H22ZM24 26H76M25 50Q20 62 10 69M23 58H86M49 49V90M22 74H82M7 90H93"],
  ["KAWA","137c9d","0c4267","M20 11V48Q20 74 9 90M50 17V81M81 9V92"],
  ["HIKARI","a63933","612a38","M50 6V44M16 14L31 34M82 13L68 34M7 45H93M37 46Q36 82 8 91M62 46V83Q62 89 70 89H85Q92 89 92 74"]
];
const glyphs={
  A:"M1 35L13 1L25 35M6 23H20",H:"M2 1V35M24 1V35M2 18H24",I:"M5 1H21M13 1V35M5 35H21",
  K:"M2 1V35M24 1L2 21M11 14L25 35",M:"M2 35V1L13 21L24 1V35",N:"M2 35V1L24 35V1",
  O:"M13 1Q25 1 25 18Q25 35 13 35Q1 35 1 18Q1 1 13 1Z",R:"M2 35V1H14C28 1 28 19 14 19H2M13 19L25 35",
  S:"M23 5C16 -3 2 0 2 9C2 20 24 15 24 26C24 37 9 38 1 31",T:"M1 1H25M13 2V35",U:"M2 1V25Q2 35 13 35Q24 35 24 25V1",
  W:"M0 1L5 35L13 12L21 35L26 1",Y:"M1 1L13 18L25 1M13 18V35"
};
const out=['<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'];
const cream="#fff6d9",brass="#ffcf84";
const ink=(line,w,color=cream)=>out.push(`<path d="${line}" fill="none" stroke="${color}" stroke-width="${w}" stroke-linecap="square" stroke-linejoin="round"/>`);
for(const [index,[word,base,shade,mark]] of panels.entries()){
  out.push(`<g transform="translate(${index*128} 0)"><rect width="128" height="1024" fill="#${shade}"/><rect x="6" y="9" width="116" height="1006" rx="5" fill="#${base}"/>`);
  ink("M10 171V951M118 171V951",2,brass);
  out.push(`<circle cx="64" cy="93" r="51" fill="#${shade}" stroke="${brass}" stroke-width="3"/><g transform="translate(24 53) scale(.8)">`);
  ink(mark,7.4);
  out.push("</g>");
  const step=Math.min(156,719/word.length);
  for(const [i,ch] of [...word].entries()){
    out.push(`<g transform="translate(30.2 ${509+(i-(word.length-1)*.5)*step}) scale(2.6)">`);
    ink(glyphs[ch],4.3);
    out.push("</g>");
  }
  ink("M24 174H104M24 949H104M46 985L64 967L82 985M55 990L64 981L73 990",3,brass);
  out.push("</g>");
}
out.push("</svg>");
writeFileSync(new URL("../../apps/client-godot/assets/objects/tokyo-blades.svg",import.meta.url),out.join("\n")+"\n");
