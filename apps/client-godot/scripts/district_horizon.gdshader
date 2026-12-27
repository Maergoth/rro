shader_type spatial;
render_mode unshaded, shadows_disabled;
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
void vertex() {
	vec3 center = (to_street * vec4(MODEL_MATRIX[3].xyz,1.)).xyz;
	paint = INSTANCE_CUSTOM.rgb;
	levels = INSTANCE_CUSTOM.w;
	relative = VERTEX;
	normal_street = (to_street*MODEL_MATRIX*vec4(NORMAL,0.)).xyz;
	// The worker's page excludes detailed blocks on the CPU. Each camera
	// still evaluates its own visibility distance, including mirrors.
	if (distance(CAMERA_POSITION_WORLD,MODEL_MATRIX[3].xyz)>visibility_km*1000.+45.) {
		VERTEX=vec3(0.);
	} else if (levels<.5) {
		VERTEX.xz *= VERTEX.y<-.20 ? .12 : 1.;
		VERTEX.y += .04 * sin(dot(center.xz,vec2(.77,.93))+VERTEX.z*12.);
	}
}
void fragment() {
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
		color*=.8+.32*relative.y;
	}
	if (!OUTPUT_IS_SRGB) color=pow(max(color,vec3(0.)),vec3(2.2));
	float fog=smoothstep(.075,1.,length(VERTEX)/max(1.,visibility_km*1000.));
	ALBEDO=mix(color,horizon,fog);
}
