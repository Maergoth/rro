extends "res://scripts/held_order_device.gd"
## The phone has a near-field pass of its own, so a wall, windscreen or
## desk cannot intersect it. Project touches onto the actual screen plane.
const Looks=preload("res://runtime3d/appearance.gd")
const Devices=preload("res://scripts/personal_devices.gd")
var model:="slate"
const PANEL:=Vector2(1320,772)
var stage:=SubViewport.new()
var raised_at:=0
var last_size:Vector2

func present(content:Control,appearance:Dictionary,model_id:="slate") -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pixels=PANEL
	model=model_id if Devices.STYLES.has(model_id) else "slate"
	dimensions=pixels*float(Devices.STYLES[model].height)/pixels.y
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
	var style:Dictionary=Devices.STYLES[model]
	var rim:float=style.edge
	var radius:float=style.curve
	_layer(props,rim,radius,-.004,style.shell)
	_layer(props,rim-.0007,radius-.0007,-.003,style.trim)
	_layer(props,rim-.0017,radius-.0017,-.002,style.inner)
	_layer(props,rim-.0028,radius-.0028,-.001,"07121a")
	var mic:=Vector3(-x-.0024,.013,0)
	props._part("disk",mic,Vector3(.00172,.0002,.00172),"254856",Vector3(PI*.5,0,0))
	props._part("disk",mic+Vector3(0,0,.00035),Vector3(.00139,.0002,.00139),"0e253c",Vector3(PI*.5,0,0))
	props._part("ball",mic+Vector3(-.0004,.0003,.00075),Vector3(.0003,.0003,.00012),"81bddb")
	if model=="tide":
		for side in [-1.,1.]:
			props._part("box",Vector3(x*side+side*.0019,0,0),Vector3(.00045,.006,.0002),style.trim)
	else:
		for i in 10:
			props._part("ball",Vector3(-x-.0024,.008-i*.0017,0),Vector3(.00047,.00047,.0002),"324f5b")
	for i in 2:
		props._part("box",Vector3(-.044+i*.013,y+rim,-.004),Vector3(.0055,.0008,.001),style.trim)
	props._part("box",Vector3(.038,y+rim,-.004),Vector3(.008,.0008,.001),style.trim)
	if model=="ridge":
		for sx in [-1.,1.]:
			for sy in [-1.,1.]:
				var guard:=Vector3(sx*(x+.002),sy*(y+.002),0)
				props._part("box",guard-Vector3(sx*.004,0,0),Vector3(.009,.002,.001),style.trim)
				props._part("box",guard-Vector3(0,sy*.004,0),Vector3(.002,.009,.001),style.trim)
				props._part("disk",guard+Vector3(0,0,.001),Vector3(.0015,.0002,.0015),style.shell,Vector3(PI*.5,0,0))
				props._part("box",guard+Vector3(0,0,.0013),Vector3(.0008,.0002,.0001),style.trim)
	elif model=="harbor":
		var pen:=Vector3(0,y+rim+.003,-.004)
		props._part("disk",pen,Vector3(.0028,.076,.0028),style.inner,Vector3(0,0,PI*.5))
		for sx in [-1.,1.]:
			props._part("ball",pen+Vector3(.076*sx,0,0),Vector3(.003,.0028,.0028),style.trim)
			props._part("box",pen+Vector3(.056*sx,-.002,0),Vector3(.003,.005,.003),style.shell)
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
