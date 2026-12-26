shader_type spatial;
render_mode unshaded;
#include "res://scripts/outdoor_detail.gdshaderinc"
#include "res://scripts/street_shadows.gdshaderinc"

// One material for the entire district. Red stores terrain overrides, green
// the surveyed street arms, blue arterials and alpha the active junctions.
uniform sampler2D zoning : filter_nearest, repeat_disable;
uniform sampler2D terrain : filter_linear, repeat_disable;
uniform bool ground = false;
uniform bool showroom = false;
uniform vec3 clinic = vec3(0.); // reception x, z and enabled flag
uniform vec3 horizon : source_color;
uniform vec3 sun;
uniform float day;
uniform float cloud;
uniform float visibility_km = 1.03;
// The district is translated and turned to face the home's front door indoors.
uniform mat4 to_street = mat4(1.0);
varying vec3 world;
varying vec3 saved_floor;

void vertex() {
	world = (to_street * MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	saved_floor=vec3(INSTANCE_CUSTOM.xy+VERTEX.xz*vec2(INSTANCE_CUSTOM.z,.5),INSTANCE_CUSTOM.w);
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

vec3 road(float across,float along,vec2 block,bool crossing,bool arterial,bool bend) {
	float d=across-4.;
	vec3 paving=vec3(.86,.80,.69);
	vec2 slab=abs(mod(block+1.,2.)-1.);
	float joint=min(slab.x,slab.y);
	float lip=stripe(joint-.021)-stripe(joint-.009);
	paving*=1.+.11*lip-.36*stripe(joint-.01);
	paving=mix(paving,vec3(.98,.92,.81),stripe(abs(d-.08)-.08));
	vec3 asphalt=vec3(.295,.330,.37)*(.94+.06*abs(sin(1.62*across)));
	asphalt*=1.-.37*smoothstep(3.77,4.,across);
	float zebra=crossing ? stripe(abs(along-5.)-.82)*stripe(abs(fract(across/.8)-.5)-.26)*stripe(across-3.45) : 0.;
	float dash=stripe(across-.065)*stripe(abs(mod(along,4.)-2.)-1.4);
	float marking=(arterial ? stripe(abs(across-.135)-.049) : dash)*smoothstep(crossing ? 6.35 : 1.8,crossing ? 6.7 : 3.35,along);
	float bays=bend ? stripe(abs(across-3.66)-.063) : stripe(abs(across-2.8)-.98)*stripe(abs(mod(along-3.,6.)-3.)-.049)*step(9.,along);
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

void fragment() {
	vec2 block=mod(world.xz,40.);
	vec2 local=abs(mod(world.xz+20.,40.)-20.);
	vec3 base=COLOR.rgb;
	vec3 n=normalize((to_street * INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz);
	int kind=finish_id(COLOR.a);
	bool frontage_lamp=false;
	float curb=24.;
	if(ground){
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
				int turn=int(texelFetch(zoning,node,0).r*255.+.5)>>3;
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
		kind=across<4. ? 2 : across<6.35 ? 1 : 0;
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
		base=mix(road(across,along,p,crossing,(major&side)!=0,bend || zone==3),soil,blend);
	} else if (COLOR.a < .59 || COLOR.a > .61) {
		// The normal procedural home meshes already carry sRGB vertex colors.
		base=mix(base*12.92,1.055*pow(max(base,vec3(0.)),vec3(1./2.4))-.055,step(vec3(.0031308),base));
	}
	vec3 eye=(to_street * INV_VIEW_MATRIX * vec4(-VERTEX,0.)).xyz;
	if(!ground && COLOR.a>.74 && COLOR.a<.75 && n.y>.9){
		int motif=int(round(saved_floor.z));
		kind=(motif==1 || motif==2 || (motif>=4 && motif<=6))?4:5;
		base=floor_tint(saved_floor.xy,motif,base);
		street_finish(kind,vec3(saved_floor.x,0.,saved_floor.y),eye,base,n);
	}else{
		street_finish(kind,world,eye,base,n);
	}
	vec3 ambient=mix(vec3(.29,.34,.52),vec3(.71,.74,.83),day);
	float direct=max(0.,dot(sun,n))*.31*day*(1.-cloud);
	vec3 sky=ambient*(.88+.12*n.y+.10*n.x)+vec3(1.,.91,.75)*direct;
	// Contact shade under awnings and a pool of warm light at street lamps.
	if(ground){
		float frontage=smoothstep(4.4,6.,curb)*(1.-smoothstep(6.2,9.,curb))*smoothstep(6.4,8.,local.x);
		sky*=1.-.19*frontage;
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
	if(!ground || frontage_lamp)sky+=vec3(.94,.64,.32)*pool*pool*(1.-day)*(1.-shade);
	if(showroom){
		// Two rows of canopy strips, one per bay. Keep this on the
		// dealership batch so it costs no extra lights or shadow passes.
		float row=abs(block.x-20.);
		float dz=abs(mod(block.y-9.32+2.04,4.08)-2.04);
		float dx=max(0.,abs(row-7.42)-1.78);
		float bay=1.-smoothstep(.35,3.15,length(vec2(dx,dz*1.32)));
		float edge=1.-smoothstep(.3,2.84,abs(row-4.79));
		float inside=smoothstep(6.0,7.5,block.y)*(1.-smoothstep(31.65,33.2,block.y));
		sky+=vec3(.78,.71,.56)*(bay+.52*edge)*inside*(1.-.89*day)*(1.-smoothstep(3.1,3.26,world.y));
	}
	// This material is unshaded. Integrate the clinic's four actual
	// ceiling runs and the task light above reception in street space.
	if(clinic.z>.5 && world.y<3.48){
		vec2 q=world.xz-clinic.xy;
		float wall=1.-smoothstep(11.1,11.37,abs(q.x));
		wall*=1.-smoothstep(5.52,5.86,abs(q.y-3.05));
		float dx=min(abs(abs(q.x)-3.35),abs(abs(q.x)-8.23));
		float row=1.-smoothstep(.1,3.9,dx);
		float desk=1.-smoothstep(1.,4.3,length(q-vec2(0.,.75)));
		float fill=.68+.20*row+.35*desk+.09*n.y;
		vec3 light=vec3(1.,.98,.93)*fill;
		if(world.y>3.35 && dx<.21)light=vec3(1.22,1.31,1.5);
		sky=mix(sky,max(sky,light),wall);
		sky+=vec3(.65,.56,.41)*(1.-smoothstep(.3,2.4,length(q-vec2(0.,-3.5))))*(1.-day);
	}
	vec3 lit=base*sky;
	if (!ground && COLOR.a>.85 && COLOR.a<.91) {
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
	}
	if(!ground && (kind==10 || kind==12)){
		lit=basin_water(UV,kind==12,normalize(eye),n)*sky;
	} else if(!ground && kind==11){
		float ripple=.5+.5*sin(UV.y*54.-TIME*13.+sin(UV.y*23.));
		lit=mix(vec3(.43,.8,.87),vec3(.91,.98,1.),ripple*.65+abs(n.x)*.35)*sky;
	} else if(!ground && COLOR.a<.018){
		lit=mix(lit,vec3(1.,.78,.45),1.-smoothstep(.24,.99,day));
	}
	if(!OUTPUT_IS_SRGB) lit=pow(max(lit,vec3(0.)),vec3(2.2));
	float fog=smoothstep(.075,1.,length(VERTEX)/max(1.,visibility_km*1000.));
	ALBEDO=mix(lit,horizon,fog);
}
