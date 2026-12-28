extends SceneTree
const Greeting=preload("res://scripts/host_greeting.gd")
const Hinge=preload("res://scripts/host_door.gd")

class API:
	signal command_acknowledged(id:String,result:Dictionary)
	signal command_rejected(id:String,reason:String)
	var requests:Array=[]
	func send_command(name,shift,body):
		assert(name=="host.welcome" and shift=="now")
		requests.append(body)
		return str(requests.size())
	func confirm():
		var last:Dictionary=requests.back()
		command_acknowledged.emit(str(requests.size()),last.merged({"description":"Well done"}))
	func reject():command_rejected.emit(str(requests.size()),"Taken")
class Game:
	var realtime:=API.new()
	var current_shift_id:="now"
	func show_status(_message):pass
class View:
	var diners:={"guests":{}}
	var lens:=Camera3D.new()
	var room:=Node3D.new()
class HUD:
	var room:={"motion":{"position":Vector2(2.5,1.)},"iso":View.new()}
	var data:Dictionary
	var info:=Label.new()
	var size:=Vector2(1280,720)
func _initialize():
	create_timer(12.).timeout.connect(quit.bind(1))
	check_lobby.call_deferred()

func check_lobby():
	var hud:=HUD.new()
	var host:=Game.new()
	var events:=Greeting.new()
	var door:=Hinge.new()
	var view:View=hud.room.iso
	var customer:=Node3D.new()
	var party:={"id":"a","kind":"npc","state":"waiting","admittedAt":1000,"tableLabel":"T2"}
	var data:={"layout":{"entrance":{"x":2.5,"y":.5,"edge":"north"},"walls":[]},"serverTime":1000,
		"shift":{"hostVisits":[],"serviceMode":"open"},"parties":[party]}
	hud.data=data
	var lead:={"actor":customer,"path":[],"leaving":false,"sit":0.}
	view.diners.guests["a/0"]=lead
	root.add_child(view.room)
	view.room.add_child(customer)
	view.room.add_child(view.lens)
	root.add_child(hud.info)
	hud.info.position=Vector2(100,600)
	hud.info.size=Vector2(600,46)
	root.add_child(events)
	events.setup(host)
	var now:=Time.get_ticks_msec()+10000
	door.sync(view,data)
	assert(is_instance_valid(door.leaf))
	customer.position=Vector3(1.25,0,-.21)
	events.sync(data,"server",now)
	events.tick(hud,true,now)
	assert(not events.visible)
	events.sync(data,"host-busser",now)
	for n in 3:
		var rad:float=[15,10,5][n]*.3048
		# Host to actor is outside the requested distance.
		hud.room.motion.position.y=(rad+.12)*2.
		events.tick(hud,true,now)
		if n<2:assert(not events.visible)
		hud.room.motion.position.y=(rad-.35)*2.
		events.tick(hud,true,now)
		assert(events.visible and events.step==n)
		events.tick(hud,false,now)
		assert(not events.visible and not events.act(hud,now))
		events.tick(hud,true,now)
		assert(events.act(hud,now))
		assert(not events.act(hud,now))
		host.realtime.confirm()
		now+=500
	var row:={"id":"a","flags":7,"openedAt":1000}
	data.shift.hostVisits=[row]
	door.sync(view,data)
	door.tick(view,.5)
	assert(is_equal_approx(door.leaf.rotation.y,-1.36))
	data.serverTime=7000
	door.sync(view,data)
	door.tick(view,6.)
	assert(is_zero_approx(door.leaf.rotation.y))
	lead.sit=1.
	party.state="dining"
	customer.position=Vector3(1.25,3,2.)
	hud.room.motion.position=Vector2(2.5,6.)
	events.sync(data,"host-busser",now)
	events.tick(hud,true,now)
	assert(not events.visible)
	hud.room.motion.elevation=3.
	data.layout.site={"upper":[{"walls":[]}]}
	events.tick(hud,true,now)
	assert(events.visible and events.step==3)
	hud.room.motion.elevation=0.
	customer.position.y=0.
	events.sync(data,"host-busser",now)
	events.tick(hud,true,now)
	assert(events.step==3)
	hud.room.motion.position.y=14.
	assert(not events.act(hud,now))
	hud.room.motion.position.y=6.
	events.tick(hud,true,now)
	assert(events.act(hud,now))
	host.realtime.confirm()
	now+=1000
	row.flags=15
	row.leftAt=7200
	data.serverTime=7300
	data.parties=[]
	lead.leaving=true
	lead.sit=0.
	events.sync(data,"host-busser",now)
	hud.room.motion.position.y=2.
	customer.position=Vector3(1.25,0,.62)
	for n in [4,5,6]:
		events.tick(hud,true,now)
		assert(events.step==n and events.act(hud,now))
		host.realtime.confirm()
		now+=550
	events.tick(hud,true,now)
	assert(not events.visible)
	data.shift.hostVisits=[]
	party.state="waiting"
	party.id="b"
	lead.leaving=false
	data.parties=[party]
	view.diners.guests["b/0"]=lead
	events.sync(data,"host-busser",now)
	events.tick(hud,true,now)
	assert(events.visible)
	events.tick(hud,true,now+3100)
	assert(events.step==1)
	assert(events.act(hud,now+3100))
	host.realtime.reject()
	assert(not events.pending)
	events.sync(data,"host-busser",now+3500)
	events.tick(hud,true,now+3500)
	assert(events.step==1)
	events.sync(data,"host-busser",now+3600)
	data.parties=[]
	events.sync(data,"host-busser",now+3601)
	assert(not events.visible)
	var external:=Node3D.new()
	root.add_child(external)
	door.bind(external)
	door.tick(view,.3)
	assert(door.leaf==external and external.rotation.y<0.)
	external.queue_free()
	view.room.queue_free()
	hud.info.queue_free()
	events.queue_free()
	await process_frame
	print("Host prompts passed, both directions, smile, timing, blocked input, wrong role, stale party and shared hinge")
	quit()
