extends Node3D
## A single rear frustum supplies three views of the live street. The wings
## ride on the door hinges while the interior mirror stays on the roof rail.
const Trim=preload("res://scripts/car_trim.gd")
const MAIN_ONLY:=1<<18
const RESOLUTION:=Vector2i(704,224)
const REAR_FOV:=120.
const HOUSING:=Color("222c35")
const GASKET:=Color("101820")
const BRUSHED:=Color("77889190")
var panes:Array[MeshInstance3D]=[]
var trim:=ShaderMaterial.new()
var capture:SubViewport
var camera:Camera3D
var rear:=Transform3D.IDENTITY

func setup(_view,center:float,half:float,left:Node3D,right:Node3D,day:float,pane_height:=.648,rake:=.31) -> void:
	trim.shader=Trim.MATERIAL
	trim.set_shader_parameter("day",day)
	var bracket:=Trim.new()
	var at:=Vector3(center*.7,.866+pane_height,-.65+rake-.309)
	bracket.place(at)
	# The open-top car has a windscreen header but no roof liner.
	bracket.panel(Vector3(0,.119,.324),Vector3(.056,.029,.237),HOUSING,.013)
	bracket.panel(Vector3(0,.114,.123),Vector3(.082,.048,.103),HOUSING,.019)
	bracket.tube(Vector3(0,.113,.083),Vector3(0,.04,-.026),.012,HOUSING,12)
	bracket.tube(Vector3(0,.04,-.026),Vector3(0,0,-.019),.013,BRUSHED,12)
	_mirror(self,bracket,at,Vector2(.266,.078),.016,-.13,.115,0.)
	for side:float in [-1.,1.]:
		var door:=left if side<0. else right
		var mount:=Trim.new()
		var wing:=Vector3(side*.151,1.054,.21)
		mount.place(Vector3(0,.981,.173),0,side*PI*.5)
		mount.panel(Vector3(0,0,.033),Vector3(.155,.082,.05),GASKET,.024)
		mount.tube(Vector3(0,0,.018),Vector3(-.006,.022,.117),.026,HOUSING,12)
		mount.tube(Vector3(-.006,.022,.117),Vector3(-.006,.06,.132),.024,BRUSHED,12)
		var yaw:=atan2(-(center+side*(half+.151)),.615)*.72
		_mirror(door,mount,wing,Vector2(.181,.104),.028,yaw,-.105,side)
	visibility_changed.connect(_suspend)

func _mirror(parent:Node3D,body:Trim,at:Vector3,size:Vector2,r:float,yaw:float,tilt:float,side:float) -> void:
	var title:="Rearview" if side==0. else ("LeftMirror" if side<0. else "RightMirror")
	body.place(at,tilt,yaw)
	var depth:=.029 if side==0. else .061
	body.panel(Vector3(0,0,-.009),Vector3(size.x+.019,size.y+.019,depth),HOUSING,r+.01,.008,5)
	body.panel(Vector3(0,0,-.006),Vector3(size.x+.016,size.y+.016,.007),BRUSHED,r+.008,.002,5)
	body.panel(Vector3(0,0,-.001),Vector3(size.x+.012,size.y+.012,.008),GASKET,r+.006,.003,5)
	body.build(parent,trim,title+"Housing")
	var pane:=MeshInstance3D.new()
	pane.name=title+"Glass"
	pane.transform=body.frame
	pane.layers=MAIN_ONLY
	pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.mesh=_glass(size,r,side)
	pane.hide()
	parent.add_child(pane)
	panes.append(pane)

