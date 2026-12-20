shader_type spatial;
render_mode specular_disabled;
uniform bool jets;
uniform float pour;
varying vec2 pos;
vec2 bath_hash(vec2 cell) {
	vec3 v = fract(cell.xyx * vec3(.1031,.1030,.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.xx+v.yz)*v.zy);
}
float bubbles(vec2 uv,float time) {
	vec2 cell = floor(uv);
	vec2 seed = bath_hash(cell);
	float age = fract(time * (.31 + seed.y*.38) + seed.x*4.);
	vec2 offset = (seed-.5)*.48 + .045*sin(seed.yx*6.28 + time*vec2(.9,1.2));
	vec2 local = fract(uv)-.5-offset;
	float radius = .045+(.08+.095*seed.x)*age;
	float edge = 1.-smoothstep(.004,.044,abs(length(local)-radius));
	return edge * (.55-local.y*2.) * smoothstep(.0,.25,age) * (1.-smoothstep(.6,1.,age));
}
void vertex() {
	pos = VERTEX.xz;
}
void fragment() {
	vec2 p = pos;
	float t = TIME;
	float rim = length(p);
	float ripple = sin(39.*length(p - vec2(.67,0.)) - t*9.);
	float wave = sin(12.*p.x + t*1.7)*sin(19.*p.y-t*.94);
	float crown = smoothstep(.90,.99,rim+.012*wave);
	float light = smoothstep(.84,1.,wave)*.19 + smoothstep(.91,1.,ripple)*pour*.25;
	if (jets) {
		vec2 foam = p*vec2(13.,8.) + vec2(.28*wave,.45*sin(t+8.*p.x));
		float mist = bubbles(foam+vec2(.36,-.48)*t,t)
			+ .7*bubbles(foam.yx*1.68+vec2(-.27,.31)*t,t+1.);
		float jets_at = smoothstep(.15,.66,abs(p.y)+.13*wave);
		light += jets_at*(.87*mist+.08*wave);
	}
	ALBEDO = mix(vec3(.045,.39,.48),vec3(.67,.98,1.),clamp(.17+light+.44*crown+.055*wave,0.,1.));
	ROUGHNESS = .31;
	ALPHA = .76 + .18*crown;
}
