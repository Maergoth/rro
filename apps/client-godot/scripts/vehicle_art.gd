extends RefCounted
## A single local variant per vehicle. Supply turntables still request the full family.
static var shade:ShaderMaterial
static var cycle_shade:ShaderMaterial
const BASE:="res://runtime3d/data/supply-"
const Coach=preload("res://runtime3d/coach_finish.gd")

static func path(code:String,index:int) -> String:
	var single:=BASE+code+"-V"+str(index)+".bin"
	return single if FileAccess.file_exists(single) else BASE+code+".bin"

static func instance(renderer,code:String,index:int,parsed=null,paint_seed:=0) -> Node3D:
	var model:Node3D=renderer.load_art(path(code,index),0,parsed,index)
	if paint_seed>0 and model.get_child_count()>0:
		# Each imported car has one local material for the body and wheels.
		var body:=Coach.apply_color(renderer.contours.back(),code+"-V"+str(index),paint_seed)
		if body.a>0.:
			model.set_meta("coach_finish",body)
			model.set_meta("paint_seed",paint_seed)
	return model

# Local +X follows the car's length. One quad covers the underbody and
# the four tire contacts, with no real-time light or shadow cascades.
static func contact(model:Node3D,size:Vector2,height:float,cycle:=false) -> void:
	if not shade:
		shade=ShaderMaterial.new()
		shade.shader=Shader.new()
		shade.shader.code="""
shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform bool bicycle=false;
void fragment(){
	vec2 p=abs((UV-.5)*2.);
	float d=length(max(p-vec2(.57,.41),vec2(0.)));
	float tires=length((p-vec2(.515,.68))*vec2(1.38,1.));
	if(bicycle){
		d=length(max(p-vec2(.51,0.),vec2(0.)));
		tires=length((p-vec2(.51,0.))*vec2(2.1,1.));
	}
	ALBEDO=OUTPUT_IS_SRGB?vec3(.028,.054,.091):vec3(.002,.004,.009);
	ALPHA=.64*(1.-smoothstep(.01,.43,d))+.45*(1.-smoothstep(.07,.24,tires));
}
"""
	if cycle and not cycle_shade:
		cycle_shade=shade.duplicate()
		cycle_shade.set_shader_parameter("bicycle",true)
	var shadow:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=size*1.19
	shadow.mesh=plane
	shadow.position.y=height
	shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.material_override=cycle_shade if cycle else shade
	model.add_child(shadow)
