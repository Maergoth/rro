extends RefCounted
## Both cameras operate the tools which live on this exact well. The
## horizontal aim plane, projected bin and handles follow any counter scale.
const Well=preload("res://scripts/bar_well.gd")
const Optics=preload("res://scripts/bar_optics.gd")
const Glass=preload("res://scripts/table_glass.gd")
const Profile=preload("res://scripts/bar_glass.gd")
const OFF:=Vector2(-9999,-9999)
const BIN:=AABB(Vector3(-.868,.956,.035),Vector3(.437,.081,.35))
const BOWL:=AABB(Vector3(-.049,-.034,-.049),Vector3(.098,.055,.105))
const GRIP:=AABB(Vector3(-.023,-.015,.04),Vector3(.046,.067,.16))
const TIN:=AABB(Vector3(-.048,-.121,-.048),Vector3(.096,.24,.096))
const DURATION:=.52
var model:Node3D
var scoop:MeshInstance3D
var shaker:MeshInstance3D
var cup:Node3D
var view
var opening:Vector3
var radius:float
var ice_units:=0
var cargo:MeshInstance3D
var cup_ice:MeshInstance3D
var stream:MeshInstance3D
var level:=.013
var hiding_contents:=false
var held:=""
var returning:=false
var success:=false
var elapsed:=0.
var release_pose:Transform3D
var draining:=false
var emptying:Glass
var runoff:MeshInstance3D
var _waste:Dictionary
var _started_full:=0
var _drain_elapsed:=0.
var _height:=0.
static var _load:ArrayMesh

static func _scoopful() -> ArrayMesh:
	if _load:return _load
	var batch:=SurfaceTool.new()
	for i in 5:
		var angle:=PI*.5*i+.3
		var p:=Vector3(cos(angle)*.017,0.,sin(angle)*.017) if i<4 else Vector3.UP*.015
		var basis:=Basis.from_euler(Vector3(.42*i,.67*i,.2*i))*Basis.from_scale(Vector3(.012,.01,.011))
		batch.append_from(Optics.ice_chip(),0,Transform3D(basis,p))
	batch.set_material(Optics.glass())
	_load=batch.commit()
	return _load

func _piece(parent:Node3D,mesh:Mesh) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	parent.add_child(node)
	node.mesh=mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.hide()
	return node

func install(room,well:Node3D,glass:Node3D,target:Vector3,width:float) -> void:
	finish()
	view=room
	model=well
	cup=glass
	opening=target
	radius=width
	scoop=well.get_node("IceScoop")
	shaker=well.get_node("CocktailShaker")
	cargo=_piece(model,_scoopful())
	cup_ice=_piece(cup,_scoopful())

func _ray(at:Vector2) -> Array[Vector3]:
	var local:Vector2=view.get_global_transform_with_canvas().affine_inverse()*at
	local*=Vector2(view.viewport_3d.size)/view.size.max(Vector2.ONE)
	var lens:Camera3D=view.lens
	return [model.to_local(lens.project_ray_origin(local)),model.global_basis.inverse()*lens.project_ray_normal(local)]

func _point(ray:Array[Vector3],height:float) -> Vector3:
	if ray[1].y>=-.0001:return Vector3.INF
	return ray[0]+ray[1]*((height-ray[0].y)/ray[1].y)

func tool_at(kind:String) -> Vector2:
	if not is_instance_valid(model):return OFF
	var p:Vector3
	match kind:
		"scoop":p=scoop.position
		"ice":p=BIN.get_center()
		"sink":p=Well.BASIN.get_center()
		"shaker":p=shaker.position
		"rim":p=opening
		_:return OFF
	return view.get_global_transform_with_canvas()*view.project_to_floor(model.to_global(p))

func on_tool(kind:String,at:Vector2) -> bool:
	if not is_instance_valid(model) or not at.is_finite():return false
	var ray:=_ray(at)
	match kind:
		"scoop":
			var origin:Vector3=ray[0]-scoop.position
			return BOWL.intersects_ray(origin,ray[1])!=null or GRIP.intersects_ray(origin,ray[1])!=null
		"ice":return BIN.intersects_ray(ray[0],ray[1])!=null
		"sink":return Well.BASIN.intersects_ray(ray[0],ray[1])!=null
		"shaker":return TIN.intersects_ray(ray[0]-shaker.position,ray[1])!=null
		"cup":
			var extent:=Vector3(radius+.004,(opening.y-cup.position.y)*.5,radius+.004)
			var bounds:=AABB(opening-Vector3(0,extent.y,0)-extent,extent*2.)
			return bounds.intersects_ray(ray[0],ray[1])!=null
		"rim":return _point(ray,opening.y).distance_to(opening)<=radius+.006
	return false

func _aim(kind:String) -> Transform3D:
	if kind=="shaker":
		var axis:=Basis(Vector3.BACK,2.17)
		return Transform3D(axis,opening+Vector3.UP*.078-axis.y*.118)
	return Transform3D(Basis(Vector3.RIGHT,-1.1),opening+Vector3(0,.106,.019))

func carry_tool(kind:String,at:Vector2,loaded:=false,tilt:=0.,engaged:=false) -> void:
	if not is_instance_valid(scoop) or kind not in ["scoop","shaker"] or not at.is_finite():return
	if returning or (held!="" and held!=kind):_reset_pose()
	var ray:=_ray(at)
	var scooping:=kind=="scoop" and BIN.intersects_ray(ray[0],ray[1])!=null
	var level_y:=1.023 if scooping else opening.y+(.13 if kind=="shaker" else .086)
	var p:=_point(ray,level_y)
	if not p.is_finite():return
	held=kind
	var roll:=clampf(tilt,-1.1,1.1)
	if kind=="scoop":
		scoop.transform=Transform3D(Basis(Vector3.BACK,roll),p)
		if loaded and on_tool("rim",at):
			scoop.position=opening+Vector3(0,.112,.032)
			scoop.rotation.x=-.26
		cargo.visible=loaded
		cargo.transform=scoop.transform
	else:
		shaker.transform=Transform3D(Basis(Vector3.BACK,roll),p)
		hiding_contents=engaged
		_refresh_ice()

