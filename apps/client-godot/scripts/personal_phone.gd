extends "res://scripts/held_order_device.gd"
## The phone has a near-field pass of its own, so a wall, windscreen or
## desk cannot intersect it. Project touches onto the actual screen plane.
const Looks=preload("res://runtime3d/appearance.gd")
const PANEL:=Vector2(1320,772)
var stage:=SubViewport.new()
var raised_at:=0
var last_size:Vector2

func present(content:Control,appearance:Dictionary) -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pixels=PANEL
	dimensions=pixels*.085/pixels.y
	_mount_surface()
	surface.add_child(content)
	content.size=pixels
	stage.own_world_3d=true
	stage.transparent_bg=true
	stage.msaa_3d=Viewport.MSAA_2X
	stage.gui_disable_input=true
	add_child(stage)
	var output:=TextureRect.new()
	output.texture=stage.get_texture()
	output.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	output.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(output)
	output.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	camera=Camera3D.new()
	camera.near=.01
	camera.fov=42.
	stage.add_child(camera)
	binding=Node3D.new()
	camera.add_child(binding)
	_housing()
	var outfit:=Looks.account(appearance)
	_grip(Color(Looks.SKIN[outfit.tone]),Color(outfit.primary))
	_screen()
	lift=0.
	raised_at=Time.get_ticks_msec()
	visibility_changed.connect(_sync_visibility)
	_sync_visibility()
	_frame()

func _housing() -> void:
	var props:=Props.new()
	props._start()
	var x:=dimensions.x*.5
	var y:=dimensions.y*.5
	_layer(props,.007,.012,-.004,"12292f")
	_layer(props,.0064,.0115,-.003,"6eaca9")
	_layer(props,.0057,.011,-.002,"214e58")
	_layer(props,.0048,.010,-.001,"07121a")
	var mic:=Vector3(-x-.0024,.013,0)
	props._part("disk",mic,Vector3(.00172,.0002,.00172),"254856",Vector3(PI*.5,0,0))
	props._part("disk",mic+Vector3(0,0,.00035),Vector3(.00139,.0002,.00139),"0e253c",Vector3(PI*.5,0,0))
	props._part("ball",mic+Vector3(-.0004,.0003,.00075),Vector3(.0003,.0003,.00012),"81bddb")
	for i in 10:
		props._part("ball",Vector3(-x-.0024,.008-i*.0017,0),Vector3(.00047,.00047,.0002),"324f5b")
	for i in 2:
		props._part("box",Vector3(-.044+i*.013,y+.007,-.004),Vector3(.0055,.0008,.001),"447989")
	props._part("box",Vector3(.038,y+.007,-.004),Vector3(.008,.0008,.001),"5e9ba9")
	var mesh:=props._finish("housing")
	mesh.surface_set_material(0,Props.hand_material())
	_piece(mesh)

func _frame() -> void:
	if not is_instance_valid(camera) or size.x<=0. or size.y<=0.:return
	if last_size!=size:
		last_size=size
		stage.size=Vector2i(size*clampf(2000./size.x,.5,1.6))
		refresh()
	var risen:=1.-pow(1.-clampf((Time.get_ticks_msec()-raised_at)/270.,0.,1.),3.)
	if lift==risen and redraw_frames==0:return
	lift=risen
	var slope:=tan(deg_to_rad(camera.fov)*.5)
	var distance:=maxf(dimensions.y/.80,dimensions.x*size.y/size.x/.83)*.5/slope
	binding.rotation=Vector3(lerpf(-.42,-.038,lift),.028,-.012)
	binding.position=Vector3(.003,-.17*(1.-lift),-distance)
	stage.render_target_update_mode=SubViewport.UPDATE_ONCE
