extends "res://scripts/fountain_camera.gd"
## Frame the actual dispenser and the rail in the same room. One glass
## follows the selected spout and moves onto the pad the player indicates.
const Art=preload("res://scripts/dispenser_art.gd")
var gun:=false
var implements:=preload("res://scripts/bar_implements.gd").new()
var _ice_view:=false
var ice_transition:=0.

var count:=4
var placing:=false
var pad:=-1
var transition:=0.
var offset:=Vector3.ZERO
var goal:=Vector3.ZERO
var aimed:=false
var held:=false

func show_ice(enabled:bool) -> void:
	_ice_view=enabled and gun

func clear_ice() -> void:
	implements.clear()
	show_ice(true)

func tool_at(kind:String) -> Vector2:
	return implements.tool_at(kind) if gun and settled else OFFSCREEN

func on_tool(kind:String,at:Vector2) -> bool:
	return gun and settled and implements.on_tool(kind,at)

func carry_tool(kind:String,at:Vector2,loaded:=false,tilt:=0.,engaged:=false) -> void:
	if gun:implements.carry_tool(kind,at,loaded,tilt,engaged)

func release_tool(kind:String,success:=false) -> void:
	implements.release_tool(kind,success)

func set_ice(units:int) -> void:
	implements.set_ice(units)

func drain_glass() -> void:
	if not gun or not is_instance_valid(cup):return
	implements.drain_glass({"drinkId":"soda","glass":"tall","iceScoops":implements.ice_units,
		"color":liquid.material_override.albedo_color.to_html(false)},clampi(ceili(liquid.scale.y*6./HEIGHT),0,6))

func aim_at(pixel:Vector2) -> void:
	if not gun or not active or not settled or not is_instance_valid(cup):return
	var model:Node3D=cup.get_parent()
	var local:Vector2=_view.get_global_transform_with_canvas().affine_inverse()*pixel
	local*=Vector2(_view.viewport_3d.size)/_view.size.max(Vector2.ONE)
	var lens:Camera3D=_view.lens
	var origin:=model.to_local(lens.project_ray_origin(local))
	var dir:=model.global_basis.inverse()*lens.project_ray_normal(local)
	# Intersect the real rim plane. The hose limits reach. A cursor
	# outside that reach must never clamp into an automatic hit.
	var rim:Vector3=Art.CUP+Vector3.UP*HEIGHT
	var p:=origin+dir*((rim.y-origin.y)/minf(dir.y,-.00001))
	aimed=p.distance_squared_to(rim)<.04*.04 and dir.y<-.00001
	goal=Vector3(clampf(p.x,.66,.94),1.245,clampf(p.z,.36,.46))-Art.GUN
	pose(goal)

func pose(delta_position:Vector3) -> void:
	if not is_instance_valid(cup) or offset==delta_position:return
	offset=delta_position
	Art.pose(cup.get_parent(),offset)

func dock() -> void:
	held=false
	aimed=false
	goal=Vector3.ZERO

func finish() -> void:
	implements.finish()
	_ice_view=false
	ice_transition=0.
	dock()
	pose(Vector3.ZERO)
	super.finish()

func rim() -> Vector2:
	return anchor(Art.CUP+Vector3.UP*HEIGHT)

func pour(ratio:float,color:Color,running:bool) -> void:
	fill(ratio/1.28,1./1.28,.036,color,running,ratio>1.06)
	if not gun or not is_instance_valid(cup):return
	# A stream starts at the moving nozzle. A missed stream runs down
	# to the drip mat beside the glass and never raises the waterline.
	implements.level=clampf(HEIGHT*ratio/1.28,.013,HEIGHT-.013)
	implements.set_ice(implements.ice_units)
	var start:Vector3=Art.GUN+offset-Vector3.UP*.066-cup.position
	var level:float=HEIGHT*clampf(ratio/1.28,0.,1.) if aimed else 0.
	stream.scale.y=maxf(.001,start.y-level)
	stream.position=Vector3(start.x,level+stream.scale.y*.5,start.z)

