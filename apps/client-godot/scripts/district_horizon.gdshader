shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "res://scripts/street_transition.gdshaderinc"
uniform vec3 sun;
uniform vec3 horizon : source_color;
uniform float day;
uniform float sun_power=1.;
uniform float cloud;
uniform float visibility_km;
uniform mat4 to_street = mat4(1.);
varying vec3 paint;
varying float levels;
varying vec3 relative;
varying vec3 normal_street;
varying flat float tree_weight;
varying vec2 detail;
void vertex() {
	vec3 center = (to_street * vec4(MODEL_MATRIX[3].xyz,1.)).xyz;
	paint = INSTANCE_CUSTOM.rgb;
	levels = INSTANCE_CUSTOM.w;
	relative = VERTEX;
	tree_weight = 1.;
	detail = COLOR.rg;
	normal_street = (to_street*MODEL_MATRIX*vec4(NORMAL,0.)).xyz;
	// The CPU culls buildings covered by detailed blocks. Each camera
	// still evaluates its own visibility distance, including mirrors.
	if (distance(CAMERA_POSITION_WORLD,MODEL_MATRIX[3].xyz)>visibility_km*1000.+45.) {
		VERTEX=vec3(0.);
	} else if (levels<.5) {
		vec3 camera = (to_street * vec4(CAMERA_POSITION_WORLD,1.)).xyz;
		tree_weight = tree_distance_mix(center.xz, camera.xz);
		if (tree_weight <= 0.) {
			VERTEX = vec3(0.);
		} else {
			// Rotate the canopy per address. A matched turn on the normals
			// keeps the solar response fixed as the player circles a tree.
			float angle = (round(levels)-levels)*TAU*2.1;
			float c=cos(angle), s=sin(angle);
			mat2 twist=mat2(vec2(c,s),vec2(-s,c));
			VERTEX.xz=twist*VERTEX.xz;
			normal_street.xz=twist*normal_street.xz;
		}
		if (levels < -.5 && levels > -1.5) {
			// The evergreen's widest boughs meet at the first fork.
			VERTEX.xz *= 1. - .67 * smoothstep(.0, .5, VERTEX.y);
		} else if (levels < -1.5) {
			float side = levels < -2.5 ? 1. : -1.;
			VERTEX.x += side * .167 * smoothstep(-.27,.15,VERTEX.y);
		}
	}
}
void fragment() {
	if(tree_weight < 1. && tree_sample(FRAGCOORD.xy) >= tree_weight) discard;
	vec3 n=normalize(normal_street);
	vec3 light=mix(vec3(.20,.255,.39),vec3(.51,.55,.62)+vec3(.13,.11,.08)*cloud,day);
	light*=.855+.145*n.y;
	light+=max(0.,dot(n,sun))*vec3(.55,.515,.445)*sun_power;
	light*=.78+.22*smoothstep(-.5,-.21,relative.y);
	vec3 color=light*paint;
	if (levels>.5) {
		vec2 uv=vec2((abs(n.x)>.5?relative.z:relative.x)+.5,relative.y+.5);
		vec2 st=uv*vec2(3.,levels);
		vec2 edge=abs(fract(st)-.5);
		vec2 aa=clamp(fwidth(st),vec2(.002),vec2(.35));
		vec2 glass=1.-smoothstep(vec2(.28,.26)-aa,vec2(.28,.26)+aa,edge);
		float lit=step(.28,fract(dot(floor(st),vec2(.42,.76))+paint.r*2.));
		vec3 window=mix(light*vec3(.24,.34,.39),vec3(1.,.77,.43),lit*(1.-smoothstep(.24,.94,day)));
		color=mix(color,window,glass.x*glass.y);
		color=mix(color,light*vec3(.32,.33,.39),step(.96,uv.y));
	} else {
		float crown=smoothstep(-.027,.34,relative.y);
		vec3 leaf = mix(vec3(.39,.63,.96),vec3(1.54,1.29,.96),crown)*paint;
		vec3 pigment = detail.r<.5 ? vec3(.468,.302,.211) : leaf;
		color=light*pigment*detail.g;
		if(detail.r>.5) {
			// Keep the broad breakup of the smaller sunlit sprays, then
			// filter it out before it can shimmer at long distances.
			vec3 p=relative*vec3(37.,49.,41.);
			float fleck=sin(p.x+p.z)*cos(p.y-p.z*.73);
			color*=1.+fleck*.172*(1.-smoothstep(90.,221.,length(VERTEX)));
		}
	}
	if (!OUTPUT_IS_SRGB) color=pow(max(color,vec3(0.)),vec3(2.2));
	float fog=smoothstep(.075,1.,length(VERTEX)/max(1.,visibility_km*1000.));
	ALBEDO=mix(color,horizon,fog);
}
