extends "res://scripts/grill_camera.gd"
## Close working view of the mounted well. All active props use its local axes.
const Cup=preload("res://scripts/table_glass.gd")
const Glass=preload("res://scripts/bar_glass.gd")
const MAT:=Vector3(.04,.96,.16)
const JAR:=Vector3(.68,1.08,.10)
const NECK:=.31
const DROP:=.11
var rim:=MAT
var radius:=.04
var landing:=Vector3.ZERO
var _bottom:=.01
var _rig:Node3D
var _cup:Cup
var _shell:MeshInstance3D
var _source_pad:Cup
var _source_id:=""
var _source_layers:=0
var _preview:MeshInstance3D
var _over_sink:=false
var _tilt:=0.
var _hand:=Vector3.ZERO
var _height:=0.
var _stream:MeshInstance3D
var _mix:MeshInstance3D
const Optics=preload("res://scripts/bar_optics.gd")
var _jar:MeshInstance3D
var pitcher:=preload("res://scripts/bar_pitcher.gd").new()
var _ice:Array[MeshInstance3D]=[]
var implements:=preload("res://scripts/bar_implements.gd").new()
var _mix_info:Dictionary={}
var _mix_level:=0
var _jar_selected:=false
var _crushed:=0.
var _bottle:Node3D
var _rest:=Transform3D.IDENTITY
var _source:=-1
var motion:=preload("res://scripts/bar_bottle_motion.gd").new()
var _missing:Node3D
var _grip_clearance:=0.
var _training:=false
var _seat_offset:=0.
var _serving_offset:=0.

# Only bodies between the bartender and the work surface obscure the well.
# Diners alongside or beyond it stay visible as actual drop targets.
func _clear_sightline(center:Vector3) -> void:
	_clear_counter(_rig)
	for group:Dictionary in [_view.actors,_view.coworkers.crew,_view.diners.guests]:
		for key in group:
			var body:Node3D=group[key].actor
			if not is_instance_valid(body) or body.global_position.distance_squared_to(center)>=5.:continue
			var point:=_rig.to_local(body.global_position)
			if point.z>0. and absf(point.x)<.99:_hide(body)

func follow_seat(point:Vector3) -> void:
	_serving_offset=0.
	if not point.is_finite():return
	var side:=_rig.to_local(point).x
	if absf(side)>2.45:return
	_serving_offset=clampf((side+.1)*.5,-.8,1.1) if absf(side)>1. else 0.

func framing() -> bool:
	return _seat_offset!=_serving_offset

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
	pitcher.reset()
	motion.setup(model)
	_rig=Node3D.new()
	model.add_child(_rig)
	_cup=Cup.new()
	_rig.add_child(_cup)
	_cup.position=MAT
	_shell=MeshInstance3D.new()
	_shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cup.add_child(_shell)
	_jar=model.get_node_or_null("BlenderJar")
	implements.install(_view,model,_cup,rim,radius)
	_stream=_cylinder(.005)
	_mix=_cylinder(.066)
	_ice.clear()
	for i in 8:
		var piece:=MeshInstance3D.new()
		piece.mesh=Optics.ice_chip()
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rig.add_child(piece)
		piece.rotation=Vector3(.36*i,.68*i,.84*i)
		_ice.append(piece)
	clear()

func _stow() -> void:
	if is_instance_valid(_bottle):_bottle.transform=_rest
	if is_instance_valid(_stream):_stream.hide()
	_bottle=null
	_source=-1
	motion.reset()

func shatter() -> void:
	_missing=_bottle
	_missing.hide()
	_stow()

func replace_bottle() -> void:
	if is_instance_valid(_missing):_missing.show()
	_missing=null

func _lid(closed:bool) -> void:
	if not is_instance_valid(_jar):return
	var assembly:Mesh=_jar.get_meta("closed_jar" if closed else "open_jar")
	if _jar.mesh!=assembly:_jar.mesh=assembly