func update(delta:float) -> void:
	if not active:return
	if not is_instance_valid(_view) or not is_instance_valid(_view.placed.get(_id)):
		finish()
		return
	var model:Node3D=_view.placed[_id]
	if not is_instance_valid(cup):
		_glass(model)
		if gun:implements.install(_view,model,cup,Art.CUP+Vector3.UP*HEIGHT,.042)
	if gun:
		implements.update(delta)
		cup.visible=not implements.draining or held
		ice_transition=move_toward(ice_transition,1. if _ice_view and not placing else 0.,delta/.32)
	transition=move_toward(transition,1. if placing else 0.,delta/.3)
	var k:=smoothstep(0.,1.,transition)
	if gun and not held:pose(offset.move_toward(Vector3.ZERO,delta*1.65))
	var start:Vector3=Art.CUP if gun else Vector3(Art.spout_x(tap,count),BOTTOM,-.172)
	var end:=pad_pos(pad) if pad>=0 else Vector3(.39,1.12,-.086) if gun else Vector3(0,1.02,.02)
	if gun:
		# Lift clear of the printer and blender before crossing the rail.
		var across_counter:=smoothstep(.25,.80,k)
		cup.position=start.lerp(end,across_counter)
		cup.position.y=lerpf(start.y,1.36,smoothstep(.08,.40,k))-smoothstep(.73,1.,k)*(1.36-end.y)
	else:cup.position=start.lerp(end,k)+Vector3.UP*(sin(k*PI)*.18)
	var focus:Vector3=Art.CUP.lerp(Art.GUN,.50) if gun else Vector3(.191,1.25,-.16)
	var tray:=Vector3(.45,1.02,-.19) if gun else Vector3(0,.95,.235)
	var center:=model.to_global(focus.lerp(tray,k))
	var span:=lerpf(.55 if gun else .62,.87,k)
	var across:=lerpf(.54 if gun else .58,1.16,k)
	span=maxf(span,across*model.global_basis.x.length()*_view.size.y/maxf(1.,_view.size.x))
	var angle:=lerpf(.445 if gun else .12,1.27,k)
	if ice_transition>0.:
		# Pull back over the same counter so the well at the opposite end
		# and the gun's drip mat both remain visible throughout the drag.
		var ice_t:=smoothstep(0.,1.,ice_transition)
		center=center.lerp(model.to_global(Vector3(.08,1.045,.188)),ice_t)
		angle=lerpf(angle,.94,ice_t)
		var wide:float=2.53*model.global_basis.x.length()*_view.size.y/maxf(1.,_view.size.x)
		span=lerpf(span,maxf(.86,wide),ice_t)
	var axis:=model.global_basis.z.normalized()*cos(angle)+Vector3.UP*sin(angle)
	var aim:=Transform3D(Basis.IDENTITY,center+axis*span/(2.*tan(deg_to_rad(22.)))).looking_at(center,Vector3.UP)
	_elapsed=minf(DURATION,_elapsed+maxf(delta,0.))
	settled=_elapsed>=DURATION
	var lens:Camera3D=_view.lens
	var t:=smoothstep(0.,DURATION,_elapsed)
	lens.fov=lerpf(_start_fov,44.,t)
	lens.near=.012
	lens.global_transform=aim if settled else _from.interpolate_with(aim,t)
	_clear_counter(model)
	_clear_nearby(center)
	_light(lens)

func pad_pos(i:int) -> Vector3:
	return _view.bar_art._slot(i) if gun else Vector3(-.374+.217*(i%4),.924,.34-.2*(i>>2))

func anchor(p:Vector3) -> Vector2:
	if not active or not settled or not is_instance_valid(cup):return OFFSCREEN
	return _view.get_global_transform_with_canvas()*_view.project_to_floor(cup.get_parent().to_global(p))

func point(slot:int) -> Vector2:
	return anchor(Art.button(slot,count,gun))
