extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Printed leaves are live textures on the guest's first-person menu.
## Forward clicks in leaf coordinates so scaling and the fold stay aligned.
const PAGE_SIZE:=Vector2i(544,752)
const LEAF:=Vector2(.184,.25435)
const FOLD:=.09
const COVER:=Color("12473e")
const MAIN_ONLY:=1<<18
const Props=preload("res://scripts/service_props.gd")
var binding:=Node3D.new()
var surfaces:Array[SubViewport]=[]
var leaves:Array[MeshInstance3D]=[]
var sheets:Array[VBoxContainer]=[]
var camera:Camera3D
var turning:MeshInstance3D
var fold_time:=1.
var direction:=1
var raised:=true
var lift:=0.
var held_page:=-1
var hover_page:=-1
var available:=false
var fallback:=false
var redraw_frames:=0
var tab:Label

# The spine stays fixed. The outside edge lags the middle of the leaf
# as it passes over the fold, then comes to rest on the opposite cover.
const CURL:="""
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float progress;
uniform float side;
uniform sampler2D print_face : source_color, filter_linear;
void vertex() {
	float t = progress - .14 * UV.x * sin(progress*3.14159);
	float theta = mix(.09,3.05159,t);
	VERTEX.x = side*.184*UV.x*cos(theta);
	VERTEX.z = .184*UV.x*sin(theta)+.0012;
}
void fragment() {
	vec2 uv = vec2(side>0.?1.-UV.x:UV.x,UV.y);
	vec3 paper = texture(print_face,uv).rgb;
	float back = smoothstep(.24,.56,progress);
	ALBEDO = mix(vec3(.92,.83,.64),paper,.08+.92*back)*(1.-.22*sin(progress*3.14159));
	ROUGHNESS = 1.;
	SPECULAR = 0.;
}
"""

func _piece(parent:Node3D,mesh:Mesh,pos:Vector3) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.layers=MAIN_ONLY
	part.position=pos
	parent.add_child(part)
	return part

func _grip(parent:Node3D,side:float,skin:Color,cloth:Color) -> void:
	# Fingers curl behind the cover, with just the thumb over the binding.
	var props:=Props.new()
	props._start()
	var dye:=skin.to_html(false)
	var shadow:=skin.darkened(.14).to_html(false)
	var nail:=skin.lerp(Color("ffe0c9"),.43).to_html(false)
	props._part("ball",Vector3(.028,-.112,.014),Vector3(.025,.075,.021),dye,Vector3(-.4,0.,.22))
	props._part("ball",Vector3(.038,-.158,.035),Vector3(.033,.078,.028),cloth.to_html(false),Vector3(-.4,0.,.22))
	props._part("ball",Vector3(.015,-.049,-.006),Vector3(.026,.048,.021),dye,Vector3(.14,0.,.08))
	for i in 4:
		var y:=float(i)*-.016
		var x:=.012-absf(i-1.5)*.003
		props._part("ball",Vector3(x,y-.003,-.018),Vector3(.021,.009,.012),shadow,Vector3(0.,.13,.3))
		props._part("ball",Vector3(-.01,y+.006,-.022),Vector3(.025,.008,.009),dye,Vector3(0.,.14,.18))
	props._part("ball",Vector3(.009,-.042,.010),Vector3(.015,.032,.013),dye,Vector3(.05,0.,.38))
	props._part("ball",Vector3(-.001,-.019,.009),Vector3(.010,.021,.009),dye,Vector3(.08,0.,.44))
	props._part("ball",Vector3(-.005,-.011,.017),Vector3(.006,.008,.0016),nail,Vector3(.16,0.,.44))
	var mesh:=props._finish("grip")
	mesh.surface_set_material(0,Props.hand_material())
	_piece(parent,mesh,Vector3(side*(LEAF.x+.003),-.044,-.002)).scale.x=side

