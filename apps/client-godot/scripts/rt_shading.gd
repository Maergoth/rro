extends RefCounted
## Forward+ room pass. Keep the original cel-shaded foreground and evaluate
## secondary visibility against the room, including off-screen objects.
const SOURCE := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x=8,local_size_y=8,local_size_z=1) in;
layout(rgba16f,set=0,binding=0) uniform image2D frame;
layout(set=0,binding=1) uniform sampler2D depth;
layout(set=0,binding=2) uniform sampler2D normal_roughness;
layout(set=0,binding=3) uniform accelerationStructureEXT scene;
layout(std430,set=0,binding=4) readonly buffer Params {
	mat4 inv_proj;
	mat4 camera_world;
	vec4 settings; // feature bits, lamp count, ambient energy, planar mirror active
	vec4 sun;
	vec4 sunlight;
	vec4 room_max;
	vec4 lights[288]; // 96 sets of centre and range, linear colour and cone, axis and half attenuation
	vec4 world_to_site[3];
	uint sheltered[];
} params;
layout(std430,set=0,binding=5) readonly buffer Paint { vec4 colors[]; } paint;

const int LIGHTING=1, HOME=2, REFLECTIONS=4;
const int FLOOR=1, STEEL=2, GLASS=3, MIRROR=4, BULB=5;
const uint ROOM=1u, ALL_SURFACES=3u;
const float BOUNCE_RANGE=2.65;
const float GLOSS_RANGE=8.;
const float BIAS=.018;

// Find lamps for a tile once. Include the space a diffuse ray could visit,
// so crossing a tile boundary cannot change the illumination of its hit.
shared vec3 points[64];
shared ivec3 bounds_min,bounds_max;
shared uint lamps[6]; // three 32-bit masks for diffuse, three for longer glossy rays
void gather_lamps(vec3 p,bool valid,int features) {
	int lane=int(gl_LocalInvocationIndex);
	if(lane==0) {
		bounds_min=ivec3(1000000);
		bounds_max=-bounds_min;
	}
	if(lane<6) lamps[lane]=0u;
	points[lane]=valid?p:vec3(0.,-10000.,0.);
	barrier();
	if(lane<8) {
		vec3 lo=vec3(10000.),hi=-lo;
		for(int i=lane*8;i<lane*8+8;i++) {
			vec3 pt=points[i];
			if(pt.y>-10000.) { lo=min(lo,pt); hi=max(hi,pt); }
		}
		ivec3 a=ivec3(floor(lo*64.)), b=ivec3(ceil(hi*64.));
		atomicMin(bounds_min.x,a.x); atomicMin(bounds_min.y,a.y); atomicMin(bounds_min.z,a.z);
		atomicMax(bounds_max.x,b.x); atomicMax(bounds_max.y,b.y); atomicMax(bounds_max.z,b.z);
	}
	barrier();
	for(int i=lane;i<min(96,int(params.settings.y));i+=64) {
		vec4 bulb=params.lights[3*i];
		vec3 delta=max(vec3(bounds_min)/64.-bulb.xyz,bulb.xyz-vec3(bounds_max)/64.);
		delta=max(delta,vec3(0.));
		float reach=bulb.w+BOUNCE_RANGE+BIAS;
		float far_reach=bulb.w+GLOSS_RANGE+BIAS;
		float d2=dot(delta,delta);
		if(d2<reach*reach) atomicOr(lamps[i/32],1u<<(i%32));
		if((features&REFLECTIONS)!=0 && d2<far_reach*far_reach) atomicOr(lamps[3+i/32],1u<<(i%32));
	}
	barrier();
}

// Return a linear pigment and a material ID for the closest triangle.
vec4 trace(vec3 start,vec3 direction,float limit,uint layers,out float distance_to_hit) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q,scene,gl_RayFlagsOpaqueEXT,layers,start,.003,direction,limit);
	while(rayQueryProceedEXT(q)) {}
	distance_to_hit=limit;
	if(rayQueryGetIntersectionTypeEXT(q,true)==gl_RayQueryCommittedIntersectionNoneEXT)
		return vec4(0.,0.,0.,-1.);
	distance_to_hit=rayQueryGetIntersectionTEXT(q,true);
	uint face=rayQueryGetIntersectionInstanceCustomIndexEXT(q,true)+rayQueryGetIntersectionPrimitiveIndexEXT(q,true);
	return paint.colors[face];
}

