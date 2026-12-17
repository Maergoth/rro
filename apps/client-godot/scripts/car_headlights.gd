extends MeshInstance3D
## Mounted on the street camera. Only street driving needs the extra pass.
const PROGRAM=preload("res://scripts/car_headlights.gdshader")
const MAIN_ONLY:=1<<18
var beam:=ShaderMaterial.new()
var last_day:=-1.
var last_spacing:=-1.
var last_high:=false

func setup(_view) -> void:
	hide()
	layers=MAIN_ONLY
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin=100.
	var screen:=QuadMesh.new()
	screen.size=Vector2(2.,2.)
	mesh=screen
	beam.shader=PROGRAM
	beam.render_priority=-10 # Before the driver's outline pass.
	material_override=beam

func update(view,on:bool,high_beams:bool) -> void:
	if not on or not view.driving or view.bicycle or not view.car or view.frozen:
		hide()
		return
	# Use the rendered bumper, including any district alignment or parking
	# tween. Turning the driver's head must never steer the lights.
	var mount:Transform3D=view.car.global_transform
	mount=mount.translated_local(Vector3(0,.69,-view.car_length*.47))
	beam.set_shader_parameter("world_to_lamps",mount.affine_inverse())
	var spacing:float=view.car_width*.69
	if last_spacing!=spacing:
		beam.set_shader_parameter("lamp_spacing",spacing)
		last_spacing=spacing
	var day:float=view.paint.get_shader_parameter("day")
	if day!=last_day:
		beam.set_shader_parameter("day",day)
		last_day=day
	if high_beams!=last_high:
		beam.set_shader_parameter("high_beams",high_beams)
		last_high=high_beams
	show()
