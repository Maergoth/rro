extends SubViewportContainer
## A training table gets one isolated well. No room, NPCs, live inventory,
## additional network session or world camera changes are needed.
var serving_trays:=preload("res://scripts/bar_well.gd").new()
var viewport_3d:=SubViewport.new()
var lens:=Camera3D.new()
var placed:Dictionary={}

func setup() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport_3d.size=Vector2i(1600,900)
	viewport_3d.own_world_3d=true
	viewport_3d.gui_disable_input=true
	add_child(viewport_3d)
	viewport_3d.add_child(lens)
	lens.current=true
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("183d50")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("def4ff")
	env.ambient_light_energy=.67
	lens.environment=env
	var key:=DirectionalLight3D.new()
	key.rotation=Vector3(-1.,-.48,0.)
	key.light_color=Color("ffebd9")
	key.light_energy=.91
	viewport_3d.add_child(key)
	var stand:=Node3D.new()
	viewport_3d.add_child(stand)
	placed.training=serving_trays.place(stand,Vector3.ZERO)

func project_to_floor(world:Vector3) -> Vector2:
	return lens.unproject_position(world)*size/Vector2(viewport_3d.size)