bool occluded(vec3 start,vec3 direction,float reach,uint layers) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q,scene,gl_RayFlagsOpaqueEXT|gl_RayFlagsTerminateOnFirstHitEXT,
		layers,start,.005,direction,reach);
	while(rayQueryProceedEXT(q)) {}
	return rayQueryGetIntersectionTypeEXT(q,true)!=gl_RayQueryCommittedIntersectionNoneEXT;
}

bool blocked(vec3 start,int index,uint layers) {
	vec3 to_lamp=params.lights[3*index].xyz-start;
	float dist=length(to_lamp);
	// Stop outside the lamp shade. An opaque shade around a floor lamp
	// in the simplified geometry would block all of its indirect light.
	float stop=params.lights[3*index+1].a<0.?.29:.075;
	if(dist<stop+.02) return false;
	return occluded(start,to_lamp/dist,dist-stop,layers);
}

vec3 in_site(vec3 p) {
	vec4 world=vec4(p,1.);
	return vec3(dot(world,params.world_to_site[0]),dot(world,params.world_to_site[1]),dot(world,params.world_to_site[2]));
}

bool inside_site(vec3 local) {
	vec3 extent=params.room_max.xyz;
	if(any(lessThan(local,vec3(0.,-.08,0.))) || any(greaterThanEqual(local,extent+vec3(0.,.07,0.))))return false;
	ivec2 tile=ivec2(local.xz*2.);
	ivec2 size=ivec2(extent.xz*2.);
	int level=int((local.y+.08)/3.);
	int bit=tile.x+size.x*(tile.y+level*size.y);
	return (params.sheltered[bit>>5] & (1u<<uint(bit&31)))!=0u;
}

// Trace toward the sun only where that ray can reach an exterior wall
// below the ceiling. The actual jambs, mullions, blinds and room geometry
// determine visibility, independently of the camera or shadow-map budget.
vec3 sun_at(vec3 start,vec3 normal) {
	vec3 dir=params.sun.xyz;
	float falloff=dot(normal,dir);
	if(params.sunlight.r<=0. || falloff<=0. || (int(params.settings.x)&LIGHTING)==0) return vec3(0.);
	vec3 extent=params.room_max.xyz;
	if(params.room_max.w>.5) {
		// In a freeform building the window can be far inside the lot.
		// Trace the real roof and wall openings, including the floor above.
		if(occluded(start,dir,length(extent)+.5,ROOM))return vec3(0.);
		return params.sunlight.rgb*falloff;
	}
	if(any(lessThan(start,vec3(0.))) || any(greaterThan(start,extent))) return vec3(0.);
	vec2 edge=mix(start.xz,extent.xz-start.xz,greaterThanEqual(dir.xz,vec2(0.)));
	vec2 travel=edge/max(abs(dir.xz),vec2(.000001));
	float wall=min(travel.x,travel.y);
	if(start.y+wall*dir.y>=extent.y) return vec3(0.);
	if(occluded(start,dir,wall+.12,ROOM)) return vec3(0.);
	return params.sunlight.rgb*falloff;
}

float intensity(vec3 c) { return dot(c,vec3(.2126,.7152,.0722)); }

// Downlights and window spill use the spot's actual axis and cone. Lamps
// with shades radiate in all directions, indicated by a negative cone.
vec3 lamp_at(int index,vec3 p,vec3 n) {
	vec4 source=params.lights[index*3];
	vec3 d=source.xyz-p;
	float d2=dot(d,d);
	if(d2>=source.w*source.w) return vec3(0.);
	vec4 lamp=params.lights[index*3+1];
	vec4 aim=params.lights[index*3+2];
	vec3 dir=d*inversesqrt(max(.00001,d2));
	float cosine=dot(dir,aim.xyz);
	if(cosine<lamp.a) return vec3(0.);
	float cone=lamp.a<0.?0.:clamp((1.-cosine)/max(.0001,1.-lamp.a),0.,1.);
	float edge=d2/(source.w*source.w);
	float power=(1.-pow(cone,aim.y<.95?1.45:1.25))*(1.-edge*edge)*(1.-edge*edge);
	return lamp.rgb*(max(0.,dot(dir,n))*power/max(.36,pow(d2,aim.w)));
}


