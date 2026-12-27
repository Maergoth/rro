shader_type spatial;
render_mode unshaded, depth_draw_never;
void fragment(){
	vec2 q=(UV-.5)*2.;
	float r=dot(q,q);
	ALBEDO=OUTPUT_IS_SRGB?vec3(.07,.06,.084):vec3(.003,.003,.006);
	ALPHA=COLOR.r*(.34*(1.-smoothstep(.03,.93,r))+.36*(1.-smoothstep(.0,.20,r)));
}
