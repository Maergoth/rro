extends SceneTree
## Simulate a slow host claim, both reply orders, and a mouse held while opening.
const Round=preload("res://scripts/activity_round.gd")
var bootstrap:={"character":{"id":"host"}}
var latest_snapshot:={"version":7,"tasks":[]}
var current_shift_id:="shift"
var current_floor=preload("res://scripts/restaurant_floor.gd").new()
var current_task_panel
var activity_window
var realtime
var sent:=[]

func _initialize() -> void:
	realtime=self
	create_timer(8.).timeout.connect(quit.bind(1))
	run.call_deferred()

func send_command(action:String,_id:String,_payload:Dictionary) -> String:
	sent.append(action)
	return action+"-1"

func send_movement(_v:Vector2) -> void:pass

func run() -> void:
	root.add_child(current_floor)
	for receipt_first in [true,false]:
		sent.clear()
		latest_snapshot.version=7
		var table:={"table":"T3","guests":1,"capacity":2}
		var board:={"seating":table,"kind":"seat","assist":"","timeLimitMs":0}
		var step:={"actions":["seat"],"challenge":board}
		var task:={"id":"work","partyId":"party","label":"Seat the party","ownerRoleId":"host-busser",
			"activityId":"host-busser-arrival-dialogue","claimedByCharacterId":null,"phaseIndex":0,"phase":step,
			"steps":[step],"context":{"seating":table},"phaseCount":1,"rivalry":null,"challengeKind":"seat"}
		var activity:=Round.new()
		root.add_child(activity)
		activity_window=activity
		activity.setup(self,task)
		activity.snapshot([])
		activity.snapshot([task])
		assert(not activity.finished and not activity.workspace and sent==["task.claim"])
		var award:={"claimed":true,"phaseIndex":0,"challenge":board,"claimVersion":8}
		var occupied:=task.merged({"claimedByCharacterId":"host","challenge":board},true)
		if receipt_first:activity.acknowledge("task.claim-1",award)
		else:
			latest_snapshot.version=8
			activity.snapshot([occupied])
		var started=activity.workspace
		assert(started and started.stage=="arrival")
		latest_snapshot.version=7
		activity.snapshot([task])
		activity.snapshot([])
		latest_snapshot.version=8
		if receipt_first:activity.snapshot([occupied])
		else:activity.acknowledge("task.claim-1",award)
		assert(activity.workspace==started and not activity.finished)
		var motion:=InputEventMouseMotion.new()
		motion.button_mask=MOUSE_BUTTON_MASK_LEFT
		motion.position=started.targets[0].get_center()
		started._gui_input(motion)
		assert(sent==["task.claim"])
		var press:=InputEventMouseButton.new()
		press.position=motion.position
		press.button_index=MOUSE_BUTTON_LEFT
		press.pressed=true
		started._gui_input(press)
		started._gui_input(press)
		assert(sent==["task.claim","task.action"])
		activity.free()
	print("Host claim, out-of-order snapshots, held click and explicit menu placement passed.")
	quit()
