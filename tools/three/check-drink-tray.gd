extends SceneTree
# Use the game's dependency order so Godot 4.4 releases cached menu art on exit.
const Main=preload("res://scripts/main.gd")
const Pass=preload("res://scripts/pass_station.gd")
const Table=preload("res://scripts/table_delivery.gd")
const Activity=preload("res://scripts/activity_round.gd")

class Floor extends Control:
	var visits_blocked:=false
	var floor_hud
	var returned:=false
	func open_drinks() -> bool:
		returned=true
		return true

var realtime
var authenticated:=false
var current_shift_id:="test"
var bootstrap:={"character":{"id":"worker"}}
var current_floor:=Floor.new()
var current_task_panel
var activity_window
var latest_snapshot:={"layout":{"walkToWork":true}}
var sent:Array=[]
var status:=""

func send_movement(_v:Vector2) -> void:pass
func show_status(text:String) -> void:status=text
func send_command(action:String,_shift:String,body:Dictionary) -> String:
	assert(action=="task.action" or (action=="task.claim" and body.get("drinkLoads")==["lime"]))
	sent.append(body)
	return str(sent.size())

func _initialize() -> void:
	root.unfocusable=true
	run.call_deferred()

func drag(board,from:Vector2,to:Vector2) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	event.position=from
	board._gui_input(event)
	assert(board.source>=0)
	var move:=InputEventMouseMotion.new()
	move.position=to
	board._gui_input(move)
	event.pressed=false
	event.position=to
	board._gui_input(event)
	assert(board.source==-1)

func frame(label:String) -> void:
	await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://../../run/models")
	if OS.has_environment("RRO_HUD_CAPTURE_DIR"):folder=OS.get_environment("RRO_HUD_CAPTURE_DIR")
	assert(root.get_texture().get_image().save_png(folder.path_join("drink-"+label+".png"))==OK)

func check_pour_redo() -> void:
	var parts:=[{"label":"Lime","color":"95cd35","ml":50,"msPerMl":20},{"label":"Soda","color":"72c8df","ml":300,"msPerMl":7}]
	var steps:=[]
	for i in 2:
		var trial:={"kind":"pour","variant":2,"tolerance":180,"sequence":[],"target":parts[i].ml*parts[i].msPerMl,
			"assist":"Pour","timeLimitMs":0,"recipe":{"ml":350,"phase":i},"mix":{"parts":parts,"slots":[0,1]}}
		steps.append({"actions":["controlled","risky"],"challenge":trial})
	var task:={"id":"glass","label":"Lime soda","ownerRoleId":"server","partyId":null,"rivalry":false,
		"challengeKind":"pour","activityId":"server-beverage-discovery","phaseIndex":0,"phaseCount":2,
		"claimedByCharacterId":"worker","phase":steps[0],"steps":steps,"challenge":steps[0].challenge,
		"context":{"drinkLabel":"Lime soda","freePour":true}}
	activity_window=Activity.new()
	root.add_child(activity_window)
	activity_window.setup(self,task)
	var round_ui=activity_window
	var tap:=func(index:int,amount:int):
		var station=round_ui.workspace
		station.buttons[index].button_down.emit()
		station._press_at-=amount
		station.buttons[index].button_up.emit()
	tap.call(1,1)
	assert(round_ui.phase==1 and round_ui.workspace._base_ml==50 and not sent)
	round_ui.redo_pour.pressed.emit()
	assert(round_ui.phase==0 and not round_ui.pours and not round_ui.workspace._base_ml and not sent)
	tap.call(0,1)
	tap.call(1,2)
	assert(round_ui.keep_pour.visible and not sent)
	round_ui.snapshot([task])
	round_ui.redo_pour.pressed.emit()
	assert(round_ui.phase==0 and not round_ui.keep_pour.visible and not round_ui.pours and not sent)
	tap.call(0,3)
	tap.call(1,4)
	round_ui.keep_pour.pressed.emit()
	assert(sent.size()==1 and sent[0].taskId=="glass" and sent[0].phase==0)
	assert(sent[0].pours.size()==2 and sent[0].pours[0].inputs[0]==0 and sent[0].pours[1].inputs[0]==1)
	current_floor.floor_hud=current_floor
	round_ui.acknowledge("1",{"score":90,"pourScore":87,"completed":true})
	assert(activity_window==null and current_floor.returned)
	current_floor.floor_hud=null
	sent.clear()
	print("Redo clears the entire glass, including earlier bottles. Only Keep sends a pour.")

