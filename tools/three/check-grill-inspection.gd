extends SceneTree
## A deliberate check opens a usable ticket even when the legacy queue is hidden.
const Hud=preload("res://scripts/floor_hud.gd")
const Visit=preload("res://scripts/visit_note.gd")
const Floor=preload("res://scripts/restaurant_floor.gd")
var bootstrap:={"character":{"id":"self"}}
var current_floor=Floor.new()
var current_task_panel
var visit_note:=Visit.new()
var current_role_id:="cook"
var status:=""
var started:=""
var latest_snapshot:={"shift":{"state":"open"},"layout":{"walls":[],"walkToWork":true},
	"tasks":[],"serverTime":10,"parties":[{"id":"party","tableLabel":"T2"}],
	"kitchen":{"available":1,"capacity":2,"burners":[{"workerId":"other","workerName":"River","taskId":"order","slot":1}]}}

func _initialize() -> void:
	create_timer(8.).timeout.connect(quit.bind(1))
	run.call_deferred()

func show_status(value:String) -> void:status=value
func begin_activity(t:Dictionary) -> void:started=t.id
func reopen_grill(_id:String,_phase:int) -> void:pass

func run() -> void:
	root.add_child(current_floor)
	current_floor.size=Vector2(1280,720)
	current_floor.local_id="self"
	current_floor.motion.position=Vector2(2.5,2.5)
	current_floor.add_child(visit_note)
	visit_note.setup(self)
	var hud=Hud.new()
	current_floor.floor_hud=hud
	current_floor.add_child(hud)
	hud.add_child(hud.face_name) # This fixture bypasses the 3D room setup.
	hud.set_process(false)
	hud.size=current_floor.size
	hud.game=self
	hud.room=current_floor
	hud.equipment=Hud.FloorEquipment.new()
	hud.add_child(hud.crew_caption)
	hud.data=latest_snapshot
	var ticket:={"id":"order","claimedByCharacterId":"other","challengeKind":"sear","context":{"checkedTime":"12s left"},
		"phaseIndex":0,"label":"Steak","partyId":"party","ownerRoleId":"cook","stop":{"x":3.5,"y":2.5,"reach":2.8,"label":"the grill"}}
	var wall:={"edge":"west","x":3,"y":2,"openingType":"solid"}
	latest_snapshot.layout.walls=[wall]
	assert(not hud._reachable(Vector2(3.5,2.5),2.) and not hud.can_start(ticket))
	wall.openingType="window"
	assert(not hud.can_start(ticket))
	wall.openingType="door"
	assert(hud.can_start(ticket))
	assert(not hud._reachable(Vector2(6.,2.5),2.))
	latest_snapshot.tasks=[ticket]
	latest_snapshot.checkResult={"id":"read","taskId":"order","at":10,"message":"T2","spotId":"kitchen"}
	visit_note.update_state(latest_snapshot)
	assert(hud._reviewing() and visit_note.caption.text.contains("1 of 2 burners free"))
	visit_note.action.pressed.emit()
	assert(not hud._reviewing() and hud.picker)
	assert(hud.picker.find_children("*","Label",true,false).any(func(l):return l.text.contains("River on burner 1")))
	assert(started=="")
	hud._close_picker()
	ticket.claimedByCharacterId=null
	latest_snapshot.checkResult.id="next"
	visit_note.update_state(latest_snapshot)
	var event:=InputEventKey.new()
	event.pressed=true
	event.keycode=KEY_F
	hud._input(event)
	assert(hud.picker and not hud._reviewing())
	for b in hud.picker.find_children("*","Button",true,false):
		if b.text.contains("Start cooking"):b.pressed.emit()
	assert(started=="order" and not hud.picker)
	latest_snapshot.tasks=[]
	latest_snapshot.checkResult.id="gone"
	visit_note.update_state(latest_snapshot)
	visit_note.action.pressed.emit()
	assert(status.contains("already handled"))
	var party:Dictionary=latest_snapshot.parties.front()
	party.refunds=[]
	for seat in range(1,13):party.refunds.append("Seat %d refused the garden salad after 30 min · Refunded"%seat)
	latest_snapshot.checkResult={"id":"table","at":10,"message":"Checking on guests","spotId":"party"}
	visit_note.update_state(latest_snapshot)
	assert(visit_note.refunds.visible and visit_note.refunds.text.begins_with("Seat 12"))
	assert(visit_note.refunds.text.ends_with("+ 9 earlier refunds") and visit_note.size.y>120)
	party.refunds.append("Seat 13 refused water after 30 min · Refunded")
	visit_note.update_state(latest_snapshot)
	assert(not visit_note.refunds.text.contains("Seat 13"))
	latest_snapshot.checkResult=latest_snapshot.checkResult.merged({"id":"again"},true)
	visit_note.update_state(latest_snapshot)
	assert(visit_note.refunds.text.begins_with("Seat 13"))
	latest_snapshot.checkResult={"id":"grill","at":10,"message":"Grill","spotId":"kitchen"}
	visit_note.update_state(latest_snapshot)
	assert(not visit_note.refunds.visible)
	print("Wall, window, doorway, distance, burner owner, manual claim, stale inspection and table refunds passed.")
	quit()
