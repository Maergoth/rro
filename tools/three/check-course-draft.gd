extends SceneTree
## Standalone client controls. Run after staging with Godot --headless
## --path apps/client-godot --script ../../tools/three/check-course-draft.gd
const Pad=preload("res://scripts/order_pad.gd")
const Plan=preload("res://scripts/host_floor.gd")
const POS=preload("res://scripts/pos_orders.gd")
const Look=preload("res://runtime3d/appearance.gd")
var current_task_panel:=Control.new()
var pad
var sent:Array=[]
var next_guest:=0
var draft:={}
var snapshot:={"serverTime":1000,"posHistory":[],
	"hostStand":{"tables":[{"partyId":"party","tableLabel":"T3+T7"}],"floorTables":[]},
	"layout":{"width":14,"height":9,"objects":[],"walls":[]}}
var line:={"part":"main","withSide":true,"reaction":"","seen":true,"line":"",
	"courseSeats":[3,1],"courseLine":0,"courseLast":false,"canDefer":true,
	"menu":[{"category":"drinks","id":"soda","label":"Soda","modifiers":[]},
		{"category":"entrees","id":"house","label":"House burger","modifiers":["As served","Bacon"]},
		{"category":"entrees","id":"special","label":"Butter-basted steak","modifiers":["Rare","Medium"]},
		{"category":"sides","id":"fries","label":"Fries","modifiers":[]},
		{"category":"sides","id":"salad","label":"Side salad","modifiers":["As served","No croutons"]}]}

func _initialize() -> void:run.call_deferred()

func present(extra:Dictionary={}) -> void:
	if pad:pad.free()
	pad=Pad.new()
	root.add_child(pad)
	pad.size=Vector2(960,580)
	pad.setup(line.merged(extra,true),Look.DEFAULT.duplicate())
	pad.defer_requested.connect(func():next_guest+=1)
	pad.played.connect(func(_values):assert(false,"Course sent as a single item"))
	pad.send_course.connect(func(values):sent.append(values))
	if pad.deferred:pad.table_number.text=str(current_task_panel.get_meta("table_entries").party.tableNumber)
	pad.configure_course(snapshot,draft)
	await process_frame
	await process_frame

func click(at:Vector2) -> void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=at
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)
	await process_frame
	await process_frame