func check_round(item:Dictionary) -> void:
	# This round starts at the bar without a party or seats. The server
	# assigns the table only after the carrier approaches a matching party.
	realtime=self
	root.add_child(current_floor)
	check_pour_redo()
	var task:={"id":"tray","label":"Drinks","ownerRoleId":"server","partyId":null,"rivalry":false,
		"challengeKind":"tray","phaseIndex":0,"phaseCount":2,"claimedByCharacterId":"worker",
		"phase":{"actions":["controlled","risky"]},"challenge":item.load,
		"context":{"drinkLabel":"Orange","freePour":true,"drinkOnly":true,
			"seatPlan":{"seats":[],"targets":[],"sides":[]}}}
	var open:=func():
		activity_window=Activity.new()
		root.add_child(activity_window)
		activity_window.setup(self,task)
	# The local preview contains only the lead round. Make sure it cannot
	# become the playable board while the server gathers the other glasses.
	var combined:Dictionary=item.load.duplicate(true)
	var lime:Dictionary=combined.parts.back()
	lime.label="Lime soda"
	lime.drinkArt={"id":"lime","temperature":"","modifiers":[]}
	var staged:=task.merged({"drinkLoads":["lime"],"claimedByCharacterId":null,
		"steps":[{"challenge":item.load,"actions":task.phase.actions}]},true)
	activity_window=Activity.new()
	root.add_child(activity_window)
	activity_window.setup(self,staged)
	assert(sent.size()==1 and sent[0].drinkLoads==["lime"] and not activity_window.received)
	activity_window.acknowledge("1",{"claimed":true,"phaseIndex":0,"challenge":combined})
	assert(activity_window.workspace.food.back().drinkArt.id=="lime" and activity_window.workspace._load_name()=="4 drinks")
	activity_window.close()
	sent.clear()
	open.call()
	var board=activity_window.workspace
	assert(board is Pass and not board is Table and board.load_seats.is_empty())
	assert(board.carry.text=="Carry to table")
	for i in item.load.sequence.size():
		var packed:=int(item.load.sequence[i])
		drag(board,board.source_at(i),Vector2(packed%1024,packed>>10))
	board.carry.pressed.emit()
	assert(sent.size()==1 and sent[0].phase==0 and not sent[0].has("continueServing"))
	activity_window.acknowledge("1",{"score":100,"completed":false})
	assert(activity_window==null)
	task.phaseIndex=1
	task.partyId="party"
	task.context.seatPlan.seats=item.serve.recipe.serving.seats
	task.challenge=item.serve
	open.call()
	assert(activity_window.release.text=="Keep tray")
	activity_window.return_ticket()
	assert(activity_window==null and sent.size()==1)
	open.call()
	board=activity_window.workspace
	assert(board is Table)
	drag(board,board.source_at(0),board.mat(2))
	assert(sent.size()==2 and sent[1].continueServing and sent[1].inputs==[2,0,0,0])
	var receipt:={"servingSaved":true,"served":1,"accuracy":100,"completed":false}
	activity_window.acknowledge("2",receipt)
	assert(activity_window.result.text=="1 served")
	board.carry.pressed.emit()
	assert(sent.size()==3 and sent[2].continueServing and sent[2].inputs==sent[1].inputs)
	activity_window.acknowledge("3",receipt)
	assert(activity_window==null)
	task.context.handedOut=sent[2].inputs
	task.context.handoffAccuracy=100
	# A live expiration can arrive while the player is dragging another glass.
	# Ordinary snapshots must keep the drag, expiry must close without a release.
	open.call()
	board=activity_window.workspace
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	press.position=board.source_at(1)
	board._gui_input(press)
	activity_window.snapshot([task])
	assert(activity_window.workspace==board and board.source==1)
	activity_window.snapshot([])
	assert(activity_window==null and status.contains("tray") and not current_floor.visits_blocked)
	press.pressed=false
	press.position=board.mat(1)
	board._gui_input(press)
	assert(sent.size()==3)
	open.call()
	board=activity_window.workspace
	assert(board.placements==sent[2].inputs and activity_window.result.text=="1 served")
	for i in range(1,4):drag(board,board.source_at(i),board.mat([2,1,3,4][i]))
	assert(sent.size()==6 and sent[5].inputs==[2,1,3,4] and not sent[5].has("continueServing"))
	activity_window.acknowledge("6",{"score":100,"completed":true,"outcome":"Served"})
	assert(activity_window.finished and activity_window.continue_button.visible)
	activity_window.dismiss_result()
	assert(activity_window==null and sent.size()==6)
	print("Verified a free pour from an unassigned tray through Continue, resume and automatic service.")

