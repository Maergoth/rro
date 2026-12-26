extends "res://scripts/service_props.gd"
## Local aim, carried pail and timed work. Only starts, completions and
## interruptions travel to the shared well. The floor owns this controller.
const BIN:=AABB(Vector3(-.92,.93,-.007),Vector3(.544,.20,.442))
const SKULL:=AABB(Vector3(-.785,1.21,.09),Vector3(.27,.30,.24))
var game
var view
var pending:=""
var sent_at:=0
var held:=""
var aimed:={}
var job:={}
var started:=0
var deadline:=0
var origin:=Vector2.ZERO
var model:MeshInstance3D
var last_held:=""

func setup(host,room_view) -> void:
	game=host
	view=room_view
	if host.realtime.has_signal("command_acknowledged"):
		host.realtime.command_acknowledged.connect(_ack)
		host.realtime.command_rejected.connect(_reject)

func sync(bar:Dictionary,who:String) -> void:
	held=bar.get("pails",{}).get(who,"")

func _send(payload:Dictionary) -> String:
	sent_at=Time.get_ticks_msec()
	return game.realtime.send_command("bar.ice",game.current_shift_id,payload)

func reset(cancel:=false) -> void:
	if job and job.operation=="hot" and is_instance_valid(view):view.ice_machine.stop_tap()
	if cancel and job.get("loadId") and not pending:_send({"operation":"cancel","loadId":job.loadId})
	pending=""
	job={}
	aimed={}
	deadline=0

func clear() -> void:
	reset(true)
	if is_instance_valid(model):model.queue_free()
	model=null
	last_held=""

func _ack(id:String,result:Dictionary) -> void:
	if not pending or pending!=id:return
	pending=""
	if result.get("loadId"):
		job.loadId=result.loadId
		started=Time.get_ticks_msec()
		deadline=started+int(result.durationMs)+50
		if job.operation=="hot":view.ice_machine.run_tap(float(result.durationMs)*.001)
		return
	reset()
	held=result.get("carryingPail","")
	if held:game.show_status("Bucket filled. Carry it to the ice well.")
	elif result.has("poured"):
		if result.hotLeft:game.show_status("Glass in Ice · %d more hot water loads"%result.hotLeft)
		elif not result.clean:game.show_status("Ice cleared · Fill at the kitchen ice machine.")
		else:game.show_status("Ice well ready · %d portions"%result.remaining)
	elif result.get("dropped"):game.show_status("Bucket emptied.")

func _reject(id:String,message:String) -> void:
	if pending and pending==id:
		reset()
		game.show_status(message)

func act(position:Vector2,discard:=false) -> bool:
	if discard and not held and not job:return false
	if pending:return true
	if job:
		reset(true)
		game.show_status("Bucket work stopped.")
		return true
	if discard:job={"operation":"drop"}
	elif aimed:job=aimed.duplicate()
	elif held:
		game.show_status("Aim at a well to pour or right-click to empty the bucket.")
		return true
	else:return false
	origin=position
	pending=_send(job)
	return true

func _pail(kind:String) -> Mesh:
	if meshes.has(kind):return meshes[kind]
	_start()
	_part("tumbler",Vector3.ZERO,Vector3(.123,.104,.123),"327783")
	_part("tumbler",Vector3.UP*.025,Vector3(.126,.083,.126),"41939b")
	for height in [-.096,-.057,.083,.109]:
		var r:float=.128 if height>0 else .107
		_part("rim",Vector3.UP*height,Vector3(r,.075,r),"d8e4db" if height>.09 else "91a7ad")
	for side in [-1.,1.]:
		_part("button",Vector3(.124*side,.069,0.),Vector3(.016,.012,.016),"edac4b",Vector3(0,0,PI/2.))
		_part("disk",Vector3(.115*side,.142,.011),Vector3(.0045,.078,.0045),"c8d9da",Vector3(.14,0,.30*side))
	_part("disk",Vector3(0,.215,.022),Vector3(.005,.098,.005),"c8d9da",Vector3(0,0,PI/2.))
	_part("disk",Vector3(0,.215,.022),Vector3(.011,.054,.011),"f3ad4a",Vector3(0,0,PI/2.))
	_part("disk",Vector3.UP*.109,Vector3(.119,.002,.119),"6fbdc6" if kind=="hot" else "99d7ee")
	if kind=="hot":
		for i in 6:
			_part("rim",Vector3(.085*cos(i),.112,.085*sin(i)),Vector3(.007+i*.002,.009,.007+i*.002),"dbf4e9")
	else:
		for i in 16:
			var d:=sqrt(float(i))*.024
			_part("box",Vector3(d*cos(i*2.4),.12-d*.08,d*sin(i*2.4)),Vector3(.019,.016,.019),
				["d2f1ff","a5def4","e3fafb"][i%3],Vector3(i*.13,i*.62,i*.4))
	return _textured(kind,"glazed")

