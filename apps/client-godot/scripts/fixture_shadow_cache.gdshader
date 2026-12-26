shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D mask_atlas : filter_linear_mipmap, repeat_disable;
uniform float tile_scale;
varying vec3 ray;
varying vec4 cone;
varying float gain;

void vertex() {
	vec2 local = VERTEX.xz;
	ray = vec3(local.x, -INSTANCE_CUSTOM.a, local.y);
	cone = COLOR * 2.0 - 1.0;
	gain = INSTANCE_CUSTOM.b;
	UV = INSTANCE_CUSTOM.rg + (local * 0.5 + 0.5) * tile_scale;
	// A fully replaced pool submits no fragments, even on a crowded floor.
	if (gain < 0.001) VERTEX = vec3(0.0);
}

void fragment() {
	float angle = dot(normalize(ray), normalize(cone.xyz));
	float edge = cone.w < -0.5 ? 1.0 : smoothstep(cone.w, min(1.0,cone.w + 0.20), angle);
	float range = 1.0 - smoothstep(0.32, 1.0, dot(ray,ray));
	float cast = textureLod(mask_atlas, UV, 0.55).r;
	ALBEDO = vec3(0.003,0.005,0.009);
	ALPHA = cast * gain * range * edge;
}
