shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_add, fog_disabled;
#include "res://scripts/street_shadows.gdshaderinc"

// The car, street and walkers use different unshaded materials. Resolve
// headlights on the visible surfaces together, in the bumper's frame.
uniform sampler2D road_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D street_color : hint_screen_texture, repeat_disable, filter_nearest;
uniform mat4 world_to_lamps;
uniform float lamp_spacing = 1.35;
uniform bool high_beams = false;
uniform float day = 1.;
varying vec3 origin;
varying vec3 ray;

void vertex() {
	vec4 corner=vec4(VERTEX.xy,1.,1.);
	POSITION=corner;
	// Perspective rays are linear across this quad. Transform four rays
	// per frame rather than multiplying three matrices at every pixel.
	mat4 camera_to_lamps=world_to_lamps*INV_VIEW_MATRIX;
	vec4 near_point=INV_PROJECTION_MATRIX*corner;
	origin=camera_to_lamps[3].xyz;
	ray=mat3(camera_to_lamps)*(near_point.xyz/-near_point.z);
}

void fragment() {
	float depth=textureLod(road_depth,SCREEN_UV,0.).r;
	// Reverse Z, with a different clip range on the OpenGL backend.
	float z=OUTPUT_IS_SRGB ? depth*2.-1. : depth;
	vec2 zw=INV_PROJECTION_MATRIX[2].zw*z+INV_PROJECTION_MATRIX[3].zw;
	vec3 p=origin-ray*(zw.x/zw.y);
	float d=-p.z;
	float reach=high_beams ? 50. : 27.;
	if(depth<=0. || d<=0. || d>=reach || p.y>1.+.105*d) discard;

	// Two hot spots converge on the lane. A softer skirt catches the
	// curb and the right shoulder. Low beams stay below window height.
	float offset=abs(abs(p.x)-lamp_spacing*.5);
	float core=1.-smoothstep(.18+.056*d,.42+.195*d,offset);
	float skirt=1.-smoothstep(.75+.185*d,1.05+.43*d,abs(p.x));
	float pool=.73*core+.27*skirt;
	float cutoff=high_beams ? .28+.056*d : .012*d+.20*smoothstep(-.25,1.65,p.x);
	float above=1.-smoothstep(cutoff,cutoff+.38+.037*d,p.y);
	float throw_factor=(1.-smoothstep(reach*.26,reach,d))*smoothstep(.03,1.45,d);
	float power=pool*above*throw_factor;
	if(power<.001) discard;
	if(projected_count>0 && p.y<.1) {
		vec2 shade=vec2(0.);
		for(int i=0;i<projected_count;i++) {
			vec4 shape=projected_width[i];
			float amount=projected_shade(p.xz,projected_axis[i],shape);
			if(shape.z<0.)shade.x=max(shade.x,amount);
			else shade.y=max(shade.y,amount);
		}
		power*=1.-.5*(shade.x+shade.y)*(1.-smoothstep(-.54,.10,p.y));
	}

	// Lift the actual pigment, retaining dark tyres, stripes and facial
	// features. Roll off the remaining headroom on already bright surfaces.
	vec3 sample_rgb=textureLod(street_color,SCREEN_UV,0.).rgb;
	vec3 base=OUTPUT_IS_SRGB ? sample_rgb : sqrt(max(sample_rgb,vec3(0.)));
	vec3 gain=mix(vec3(.16,.13,.095),vec3(4.15,2.75,.96),(1.-day)*(1.-day));
	vec3 lift=base*gain*power;
	vec3 room=max(vec3(0.),1.-base);
	vec3 delta=lift*room/(lift+room+.0001);
	ALBEDO=OUTPUT_IS_SRGB ? delta : delta*(2.*base+delta);
	ALPHA=1.;
}
