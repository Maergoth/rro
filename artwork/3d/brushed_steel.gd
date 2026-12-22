extends RefCounted
## Shared by plain glTF, detailed furniture, wall panels and procedural
## counters. Keep these opaque so the renderer can use its own reflections
## and the same lights, dimmer, shadows and exposure as the rest of the room.

static func refresh(reflections: int) -> void:
	# A hot-line mesh can retain a copy of a material after its original has
	# left the room's template cache. Update all copies without rebuilding them.
	var enabled := 1.0 if reflections > 0 else 0.0
	if not Engine.has_meta("rro_steel_initialized"):
		RenderingServer.global_shader_parameter_add("rro_steel",RenderingServer.GLOBAL_VAR_TYPE_FLOAT,enabled)
		RenderingServer.global_shader_parameter_add("rro_trace_room",RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D,null)
		RenderingServer.global_shader_parameter_add("rro_trace_light",RenderingServer.GLOBAL_VAR_TYPE_VEC2,Vector2.ZERO)
		Engine.set_meta("rro_steel_initialized",true)
	else:
		RenderingServer.global_shader_parameter_set("rro_steel",enabled)

const CODE := """
global uniform float rro_steel;
global uniform sampler2D rro_trace_room : filter_nearest, repeat_disable;
global uniform vec2 rro_trace_light;
uniform bool alloy = false;
uniform bool worktop = false;
varying flat int steel_grade;

// Alloy is a single draw call shared by steel, chrome, brass, gold, copper
// and teal glass. Identify the two silver swatches once per vertex. glTF
// supplies linear colors, with up to one byte of importer quantization.
int steel_swatch(vec3 c) {
	if (alloy) {
		if (distance(c,vec3(.49693,.53328,.55834)) < .012) return 1;
		if (distance(c,vec3(.66539,.77582,.84687)) < .012) return 2;
	}
	if (worktop) {
		// SurfaceTool uses sRGB bytes. Bar well, bain-marie shelf, casing,
		// work surface and pan rims only. Ice and glass highlights stay matte.
		ivec3 rgb=ivec3(round(255.*c));
		if (rgb==ivec3(161,184,191) || rgb==ivec3(145,162,170) ||
			rgb==ivec3(121,136,149) || rgb==ivec3(170,186,195) ||
			rgb==ivec3(224,233,235) || rgb==ivec3(177,189,196)) return 1;
		if (rgb==ivec3(232,238,242)) return 2;
	}
	return 0;
}

int steel_pigment(vec3 c) {
	return rro_steel < .5 ? 0 : steel_swatch(c);
}

vec3 worktop_linear(vec3 c) {
	return mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(vec3(.04045),c));
}

// Slightly broad, broken highlights keep the shape readable under the
// ink pass. Leave diffuse headroom for off-screen misses and dark rooms.
void polish_steel(int grade,float grain,inout float metalness,inout float matte) {
	if (grade==1) {
		metalness=.55;
		matte=clamp(.32-.19*grain,.26,.38);
	} else if (grade==2) {
		metalness=.66;
		matte=clamp(.26-.08*grain,.25,.29);
	}
}

// Single specular bounce in world space. DDA visits every crossed column
// in distance order, including geometry outside the camera frustum. The
// fast screen pass still supplies detailed objects where it has samples.
vec3 steel_bounce(int grade,vec3 pos,vec3 normal,vec3 eye,mat4 to_world) {
	if(grade==0 || rro_trace_light.x<=0.0) return vec3(0.);
	vec3 ray=mat3(to_world)*reflect(-eye,normal);
	vec3 start=(to_world*vec4(pos,1.)).xyz+mat3(to_world)*normal*.085;
	ivec2 size=textureSize(rro_trace_room,0);
	size.y/=2;
	vec2 grid=start.xz*8.;
	ivec2 cell=ivec2(floor(grid));
	ivec2 dir=ivec2(sign(ray.xz));
	vec2 stride=vec2(.125)/max(abs(ray.xz),vec2(.00001));
	vec2 edge=mix(fract(grid),1.-fract(grid),step(vec2(0.),ray.xz))*stride;
	float t=0.;
	float fill=rro_trace_light.x+.17*rro_trace_light.y;
	vec3 light=vec3(0.);
	for(int i=0;i<48;i++){
		if(any(lessThan(cell,ivec2(0)))||any(greaterThanEqual(cell,size))||t>5.)break;
		float end_t=min(edge.x,edge.y);
		float y=start.y+t*ray.y;
		float next_y=start.y+min(end_t,5.)*ray.y;
		vec4 solid=texelFetch(rro_trace_room,cell,0);
		vec4 lamp=texelFetch(rro_trace_room,cell+ivec2(0,size.y),0);
		if(lamp.a>0. && max(y,next_y)>=lamp.a*4.){
			light=lamp.rgb*rro_trace_light.y*2.6;
			break;
		}
		if(min(y,next_y)<=solid.a*4.){
			light=(solid.a>0.?solid.rgb:vec3(.15,.105,.08))*fill;
			break;
		}
		if(max(y,next_y)>2.65){
			light=vec3(.24,.21,.18)*fill;
			break;
		}
		t=end_t;
		if(edge.x<edge.y){cell.x+=dir.x;edge.x+=stride.x;}
		else{cell.y+=dir.y;edge.y+=stride.y;}
	}
	float grazing=1.-clamp(dot(normal,eye),0.,1.);
	return light*(1.-smoothstep(3.,5.,t))*(grade==2?.29:.18)*(.7+grazing*grazing);
}
"""