func _show_bucket(lens:Camera3D,show:bool,now:int) -> void:
	if not held or not show:
		if is_instance_valid(model):model.hide()
		return
	if not is_instance_valid(model):
		model=MeshInstance3D.new()
		model.name="CarriedIcePail"
		model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lens.add_child(model)
		last_held=""
	if held!=last_held:
		model.mesh=_pail(held)
		last_held=held
	model.show()
	var amount:=0.
	if deadline and job.get("operation")=="pour":
		amount=clampf(6.*float(now-started)/maxf(1.,deadline-started),0.,1.)
	model.position=Vector3(.263,-.275,-.506).lerp(Vector3(.148,-.127,-.50),amount)
	model.rotation=Vector3(-.19-amount*.8,-.35,.05+amount*.86)

func _aim(hud,bar:Dictionary,lens:Camera3D) -> String:
	var eye:=lens.position
	var ray:Vector3=-lens.basis.z
	for id in bar.ice:
		var station:Node3D=view.placed.get(id)
		if not is_instance_valid(station) or station.position.distance_squared_to(eye)>16.:continue
		var state:Dictionary=bar.ice[id]
		var frame:=station.transform
		var box:=frame*BIN
		if box.intersects_ray(eye,ray)==null and (not state.crackedAt or (frame*SKULL).intersects_ray(eye,ray)==null):continue
		var at:=box.get_center()
		if not hud._at_object(id,Vector2(at.x,at.z)*2.,6.):continue
		var danger:="Glass in Ice   ·   " if state.crackedAt else ""
		if held and ((held=="hot" and state.hotLeft) or (held=="ice" and not state.hotLeft and state.loadsLeft)):
			aimed={"operation":"pour","wellId":id}
			return danger+("E   Pour hot water" if held=="hot" else "E   Pour ice")
		if not bar.get("machineId") and state.loadsLeft:return danger+"Clear floor space in the kitchen for the ice machine."
		if state.hotLeft:return danger+"Hot tap on the ice machine   ·   %d left"%state.hotLeft
		if state.crackedAt or not state.remaining:return danger+"Ice from the machine   ·   %d left"%state.loadsLeft
		return "Ice   ·   %d / %d   ·   E   Work bar"%[state.remaining,state.capacity]
	if held or not bar.get("machineId"):return ""
	var machine=view.ice_machine
	if machine.object_id!=bar.machineId:return ""
	var hot:bool=machine.tap_bounds.intersects_ray(eye,ray)!=null
	if not hot and machine.bounds.intersects_ray(eye,ray)==null:return ""
	var spot:Vector3=machine.tap if hot else machine.point
	if eye.distance_squared_to(spot)>10. or not hud._at_object(machine.object_id,Vector2(spot.x,spot.z)*2.,6.):return ""
	for state in bar.ice.values():
		if (hot and state.hotLeft) or (not hot and not state.hotLeft and state.loadsLeft):
			aimed={"operation":"hot" if hot else "ice","objectId":machine.object_id}
			return "E   Fill hot water bucket   ·   25s" if hot else "E   Collect ice   ·   20s"
	return "" if hot else "Ice machine   ·   No ice needed"

func update(hud,bar:Dictionary,allowed:bool) -> String:
	aimed={}
	if not bar.get("ice") and not job and not is_instance_valid(model):return ""
	var now:=Time.get_ticks_msec()
	if pending and now-sent_at>=10000:
		reset()
		game.show_status("Station timed out. Check your bucket before trying again.")
	_show_bucket(view.lens,allowed,now)
	if job and (not allowed or origin.distance_to(hud.room.motion.position)>.18) and not pending:
		reset(true)
		game.show_status("Bucket work interrupted. Stand still while filling or pouring.")
	if not allowed:return ""
	if pending:return "Bucket   ·   Waiting for the station"
	if deadline:
		if now>=deadline:pending=_send(job)
		var action:={"ice":"Collecting ice","hot":"Filling hot water","pour":"Pouring"}[job.operation] as String
		return "%s   ·   %ds   ·   E   Cancel"%[action,maxi(0,ceili((deadline-now)*.001))]
	var hint:=_aim(hud,bar,view.lens)
	if held:
		if not hint:hint="Hot water   ·   Carry to the well" if held=="hot" else "Ice bucket   ·   Carry to the well"
		hint+="   ·   Right-click to empty"
	return hint
