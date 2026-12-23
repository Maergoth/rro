extends Label3D
## One depth-tested caption per active view. Cars have no input physics or
## polling nodes. The district and a home camera can share the same World3D.
const RANGE:=14.
var cooldown:=0.

func _ready() -> void:
	name="PlateHover"
	hide()
	top_level=true
	font_size=26
	pixel_size=.00086
	fixed_size=true
	billboard=BaseMaterial3D.BILLBOARD_ENABLED
	outline_size=10
	outline_modulate=Color("0a1929")
	modulate=Color("fff2ce")
	layers=1<<18 # Exclude the secondary rear-view frustum.
	no_depth_test=false

func _process(delta:float) -> void:
	cooldown-=delta
	if cooldown>0.:return
	cooldown=.05
	var camera:=get_parent() as Camera3D
	if not camera.is_current() or not get_tree().has_group(&"player_plates"):
		hide()
		return
	var viewport:=get_viewport()
	var pixel:=viewport.get_visible_rect().get_center() if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED else viewport.get_mouse_position()
	aim(camera,pixel)

func aim(camera:Camera3D,pixel:Vector2) -> void:
	var origin:=camera.project_ray_origin(pixel)
	var direction:=camera.project_ray_normal(pixel)
	var best:=RANGE
	var id:=""
	var at:=Vector3.ZERO
	for car:Node3D in get_tree().get_nodes_in_group(&"player_plates"):
		if not car.is_visible_in_tree() or car.get_world_3d()!=camera.get_world_3d():continue
		if car.global_position.distance_squared_to(origin)>289.:continue
		var ray:=car.global_basis.inverse()*direction
		if ray.x<.18:continue # Local -X is the exposed rear face.
		var start:=car.to_local(origin)
		var plate:Vector4=car.get_meta("plate_rect")
		var x:=plate.x
		var damage:=int(car.get_meta("damage",0))
		if damage:
			# Match the small rear compression in the paint shader.
			var shape:Vector4=car.get_meta("crush_shape")
			x+=shape.y*.115*.38*.86*pow(damage*.01,.72)
		var distance:float=(x-start.x)/ray.x
		if distance<=0. or distance>=best:continue
		var hit:=start+ray*distance
		var tolerance:=.026+distance*.003
		if absf(hit.z)>plate.z+tolerance or absf(hit.y-plate.y)>plate.w+tolerance+.03*damage*.01:continue
		best=distance
		id=car.get_meta("plate_id")
		at=car.to_global(Vector3(x-.059,plate.y+.16,0.))
	visible=not id.is_empty()
	if visible:
		global_position=at
		text="Player ID    %s-%s-%s"%[id.left(4),id.substr(4,4),id.right(4)]
