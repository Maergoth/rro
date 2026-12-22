extends "res://scripts/service_props.gd"
## A clock lives on a specific appliance. All employees see the same deadline.
const UI=preload("res://scripts/atlas_ui.gd")
const Grill=preload("res://scripts/world_grill.gd")
const WIND_MS:=2000
const FACE:=AABB(Vector3(-.167,-.075,-.028),Vector3(.334,.15,.095))
var game
var view
var dials:Dictionary={}
var offset:=0
var worker:=""
var manager:=false
var enabled:=false
var active:=""
var grip:=""
var began:=0
var distance:=0.
var seconds:=0
var trigger:=0
var pending:Dictionary={}

func _shell() -> Mesh:
	if meshes.has("timer"):return meshes.timer
	_start()
	_part("box",Vector3(0.,.026,-.045),Vector3(.12,.03,.036),"454e51")
	_part("box",Vector3.ZERO,Vector3(.155,.063,.026),"18525a")
	_part("box",Vector3(0.,0.,.026),Vector3(.149,.057,.008),"f4d79f")
	_part("box",Vector3(-.049,0.,.034),Vector3(.091,.04,.003),"102933")
	var axis:=Vector3(PI*.5,0.,0.)
	_part("disk",Vector3(.094,0.,.039),Vector3(.043,.006,.043),"853721",axis)
	_part("disk",Vector3(.094,0.,.053),Vector3(.035,.012,.035),"f66f43",axis)
	for i in 9:
		var angle:float=lerpf(-2.26,2.26,i/8.)
		_part("box",Vector3(.094+.049*sin(angle),.049*cos(angle),.035),Vector3(.0017,.003,.001),"3b5050",Vector3(0.,0.,-angle))
	return _textured("timer","resin")

func _mount(model:Node3D) -> Dictionary:
	var cells:Array=view.library.index[model.get_meta("model_key")].footprint
	var bracket:=Node3D.new()
	bracket.name="EggTimer"
	model.add_child(bracket)
	var burners:=Grill.capacity(model)
	var height:=1.02 if not burners else Grill.center(model).y-model.global_position.y-.025
	bracket.position=Vector3(cells[0]*.25-.18,height,cells[1]*.25+.028)
	# Counter width can change with the rank. Keep the clock the same size.
	bracket.scale=Vector3.ONE/model.scale
	var face:=MeshInstance3D.new()
	face.mesh=_shell()
	face.rotation.x=-.79
	bracket.add_child(face)
	var readout:=Label3D.new()
	readout.position=Vector3(-.049,0.,.039)
	readout.font=UI.font(840)
	readout.pixel_size=.00108
	readout.font_size=48
	readout.outline_size=0
	face.add_child(readout)
	var needle:=MeshInstance3D.new()
	if not meshes.has("needle"):
		_start()
		_part("box",Vector3(0.,.016,0.),Vector3(.0035,.013,.001),"fff3cc")
		_finish("needle")
	needle.mesh=meshes.needle
	needle.position=Vector3(.094,0.,.066)
	face.add_child(needle)
	return {"bracket":bracket,"face":face,"readout":readout,"needle":needle,"sounded":"","alarm":{}}

func refresh(host,iso,snapshot:Dictionary) -> void:
	var rows:Array=snapshot.get("kitchen",{}).get("timers",[])
	if not rows and not dials:return
	game=host
	view=iso
	worker=game.bootstrap.character.id
	manager=game.current_role_id=="manager" or snapshot.restaurant.get("ownerCharacterId")==worker
	enabled=snapshot.shift.state=="open" and not snapshot.get("vitals",{}).get("exhausted")
	offset=game.realtime.clock_offset if game.realtime.authenticated else int(snapshot.serverTime)-Time.get_ticks_msec()
	if not game.realtime.command_rejected.is_connected(_rejected):
		game.realtime.command_rejected.connect(_rejected)
		game.realtime.command_acknowledged.connect(_accepted)
	var live:Dictionary={}
	for row in rows:
		var id:String=row.applianceId
		var model:Node3D=view.placed.get(id)
		if not is_instance_valid(model):continue
		live[id]=true
		var prior:Dictionary=dials.get(id,{})
		if not prior or not is_instance_valid(prior.bracket) or prior.bracket.get_parent()!=model:
			if prior and is_instance_valid(prior.bracket):prior.bracket.queue_free()
			dials[id]=_mount(model)
		dials[id].alarm=row.alarm if row.alarm else {}
	for id in dials.keys():
		if live.has(id):continue
		if is_instance_valid(dials[id].bracket):dials[id].bracket.queue_free()
		dials.erase(id)
	if not enabled or not dials.has(active):active=""
	tick()