func clear() -> void:
	carry_glass(Vector2.INF)
	implements.clear()
	_mix_info={}
	_mix_level=0
	_jar_selected=false
	_stow()
	replace_bottle()
	_lid(true)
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
	if pitcher.elapsed>=0.:pitcher.update(delta)
	if _source_id and (not is_instance_valid(_source_pad) or not _source_pad.visible or _source_pad.get_meta("glass_id","")!=_source_id):
		carry_glass(Vector2.INF)
	if _over_sink or _tilt>0.:
		_tilt=move_toward(_tilt,1. if _over_sink else 0.,delta*6.)
		_hand_pose()
	if implements.returning or implements.draining:
		var masked:bool=implements.hiding_contents
		implements.update(delta,Color(_mix_info.get("color","ffffff")))
		if masked!=implements.hiding_contents:_fill_cup()
		_refresh_chips()
	var lens:Camera3D=_view.lens
	_seat_offset=move_toward(_seat_offset,_serving_offset,maxf(delta,0.)*3.8)
	var center:=model.to_global(Vector3(.015+_seat_offset,1.065,.03))
	var aspect:=float(_view.viewport_3d.size.x)/maxf(1.,_view.viewport_3d.size.y)
	# Higher ranks gain real counter width. Keep the bottle grips, display
	# and blender between the ticket and recipe panels on those models.
	var span:=maxf(1.,model.global_basis.x.length())
	var distance:=maxf(1.38,(3.28+maxf(0.,-_seat_offset*3.4)+maxf(0.,_seat_offset-.65)*3.2)*span/aspect)/(2.*tan(deg_to_rad(22.)))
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

func prepare(recipe:Dictionary) -> void:
	if recipe.blendMs:
		rim=JAR+Vector3.UP*.2
		radius=.083
		_bottom=JAR.y+.005
	else:
		var profile:=Glass.vessel(recipe)
		rim=MAT+Vector3.UP*profile.h
		radius=profile.w
		_bottom=MAT.y+profile.bottom
	implements.opening=rim
	implements.radius=radius

func tool_at(kind:String) -> Vector2:
	return implements.tool_at(kind) if settled else OFFSCREEN

func on_tool(kind:String,at:Vector2) -> bool:
	return settled and implements.on_tool(kind,at)

func carry_tool(kind:String,at:Vector2,loaded:=false,tilt:=0.,engaged:=false) -> void:
	var masked:bool=implements.hiding_contents
	implements.carry_tool(kind,at,loaded,tilt,engaged)
	if masked!=implements.hiding_contents:_fill_cup()

func release_tool(kind:String,success:=false) -> void:
	implements.release_tool(kind,success)

func set_ice(units:int) -> void:
	implements.set_ice(units)
	_refresh_chips()

func _refresh_chips() -> void:
	var n:=mini(8,4*implements.deposited()) if _jar_selected and _crushed<.98 else 0
	for i in _ice.size():_ice[i].visible=i<n

func _fill_cup() -> void:
	if not _mix_info or not is_instance_valid(_cup) or not _cup.visible:return
	_cup.fill_bar(_mix_info,0 if implements.hiding_contents else _mix_level,_view.serving_trays)
	_shell.mesh=Glass.shell(_mix_info.get("glass","tall"))

func bottle_at(index:int,at:=Vector3(0,.11,0),resting:=true) -> Vector2:
	var item:=_rig.get_parent().get_node_or_null("Bottle"+str(index)) as Node3D
	if not item:return OFFSCREEN
	var rest:=_rest if resting and item==_bottle else item.transform
	return anchor(rest*at)

# Project the mouse onto a plane parallel to the camera, just in front of
# the counter. This also works with rotated wells and scaled subviewports.
func _lift(at:Vector2) -> Vector3:
	var pixel:Vector2=_view.get_global_transform_with_canvas().affine_inverse()*at
	pixel*=Vector2(_view.viewport_3d.size)/_view.size.max(Vector2.ONE)
	var lens:Camera3D=_view.lens
	return _rig.to_local(lens.project_position(pixel,lens.near+.34))

# Aim through the pointer on the horizontal plane of the actual opening.
# A rotated well or differently scaled viewport uses the same local radius.
func _impact(at:Vector2,height:float=rim.y) -> Vector3:
	var pixel:Vector2=_view.get_global_transform_with_canvas().affine_inverse()*at
	pixel*=Vector2(_view.viewport_3d.size)/_view.size.max(Vector2.ONE)
	var lens:Camera3D=_view.lens
	var start:=_rig.to_local(lens.project_ray_origin(pixel))
	var ray:=_rig.global_basis.inverse()*lens.project_ray_normal(pixel)
	if ray.y>=-.001:return Vector3.INF
	return start+ray*((height-start.y)/ray.y)