func run() -> void:
	create_timer(15.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(960,460)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var args:=OS.get_cmdline_user_args()
	var rounds:Array=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var results:=[]
	for item in rounds:
		var count:int=item.targets.size()
		var guests:int=item.serve.recipe.serving.seats.size()
		var label:="refill" if count!=guests else str(guests)
		var board:=Pass.new()
		root.add_child(board)
		board.load_table="T4 + T7 + T5 · 16 guests" if guests==16 else "T1"
		board.load_seats=item.targets
		board.load_action="Carry to table"
		board.setup(item.load,0)
		assert(board._load_name().contains(item.load.recipe.drink) and not board._load_name().contains(item.load.recipe.side))
		board.set_orders([{"taskId":"unrelated"}],"round",100)
		assert(board.orders.is_empty())
		await frame("load-"+label)
		for i in count:
			assert(board.carry.disabled)
			var packed:=int(item.load.sequence[i])
			drag(board,board.source_at(i),Vector2(packed%1024,packed>>10))
			assert(board.drops.size()==i+1)
		assert(not board.carry.disabled and board._level(board.drops)==100)
		await frame("balanced-"+label)
		board.carry.pressed.emit()
		assert(board._done and board._picks.size()==count)
		var result:={"positions":board._picks.duplicate()}
		board.hide()
		board.queue_free()
		var table:=Table.new()
		root.add_child(table)
		table.setup(item.serve,1)
		table.set_orders([],"round",100)
		var saves:=[]
		var submissions:=[]
		table.handed_out.connect(func(seats):saves.append(seats))
		table.played.connect(func(seats):submissions.append(seats))
		await frame("deliver-"+label)
		for i in count:
			assert(table.carry.disabled==(i==0) and table.carry.text=="Continue")
			var seat:=int(item.targets[count-i-1])
			drag(table,table.source_at(i),table.mat(seat))
			assert(table.placements[i]==seat)
			if i==count-1:break
			assert(saves.size()==i+1 and not submissions and not table._done)
			if i==0:
				var click:=InputEventMouseButton.new()
				click.button_index=MOUSE_BUTTON_LEFT
				click.pressed=true
				for point in [table.mat(seat),table.source_at(0)]:
					click.position=point
					table._gui_input(click)
					assert(table.source==-1)
				drag(table,table.source_at(1),table.mat(seat))
				assert(table.placements[1]==0 and saves.size()==1)
				table.carry.pressed.emit()
				assert(table._done and submissions==saves and submissions[0].count(0)==count-1)
				submissions.clear()
				table.setup(item.serve.merged({"handedOut":saves[0]}),1)
				assert(table.placements==saves[0])
				await frame("resume-"+label)
		assert(table.carry.disabled and table._done and table._picks.size()==count)
		assert(submissions.size()==1 and submissions[0]==table.placements)
		await frame("placed-"+label)
		table.carry.pressed.emit()
		assert(submissions.size()==1)
		result.seats=table._picks.duplicate()
		results.append(result)
		table.hide()
		table.queue_free()
	check_round(rounds[1])
	var out:=FileAccess.open(args[1],FileAccess.WRITE)
	out.store_string(JSON.stringify(results))
	out.close()
	current_floor.queue_free()
	realtime=null
	await create_timer(.15).timeout
	await process_frame
	quit()
