shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying float opacity;

void vertex() {
	float t = fract(TIME * (1.17 + INSTANCE_CUSTOM.g * .46) + INSTANCE_CUSTOM.r);
	// Camera-facing streaks tilt in the breeze by less than the wall setback.
	VERTEX = INV_VIEW_MATRIX[0].xyz * (VERTEX.x * .011)
		+ vec3(-.032, .21, 0.) * VERTEX.y + vec3(t * .23, (1. - t) * 6., 0.);
	opacity = (.14 + .30 * INSTANCE_CUSTOM.b) * smoothstep(0., .1, t) * (1. - smoothstep(.96, 1., t));
}

void fragment() {
	ALBEDO = vec3(.74, .84, 1.);
	ALPHA = opacity * (1. - smoothstep(.26, .5, abs(UV.y - .5)));
}
