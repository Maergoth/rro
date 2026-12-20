extends SceneTree
## Replay a two-seat quality return exported by tests/spilled-food.test.mjs.
const Rail=preload("res://scripts/pass_status.gd")
const Board=preload("res://scripts/pass_station.gd")
var drops:Array=[]

func _initialize() -> void:
	run.call_deferred()

func click(board:Board,point:Vector2,down:bool) -> void:
	var event:=InputEventMouseButton.new()
	event.position=point
	event.pressed=down
	event.button_index=MOUSE_BUTTON_LEFT
	board._gui_input(event)

func run() -> void:
	create_timer(30.).timeout.connect(quit.bind(1))
	var trace:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var rail:=Rail.new()
	var board:=Board.new()
	root.add_child(rail)
	root.add_child(board)
	board.position.y=56
	board.played.connect(func(payload):drops.append(payload))
	var stages:=[]
	for snap in trace:
		stages.append(snap.stage)
		var rows:=Rail.at_pass(snap)
		var order:Dictionary=snap.pass[0]
		rail.refresh(rows,snap.serverTime)
		if snap.stage=="carrying":
			assert(not rail.visible and rows.is_empty() and snap.pass.size()==1)
			continue
		assert(rail.visible and rows.size()==1)
		assert(("Remake" in rail.text)==order.recook)
		if snap.stage=="blocked":
			assert("Waiting for sides" in rail.text and "Side salad" in rail.tooltip_text)
			assert("Plate now" not in rail.text)
		elif snap.stage=="pickup":
			assert("Pick up" in rail.text)
		else:
			assert("Plate now" in rail.text)
			var ticket:Dictionary=snap.tasks.filter(func(t):return t.id==order.taskId).front()
			board.setup(ticket.challenge,int(snap.phase))
			board.set_orders(rows,ticket.id,snap.serverTime)
			assert(board.food.size()==(1 if order.recook else 2))
			for i in board.food.size():
				click(board,board.source_at(i),true)
				click(board,board._center(i)+board._offset(board.food[i].kind),false)
			if drops.size()!=1 or drops[0]!=snap.answer.map(func(x):return int(x)):
				printerr("Pass inputs ",drops," differ from server ",snap.answer)
				quit(1)
				return
			drops.clear()
			await process_frame
	assert(stages==["blocked","inspect","inspect","inspect","pickup","carrying","inspect","inspect","inspect","pickup","carrying"])
	print("Pass verified. Missing salad, two plates, one remake, 9 physical drops and both pickups matched the server.")
	board.queue_free()
	rail.queue_free()
	await process_frame
	quit()
