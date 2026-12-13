extends SceneTree
# Exercise the actual boards with native pointer input and a captured shift.
const Station=preload("res://scripts/table_service.gd")
const UI=preload("res://scripts/atlas_ui.gd")
var results:={}

func _initialize() -> void:
	run.call_deferred()

func pointer(a: Vector2,b: Vector2) -> void:
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed=pressed
		event.position=a if pressed else b
		event.global_position=event.position
		root.push_input(event,true)
		if pressed and a!=b:
			var motion:=InputEventMouseMotion.new()
			motion.button_mask=MOUSE_BUTTON_MASK_LEFT
			motion.position=b
			motion.global_position=b
			motion.relative=b-a
			root.push_input(motion,true)
		await process_frame

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var sample: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	root.content_scale_size=Vector2i(1024,540 if sample.has("arrival") else 1572)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var page:=Control.new()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.block(page,Rect2(0,0,1024,1572),Color("fbfeff"))
	var boards:={}
	var y:=0
	for step in (["arrival"] if sample.has("arrival") else ["checkback","dessert","payment"]):
		var board:=Station.new()
		UI.place(page,board,Rect2(32,y+56,960,460))
		board.setup(sample[step],0)
		board.played.connect(func(values):results[step]=values)
		boards[step]=board
		UI.text(page,Rect2(36,y,950,56),board.instruction,21,Color("103e5d"),780)
		y+=518
	await process_frame
	var point: Vector2
	if sample.has("payment"):
		var pay=boards.payment
		var split:=int(sample.payment.sequence[0])
		point=pay.position+pay.sources[split-1].get_center()
		await pointer(point,point)
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(args[1])!=OK:
		quit(1)
		return
	for key in boards:
		var b=boards[key]
		var expected: Array=sample[key].sequence
		if key=="arrival":
			if expected.size()==2:
				await pointer(b.position+b.targets[0].get_center(),b.position+b.targets[1].get_center())
			else:
				for i in expected.size():
					point=b.position+b.targets[i].get_center()
					await pointer(point,point)
		elif key=="payment":
			point=b.position+b.targets[int(expected[1])].get_center()
			await pointer(point,point)
		else:
			for i in expected.size():
				var src: int=i if key=="dessert" else int(expected[i])
				var dst: int=int(expected[i]) if key=="dessert" else i
				await pointer(b.position+b.sources[src].get_center(),b.position+b.targets[dst].get_center())
		if not results.has(key) or str(results[key])!=str(expected.map(func(n):return int(n))):
			push_error("Bad service input on "+key+" "+str(results))
			quit(1)
			return
	print("Verified service inputs")
	quit(0)
