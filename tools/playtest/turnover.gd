extends SceneTree
const Station=preload("res://scripts/turnover.gd")
const UI=preload("res://scripts/atlas_ui.gd")
var results:={}

func _initialize() -> void:
	run.call_deferred()

func swipe(board:Control,a:Vector2,b:Vector2) -> void:
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed=pressed
		event.position=board.position+(a if pressed else b)
		event.global_position=event.position
		root.push_input(event,true)
		if pressed:
			var motion:=InputEventMouseMotion.new()
			motion.button_mask=MOUSE_BUTTON_MASK_LEFT
			motion.position=board.position+b
			motion.global_position=motion.position
			motion.relative=b-a
			root.push_input(motion,true)
		await process_frame

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var sample: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	root.content_scale_size=Vector2i(1024,1572)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var page:=Control.new()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.block(page,Rect2(0,0,1024,1572),Color("fbfeff"))
	var boards:={}
	var y:=0
	for step in ["cleared","late","friend"]:
		var board:=Station.new()
		UI.place(page,board,Rect2(32,y+56,960,460))
		board.setup(sample[step],0)
		board.played.connect(func(values):results[step]=values)
		boards[step]=board
		UI.text(page,Rect2(36,y,950,56),board.instruction,21,Color("103e5d"),780)
		y+=518
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(args[1])!=OK:
		quit(1)
		return
	await swipe(boards.late,Vector2(64,135),Vector2(661,135))
	await swipe(boards.late,Vector2(358,228),Vector2(738,180))
	if not boards.late.stack or not boards.late.cleared.is_empty():
		push_error("The tub must receive the whole stack first")
		quit(1)
		return
	await swipe(boards.late,Vector2(358,228),Vector2(832,180))
	for key in ["cleared","late"]:
		await swipe(boards[key],Vector2(64,135),Vector2(661,135))
		if results.has(key) or boards[key].cleared.is_empty():
			push_error("One swipe must leave the other row")
			quit(1)
			return
		await swipe(boards[key],Vector2(661,321),Vector2(64,321))
	await swipe(boards.friend,Vector2(70,228),Vector2(645,228))
	var file:=FileAccess.open(args[2],FileAccess.WRITE)
	file.store_string(JSON.stringify(results))
	file.close()
	print("Verified Host turnover")
	quit(0)
