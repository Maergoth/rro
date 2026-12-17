shader_type spatial;
render_mode unshaded;

// One material for the entire district. The ground grid follows the same
// 40-metre blocks as the car bounds and parking spaces.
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
	} else {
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
