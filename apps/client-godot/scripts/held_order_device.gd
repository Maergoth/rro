extends Control
## One real input surface for the worker's tablet or pocket notebook. The
## device stays on the main lens, outside secondary views such as mirrors.
const Props=preload("res://scripts/service_props.gd")
const MAIN_ONLY:=1<<18
const TILT:=-.115
var surface:=SubViewport.new()
var camera:Camera3D
var binding:Node3D
var flat:TextureRect
var pixels:Vector2
var dimensions:Vector2
var notebook:=false
var raised:=false
# Zero keeps the device low in the server's hands. One is the reading pose.
var lift:=1.
var clock_tick:=0
var redraw_frames:=0
var hovering:=false
var held:=0

func mount(floor_view,content:Control,paper:bool) -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	notebook=paper
	pixels=content.size
	dimensions=pixels*(.2 if paper else .175)/pixels.y
	_mount_surface()
	var backing:=ColorRect.new()
	backing.color=Color("113b56" if paper else "0a202e")
	surface.add_child(backing)
	backing.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if content.get_parent():content.reparent(backing,false)
	else:backing.add_child(content)
	content.position=Vector2.ZERO
	if is_instance_valid(floor_view.iso):
		camera=floor_view.iso.lens
		binding=Node3D.new()
		binding.name="OrderNotebook" if paper else "OrderTablet"
		camera.add_child(binding)
		_housing()
		var appearance=floor_view.iso.appearance
		var outfit:Dictionary=appearance.account(floor_view.local_actor)
		_grip(Color(appearance.SKIN[outfit.tone]),Color(outfit.primary if outfit.apron==2 else outfit.secondary))
		_screen()
	else:
		# A client without the staged room still uses exactly the same form.
		flat=TextureRect.new()
		flat.texture=surface.get_texture()
		flat.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		flat.mouse_filter=MOUSE_FILTER_IGNORE
		add_child(flat)
	visibility_changed.connect(_sync_visibility)
	_sync_visibility()
	_frame()

func _mount_surface() -> void:
	surface.disable_3d=true
	surface.size=Vector2i(pixels)*2
	surface.size_2d_override=Vector2i(pixels)
	surface.size_2d_override_stretch=true
	surface.handle_input_locally=true
	add_child(surface)

func _screen() -> void:
	var display:=QuadMesh.new()
	display.size=dimensions
	var ink:=StandardMaterial3D.new()
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_texture=surface.get_texture()
	ink.metallic_specular=0.
	ink.roughness=1.
	display.material=ink
	_piece(display)

func _piece(mesh:Mesh,at:=Vector3.ZERO) -> void:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers=MAIN_ONLY
	node.position=at
	binding.add_child(node)

# Round each layer of the case in the same mesh. Keep its face behind the
# glass, and bind the notebook along its top edge clear of the writing.
func _layer(props,margin:float,radius:float,z:float,tint:String) -> void:
	var half:=dimensions*.5+Vector2.ONE*(margin-radius)
	var rim:=PackedVector3Array()
	for side in 4:
		var center:=half*Vector2.from_angle((side+.5)*PI*.5).sign()
		for step in 7:
			var point:=center+radius*Vector2.from_angle((side+step/6.)*PI*.5)
			rim.append(Vector3(point.x,point.y,z))
	var tool:SurfaceTool=props.surface
	tool.set_color(Color(tint))
	tool.set_normal(Vector3.BACK)
	for i in rim.size():
		tool.add_vertex(Vector3(0.,0.,z))
		tool.add_vertex(rim[i])
		tool.add_vertex(rim[i-1])

