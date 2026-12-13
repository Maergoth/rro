extends "res://scripts/preview_surface.gd"
## Same rig, contours and outfit as the live floor. The viewer can also isolate
## an item without changing a single slot on the inspected character.
const Wardrobe=preload("res://runtime3d/wardrobe.gd")
const Look=preload("res://runtime3d/appearance.gd")
const Equipment=preload("res://runtime3d/outfit_gear.gd")
var painter=preload("res://runtime3d/look_render.gd").new()
var camera:=Camera3D.new()
var root_3d:=Node3D.new()
var gear
var actor
var isolated: Node3D
var turn:=0.
var tilt:=.06
var clock:=0.
var spinning:=false
var focus:=Vector3.ZERO
var initial_span:=2.12
var facing: Basis=Basis.IDENTITY

func _ready() -> void:
	var vp:=SubViewport.new()
	vp.own_world_3d=true
	vp.transparent_bg=true
	mount(vp)
	vp.add_child(painter)
	vp.add_child(root_3d)
	vp.add_child(camera)
	painter.shaders()
	painter.strokes.set_shader_parameter("enabled",true)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.position=Vector3(0,0,4)
	camera.current=true
	gear=Equipment.new()
	mouse_filter=MOUSE_FILTER_STOP
	mouse_default_cursor_shape=Control.CURSOR_DRAG

func show_person(p: Dictionary) -> void:
	if not is_instance_valid(actor):
		actor=Wardrobe.new()
		root_3d.add_child(actor)
		actor.setup(painter.load_art)
	var look:=Look.account(p)
	var kit: Array=p.get("equippedItemIds",[])
	gear.prepare(look,kit)
	if not actor.equip(Wardrobe.outfit(look)):return
	actor.style(look)
	gear.fit(actor,kit)
	actor.pose(0,0.)
	painter.contours.clear()
	show_piece("")

func show_piece(id: String) -> void:
	if is_instance_valid(isolated):isolated.free()
	if is_instance_valid(actor):actor.visible=id.is_empty()
	facing=Basis.IDENTITY
	if id.is_empty():
		focus=Vector3(0,.94,0)
		initial_span=2.12
		turn=-.34
		tilt=.055
	else:
		var entry: Dictionary=gear.editions[id]
		isolated=painter.load_art(Wardrobe.PATH%entry.model,0)
		root_3d.add_child(isolated)
		painter.contours.clear()
		# Cancel each mount's rest angle, then turn the object to reveal the relief.
		match entry.slot:
			"shirt":
				focus=Vector3(0,1.255,0)
				initial_span=.695
				turn=-.27
				tilt=.13
			"tool":
				focus=Vector3(-.119,.962,.151)
				initial_span=.254
				turn=.27
				tilt=.16
			"charm":
				focus=Vector3(.111,.997,.116)
				initial_span=.146
				turn=-.95
				tilt=.23
			"shoes":
				focus=Vector3(0,.075,.04)
				initial_span=.541
				turn=-.71
				tilt=.54
		if size.x>0.:initial_span*=maxf(1.,size.y/size.x)
	camera.size=initial_span
	orient()

func orient() -> void:
	var basis:=facing*Basis(Vector3.RIGHT,tilt)*Basis(Vector3.UP,turn)
	root_3d.transform=Transform3D(basis,-(basis*focus))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:spinning=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			camera.size=clampf(camera.size*(.90 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.11),initial_span*.45,initial_span*1.20)
	elif event is InputEventMouseMotion and spinning and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
		turn+=event.relative.x*.012
		tilt=clampf(tilt-event.relative.y*.009,-1.35,1.35)
		orient()
	accept_event()

func _process(delta: float) -> void:
	if is_instance_valid(actor) and actor.visible:
		clock+=delta
		actor.pose(0,clock,1.,sin(clock*2.)*.6)
