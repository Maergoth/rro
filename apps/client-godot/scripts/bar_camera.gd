extends "res://scripts/grill_camera.gd"
## Close working view of the mounted well. All active props use its local axes.
const Cup=preload("res://scripts/table_glass.gd")
const MAT:=Vector3(.04,.96,.16)
const JAR:=Vector3(.68,1.08,.10)
var _rig:Node3D
var _cup:Cup
var _stream:MeshInstance3D
var _mix:MeshInstance3D
var _jar:Node3D
var _shell:Array[MeshInstance3D]=[]
var _ice:Array[MeshInstance3D]=[]
var _bottle:Node3D
var _rest:=Transform3D.IDENTITY
var _source:=-1
var _training:=false

func begin_training(view:Control) -> void:
	_training=true
	_view=view
	_id="training"
	_elapsed=DURATION
	active=true
	update(0.)

func _part(geometry:PrimitiveMesh,tint:Color) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	var paint:=StandardMaterial3D.new()
	paint.albedo_color=tint
	paint.roughness=.25
	if tint.a<1.:paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	node.mesh=geometry
	node.material_override=paint
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig.add_child(node)
	return node

func _cylinder(radius:float) -> MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.bottom_radius=radius
	mesh.top_radius=radius
	mesh.radial_segments=16
	mesh.height=1.
	mesh.rings=1
	return _part(mesh,Color.WHITE)

func _install(model:Node3D) -> void:
	_rig=Node3D.new()
	model.add_child(_rig)
	_cup=Cup.new()
	_rig.add_child(_cup)
	_cup.position=MAT
	_jar=model.get_node_or_null("BlenderJar")
	_stream=_cylinder(.005)
	_mix=_cylinder(.066)
	_shell.clear()
	var jug:=CylinderMesh.new()
	jug.bottom_radius=.074
	jug.top_radius=.09
	jug.height=.2
	var wall:=_part(jug,Color("b1e4f636"))
	wall.position=JAR+Vector3.UP*.10
	_shell.append(wall)
	var rim:=TorusMesh.new()
	rim.inner_radius=.083
	rim.outer_radius=.092
	var lip:=_part(rim,Color("dbf3f9"))
	lip.position=JAR+Vector3.UP*.20
	_shell.append(lip)
	var handle:=TorusMesh.new()
	handle.inner_radius=.041
	handle.outer_radius=.056
	var ring:=_part(handle,Color("bde7f1"))
	ring.rotation.x=PI/2.
	ring.position=JAR+Vector3(.10,.1,0)
	_shell.append(ring)
	_ice.clear()
	for i in 8:
		var cube:=BoxMesh.new()
		cube.size=Vector3(.026,.022,.024)
		var piece:=_part(cube,Color("d8f6fce0"))
		piece.rotation=Vector3(.36*i,.68*i,.84*i)
		_ice.append(piece)
	clear()

func _stow() -> void:
	if is_instance_valid(_bottle):_bottle.transform=_rest
	_bottle=null
	_source=-1

func clear() -> void:
	_stow()
	if is_instance_valid(_cup):_cup.position=MAT
	if is_instance_valid(_jar):_jar.show()
	if not is_instance_valid(_rig):return
	for item in _rig.get_children():item.hide()

func update(delta:float) -> void:
	if not active:return
	if not is_instance_valid(_view) or not is_instance_valid(_view.placed.get(_id)):
		finish()
		return
	var model:Node3D=_view.placed[_id]
	if not is_instance_valid(_rig) or _rig.get_parent()!=model:
		if is_instance_valid(_rig):_rig.queue_free()
		_install(model)
	var lens:Camera3D=_view.lens
	var center:=model.to_global(Vector3(.015,1.065,.03))
	var aspect:=float(_view.viewport_3d.size.x)/maxf(1.,_view.viewport_3d.size.y)
	# Higher ranks gain real counter width. Keep the bottle grips, display
	# and blender between the ticket and recipe panels on those models.
	var span:=maxf(1.,model.global_basis.x.length())
	var distance:=maxf(1.38,3.28*span/aspect)/(2.*tan(deg_to_rad(22.)))
	var eye:=center+(model.global_basis.z.normalized()+Vector3.UP*.85).normalized()*distance
	var target:=Transform3D(Basis.IDENTITY,eye).looking_at(center,Vector3.UP)
	_elapsed=minf(DURATION,_elapsed+maxf(delta,0.))
	settled=_elapsed>=DURATION
	var t:=smoothstep(0.,DURATION,_elapsed)
	if not _training and (not settled or delta==0.):_clear_sightline(center)
	lens.fov=lerpf(_start_fov,44.,t)
	lens.global_transform=target if settled else _from.interpolate_with(target,t)
	lens.near=lerpf(.035,maxf(.035,distance-.79),smoothstep(.85,1.,t))
	if not _training:_light(lens)

