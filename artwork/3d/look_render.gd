extends Node3D
## Shared cel surfaces, face pigment lookup and silhouette pass.
var fills := Shader.new()
var strokes := ShaderMaterial.new()
var contours: Array = []

func load_art(path: String, idx: int) -> Node3D:
	var loader:=GLTFDocument.new()
	var state:=GLTFState.new()
	var status:=loader.append_from_buffer(FileAccess.get_file_as_bytes(path),path.get_base_dir(),state) if path.ends_with(".bin") else loader.append_from_file(path,state)
	if status!=OK:push_error("Cannot load "+path)
	var model:=loader.generate_scene(state) as Node3D
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var base: StandardMaterial3D=part.mesh.surface_get_material(i)
			var paint:=ShaderMaterial.new()
			paint.shader=fills
			paint.set_shader_parameter("supply",path.contains("operations/") or path.contains("supply-"))
			if base.resource_name.begins_with("portrait_"):
				paint.set_shader_parameter("portrait",true)
				paint.set_shader_parameter("ink_map",base.albedo_texture)
			paint.set_shader_parameter("pigment",base.albedo_color)
			paint.set_shader_parameter("use_vertex",base.vertex_color_use_as_albedo)
			paint.set_shader_parameter("look",idx)
			paint.set_shader_parameter("flat_pigment",base.resource_name in ["stripe","towel","cheek","stroke","crease","fold","iris","eye","glint","nose","lock","shine","ear","liplight","gold","lips","pleat"])
			contours.append(paint)
			part.set_surface_override_material(i,paint)
	return model

func shaders() -> void:
	fills.code="""
shader_type spatial;
render_mode unshaded,cull_disabled;
uniform vec4 pigment: source_color;
uniform bool use_vertex;
uniform bool supply;
uniform int look;
uniform bool flat_pigment;
uniform bool crop;
uniform vec2 window_x = vec2(0.0,1.0);
uniform vec2 window_y = vec2(0.0,1.0);
uniform bool portrait;
uniform sampler2D ink_map : filter_nearest, repeat_disable;
uniform sampler2D ink_palette : source_color, filter_nearest, repeat_disable;
vec4 ink(vec2 uv){
	int pigment_id=int(round(textureLod(ink_map,uv,0.).r*255.0));
	return texelFetch(ink_palette,ivec2(pigment_id,0),0);
}
void fragment(){
	if(SCREEN_UV.x < window_x.x || SCREEN_UV.x > window_x.y){discard;}
	if(SCREEN_UV.y < window_y.x || SCREEN_UV.y > window_y.y){discard;}
	if(crop && int(floor(SCREEN_UV.x*3.0))!=look){discard;}
	vec3 rgb=pigment.rgb;
	float flat_color=flat_pigment?1.:0.;
	if(portrait){
		vec2 a=dFdx(UV)*.26;
		vec2 b=dFdy(UV)*.26;
		vec4 paint=(ink(UV+a+b)+ink(UV-a+b)+ink(UV+a-b)+ink(UV-a-b))*.25;
		rgb=paint.rgb;
		flat_color=paint.a;
	}
	if(use_vertex){
		rgb=COLOR.rgb;
		if(OUTPUT_IS_SRGB){rgb=mix(rgb*12.92,1.055*pow(max(rgb,vec3(0.0)),vec3(1.0/2.4))-.055,step(vec3(.0031308),rgb));}
	}
	float v=dot(normalize(NORMAL),normalize(vec3(-.5,.79,.44)));
	float w=max(.012,fwidth(v)*.65);
	float light=smoothstep(.11-w,.11+w,v);
	float dark=1.0-smoothstep(-.48-w,-.48+w,v);
	float t=look==0?.19:(look==1?.43:.32);
	vec3 shadow=rgb*vec3(1.0-t,1.0-t*1.05,1.0-t*.80);
	vec3 base=mix(shadow,rgb,light);
	base=mix(base,base*vec3(.69,.72,.82),dark);
	if(look==0){base=mix(base,rgb*(.92+.14*v),.56);}
	if(supply){
		vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
		if(n.z<0.) n=-n;
		float a=dot(n,normalize(vec3(-.55,.8,.25)));
		float tone=smoothstep(-.22,-.16,a)*.165+smoothstep(.29,.35,a)*.20+smoothstep(.64,.68,a)*.10;
		base=rgb*(vec3(.648,.655,.706)+vec3(tone,tone*.98,tone*.88));
	}
	ALBEDO=mix(base,rgb,flat_color);
}
"""
	strokes.shader=Shader.new()
	strokes.shader.code="""
shader_type spatial;
render_mode unshaded,cull_disabled,depth_test_disabled,depth_draw_never;
uniform sampler2D screen_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform int choice;
uniform bool enabled;
void vertex(){
	POSITION=vec4(VERTEX.xy,1.0,1.0);
}
void fragment(){
	int look=choice<0 ? int(floor(3.0*SCREEN_UV.x)) : choice;
	vec2 d=(look==0?.8:look==1?1.58:1.1)/VIEWPORT_SIZE;
	float here=textureLod(screen_depth,SCREEN_UV,0.).r;
	float farther=0.;
	for(int i=-1;i<=1;i++){
		for(int j=-1;j<=1;j++){
			vec2 v=vec2(float(i),float(j));
			float near_depth=textureLod(screen_depth,SCREEN_UV+d*v/max(1.,length(v)),0.).r;
			farther=max(farther,near_depth-here);
		}
	}
	float line=smoothstep(.00032,.00135,farther);
	ALBEDO=vec3(.096,.067,.107);
	ALPHA=enabled?line*(look==0?.60:look==1?.97:.87):0.0;
}
"""
	var edge:=MeshInstance3D.new()
	var quad:=QuadMesh.new()
	quad.size=Vector2(2,2)
	edge.mesh=quad
	edge.material_override=strokes
	edge.extra_cull_margin=100
	edge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(edge)