func carry_bottle(i:int,at:Vector2,lift:float,pouring:bool,clearance:=0.,hand_distance:=0.) -> bool:
	if not is_instance_valid(_rig):return false
	if i!=_source:
		_stow()
		_source=i
		_bottle=_rig.get_parent().get_node_or_null("Bottle"+str(i))
		if is_instance_valid(_bottle):
			_rest=_bottle.transform
			# A grab at the cap starts higher on the screen. Keep it at
			# the same depth as a label grab on pickup and return.
			_grip_clearance=clampf((_rest.origin.z+.11-_impact(at,_rest.origin.y+.20).z)*.9,0.,.24)
	if not is_instance_valid(_bottle):return false
	landing=_impact(at)
	if not landing.is_finite():return false
	# Draw the bottle out of its slot before tilting. The reverse path
	# straightens it in front of the row before it settles into place.
	var lane:=_rest.origin.z+.125
	var upright:=_rest.translated(Vector3(0,clearance,.125*smoothstep(0.,.20,lift)))
	var tilt:=smoothstep(.20,1.,lift)
	var aimed:=lift>=1. and landing.distance_squared_to(rim)<=radius*radius
	var axis:=Basis(Vector3.BACK,-2.1 if pouring and aimed else -1.47*tilt)
	var spout:=landing+Vector3.UP*DROP
	# The shoulder plane is independent of glass height. Reaching back
	# into the row can hit a neighbour in either a tall or short recipe.
	var reach:=_impact(at,_rest.origin.y+.20+_grip_clearance)
	var push:=1.-smoothstep(_rest.origin.z,lane,reach.z)
	if not motion.rack.is_empty():push*=1.-smoothstep(motion.rack[-1].x+.34,motion.rack[-1].x+.54,reach.x)
	spout.z=maxf(lane,spout.z)
	spout=spout.lerp(reach,push)
	var goal:=Transform3D(axis,upright.origin.lerp(spout-axis.y*NECK,tilt))
	var start:=_bottle.transform
	var in_slot:=is_zero_approx(_bottle.rotation.z) and is_equal_approx(start.origin.x,_rest.origin.x)
	if in_slot and lift<=.2:
		_bottle.transform=goal
		return false
	if in_slot or lift<=.2:
		var gate:=upright
		gate.origin.z=lane
		if not in_slot:
			_bottle.transform=motion.move(i,start,gate,hand_distance)
			if motion.contact>=0:return false
			_bottle.transform=goal
			return false
		start=gate
	_bottle.transform=motion.move(i,start,goal,hand_distance)
	if motion.contact>=0:return false
	if pouring and aimed:_stream.position=spout-Vector3.UP*_stream.scale.y*.5
	return aimed

func carry_glass(at:Vector2,pad:=0) -> void:
	if not is_instance_valid(_cup):return
	if pad<=0 or not at.is_finite():
		if is_instance_valid(_source_pad):_source_pad.layers=_source_layers
		_source_id=""
		_source_pad=null
		if is_instance_valid(_preview):_preview.hide()
	if not at.is_finite():
		if pitcher.elapsed<0. and is_instance_valid(pitcher.body):pitcher.reset()
		_tilt=0.
		_over_sink=false
		_cup.transform=Transform3D(Basis.IDENTITY,MAT)
		return
	if pad>0 and not _source_id:
		# Keep the actual rail node, ticket and pickup target stationary.
		# Only hide its mesh while the hand carries an identical copy.
		var rail:Array=_rig.get_parent().get_meta("rail",[])
		if pad>rail.size() or not rail[pad-1].visible:return
		_source_pad=rail[pad-1]
		_source_id=_source_pad.get_meta("glass_id","")
		_source_layers=_source_pad.layers
		if not _source_id:return
		if not is_instance_valid(_preview):
			_preview=MeshInstance3D.new()
			_rig.add_child(_preview)
		_preview.mesh=_source_pad.mesh
		_preview.show()
		_source_pad.layers=0
	var jar:=_jar_selected and not _source_id
	if jar and pitcher.elapsed>=0.:pitcher.reset()
	if jar:pitcher.lift(_view.bar_art,_jar,_mix,_ice)
	_hand=_lift(at)-Vector3.UP*(0. if jar else .078)
	_over_sink=on_tool("sink",at)
	var glass:Cup=_source_pad if _source_id else _cup
	_height=pitcher.LIP if jar else glass.vessel.get("h",.16)
	_hand_pose()

