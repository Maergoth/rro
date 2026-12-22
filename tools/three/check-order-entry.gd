extends SceneTree
# A local subclass lets Godot 4.4 release the fixture's static caches at shutdown.
class Game extends "res://../../tools/three/order-entry-fixture.gd":
	pass

var game:=Game.new()
var menu:=game.menu
var line:=game.line

func _initialize() -> void:
	create_timer(30.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check_entry_labels() -> void:
	var window=game.activity_window
	var labels:=window.find_children("*","Label",true,false) as Array
	assert(labels.any(func(label):return label.text=="Seat 1"))
	for label in labels:
		var caption:String=label.text+" "+label.tooltip_text
		for forbidden in ["T3","T5","T2","As served","Party of","Guests","guest count"]:
			assert(not caption.contains(forbidden),caption)
	assert(window.find_children("*","LineEdit",true,false).size()==1)

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if "--course-only" in OS.get_cmdline_user_args():
		await check_course_flow()
		game.free()
		await create_timer(.15).timeout
		quit()
		return
	var pad=game.open()
	var sent:Array=game.realtime.messages
	await process_frame
	assert(pad.listening and pad.choices.size()==1 and pad.tabs.size()==5)
	assert(pad.repeat_hint.text=="Their favorite tone.")
	assert(pad.table_number.text.is_empty())
	game.activity_window.watch_other_tickets([{"id":"elsewhere","partyId":"neighbor","claimedByCharacterId":null,"context":{"sense":"Thirsty"}}])
	assert(game.activity_window.cue.text.contains("Thirsty"))
	check_entry_labels()
	game.latest_snapshot.panNotices=[{"message":"Pan 1 · T3 + T5 · Overcooked"}]
	game.activity_window.watch_other_tickets([])
	assert(not game.activity_window.cue.visible)
	var own:Dictionary={"id":"burner","claimedByCharacterId":game.bootstrap.character.id,"context":{"panLabel":"Pan 1 · T3 + T5","panCue":"Almost ready"}}
	game.latest_snapshot.tasks=[own]
	game.activity_window.watch_other_tickets([])
	assert(game.activity_window.cue.visible and game.activity_window.cue.text=="Pan 1  ·  Almost ready")
	game.latest_snapshot.erase("tasks")
	check_entry_labels()
	game.latest_snapshot.erase("panNotices")
	game.activity_window.watch_other_tickets([])
	game.click(pad.tabs.appetizers)
	game.click(pad.tabs.entrees)
	await process_frame
	await process_frame
	game.click(pad.choices[1])
	await process_frame
	await process_frame
	assert(pad.modifiers.size()==6 and pad.send.disabled and pad.change==0)
	assert(pad.modifiers[0].tooltip_text=="Rare" and pad.modifiers[1].tooltip_text=="Medium rare")
	game.click(pad.table_number)
	game.key(KEY_7)
	await process_frame
	assert(pad.table_info()=={"tableNumber":7} and not pad.send.disabled)
	assert(pad.ticket_label.text.contains("T7") and not pad.ticket_label.text.contains("Choose an option"))
	check_entry_labels()
	game.click(pad.modifiers[1])
	assert(pad.change==2 and pad.ticket_label.text.contains("Medium rare"))
	game.click(pad.modifiers[1])
	assert(pad.change==0 and not pad.send.disabled and not pad.ticket_label.text.contains("Medium rare"))
	game.click(pad.modifiers[1])
	assert(pad.listening and not sent)
	await game.shot("full-menu")
	while pad.listening:await process_frame
	assert("−2 satisfaction" in pad.quote.text)
	game.click(pad.repeat_button)
	assert(sent==[{"taskId":"ticket","phase":0,"repeatOrder":true}])
	assert(pad.pending and pad.send.disabled)
	game.activity_window.acknowledge("1",{"repeatedOrder":true,"phase":0,"conversation":line})
	assert(pad.listening and pad.change==2 and pad.item==3 and not pad.send.disabled and pad.order.laughAtMs==0)
	game.click(pad.send)
	assert(sent[1].inputs==["special",2,-1] and sent[1].tableNumber==7 and not sent[1].has("guestCount"))
	game.activity_window.close()
	await process_frame
	game.latest_snapshot.layout.pos.tablets=false
	pad=game.open()
	assert(pad.later.visible and not pad.send.visible and not pad.table_number.visible)
	assert("POS" in pad.instruction and "POS" in pad.ticket_label.text)
	await process_frame
	game.key(KEY_N)
	await process_frame
	assert(is_instance_valid(game.notebook))
	await game.shot("menu-notes")
	game.key(KEY_N)
	await process_frame
	game.click(pad.later)
	assert(sent[2]=={"taskId":"ticket","phase":0,"deferOrder":true})
	game.activity_window.acknowledge("3",{"deferredOrder":true})
	assert(not game.activity_window)
	await process_frame
	pad=game.open(true)
	await process_frame
	assert(not pad.listening and not is_instance_valid(pad.later) and not pad.repeat_button.visible)
	assert(pad.table_info()=={"tableNumber":7})
	check_entry_labels()
	game.click(pad.tabs.sides)
	await process_frame
	await process_frame
	game.click(pad.choices[0])
	pad.table_number.clear()
	game.click(pad.table_number)
	game.key(KEY_9)
	await process_frame
	game.click(pad.send)
	assert(sent[3].inputs==["fries",-1,-1] and sent[3].tableNumber==9 and not sent[3].has("guestCount"))
	game.activity_window.acknowledge("4",{"returnToTable":true})
	assert(not game.activity_window)
	await process_frame
	game.latest_snapshot.layout.pos.tablets=true
	game.current_task_panel.table_names.party="T2"
	line.table="T2"
	pad=game.open()
	assert(is_instance_valid(pad.later) and pad.send.visible)
	await process_frame
	game.click(pad.tabs.entrees)
	await process_frame
	await process_frame
	game.click(pad.choices[0])
	assert(pad.modifiers.size()==1 and pad.modifiers[0].tooltip_text=="Bacon")
	assert(pad.table_number.text=="9" and not pad.send.disabled)
	check_entry_labels()
	game.click(pad.send)
	assert(sent[4].inputs==["house",0,-1] and sent[4].tableNumber==9 and not sent[4].has("guestCount"))
	game.activity_window.close()
	await process_frame
	line.merge({"part":"drink","verifyIds":true,"reaction":"","seen":true,"line":""},true)
	for tablets in [false,true]:
		game.latest_snapshot.layout.pos.tablets=tablets
		pad=game.open()
		await process_frame
		assert(pad.check_ids.visible and not pad.later.visible and not pad.send.visible)
		pad._defer()
		pad.submit()
		var n:=sent.size()
		game.click(pad.check_ids)
		assert(sent.size()==n+1 and sent.back()=={"taskId":"ticket","phase":0,"checkIds":true})
		game.activity_window.reject_input(str(sent.size()))
		assert(pad.check_ids.visible and not pad.check_ids.disabled)
		game.click(pad.check_ids)
		game.activity_window.acknowledge(str(sent.size()),{"taskId":"ticket","idsChecked":true})
		assert(not pad.check_ids.visible and pad.later.visible and pad.send.visible==tablets and not pad.pending)
		game.activity_window.close()
		await process_frame
	line.merge({"part":"main","verifyIds":false,"withSide":true},true)
	for i in 14:
		menu.append({"category":"entrees","label":"Main "+str(i),"id":"food"+str(i),"modifiers":[]})
	menu.append({"category":"entrees","label":"Seared salmon","id":"salmon","modifiers":["As served","Medium"]})
	menu.append({"category":"sides","label":"Side Caesar","id":"salad","modifiers":["As served","No croutons"]})
	for deferred in [false,true]:
		game.latest_snapshot.layout.pos.tablets=not deferred
		pad=game.open(deferred)
		await process_frame
		await process_frame
		assert(pad.choices.size()==18 and pad.section=="entrees")
		var scroll:ScrollContainer=pad.items.get_parent()
		scroll.scroll_vertical=1000
		await process_frame
		var entree_position:=scroll.scroll_vertical
		assert(entree_position>0)
		game.click(pad.choices.back())
		await process_frame
		game.click(pad.modifiers[0])
		assert(pad.send.disabled and pad.change==1 and pad.summary().contains("Choose a side"))
		game.click(pad.tabs.sides)
		await process_frame
		await process_frame
		game.click(pad.choices[1])
		await process_frame
		game.click(pad.modifiers[0])
		assert(pad.summary().contains("Medium") and pad.summary().contains("No croutons"))
		game.click(pad.tabs.entrees)
		await process_frame
		await process_frame
		assert(pad.change==1 and not pad.send.disabled and scroll.scroll_vertical==entree_position)
		game.click(pad.send)
		assert(sent.back().inputs==["salmon",1,-1,"salad",1] and sent.back().tableNumber==9)
		game.activity_window.close()
		await process_frame
	await check_course_flow()
	game.free()
	await create_timer(.15).timeout
	print("PASS live menu, optional modifiers, table recall, repeat, notes, deferred POS and tablet")
	quit()

func _advance() -> void:
	var activity=game.activity_window
	var next:Dictionary=line.merged({"courseLine":1,"courseLast":true,"speaker":line.diners[1],
		"line":"Butter-basted steak, medium rare, please."},true)
	var challenge:={"kind":"order","conversation":next}
	var number:int=game.realtime.messages.size()
	var incoming:Dictionary=activity.last_seen.duplicate(true)
	incoming.phaseIndex=1
	incoming.challenge=challenge
	incoming.context.notingOrder=true
	game.latest_snapshot.tasks=[incoming]
	activity.snapshot([incoming])
	activity.acknowledge(str(number),{"noted":true,"nextPhaseIndex":1,"challenge":challenge})
	await process_frame
	await process_frame

func check_course_flow() -> void:
	game.realtime.messages.clear()
	game.latest_snapshot.layout.pos.tablets=true
	game.current_task_panel.set_meta("heard_orders",{})
	line.erase("withSide")
	game.latest_snapshot.layout.merge({"width":18,"height":10,"walls":[],"objects":[]})
	game.latest_snapshot.hostStand={"tables":[{"partyId":"party","tableLabel":"T3"}],"floorTables":[]}
	for i in 8:
		var location:="table%d"%(i+1)
		game.latest_snapshot.layout.objects.append({"id":location,"definitionId":"table-two","width":3,"height":2,
			"rotation":0,"x":1+4*(i%4),"y":2+4*floori(i/4.)})
		game.latest_snapshot.hostStand.floorTables.append({"tableObjectId":location,"seats":2,"label":"T%d"%(i+1),
			"sectionIndex":i%4,"sat":i in [2,4,7],"partyId":"party" if i==2 else null})
	line.merge({"courseSeats":[1,2],"courseLine":0,"courseLast":false,"seen":false,
		"line":"House burger, with bacon, please.","reaction":"","verifyIds":false,"readMs":4600},true)
	var wire:Array=game.realtime.messages
	var pad=game.open()
	await process_frame
	await process_frame
	assert(pad.listening and pad.order.speaker.seat==1)
	await game.shot("tablet-map")
	game.click(pad.course.table_list.get_child(0).get_child(1))
	await process_frame
	assert(pad.table_info().tableNumber==5)
	game.click(pad.course.table)
	await process_frame
	game.click(pad.course.table_list.get_child(0).get_child(0))
	await process_frame
	await process_frame
	assert(pad.table_info()=={"tableNumber":3})
	game.click(pad.course.list.get_child(0))
	await process_frame
	await process_frame
	game.click(pad.choices.front())
	await process_frame
	await process_frame
	game.click(pad.modifiers.front())
	assert(pad.course.seat==1 and pad.change==1)
	await game.shot("tablet-first")
	game.click(pad.course.table)
	await process_frame
	assert(pad.course.plan.visible and pad.course.back.visible)
	game.click(pad.course.back)
	await process_frame
	assert(pad.course.scroll.visible and "Bacon" in pad.course.list.get_child(0).tooltip_text)
	game.click(pad.later)
	assert(wire==[{"taskId":"ticket","phase":0,"deferOrder":true}])
	await _advance()
	pad=game.activity_window.workspace.conversation
	assert(pad.table_info().tableNumber==3 and not pad.notes_only and pad.send.disabled)
	assert(pad.listening and pad.order.speaker.seat==2 and pad.order.line!=line.line)
	await game.shot("tablet-second")
	game.click(pad.course.list.get_child(1))
	await process_frame
	await process_frame
	game.click(pad.choices[1])
	await process_frame
	await process_frame
	game.click(pad.modifiers[1])
	game.click(pad.course.seat_buttons[1])
	await process_frame
	await process_frame
	assert(pad.course.seat==1 and pad.change==1)
	game.click(pad.modifiers.front())
	assert(pad.change==0 and not "Bacon" in pad.summary())
	game.click(pad.modifiers.front())
	assert(pad.change==1 and "Bacon" in pad.summary())
	game.click(pad.course.seat_buttons[2])
	await process_frame
	await process_frame
	assert(pad.course.seat==2 and pad.change==2)
	await game.shot("tablet-edit")
	game.click(pad.course.review)
	await process_frame
	await process_frame
	await game.shot("tablet-review")
	game.click(pad.send)
	assert(wire.size()==2 and wire[1].tableNumber==3 and wire[1].phase==1)
	assert(wire[1].courseLines==[{"seat":1,"inputs":["house",1,-1],"modifier":"Bacon"},
		{"seat":2,"inputs":["special",2,-1],"modifier":"Medium rare"}])
	assert(not wire[1].has("inputs") and pad.pending)
	game.activity_window.reject_input("2")
	assert(not pad.pending and not pad.send.disabled)
	game.click(pad.send)
	assert(wire.size()==3 and wire[2]==wire[1])
	game.activity_window.acknowledge("3",{"courseSent":true,"tableNumber":3,"returnToTable":true})
	assert(not game.activity_window)
	await process_frame
	game.latest_snapshot.layout.pos.tablets=false
	pad=game.open()
	await process_frame
	assert(pad.notes_only and pad.later.text=="Next guest" and not pad.send.visible)
	await game.shot("terminal-preview")
	game.click(pad.later)
	await _advance()
	pad=game.activity_window.workspace.conversation
	assert(pad.notes_only and pad.later.text=="Finish listening" and not pad.send.visible)
	game.click(pad.later)
	assert(wire[4]=={"taskId":"ticket","phase":1,"deferOrder":true})
	game.activity_window.acknowledge("5",{"deferredOrder":true})
	assert(not game.activity_window and not game.notebook)
	await process_frame
	game.current_task_panel.set_meta("table_entries",{"party":{"tableNumber":3}})
	pad=game.open(true)
	await process_frame
	await process_frame
	assert(pad.deferred and pad.send.visible and not pad.later and pad.table_info().tableNumber==3)
	game.click(pad.course.list.get_child(1))
	await process_frame
	await process_frame
	game.click(pad.choices.front())
	assert(pad.course.seat==2 and pad.send.disabled)
	game.click(pad.course.seat_buttons[1])
	await process_frame
	await process_frame
	game.click(pad.choices.front())
	assert(not pad.send.disabled and wire.size()==5)
	await process_frame
	await process_frame
	await game.shot("terminal-course")
	game.click(pad.send)
	assert(wire.size()==6 and wire[5].courseLines.size()==2 and wire[5].phase==0)
	game.activity_window.acknowledge("6",{"courseSent":true,"tableNumber":3,"returnToTable":true})
	assert(not game.activity_window)
	await process_frame
	print("PASS activity with and without a tablet, editable course, map return, rejection, resubmission and terminal")
