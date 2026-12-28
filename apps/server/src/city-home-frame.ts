import type {CityLot} from "./city-world.js";

type Garden={grounds?:string,garageSide?:string,objects?:{x:number,y:number}[]};
type Point={x:number,y:number,z:number,yaw:number};

// Same half-metre grid and front-door pivot as HomeFacade.to_street.
// The public stair tower and the rest of a deed are outside this frame.
function roomFrame(site:CityLot,plan:string,design:string){
  const [width,height,custom,upper]=JSON.parse(plan) as [number,number,boolean,number|null];
  const lateral=site.lateral;
  const across=lateral?-site.centerZ:site.centerX,along=lateral?site.centerX:site.centerZ;
  const side=site.facing,inner=((across%40+40)%40)<20?1:-1;
  const garden=JSON.parse(design) as Garden;
  const estate=site.model==="manor"&&(custom||!garden.grounds||garden.grounds==="lawn");
  const extra=estate?7:0,pivot=Math.floor(width*.5)*.5+.25,other=width*.5-pivot;
  let fit=1;
  if(!custom){
    fit=Math.min(1,(4.75+extra)/pivot,(4.25+extra)/other,(8+2*extra)/(height*.5));
    for(const obj of garden.objects??[]){
      if(obj.y>=-1||obj.x>=14&&!extra||obj.y< -9-2*extra)continue;
      const gap=Math.abs((obj.x>=14?13-obj.x:obj.x)+.5-4.8+extra)-1.15;
      fit=Math.min(fit,Math.max(Math.min((gap+.25)/pivot,(gap-.25)/other),(-obj.y-2.15)/(height*.5)));
    }
    fit=Math.max(.05,fit);
  }
  const garage=garden.garageSide==="left"?-side:garden.garageSide==="right"?side:site.model==="manor"?-inner:inner;
  const doorX=custom?(lateral?-site.z-site.depth*.5:site.x+site.width*.5):across+inner*(3+extra)-2.2*garage+.25*side;
  const doorZ=custom?(lateral?site.x+site.width*.5:site.z+site.depth*.5):along-side*1.5;
  return {width,height,custom,upper,doorX,doorZ,pivot,side,fit,lateral};
}

export function cityRoomPoint(site:CityLot,point:Point,apartment:number,plan:string,design:string){
  const {width,height,custom,upper,doorX,doorZ,pivot,side,fit,lateral}=roomFrame(site,plan,design);
  if(lateral)point={x:-point.z,z:point.x,y:point.y,yaw:point.yaw-Math.PI*.5};
  const h=(point.y-site.padCm*.01-.055)/2.65-apartment;
  if(h<-.09||h>(upper??0)+.09)return;
  const x=custom?2*(point.x-doorX)*side+width*.5:2*((point.x-doorX)*side/fit+pivot);
  const y=custom?2*(point.z-doorZ)*side+height*.5:2*(point.z-doorZ)*side/fit+height;
  if(x>=0&&x<width&&y>=0&&y<height)
    return {x,y,yaw:point.yaw+(side<0?Math.PI:0),floor:Math.round(h),width,height,count:1+(upper??0)};
}

// Apply the same saved facade, lot orientation and flat landing to the
// walkable bedside tile returned by wakePosition on this particular login.
export function cityWakePoint(site:CityLot,bed:{x:number,y:number,yaw:number,floor:number},apartment:number,
    plan:string,design:string){
  const {width,height,custom,doorX,doorZ,pivot,side,fit,lateral}=roomFrame(site,plan,design);
  const x=custom?doorX+(bed.x-width*.5)*side*.5:doorX+(bed.x*.5-pivot)*side*fit;
  const z=custom?doorZ+(bed.y-height*.5)*side*.5:doorZ+(bed.y-height)*.5*side*fit;
  const yaw=bed.yaw-(side<0?Math.PI:0)+(lateral?Math.PI*.5:0);
  return {x:lateral?z:x,z:lateral?-x:z,y:site.padCm*.01+.055+(apartment+bed.floor)*2.65,yaw:Math.atan2(Math.sin(yaw),Math.cos(yaw)),ground:false};
}
