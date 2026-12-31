shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, fog_disabled;
#include "res://scripts/outdoor_detail.gdshaderinc"
#include "res://scripts/street_shadows.gdshaderinc"
#include "res://scripts/street_radiance.gdshaderinc"
#include "res://scripts/street_transition.gdshaderinc"
#include "res://scripts/street_residences.gdshaderinc"
#include "res://scripts/forecourt_light.gdshaderinc"
#include "res://scripts/street_arbor.gdshaderinc"

// One material for the entire district. Red stores terrain overrides, green
// the surveyed street arms, blue arterials and alpha the active junctions.
uniform sampler2D zoning : filter_nearest, repeat_disable;
uniform sampler2D terrain : filter_linear, repeat_disable;
uniform bool ground = false;
// Full-scale cities have raised foundations and no horizon replacement
// trees. Keep the source canopies until their own block is unloaded.
uniform bool atlas_lighting = false;
uniform sampler2D atlas_levels : filter_nearest, repeat_enable;
uniform vec3 showroom = vec3(0.);
uniform vec4 pier_frame = vec4(0.); // shore point and outward unit vector
uniform vec3 clinic = vec3(0.); // reception x, z and enabled flag
uniform vec2 signal_phase=vec2(2.,0.);
instance uniform vec4 porch_light = vec4(0.); // pair centre and signed facade axis
instance uniform vec4 garage_light = vec4(0.); // lamp pair centre and half span
uniform float service_level = 0.;
uniform vec3 relay = vec3(0.); // pump island centre, enabled only for the forecourt batch
uniform vec3 horizon : source_color;
uniform vec3 sun;
uniform float day;
uniform float cloud;
uniform float visibility_km = 1.03;
// The district is translated and turned to face the home's front door indoors.
uniform mat4 to_street = mat4(1.0);
varying vec3 world;
varying vec3 saved_floor;
varying flat float tree_weight;

