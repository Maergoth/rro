extends RefCounted
## One reflection view per room, shared by the coplanar glass over the sinks.
## The frame follows the dimensions of the glass, including the bevel.
const Wash=preload("res://scripts/hand_wash.gd")
const MAIN_ONLY:=1<<18
const REFLECTION_ONLY:=1<<19
const GLASS_SIZE:=Vector2(.693,.672)
const MIN_CAPTURE:=Vector2(1920,1080)
const RANGE:=3.5

var viewer_id:=""
var lamps:Array[Vector3]=[]
var panes:Array[MeshInstance3D]=[]
var bounds:Rect2
var surface:=Transform3D.IDENTITY
var span:=Vector2.ZERO
var capture:SubViewport
var camera:Camera3D
var glass_materials:Array[StandardMaterial3D]=[]
var backing:=StandardMaterial3D.new()
var strip:=StandardMaterial3D.new()
var subject:Node3D
var body:Node3D
var clothing:Dictionary={}
var active:=false

func _init() -> void:
	backing.albedo_color=Color("92b4c0")
	backing.metallic=.64
	backing.roughness=.18
	strip.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	strip.albedo_color=Color("ffefce")

func reset(area) -> void:
	_stop(true)
	panes.clear()
	lamps.clear()
	if area:bounds=Rect2(area.x*.5,area.y*.5,area.get("width",4)*.5,area.get("height",4)*.5)

func mount(mirror:Node3D,lamp:MeshInstance3D) -> void:
	lamp.material_override=strip
	lamps.append(lamp.global_position+Vector3.DOWN*.015)
	var face:=MeshInstance3D.new()
	var quad:=QuadMesh.new()
	quad.size=GLASS_SIZE
	quad.material=backing
	face.name="SilveredGlass"
	face.layers=MAIN_ONLY
	face.mesh=quad
	face.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mirror.add_child(face)
	panes.append(face)
	# Banks have one or two parallel sinks. Include the gap in the frustum,
	# then crop it away in each pane's UV transform.
	var left:=panes[0].global_position
	var right:=face.global_position
	surface=Transform3D(face.global_basis.orthonormalized(),(left+right)*.5)
	span=GLASS_SIZE*Vector2(face.global_basis.x.length(),face.global_basis.y.length())
	span.x+=left.distance_to(right)

func _stop(release:bool) -> void:
	if active:
		capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
		for pane in panes:
			if is_instance_valid(pane):pane.material_override=null
		active=false
	# A camera turn should not rebuild every piece of clothing or material.
	if is_instance_valid(body):body.hide()
	if not release:return
	if is_instance_valid(body):body.free()
	body=null
	clothing.clear()
	subject=null
	glass_materials.clear()
	if is_instance_valid(capture):capture.free()
	capture=null
	camera=null

func _allocate(view) -> void:
	capture=SubViewport.new()
	capture.name="VanityReflection"
	capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
	capture.gui_disable_input=true
	capture.positional_shadow_atlas_size=0
	capture.mesh_lod_threshold=1.
	# Preserve the physical aspect of the frustum at a minimum of 1080p.
	# A fixed bank size avoids reallocating GPU targets as the eye moves.
	capture.size=Vector2i((span*maxf(MIN_CAPTURE.x/span.x,MIN_CAPTURE.y/span.y)).round())
	# Inherit the floor's World3D. Only the clipped part of this room
	# is drawn. No copied scene, secondary shadows or recursive passes.
	view.viewport_3d.add_child(capture)
	camera=Camera3D.new()
	camera.cull_mask=1|REFLECTION_ONLY
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.environment=Environment.new()
	camera.environment.background_mode=Environment.BG_COLOR
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	capture.add_child(camera)
	camera.current=true
	for face in panes:
		var centre:=surface.basis.x.dot(face.global_position-surface.origin)
		var fraction:=GLASS_SIZE.x*face.global_basis.x.length()/span.x
		var glass:=StandardMaterial3D.new()
		glass.albedo_color=Color("161f22")
		glass.metallic=.94
		glass.roughness=.055
		glass.emission_enabled=true
		glass.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
		glass.emission=Color("eef6fc")
		glass.emission_texture=capture.get_texture()
		glass.uv1_scale=Vector3(-fraction,1.,1.)
		glass.uv1_offset=Vector3(.5-centre/span.x+fraction*.5,0.,0.)
		glass_materials.append(glass)

func _start(view) -> void:
	if not is_instance_valid(capture):_allocate(view)
	for i in panes.size():panes[i].material_override=glass_materials[i]
	active=true

