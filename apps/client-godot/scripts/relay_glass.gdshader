shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D street_view : source_color,filter_linear,repeat_disable;
uniform bool reflected=false;
uniform vec3 center_world;
varying vec2 reflected_uv;

void vertex(){
	float center=sign(dot(MODEL_MATRIX[3].xyz-center_world,MODEL_MATRIX[0].xyz));
	reflected_uv=vec2(.5+(VERTEX.x+center*3.893)/12.72,UV.y);
}

void fragment(){
	vec3 incident=normalize(VERTEX);
	float rim=pow(1.-abs(dot(NORMAL,incident)),3.);
	vec3 reflection_dir=mat3(INV_VIEW_MATRIX)*reflect(incident,NORMAL);
	float sky=smoothstep(-.04,.27,reflection_dir.y);
	vec3 tint=mix(vec3(.071,.16,.22),vec3(.32,.55,.74),sky);
	tint=OUTPUT_IS_SRGB?tint:pow(tint,vec3(2.2));
	float fade=1.-smoothstep(21.,29.,length(VERTEX));
	if(reflected)tint=mix(tint,texture(street_view,reflected_uv).rgb,.91*fade);
	ALBEDO=tint;
	ALPHA=.155+.46*rim+.09*sky;
}
