extends RefCounted
## One clipped reflection per visible plane. The storefront panes share
## a camera. The wet apron can have another, only during rain. Each plane
## owns its capture so retiring the block also retires its textures.
const Video=preload("res://scripts/video_settings.gd")
const MAIN_ONLY:=1<<18
const SIZE:=Vector2(4.916,1.893)
const WIDTH:=12.72
const APRON_SIZE:=Vector2(27.9,13.8)
var pavement:=false
var panes:Array[MeshInstance3D]=[]
var film:=ShaderMaterial.new()
var capture:SubViewport
var lens:Camera3D
var last_eye:=Vector3.INF
var elapsed:=0.
var active:=false

func apron(block:Node3D,at:Vector3) -> void:
	pavement=true
	var patch:=QuadMesh.new()
	patch.size=APRON_SIZE
	film.shader=preload("res://scripts/relay_rain.gdshader")
	patch.material=film
	var surface:=MeshInstance3D.new()
	surface.name="WetApron"
	surface.mesh=patch
	surface.layers=MAIN_ONLY
	surface.rotation.x=PI*.5
	surface.position=at
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.hide()
	block.add_child(surface)
	panes.append(surface)

func pane(block:Node3D,at:Vector3) -> void:
	var glass:=QuadMesh.new()
	glass.size=SIZE
	film.shader=preload("res://scripts/relay_glass.gdshader")
	glass.material=film
	var window:=MeshInstance3D.new()
	window.name="MarketGlass"
	window.mesh=glass
	window.layers=MAIN_ONLY
	window.position=at
	window.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	block.add_child(window)
	panes.append(window)

func allocate() -> void:
	capture=SubViewport.new()
	capture.name="StreetReflection"
	capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	capture.gui_disable_input=true
	capture.positional_shadow_atlas_size=0
	capture.mesh_lod_threshold=2.
	panes[0].add_child(capture)
	lens=Camera3D.new()
	lens.cull_mask=1
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	capture.add_child(lens)
	lens.current=true
	film.set_shader_parameter("street_view",capture.get_texture())

func update(street,dt:float) -> void:
	if panes.size()!=(1 if pavement else 2) or DisplayServer.get_name()=="headless":return
	var rain:float=street.sunlight.weather.rain if pavement else 1.
	if pavement and not capture and rain<=.04:return
	var camera:Camera3D=street.lens
	var midpoint:=panes[0].global_position.lerp(panes.back().global_position,.5)
	var frame:=panes[0].global_basis.orthonormalized()
	var delta:=frame.inverse()*(camera.global_position-midpoint)
	var size:=APRON_SIZE if pavement else Vector2(WIDTH,SIZE.y)
	var distance:=delta.length()
	var quality:int=Video.values.get("reflections",0)
	var visible:bool=quality>0 and rain>.04 and delta.z<-.1 and distance<30. and street.is_visible_in_tree() and camera.is_current()
	if visible:
		for plane in camera.get_frustum():
			var n:=plane.normal*frame
			if plane.distance_to(midpoint)>absf(n.x)*size.x*.5+absf(n.y)*size.y*.5:
				visible=false
				break
	if not visible:
		if active:
			if pavement:panes[0].hide()
			else:film.set_shader_parameter("reflected",false)
		active=false
		if capture and (quality==0 or distance>46. or rain<=.04):
			film.set_shader_parameter("street_view",null)
			capture.queue_free()
			capture=null
		return
	if not capture:allocate()
	elapsed+=dt
	# At rest only passing traffic needs a refresh. The projection depends
	# on eye position alone, so looking around doesn't invalidate the view.
	if active and elapsed<.066 and last_eye.distance_squared_to(delta)<.000025:return
	if active and elapsed<.016 and last_eye.distance_squared_to(delta)<.05:return
	last_eye=delta
	elapsed=0.
	var height:=128 if quality==1 else 192
	if pavement:
		height*=3
		film.set_shader_parameter("rain",rain)
		film.set_shader_parameter("distance_fade",1.-smoothstep(22.,29.,distance))
	capture.size=Vector2i(roundi(height*size.x/size.y),height)
	lens.global_transform=Transform3D(frame,midpoint+frame*Vector3(delta.x,delta.y,-delta.z))
	lens.set_frustum(size.y,Vector2(-delta.x,-delta.y),-delta.z,-delta.z+44.)
	capture.render_target_update_mode=SubViewport.UPDATE_ONCE
	if not pavement:film.set_shader_parameter("center_world",midpoint)
	if not active:
		if pavement:panes[0].show()
		else:film.set_shader_parameter("reflected",true)
		active=true
