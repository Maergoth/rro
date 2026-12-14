extends SceneTree
const UI=preload("res://scripts/atlas_ui.gd")
const Table=preload("res://scripts/table_service.gd")
const Tray=preload("res://scripts/table_delivery.gd")
const Pass=preload("res://scripts/pass_station.gd")
const Bus=preload("res://scripts/turnover.gd")
var data:Dictionary
var page:=Control.new()
var answers:={}
var path:String

func _initialize() -> void:
	run.call_deferred()

func save(title:String) -> void:
	await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(path.path_join(title+".png"))==OK)

func button(view,at:Vector2,down:bool) -> void:
	var event:=InputEventMouseButton.new()
	event.position=at
	event.pressed=down
	event.button_index=MOUSE_BUTTON_LEFT
	view._gui_input(event)

func swipe(view,a:Vector2,b:Vector2) -> void:
	var event:=InputEventMouseMotion.new()
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	event.position=b
	event.relative=b-a
	view._gui_input(event)

func drag(view,a:Vector2,b:Vector2) -> void:
	button(view,a,true)
	swipe(view,a,b)
	button(view,b,false)

func board(kind,key:String,i:int):
	var view=kind.new()
	UI.place(page,view,Rect2(38+784*(i%2),76+389*floori(i/2.),960,460))
	view.scale=Vector2(.77,.77)
	view.setup(data[key],1 if key in ["serving","plating"] else 0)
	view.played.connect(func(reply):answers[key]=reply)
	return view

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	data=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	path=args[1]
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.block(page,Rect2(0,0,1600,900),Color("09243b"))
	var host=board(Table,"host",0)
	var tray=board(Tray,"serving",1)
	var bill=board(Table,"bill",2)
	var bus=board(Bus,"prebus",3)
	button(host,host._row(1).get_center(),true)
	drag(host,host.targets[0].get_center(),host.targets[7].get_center())
	assert(host._picks.size()==8)
	drag(tray,tray.source_at(0),tray.mat(8))
	drag(tray,tray.source_at(1),tray.mat(16))
	drag(tray,tray.source_at(2),tray.mat(16))
	for j in data.bill.sequence.size()-1:
		button(bill,bill.sources[int(data.bill.sequence[j])-1].get_center(),true)
	await save("banquet")
	drag(host,host.targets[8].get_center(),host.targets[15].get_center())
	tray.carry.pressed.emit()
	button(bill,bill.targets[int(data.bill.sequence.back())].get_center(),true)
	button(bus,bus.plates[0],true)
	swipe(bus,bus.plates[0],bus.plates[1])
	button(bus,bus.TUB.get_center(),false)
	assert(bus.banked.size()==2 and not bus._done)
	button(bus,bus.plates[2],true)
	swipe(bus,bus.plates[2],bus.plates[3])
	button(bus,bus.TUB.get_center(),false)
	assert(bus._done)
	bus.free()
	bill.free()
	var equal=board(Table,"equal",2)
	var reset=board(Bus,"reset",3)
	button(equal,equal.sources[int(data.equal.sequence[0])-1].get_center(),true)
	button(equal,equal.targets[int(data.equal.sequence[1])].get_center(),true)
	button(reset,reset.plates[0],true)
	swipe(reset,reset.plates[0],reset.plates[3])
	assert(reset.held.size()==4)
	button(reset,reset.TUB.get_center(),false)
	assert(not reset.stack)
	drag(reset,Vector2(45,135),Vector2(670,135))
	assert(not reset._done)
	await save("wipe")
	drag(reset,Vector2(670,321),Vector2(45,321))
	assert(reset._done and answers.size()==6)
	tray.free()
	var plate=board(Pass,"plating",1)
	await save("mixed-sides")
	for i in 2:
		var spot:=int(data.plating.sequence[i])
		drag(plate,plate.source_at(i),Vector2(spot%1024,floori(spot/1024.0)))
	assert(plate._done and answers.size()==7)
	var f:=FileAccess.open(path.path_join("answers.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(answers))
	f.close()
	print("Verified host choices, mixed sides, full table delivery, grouped and equal bills, partial and final bussing.")
	quit()
