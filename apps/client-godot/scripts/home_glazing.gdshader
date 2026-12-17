shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// A faint cool sky sheen at grazing angles. Static interior meshes behind
// the opening supply actual parallax, without an extra camera or RT pass.
void fragment() {
	float rim=pow(1.-abs(dot(normalize(NORMAL),VIEW)),3.);
	ALBEDO=OUTPUT_IS_SRGB?vec3(.62,.81,.91):vec3(.34,.62,.81);
	ALPHA=.105+.38*rim;
}
