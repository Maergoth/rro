shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Tufts carry a fixed root, two midpoints and a fine tip. Bend about the
// root, with damped motion supplied by the part that the hair grows from.
instance uniform vec3 sweep;
instance uniform float stroke;
instance uniform vec3 palm;
varying float depth;
void vertex(){
	vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float distance_m=length(CAMERA_POSITION_WORLD-world);
	float height=UV.y;
	float gust=sin(dot(world.xz,vec2(1.4,.7))-TIME*3.1)
		+.39*sin(dot(world.yz,vec2(6.1,3.2))-TIME*5.2+UV.x*.32);
	vec3 air=vec3(.084*gust,-.14,.041*gust);
	vec3 local_air=transpose(mat3(MODEL_MATRIX))*air;
	float pressure=stroke*(1.-smoothstep(.04,.128,length(VERTEX-palm)));
	vec3 drag=sweep+local_air+pressure*vec3(0.,-.6,-.85);
	float fade=1.-smoothstep(4.,10.,distance_m);
	float len=UV2.x;
	VERTEX+=len*height*(height*drag*fade-NORMAL*(1.-fade)*1.55);
	NORMAL=normalize(NORMAL+height*drag*.29);
	depth=height;
}
void fragment(){
	// Both sides of the ribbon follow the underlying coat normal.
	if (!FRONT_FACING) NORMAL=-NORMAL;
	ALBEDO=COLOR.rgb*mix(.64,1.13,depth);
	// A curved highlight across each lock survives even when individual
	// strands project to less than a pixel. Keep roots soft in shadow.
	float edge=abs(UV2.y);
	ALBEDO*=1.-.16*edge;
	ROUGHNESS=mix(.83,.57,depth*(1.-edge));
	SPECULAR=.26;
	RIM=.29*depth;
	RIM_TINT=.83;
	BACKLIGHT=COLOR.rgb*.16*depth;
}