func _housing() -> void:
	var props:=Props.new()
	props._start()
	var x:=dimensions.x*.5
	var y:=dimensions.y*.5
	if notebook:
		_layer(props,.009,.007,-.007,"4b2d21")
		_layer(props,.007,.006,-.005,"ab6543")
		_layer(props,.004,.004,-.003,"d2ad78")
		_layer(props,.002,.003,-.001,"fff0c9")
		for i in 9:
			var pos:=Vector3(x*.2*(i-4),y+.004,-.004)
			props._part("rim",pos,Vector3(.007,.008,.008),"bec8c4",Vector3(0,0,PI*.5))
	else:
		_layer(props,.015,.015,-.004,"162831")
		_layer(props,.0138,.014,-.003,"79949a")
		_layer(props,.012,.013,-.002,"12242e")
		_layer(props,.010,.011,-.001,"080f19")
		props._part("disk",Vector3(0,y+.006,0),Vector3(.003,.0005,.003),"315166",Vector3(PI*.5,0,0))
		props._part("ball",Vector3(.0005,y+.0065,.0006),Vector3(.0011,.0011,.0005),"8fb5c3")
		props._part("box",Vector3(x-.02,y+.014,-.004),Vector3(.009,.0015,.002),"556971")
		props._part("box",Vector3(0,-y-.0055,0),Vector3(.021,.0006,.0003),"b5c6c8")
	var mesh:=props._finish("case")
	mesh.surface_set_material(0,Props.hand_material())
	_piece(mesh)

func _grip(skin:Color,cloth:Color) -> void:
	# Left hand supports the case. Keep the thumb over the bezel so that
	# even a button at the very edge is visible and can be tapped.
	var props:=Props.new()
	props._start()
	var dye:=skin.to_html(false)
	var shade:=skin.darkened(.1).to_html(false)
	props._part("ball",Vector3(-.035,-.108,.015),Vector3(.041,.08,.035),cloth.to_html(false),Vector3(-.36,0,-.36))
	props._part("ball",Vector3(-.016,-.053,-.004),Vector3(.025,.056,.023),dye,Vector3(-.18,0,-.23))
	for i in 4:
		props._part("ball",Vector3(.013,-.012-.015*i,-.017),Vector3(.029,.009,.009),shade,Vector3(0,-.14,-.1))
	var thumb:=.004 if notebook else .007
	props._part("ball",Vector3(-.009,-.028,.009),Vector3(.016,.036,.014),dye,Vector3(.15,0,-.51))
	props._part("ball",Vector3(thumb,-.002,.011),Vector3(.010,.018,.01),dye,Vector3(-.1,0,-.52))
	props._part("ball",Vector3(thumb+.003,.004,.02),Vector3(.006,.008,.001),skin.lerp(Color("ffe3cf"),.37).to_html(false),Vector3(-.1,0,-.52))
	var mesh:=props._finish("hand")
	mesh.surface_set_material(0,Props.hand_material())
	_piece(mesh,Vector3(-dimensions.x*.5-(.012 if notebook else .015),-.034,0))

func _frame() -> void:
	if size.x<=0. or size.y<=0.:return
	if flat:
		flat.size=pixels*minf(size.y*(.66 if notebook else .59)/pixels.y,size.x*.9/pixels.x)
		flat.position=Vector2((size.x-flat.size.x)*.5,lerpf(size.y*.8,size.y*.975-flat.size.y,lift))
		return
	if not is_instance_valid(camera):return
	# Fit the angled screen by its top and bottom edges in lens space.
	# This also handles changes of FOV as we turn to another speaker.
	var aspect:=size.x/size.y
	var slope:=tan(deg_to_rad(camera.fov)*.5)
	if camera.keep_aspect==Camera3D.KEEP_WIDTH:slope/=aspect
	var top:=lerpf(-.57,.326 if notebook else .65 if raised else .242,lift)
	var bottom:=lerpf(1.66,.916 if notebook else .855 if raised else .885,lift)
	var tilt:=lerpf(-.43,TILT,lift)
	var depth:=-sin(tilt)*dimensions.y*.5
	var distance:=(dimensions.y*cos(tilt)/slope+depth*(bottom-top))/(top+bottom)
	distance=maxf(distance,depth+(dimensions.x*.5+.028)/(.92*aspect*slope))
	var offset:=dimensions.y*.5*cos(tilt)-bottom*slope*(distance-depth)
	# Reserve a short section of the near field so a table edge or the
	# guest's elbow cannot cover the worker's screen.
	var factor:=maxf(.68,(camera.near+.065)/(distance-depth))
	var pose:=Transform3D(Basis(Vector3.RIGHT,tilt)*factor,Vector3(0.,offset,-distance)*factor)
	if binding.transform!=pose:binding.transform=pose

