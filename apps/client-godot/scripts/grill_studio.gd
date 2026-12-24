extends SubViewport
## Isolated tabletop for training and the finish reference. Neither view ever
## borrows the floor camera, stage or light budget.
var lens:=Camera3D.new()

func setup(pixels:Vector2i,span:float,center:Vector3,continuous:bool) -> void:
	own_world_3d=true
	transparent_bg=true
	size=pixels
	msaa_3d=Viewport.MSAA_2X
	render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE if continuous else SubViewport.UPDATE_ONCE
	var studio:=Environment.new()
	studio.background_mode=Environment.BG_COLOR
	studio.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	studio.ambient_light_color=Color("fff8ed")
	studio.ambient_light_energy=.55
	lens.environment=studio
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.size=span
	lens.position=center+Vector3.UP*1.6
	lens.basis=Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP)
	add_child(lens)
	var key:=DirectionalLight3D.new()
	key.rotation_degrees=Vector3(-52,-30,0)
	key.light_energy=.78
	add_child(key)
