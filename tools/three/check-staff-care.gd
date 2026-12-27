extends SceneTree
## Step the real prediction code at 60 Hz without a clock or mouse.
const Motion=preload("res://scripts/movement.gd")
const HUD=preload("res://scripts/floor_hud.gd")
const Strip=preload("res://scripts/health_strip.gd")
class Api:
	var calls:=[]
	var reply:Callable
	func request_json(path,method,body,callback,_quiet):
		assert(path==Strip.PATH and method==HTTPClient.METHOD_POST)
		calls.append(body)
		reply=callback

class Host:
	var api:=Api.new()
	var bootstrap:={"character":{"id":"starter"}}
	var latest_snapshot:Dictionary
	var current_shift_id:="work"
	var current_floor=null
	var roster=null
	var title_screen=null
	var notice:=""
	var realtime=null
	func show_status(text):notice=text

class TestRoom:
	var motion:=Motion.new()

func _initialize() -> void:
	create_timer(9.).timeout.connect(quit.bind(1))
	run.call_deferred()

func run() -> void:
	var host:=Host.new()
	var room:=TestRoom.new()
	var motion:=room.motion
	var cells:=PackedByteArray()
	cells.resize(20*20)
	motion.map={"speed":4.8,"cells":cells,"width":20,"height":20,"boxes":[]}
	motion.position=Vector2(5,5)
	for i in 3600*60:
		motion.step(Vector2.RIGHT*(1.55 if i%120<60 else -1.55))
	assert(absf(motion.energy-90.)<.002)
	var before:=motion.energy
	for i in 1200:
		motion.step(Vector2.ZERO)
		motion.step(Vector2.RIGHT if i%2 else Vector2.LEFT)
	assert(motion.energy==before)
	motion.position=Vector2(.35,5)
	for i in 120:motion.step(Vector2.LEFT*1.55)
	assert(is_equal_approx(motion.energy,before))
	print("One hour sprint   ",100.-before," HP. Idle, walking and blocked movement cost zero.")
	var hud:=HUD.new()
	hud.game=host
	hud.room=room
	hud.add_child(hud.face_name)
	hud.add_child(hud.crew_caption)
	root.add_child(hud)
	hud.set_process(false)
	hud.hide()
	var strip:=Strip.new()
	root.add_child(strip)
	strip.setup(host)
	var v:={"physical":90.,"physicalMax":100,"mental":60.,"mentalMax":110,"physicalCost":0.,"mentalCost":0.,"firstAid":{"x":2.,"y":5.,"dx":1.,"dy":0.},"recoverySpot":null,"bodyAt":1,"exhausted":false}
	host.latest_snapshot={"vitals":v,"layout":{"walls":[]}}
	hud.data=host.latest_snapshot
	Strip.sync(host,hud.data)
	strip._process(.3)
	assert(strip.visible and strip.labels[0].text=="Physical  90 / 100" and strip.labels[1].text=="Mental  60 / 110")
	assert(strip.labels[0].position.x<strip.labels[1].position.x)
	assert(hud._care_action()=="")
	motion.position=Vector2(6.,5.)
	assert(hud._care_action()=="")
	motion.position=Vector2(3.,5.)
	assert(hud._care_action()=="first-aid")
	var live:=preload("res://scripts/realtime_client.gd").new()
	host.realtime=live
	v.careUntil=1798380446000
	assert(not hud._care_label("first-aid").begins_with("Next break"))
	host.latest_snapshot.serverTime=1798380513000
	assert(not hud._care_label("first-aid").begins_with("Next break"))
	v.careUntil=host.latest_snapshot.serverTime+60000
	hud.snapshot_ticks=Time.get_ticks_msec()
	assert(hud._care_label("first-aid")=="Next break in 60s")
	live.authenticated=true
	live.clock_offset=v.careUntil-Time.get_ticks_msec()-3000
	assert(hud._care_label("first-aid")=="Next break in 3s")
	host.realtime=null
	live.free()
	v.erase("careUntil")
	hud._request_care()
	hud._request_care()
	assert(host.api.calls==[{"action":"first-aid","shiftId":"work"}])
	host.api.reply.call(false,{"error":{"message":"Not in reach"}},409)
	assert(host.notice=="Not in reach" and not hud.care_pending and host.bootstrap.vitals.physical==90.)
	hud._request_care()
	var next:=v.merged({"physical":95.,"bodyAt":2},true)
	host.api.reply.call(true,{"vitals":next},200)
	assert(motion.energy==95. and host.bootstrap.vitals==next)
	motion.position=Vector2(11.,5.)
	for spot in ["walkIn","dumpster"]:
		next.recoverySpot=spot
		assert(hud._care_action()=="mental")
	hud._request_care()
	assert(host.api.calls.back().action=="mental")
	host.current_shift_id=""
	host.api.reply.call(true,{"vitals":v},200)
	assert(host.bootstrap.vitals==next and not hud.care_pending)
	Strip.sync(host,{"vitals":v})
	assert(host.bootstrap.vitals.bodyAt==2)
	hud.room=null
	hud.queue_free()
	strip.queue_free()
	await process_frame
	print("PASS first aid, mental break, duplicated input, rejection, shift exit and both HUD values")
	quit(0)