func _glass(size:Vector2,r:float,side:float) -> ArrayMesh:
	# Project a separate virtual lens into the wide capture. Straight UV
	# crops would stretch cars badly at the edges of the side mirrors.
	var glass:=SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h:=size*.5
	var angle:=deg_to_rad(35.*side)
	var focal:=h.x/tan(deg_to_rad(27. if side==0. else 22.))
	var projection:=.5/tan(deg_to_rad(REAR_FOV*.5))
	var aspect:=float(RESOLUTION.x)/RESOLUTION.y
	# Vertical strips keep the reprojection accurate without a pixel shader.
	for i in range(-13,14):
		var x:=float(i)*(h.x-r)/8.
		var y:=h.y
		if absi(i)>8:
			var arc:=(absi(i)-8)*PI/10.
			x=signi(i)*(h.x-r+sin(arc)*r)
			y=h.y-r+cos(arc)*r
		var lateral:=sin(angle)*focal+cos(angle)*x
		var distance:=cos(angle)*focal-sin(angle)*x
		for v:float in [y,-y]:
			# A rear-facing camera's right is the driver's left. Reverse
			# the sample once, including the offsets to the adjacent lanes.
			glass.set_uv(Vector2(.5-projection*lateral/distance,.5-projection*aspect*(v-.068*focal)/distance))
			glass.add_vertex(Vector3(x,v,0))
		if i>-13:
			var j:int=(i+12)*2
			for index:int in [j,j+2,j+1,j+1,j+2,j+3]:glass.add_index(index)
	return glass.commit()

func _allocate(view) -> void:
	# Inherit the stage's World3D. No duplicated traffic, scenery or lights.
	capture=SubViewport.new()
	capture.name="RearStreet"
	capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	capture.gui_disable_input=true
	capture.size=RESOLUTION
	capture.positional_shadow_atlas_size=0
	capture.mesh_lod_threshold=2.
	add_child(capture)
	camera=Camera3D.new()
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.fov=REAR_FOV
	camera.near=.08
	camera.far=90.
	camera.environment=view.lens.environment
	camera.cull_mask=1
	capture.add_child(camera)
	camera.current=true
	# Start behind the bumper, and never sample our own mirror surfaces
	# or apply the driver's full-screen ink pass to the capture.
	rear=Transform3D(Basis(Vector3.UP,PI),Vector3(0,1.22,view.car_length*.5+.02))
	for child in view.vehicle_renderer.get_children():
		if child is MeshInstance3D and child.material_override==view.vehicle_renderer.strokes:
			child.layers=MAIN_ONLY
	var silver:=StandardMaterial3D.new()
	silver.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	silver.albedo_texture=capture.get_texture()
	silver.albedo_color=Color("e4f3fa")
	silver.texture_repeat=false
	silver.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
	for pane in panes:pane.material_override=silver

func _suspend() -> void:
	if not capture:return
	capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	for pane in panes:
		if is_instance_valid(pane):pane.hide()

func _after_boarding() -> void:
	if capture.render_target_update_mode==SubViewport.UPDATE_ALWAYS:
		capture.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE

func prime(view) -> void:
	# Compile the rear view once along with the dashboard. A parked car
	# inside a home preview has a separate world until actual departure.
	if not capture:_allocate(view)
	if view.inside_id.is_empty() and is_instance_valid(view.car):
		camera.global_transform=view.car.global_transform*rear
		capture.render_target_update_mode=SubViewport.UPDATE_ONCE
	for pane in panes:pane.show()

func update(view,_dt:float) -> void:
	var active:=false
	if view is Control:
		active=view.get("stage")==get_viewport() and view.driving and not view.bicycle and not view.frozen and view.is_visible_in_tree()
	elif is_instance_valid(view.get("city")):
		active=view.city.view==get_viewport() and view.city.canvas.camera_active()
	if not is_visible_in_tree() or not active:
		_suspend()
		return
	if not capture:
		if DisplayServer.get_name()=="headless":return
		_allocate(view)
	camera.global_transform=view.car.global_transform*rear
	if capture.render_target_update_mode==SubViewport.UPDATE_DISABLED:
		for pane in panes:pane.show()
		# UPDATE_WHEN_VISIBLE relies on the texture having been drawn in the
		# previous frame. Refresh immediately on boarding, even after a move.
		capture.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		if not RenderingServer.frame_post_draw.is_connected(_after_boarding):
			RenderingServer.frame_post_draw.connect(_after_boarding,CONNECT_ONE_SHOT)