void vertex() {
	tree_weight=0.;
	// Match the horizon pass during the entire approach, including
	// reflections and the shadow camera. Only the shared arbor meshes
	// carry these UV coordinates and finish tags.
	if(district_sun && !atlas_lighting && UV.y>=2. && COLOR.a>.43 && COLOR.a<.48) {
		vec3 camera=(to_street * MAIN_CAM_INV_VIEW_MATRIX[3]).xyz;
		vec3 anchor=(to_street * MODEL_MATRIX[3]).xyz;
		tree_weight=tree_distance_mix(anchor.xz,camera.xz);
		if(tree_weight>=1.) {
			VERTEX=vec3(0.);
		} else if(UV.x< -0.5 && UV.x> -1.5 && COLOR.a<.45) {
			// At distance individual blades become subpixel. Let the
			// shaded inner lobe carry their mass, rather than exposing
			// the much smaller, darker core when leaf detail steps down.
			float reach=smoothstep(8.,42.,distance(camera,anchor));
			VERTEX*=mix(vec3(1.),vec3(1.42,1.27,1.42),reach);
			COLOR.rgb*=mix(1.,1.82,reach);
		}
	}
	world = (to_street * MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	saved_floor=vec3(INSTANCE_CUSTOM.xy+VERTEX.xz*vec2(INSTANCE_CUSTOM.z,.5),INSTANCE_CUSTOM.w);
	// These unoccupied facades use local metres for panes and standing seams.
	if(COLOR.a>232.5/255. && COLOR.a<242.5/255.)saved_floor=VERTEX;
	// A facade stays a single instanced volume. Work in local bays so
	// joints end at real corners and do not slide on a sloping street.
	bool tower=COLOR.a>228.5/255. && COLOR.a<231.5/255.;
	if((COLOR.a>217.5/255. && COLOR.a<222.5/255.) || tower){
		bool along=abs(NORMAL.z)>.5;
		float w=along ? length(MODEL_MATRIX[0].xyz) : length(MODEL_MATRIX[2].xyz);
		float h=length(MODEL_MATRIX[1].xyz);
		float bays=max(1.,floor(w/1.54+.5));
		float levels=max(1.,floor(h/(tower ? 2.65 : 3.05)+.5));
		if(tower) {
			vec3 middle=(to_street*MODEL_MATRIX[3]).xyz;
			vec3 face=normalize((to_street*MODEL_MATRIX*vec4(NORMAL,0.)).xyz);
			float axis=dot(middle.xz,vec2(face.z,-face.x));
			float u=VERTEX.x*NORMAL.z-VERTEX.z*NORMAL.x;
			saved_floor=vec3((u+.5)*bays,(VERTEX.y+.5)*levels,tower_address(axis,middle.y-h*.5));
		}else{
			saved_floor=vec3(((along ? VERTEX.x : VERTEX.z)+.5)*bays,(VERTEX.y+.5)*levels,
				dot(MODEL_MATRIX[3].xz,vec2(.071,.31)));
		}
	}else if(COLOR.a>206.5/255. && COLOR.a<208.5/255.){
		// Local metres in the public stair. Both faces share the same
		// landing heights even on translated or quarter-turned lots.
		saved_floor=vec3(VERTEX.x*NORMAL.z*length(MODEL_MATRIX[0].xyz),
			(VERTEX.y+.5)*length(MODEL_MATRIX[1].xyz),abs(NORMAL.z));
	}else if(COLOR.a>222.5/255. && COLOR.a<223.5/255.){
		// Four brushed doors per full row, with an exact partial row
		// for the last flats. The recess follows the street rotation.
		float doors=round(length(MODEL_MATRIX[0].xyz)/.245);
		saved_floor=vec3((.5+VERTEX.x*NORMAL.z)*doors,VERTEX.y,abs(NORMAL.z));
	}else if(COLOR.a>224.5/255. && COLOR.a<228.5/255.){
		// The case faces either local Z direction. Keep the print upright
		// on both sides of a street and on quarter-turned blocks.
		saved_floor=vec3(.5+VERTEX.x*NORMAL.z,.5-VERTEX.y,abs(NORMAL.z));
	}else if(COLOR.a>242.5/255. && COLOR.a<250.5/255.){
		// Use each face's own right-hand axis. Both sides of a blade
		// read correctly, including on quarter-turned parcels.
		float w=length(MODEL_MATRIX[0].xyz),d=length(MODEL_MATRIX[2].xyz);
		saved_floor=vec3(.5+VERTEX.x*NORMAL.z-VERTEX.z*NORMAL.x,.5-VERTEX.y,
			w>d ? abs(NORMAL.z) : abs(NORMAL.x));
	}else if(COLOR.a>250.5/255. && COLOR.a<254.5/255.){
		// Local metres, measured from the bottom of the return wall.
		// Rotation and elevation of the street never move a landing light.
		saved_floor=vec3(VERTEX.x,(VERTEX.y+.5)*length(MODEL_MATRIX[1].xyz),
			VERTEX.z*length(MODEL_MATRIX[2].xyz));
	}
}

// A single batch per visible home. Match the room's board pitches, joint
// offsets and slate courses using the shared district pages, even when a
// large lot is compressed to fit or the front door faces the opposite way.
vec3 floor_tint(vec2 p,int motif,vec3 base){
	vec2 size=vec2(.5);
	vec2 delta=fwidth(p);
	if(motif==1 || motif==2){
		size=vec2(1./.81,motif==1?.125:1./6.);
		p.x+=floor(p.y/size.y)*(.381966*size.x);
	}else if(motif==4){
		size=vec2(1.,.125);
		p.x+=floor(p.y*8.)*.38196;
	}else if(motif==5){
		size=vec2(.375,.125);
		p.y+=abs(mod(p.x,.75)-.375);
	}else if(motif==6){
		if(mod(dot(floor(p*2.),vec2(1.)),2.)>.5)p=p.yx;
		size=vec2(.5,.125);
	}else if(motif==7){
		p=vec2(p.x+p.y,p.y-p.x)*.707107;
		size=vec2(1./3.);
		base=mix(base,vec3(.97,.92,.81),mod(dot(floor(p*3.),vec2(1.)),2.));
	}
	vec2 uv=p/size;
	float seed=fract(dot(floor(uv),vec2(.4341,.6763)));
	vec2 edge=abs(fract(uv+.5)-.5)*size;
	float aa=clamp((edge.x<edge.y?delta.x:delta.y)*.52,.00018,.035);
	float cut=(motif==3 || motif==7 || motif==0)?.002:.0012;
	float joint=min(edge.x,edge.y);
	float shadow=1.-smoothstep(cut-aa,cut+aa,joint);
	float lip=1.-smoothstep(cut,cut*3.,joint);
	return base*(.96+.08*fract(seed*13.59))*(1.+(.125*lip-.53*shadow)*min(1.,1.67*cut/aa));
}

float stripe(float d) {
	float aa = max(.003, fwidth(d) * .65);
	return 1. - smoothstep(-aa, aa, d);
}

vec3 road(float across,float along,float curb_along,vec2 block,bool crossing,bool arterial,bool bend,float half_width) {
	float d=across-half_width;
	vec3 paving=vec3(.86,.80,.69);
	vec2 slab=abs(mod(block+1.,2.)-1.);
	float joint=min(slab.x,slab.y);
	float lip=stripe(joint-.021)-stripe(joint-.009);
	paving*=1.+.11*lip-.36*stripe(joint-.01);
	paving=mix(paving,vec3(.98,.92,.81),stripe(abs(d-.08)-.08));
	vec3 asphalt=vec3(.295,.330,.37)*(.94+.06*abs(sin(1.62*across)));
	asphalt*=1.-.37*smoothstep(half_width-.23,half_width,across);
	float zebra=crossing ? stripe(abs(along-5.)-.82)*stripe(abs(fract(across/.8)-.5)-.26)*stripe(across-3.45) : 0.;
	float dash=stripe(across-.065)*stripe(abs(mod(along,4.)-2.)-1.4);
	float marking=(arterial ? stripe(abs(across-.135)-.049) : dash)*smoothstep(crossing ? 6.35 : 1.8,crossing ? 6.7 : 3.35,along);
	// Two 6.2 m parallel stalls per block face. Their centres are 12 m
	// from either end, regardless of junction markings or road direction.
	// The end caps and short returns leave a break for pulling in.
	float end_gap=abs(curb_along-12.)-3.1;
	float depth=abs(d+1.2)-1.12;
	float caps=stripe(max(abs(end_gap)-.059,depth));
	float returns=stripe(max(abs(depth)-.052,abs(end_gap+.34)-.39));
	float bays=bend ? stripe(abs(d+.34)-.063) : max(caps,returns);
	asphalt=mix(asphalt,vec3(.96,.91,.81),.86*max(zebra,bays));
	asphalt=mix(asphalt,vec3(.98,.74,.34),marking);
	return mix(asphalt,paving,stripe(-d));
}

// No square water tiles or isolated ponds. All parks and river banks are
// sampled from the same district field as the walking and navigation maps.
vec3 land(vec2 coord,float feature,float dist,inout int kind) {
	float green=smoothstep(.1,.34,feature);
	vec3 lawn=mix(vec3(.49,.55,.45),vec3(.32,.54,.28),green);
	vec2 p=coord;
	float swell=sin(dot(p,vec2(.71,.39))+TIME*.67)+sin(dot(p,vec2(.16,-.28))-TIME*.27);
	float wave=sin(p.y*2.1+TIME*1.22+swell+1.8*sin(p.x*.9+TIME*.3));
	float chop=sin(p.y*7.3+TIME*2.7+swell*.53+1.25*sin(p.x*2.7-TIME*.5));
	float edge=feature+.013*wave+.009*sin(p.x*4.7+p.y*2.1);
	float water=smoothstep(.678,.714,edge);
	vec3 basin=mix(vec3(.22,.59,.64),vec3(.09,.36,.51),smoothstep(.71,1.,feature));
	basin+=vec3(.32,.38,.34)*smoothstep(1.53,1.99,wave+chop)*smoothstep(-.7,1.1,swell);
	basin=mix(basin,horizon,.14+.06*wave+.05*swell);
	// Wet sand, dark shallows and a glint at the moving waterline.
	lawn=mix(lawn,vec3(.77,.69,.50),smoothstep(.46,.56,edge));
	lawn*=1.-.32*smoothstep(.58,.695,edge);
	basin+=vec3(.18,.24,.21)*(1.-smoothstep(.707,.745,edge))*smoothstep(-.6,1.2,swell);
	if(dist>6.35 && feature>.56)kind=water>.5?10:7;
	return mix(lawn,basin,water);
}

uniform sampler2D kerb_lamps : filter_linear, repeat_disable;
uniform vec2 kerb_origin;
// Trace the wet film back to the height of the actual opal heads. The
// same field supplies diffuse light and the reflected streak, even on
// a diagonal street. Rough surfaces spread it along the viewing ray.
float wet_lamp(vec2 at,vec3 ray,float rough){
	vec2 uv=(at-kerb_origin)/800.;
	vec2 slope=ray.xz/(max(.048,ray.y)*800.);
	float spot=textureLod(kerb_lamps,uv+slope*5.055,0.).a;
	float light=spot*spot*(.27+.85*smoothstep(.83,.995,spot));
	if(detail_level>0){
		float spread=.37+.75*rough;
		float a=textureLod(kerb_lamps,uv+slope*(5.055-spread),0.).a;
		float b=textureLod(kerb_lamps,uv+slope*(5.055+spread),0.).a;
		light=.59*light+.29*(a*a*a+b*b*b);
	}
	return light*smoothstep(.043,.112,ray.y);
}
#include "res://scripts/city_surface.gdshaderinc"

void fragment() {
	float local_y=world.y-service_level;
	if(tree_weight>0. && tree_sample(FRAGCOORD.xy)<tree_weight) discard;
	vec2 block=mod(world.xz,40.);
	vec2 local=abs(mod(world.xz+20.,40.)-20.);
	vec3 base=COLOR.rgb;
	vec3 n=normalize((to_street * INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz);
	int skin=ground ? 0 : int(round(COLOR.a*255.));
	bool blade=skin>=243 && skin<=250;
	bool equipment=(skin>=209 && skin<=213) || skin==217 || skin==232 || blade;
	bool sash=skin==233 || skin==234 || skin==241 || skin==242;
	bool city_pane=((skin>=218 && skin<=222) || (skin>=229 && skin<=231)) && abs(n.y)<.5;
	bool exhibit=skin>=225 && skin<=228 && saved_floor.z>.5;
	bool lantern=(skin==207 || skin==208) && saved_floor.z>.5;
	bool house_pane=skin==214 || skin==215 || sash || city_pane || exhibit || lantern;
	int kind=house_pane ? -2 : equipment ? (skin==210 ? 9 : -2) : finish_id(COLOR.a);
	if(skin==236)kind=6; // sawn sandstone
	if(skin==237)kind=9; // folded zinc
	if(skin==223)kind=9; // brushed post box
	bool stair=skin>=251 && skin<=254;
	if(stair)kind=skin==252 ? 9 : skin==253 ? 4 : 1;
	bool frontage_lamp=false;
	float curb=24.;
	float path_light=0.;
	float shop_glint=0.;
	vec3 inlet=vec3(0.);
	vec3 eye=(to_street * INV_VIEW_MATRIX * vec4(-VERTEX,0.)).xyz;
	if(ground && atlas_ground){
		base=atlas_surface(world.xz,(to_street * INV_VIEW_MATRIX[3]).xz,eye,kind,curb,path_light,shop_glint,inlet);
	} else if(ground){
		ivec2 grid=textureSize(zoning,0);
		ivec2 cell=clamp(ivec2(floor(world.xz/40.)),ivec2(0),grid-1);
		vec2 p=world.xz-vec2(cell)*40.;
		ivec4 g=ivec4(texelFetch(zoning,cell,0)*255.+.5);
		int sides=g.g, major=g.b;
		float h=min((sides&1)!=0 ? abs(p.y) : 88.,(sides&4)!=0 ? abs(40.-p.y) : 88.);
		float v=min((sides&8)!=0 ? abs(p.x) : 88.,(sides&2)!=0 ? abs(40.-p.x) : 88.);
		bool horizontal=h<v;
		float across=min(h,v);
		float along=horizontal ? local.x : local.y;
		int side=horizontal ? (p.y<20. ? 1 : 4) : (p.x<20. ? 8 : 2);
		int end=p.x<20. ? (p.y<20. ? 1 : 8) : (p.y<20. ? 2 : 4);
		bool crossing=(g.a&(end<<4))!=0;
		frontage_lamp=(sides&(p.y<20. ? 1 : 4))!=0;
		bool bend=(sides&48)!=0;
		if(bend){
			vec2 b=vec2(p.x,(sides&16)!=0 ? p.y : 40.-p.y);
			float perp=abs(b.x-b.y)*.707107;
			if(perp<across){
				across=perp;
				along=28.28427-abs(dot(b,vec2(.707107))-28.28427);
				side=48;
			}
		}
		if((g.a&end)!=0)across=min(across,length(min(p,vec2(40.)-p))-1.1);
		else along+=8.;
		curb=across;
		int zone=g.r&7;
		if(max(local.x,local.y)<4.8 && (g.a&end)!=0){
			ivec2 node=ivec2(floor(world.xz/40.+.5));
			if(all(greaterThanEqual(node,ivec2(0))) && all(lessThan(node,grid))){
				int turn=(int(texelFetch(zoning,node,0).r*255.+.5)>>3)&15;
				if(turn!=0){
					vec2 center=vec2(node)*40.+vec2((turn&2)!=0 ? 4.8 : -4.8,(turn&4)!=0 ? 4.8 : -4.8);
					across=min(abs(distance(world.xz,center)-4.8),max(2.5,length(local)-1.1));
					curb=across;
					along=4.;
				}
			}
		}
		float feature=texture(terrain,world.xz/(vec2(grid)*40.)).r;
		// The dry mask is baked into terrain with a continuous bank.
		// Leave a narrow planted verge where an embankment meets a road.
		feature=mix(min(feature,.36),feature,smoothstep(6.31,6.94,across));
		float half_width=(major&128)!=0 ? 5.2 : 4.;
		kind=across<half_width ? 2 : across<6.35 ? 1 : 0;
		vec3 soil=land(world.xz,feature,across,kind);
		vec2 outside=max(-world.xz,world.xz-vec2(grid)*40.);
		float edge=max(outside.x,outside.y);
		if(edge>0.){
			// Do not extend roads and park paths out across the sea.
			across=max(across,edge);
			curb=across;
			frontage_lamp=false;
			float tide=smoothstep(5.85,6.62,edge);
			soil=land(world.xz,mix(.53,1.,tide),across,kind);
		} else if(zone==4){
			float path=min(abs(p.x-20.),abs(p.y-20.));
			soil=mix(vec3(.82,.76,.65),soil,smoothstep(1.07,1.2,path));
			if(across>6.35 && path<=1.13)kind=1;
		}
		float blend=smoothstep(6.18,6.49,across);
		base=mix(road(across,along,horizontal ? local.x : local.y,p,crossing,(major&side)!=0,bend || zone==3,half_width),soil,blend);
		if(edge<=0. && kind<=2){
			vec3 shoreline=base;
			vec2 curb_uv=vec2(across-half_width,horizontal ? world.x : world.z);
			neighborhood_ground(base,world.xz,curb_uv,local,kind);
			if(kind==0)base=mix(base,shoreline,smoothstep(.37,.46,feature));
		}
	} else if (COLOR.a < .59 || COLOR.a > .61) {
		// The normal procedural home meshes already carry sRGB vertex colors.
		base=mix(base*12.92,1.055*pow(max(base,vec3(0.)),vec3(1./2.4))-.055,step(vec3(.0031308),base));
	}
	float grain=.5;
	float roughness=kind==2?.83:.76;
	if(equipment && skin!=210 && detail_level>0 && length(eye)<32.){
		bool top=abs(n.y)>.71;
		vec3 u=(!top && abs(n.x)>abs(n.z)) ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
		vec3 v=top ? vec3(0.,0.,1.) : vec3(0.,-1.,0.);
		vec2 coord=vec2(dot(world,u),dot(world,v));
		vec4 field=texture(outdoor_maps,vec3(coord*1.75,1.));
		grain=field.b;
		float fade=1.-smoothstep(8.,31.,length(eye));
		base*=1.+(grain-.5)*fade*(skin==211?.45:skin==212?.04:.17);
		if(detail_level>1 && skin!=212){
			vec3 slope=u*(field.r-.5)+v*(field.g-.5);
			n=normalize(n+fade*(skin==211?.18:.042)*(slope-dot(n,slope)*n));
		}
	}
	bool leaf_blade=(kind==13 && UV.y>=2.) || skin==216;
	if(kind==14 && UV.y>=3.){
		arbor_bark(UV,length(eye),base,n);
	}else if(leaf_blade){
		roughness=.87;
	}else if(relay.z>.5 && kind==4 && abs(world.z-relay.y-14.)<.5 && abs(world.x-relay.x)<2.71){
		// The grain follows the cut of the wood. On the counter face the
		// battens are upright, with separate end grain at the top.
		vec3 stained=base;
		vec3 timber_n=n;
		bool upright=local_y<1.04;
		vec3 point=upright ? vec3(local_y,-world.x,world.z) : world;
		if(upright)timber_n=vec3(n.y,-n.x,n.z);
		street_finish(4,point,eye,stained,timber_n,roughness);
		if(upright)timber_n=vec3(-timber_n.y,timber_n.x,timber_n.z);
		n=normalize(mix(n,timber_n,.34));
		base=mix(base,stained,.42);
	}else if(skin==238 || skin==205){
		// Thin paint softens the underlying horizontal timber grain.
		vec3 painted=base;
		vec3 plank=n;
		street_finish(4,world,eye,painted,plank,roughness);
		base=mix(base,painted,.49);
		n=normalize(mix(n,plank,.71));
		if(abs(n.y)<.43 && length(eye)<26.){
			float span=abs(n.x)>abs(n.z)?world.z:world.x;
			float fade=1.-smoothstep(13.,26.,length(eye));
			float strip=floor(world.y/.212);
			float pick=fract(sin(strip*.339+floor(span/3.75)*8.91)*153.87);
			float wash=sin(span*2.68+strip*.41)+.48*sin(span*7.42+strip*1.2);
			float paint_grain=sin(182.*world.y+2.4*wash);
			base*=1.+fade*(.081*(pick-.5)+.026*wash+.023*paint_grain);
			roughness=clamp(roughness+fade*(.073*wash+.054*paint_grain),.48,.97);
			n=normalize(n+vec3(0.,fade*.073*paint_grain,0.));
		}
	}else if(!ground && COLOR.a>.74 && COLOR.a<.75 && n.y>.9){
		int motif=int(round(saved_floor.z));
		kind=(motif==1 || motif==2 || (motif>=4 && motif<=6))?4:5;
		base=floor_tint(saved_floor.xy,motif,base);
		street_finish(kind,vec3(saved_floor.x,0.,saved_floor.y),eye,base,n,roughness);
	}else{
		street_finish(kind,world,eye,base,n,roughness);
	}
	if(relay.z>.5 && kind==2 && n.y>.8 && local_y<.017){
		vec2 q=world.xz-relay.xy;
		// Overlapping tire runs polish the lane. The aggregate and
		// roughness maps continue uninterrupted across painted boundaries.
		float run=abs(abs(abs(q.x)-3.7)-.845-.12*sin(q.y*.39));
		float wear=(1.-smoothstep(.03,.34,run))*(1.-smoothstep(3.55,5.,abs(q.y-.37)));
		base*=1.-.102*wear;
		roughness-=.17*wear;
		if(detail_level>0){
			vec2 uv=world.xz*mat2(vec2(.048,.076),vec2(-.076,.048));
			float patch=texture(outdoor_maps,vec3(uv,2.)).b-.52;
			base*=1.+.29*patch;
			roughness=clamp(roughness+.87*patch,.31,.98);
		}
	}
	if(relay.z>.5 && kind==1 && local_y<.49){
		vec2 q=world.xz-relay.xy;
		float joint=abs(mod(q.y+1.04,2.08)-1.04);
		if(abs(q.x)>13.07)joint=abs(mod(world.z+1.,2.)-1.);
		else if(abs(q.x)>10.5)joint=min(abs(q.y-.37),abs(q.y+1.61));
		float aa=max(.002,.56*fwidth(q.y));
		base*=1.-.39*(1.-smoothstep(.004-aa,.004+aa,joint))*min(1.,.008/aa);
	}
	if(inlet.z>0.){
		n=normalize(n+vec3(inlet.x,0.,inlet.y));
		roughness=mix(roughness,.43,inlet.z);
	}
	if(skin>=235 && skin<=238)residence_finish(skin,world,saved_floor,length(eye),base,n);
	vec3 probe_pos=world;
	if(atlas_lighting)probe_pos.y=ground ? 0. : world.y-textureLod(atlas_levels,world.xz/400.,0.).r;
	vec3 sky=street_ambient(probe_pos,n,length(eye),sun,day,cloud,sun_power);
	vec3 tint=mix(vec3(1.,.58,.32),vec3(1.07,.935,.781),smoothstep(.0,.42,sun.y));
	vec3 direct=base*tint*(.68*sun_power*max(0.,dot(sun,n)));
	if(inlet.z>0.){
		float shine=max(0.,dot(reflect(-normalize(eye),n),sun));
		direct+=.26*inlet.z*tint*sun_power*pow(shine,39.);
	}
	if(leaf_blade){
		arbor_light(UV,world,n,sun,sun_power,length(eye),base,sky,direct);
	}else if(kind==13){
		// Thin foliage transmits golden green light as the sun passes
		// behind the canopy. Shade the crown's lobes in world space.
		float facing=dot(n,sun);
		float scatter=pow(max(0.,dot(-normalize(eye),sun)),3.);
		if(detail_level>0 && length(eye)<54.){
			vec3 p=world*vec3(1.44,1.91,1.47);
			vec2 coord=leaf_plane(p,n);
			float patch=texture(outdoor_maps,vec3(coord*.42,0.),1.65).b;
			float fleck=smoothstep(.34,.53,patch);
			float amount=1.-smoothstep(26.,54.,length(eye));
			sky*=1.+(fleck-.46)*amount*.46;
			direct*=1.+(fleck-.46)*amount*.78;
		}
		direct+=base*vec3(1.,.91,.21)*(.16+.87*scatter)*max(0.,-facing)*sun_power;
	}
	// The standalone garden editor has its own camera and no street light.
	if(!district_sun){
		sky+=tint*(.55*max(0.,dot(sun,n))*day*(1.-cloud));
		direct=vec3(0.);
	}
	vec3 offset=vec3(local.x-20.,world.y-1.3,local.y-4.);
	float pool=max(0.,1.-dot(offset,offset)*.025);
	float shade=0.;
	if(ground && frontage_lamp && projected_count>0 && pool>0.) {
		float source=world.z-block.y+(block.y<20. ? 3.4 : 36.6);
		for(int i=0;i<projected_count;i++) {
			vec4 shape=projected_width[i];
			if(abs(source-shape.z)<.05)shade=max(shade,projected_shade(world.xz,projected_axis[i],shape));
		}
	}
	// Only the original 40 m block has lamps at these grid coordinates.
	if(!atlas_lighting && (!ground || frontage_lamp))sky+=vec3(.94,.64,.32)*pool*pool*(1.-day)*(1.-shade);
	if(atlas_ground && day<.88 && (kind==1 || kind==2) && curb<10.){
		float reach=1.-smoothstep(180.,261.,length(eye.xz));
		float kerb=textureLod(kerb_lamps,(world.xz-kerb_origin)/800.,0.).a;
		sky+=vec3(1.06,.83,.55)*kerb*reach*(1.-smoothstep(.08,.88,day))*(1.-smoothstep(9.2,10.,curb));
	}
	if(porch_light.w!=0. && day<.85){
		vec3 spot=world-porch_light.xyz;
		float span=.76;
		if(garage_light.w>0. && distance(world,garage_light.xyz)<4.){
			spot=world-garage_light.xyz;
			span=garage_light.w;
		}
		if(abs(porch_light.w)>1.5)spot.xz=spot.zx;
		spot.z*=sign(porch_light.w);
		// A pair of warm pools below the covered entry, clipped at the
		// outside face of the wall and at the underside of the canopy.
		float face=smoothstep(-.22,-.10,spot.z)*(1.-smoothstep(.32,.40,spot.y));
		vec2 offset=vec2(abs(spot.x)-span,spot.z);
		float cone=1.-smoothstep(.08,max(.5,1.08-.33*spot.y),length(offset));
		float power=face*cone*(1.-smoothstep(.04,.85,day))/(1.+1.1*spot.y*spot.y);
		sky+=vec3(1.14,.69,.31)*power;
	}
	if(showroom.z>.5){
		// Two rows of canopy strips, one per bay. Keep this on the
		// dealership batch so it costs no extra lights or shadow passes.
		vec2 yard=world.xz-showroom.xy;
		float row=abs(yard.x);
		float dz=abs(mod(yard.y-9.32+2.04,4.08)-2.04);
		float dx=max(0.,abs(row-7.42)-1.78);
		float bay=1.-smoothstep(.35,3.15,length(vec2(dx,dz*1.32)));
		float edge=1.-smoothstep(.3,2.84,abs(row-4.79));
		float inside=smoothstep(6.0,7.5,yard.y)*(1.-smoothstep(31.65,33.2,yard.y));
		float entry=(1.-smoothstep(4.8,7.4,row))*(1.-smoothstep(.18,3.4,abs(yard.y-6.97)));
		sky+=vec3(.78,.71,.56)*((bay+.52*edge)*inside+.65*entry)*(1.-.89*day)*(1.-smoothstep(3.1,3.26,local_y));
	}
	// The pier can face either bank. Follow the actual rail lanterns at
	// 9, 20.5 and 32 m and the two sconces flanking the tackle window.
	if(pier_frame.z!=0. || pier_frame.w!=0.){
		vec2 delta=world.xz-pier_frame.xy;
		vec2 q=vec2(dot(delta,vec2(pier_frame.w,-pier_frame.z)),dot(delta,pier_frame.zw));
		float lamp_y=clamp(round((q.y-9.)/11.5),0.,2.)*11.5+9.;
		vec3 rail=vec3(abs(q.x)-3.,q.y-lamp_y,local_y-1.91);
		vec3 counter=vec3(abs(q.x+4.6)-2.02,q.y-1.676,local_y-2.12);
		float deck=1.-smoothstep(.4,5.1,length(rail));
		float window=1.-smoothstep(.38,3.7,length(counter));
		sky+=vec3(.92,.66,.39)*(deck*.61+window*.86)*(1.-.94*day);
	}
	// The clinic keeps its four ceiling runs and task light over reception.
	if(clinic.z>.5 && local_y<3.48){
		vec2 q=world.xz-clinic.xy;
		float wall=1.-smoothstep(11.1,11.37,abs(q.x));
		wall*=1.-smoothstep(5.52,5.86,abs(q.y-3.05));
		float dx=min(abs(abs(q.x)-3.35),abs(abs(q.x)-8.23));
		float row=1.-smoothstep(.1,3.9,dx);
		float desk=1.-smoothstep(1.,4.3,length(q-vec2(0.,.75)));
		float fill=.61+.18*row+.19*desk+.042*n.y;
		vec3 light=vec3(1.,.98,.93)*fill;
		if(local_y>3.35 && dx<.21)light=vec3(1.22,1.31,1.5);
		sky=mix(sky,max(sky,light),wall);
		direct*=1.-wall;
		sky+=vec3(.65,.56,.41)*(1.-smoothstep(.3,2.4,length(q-vec2(0.,-3.5))))*(1.-day);
	}
	// Local luminaire footprints follow the real ceiling runs. Keep this
	// out of the district-wide ground pass and the other building batches.
	vec3 glow=vec3(0.);
	if(relay.z>.5)station_light(world.xz-relay.xy,local_y,n,day,sky,direct,glow);
	vec3 lit=base*sky+glow+vec3(1.,.735,.415)*path_light;
	if(stair) {
		// Light the walking surface more than the riser and the underside.
		float bounce=.44+.31*n.y;
		float shade=1.-smoothstep(.39,1.,abs(saved_floor.x)*2.);
		if(skin==251)bounce*=.83+.17*shade;
		if(skin==254){
			vec2 q=vec2(saved_floor.z,mod(saved_floor.y+.72,2.65)-1.325);
			vec2 d=abs(q)-vec2(.46,.066);
			float aa=clamp(fwidth(q.y)+.3*fwidth(q.x),.002,.06);
			float edge=max(d.x,d.y);
			float rail=1.-smoothstep(.012,.012+aa,abs(q.y+.57));
			vec2 seam=abs(fract(saved_floor.zy*vec2(2.,4.))-.5);
			float grout=smoothstep(.488-aa,.493+aa,max(seam.x,seam.y));
			float pool_light=1.-smoothstep(.0,1.7,length(vec2(max(d.x,0.),q.y*.79)));
			base*=mix(vec3(.21,.41,.46),vec3(1.),smoothstep(-.61,-.58,q.y));
			base*=1.-.23*grout-.48*rail;
			bounce=.27+.57*pool_light;
			base*=.22+.78*smoothstep(.046,.046+aa,edge);
			lit=base*sky*.52+vec3(1.38,1.09,.76)*(1.-smoothstep(-aa,aa,edge));
		}
		lit+=base*vec3(1.,.798,.554)*bounce*(1.-day*.47);
	}
	if(skin==240){
		// The window's warmth fades across the wood stops and stone sill.
		vec2 edge=max(abs(saved_floor.xy)-vec2(.57,.705),vec2(0.));
		float spill=(1.-smoothstep(.13,.8,day))*(1.-smoothstep(.0,.285,length(edge)));
		lit+=vec3(.43,.234,.092)*spill*(1.-smoothstep(.05,.261,saved_floor.z));
	}
	float water_coat=0.;
	bool residual=atlas_ground && kind==2 && curb<5.97 && standing_water>.001;
	if((rain_amount>.001 || residual) && (ground || relay.z>.5) && (kind==1 || kind==2) && n.y>.8 && length(eye)<54.){
		float reach=1.-smoothstep(34.,54.,length(eye));
		float wet=rain_amount*reach;
		float puddle=0.;
		if(residual){
			vec2 station=world.xz;
			float bowl=.36*sin(dot(station,vec2(.97,1.63)))+.24*sin(dot(station,vec2(-2.21,.68)))
				+.12*sin(dot(station,vec2(3.39,2.84)))+.035*sin(dot(station,vec2(12.96,-10.7)));
			// Water collects along the gutter and in the wheel tracks.
			float well=bowl+.25*smoothstep(4.3,5.7,curb)+.095*cos(3.56*curb);
			float level=.84-.43*sqrt(standing_water);
			puddle=smoothstep(level-.028,level+.04,well)*smoothstep(.0,.16,standing_water)*reach;
			wet=max(wet,puddle);
		}
		vec2 q=world.xz-relay.xy;
		if(relay.z>.5){
			// The market stays dry. Water only reaches a little way
			// under the canopy, with a broken edge on the rough asphalt.
			float apron=max(abs(q.x)-9.8,abs(q.y-.37)-4.55);
			wet*=smoothstep(-2.,.35,apron+.6*(.8-roughness));
			wet*=smoothstep(.0,.37,box_gap(q-vec2(0.,14.8),vec2(6.51,5.58)));
		}
		if(wet>.001){
			vec3 v=normalize(eye);
			if(atlas_ground && detail_level>0){
				// Water catches in shallow depressions. Keep the breakup
				// in world space so it stays put when the player turns.
				vec3 patch=texture(outdoor_maps,vec3(world.xz*.23,2.)).rgb;
				roughness=clamp(roughness+.86*(patch.b-.55),.27,.98);
				n.xz+=(patch.rg-.5)*.14;
			}
			roughness=mix(roughness,.137,puddle);
			float slick=wet*clamp(1.78-roughness*1.3,.22,1.);
			water_coat=slick;
			vec3 film=normalize(mix(vec3(0.,1.,0.),n,(.4-.29*slick)*(1.-.92*puddle)));
			vec3 ray=reflect(-v,film);
			float edge=pow(1.-clamp(dot(v,film),0.,1.),3.);
			float blur=mix(.38,.025,slick);
			vec3 env=pavement_environment(probe_pos,ray,horizon*(.37+.6*day),day,blur);
			if(relay.z>.5)env=station_reflection(q,local_y,ray,blur,day,env);
			lit=mix(lit*(1.-.41*wet),env,slick*(.135+.085*puddle+.74*edge));
			if(atlas_ground && day<.88){
				float streak=curb<10. ? wet_lamp(world.xz,ray,roughness) : 0.;
				float lamps=streak*(1.-smoothstep(.08,.88,day));
				lit+=vec3(1.,.76,.45)*(1.48*lamps+shop_glint)*slick*(.33+.88*edge);
			}
			direct*=1.-.36*wet;
			direct+=tint*sun_power*pow(max(0.,dot(ray,sun)),mix(29.,145.,slick))*slick;
		}
	}
	if (!ground && skin==224) {
		// Only the canal surface uses this tint. Shade under the coping and
		// break up reflected sky and lamps with two crossing ripple trains.
		float wave = sin(world.z*5.3+TIME*1.41+1.6*sin(world.x*2.3-TIME*.72));
		float ripple = sin(world.z*14.-TIME*2.7+2.2*sin(world.x*3.7+TIME*.43));
		float crest = smoothstep(1.35,1.92,wave+ripple);
		float bank = smoothstep(12.9,15.1,local.x)*smoothstep(6.8,9.3,local.y);
		float reflection = smoothstep(.76,1.,cos((block.y-6.92)*.72+wave*.23))*(1.-bank);
		lit = mix(lit,horizon,(.11+.055*wave+.04*ripple+.27*crest)*(.46+.54*day));
		lit *= .63+.37*bank;
		lit += vec3(1.,.79,.36)*reflection*(.11+.72*crest)*(1.-day);
	}
	if(!ground && COLOR.a>.55 && COLOR.a<.8){
		// Indoor pieces use warm, indirect fixture light at dusk. No per-room lights.
		lit=base*mix(vec3(.89,.66,.43),vec3(.72,.72,.73),day)*(.91+.085*n.y+.055*n.x);
		direct=vec3(0.);
	}
	if(!ground && (kind==10 || kind==12)){
		lit=basin_water(UV,kind==12,normalize(eye),n)*sky;
	} else if(!ground && kind==11){
		float ripple=.5+.5*sin(UV.y*54.-TIME*13.+sin(UV.y*23.));
		lit=mix(vec3(.43,.8,.87),vec3(.91,.98,1.),ripple*.65+abs(n.x)*.35)*sky;
	} else if(!ground && COLOR.a<.018){
		lit=mix(lit,vec3(1.,.78,.45),1.-smoothstep(.24,.99,day));
		direct*=smoothstep(.24,.99,day);
	}
	// The pump's coated steel, brushed trim, glass and grip rubber share
	// one draw batch. Only the polished finishes carry sky reflections.
	if (!ground && (equipment || house_pane || kind==9 || kind==5 || kind==4)) {
		vec3 view_dir=normalize(eye);
		float grazing=pow(1.-clamp(dot(view_dir,n),0.,1.),4.);
		vec3 reflected=reflect(-view_dir,n);
		bool brushed=skin==210 || kind==9;
		bool screen=skin==212 || house_pane;
		bool soft=skin==211;
		float smoothness=screen?.95:brushed?.69:skin==209?.81:skin==213?.48:soft?.12:kind==4?.25:.43;
		float coat=screen?.065:brushed?.34:skin==209?.078:soft?.009:kind==4?.016:.046;
		float band=smoothstep(-.12,.15,reflected.y);
		vec3 reflection=mix(vec3(.17,.155,.127),mix(horizon,vec3(.69,.83,.99),.32),band);
		reflection+=vec3(.25,.25,.23)*smoothstep(.7,.95,reflected.y);
		float gloss=clamp(smoothness+(grain-.5)*.25,.02,.98);
		float alignment=max(0.,dot(reflected,sun));
		float spec=pow(alignment,mix(8.,245.,gloss*gloss))+.18*pow(alignment,10.);
		float lobe=coat+gloss*grazing*.68;
		if(skin==237)lobe*=.32; // satin roofing zinc
		reflection*=.13+.87*day;
		if(relay.z>.5)reflection=station_reflection(world.xz-relay.xy,local_y,reflected,1.-gloss,day,reflection);
		lit=mix(lit,reflection,lobe);
		direct+=tint*spec*sun_power*(lobe*2.1+gloss*.59)*smoothstep(.0,.19,dot(n,sun));
		if(skin==223 && saved_floor.z>.5){
			vec3 face=mail_face(saved_floor.xy);
			direct*=face;
			lit*=face;
		}else if(blade && saved_floor.z>.5){
			lit=blade_colour(skin-243,saved_floor.xy,day,reflection,grazing);
			direct*=.058;
		}else if(skin==232){
			// Translucent enamel faces keep their pigment at dusk. Leave
			// the metal returns and the white lettering independently lit.
			float lamp=(1.-smoothstep(.07,.84,day))*(1.-abs(n.y));
			lit=mix(lit,base*vec3(.87,.79,.72)+reflection*.093,lamp);
		}else if(exhibit){
			lit=street_case(skin-225,saved_floor.xy,view_dir,n,reflection,day,grazing,base);
			direct*=.046;
		}else if(lantern){
			lit=stair_glass(saved_floor.xy,skin==208,reflected,n,reflection,day,grazing,base);
			direct*=.067;
		}else if(sash){
			vec2 pane=skin>=241?saved_floor.xy*vec2(1.19*sign(n.z),1.527):saved_floor.xy;
			lit=sash_glass(world,pane,n,eye,day,skin==234 || skin==242,reflection,base);
			direct*=.071;
		}else if(city_pane){
			vec2 uv=fract(saved_floor.xy);
			vec2 bay=floor(saved_floor.xy);
			float id=skin>=229 ? tower_room(saved_floor.z,bay) :
				fract(sin(dot(bay,vec2(12.93,71.17))+floor(saved_floor.z*16.+.5))*3189.12);
			float occupied=step(.58,id);
			vec2 aa=clamp(fwidth(saved_floor.xy),vec2(.003),vec2(.38));
			vec2 edge=min(uv,1.-uv);
			float pier=skin==231?.157:skin==229?.04:skin==218?.13:skin==219?.062:.024;
			float beam=skin==231?.194:skin==229?.154:skin==230?.057:skin==218?.207:skin==219?.12:.036;
			vec2 inset=vec2(pier,beam);
			vec2 aperture=smoothstep(inset-aa,inset+aa,edge);
			float glass_area=aperture.x*aperture.y;
			vec3 pane=city_glass(uv,aa,inset,view_dir,n,reflected,reflection,day,grazing,id,occupied,base);
			lit=mix(lit,pane,glass_area);
			direct*=1.-.94*glass_area;
		}else if(house_pane){
			vec3 glass=mix(base*.57,reflection,clamp(.21+grazing*.63+reflected.y*.26,0.,.91))*(.22+.78*day);
			float lamp=(skin==215 ? 1. : 0.)*(1.-smoothstep(.13,.83,day));
			lit=mix(glass,vec3(1.,.716,.376)*(.89+.15*reflected.y),lamp);
			direct*=.07;
		} else if(screen){
			lit=mix(base*(.75+.14*day),lit,.23+grazing*.49);
			direct*=.11;
		}
	}
	if(skin==206){
		// Blue carries the approach group, red and green identify the lens.
		float phase=COLOR.b>.34 ? signal_phase.y : signal_phase.x;
		float bulb=COLOR.r<.3 ? 2. : COLOR.g>.24 ? 1. : 0.;
		vec3 enamel=bulb>1.5 ? vec3(.053,.957,.468) : bulb>.5 ? vec3(1.,.53,.045) : vec3(1.,.048,.03);
		lit=enamel*(abs(bulb-phase)<.1 ? 1.55 : .065+.073*day);
		direct*=.02;
	}
	if(relay.z>.5 && COLOR.a<.018){
		lit=vec3(1.38,.944,.603);
		direct=vec3(0.);
	}
	if(relay.z>.5 && skin==217){
		// Only the opal cap glows. The edges and returns take ordinary
		// directional light, keeping the raised profile readable at noon.
		float cap=smoothstep(.72,.96,max(abs(n.z),abs(n.x)));
		if(local_y>2.25)cap=smoothstep(.72,.96,abs(n.z));
		lit=mix(lit*.73,base*mix(vec3(1.28,1.13,.88),vec3(.80,.754,.705),day)+lit*.147,cap);
		direct*=mix(.75,.43,cap);
	}
	if(relay.z>.5 && skin==209){
		letter_shade(world.xz-relay.xy,local_y,sun,lit,direct);
	}
	if(district_sun){
		direct*=street_shelter(probe_pos,n,sun,length(eye),max(0.,-VERTEX.z));
		if(!sun_maps){
			lit+=direct;
			direct=vec3(0.);
		}
	}
	// The light pass shadows only the direct sunlight. Keep the sky,
	// bounced colour, lamps and horizon visible under an overhang.
	if(!OUTPUT_IS_SRGB) {
		vec3 full=pow(max(lit+direct,vec3(0.)),vec3(2.2));
		lit=pow(max(lit,vec3(0.)),vec3(2.2));
		direct=full-lit;
	}
	float metres=length(VERTEX);
	float fog=smoothstep(.075,1.,metres/max(1.,visibility_km*1000.));
	if(ground && atlas_ground) fog=mix(fog,1.,survey_haze(metres));
	EMISSION=mix(lit,horizon,fog);
	ALBEDO=direct*(1.-fog);
	SPECULAR=.78*water_coat;
	ROUGHNESS=max(.087,1.-water_coat*1.58);
}

void light() {
	// Lamp pools are evaluated above. A live room shares this world and
	// must never light the other side of its wall through this material.
	if(LIGHT_IS_DIRECTIONAL && district_sun && (atlas_lighting || dot(LIGHT_COLOR,LIGHT_COLOR)<.000001))DIFFUSE_LIGHT+=vec3(ATTENUATION);
}