func _rejected(command:String,_message:String) -> void:
	if pending.get(command)==grip:active=""
	pending.erase(command)

func _accepted(command:String,result:Dictionary) -> void:
	if not pending.erase(command):return
	if dials.has(result.get("applianceId")):
		dials[result.applianceId].alarm=result.eggTimer if result.get("eggTimer") else {}

func hit(id:String,origin:Vector3,direction:Vector3) -> bool:
	if not enabled or not dials.has(id):return false
	var face:MeshInstance3D=dials[id].face
	if not is_instance_valid(face) or not face.is_visible_in_tree():return false
	var local:=face.global_transform.affine_inverse()
	return FACE.intersects_ray(local*origin,local.basis*direction)!=null

func title(id:String) -> String:
	var alarm:Dictionary=dials[id].alarm
	if active==id:return "Release to start" if seconds and Time.get_ticks_msec()-began>=WIND_MS else "Hold 2s and drag up"
	if alarm and (not alarm.dueAt or alarm.dueAt>Time.get_ticks_msec()+offset):
		return "Clear timer" if manager or alarm.worker==worker else "Timer   ·   "+str(alarm.name)
	return "Egg timer   ·   Hold 2s and drag up"

func _send(id:String,kind:String,token:String) -> void:
	var payload:={"applianceId":id,"grip":token}
	if kind=="timer.set":payload.seconds=seconds
	var command:String=game.realtime.send_command(kind,game.current_shift_id,payload)
	pending[command]=token

func press(id:String,key:=0) -> void:
	if active or not enabled or not dials.has(id):return
	var alarm:Dictionary=dials[id].alarm
	if alarm and (not alarm.dueAt or alarm.dueAt>Time.get_ticks_msec()+offset):
		if manager or alarm.worker==worker:_send(id,"timer.clear",alarm.grip)
		return
	active=id
	grip=Crypto.new().generate_random_bytes(12).hex_encode()
	began=Time.get_ticks_msec()
	trigger=key
	distance=0.
	seconds=0
	_send(id,"timer.wind",grip)

# Fine adjustments to a minute, then five seconds per detent up to ten
# minutes. A longer drag reaches an hour without crossing the screen.
static func wind(pixels:float) -> int:
	var tick:=clampi(roundi(pixels/2.),0,218)
	if tick<=60:return tick
	if tick<=168:return 60+(tick-60)*5
	return 600+(tick-168)*60

func drag(delta_y:float) -> void:
	distance=clampf(distance-delta_y,0.,436.)
	var next:=wind(distance)
	if next!=seconds:game.sound.play_effect("wind")
	seconds=next

func release(commit:bool) -> void:
	if not active:return
	var started:=commit and seconds>0 and Time.get_ticks_msec()-began>=WIND_MS
	_send(active,"timer.set" if started else "timer.clear",grip)
	active=""

func tick() -> void:
	var now:=Time.get_ticks_msec()
	var epoch:=now+offset
	if active and now-began>=29500:active=""
	for id in dials:
		var dial:Dictionary=dials[id]
		if not is_instance_valid(dial.face):continue
		var alarm:Dictionary=dial.alarm
		var due:=int(alarm.dueAt) if alarm.get("dueAt") else 0
		if alarm and (epoch>due+5000 if due else epoch>int(alarm.windingAt)+30000):
			dial.alarm={}
			alarm={}
			due=0
		var ringing:=due>0 and epoch>=due
		if ringing and dial.sounded!=alarm.grip:
			dial.sounded=alarm.grip
			game.sound.spatial("timer",view.room,view.room.to_local(dial.face.global_position),.48)
		var value:=seconds if id==active else maxi(0,ceili((due-epoch)*.001))
		var ready:bool=id==active and now-began>=WIND_MS and seconds>0
		var tint:=Color("ff7753") if ringing else Color("ffcb6a") if not ready and (id==active or (alarm and not due)) else Color("a4ffcf")
		var readout:Label3D=dial.readout
		if readout.modulate!=tint:readout.modulate=tint
		if dial.get("value")==value:continue
		dial.value=value
		readout.text="%02d:%02d"%[floori(value/60.),value%60]
		dial.needle.rotation.z=2.26-4.52*minf(1.,value/60.)
