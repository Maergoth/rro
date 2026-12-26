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
signal rotated
static var prefer_wide:=false
var wide:=false
var casing:Node3D
var hand:MeshInstance3D
var glass:MeshInstance3D
var content_root:Control
var twisting:=false
var turn_start:Vector2
var roll:=0.
var turning:Tween

func present(content:Control,appearance:Dictionary,model_id:="slate") -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pixels=PANEL
	model=model_id if Devices.STYLES.has(model_id) else "slate"
	dimensions=pixels*float(Devices.STYLES[model].height)/pixels.y
	_mount_surface()
	surface.add_child(content)
	content_root=content
	content.size=pixels
	stage.own_world_3d=true
	stage.transparent_bg=true
	stage.msaa_3d=Viewport.MSAA_2X
	stage.gui_disable_input=true
	add_child(stage)
	var output:=TextureRect.new()
	output.texture=stage.get_texture()
	output.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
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
	casing=Node3D.new()
	binding.add_child(casing)
	_housing()
	binding.get_child(-1).reparent(casing,false)
	var outfit:=Looks.account(appearance)
	_grip(Color(Looks.SKIN[outfit.tone]),Color(outfit.primary))
	# The wrist stays below the device when the case turns in the hand.
	hand=binding.get_child(-1)
	_screen()
	glass=binding.get_child(-1)
	glass.mesh.material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	set_wide(prefer_wide,false)
	lift=0.
	raised_at=Time.get_ticks_msec()
	visibility_changed.connect(_sync_visibility)
	_sync_visibility()
	_frame()

func set_wide(value:bool,animate:=true) -> void:
	if is_instance_valid(turning):turning.kill()
	if animate and value!=wide:roll+=-PI*.5 if value else PI*.5
	wide=value
	if animate:prefer_wide=wide
	casing.rotation.z=0. if wide else -PI*.5
	pixels=PANEL if wide else Vector2(PANEL.y,PANEL.x)
	dimensions=pixels*(float(Devices.STYLES[model].height)/PANEL.y)
	glass.mesh.size=dimensions
	_resolution()
	surface.size_2d_override=Vector2i(pixels)
	content_root.size=pixels
	if animate:
		rotated.emit()
		finish_turn()
	refresh()

func grip_rect() -> Rect2:
	return Rect2(pixels.x-122.,pixels.y-72.,112.,70.)

func finish_turn() -> void:
	if is_instance_valid(turning):turning.kill()
	turning=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	turning.tween_method(_turn,roll,0.,.25)

func _turn(angle:float) -> void:
	roll=angle
	refresh()

func device_input(event:InputEventMouse) -> bool:
	# Use screen deltas while dragging. The moving phone would otherwise
	# move its own hit-test coordinates underneath a stationary pointer.
	if twisting:
		var delta:=event.position-turn_start
		var travel:float=(delta.x-delta.y if wide else delta.y-delta.x)/maxf(1.,size.y*.24)
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			twisting=false
			if delta.length()<7. or absf(travel)>.35 or delta.length()>size.y*.13:set_wide(not wide)
			else:finish_turn()
		elif event is InputEventMouseMotion:
			_turn((-1. if wide else 1.)*minf(.98,maxf(absf(travel),delta.length()/maxf(1.,size.y*.30)))*PI*.5)
		return true
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed and held==0 and grip_rect().has_point(_hit(event.position)):
		if is_instance_valid(turning):turning.kill()
		twisting=true
		turn_start=event.position
		return true
	return super.device_input(event)

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and twisting:
		twisting=false
		finish_turn()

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
	if model=="basic":
		for side in [-1.,1.]:
			for step in 6:
				props._part("box",Vector3((step-2.5)*.011,side*(y+.006),-.0005),Vector3(.006,.005,.001),"424438")
		props._part("box",Vector3(x+.006,-.013,0),Vector3(.004,.025,.001),"b68232")
	elif model=="ridge":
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

# Feed the physical screen at display resolution, independent of the world's
# 3D quality setting. Bound the two passes on large and ultrawide displays.
static func render_size(display:Vector2) -> Vector2i:
	var scale:=minf(1.25,sqrt(8294400./maxf(1.,display.x*display.y)))
	return Vector2i((display*scale).round().max(Vector2(2,2)))

func _resolution() -> void:
	var display:=size*get_screen_transform().get_scale().abs()
	if display!=last_size and display.x>0. and display.y>0.:
		last_size=display
		stage.size=render_size(display)
		refresh()
	var density:=clampi(ceili(minf(stage.size.y*.82/pixels.y,stage.size.x*.85/pixels.x)),2,3)
	var target:=Vector2i(pixels)*density
	if surface.size!=target:surface.size=target

func _hold() -> void:
	# Intersect a ray from the centre towards the supporting palm with
	# the rotated bezel, including the intermediate angles of a drag.
	var ray:=Vector2(-1.,-.39).rotated(-roll)
	var ratio:=ray.abs()/dimensions
	var edge:=ray*(.5/maxf(ratio.x,ratio.y))+Vector2(-.015,0).rotated(-roll)
	hand.rotation.z=-roll
	hand.position=Vector3(edge.x,edge.y,0.)

func _frame() -> void:
	if not is_instance_valid(camera) or size.x<=0. or size.y<=0.:return
	_resolution()
	var risen:=1.-pow(1.-clampf((Time.get_ticks_msec()-raised_at)/270.,0.,1.),3.)
	if lift==risen and redraw_frames==0:return
	lift=risen
	var slope:=tan(deg_to_rad(camera.fov)*.5)
	var frame:=Vector2(absf(cos(roll)),absf(sin(roll)))
	var distance:=maxf(dimensions.dot(Vector2(frame.y,frame.x))/.82,dimensions.dot(frame)*size.y/size.x/.85)*.5/slope
	binding.rotation=Vector3(lerpf(-.42,-.038,lift),.028,roll-.012)
	_hold()
	binding.position=Vector3(.003,-.17*(1.-lift),-distance)
	stage.render_target_update_mode=SubViewport.UPDATE_ONCE