func _visible(view,eye:Vector3) -> bool:
	var origin:=Vector2(eye.x,eye.z)
	var inside:=bounds.has_point(origin)
	if not inside:
		# The restroom's only opening is its west sliding door. Shut it
		# before checking individual panes, even when the wall is very thin.
		if origin.x>=bounds.position.x or view.washroom.opening<=0.:return false
	var planes:Array[Plane]=[]
	for face in panes:
		var center:=face.global_position
		if eye.distance_squared_to(center)>RANGE*RANGE or not face.is_visible_in_tree():continue
		# Clip the visible width to the open part of the door. A sliver of
		# mirror can remain in view even if its centre and corners are out.
		var across:=face.global_basis.x*(GLASS_SIZE.x*.5)
		var up:=face.global_basis.y*(GLASS_SIZE.y*.5)
		if not inside:
			var dx:=bounds.position.x-eye.x
			var gap:=.584*smoothstep(0.,1.,view.washroom.opening)
			var min_t:=-1.
			var max_t:=1.
			# Each jamb bounds the segment center + across*t. Retain
			# the interval where both offset + slope*t are nonpositive.
			for side in [-1.,1.]:
				var dz:float=view.washroom.door.global_position.z+side*gap-eye.z
				var offset:float=side*((center.z-eye.z)*dx-(center.x-eye.x)*dz)
				var slope:float=side*(across.z*dx-across.x*dz)
				if slope>0.:max_t=minf(max_t,-offset/slope)
				elif slope<0.:min_t=maxf(min_t,-offset/slope)
				elif offset>0.:max_t=-1.
			if min_t>=max_t:continue
			center+=across*((min_t+max_t)*.5)
			across*=(max_t-min_t)*.5
		if planes.is_empty():planes=view.lens.get_frustum()
		var visible:=true
		for plane in planes:
			if plane.distance_to(center)>absf(plane.normal.dot(across))+absf(plane.normal.dot(up)):
				visible=false
				break
		if visible:return true
	return false

# The first-person body is hidden. Reuse the dressed meshes and skin on a
# capture-only layer, keeping the main lens and carried props untouched.
func _reflect_player(view,eye:Vector3) -> void:
	var entry:Dictionary=view.actors.get(viewer_id,{})
	var actor:Node3D=entry.get("actor")
	if actor!=subject or not is_instance_valid(subject):
		if is_instance_valid(body):body.free()
		clothing.clear()
		subject=actor
		if not is_instance_valid(subject):return
		body=Node3D.new()
		body.name="ReflectedPlayer"
		view.room.add_child(body)
		for source:MeshInstance3D in subject.find_children("*","MeshInstance3D",true,false):
			var parent:Node3D=source
			while parent!=subject and parent.visible:parent=parent.get_parent_node_3d()
			if parent!=subject or not source.mesh:continue
			var part:=MeshInstance3D.new()
			part.layers=REFLECTION_ONLY
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.mesh=source.mesh
			part.material_override=source.material_override
			for i in source.get_surface_override_material_count():
				part.set_surface_override_material(i,source.get_surface_override_material(i))
			body.add_child(part)
			if source.skin and source.get_node_or_null(source.skeleton) is Skeleton3D:
				part.skin=source.skin
				part.skeleton=part.get_path_to(source.get_node(source.skeleton))
			clothing[source]=part
	body.visible=not subject.visible and not entry.has("seat")
	if not body.visible:return
	if subject.has_method("pose"):
		entry.actor.pose(1,entry.stride*TAU,smoothstep(0.,1.,entry.weight),sin(view.elapsed*2.6))
		# pose() resets the skeleton, including its arm targets. Reapply the
		# timed gesture on the shared skin before drawing the hidden worker.
		if entry.has("wash_until"):Wash.pose(entry.actor,view.ACTOR_SCALE,entry.wash_until)
	body.global_position=Vector3(eye.x,subject.global_position.y,eye.z)
	body.rotation.y=view.lens.rotation.y+PI
	body.scale=subject.global_basis.get_scale()
	var local:=subject.global_transform.affine_inverse()
	for source in clothing:
		if is_instance_valid(source):clothing[source].transform=local*source.global_transform
		else:clothing[source].visible=false

func update(view,_delta:float,enabled:bool) -> void:
	if panes.is_empty():return
	if not enabled or not view.eye_view or view.lens.projection!=Camera3D.PROJECTION_PERSPECTIVE:
		if active or is_instance_valid(capture):_stop(true)
		return
	var eye:Vector3=view.lens.global_position
	var local:=surface.inverse()*eye
	if not view.is_visible_in_tree() or local.z<.12 or not _visible(view,eye):
		if active:_stop(false)
		return
	if not active:_start(view)
	_reflect_player(view,eye)
	var env:Environment=view.lens.environment
	camera.environment.ambient_light_color=env.ambient_light_color
	camera.environment.ambient_light_energy=env.ambient_light_energy
	# The near plane is the mirror itself, so the wall behind the glass
	# cannot obscure its own image. Keep the camera parallel to the glass
	# and shift the frustum as the eye moves sideways, even at steep angles.
	camera.global_transform=surface*Transform3D(Basis(Vector3.UP,PI),Vector3(local.x,local.y,-local.z))
	camera.set_frustum(span.y,Vector2(local.x,-local.y),local.z,local.z+6.)
	# One request per visible game frame, including at high frame caps.
	# A paused or hidden room never leaves a second camera running.
	capture.render_target_update_mode=SubViewport.UPDATE_ONCE
