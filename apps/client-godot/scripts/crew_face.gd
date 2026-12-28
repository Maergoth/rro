extends Control
## Portraits come from the same rig, uniform and account appearance as the floor.
## The board stages one at a time, sharing only undyed wardrobe templates.
const Appearance=preload("res://runtime3d/appearance.gd")
const Portrait=preload("res://scripts/career_portrait.gd")
const Gear=preload("res://runtime3d/outfit_gear.gd")
const SIDE:=48.
static var crop:ShaderMaterial
var photo:Portrait
var person:Dictionary
var restaurant:String
var hovered:=false

func setup(house:String,worker:Dictionary) -> void:
	person=worker
	restaurant=house
	custom_minimum_size=Vector2.ONE*SIDE
	size_flags_horizontal=SIZE_SHRINK_BEGIN
	size_flags_vertical=SIZE_SHRINK_CENTER
	mouse_filter=MOUSE_FILTER_PASS
	tooltip_text=person.name+"  ·  "+("NPC" if person.npc else "Player")
	if person.npc and person.homeRoleId!=person.roleId:
		tooltip_text+="\nCovering from "+str(person.homeRoleId).capitalize()
	mouse_entered.connect(_highlight.bind(true))
	mouse_exited.connect(_highlight.bind(false))

func _highlight(active:bool) -> void:
	hovered=active
	queue_redraw()

func _has_point(point:Vector2) -> bool:
	return point.distance_squared_to(size*.5)<=SIDE*SIDE*.25

func _draw() -> void:
	var accent:=Color("f4be82") if person.npc else Color("6eeacb")
	draw_circle(size*.5,SIDE*.5,Color.WHITE if hovered else accent,true,-1,true)
	draw_circle(size*.5,SIDE*.5-2.,Color("42526a") if person.npc else Color("24605d"),true,-1,true)

func develop(templates:Dictionary,gear:Gear) -> void:
	if photo:return
	var look:Dictionary
	if person.npc:
		look=Appearance.employee(restaurant+str(person.name),person.homeRoleId)
	else:
		look=Appearance.account(person)
		gear.prepare(look,person.equippedItemIds)
	if not crop:
		crop=ShaderMaterial.new()
		crop.shader=Shader.new()
		crop.shader.code="""shader_type canvas_item;
void fragment() {
	COLOR.a *= 1.0 - smoothstep(0.478, 0.5, length(UV - vec2(0.5)));
}"""
	photo=Portrait.new()
	add_child(photo)
	photo.material=crop
	photo.position=Vector2(2,2)
	photo.size=custom_minimum_size-Vector2(4,4)
	photo.setup_look(look,templates)
	# Embedded boards can keep the same logical size while the parent
	# window's output scale changes. Reallocate the frozen portrait too.
	if get_window().is_embedded():
		get_tree().root.size_changed.connect(photo.refresh_quality,CONNECT_DEFERRED)
	photo.set_process(false)
	var camera:=photo.surface.get_camera_3d()
	camera.size=.79
	camera.position.y=1.85
	photo.actor.rotation.y=.12
	photo.surface.render_target_update_mode=SubViewport.UPDATE_ONCE
