extends SceneTree
## Small, isolated timer fixture. No network calls, renderer, profile or save.
const Timers=preload("res://scripts/egg_timer.gd")
signal command_acknowledged(id:String,result:Dictionary)
signal command_rejected(id:String,message:String)
var realtime
var sound
var authenticated:=true
var clock_offset:=1234567
var current_shift_id:="shift"
var current_role_id:="cook"
var bootstrap:={"character":{"id":"local"}}
var commands:Array=[]
var rings:Array=[]

func send_command(kind:String,venue:String,payload:Dictionary) -> String:
	assert(venue==current_shift_id)
	commands.append({"kind":kind,"payload":payload})
	return str(commands.size())

func spatial(key:String,_room:Node3D,point:Vector3,_amount:float) -> void:
	assert(key=="timer")
	rings.append(point)

func play_effect(key:String) -> void:
	assert(key=="wind")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(5.).timeout.connect(quit.bind(1))
	realtime=self
	sound=self
	var stage:=Node3D.new()
	root.add_child(stage)
	var view:={"room":stage,"placed":{},"library":{"index":{"F008":{"footprint":[3,2]}}}}
	for id in ["first","second","basic"]:
		var model:=Node3D.new()
		stage.add_child(model)
		model.set_meta("model_key","F008")
		model.position.x=3.*view.placed.size()
		model.rotation.y=PI*.5*view.placed.size()
		model.scale.x=1.+.3*view.placed.size()
		view.placed[id]=model
	var now:=Time.get_ticks_msec()+clock_offset
	var second:={"worker":"peer","name":"Maya","grip":"other","windingAt":now-2000,"dueAt":now+31000}
	var data:={"shift":{"state":"open"},"restaurant":{},"kitchen":{"timers":[
		{"applianceId":"first","alarm":null},{"applianceId":"second","alarm":second}]}}
	var timers:=Timers.new()
	timers.refresh(self,view,data)
	assert(timers.dials.size()==2 and not view.placed.basic.get_child_count())
	assert(timers.dials.first.readout.text=="00:00" and timers.dials.second.readout.text=="00:31")
	var face:Node3D=timers.dials.second.face
	var normal:=face.global_basis.z.normalized()
	assert(timers.hit("second",face.global_position+normal,-normal))
	assert(not timers.hit("first",face.global_position+normal,-normal))
	timers.press("second")
	assert(not commands)
	timers.press("first")
	assert(commands[0].kind=="timer.wind" and commands[0].payload.applianceId=="first")
	timers.drag(-436)
	assert(timers.seconds==3600)
	timers.drag(148)
	timers.tick()
	assert(timers.dials.first.readout.text=="08:00" and timers.dials.second.readout.text=="00:31")
	timers.began-=2100
	timers.release(true)
	assert(commands[1].kind=="timer.set" and commands[1].payload.seconds==480)
	assert(commands[1].payload.grip==commands[0].payload.grip and commands[1].payload.applianceId=="first")
	var first:={"worker":"local","grip":commands[1].payload.grip,"dueAt":now+480000}
	command_acknowledged.emit("2",{"applianceId":"first","eggTimer":first})
	timers.press("first")
	assert(commands[2].kind=="timer.clear" and commands[2].payload.grip==first.grip)
	command_acknowledged.emit("3",{"applianceId":"first","eggTimer":null})
	timers.press("first")
	timers.drag(-15)
	timers.release(true)
	assert(commands[4].kind=="timer.clear")
	timers.press("first")
	command_rejected.emit("6","Busy")
	assert(timers.active=="")
	first.dueAt=now
	second.dueAt=now
	data.kitchen.timers[0].alarm=first
	timers.refresh(self,view,data)
	timers.refresh(self,view,data)
	assert(rings.size()==2 and rings.has(face.global_position))
	data.kitchen.timers=[]
	timers.refresh(self,view,data)
	await process_frame
	assert(timers.dials.is_empty() and not is_instance_valid(face))
	stage.queue_free()
	print("Physical station timers passed. Independent gestures, shared deadlines, separate alarms and removal.")
	quit()
