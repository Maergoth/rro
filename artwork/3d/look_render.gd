extends Node3D
## Shared cel surfaces, face pigment lookup and silhouette pass.
var fills := Shader.new()
var strokes := ShaderMaterial.new()
var contours: Array = []

func refresh_ink() -> void:
	var video: Dictionary = Engine.get_meta("rro_video",{})
	var cel := Vector2(video.get("cel",1),video.get("rim",0))
	if not Engine.has_meta("rro_cel_initialized"):
		RenderingServer.global_shader_parameter_add("rro_cel",RenderingServer.GLOBAL_VAR_TYPE_VEC2,cel)
		Engine.set_meta("rro_cel_initialized",true)
	else:
		RenderingServer.global_shader_parameter_set("rro_cel",cel)
	if strokes.shader:
		strokes.set_shader_parameter("ink_width",[0.,1.,2.,3.2][video.get("ink",1)])
		strokes.set_shader_parameter("ray_steps",[0,12,28][video.get("rays",0)])
		strokes.set_shader_parameter("occlusion",[0.,.21,.34][video.get("ao",0)])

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
			var textile:=base.resource_name
			if textile.begins_with("cut_") and not textile.ends_with("_e"):
				var denim:=textile.begins_with("cut_indigo_") or textile.begins_with("cut_jeans_")
				paint.set_shader_parameter("weave",.14 if denim else .05)
			paint.set_shader_parameter("use_vertex",bool(part.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR))
			paint.set_shader_parameter("look",idx)
			paint.set_shader_parameter("flat_pigment",base.resource_name in ["stripe","towel","cheek","stroke","crease","fold","iris","eye","glint","nose","lock","shine","ear","liplight","gold","lips","pleat"])
			contours.append(paint)
			part.set_surface_override_material(i,paint)
	return model