func _leaf(side:float,skin:Color,cloth:Color) -> void:
	var sheet:=SubViewport.new()
	sheet.disable_3d=true
	sheet.size=PAGE_SIZE*2
	sheet.size_2d_override=PAGE_SIZE
	sheet.size_2d_override_stretch=true
	sheet.handle_input_locally=true
	sheet.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(sheet)
	surfaces.append(sheet)
	var paper_base:=ColorRect.new()
	paper_base.color=Color("fff9ec")
	sheet.add_child(paper_base)
	paper_base.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var printed:=VBoxContainer.new()
	paper_base.add_child(printed)
	printed.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	printed.offset_left=26
	printed.offset_right=-26
	printed.offset_top=18
	printed.offset_bottom=-18
	printed.add_theme_constant_override("separation",6)
	sheets.append(printed)
	var shade:=GradientTexture2D.new()
	shade.gradient=Gradient.new()
	shade.gradient.colors=PackedColorArray([Color("4d230e58"),Color("4d230e00")])
	shade.fill_from=Vector2(1.,0.) if side<0 else Vector2.ZERO
	shade.fill_to=shade.fill_from+Vector2(side*.09,0.)
	var crease:=TextureRect.new()
	crease.texture=shade
	crease.mouse_filter=MOUSE_FILTER_IGNORE
	paper_base.add_child(crease)
	crease.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if fallback:
		var flat:=TextureRect.new()
		flat.texture=sheet.get_texture()
		flat.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		flat.mouse_filter=MOUSE_FILTER_IGNORE
		add_child(flat)
		flat.anchor_left=.0 if side<0 else .5
		flat.anchor_right=.5 if side<0 else 1.
		flat.anchor_bottom=1.
		return
	var joint:=Node3D.new()
	joint.rotation.y=-side*FOLD
	binding.add_child(joint)
	var center:=Vector3(side*(LEAF.x*.5+.0004),0.,0.)
	for layer in 3:
		var box:=BoxMesh.new()
		var border:float=[.013,.008,.002][layer]
		box.size=Vector3(LEAF.x+border*.5,LEAF.y+border,.002)
		var finish:=StandardMaterial3D.new()
		finish.albedo_color=[COVER,Color("c39349"),Color("e8d7ad")][layer]
		finish.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		finish.roughness=1.
		box.material=finish
		_piece(joint,box,center+Vector3(side*.25*border,0.,-.0055+.002*layer))
	var mesh:=QuadMesh.new()
	mesh.size=LEAF
	var ink:=StandardMaterial3D.new()
	ink.albedo_texture=sheet.get_texture()
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.roughness=1.
	ink.metallic_specular=0.
	mesh.material=ink
	leaves.append(_piece(joint,mesh,center))
	_grip(joint,side,skin,cloth)

func mount_book(floor_view) -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	fallback=not is_instance_valid(floor_view.iso)
	var skin:=Color("c97f57")
	var cloth:=COVER
	if not fallback:
		camera=floor_view.iso.lens
		camera.add_child(binding)
		binding.name="HandheldMenu"
		var appearance=floor_view.iso.appearance
		var look:Dictionary=appearance.account(floor_view.local_actor)
		skin=Color(appearance.SKIN[look.tone])
		cloth=Color(look.primary if look.apron==2 else look.secondary)
	else:
		binding.free()
	for side in [-1.,1.]:_leaf(side,skin,cloth)
	if fallback:return
	var ui=preload("res://scripts/atlas_ui.gd")
	tab=ui.text(sheets[0].get_parent(),Rect2(0,0,PAGE_SIZE.x,65),Bindings.hint("Menu    [M]"),25,ui.PAPER,700,HORIZONTAL_ALIGNMENT_CENTER,true)
	tab.add_theme_stylebox_override("normal",ui.box(COVER,ui.GOLD,0,2))
	tab.hide()
	var leaf:=QuadMesh.new()
	leaf.size=LEAF
	leaf.subdivide_width=24
	var curl:=ShaderMaterial.new()
	curl.shader=Shader.new()
	curl.shader.code=CURL
	leaf.material=curl
	turning=_piece(binding,leaf,Vector3.ZERO)
	turning.extra_cull_margin=.25
	turning.hide()
	_process(0.)

func _exit_tree() -> void:
	# The model belongs to the camera, outside this UI subtree.
	if is_instance_valid(binding):
		binding.hide()
		binding.queue_free()

func reprint() -> void:
	# Containers and flow rows can take a frame to settle. Stop redrawing
	# the two pages entirely once the layout and hover state are steady.
	redraw_frames=3

func flip(step:int) -> void:
	if not step or fallback or lift<.95:return
	direction=signi(step)
	fold_time=0.
	var curl:ShaderMaterial=turning.mesh.material
	curl.set_shader_parameter("side",float(direction))
	curl.set_shader_parameter("print_face",surfaces[0 if direction>0 else 1].get_texture())
	curl.set_shader_parameter("progress",0.)
	turning.show()

