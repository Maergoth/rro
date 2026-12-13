extends SceneTree

const Wash=preload("res://scripts/wash_station.gd")
const UI=preload("res://scripts/atlas_ui.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var folder:=OS.get_cmdline_user_args()[0]
	var cases: Array=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("surfaces.json")))
	var stations: Array=[]
	var receipts:={}
	var board:=Control.new()
	root.add_child(board)
	UI.block(board,Rect2(0,0,1600,900),Color("10283f"))
	UI.text(board,Rect2(32,15,1480,66),"Rush & Revenue   /   Sanitation",31,Color("9de7d5"),800)
	for i in cases.size():
		var c: Dictionary=cases[i]
		var frame:=Control.new()
		frame.clip_contents=true
		UI.place(board,frame,Rect2(20+398*(i%4),104+388*floori(i/4.),366,300))
		var station:=Wash.new()
		frame.add_child(station)
		station.scale=Vector2.ONE*.653
		station.setup(c,0)
		station.played.connect(func(inputs):receipts[c.surface]=inputs)
		stations.append(station)
		UI.text(board,Rect2(frame.position+Vector2(0,306),Vector2(366,55)),c.surfaceName,24,Color.WHITE,790,HORIZONTAL_ALIGNMENT_CENTER)
	if DisplayServer.get_name()!="headless":
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		var out:=ProjectSettings.globalize_path("res://").path_join("../../run/models/career-sanitation-areas.png").simplify_path()
		if root.get_texture().get_image().save_png(out)!=OK:quit(1);return
	for station in stations:
		for code in station._sequence:
			var event:=InputEventMouseButton.new()
			event.button_index=MOUSE_BUTTON_LEFT
			event.pressed=true
			event.position=Wash.ORIGIN+Wash.unpack_dot(code)
			station._gui_input(event)
	var result:=FileAccess.open(folder.path_join("receipts.json"),FileAccess.WRITE)
	result.store_string(JSON.stringify(receipts))
	result.close()
	quit()