// Estimate radiance coming back from a secondary hit. A reflected ray can
// cross the dining room and finish outside the original tile's lamp list.
vec3 radiance(vec4 surface,vec3 p,vec3 outgoing,float distance_to_hit,uint layers) {
	if(int(surface.a)==BULB && params.settings.y>0.)
		return surface.rgb*(1.+.9*smoothstep(.03,.16,params.settings.z));
	// Approximate the lit hemisphere of the hit with a gently upward lobe.
	vec3 n=normalize(outgoing+vec3(0.,.62,0.));
	float best=0.;
	vec3 direct=vec3(0.);
	int source=-1;
	for(int j=0;j<3;j++) {
		uint mask=distance_to_hit>GLOSS_RANGE?0xffffffffu:lamps[j+(distance_to_hit>BOUNCE_RANGE?3:0)];
		for(uint bits=mask;bits!=0u;bits&=bits-1u) {
			int i=j*32+findLSB(bits);
			if(i>=int(params.settings.y)) break;
			vec3 candidate=lamp_at(i,p,n);
			float level=intensity(candidate);
			if(level>best) { best=level; direct=candidate; source=i; }
		}
	}
	vec3 origin=p+outgoing*BIAS;
	if(source>=0 && blocked(origin,source,layers)) direct=vec3(0.);
	direct+=sun_at(origin,n);
	return surface.rgb*(params.settings.z+.68*direct);
}

// A stable world-space sample picks up the floor's colour on adjacent
// walls and the underside of furniture. Avoid random grain on cel fills.
vec3 bounce(vec3 p,vec3 n,vec3 base) {
	vec3 direction=normalize(n-vec3(0.,.82*(1.-abs(n.y)),0.));
	vec3 start=p+n*BIAS;
	float dist;
	vec4 surface=trace(start,direction,BOUNCE_RANGE,ROOM,dist);
	// The fixtures already contribute direct illumination. A diffuse ray
	// hitting their proxy would project its rectangle on the receiver.
	if(surface.a<0. || int(surface.a)==BULB) return vec3(0.);
	float weight=(1.-smoothstep(.4,BOUNCE_RANGE,dist))/(1.+.6*dist*dist);
	vec3 light=radiance(surface,start+dist*direction,-direction,dist,ROOM);
	return .38*sqrt(clamp(base,vec3(0.),vec3(1.)))*light*weight;
}

// The pre-pass supplies roughness even for small details left out of the
// collision geometry. Use a short ray across glossy faces to read their ID.
int material(vec3 p,vec3 n,float rough) {
	float height=params.room_max.w>.5 ? mod(in_site(p).y+.08,3.)-.08 : p.y;
	if(height<.035 && n.y>.85) return rough<.61?FLOOR:0;
	if(rough>.46) return 0;
	float distance_to_hit;
	vec4 face=trace(p+.06*n,-n,.12,ROOM,distance_to_hit);
	// Never inherit the ID of a lamp or polished floor behind a wall.
	if(face.a>=float(STEEL) && face.a<=float(MIRROR)) return int(face.a);
	if(rough<.1 && abs(n.y)<.05 && params.settings.w>.5) return MIRROR;
	// A tagged matte wall is still matte where a glazed tile's grain
	// happens to be smooth. Reserve the fallback for omitted small parts.
	if(face.a<0. && rough<.33) return rough<.21?GLASS:STEEL;
	return 0;
}

// The hidden emitter is a pair of triangles over the source. Soften it
// into a spot inside that footprint, including the longer kitchen strips.
// Only pixels that actually reflect an emitter need this lookup.
float glow(vec3 hit) {
	for(int i=0;i<int(params.settings.y);i++) {
		vec3 p=params.lights[i*3].xyz;
		vec3 local=hit-p;
		if(abs(local.y-.014)>.003) continue;
		vec2 half_size=(int(params.settings.x)&HOME)!=0?vec2(.155):(p.y>2.4?vec2(.4,.105):vec2(.088));
		vec2 uv=local.xz/half_size;
		float d2=dot(uv,uv);
		if(d2<1.) return 1.-smoothstep(.04,1.,d2);
	}
	return 0.;
}

