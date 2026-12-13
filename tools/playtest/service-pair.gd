extends SceneTree
## Render an employee's actual queue and scorecard at two points in a replay.
const UI=preload("res://scripts/atlas_ui.gd")

func _initialize() -> void:
	run.call_deferred()

func click(button: Button) -> void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed=down
		event.position=button.get_global_rect().get_center()
		event.global_position=event.position
		root.push_input(event,true)
		await process_frame

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var sample: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	root.content_scale_size=Vector2i(920,870)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var page:=Control.new()
	var client=preload("res://scripts/main.gd").new()
	page.theme=client.make_theme()
	client.sound.free()
	client.free()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.block(page,Rect2(0,0,920,870),Color("09243b"))
	var boards:=[]
	for i in 2:
		var x:=28+i*444
		UI.text(page,Rect2(x,10,408,62),["During service","After departure"][i],25,UI.PAPER,790)
		var panel:=PanelContainer.new()
		UI.place(page,panel,Rect2(x,76,420,764))
		var board:=TaskPanel.new()
		board.rehearsal=true
		board.visual=true
		panel.add_child(board)
		board.set_state(sample[["queue","scores"][i]],sample.me,"server")
		boards.append(board)
	await process_frame
	await process_frame
	var queue=boards[0]
	var scores=boards[1]
	var tickets=queue.queue_box.get_children().filter(func(row):return row is Button and not row.disabled)
	assert(tickets.any(func(row):return row.text.contains("Tip lead · You")))
	assert(tickets.any(func(row):return row.text.contains("Tip lead · Drew")))
	await click(tickets.filter(func(row):return row.text.contains("Tip lead · You"))[0])
	assert(not queue.selected_task.is_empty() and queue.selected_task.state=="open")
	await click(scores.score_toggle)
	assert(scores.scores.visible)
	assert(scores.scores.rows.get_children().any(func(row):return row is Label and row.text.contains("% of $")))
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(args[1])!=OK:
		quit(1)
		return
	print("Verified table leads and personal receipts")
	quit()