func _process(delta:float) -> void:
	if redraw_frames>0:
		redraw_frames-=1
		for sheet in surfaces:sheet.render_target_update_mode=SubViewport.UPDATE_ONCE
	if fallback:
		visible=available and raised
		return
	if not is_instance_valid(camera):return
	var sip=get_parent().guest_sip
	binding.visible=available and (not is_instance_valid(sip) or sip.elapsed<0.)
	if not binding.visible:return
	if tab.visible==raised:
		tab.visible=not raised
		reprint()
	lift=move_toward(lift,1. if raised else 0.,delta*4.8)
	var amount:=smoothstep(0.,1.,lift)
	var aspect:=size.x/maxf(1.,size.y)
	var distance:=maxf(.23,.334/maxf(.1,aspect))
	var half_height:=distance*tan(deg_to_rad(camera.fov)*.5)
	binding.position=Vector3(0.,lerpf(-half_height-.128,-.012,amount),-distance)
	binding.rotation.x=lerpf(-.52,-.095,amount)
	if fold_time<1.:
		fold_time=minf(1.,fold_time+delta*3.4)
		turning.mesh.material.set_shader_parameter("progress",smoothstep(0.,1.,fold_time))
		if fold_time>=1.:turning.hide()

func _hit(point:Vector2,index:int) -> Vector2:
	if fallback:return (point/size*Vector2(2.,1.)-Vector2(index,0))*Vector2(PAGE_SIZE)
	var leaf:=leaves[index]
	var pixel:=point/size*Vector2(camera.get_viewport().size)
	var origin:=leaf.to_local(camera.project_ray_origin(pixel))
	var ray:=leaf.global_basis.inverse()*camera.project_ray_normal(pixel)
	if ray.z>=-.001:return -Vector2.ONE
	var hit:=origin-ray*(origin.z/ray.z)
	return (Vector2(hit.x,-hit.y)/LEAF+Vector2(.5,.5))*Vector2(PAGE_SIZE)

func _forward(event:InputEventMouse,index:int,point:Vector2) -> void:
	var prior:=surfaces[index].gui_get_hovered_control()
	var copy:=event.duplicate() as InputEventMouse
	copy.position=point
	copy.global_position=point
	surfaces[index].push_input(copy,true)
	if not event is InputEventMouseMotion or copy.button_mask or prior!=surfaces[index].gui_get_hovered_control():
		reprint()

func points_at_control() -> bool:
	if not raised:return true
	return hover_page>=0 and surfaces[hover_page].gui_get_hovered_control() is BaseButton

func toggle_book() -> void:
	raised=not raised
	held_page=-1
	reprint()

func step_page(_step:int) -> void:
	pass

func book_key(code:int) -> bool:
	if not available:return false
	if code==KEY_M:toggle_book()
	elif raised and code in [KEY_LEFT,KEY_PAGEUP]:step_page(-1)
	elif raised and code in [KEY_RIGHT,KEY_PAGEDOWN]:step_page(1)
	else:return false
	return true

func book_input(event:InputEvent) -> bool:
	if not available or not event is InputEventMouse or size.x<=0. or size.y<=0.:return false
	if not fallback and not binding.visible:return false
	if event is InputEventMouseMotion and held_page<0 and event.button_mask:return false
	var index:=held_page
	var point:Vector2
	if index<0:
		for i in 2:
			point=_hit(event.position,i)
			if Rect2(Vector2.ZERO,PAGE_SIZE).has_point(point):
				index=i
				break
	else:point=_hit(event.position,index)
	if hover_page!=index:
		if hover_page>=0:_forward(InputEventMouseMotion.new(),hover_page,-Vector2.ONE)
		hover_page=index
	if index<0:return false
	if event is InputEventMouseButton and event.pressed:
		if not raised and event.button_index!=MOUSE_BUTTON_LEFT:return false
		if not raised or event.button_index==MOUSE_BUTTON_RIGHT:
			toggle_book()
			return true
		if index==0 and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			step_page(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
			return true
	if not raised or lift<.95 and not fallback or fold_time<1.:return true
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		held_page=index if event.pressed else -1
	_forward(event,index,point)
	return true
