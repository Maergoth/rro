extends SceneTree
## Exercise the real palette and pointer controls without a server or a
## display. Only the reply at the save boundary is simulated.
const Editor=preload("res://scripts/site_editor.gd")
const Palette=preload("res://scripts/builder_palette.gd")
const Bar=preload("res://scripts/restaurant_plan_bar.gd")
var site:=Editor.new()
var palette:=Palette.new()
var bar:=Bar.new()
var reloads:=0
var requests:Array=[]
var failures:=PackedStringArray()
var layout:={"width":16,"height":16,"draftVersion":"studio-1","treasuryCents":50000,
	"entrance":{"x":8.5,"y":15.5,"edge":"south"},"objects":[],"objectLimit":2,
	"outside":[],"outdoorLimit":1,"parking":[],"frontage":{},"connections":[],
	"lot":{"name":"Studio","width":32,"height":40,"street":11.4,"upkeepCents":0,"obstacles":[]},
	"cells":[],"walls":[],"floorTypes":{"oak-plank":"dining","quarry-tile":"kitchen"}}
var tool:={"id":"mop-bucket","name":"Mop & wringer bucket","width":1,"height":1,"category":"Utility","costCents":8400}
var construction:={"surfaces":[{"id":"oak-plank","label":"Oak","spaceType":"dining","costCents":80},
	{"id":"quarry-tile","label":"Quarry","spaceType":"kitchen","costCents":100}],
	"wallStyles":[{"id":"painted-plaster","label":"Paint","costCents":50},{"id":"exposed-brick","label":"Brick","costCents":75}]}

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	create_timer(35.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok:failures.append(message+" "+site.reason+" "+site.status)

func pointer(at:Vector2,pressed:bool,room:=false) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=site.grid_pixel(at)
	event.shift_pressed=room
	event.pressed=pressed
	site._gui_input(event)

func shortcut(code:Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	event.ctrl_pressed=true
	site._input(event)

func choose(group:String,key:String) -> void:
	palette.group_buttons[group].pressed.emit()
	palette.tiles[key].pressed.emit()

func run() -> void:
	root.size=Vector2i(1600,900)
	site.size=Vector2(1100,720)
	site.position=Vector2(350,85)
	root.add_child(site)
	root.add_child(bar)
	bar.setup(site)
	check(bar.save.disabled and bar.undo.disabled,"Toolbar ready before the layout")
	site.edit.connect(func(action,payload):requests.append([action,payload]))
	site.reload_requested.connect(func():reloads+=1)
	palette.size=Vector2(314,720)
	palette.site=site
	palette.content={"furniture":[tool],"construction":construction}
	palette.tool_selected.connect(site.pick_tool)
	root.add_child(palette)
	site.plan_changed.connect(func():palette.set_layout(site.plan))
	for y in 16:
		for x in 16:layout.cells.append({"x":x,"y":y,"surfaceId":"oak-plank","roomTag":"dining","walkable":1})
		layout.walls.append({"x":5,"y":y,"edge":"west","rotation":270,"openingType":"solid","wallStyleId":"painted-plaster"})
	layout.walls.append({"x":8,"y":15,"edge":"south","rotation":180,"openingType":"door","wallStyleId":"painted-plaster"})
	site.apply_layout(layout,[tool],construction)
	await process_frame
	var start:=Vector2(2.5,8.5)
	var other:=Vector2(10.5,8.5)
	choose("Floors","floor/quarry-tile")
	pointer(start,true,true)
	pointer(Vector2(-.2,8.5),false)
	check(not site.draft.dirty(),"Release outside the floor")
	choose("Floors","floor/quarry-tile")
	pointer(start,true,true)
	check(site.room_fill and site.price==8000 and site.ok,"Room price")
	check(site.room_selection.strips.size()==16 and site.stroke.cells.size()==80,"Preview strips cover room")
	pointer(other,false)
	check(not site.draft.dirty() and not site.stroke and not site.room_selection,"Release across the divider")
	choose("Floors","floor/quarry-tile")
	pointer(start,true,true)
	pointer(start,false)
	check(site.plan.treasuryCents==42000 and palette.layout.treasuryCents==42000,"Projected treasury")
	check(site.tiles[Vector2i(4,15)]=="quarry-tile" and site.tiles[Vector2i(5,15)]=="oak-plank","Floor boundary")
	check(not site.room_fill and not site.room_selection and not site.stroke,"Release room brush")
	palette.set_layout(site.plan.merged({"treasuryCents":0},true))
	check(not palette.tiles["floor/oak-plank"].disabled,"Allow a refund when funds are exhausted")
	palette.set_layout(site.plan)
	choose("Walls","wall/exposed-brick")
	pointer(start,true,true)
	pointer(start,false)
	check(site.draft.payload().walls.size()==16 and site.draft.cost==9200,"Paint room walls")
	palette._filter("erase")
	check(palette.tiles.size()==1 and palette.tiles.values()[0].get_meta("price")==0,"Free eraser")
	var side:=Vector2(5.,6.5)
	pointer(side,true)
	pointer(side,false)
	check(site.plan.walls.size()==16 and site.draft.cost==9125,"Erase west-facing wall")
	shortcut(KEY_Z)
	check(site.plan.walls.size()==17 and site.draft.cost==9200,"Undo wall erasure")
	shortcut(KEY_Y)
	check(site.plan.walls.size()==16 and site.draft.cost==9125,"Redo wall erasure")
	choose("Utility","object/mop-bucket")
	pointer(other,true)
	check(site.plan.objects.size()==1 and site.draft.cost==17525 and not requests,"Place from palette")
	check(not bar.undo.disabled and not bar.save.disabled and not bar.discard.disabled,"Enabled draft controls")
	bar.undo.pressed.emit()
	check(not site.plan.objects and site.draft.cost==9125,"Undo furniture")
	check(not bar.redo.disabled,"Enabled redo")
	bar.redo.pressed.emit()
	check(site.plan.objects.size()==1 and site.iso.placed.size()==1,"Restore furniture art")
	bar.save.pressed.emit()
	check(site.pending and requests.size()==1 and requests[0][0]=="draft","Single draft submission")
	check(bar.save.disabled and bar.undo.disabled and bar.discard.disabled,"Disabled while saving")
	site.save_plan()
	site.discard_plan()
	check(requests.size()==1 and site.draft.dirty(),"Pending save protection")
	site.pending=false
	site.say("Connection interrupted")
	site.plan_changed.emit()
	check(not bar.save.disabled and site.draft.dirty(),"Retry available")
	shortcut(KEY_S)
	check(requests.size()==2 and requests[0]==requests[1],"Retry retained the draft")
	if requests:
		var body:Dictionary=requests[0][1]
		check(body.draftVersion=="studio-1" and body.cells.size()==80 and body.walls.size()==16 and body.objects.size()==1,"Batch payload")
		check(body.walls.any(func(wall):return wall.x==5 and wall.y==6 and wall.edge=="west" and wall.openingType=="erase"),"Original side on wire")
	var accepted:=site.plan.duplicate(true)
	accepted.draftVersion="studio-2"
	if accepted.objects:accepted.objects[0].id="saved"
	site.apply_layout(accepted,[tool],construction)
	check(not site.pending and not site.draft.dirty() and not site.draft.can_undo(),"Saved draft starts a new history")
	site.apply_edit("sell",{"id":"saved"})
	check(site.draft.dirty() and not site.plan.objects,"Draft sale")
	bar.discard.pressed.emit()
	check(bar.confirming and site.draft.dirty() and not reloads,"Confirm discard")
	bar.discard.pressed.emit()
	check(not bar.confirming and reloads==1 and bar.save.disabled,"Reload after discard")
	check(site.plan==accepted and not site.draft.can_redo() and site.iso.placed.has("saved"),"Discard restores the saved object")
	await process_frame
	bar.free()
	palette.free()
	site.free()
	print("Restaurant studio, palette, room release, edits and retry ",failures)
	quit(int(not failures.is_empty()))