func run() -> void:
	create_timer(12.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(960,580)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(current_task_panel)
	for i in 3:
		var id:="table%d"%i
		snapshot.layout.objects.append({"id":id,"definitionId":"table-two","width":3,"height":2,"rotation":0,"x":1+4*i,"y":3})
		snapshot.hostStand.floorTables.append({"tableObjectId":id,"label":["T3","T7","T9"][i],"seats":2,
			"sat":i<2,"partyId":"party" if i<2 else null})
	await present()
	assert(pad.course.plan.visible and not pad.table_number.visible and not pad.send.visible)
	assert(pad.tabs.keys()==["entrees","sides"] and pad.later.text=="Next guest")
	pad.later.pressed.emit()
	assert(next_guest==1 and not draft.seats and not sent)
	await present({"courseLine":1,"courseLast":true})
	assert(pad.later.text=="Finish listening" and pad.send.disabled and not draft.seats)
	await present()
	var plan=pad.course.plan
	plan.select("table2")
	assert(not pad.table_info())
	await click(plan.global_position+plan._px(plan.tables.table1.grid).get_center())
	assert(pad.table_info()=={"tableNumber":7} and pad.course.scroll.visible)
	assert(pad.course.list.get_children().map(func(b):return b.get_child(0).text)==["Seat 1","Seat 3"])
	await click(pad.course.list.get_child(1).get_global_rect().get_center())
	assert(pad.course.seat==3 and not pad.course.cover.visible)
	assert(pad.course.seat_buttons.keys()==[1,3] and line.courseSeats==[3,1])
	await click(pad.choices[1].get_global_rect().get_center())
	assert(pad.change==-1)
	await click(pad.modifiers[1].get_global_rect().get_center())
	await click(pad.tabs.sides.get_global_rect().get_center())
	await click(pad.choices[0].get_global_rect().get_center())
	assert(pad.course._complete(3) and "Medium" in pad.summary() and "Fries" in pad.summary())
	pad.course.record_laugh(1782)
	pad.submit()
	assert(not sent)
	pad.later.pressed.emit()
	assert(next_guest==2 and not sent)
	await present({"courseLine":1,"courseLast":true,"verifyIds":true})
	assert(pad.course.scroll.visible and pad.check_ids.visible and not pad.send.visible)
	pad.ids_checked()
	assert(pad.later.text=="Re-enter at POS" and pad.send.visible and pad.send.disabled)
	pad.course.select_seat(1)
	pad.choices.front().pressed.emit()
	pad.tabs.sides.pressed.emit()
	pad.choices[1].pressed.emit()
	pad.modifiers.front().pressed.emit()
	assert(not pad.send.disabled)
	pad.course.seat_buttons[3].pressed.emit()
	assert(pad.change==1 and pad.item==2)
	pad.modifiers[0].pressed.emit()
	assert(pad.course.step_back())
	assert(pad.course.scroll.visible and "Rare" in pad.course.list.get_child(1).tooltip_text)
	pad.course.show_map()
	assert(pad.course.step_back() and pad.course.scroll.visible)
	assert(not pad.course.step_back() and draft.seats.size()==2)
	pad.send.pressed.emit()
	pad.send.pressed.emit()
	assert(sent==[[{"seat":3,"inputs":["special",0,1782,"fries",-1],"modifier":"Rare","sideModifier":"As served"},
		{"seat":1,"inputs":["house",0,-1,"salad",1],"modifier":"As served","sideModifier":"No croutons"}]])
	pad.set_pending(false)
	assert(not pad.send.disabled)
	draft={}
	await present({"notesOnly":true})
	assert(not pad.course and not pad.send.visible and pad.later.text=="Next guest")
	pad.choices.front().pressed.emit()
	pad.later.pressed.emit()
	assert(next_guest==3 and pad.item==-1 and draft.is_empty() and sent.size()==1)
	# Selecting a secondary table of a joined party at the terminal must
	# preserve that number even when the plan lists the primary first.
	var orders:=POS.new()
	var floor:=Plan.new()
	current_task_panel.add_child(orders)
	current_task_panel.add_child(floor)
	orders.game=self
	floor.setup(null,snapshot,true)
	orders.setup(floor,snapshot,"table1",[{"partyId":"party","id":"dinner","context":{"deferredOrder":true}}])
	var starts:Array=[]
	orders.start_task.connect(func(id):starts.append(id))
	for button in orders.find_children("*","Button",true,false):
		if button.text=="Enter order":button.pressed.emit()
	assert(starts==["dinner"])
	assert(current_task_panel.get_meta("table_entries").party.tableNumber==7)
	current_task_panel.hide()
	await present({"part":"drink","courseSeats":[2],"withSide":false,"deferredOrder":true,"canDefer":false})
	assert(pad.table_info().tableNumber==7 and pad.course.table.disabled and pad.send.visible and not pad.later)
	pad.course.select_seat(2)
	assert(pad.choices.size()==1 and pad.tabs.keys()==["drinks"])
	pad.choices.front().pressed.emit()
	pad.send.pressed.emit()
	assert(sent.back()==[{"seat":2,"inputs":["soda",-1,-1],"modifier":"As served"}])
	draft={}
	await present({"part":"drink","courseSeats":[10,2,12,1],"withSide":false,"deferredOrder":true,"canDefer":false})
	assert(pad.course.list.get_children().map(func(b):return b.get_child(0).text)==["Seat 1","Seat 2","Seat 10","Seat 12"])
	pad.course.list.get_child(2).pressed.emit()
	assert(pad.course.seat==10 and pad.course.seat_buttons.keys()==[1,2,10,12])
	# A full joined party still has reachable seat targets. The ID prompt
	# owns the whole action row until the server confirms it.
	draft={}
	await present({"part":"drink","courseSeats":range(16,0,-1),"withSide":false,"verifyIds":true})
	assert(not pad.course.notepad_hint.visible and pad.check_ids.visible)
	pad.ids_checked()
	assert(pad.course.notepad_hint.visible)
	pad.course.plan.select("table0")
	pad.course.select_seat(1)
	await click(pad.course.seat_bar.get_children().filter(func(child):return child is Button and child.text=="›").front().get_global_rect().get_center())
	assert(pad.course.seat_buttons.keys()==range(10,17))
	await click(pad.course.seat_buttons[16].get_global_rect().get_center())
	assert(pad.course.seat==16)
	pad.choose(1,false)
	assert(not draft.seats,"Unrelated menu course was accepted")
	pad.choices.front().pressed.emit()
	assert(pad.course._complete(16) and pad.send.disabled)
	pad.free()
	current_task_panel.free()
	await process_frame
	print("PASS portable POS, joined table, seat edits, paired modifiers, ID check, one send, manual notes and terminal")
	quit()