func _hand_pose() -> void:
	var glass:MeshInstance3D=_preview if _source_id else _cup
	if pitcher.elapsed<0. and is_instance_valid(pitcher.body):glass=pitcher.body
	glass.transform=Transform3D(Basis.IDENTITY,_hand).interpolate_with(implements.tipped(_height,1.11),smoothstep(0.,1.,_tilt))

func drain_glass() -> void:
	if not is_instance_valid(_cup):return
	if _source_id:
		var drink:Dictionary=_view.bar_art.displayed.get(_source_pad,{})
		if drink.get("id")==_source_id:implements.drain_glass(drink,6)
	elif is_instance_valid(pitcher.body) and pitcher.elapsed<0.:
		pitcher.drain()
		implements.drain_glass(_mix_info,_mix_level,true)
	else:
		implements.drain_glass(_mix_info,_mix_level)
		_cup.hide()
	carry_glass(Vector2.INF)

func seat_point(ticket:Dictionary,parties:Array=[]) -> Vector3:
	if not is_instance_valid(_view) or not ticket.has("partyId") or not _view.diners:return Vector3.INF
	var guest:Dictionary=_view.diners.guests.get("%s/%d"%[ticket.partyId,int(ticket.seat)-1],{})
	var point:Vector3
	if is_instance_valid(guest.get("actor")):point=guest.actor.global_position+Vector3.UP*1.12
	else:
		var visitor:=""
		for party in parties:
			if party.id!=ticket.partyId:continue
			if ticket.seat==1 and party.get("guestCharacterId"):visitor=party.guestCharacterId
			for chair in party.get("guestSeats",[]):
				if chair.seat==ticket.seat:visitor=chair.characterId
			break
		var seat:Dictionary=_view.actors.get(visitor,{}).get("seat",{})
		if not is_instance_valid(seat.get("model")):return Vector3.INF
		point=_view.room.to_global(seat.aim.origin+Vector3.UP*1.12)
	return point

func guest_anchor(point:Vector3) -> Vector2:
	if not point.is_finite() or _view.lens.is_position_behind(point):return OFFSCREEN
	return _view.get_global_transform_with_canvas()*_view.project_to_floor(point)

func paint(drink:Dictionary,amount:float,source:int,stream_color:Color,blend:float,spinning:bool,finished:bool) -> void:
	if not is_instance_valid(_rig):return
	var frozen:=int(drink.get("blendMs",0))>0
	var in_jar:=frozen and not finished
	_lid(not in_jar or spinning or blend>=1.)
	var fill:=clampf(amount,0.,1.)
	_cup.visible=not in_jar
	_jar_selected=in_jar
	_crushed=blend
	# During preparation the movable scoop and camera own the ice.
	_mix_info=drink.merged({"iceScoops":2 if frozen and finished else 0},true)
	_mix_level=clampi(ceili(fill*6.),0,6)
	_fill_cup()
	if not in_jar:
		var profile:=Glass.vessel(drink)
		implements.level=lerpf(float(profile.bottom)+.011,float(profile.h)-.012,fill)
		implements.set_ice(implements.ice_units if not frozen else 0)
	_refresh_chips()
	_mix.visible=in_jar and fill>0.
	if _mix.visible:
		_mix.scale.y=.125*fill+.035*blend
		_mix.position=JAR+Vector3.UP*(_mix.scale.y*.5+.005)
		_mix.material_override.albedo_color=Color(str(drink.color)).lightened(blend*.16)
	var clock:=Time.get_ticks_msec()*.001
	for i in _ice.size():
		var cube:=_ice[i]
		if not in_jar:continue
		var angle:=i*2.4+(clock*18. if spinning else 0.)
		var h:=.026+.12*fill+.018*(i%2)
		if spinning:h+=.012*sin(clock*28.+angle)
		cube.position=JAR+Vector3(cos(angle)*.036,h,sin(angle)*.036)
		cube.scale=Vector3(.013,.011,.012)*(1.-blend*.9)
	_stream.visible=source>=0 and source==_source
	if not _stream.visible:return
	var lip:=landing+Vector3.UP*DROP
	var height:=lip.y-lerpf(_bottom,rim.y-.01,fill)
	_stream.scale.y=height
	_stream.position=lip-Vector3.UP*height*.5
	_stream.material_override.albedo_color=stream_color.lightened(.14)

func finish() -> void:
	clear()
	pitcher.reset()
	implements.finish()
	if is_instance_valid(_rig):_rig.queue_free()
	if _training:
		active=false
		_view=null
		return
	super.finish()
