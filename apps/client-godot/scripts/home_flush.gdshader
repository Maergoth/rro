shader_type spatial;
render_mode specular_disabled;

uniform float elapsed = 0.;
uniform float spin = 0.;
uniform vec3 shallow : source_color = vec3(.58,.83,.87);
uniform vec3 deep : source_color = vec3(.09,.39,.49);
varying vec2 basin;

void vertex() {
	// Fold the corners into an oval behind the bowl wall. The porcelain
	// cuts the visible edge as the water rises and falls.
	basin = VERTEX.xz / vec2(.151, .2114);
	float radius = length(basin);
	VERTEX.xz /= max(1.,radius);
	float funnel = 1. - smoothstep(0., .54, radius);
	VERTEX.y += spin * (-.052*funnel + .003*sin(21.*radius + 14.*elapsed));
}

void fragment() {
	float r = length(basin);
	vec3 water = mix(deep, shallow, smoothstep(.02,.72,r)*.67+.32);
	float crest = smoothstep(.96,1.,sin(r*24.-elapsed*13.));
	if (spin > 0.) {
		float angle = atan(basin.y, basin.x+.00001);
		float bend = angle + r*5.2 + .22*sin(4.*angle+elapsed*8.+r*6.);
		float flow = bend + elapsed*5.6;
		float foam = smoothstep(.67,1.,sin(3.*flow));
		float streak = smoothstep(.91,1.,sin(6.*flow+1.8*r));
		float breaks = smoothstep(-.62,.3,sin(5.*angle+elapsed*16.-r*11.));
		float rim = smoothstep(.3,.65,r);
		water = mix(water, deep*.5, (1.-smoothstep(.02,.25,r))*spin);
		water = mix(water, vec3(1.), spin*min(1.,foam*(.28+.66*breaks)+streak*.7+rim*crest*.5)*smoothstep(.04,.15,r));
	} else {
		float refill = smoothstep(2.2,2.55,elapsed)*(1.-smoothstep(2.8,3.6,elapsed));
		water = mix(water,vec3(1.),crest*.58*refill);
	}
	ALBEDO = water;
	ROUGHNESS = 1.;
}
