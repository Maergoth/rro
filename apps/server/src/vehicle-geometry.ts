// Physical dimensions in metres. All six trims share the same footprint.
// tests/vehicle-energy.test.mjs compares these against the staged meshes.
const bodies:Record<string,readonly [number,number]>={
  "vesper-wedge-supercar":[4.45,2.2762],"meridian-grand-tourer":[4.62,2.1737],
  "riviera-open-speedster":[3.91,1.9925],"redline-muscle-coupe":[4.84,2.297],
  "zenith-track-special":[4.69,2.3798],"switchback-rally-hatch":[4.08,2.0475],
  "nightshift-street-coupe":[4.37,2.0919],"comet-electric-fastback":[4.72,2.2434],
  "puddlejumper-city-car":[3.26,1.8426],"boardwalk-surf-wagon":[4.83,2.1529],
  "highpass-trail-suv":[4.52,2.1947],"stardust-finned-cruiser":[5.19,2.2599]
};
export function bodySize(sku:string){
  const [length,width]=sku==="bike"?[1.83,.64] as const:bodies[sku.replace(/-\d\d$/,"")]??[4.5,2.2];
  return {length,width};
}
type Pose={x:number,z:number,yaw:number};
export type Body=Pose&{length:number,width:number};

// Separating axes for two rotated, centred rectangles. The local +Z
// axis points toward the rear bumper, as it does in commute_street.gd.
export function overlaps(a:Body,b:Body){
  const dx=a.x-b.x,dz=a.z-b.z;
  const c=Math.abs(Math.cos(a.yaw-b.yaw)),s=Math.abs(Math.sin(a.yaw-b.yaw));
  function separates(p:Body,q:Body){
    const cs=Math.cos(p.yaw),sn=Math.sin(p.yaw);
    return Math.abs(dx*cs-dz*sn)*2>=p.width+c*q.width+s*q.length ||
      Math.abs(dx*sn+dz*cs)*2>=p.length+c*q.length+s*q.width;
  }
  return !separates(a,b)&&!separates(b,a);
}
export function vehicleAt(p:Pose,sku:string):Body{
  return {x:p.x,z:p.z,yaw:p.yaw,...bodySize(sku)};
}
export function servicePort(p:Pose,sku:string,station:{x:number,z:number},lane:number,ev:boolean){
  const side=ev?-lane:lane;
  const sx=station.x+(ev?7.4*lane:0),sz=station.z+(ev?0:lane*.858);
  const edge=ev?-1:1;
  const px=sx+side*.312,pz=sz+.628*edge;
  const {length,width}=bodySize(sku);
  const cs=Math.cos(p.yaw),sn=Math.sin(p.yaw);
  const dx=(px-p.x)*cs-(pz-p.z)*sn>=0?1:-1;
  const fx=p.x+dx*(width*.5+.012)*cs+length*.235*sn;
  const fz=p.z-dx*(width*.5+.012)*sn+length*.235*cs;
  const fy=Math.min(1.01,Math.max(.78,length*.208));
  const reach=Math.hypot(fx-sx-side*.196,fy-1.805,fz-sz-.596*edge);
  return {px,pz,side,dx,fx,fz,reach};
}