func anchor(local:Vector3) -> Vector2:
	if not settled or not is_instance_valid(_rig):return OFFSCREEN
	return _view.get_global_transform_with_canvas()*_view.project_to_floor(_rig.to_global(local))

func bottle_at(index:int) -> Vector2:
	return anchor(Vector3(-.84+.135*index,1.15,-.12))

# Project the mouse onto a plane parallel to the camera, just in front of
# the counter. This also works with rotated wells and scaled subviewports.
func _lift(at:Vector2) -> Vector3:
	var pixel:Vector2=_view.get_global_transform_with_canvas().affine_inverse()*at
	pixel*=Vector2(_view.viewport_3d.size)/_view.size.max(Vector2.ONE)
	var lens:Camera3D=_view.lens
	return _rig.to_local(lens.project_position(pixel,lens.near+.34))

func carry_bottle(i:int,at:Vector2,aimed:bool,frozen:bool) -> void:
	if not is_instance_valid(_rig):return
	if i!=_source:
		_stow()
		_source=i
		_bottle=_rig.get_parent().get_node_or_null("Bottle"+str(i))
		if is_instance_valid(_bottle):_rest=_bottle.transform
	if not is_instance_valid(_bottle):return
	_bottle.rotation.z=-1.38 if aimed else -.38
	var target:=JAR if frozen else MAT
	_bottle.position=target+Vector3.UP*.33-_bottle.basis.y*.31 if aimed else _lift(at)-_bottle.basis.y*.13

func carry_glass(at:Vector2) -> void:
	if is_instance_valid(_cup):_cup.position=_lift(at)-Vector3.UP*.078 if at.is_finite() else MAT

func guest_anchor(ticket:Dictionary) -> Vector2:
	if not is_instance_valid(_view) or not ticket.has("partyId") or not _view.diners:return OFFSCREEN
	var guest:Dictionary=_view.diners.guests.get("%s/%d"%[ticket.partyId,int(ticket.seat)-1],{})
	if not guest or not is_instance_valid(guest.actor):return OFFSCREEN
	var point:Vector3=guest.actor.global_position+Vector3.UP*1.12
	if _view.lens.is_position_behind(point):return OFFSCREEN
	return _view.get_global_transform_with_canvas()*_view.project_to_floor(point)

func paint(drink:Dictionary,amount:float,source:int,stream_color:Color,blend:float,spinning:bool,finished:bool) -> void:
	if not is_instance_valid(_rig):return
	var frozen:=int(drink.get("blendMs",0))>0
	var in_jar:=frozen and not finished
	if is_instance_valid(_jar):_jar.visible=not in_jar
	for shell in _shell:shell.visible=in_jar
	var target:=JAR if in_jar else MAT
	var fill:=clampf(amount,0.,1.)
	_cup.visible=not in_jar
	if _cup.visible:_cup.fill_bar(drink,clampi(ceili(fill*6.),0,6),_view.serving_trays)
	_mix.visible=in_jar and fill>0.
	if _mix.visible:
		_mix.scale.y=.125*fill+.035*blend
		_mix.position=JAR+Vector3.UP*(_mix.scale.y*.5+.005)
		_mix.material_override.albedo_color=Color(str(drink.color)).lightened(blend*.16)
	var clock:=Time.get_ticks_msec()*.001
	for i in _ice.size():
		var cube:=_ice[i]
		cube.visible=in_jar and blend<.98
		if not cube.visible:continue
		var angle:=i*2.4+(clock*18. if spinning else 0.)
		var h:=.026+.12*fill+.018*(i%2)
		if spinning:h+=.012*sin(clock*28.+angle)
		cube.position=JAR+Vector3(cos(angle)*.036,h,sin(angle)*.036)
		cube.scale=Vector3.ONE*(1.-blend*.9)
	_stream.visible=source>=0
	if source!=_source:
		_stow()
		_source=source
		if source>=0:
			_bottle=_rig.get_parent().get_node_or_null("Bottle"+str(source))
			if is_instance_valid(_bottle):_rest=_bottle.transform
	if not _stream.visible:return
	var lip:=target+Vector3.UP*.315
	if is_instance_valid(_bottle):
		_bottle.rotation.z=-2.1
		_bottle.position=lip-_bottle.basis.y*.31
	var height:=.315-.13*fill
	_stream.scale.y=height
	_stream.position=lip-Vector3.UP*height*.5
	_stream.material_override.albedo_color=stream_color.lightened(.14)

func finish() -> void:
	clear()
	if is_instance_valid(_rig):_rig.queue_free()
	if _training:
		active=false
		_view=null
		return
	super.finish()
