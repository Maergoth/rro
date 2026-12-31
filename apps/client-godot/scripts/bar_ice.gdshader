shader_type spatial;
render_mode blend_mix, depth_draw_never;
#include "res://scripts/glass_reflection.gdshaderinc"

// The cut encodes the dense, cloudy centre in vertex alpha. Keeping this
// independent of model coordinates lets the scoop and bin batch the same ice.
void fragment() {
	float cloud=smoothstep(.34,.70,COLOR.a);
	float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	vec3 reflection=glass_reflection(mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL),.04);
	vec3 water=mix(vec3(.105,.40,.59),vec3(.78,.93,.96),cloud);
	vec3 frost=mix(water,vec3(.84,.975,1.),.85*rim);
	ALBEDO=mix(frost,vec3(1.),clamp(reflection*1.45,vec3(0.),vec3(1.)));
	ALPHA=clamp(COLOR.a*.91+rim*.35+reflection.g*.36,.22,.92);
	ROUGHNESS=mix(.085,.235,cloud);
	SPECULAR=.72;
}
