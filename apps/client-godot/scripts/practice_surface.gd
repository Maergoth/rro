extends TextureRect
## Frame only the three rear burners of a private copy of the house range.
var active:=false
var settled:=false
var grill:=preload("res://scripts/world_grill.gd").new()
var stage:=preload("res://scripts/grill_studio.gd").new()
var appliance:Node3D

func begin(library) -> void:
	expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.setup(Vector2i(960,400),.61,Vector3(0,.769,-.163),true)
	add_child(stage)
	appliance=library.instantiate("F008")
	appliance.set_meta("model_key","F008")
	stage.add_child(appliance)
	texture=stage.get_texture()
	active=true
	settled=true

func point(slot:int) -> Vector2:
	return stage.lens.unproject_position(grill.center(appliance,slot))*size/Vector2(stage.size)

func update(delta:float) -> void:
	if active:grill.animate(delta)

func finish() -> void:
	active=false
	settled=false
	grill.clear_preview()
	hide()
	queue_free()