func _sync_visibility() -> void:
	var active:=is_visible_in_tree()
	if is_instance_valid(binding):binding.visible=active
	if active:
		if notebook:surface.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		else:refresh()
	else:
		surface.render_target_update_mode=SubViewport.UPDATE_DISABLED
		if hovering:surface.notify_mouse_exited()
		hovering=false
		held=0
	set_process(active)

func refresh() -> void:
	redraw_frames=3

func _process(_delta:float) -> void:
	_frame()
	# The handheld check history includes elapsed seconds.
	if raised and not notebook and Time.get_ticks_msec()>=clock_tick:
		clock_tick=Time.get_ticks_msec()+1000
		refresh()
	if not notebook and redraw_frames>0:
		redraw_frames-=1
		surface.render_target_update_mode=SubViewport.UPDATE_ONCE

func _exit_tree() -> void:
	if is_instance_valid(binding):binding.free()

func is_editing() -> bool:
	var focus:=surface.gui_get_focus_owner()
	return focus is TextEdit or focus is LineEdit

func _hit(pixel:Vector2) -> Vector2:
	if flat:return (pixel-flat.position)/flat.size*pixels
	var at:=pixel/size*Vector2(camera.get_viewport().size)
	var origin:=binding.to_local(camera.project_ray_origin(at))
	var ray:=binding.global_basis.inverse()*camera.project_ray_normal(at)
	if ray.z>=-.001:return -Vector2.ONE
	var hit:=origin-ray*(origin.z/ray.z)
	return (Vector2(hit.x,-hit.y)/dimensions+Vector2(.5,.5))*pixels

func to_screen(point:Vector2) -> Vector2:
	if flat:return flat.position+point/pixels*flat.size
	var offset:=(point/pixels-Vector2(.5,.5))*dimensions
	var location:=binding.to_global(Vector3(offset.x,-offset.y,0.))
	return camera.unproject_position(location)/Vector2(camera.get_viewport().size)*size

func device_input(event:InputEventMouse) -> bool:
	if not is_visible_in_tree() or size.x<=0. or size.y<=0.:return false
	if not flat and not is_instance_valid(camera):return false
	var point:=_hit(event.position)
	var inside:=Rect2(Vector2.ZERO,pixels).has_point(point)
	var leaving:=hovering and not inside
	# Manually projected SubViewports receive clicks without this, but
	# mouse-motion events and tooltips require an explicit pointer boundary.
	if not hovering and inside:surface.notify_mouse_entered()
	if leaving:surface.notify_mouse_exited()
	hovering=inside
	# Capture drags that started on the device until their matching release,
	# even if the mouse leaves the paper midway through a handwritten line.
	var captured:=inside or held!=0
	if not captured and not leaving:return false
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		var bit:int=1<<(event.button_index-1)
		if event.pressed and inside:held|=bit
		if not event.pressed:held&=~bit
	var copy:=event.duplicate() as InputEventMouse
	copy.position=point
	copy.global_position=point
	if copy is InputEventMouseMotion:copy.relative=point-_hit(event.position-copy.relative)
	var prior:=surface.gui_get_hovered_control()
	surface.push_input(copy,true)
	if not event is InputEventMouseMotion or held or prior!=surface.gui_get_hovered_control() or (is_instance_valid(prior) and prior.name=="HostFloor"):refresh()
	return captured
