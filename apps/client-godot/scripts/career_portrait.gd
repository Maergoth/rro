extends "res://scripts/preview_surface.gd"
# Same modular wardrobe and bone rig used on the restaurant floor.
var actor
var renderer
var elapsed:=0.0

func setup(appearance: Dictionary) -> void:
	setup_look(load("res://runtime3d/appearance.gd").account(appearance))

func setup_look(look:Dictionary,templates:Dictionary={}) -> void:
	var view:=SubViewport.new()
	view.own_world_3d=true
	view.transparent_bg=true
	mount(view)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.26
	camera.position=Vector3(0,1.22,6)
	camera.rotation.x=-.037
	view.add_child(camera)
	renderer=load("res://runtime3d/look_render.gd").new()
	renderer.wardrobe_templates=templates
	view.add_child(renderer)
	renderer.shaders()
	actor=load("res://runtime3d/wardrobe.gd").new()
	renderer.add_child(actor)
	actor.setup(renderer.load_art)
	actor.equip(actor.outfit(look))
	actor.style(look)
	actor.rotation.y=.28
	actor.pose(0,0.)

func _process(delta: float) -> void:
	if not actor:return
	elapsed+=delta
	actor.pose(0,elapsed,1.,sin(elapsed*1.75)*.7)
	actor.rotation.y=.28+sin(elapsed*.65)*.065
