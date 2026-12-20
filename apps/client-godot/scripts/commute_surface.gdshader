shader_type spatial;
render_mode unshaded;

// One material for the entire district. The ground grid follows the same
// 40-metre blocks as the car bounds and parking spaces.
uniform sampler2D zoning : filter_nearest, repeat_disable;
uniform bool ground = false;
uniform bool showroom = false;
uniform vec3 horizon : source_color;
uniform vec3 sun;
uniform float day;
uniform float cloud;
// The district is translated and turned to face the home's front door indoors.
uniform mat4 to_street = mat4(1.0);
varying vec3 world;

void vertex() {
	world = (to_street * MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

float stripe(float d) {
	float aa = max(.003, fwidth(d) * .65);
	return 1. - smoothstep(-aa, aa, d);
}

vec3 road(vec2 local, vec2 block) {
	float across = min(local.x,local.y);
	float along = max(local.x,local.y);
	float d = across - 4.;
	vec3 paving = mix(vec3(.49,.55,.45),vec3(.86,.80,.69),stripe(d-2.35));
	vec2 slab = abs(mod(block+1.,2.)-1.);
	paving *= 1. - .23*stripe(min(slab.x,slab.y)-.018)*stripe(d-2.35);
	paving *= 1. - .27*smoothstep(5.65,6.8,across);
	paving = mix(paving,vec3(.98,.92,.81),stripe(abs(d-.08)-.08));
	// Asphalt, zebra crossings, broken center line and short parking ticks.
	vec3 asphalt = vec3(.295,.330,.37) * (.94+.06*abs(sin(1.62*across)));
	asphalt *= 1. - .37 * smoothstep(3.77,4.,across);
	float crossing = stripe(abs(along-5.)-.82)*stripe(abs(fract(across/.8)-.5)-.26)*stripe(across-3.45);
	float dash = stripe(across-.065)*stripe(abs(mod(along,4.)-2.)-1.4)*step(7.,along);
	float bays = stripe(abs(across-2.8)-.98)*stripe(abs(mod(along-3.,6.)-3.)-.049)
		*step(9.,along);
	asphalt = mix(asphalt,vec3(.96,.91,.81),.86*max(crossing,bays));
	asphalt = mix(asphalt,vec3(.98,.74,.34),dash);
	return mix(asphalt,paving,stripe(-d));
}

void fragment() {
	vec2 block=mod(world.xz,40.);
	vec2 local=abs(mod(world.xz+20.,40.)-20.);
	vec3 base=COLOR.rgb;
	vec3 n=normalize((to_street * INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz);
	if(ground){
		base=road(local,block);
		ivec2 cell=ivec2(floor(world.xz/40.));
		ivec2 grid=textureSize(zoning,0);
		if (all(greaterThanEqual(cell,ivec2(0))) && all(lessThan(cell,grid))) {
			int zone=int(texelFetch(zoning,cell,0).r*255.+.5);
			if(zone==1 || zone==2){
				vec2 p=vec2(block.x,zone==1?block.y:40.-block.y);
				float crossway=abs(p.x-p.y)*.707107;
				float along=dot(p,vec2(.707107));
				vec3 boulevard=mix(vec3(.275,.306,.349),vec3(.99,.75,.31),stripe(abs(crossway-.128)-.045));
				boulevard=mix(boulevard,vec3(.87,.85,.75),stripe(abs(crossway-3.68)-.06));
				float edge=smoothstep(3.95,4.07,crossway);
				vec3 walk=mix(vec3(.81,.79,.68),vec3(.65,.64,.54),stripe(abs(mod(along,1.85)-.925)-.02));
				float join=smoothstep(3.7,4.1,min(local.x,local.y));
				base=mix(base,mix(boulevard,walk,edge),join*(1.-smoothstep(5.78,5.88,crossway)));
			}else if(zone==4){
				vec2 p=abs(block-20.);
				base=mix(base,vec3(.31,.51,.235),smoothstep(6.,7.,min(local.x,local.y))*smoothstep(1.07,1.2,min(p.x,p.y)));
			}
		}
	} else if (COLOR.a < .59 || COLOR.a > .61) {
		// The normal procedural home meshes already carry sRGB vertex colors.
		base=mix(base*12.92,1.055*pow(max(base,vec3(0.)),vec3(1./2.4))-.055,step(vec3(.0031308),base));
	}
	vec3 ambient=mix(vec3(.29,.34,.52),vec3(.71,.74,.83),day);
	float direct=max(0.,dot(sun,n))*.31*day*(1.-cloud);
	vec3 sky=ambient*(.88+.12*n.y+.10*n.x)+vec3(1.,.91,.75)*direct;
	// Contact shade under awnings and a pool of warm light at street lamps.
	if(ground){
		float frontage=smoothstep(4.4,6.,local.y)*smoothstep(6.4,8.,local.x);
		sky*=1.-.19*frontage;
	}
	vec3 offset=vec3(local.x-20.,world.y-1.3,local.y-4.);
	float pool=max(0.,1.-dot(offset,offset)*.025);
	sky+=vec3(.94,.64,.32)*pool*pool*(1.-day);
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
	if(!ground && COLOR.a<.5){
		lit=mix(lit,vec3(1.,.78,.45),1.-smoothstep(.24,.99,day));
	}
	if(!OUTPUT_IS_SRGB) lit=pow(max(lit,vec3(0.)),vec3(2.2));
	float fog=smoothstep(24.,103.,length(VERTEX));
	ALBEDO=mix(lit,horizon,fog);
}