vec3 reflection(vec3 p,vec3 n,vec3 eye,float rough,int kind,vec3 base) {
	// Live glass has a full second camera. A second, slightly displaced
	// ray hit would ghost the reflected person and the moving door.
	if(kind==MIRROR && params.settings.w>.5) return base;
	vec3 direction=reflect(-eye,n);
	vec3 start=p+n*BIAS;
	float dist;
	float range=kind==MIRROR?16.:GLOSS_RANGE;
	vec4 hit=trace(start,direction,range,ALL_SURFACES,dist);
	if(hit.a<0.) return base;
	vec3 point=start+dist*direction;
	vec3 light=radiance(hit,point,-direction,dist,ALL_SURFACES);
	float glancing=pow(1.-clamp(dot(n,eye),0.,1.),4.);
	// A brushed finish loses distant detail faster than a polished rim.
	// Reduce contrast and colour bleed with the lobe width, without
	// jittering the rays or smearing the original grain and highlights.
	float spread=dist*rough*rough;
	float haze=smoothstep(.035,.58,spread);
	float amount=(.23+.24*glancing)*(1.-.66*haze);
	if(kind==STEEL) light=mix(light,vec3(intensity(light)),.58*haze);
	if(int(hit.a)==BULB)
		light=mix(vec3(.65,.57,.46)*params.settings.z,light,glow(point)/(1.+7.*spread));
	if(kind==FLOOR) amount=(.046+.13*glancing)*(1.-smoothstep(.43,.61,rough));
	if(kind==GLASS) amount=.1+.44*glancing;
	if(kind==MIRROR) amount=.88;
	return mix(base,light,amount*(1.-smoothstep(.72*range,range,dist)));
}

void main() {
	ivec2 pixel=ivec2(gl_GlobalInvocationID.xy);
	ivec2 size=imageSize(frame);
	bool valid=all(lessThan(pixel,size));
	float z=valid?texelFetch(depth,pixel,0).r:0.;
	vec2 uv=(vec2(pixel)+.5)/vec2(size);
	vec4 view=params.inv_proj*vec4(uv*2.-1.,z,1.);
	vec3 p=(params.camera_world*vec4(view.xyz/max(1e-7,view.w),1.)).xyz;
	int features=int(params.settings.x);
	valid=valid && z>0. && (params.room_max.w>.5 ? inside_site(in_site(p)) : p.y>-.08 && p.y<2.72);
	gather_lamps(p,valid,features);
	if(!valid) return;
	vec4 packed_nr=texelFetch(normal_roughness,pixel,0);
	float rough=min(packed_nr.w,1.-packed_nr.w)*(255./127.);
	vec3 n=normalize(mat3(params.camera_world)*(packed_nr.xyz*2.-1.));
	vec3 eye=normalize(params.camera_world[3].xyz-p);
	if(dot(n,eye)<0.) n=-n;
	// Stabilize flat architectural faces against normal-map noise. Keep
	// the original per-pixel normal for the raster material's highlights.
	vec3 axis=sign(n)*step(vec3(.96),abs(n));
	// Narrow glass cylinders have smoothly changing normals. Snapping
	// them to the wall axes makes reflections jump as the glass turns.
	if(rough>=.21 && dot(axis,axis)>0.) n=normalize(mix(n,axis,smoothstep(.96,.997,dot(axis,n))));
	vec4 base=imageLoad(frame,pixel);
	int kind=(features&REFLECTIONS)!=0?material(p,n,rough):0;
	vec3 result=base.rgb;
	vec3 sunlight=vec3(0.);
	if(kind!=MIRROR && kind!=BULB) {
		// A single ray cannot integrate a broad diffuse lobe. On curved
		// matte paint it projects every edge of a nearby counter onto skin.
		// Fade out over the last few roughness codes. Fully matte actors
		// already receive wrapped fixture light and ambient fill.
		// A single direction on vertical matte surfaces produces a sharp
		// duplicate of plates, bottles and chairs. Leave broad wall fill to
		// the room's diffuse lighting, even with reflections switched off.
		float diffuse=(1.-smoothstep(.92,.995,rough))*
			(1.-smoothstep(.46,.69,rough)*(1.-smoothstep(.20,.66,abs(n.y))));
		if((features&LIGHTING)!=0) {
			if(diffuse>.001) result+=diffuse*bounce(p,n,base.rgb);
			// Recover the material hue even where the indoor lamps are off.
			vec3 pigment=base.rgb*inversesqrt(max(.006,intensity(base.rgb)));
			sunlight=min(pigment,vec3(.8))*sun_at(p+n*.006,n);
		}
	}
	if(kind>0 && kind<=MIRROR) result=reflection(p,n,eye,rough,kind,result);
	// The ink pass has already drawn its near-black strokes. Avoid
	// replacing an outline with the reflection of a bright wall.
	float coverage=smoothstep(.009,.028,intensity(base.rgb));
	// Shadowed wood at the threshold is much darker than a glossy
	// highlight. Suppress ink separately so it can still receive sunlight.
	vec3 lit=mix(base.rgb,result,coverage)+sunlight*smoothstep(.0013,.004,intensity(base.rgb));
	imageStore(frame,pixel,vec4(lit,base.a));
}
"""
