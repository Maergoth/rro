extends SceneTree
## Pass a saved employee snapshot to time the workboard on update frames.
var board:=preload("res://scripts/task_panel.gd").new()

func _initialize() -> void:
	run.call_deferred()

func check_rows() -> bool:
	var ticket:={"id":"a","label":"Plate dinner","priority":10,"ownerRoleId":"cook","partyId":"party",
		"challengeKind":"inspect","context":{},"claimedByCharacterId":null,"rivalry":null,"dueAt":24000}
	var other:=ticket.duplicate(true)
	other.id="b"
	other.priority=5
	var state:={"shift":{"state":"open"},"serverTime":1000,"tasks":[ticket,other],
		"parties":[{"id":"party","tableLabel":"T1"}]}
	board.set_state(state,"me","manager")
	var first:Button=board.queue_box.get_child(0)
	var second:Button=board.queue_box.get_child(1)
	var initial:=first.text
	assert(first.get_meta("ticket")=="a" and second.get_meta("ticket")=="b")
	state=state.duplicate(true)
	state.serverTime+=5000
	state.tasks[0].steps=[{"fresh":true}]
	state.tasks[1].priority=15
	board.set_state(state,"me","manager")
	assert(first.get_index()==1 and second.get_index()==0 and first.text!=initial)
	assert(not first.is_queued_for_deletion() and not second.is_queued_for_deletion())
	assert(board.selected_task.is_empty())
	first.pressed.emit()
	assert(board.selected_task.steps[0].fresh and first.get_meta("highlighted"))
	state.tasks[1].context.recook=true
	board.set_state(state,"me","manager")
	assert(second.is_queued_for_deletion() and board.queue_box.get_child(0).text.contains("Remake"))
	assert(not first.is_queued_for_deletion())
	state.tasks[0].claimedByCharacterId="coworker"
	board.set_state(state,"me","manager")
	assert(board.selected_task.is_empty() and first.is_queued_for_deletion())
	first.pressed.emit()
	assert(board.selected_task.is_empty())
	state.parties[0].tableLabel="T7"
	board.set_state(state,"me","manager")
	assert(board.queue_box.get_child(0).text.contains("T7"))
	state.tasks=[]
	board.set_state(state,"me","manager")
	assert(board.tasks.is_empty() and board.queue_box.get_child(-1) is Label)
	return true

func run() -> void:
	board.visual=true
	board.rehearsal=true
	board.hide()
	root.add_child(board)
	var args:=OS.get_cmdline_user_args()
	if args:
		var snapshot:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
		var worker:String=snapshot.presences[0].characterId
		board.set_state(snapshot,worker,"manager")
		if board.staff_only or board.tasks.is_empty():
			push_error("The timing fixture needs an active shift with manager-visible tickets.")
			quit(1)
			return
		var changing:Dictionary=board.tasks[0]
		var times:Array[int]=[]
		var replacements:=0
		for i in 24:
			await process_frame
			var before:=board.queue_box.get_child_count()
			changing.context.checkedTime=str(i)
			var start:=Time.get_ticks_usec()
			board.set_state(snapshot,worker,"manager")
			if i>=4:
				times.append(Time.get_ticks_usec()-start)
				replacements+=board.queue_box.get_child_count()-before
		times.sort()
		print("Tasks %d, filtered tickets %d, added per update %.1f, set_state median %.3f ms, p95 %.3f ms" % [
			snapshot.tasks.size(),board.tasks.size(),float(replacements)/times.size(),times[10]*.001,times[18]*.001])
	if not check_rows():
		quit(1)
		return
	print("Verified ticket reordering, countdown, fresh selection, handoff, table labels and removal.")
	board.free()
	quit()
