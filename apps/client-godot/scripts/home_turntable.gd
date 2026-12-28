extends SubViewportContainer
## A single still render until the player turns the furniture.
var stage:=SubViewport.new()
var pivot:=Node3D.new()
var camera:=Camera3D.new()
var bounds:AABB
var angle:=-.56
var pitch:=.39

func setup(art,item:Dictionary) -> void:
	stretch=true
	stage.transparent_bg=true
	stage.own_world_3d=true
	stage.msaa_3d=Viewport.MSAA_4X
	add_child(stage)
	stage.add_child(camera)
	camera.position=Vector3(0,0,7)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.environment=Environment.new()
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color=Color("fffbf5")
	camera.environment.ambient_light_energy=.52
	for direction in [Vector3(-47,33,0),Vector3(-32,-138,0)]:
		var light:=DirectionalLight3D.new()
		stage.add_child(light)
		light.rotation_degrees=direction
		light.light_color=Color("fff1d9") if direction.y>0 else Color("d9e9ff")
		light.light_energy=.86 if direction.y>0 else .5
	stage.add_child(pivot)
	# The shop keeps this library between listings, including across a
	# settings change. Refresh the shared pages before the still is drawn.
	art.refresh_surfaces(null)
	var model:MeshInstance3D=art.place(null,pivot,item)
	bounds=model.get_aabb()
	var shade:=model.get_node_or_null("Shade") as MeshInstance3D
	if shade:bounds=bounds.merge(shade.get_aabb())
	model.position=-bounds.get_center()
	bounds.position=model.position
	if item.carpet:pitch=1.15
	mouse_default_cursor_shape=CURSOR_HSIZE
	tooltip_text="Drag to turn or tilt"
	turn(0.)

func turn(delta:float) -> void:
	angle+=delta
	pivot.basis=Basis(Vector3.RIGHT,pitch)*Basis(Vector3.UP,angle)
	var fit:=pivot.transform*bounds
	camera.size=maxf(fit.size.y,fit.size.x*size.y/maxf(1.,size.x))*1.08
	stage.render_target_update_mode=SubViewport.UPDATE_ONCE

func _gui_input(event:InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		pitch=clampf(pitch+event.relative.y*.009,.03,PI*.49)
		turn(event.relative.x*.012)
		accept_event()