func shaders() -> void:
	add_to_group("cel_passes")
	refresh_ink()
	fills.code="""
shader_type spatial;
render_mode unshaded,cull_disabled;
global uniform vec2 rro_cel;
uniform vec4 pigment: source_color;
uniform bool use_vertex;
uniform bool supply;
uniform int look;
uniform bool flat_pigment;
uniform float weave=0.;
uniform bool crop;
uniform vec2 window_x = vec2(0.0,1.0);
uniform vec2 window_y = vec2(0.0,1.0);
uniform bool portrait;
uniform float displeasure = 0.0;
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
	if(weave>0.){
		// The diagonal twill follows the rest UVs and fades below two pixels.
		vec2 loom=UV*vec2(225.,295.);
		float thread=loom.x+loom.y;
		float detail=1.-smoothstep(.17,.51,fwidth(thread));
		float fleck=fract(sin(dot(floor(loom*1.83),vec2(51.41,13.7)))*2287.17)-.5;
		float grain=1.-smoothstep(.23,.62,max(fwidth(loom.x),fwidth(loom.y)));
		rgb*=1.+weave*(detail*.48*sin(thread*6.28318)+grain*fleck);
	}
	float flat_color=flat_pigment?1.:0.;
	if(portrait){
		vec2 a=dFdx(UV)*.26;
		vec2 b=dFdy(UV)*.26;
		vec2 face=UV;
		if(displeasure>0.){
			// All twenty portrait maps share the same millimetre coordinates.
			// Pull down the corners of the mouth, lower the inner brows.
			float x=abs(UV.x-.5)*160.;
			float z=(.375-UV.y)*160.;
			float mouth=(1.-smoothstep(9.,26.,abs(z+53.)))*(1.-smoothstep(27.,44.,x));
			float brow=smoothstep(2.,13.,z)*(1.-smoothstep(31.,43.,z));
			float curl=mouth*(13.*smoothstep(2.,28.,x)-2.);
			float scowl=brow*(5.5-7.*smoothstep(14.,45.,x));
			face.y-=displeasure*(curl+scowl)/160.;
		}
		vec4 paint=(ink(face+a+b)+ink(face-a+b)+ink(face+a-b)+ink(face-a-b))*.25;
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
	if(rro_cel.x < .5){base=mix(base,rgb*(.94+.1*v),.66);}
	if(rro_cel.x > 1.5){base=mix(mix(rgb*vec3(.49,.47,.60),rgb,light),rgb*.4,dark);}
	if(supply){
		vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
		if(n.z<0.) n=-n;
		float a=dot(n,normalize(vec3(-.55,.8,.25)));
		float tone=smoothstep(-.22,-.16,a)*.165+smoothstep(.29,.35,a)*.20+smoothstep(.64,.68,a)*.10;
		base=rgb*(vec3(.648,.655,.706)+vec3(tone,tone*.98,tone*.88));
	}
	// A rear light opposite the key picks up the shadow side of a curl
	// or sleeve. Protect painted features and preserve the cloth color.
	vec3 normal=normalize(NORMAL);
	float facing=abs(dot(normal,normalize(VIEW)));
	float backlight=smoothstep(.04,.70,dot(normal,vec3(.8,.6,0.)));
	float strength=rro_cel.y>1.5?.54:.25;
	float rim=(1.-smoothstep(.24,.6,facing))*backlight;
	if(rro_cel.y>.5 && !portrait && !supply){
		base+=max(vec3(1.,.87,.62)-base,vec3(0.))*strength*rim;
	}
	ALBEDO=mix(base,rgb,flat_color);
}
"""
	strokes.shader=Shader.new()
	strokes.shader.code="""
shader_type spatial;
render_mode unshaded,cull_disabled,depth_test_disabled,depth_draw_never;
global uniform vec2 rro_cel;
uniform sampler2D screen_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform int choice;
uniform bool enabled;
uniform float ink_width = 1.0;
uniform int ray_steps = 0;
uniform float occlusion = 0.0;

uniform vec3 key_direction = vec3(-.52,.8,.49);

// Convert a raw depth difference to metres before testing the silhouette
// or a contact. In an orthographic view curve.z is zero and pitch is fixed.
float depth_delta(float diff,vec3 curve){
	return diff*curve.y/max(.000001,1.+diff*curve.z);
}
vec3 sample_delta(sampler2D depths,vec2 uv,vec3 curve,vec2 pixels,vec2 pitch,vec2 cone){
	float dz=depth_delta(textureLod(depths,uv,0.).r-curve.x,curve);
	// Off centre, a shift in depth also moves the point along its view ray.
	return vec3(pixels*pitch-(uv-.5)*cone*dz,dz);
}
vec3 slope(vec3 left,vec3 right){
	// A central difference across the edge of a chair would tilt the floor.
	return abs(left.z)<abs(right.z)?-left:right;
}
vec3 surface_normal(sampler2D depths,vec2 uv,vec3 curve,vec2 texel,vec2 pitch,vec2 cone){
	vec2 x=vec2(1.,0.);
	vec2 y=vec2(0.,1.);
	vec3 dx=slope(sample_delta(depths,uv-texel*x,curve,-x,pitch,cone),sample_delta(depths,uv+texel*x,curve,x,pitch,cone));
	vec3 dy=slope(sample_delta(depths,uv-texel*y,curve,-y,pitch,cone),sample_delta(depths,uv+texel*y,curve,y,pitch,cone));
	return normalize(cross(dx,dy));
}
float trace_shadow(sampler2D depths,vec2 uv,vec3 curve,vec2 texel,vec2 pitch,vec2 cone,vec3 normal,vec3 light){
	// A back-facing receiver is already in shade. The same plane must
	// never block its own ray, even at a shallow angle or reduced resolution.
	float facing=smoothstep(.04,.32,dot(normal,light));
	if(facing<=0.)return 0.;
	float shade=0.;
	vec2 step_xy=light.xy+(uv-.5)*cone*light.z;
	float bias=max(.003,pitch.y*.42);
	for(int i=1;i<=28;i++){
		if(i>ray_steps)break;
		float t=float(i)/float(ray_steps);
		float distance_m=.20*t;
		vec2 ray_pitch=pitch-texel*cone*light.z*distance_m;
		if(ray_pitch.x<=0.)break;
		vec2 offset=round(step_xy*distance_m/ray_pitch);
		vec2 probe=uv+texel*offset;
		if(any(lessThan(probe,vec2(0.)))||any(greaterThan(probe,vec2(1.))))break;
		vec3 delta=sample_delta(depths,probe,curve,offset,pitch,cone);
		float gap=delta.z-light.z*distance_m;
		float above=dot(normal,delta);
		float hit=smoothstep(bias,bias+.009,min(above,gap))*(1.-smoothstep(.04,.105,gap));
		shade=max(shade,hit*(1.-t*t));
	}
	return shade*facing;
}
float contact(sampler2D depths,vec2 uv,vec3 curve,vec2 texel,vec2 pitch,vec2 cone,vec3 normal){
	// Samples on or below the tangent plane contribute nothing. Distance
	// rejects detached silhouettes, the sky and objects on a different wall.
	float sum=0.;
	float radius=clamp(.115/pitch.y,2.,28.);
	for(int i=0;i<16;i++){
		float t=(float(i)+.5)/16.;
		float a=float(i)*2.399963;
		vec2 offset=round(vec2(cos(a),sin(a))*(1.+(radius-1.)*t));
		vec2 probe=uv+texel*offset;
		if(any(lessThan(probe,vec2(0.)))||any(greaterThan(probe,vec2(1.))))continue;
		vec3 delta=sample_delta(depths,probe,curve,offset,pitch,cone);
		float dist=length(delta);
		float cosine=(dot(delta,normal)-.0015)/max(.001,dist);
		sum+=smoothstep(.06,.60,cosine)*(1.-smoothstep(.035,.145,dist));
	}
	return sum/16.;
}
void vertex(){
	POSITION=vec4(VERTEX.xy,1.0,1.0);
}
void fragment(){
	int look=choice<0 ? int(floor(3.0*SCREEN_UV.x)) : choice;
	float px=max(.8,(look==0?.8:look==1?1.58:1.1)*ink_width*max(1.,VIEWPORT_SIZE.y/1050.));
	vec2 d=px/VIEWPORT_SIZE;
	float here=textureLod(screen_depth,SCREEN_UV,0.).r;
	// Inverse projection gives view z = h.x / h.y. Use its exact finite
	// difference, avoiding a subtraction of two almost equal distances.
	float range_z=OUTPUT_IS_SRGB?2.:1.;
	vec2 h=INV_PROJECTION_MATRIX[2].zw*((here-1.)*range_z+1.)+INV_PROJECTION_MATRIX[3].zw;
	vec2 coeff=INV_PROJECTION_MATRIX[2].zw*range_z/h.y;
	vec3 curve=vec3(here,abs(coeff.x-coeff.y*h.x/h.y),coeff.y);
	vec2 texel=1./VIEWPORT_SIZE;
	vec2 proj=vec2(PROJECTION_MATRIX[0].x,PROJECTION_MATRIX[1].y);
	bool perspective=abs(PROJECTION_MATRIX[3].w)<.5;
	vec2 cone=perspective?2./abs(proj):vec2(0.);
	vec2 pitch=2.*texel/abs(proj)/h.y;
	float shade=0.;
	if(here>0. && (ray_steps>0 || occlusion>0.)){
		vec3 n=surface_normal(screen_depth,SCREEN_UV,curve,texel,pitch,cone);
		vec3 light=normalize(key_direction)*vec3(sign(proj.x),-sign(proj.y),1.);
		if(ray_steps>0)shade=.16*trace_shadow(screen_depth,SCREEN_UV,curve,texel,pitch,cone,n,light);
		if(occlusion>0.)shade+=occlusion*contact(screen_depth,SCREEN_UV,curve,texel,pitch,cone,n);
	}
	float farther=0.;
	if(enabled && ink_width>0.){
		// Opposite raw depth changes cancel on a flat surface. In first
		// person this keeps distant floors clear even at grazing angles.
		for(int i=0;i<4;i++){
			vec2 v=i==0?vec2(0.,1.):normalize(vec2(1.,float(i-2)));
			float a=textureLod(screen_depth,SCREEN_UV+d*v,0.).r-here;
			float b=textureLod(screen_depth,SCREEN_UV-d*v,0.).r-here;
			float step_depth=max(a,b);
			if(perspective)step_depth+=min(0.,min(a,b));
			farther=max(farther,step_depth);
		}
	}
	float line=smoothstep(.026,.114,depth_delta(farther,curve));
	// Hard-edged equipment rarely has grazing normals. Catch the lit
	// INSIDE edge of a depth break, leaving space for the outside ink.
	float glint=0.;
	if(here>0. && rro_cel.y>.5){
		vec2 ray=vec2(.82,-.70)*texel*max(1.,VIEWPORT_SIZE.y/630.);
		float first=textureLod(screen_depth,SCREEN_UV+ray,0.).r-here;
		float next=textureLod(screen_depth,SCREEN_UV+ray*2.,0.).r-here;
		if(perspective){
			first+=max(0.,textureLod(screen_depth,SCREEN_UV-ray,0.).r-here);
			next+=max(0.,textureLod(screen_depth,SCREEN_UV-ray*2.,0.).r-here);
		}
		float inner=smoothstep(.075,.28,-depth_delta(first,curve));
		float falloff=smoothstep(.12,.4,-depth_delta(next,curve));
		glint=rro_cel.y>1.5?.40*inner+.18*falloff:.22*inner+.06*falloff;
	}
	float outline=max(shade,line*(look==0?.60:look==1?.97:.87));
	glint*=1.-line;
	ALPHA=outline+glint*(1.-outline);
	ALBEDO=mix(vec3(.096,.067,.107),vec3(1.,.89,.67),glint/max(ALPHA,.0001));
}
"""
	refresh_ink()
	var edge:=MeshInstance3D.new()
	var quad:=QuadMesh.new()
	quad.size=Vector2(2,2)
	edge.mesh=quad
	edge.material_override=strokes
	edge.extra_cull_margin=100
	edge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(edge)
