extends RefCounted
## A single local variant per vehicle. Supply turntables still request the full family.
static var shade:ShaderMaterial
static var cycle_shade:ShaderMaterial
const BASE:="res://runtime3d/data/supply-"
const Design=preload("res://scripts/car_design.gd")
const Coach=preload("res://runtime3d/coach_finish.gd")

static func path(code:String,index:int) -> String:
	var single:=BASE+code+"-V"+str(index)+".bin"
	return single if FileAccess.file_exists(single) else BASE+code+".bin"

static func instance(renderer,code:String,index:int,parsed=null,paint_seed:=0,traffic:Variant=null) -> Node3D:
	var model:Node3D=renderer.load_art(path(code,index),0,parsed,index,traffic)
	preload("res://scripts/street_radiance.gd").caster(model)
	var key:=code+"-V"+str(index)
	var profile:=Coach.for_car(key)
	if model.get_child_count()==0 or not profile.has("frame"):return model
	# Each imported car has one local material for the body and wheels.
	var paint:ShaderMaterial=renderer.contours.back()
	var body:=Coach.apply_color(paint,key,paint_seed)
	if body.a>0.:
		model.set_meta("coach_finish",body)
		model.set_meta("paint_seed",paint_seed)
	else:body=Color("536a78")
	var design:=Design.new(profile.recipe,profile.price,profile.base,body)
	paint.set_shader_parameter("upholstery",design.leather)
	paint.set_shader_parameter("piping",design.stitch)
	paint.set_shader_parameter("inlay",design.trim)
	model.set_meta("coach_material",paint)
	var plate:Array=profile.frame.plate
	model.set_meta("plate_rect",Vector4(plate[0],plate[1],plate[2],plate[3]))
	model.set_meta("crush_shape",Vector4(0.,profile.length*.5,profile.width*.5,profile.frame.sill))
	return model

# Driver hood and exterior share the same deformation. No mesh copies,
# per-tick deformation jobs or accumulating offsets on repeated reports.
static func damage(model:Node3D,percent:int) -> void:
	if not is_instance_valid(model) or not model.has_meta("crush_shape"):return
	percent=clampi(percent,0,100)
	if percent==int(model.get_meta("damage",0)):return
	model.set_meta("damage",percent)
	var shape:Vector4=model.get_meta("crush_shape")
	shape.x=pow(percent*.01,.72)
	model.get_meta("coach_material").set_shader_parameter("deformation",shape)
	if model.has_meta("hood_material"):model.get_meta("hood_material").set_shader_parameter("deformation",shape)

# A short public character identifier, never a login, account or invitation.
# The same plate number follows the player between the street and work.
static func identify(model:Node3D,id:String) -> void:
	if not id or not is_instance_valid(model) or not model.has_meta("plate_rect"):return
	var plate:=id.trim_prefix("character_").replace("-","").left(12).to_upper()
	if plate.length()!=12 or not plate.is_valid_hex_number():return
	model.set_meta("plate_id",plate)
	if not model.is_in_group(&"player_plates"):model.add_to_group(&"player_plates")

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
