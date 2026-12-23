extends Node3D
## Cosmetics stay in the active room. All idle machines share a single mesh.
const LABELS:=["Fill","Wash","Rinse","Spin"]
const END:=20.
const PHASES:=[2.,8.,13.,END]
static var door:QuadMesh
var glass:MeshInstance3D
var panel:Label3D
var host
var time:=0.
var stage:=-1
var paused:=false
var left:=-1

static func mount(model:Node3D,load_mesh:Mesh,compact:=false) -> void:
	if not door:
		var material:=ShaderMaterial.new()
		material.shader=preload("res://scripts/home_drum.gdshader")
		door=QuadMesh.new()
		door.size=Vector2(.424,.424)
		door.material=material
	var window:=MeshInstance3D.new()
	window.name="Glass"
	window.position=Vector3(0,.417,.456)
	window.mesh=door
	window.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(window)
	var stack:=MeshInstance3D.new()
	stack.name="Towels"
	stack.mesh=load_mesh
	if compact:
		window.position=Vector3(0,.341,.216)
		window.scale=Vector3.ONE*.625
		stack.scale=Vector3(.63,.7,.63)
		stack.position=Vector3(-.15*.63,.758-.954*.7,0)
		model.set_meta("mini_washer",true)
	model.add_child(stack)

func start(owner_actions) -> void:
	host=owner_actions
	name="Cycle"
	glass=get_parent().get_parent().get_node("Glass")
	glass.get_parent().get_node("Towels").hide()
	glass.material_override=door.material.duplicate()
	panel=Label3D.new()
	panel.position=Vector3(-.227,.821,.415)
	panel.font=preload("res://scripts/atlas_ui.gd").font(800)
	panel.font_size=54
	panel.pixel_size=.00067
	if glass.get_parent().has_meta("mini_washer"):
		panel.position=Vector3(-.068,.634,.201)
		panel.pixel_size=.00048
	panel.outline_size=0
	panel.modulate=Color("a2f7d3")
	add_child(panel)
	_process(0.)

func hint() -> String:
	if time>=END:return "Collect laundry"
	return "Resume wash" if paused else "Pause wash"

func toggle() -> void:
	if time>=END:
		host.sound("door")
		var activity:=get_parent()
		activity.get_parent().remove_child(activity)
		activity.queue_free()
		return
	paused=not paused
	set_process(not paused)
	host.sound("tap")
	update_panel()

func update_panel() -> void:
	left=ceili(END-time)
	panel.text="Paused" if paused else ("%s  0:%02d"%[LABELS[stage],left] if left else "Ready")

func _process(dt:float) -> void:
	time=minf(time+dt,END)
	glass.material_override.set_shader_parameter("elapsed",time)
	var next:=PHASES.bsearch(time,false)
	if stage!=next:
		stage=next
		if host.builder.game is Node and is_instance_valid(host.builder.game.get("sound")):
			host.builder.game.sound.spatial(["handwash","splash","handwash","rack_slide","timer"][stage],self,Vector3.UP*.47,.41)
		if time>=END:
			set_process(false)
			host.refresh_hint(glass.get_parent().name)
	if ceili(END-time)!=left:update_panel()

func _exit_tree() -> void:
	if is_instance_valid(glass):
		glass.material_override=null
		glass.get_parent().get_node("Towels").show()
