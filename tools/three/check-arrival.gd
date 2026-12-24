extends SceneTree
## Simulate a slow host claim, both reply orders, and a mouse held while opening.
const Round=preload("res://scripts/activity_round.gd")
const HostFloor=preload("res://scripts/host_floor.gd")
var bootstrap:={"character":{"id":"host"}}
var latest_snapshot:={"version":7,"tasks":[],"layout":{"objects":[]}}
var current_shift_id:="shift"
var current_floor=preload("res://scripts/restaurant_floor.gd").new()
var current_task_panel
var activity_window
var realtime
var sent:=[]
var payload:Dictionary
var status:=""
var clock_offset:=0

func _initialize() -> void:
	realtime=self
	create_timer(8.).timeout.connect(quit.bind(1))
	run.call_deferred()

func send_command(action:String,_id:String,body:Dictionary) -> String:
	sent.append(action)
	payload=body
	return action+"-1"

func send_movement(_v:Vector2) -> void:pass

func show_status(message:String) -> void:status=message

func check_choice(escort:bool,guests:int,decline:bool,guest:="") -> void:
	sent.clear()
	status=""
	var table:={"table":"T3","guests":guests,"capacity":guests,"canDecline":true,"code":3}
	latest_snapshot.serverTime=1000
	if guest in ["answer","late"]:
		table.question={"prompt":"We’d like a table that’s still being wiped. Can we sit there now?",
			"answers":["Sit while the host finishes wiping.","Let me find a clean table for you.","I’ll have you wipe the table yourselves."],"until":13000}
	var board:={"seating":table,"kind":"seat","assist":"","timeLimitMs":0}
	var step:={"actions":["seat"],"challenge":board}
	var task:={"id":"arrival","partyId":"party","label":"Seat the party","ownerRoleId":"host-busser",
		"activityId":"host-busser-arrival-dialogue","claimedByCharacterId":"host","phaseIndex":0,"phase":step,
		"challenge":board,"steps":[step],"context":{"seating":table,"escortRequired":escort},
		"phaseCount":1,"rivalry":null,"challengeKind":"seat"}
	if guest=="move":
		table.move={"table":"T5","code":5,"reason":"There’s still food on this table. Could we sit somewhere clean?"}
		task.context.escort={"table":"T3","menus":[],"ledAt":1000}
	var activity:=Round.new()
	root.add_child(activity)
	activity_window=activity
	activity.setup(self,task)
	if guest:
		var host=activity.workspace
		var prompt=host.request
		assert(prompt and prompt.options[0].has_focus())
		assert(prompt.speech.text.contains("table"))
		if guest=="move":
			assert(prompt.options[0].text.contains("T5") and prompt.options[1].text.contains("T3"))
			prompt.options[0].pressed.emit()
			assert(payload=={"taskId":"arrival","phase":0,"escort":"move","tableCode":5})
			activity.acknowledge("task.action-1",{"leading":true,"moved":true,"table":"T5"})
			assert(status.contains("T5") and not activity_window and activity.finished)
			activity.free()
			return
		if guest=="answer":
			var input:=InputEventKey.new()
			input.keycode=KEY_2
			input.pressed=true
			host._input(input)
		else:
			latest_snapshot.serverTime=13000
			host._process(.01)
		prompt.options[1].pressed.emit()
		assert(sent==["task.action"] and payload.escort=="answer" and payload.choice==(1 if guest=="answer" else -1))
		activity.acknowledge("task.action-1",{"answered":true,"answer":table.question.answers[1],"correct":guest=="answer","late":guest=="late"})
		assert(prompt.speech.text==table.question.answers[1] and prompt.options.size()==1)
		prompt.options[0].pressed.emit()
		assert(not is_instance_valid(host.request))
		sent.clear()
	assert(activity.turn_away and activity.turn_away.text=="Turn away" and activity.turn_away.is_visible_in_tree())
	if escort:
		var host=activity.workspace
		assert(host.choices[0].has_focus() and host.choices[0]!=activity.turn_away)
		var key:=InputEventKey.new()
		key.pressed=true
		if decline:
			key.keycode=KEY_DOWN
			host._input(key)
			assert(activity.turn_away.has_focus())
		key.keycode=KEY_E
		host._input(key)
		host.choices[0].pressed.emit()
	else:
		activity.turn_away.pressed.emit()
	activity.turn_away.pressed.emit()
	assert(sent==["task.action"])
	if decline:
		assert(payload=={"taskId":"arrival","phase":0,"escort":"decline"})
		activity.snapshot([])
		assert(not activity.finished)
		activity.acknowledge("task.action-1",{"turnedAway":true,"completed":true,"message":"Party turned away."})
		assert(status=="Party turned away." and not activity.continue_button)
	else:
		assert(payload=={"taskId":"arrival","phase":0,"escort":"lead","tableCode":3})
		activity.acknowledge("task.action-1",{"leading":true})
	assert(not activity_window and activity.finished and current_floor.is_processing())
	activity.free()

func run() -> void:
	root.add_child(current_floor)
	var stand:=HostFloor.new()
	stand.size=Vector2(420,360)
	root.add_child(stand)
	var layout:={"width":15,"height":12,"objects":[{"id":"seat","definitionId":"table-four","x":3,"y":2,"rotation":0}],"walls":[]}
	var tables:=[{"tableObjectId":"seat","label":"T1","seats":4,"blocked":true}]
	stand.setup(null,{"hostStand":{"floorTables":tables},"tasks":[{"context":{"surface":"chairs:seat"}}],"layout":layout})
	assert(HostFloor.status_text(stand.tables.seat)=="Wipe · Blocked")
	stand.free()
	var list:=preload("res://scripts/task_panel.gd").new()
	list.character_id="host"
	list.current_role_id="host-busser"
	var wipe:={"context":{"surface":"table:seat"},"ownerRoleId":"dishwasher","claimedByCharacterId":null}
	assert(list.for_me(wipe))
	wipe.claimedByCharacterId="crew"
	assert(not list.for_me(wipe))
	wipe.claimedByCharacterId=null
	wipe.context.surface="sink"
	assert(not list.for_me(wipe))
	list.free()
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
		assert(not activity.turn_away)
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
	current_floor.floor_hud=preload("res://scripts/floor_hud.gd").new()
	current_floor.floor_hud.hide()
	current_floor.floor_hud.add_child(current_floor.floor_hud.face_name)
	current_floor.floor_hud.add_child(current_floor.floor_hud.crew_caption)
	root.add_child(current_floor.floor_hud)
	check_choice(false,2,true)
	check_choice(true,16,true)
	check_choice(true,2,true)
	check_choice(true,16,false)
	check_choice(true,2,false,"answer")
	check_choice(true,2,true,"late")
	check_choice(true,2,false,"move")
	print("Host claim, out-of-order snapshots, held click, menu placement, questions, timeouts, table changes, escort and turning parties away passed.")
	quit()
