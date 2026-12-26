extends SceneTree
const Buckets=preload("res://scripts/bar_buckets.gd")
class Link:
	signal command_acknowledged(id:String,result:Dictionary)
	signal command_rejected(id:String,message:String)
	var sends:Array=[]
	func send_command(action,shift,payload):
		assert(action=="bar.ice" and shift=="shift")
		sends.append(payload.duplicate())
		return str(sends.size())
	func ack(result):command_acknowledged.emit(str(sends.size()),result)
	func reject():command_rejected.emit(str(sends.size()),"Moved")
class Host:
	var realtime:=Link.new()
	var current_shift_id:="shift"
	var message:=""
	func show_status(msg):message=msg
class Lens:
	var lens:=Camera3D.new()
	var placed:={"one":Node3D.new()}
	var ice_machine:=preload("res://scripts/ice_machine.gd").new()
class HUD:
	var room:={"motion":{"position":Vector2.ONE}}
	var reachable:=true
	func _at_object(_id,_at,_range):return reachable

func _initialize() -> void:
	create_timer(6.).timeout.connect(quit.bind(1))
	verify.call_deferred()

func verify() -> void:
	var host:=Host.new()
	var hud:=HUD.new()
	var view:=Lens.new()
	var work:=Buckets.new()
	var rt:=host.realtime
	var lens:=view.lens
	root.add_child(lens)
	var well:Node3D=view.placed.one
	root.add_child(well)
	var dispenser=view.ice_machine
	dispenser.object_id="kitchen-ice"
	dispenser.unit=Node3D.new()
	root.add_child(dispenser.unit)
	dispenser.point=Vector3(5.,1.,0.)
	dispenser.tap=Vector3(6.,1.,0.)
	dispenser.bounds=AABB(dispenser.point-Vector3.ONE*.3,Vector3.ONE*.6)
	dispenser.tap_bounds=AABB(dispenser.tap-Vector3.ONE*.3,Vector3.ONE*.6)
	dispenser.drop=.25
	var bin:={"crackedAt":11,"hotLeft":3,"loadsLeft":3,"capacity":36,"remaining":0}
	var bar:={"ice":{"one":bin},"machineId":"kitchen-ice","pails":{}}
	work.setup(host,view)
	var position:=Vector2.ONE
	var aim:=func(p:Vector3):
		lens.position=p+Vector3(0,.56,1.2)
		lens.look_at(p)
		return work.update(hud,bar,true)
	assert("Glass in Ice" in aim.call(Buckets.SKULL.get_center()))
	hud.reachable=false
	assert(not aim.call(Buckets.BIN.get_center()))
	hud.reachable=true
	assert("hot water" in aim.call(dispenser.tap))
	assert(work.act(position))
	assert(work.act(position) and rt.sends.size()==1)
	rt.ack({"loadId":"bucket","durationMs":25000})
	assert(dispenser.unit.has_node("Flow"))
	assert("Cancel" in work.update(hud,bar,true))
	hud.room.motion.position=Vector2.ZERO
	work.update(hud,bar,true)
	assert(rt.sends.back().operation=="cancel" and not dispenser.unit.has_node("Flow"))
	hud.room.motion.position=position
	assert("hot water" in aim.call(dispenser.tap))
	work.act(position)
	rt.reject()
	assert(not work.job and host.message=="Moved")
	aim.call(dispenser.tap)
	work.act(position)
	work.sent_at-=10000
	work.update(hud,bar,true)
	assert(not work.job and not work.pending and "timed out" in host.message)
	rt.ack({"loadId":"late-ack","durationMs":25000})
	assert(not work.job and not dispenser.unit.has_node("Flow"))
	for n in 6:
		var hot:=n<3
		var kind:="hot" if hot else "ice"
		assert(kind in aim.call(dispenser.tap if hot else dispenser.point))
		assert(work.act(position))
		assert(rt.sends.back().operation==kind)
		rt.ack({"loadId":"fill","durationMs":25000 if hot else 20000})
		work.deadline=Time.get_ticks_msec()-1
		work.update(hud,bar,true)
		assert(rt.sends.back().loadId=="fill")
		rt.ack({"carryingPail":kind})
		well.rotation.y=n*PI*.5
		assert("Pour" in aim.call(well.transform*Buckets.BIN.get_center()))
		assert(work.model.visible and work.model.mesh.get_surface_count()==1)
		assert(work.act(position) and rt.sends.back().wellId=="one")
		rt.ack({"loadId":"pour","durationMs":20000})
		work.deadline=Time.get_ticks_msec()-1
		work.update(hud,bar,true)
		assert(rt.sends.back().loadId=="pour")
		if hot:bin.hotLeft-=1
		else:
			bin.loadsLeft-=1
			bin.remaining+=12
		if n==5:bin.crackedAt=0
		rt.ack({"poured":kind,"remaining":bin.remaining,"hotLeft":bin.hotLeft,"clean":n==5})
		assert(not work.held and not work.job)
	assert("36 / 36" in aim.call(well.transform*Buckets.BIN.get_center()))
	work.sync({"pails":{"worker":"hot"}},"worker")
	assert(work.held=="hot" and work.act(position,true))
	assert(rt.sends.back().operation=="drop")
	rt.ack({"dropped":true})
	assert(not work.held)
	work.clear()
	dispenser.unit.queue_free()
	lens.queue_free()
	well.queue_free()
	await process_frame
	print("Ice bucket checks passed. Aim, reach, interruptions, six trips, recovery and discard.")
	quit()
