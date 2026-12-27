shader_type spatial;
render_mode unshaded;
#include "res://scripts/outdoor_detail.gdshaderinc"

// Draw sun and sky only on the neighborhood batches, in world space.
// Neither a camera turn nor the interior light switch changes this exposure.
uniform vec3 fill : source_color = vec3(.72, .77, .82);
uniform vec3 direct : source_color = vec3(.35, .31, .25);
uniform vec3 sun = vec3(0., 1., 0.);
uniform float lamps = 0.;
uniform float wet = 0.;

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
	vec3 base = COLOR.rgb;
	bool indoor = COLOR.a > .55 && COLOR.a < .8;
	bool procedural = abs(COLOR.a - .6) < .01;
	if (procedural && !OUTPUT_IS_SRGB) {
		base = mix(base / 12.92, pow((base + .055) / 1.055, vec3(2.4)), step(vec3(.04045),base));
	} else if (!procedural && OUTPUT_IS_SRGB) {
		base = mix(base * 12.92, 1.055 * pow(max(base, vec3(0.)), vec3(1./2.4)) - .055, step(vec3(.0031308), base));
	}
	vec3 p=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	int kind=finish_id(COLOR.a);
	float roughness=.8;
	street_finish(kind,p,CAMERA_POSITION_WORLD-p,base,n,roughness);
	vec3 lit = base * (fill * (.86 + .14 * n.y) + direct * max(0., dot(n, sun)));
	if (n.y > .9 && wet > 0.) {
		float grazing = pow(1. - abs(dot(NORMAL, VIEW)), 3.);
		lit = mix(lit, lit * .66 + fill * grazing * .25, wet);
	}
	// The instance alpha marks inhabited windows and street lamps only.
	ALBEDO = indoor ? base * mix(vec3(.72), vec3(.89,.66,.43), lamps) * (.91+.085*n.y+.055*n.x)
	                 : mix(lit, vec3(1., .69, .33), COLOR.a<.018 ? lamps : 0.);
}