func release_tool(kind:String,landed:=false) -> void:
	if held!=kind or returning or not is_instance_valid(scoop):return
	returning=true
	success=landed
	elapsed=0.
	release_pose=scoop.transform if held=="scoop" else shaker.transform
	if held=="shaker" and landed and not is_instance_valid(stream):stream=_stream()

func _stream() -> MeshInstance3D:
	var tube:=CylinderMesh.new()
	tube.top_radius=.004
	tube.bottom_radius=.003
	tube.height=1.
	tube.radial_segments=9
	tube.rings=0
	var line:=_piece(model,tube)
	var paint:=StandardMaterial3D.new()
	paint.roughness=.17
	line.material_override=paint
	return line

# Pivot around the lip, so both a stemmed coupe and a tall soda glass
# empty into the strainer without clipping the tap or the printer.
static func tipped(height:float,angle:float) -> Transform3D:
	var rotation:=Basis(Vector3.RIGHT,-angle)
	return Transform3D(rotation,Well.DRAIN+Vector3.UP*.279-rotation.y*height)

func drain_glass(info:Dictionary,amount:int,pitcher:=false) -> void:
	if not is_instance_valid(model) or not info:return
	if not is_instance_valid(emptying):
		emptying=Glass.new()
		model.add_child(emptying)
		emptying.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		runoff=_stream()
	_waste=info
	_height=Profile.vessel(info).h
	_started_full=amount
	runoff.material_override.albedo_color=Color(info.get("color","e6faff"))
	_drain_elapsed=0.
	draining=true
	emptying.visible=not pitcher
	_drain(0.)

func _drain(dt:float) -> void:
	_drain_elapsed+=dt
	if _drain_elapsed>=.46:
		runoff.hide()
		emptying.hide()
		draining=false
		return
	var flow:=smoothstep(.085,.355,_drain_elapsed)
	var fall:=smoothstep(.06,.16,_drain_elapsed)
	var end:=smoothstep(.35,.435,_drain_elapsed)
	emptying.transform=tipped(_height,1.11+smoothstep(0.,.17,_drain_elapsed)*1.26)
	if emptying.visible:emptying.fill_bar(_waste,ceili((1.-flow)*_started_full),view.serving_trays)
	runoff.visible=_started_full>0 and fall>end
	runoff.scale.y=maxf(.001,.279*(fall-end))
	runoff.position=Well.DRAIN+Vector3.UP*.279*(1.-(fall+end)*.5)

func set_ice(units:int) -> void:
	ice_units=maxi(units,0)
	_refresh_ice()

func deposited() -> int:
	var adding:=returning and success and held=="scoop" and is_instance_valid(cargo) and cargo.visible
	return maxi(0,ice_units-int(adding))

func _refresh_ice() -> void:
	if not is_instance_valid(cup_ice):return
	cup_ice.visible=deposited()>0 and not hiding_contents
	cup_ice.position.y=level
	cup_ice.scale=Vector3.ONE*minf(radius/.043,1.)

func update(dt:float,tint:=Color.WHITE) -> void:
	if draining and is_instance_valid(emptying):_drain(dt)
	if not returning or not is_instance_valid(scoop):return
	elapsed+=dt
	var actor:=scoop if held=="scoop" else shaker
	var rest:=Transform3D(Basis.IDENTITY,Well.SCOOP if held=="scoop" else Well.SHAKER)
	var goal:=_aim(held) if success else release_pose
	var pour_time:=.24 if success else 0.
	if success and elapsed<pour_time:
		actor.transform=release_pose.interpolate_with(goal,smoothstep(0.,.11,elapsed))
		if held=="scoop":
			var drop:=clampf((elapsed-.072)/.162,0.,1.)
			var end:=opening-Vector3.UP*.024
			cargo.position=actor.position.lerp(end,drop*drop)
			cargo.rotation.x=-2.5*drop
			cargo.visible=drop<1.
		else:
			stream.visible=elapsed>.085
			stream.material_override.albedo_color=tint
			stream.scale.y=.127
			stream.position=opening+Vector3.UP*.017
		return
	cargo.hide()
	if is_instance_valid(stream):stream.hide()
	hiding_contents=false
	_refresh_ice()
	var k:=smoothstep(pour_time,pour_time+DURATION-.24,elapsed)
	actor.transform=goal.interpolate_with(rest,k)
	actor.position.y+=sin(k*PI)*.124
	if k>=1.:_reset_pose()

func _reset_pose() -> void:
	if is_instance_valid(scoop):scoop.transform=Transform3D(Basis.IDENTITY,Well.SCOOP)
	if is_instance_valid(shaker):shaker.transform=Transform3D(Basis.IDENTITY,Well.SHAKER)
	if is_instance_valid(cargo):cargo.hide()
	if is_instance_valid(stream):stream.hide()
	held=""
	hiding_contents=false
	returning=false
	_refresh_ice()

func clear() -> void:
	ice_units=0
	_reset_pose()

func finish() -> void:
	clear()
	for item in [cargo,cup_ice,stream,emptying,runoff]:
		if is_instance_valid(item):item.queue_free()
	emptying=null
	runoff=null
	draining=false
	cargo=null
	cup_ice=null
	stream=null
	scoop=null
	shaker=null
	view=null
	model=null
	cup=null
